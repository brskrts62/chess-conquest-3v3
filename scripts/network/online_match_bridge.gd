class_name OnlineMatchBridge
extends Node
## Authoritative Godot WebSocket multiplayer match bridge for LoreConquest v3.0.
## Runs the 32-piece FIDE MatchManager + smart LocalBotAI on the host/dedicated server
## and syncs board state, chess clocks, auctions, capture duels, team-mode answers,
## promotion choices, draw offers, and resign events across all connected peers.

signal online_match_started(roster: Dictionary, my_piece_id: String, my_team: int)
signal state_synced(phase: int, time_remaining: float, phase_duration: float, turn_number: int)
signal question_received(question_payload: Dictionary, is_final: bool, can_bishop_support: bool)
signal duel_question_updated(duel_state: Dictionary)
signal action_acknowledged(action_type: String, accepted: bool, reason: String, target_coord: Vector2i)
signal turn_resolution_received(summary: Dictionary, next_phase: int)
signal online_match_ended(winner_team: int, reason: String, final_turn: int)
signal auction_started(auction_state: Dictionary)
signal auction_resolved(result: Dictionary)
signal piece_promoted(piece_id: String, new_role: int)
signal tactical_tool_applied(piece_id: String, result: Dictionary)
signal quiet_move_received(move_info: Dictionary)
signal draw_offer_received(from_team: int, from_seat_id: String)
signal draw_offer_cleared()
signal clocks_synced(alpha_sec: float, bravo_sec: float)
signal stage_snapshot_updated(snapshot: Dictionary)
signal team_signal_received(team: int, piece_id: String, signal_id: int)
signal promotion_requested(piece_id: String, team: int)
signal server_compatibility_warning(reason_key: String)
signal returned_to_lobby

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")

const SYNC_BROADCAST_INTERVAL: float = 0.25

var _network_manager: NetworkManager = null
var _match_manager: MatchManager = null
var _bot_ai: LocalBotAI = null
var _display_board: BoardState = BoardState.new()

var _is_active: bool = false
var _is_host_authoritative: bool = false
var _roster: Dictionary = {}
var _my_piece_id: String = ""
var _remote_question_bank_dict: Dictionary = {}
var _server_recent_question_ids: Array[String] = []
var _my_team: int = GameTypes.Team.NONE
var _current_phase: int = MatchManager.TurnPhase.SELECTION
var _phase_time_remaining: float = 600.0
var _phase_duration: float = 600.0
var _active_question: Dictionary = {}
var _last_auction_summary: Dictionary = {}
var _stage_snapshot: Dictionary = {}
var _final_stats_dict: Dictionary = {}
var _sync_broadcast_accum: float = 0.0
var _series_wins: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}


static func sanitize_client_question_payload(payload: Dictionary) -> Dictionary:
	var out: Dictionary = payload.duplicate(true)
	for secret_key: String in [
		"answer",
		"answer_index",
		"correct_index",
		"correct_value",
		"correct_answer",
		"accepted_answers",
		"tolerance",
		"solution",
		"solution_uci",
		"best_move",
		"fact",
	]:
		out.erase(secret_key)
	return out


func bind_network_manager(net_mgr: NetworkManager) -> void:
	_network_manager = net_mgr


func is_match_active() -> bool:
	return _is_active


func is_host_authoritative() -> bool:
	return _is_host_authoritative


func get_display_board() -> BoardState:
	if _is_host_authoritative and _match_manager != null:
		return _match_manager.get_board()
	return _display_board


func get_host_match_manager() -> MatchManager:
	return _match_manager


func get_host_bot_ai() -> LocalBotAI:
	return _bot_ai


func get_current_phase() -> int:
	return _current_phase


func get_phase_time_remaining() -> float:
	return _phase_time_remaining


func get_phase_duration() -> float:
	return _phase_duration


func get_my_piece_id() -> String:
	return _my_piece_id


func get_my_team() -> int:
	return _my_team


func get_active_question() -> Dictionary:
	return _active_question.duplicate(true)


func get_last_auction_summary() -> Dictionary:
	return _last_auction_summary.duplicate(true)


func get_stage_snapshot() -> Dictionary:
	return _stage_snapshot.duplicate(true)


func get_final_stats_dict() -> Dictionary:
	return _final_stats_dict.duplicate(true)


func get_series_wins() -> Dictionary:
	return _series_wins.duplicate(true)


func get_series_total_matches() -> int:
	return int(_series_wins.get(GameTypes.Team.ALPHA, 0)) + int(_series_wins.get(GameTypes.Team.BRAVO, 0))


func get_match_settings() -> Dictionary:
	if _match_manager != null:
		return _match_manager.get_match_settings()
	var raw: Variant = _roster.get("match_settings", {})
	if typeof(raw) == TYPE_DICTIONARY and not (raw as Dictionary).is_empty():
		return GameTypes.sanitize_match_settings(raw as Dictionary)
	if _network_manager != null:
		return _network_manager.get_match_settings()
	return GameTypes.get_default_match_settings()


func get_player_streaks() -> Dictionary:
	if _match_manager != null:
		return _match_manager.get_player_streaks()
	var raw: Variant = _stage_snapshot.get("player_streaks", {})
	if typeof(raw) == TYPE_DICTIONARY:
		return (raw as Dictionary).duplicate(true)
	return {}


func is_local_turn_to_move() -> bool:
	if _current_phase != MatchManager.TurnPhase.SELECTION:
		return false
	var board: BoardState = get_display_board()
	if board == null:
		return false
	var active_team: int = int(_stage_snapshot.get("active_team", board.side_to_move))
	if _my_team != active_team:
		return false
	var active_seat: String = str(_stage_snapshot.get("active_seat_id", ""))
	if not active_seat.is_empty() and not _my_piece_id.is_empty():
		return active_seat == _my_piece_id
	return true


func reset_series_wins() -> void:
	_series_wins = {GameTypes.Team.ALPHA: 0, GameTypes.Team.BRAVO: 0}


func get_seats_metadata() -> Dictionary:
	return _roster.get("seats", {}) as Dictionary


func has_human_opponent() -> bool:
	var seats_dict: Dictionary = get_seats_metadata()
	var my_team: int = _my_team if _my_team != GameTypes.Team.NONE else GameTypes.Team.ALPHA
	for sid: Variant in seats_dict.keys():
		var entry: Dictionary = seats_dict[sid] as Dictionary
		if int(entry.get("team", GameTypes.Team.NONE)) != my_team and not bool(entry.get("is_bot", true)):
			return true
	return false


func stop_match(reset_series: bool = true) -> void:
	_is_active = false
	_is_host_authoritative = false
	_match_manager = null
	_bot_ai = null
	_active_question.clear()
	_last_auction_summary.clear()
	_stage_snapshot.clear()
	if reset_series:
		reset_series_wins()
	if _network_manager != null:
		_network_manager.set_in_match(false)


func _can_send_rpc() -> bool:
	return multiplayer != null and multiplayer.has_multiplayer_peer()


func host_start_match(
	roster: Dictionary,
	host_locale: String = "tr",
	questions_path: String = QuestionBank.DEFAULT_QUESTIONS_PATH
) -> Error:
	_roster = roster.duplicate(true)
	_is_host_authoritative = true
	_is_active = true
	_active_question.clear()
	_last_auction_summary.clear()
	_final_stats_dict.clear()
	_sync_broadcast_accum = 0.0

	var alpha_roles: Array[int] = []
	for r: Variant in roster.get("alpha_roles", []):
		alpha_roles.append(int(r))
	var bravo_roles: Array[int] = []
	for r: Variant in roster.get("bravo_roles", []):
		bravo_roles.append(int(r))
	if alpha_roles.is_empty():
		alpha_roles = [GameTypes.PieceRole.QUEEN]
	if bravo_roles.is_empty():
		bravo_roles = [GameTypes.PieceRole.QUEEN]

	var alpha_ids: Array[String] = []
	for pid: Variant in roster.get("alpha_piece_ids", []):
		alpha_ids.append(str(pid))
	var bravo_ids: Array[String] = []
	for pid: Variant in roster.get("bravo_piece_ids", []):
		bravo_ids.append(str(pid))
	var human_ids: Array[String] = []
	for pid: Variant in roster.get("human_piece_ids", []):
		human_ids.append(str(pid))

	var raw_settings: Dictionary = roster.get("match_settings", {}) as Dictionary
	if raw_settings.is_empty() and _network_manager != null:
		raw_settings = _network_manager.get_match_settings()
	var settings: Dictionary = GameTypes.sanitize_match_settings(raw_settings)

	_match_manager = MatchManager.new()
	_match_manager.apply_match_settings(settings)
	_match_manager.phase_changed.connect(_on_host_phase_changed)
	_match_manager.turn_resolved.connect(_on_host_turn_resolved)
	_match_manager.match_ended.connect(_on_host_match_ended)
	_match_manager.auction_started.connect(_on_host_auction_started)
	_match_manager.auction_resolved.connect(_on_host_auction_resolved)
	_match_manager.duel_started.connect(_on_host_duel_started)
	_match_manager.duel_question_updated.connect(_on_host_duel_question_updated)
	_match_manager.piece_promoted.connect(_on_host_piece_promoted)
	_match_manager.quiet_move_executed.connect(_on_host_quiet_move)
	_match_manager.draw_offer_received.connect(_on_host_draw_offer)
	_match_manager.draw_offer_cleared.connect(_on_host_draw_cleared)
	_match_manager.clocks_updated.connect(_on_host_clocks_updated)
	_match_manager.promotion_requested.connect(_on_host_promotion_requested)
	_match_manager.team_signal_emitted.connect(_on_host_team_signal)

	var err: Error = _match_manager.start_match(alpha_roles, bravo_roles, questions_path, host_locale, alpha_ids, bravo_ids)
	if err != OK:
		stop_match()
		return err
	if not _remote_question_bank_dict.is_empty():
		_match_manager.question_bank.load_from_dict(_remote_question_bank_dict)
	if not _server_recent_question_ids.is_empty():
		_match_manager.question_bank.import_recent_question_ids(_server_recent_question_ids)
	_match_manager.set_human_pieces(human_ids)
	_match_manager.set_roster_metadata(roster.get("seats", {}))

	_bot_ai = LocalBotAI.new()
	_bot_ai.apply_bot_difficulty(int(settings["bot_difficulty"]))
	_bot_ai.configure_humans(human_ids, GameTypes.get_bot_accuracy_for_difficulty(int(settings["bot_difficulty"])))
	_bot_ai.on_phase_changed(_match_manager.get_phase(), _match_manager)

	if _network_manager != null:
		_network_manager.set_in_match(true)

	var board_dict: Dictionary = _match_manager.get_board().to_dict()
	var snap: Dictionary = _match_manager.get_stage_snapshot()
	if _can_send_rpc():
		_rpc_match_started.rpc(_roster, board_dict, snap)
	else:
		_apply_match_started(_roster, board_dict, snap)
	return OK


func process_host_tick(delta: float) -> void:
	if not _is_active:
		return
	if not _is_host_authoritative or _match_manager == null:
		return
	if _match_manager.get_phase() == MatchManager.TurnPhase.MATCH_OVER:
		return

	if _bot_ai != null:
		_bot_ai.tick(delta, _match_manager)
	_match_manager.tick(delta)

	_sync_broadcast_accum += delta
	if _sync_broadcast_accum >= SYNC_BROADCAST_INTERVAL:
		_sync_broadcast_accum = 0.0
		_broadcast_state_sync()


func process_client_tick(delta: float) -> void:
	if not _is_active or _is_host_authoritative or delta <= 0.0:
		return
	if _current_phase == MatchManager.TurnPhase.SELECTION:
		var active_team: int = int(_stage_snapshot.get("active_team", GameTypes.Team.ALPHA))
		var key: String = "alpha_clock" if active_team == GameTypes.Team.ALPHA else "bravo_clock"
		var next_clk: float = maxf(0.0, float(_stage_snapshot.get(key, _phase_time_remaining)) - delta)
		_stage_snapshot[key] = next_clk
		_phase_time_remaining = next_clk
		clocks_synced.emit(float(_stage_snapshot.get("alpha_clock", 600.0)), float(_stage_snapshot.get("bravo_clock", 600.0)))
	elif _current_phase in [MatchManager.TurnPhase.AUCTION, MatchManager.TurnPhase.QUESTION, MatchManager.TurnPhase.RESOLUTION]:
		_phase_time_remaining = maxf(0.0, _phase_time_remaining - delta)


# --- Client Request API ---

func request_chess_move(from_coord: Vector2i, to_coord: Vector2i) -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		var res: Dictionary = _match_manager.submit_chess_move(sid, from_coord, to_coord)
		action_acknowledged.emit("move", bool(res.get("ok", false)), str(res.get("error", "")), to_coord)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_chess_move.rpc_id(1, sid, [from_coord.x, from_coord.y], [to_coord.x, to_coord.y])


func request_auction_bid(bid_seconds: int) -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.submit_auction_bid(sid, bid_seconds)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_auction_bid.rpc_id(1, sid, bid_seconds)


func request_duel_answer(answer: Variant, response_time_ms: int = -1, fair_play_flags: Dictionary = {}) -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.submit_answer(sid, answer, response_time_ms, fair_play_flags)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_duel_answer.rpc_id(1, sid, answer, response_time_ms, fair_play_flags)


func request_answer(answer: Variant, response_time_ms: int = -1, fair_play_flags: Dictionary = {}) -> void:
	request_duel_answer(answer, response_time_ms, fair_play_flags)


func request_promotion_choice(role: int) -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.submit_promotion_choice(sid, role)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_promotion.rpc_id(1, sid, role)


func request_tactical_tool(slot_idx: int, extra_param: String = "") -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		var res: Dictionary = _match_manager.use_tactical_tool(sid, slot_idx, extra_param)
		tactical_tool_applied.emit(sid, res)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_tactical_tool.rpc_id(1, sid, slot_idx, extra_param)


func request_draw_offer() -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.offer_draw(sid)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_draw_offer.rpc_id(1, sid)


func request_draw_response(accept: bool) -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.respond_draw(sid, accept)
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_draw_response.rpc_id(1, sid, accept)


func request_dismiss_resolution() -> void:
	if _is_host_authoritative and _match_manager != null:
		_match_manager.dismiss_resolution()
		_broadcast_state_sync()
	elif _can_send_rpc():
		_rpc_request_dismiss_resolution.rpc_id(1)


func request_resign() -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.request_surrender(sid)
	elif _can_send_rpc():
		_rpc_request_resign.rpc_id(1, sid)


func request_surrender() -> void:
	request_resign()


func request_team_signal(signal_id: int) -> void:
	var sid: String = _my_piece_id if not _my_piece_id.is_empty() else "alpha_0"
	if _is_host_authoritative and _match_manager != null:
		_match_manager.send_team_signal(sid, signal_id)
	elif _can_send_rpc():
		_rpc_request_team_signal.rpc_id(1, sid, signal_id)


func request_rematch() -> void:
	if _is_host_authoritative and _network_manager != null:
		var roster: Dictionary = _network_manager.build_final_match_roster()
		host_start_match(roster, _match_manager.active_locale if _match_manager != null else "tr")
	elif _can_send_rpc():
		_rpc_request_rematch.rpc_id(1)


func request_return_to_lobby() -> void:
	stop_match(false)
	returned_to_lobby.emit()


# --- Host Event Broadcasts ---

func _broadcast_state_sync() -> void:
	if _match_manager == null:
		return
	var snap: Dictionary = _match_manager.get_stage_snapshot()
	var board_dict: Dictionary = _match_manager.get_board().to_dict()
	if _can_send_rpc():
		_rpc_state_sync.rpc(snap, board_dict)
	else:
		_apply_state_sync(snap, board_dict)


func _on_host_phase_changed(new_phase: int, duration_seconds: float) -> void:
	_current_phase = new_phase
	_phase_duration = duration_seconds
	_phase_time_remaining = duration_seconds
	_broadcast_state_sync()


func _on_host_quiet_move(move_info: Dictionary) -> void:
	if _can_send_rpc():
		_rpc_quiet_move.rpc(move_info)
	else:
		quiet_move_received.emit(move_info)


func _on_host_auction_started(auction_state: Dictionary) -> void:
	if _can_send_rpc():
		_rpc_auction_started.rpc(auction_state)
	else:
		auction_started.emit(auction_state)


func _on_host_auction_resolved(result: Dictionary) -> void:
	_last_auction_summary = result.duplicate(true)
	if _can_send_rpc():
		_rpc_auction_resolved.rpc(result)
	else:
		auction_resolved.emit(result)


func set_remote_question_bank_dict(bank_dict: Dictionary) -> void:
	_remote_question_bank_dict = bank_dict.duplicate(true)
	if _is_host_authoritative and _match_manager != null and not _remote_question_bank_dict.is_empty():
		_match_manager.question_bank.load_from_dict(_remote_question_bank_dict)
		if not _server_recent_question_ids.is_empty():
			_match_manager.question_bank.import_recent_question_ids(_server_recent_question_ids)


func _record_server_recent_questions() -> void:
	if _match_manager == null:
		return
	var exported: Array[String] = _match_manager.question_bank.export_recent_question_ids()
	for q_id: String in exported:
		var idx: int = _server_recent_question_ids.find(q_id)
		if idx >= 0:
			_server_recent_question_ids.remove_at(idx)
		_server_recent_question_ids.append(q_id)
	while _server_recent_question_ids.size() > QuestionBank.RECENT_QUESTION_COOLDOWN_LIMIT:
		_server_recent_question_ids.pop_front()


func _sanitize_duel_state_for_client(duel_state: Dictionary) -> Dictionary:
	var safe_duel: Dictionary = duel_state.duplicate(true)
	var raw_q: Dictionary = (safe_duel.get("question", {}) as Dictionary).duplicate(true)
	var safe_q: Dictionary = sanitize_client_question_payload(raw_q)
	var mv: Dictionary = safe_duel.get("move", {}) as Dictionary
	var to_coord: Vector2i = mv.get("to", safe_duel.get("target_coord", Vector2i(-1, -1)))
	safe_q["attacker_role"] = int(safe_duel.get("attacker_role", mv.get("role", GameTypes.PieceRole.PAWN)))
	safe_q["attacker_team"] = int(safe_duel.get("attacker_team", GameTypes.Team.ALPHA))
	safe_q["defender_team"] = int(safe_duel.get("defender_team", GameTypes.Team.BRAVO))
	safe_q["captured_role"] = int(safe_duel.get("captured_role", GameTypes.PieceRole.PAWN))
	safe_q["from_coord"] = mv.get("from", safe_duel.get("from_coord", Vector2i(-1, -1)))
	safe_q["target_coord"] = to_coord
	safe_q["target_square"] = GameTypes.coord_to_algebraic(to_coord)
	safe_q["is_last_breath"] = bool(safe_duel.get("is_last_breath", false))
	safe_q["tier"] = int(safe_duel.get("tier", 1))
	safe_q["alpha_deadline"] = float(safe_duel.get("alpha_deadline", 10.0))
	safe_q["bravo_deadline"] = float(safe_duel.get("bravo_deadline", 10.0))
	safe_duel["question"] = safe_q
	return safe_duel


func _on_host_duel_started(duel_state: Dictionary) -> void:
	var safe_duel: Dictionary = _sanitize_duel_state_for_client(duel_state)
	_active_question = (safe_duel.get("question", {}) as Dictionary).duplicate(true)
	if _can_send_rpc():
		_rpc_duel_started.rpc(safe_duel)
	else:
		question_received.emit(_active_question, bool(safe_duel.get("is_last_breath", false)), false)


func _on_host_duel_question_updated(duel_state: Dictionary) -> void:
	var safe_duel: Dictionary = _sanitize_duel_state_for_client(duel_state)
	_active_question = (safe_duel.get("question", {}) as Dictionary).duplicate(true)
	if _can_send_rpc():
		_rpc_duel_question_updated.rpc(safe_duel)
	else:
		duel_question_updated.emit(safe_duel)


func _on_host_turn_resolved(summary: Dictionary) -> void:
	_record_server_recent_questions()
	if _can_send_rpc():
		_rpc_turn_resolved.rpc(summary, _match_manager.get_phase())
	else:
		turn_resolution_received.emit(summary, _match_manager.get_phase())


func _on_host_piece_promoted(piece_id: String, new_role: int) -> void:
	if _can_send_rpc():
		_rpc_piece_promoted.rpc(piece_id, new_role)
	else:
		piece_promoted.emit(piece_id, new_role)


func _on_host_draw_offer(from_team: int, from_seat_id: String) -> void:
	if _can_send_rpc():
		_rpc_draw_offer.rpc(from_team, from_seat_id)
	else:
		draw_offer_received.emit(from_team, from_seat_id)


func _on_host_draw_cleared() -> void:
	if _can_send_rpc():
		_rpc_draw_cleared.rpc()
	else:
		draw_offer_cleared.emit()


func _on_host_clocks_updated(alpha_sec: float, bravo_sec: float) -> void:
	clocks_synced.emit(alpha_sec, bravo_sec)


func _on_host_promotion_requested(piece_id: String, team: int) -> void:
	if _can_send_rpc():
		_rpc_promotion_requested.rpc(piece_id, team)
	else:
		promotion_requested.emit(piece_id, team)


func _on_host_team_signal(team: int, seat_id: String, signal_id: int) -> void:
	if _can_send_rpc():
		_rpc_team_signal.rpc(team, seat_id, signal_id)
	else:
		team_signal_received.emit(team, seat_id, signal_id)


func _on_host_match_ended(winner: int, reason: String) -> void:
	if winner == GameTypes.Team.ALPHA or winner == GameTypes.Team.BRAVO:
		_series_wins[winner] = int(_series_wins.get(winner, 0)) + 1
	var final_turn: int = _match_manager.get_board().fullmove_number if _match_manager != null else 1
	if _match_manager != null:
		_final_stats_dict = _match_manager.get_match_stats().to_dict()
	if _can_send_rpc():
		_rpc_match_ended.rpc(winner, reason, final_turn, _final_stats_dict)
	else:
		online_match_ended.emit(winner, reason, final_turn)


# --- Local Appliers ---

func _apply_match_started(roster: Dictionary, board_dict: Dictionary, snap: Dictionary) -> void:
	_is_active = true
	_roster = roster.duplicate(true)
	_display_board = BoardState.new()
	if not board_dict.is_empty():
		_display_board.apply_dict(board_dict)
	else:
		_display_board.setup_standard_fide_board()

	var safe_snap: Dictionary = snap.duplicate(true)
	var is_legacy_server: bool = (int(safe_snap.get("protocol_version", 0)) < 3 and not safe_snap.has("alpha_clock"))
	if is_legacy_server:
		server_compatibility_warning.emit("ERR_SERVER_VERSION_MISMATCH")
		safe_snap["phase"] = MatchManager.TurnPhase.SELECTION
		safe_snap["alpha_clock"] = float(safe_snap.get("alpha_clock", 600.0))
		safe_snap["bravo_clock"] = float(safe_snap.get("bravo_clock", 600.0))
		safe_snap["fullmove_number"] = int(safe_snap.get("fullmove_number", 1))
		safe_snap["active_team"] = int(safe_snap.get("active_team", GameTypes.Team.ALPHA))
		safe_snap["time_control"] = int(safe_snap.get("time_control", GameTypes.TimeControlPreset.RAPID_10_0))
		safe_snap["phase_time_remaining"] = float(safe_snap["alpha_clock"])
		safe_snap["phase_duration"] = float(safe_snap["alpha_clock"])

	_stage_snapshot = safe_snap
	_current_phase = int(_stage_snapshot.get("phase", MatchManager.TurnPhase.SELECTION))
	_phase_time_remaining = float(_stage_snapshot.get("phase_time_remaining", float(_stage_snapshot.get("alpha_clock", 600.0))))
	_phase_duration = maxf(0.01, float(_stage_snapshot.get("phase_duration", float(_stage_snapshot.get("alpha_clock", 600.0)))))

	_my_piece_id = ""
	_my_team = GameTypes.Team.NONE
	var seats_dict: Dictionary = roster.get("seats", {}) as Dictionary
	if _network_manager != null:
		var my_peer: int = multiplayer.get_unique_id() if _can_send_rpc() else 1
		for sid: Variant in seats_dict.keys():
			var s_entry: Dictionary = seats_dict[sid] as Dictionary
			if int(s_entry.get("peer_id", -1)) == my_peer:
				_my_piece_id = str(sid)
				_my_team = int(s_entry.get("team", GameTypes.Team.ALPHA))
				break
	if _my_piece_id.is_empty():
		for sid: Variant in seats_dict.keys():
			var s_entry: Dictionary = seats_dict[sid] as Dictionary
			if not bool(s_entry.get("is_bot", true)):
				_my_piece_id = str(sid)
				_my_team = int(s_entry.get("team", GameTypes.Team.ALPHA))
				break
	if _my_piece_id.is_empty():
		_my_piece_id = "alpha_0"
		_my_team = GameTypes.Team.ALPHA
	online_match_started.emit(_roster, _my_piece_id, _my_team)


func _apply_state_sync(snap: Dictionary, board_dict: Dictionary) -> void:
	_stage_snapshot = snap.duplicate(true)
	_current_phase = int(snap.get("phase", MatchManager.TurnPhase.SELECTION))
	var active_team: int = int(snap.get("active_team", GameTypes.Team.ALPHA))
	var fallback_clk: float = float(snap.get("alpha_clock" if active_team == GameTypes.Team.ALPHA else "bravo_clock", 600.0))
	_phase_time_remaining = float(snap.get("phase_time_remaining", fallback_clk))
	_phase_duration = maxf(0.01, float(snap.get("phase_duration", fallback_clk)))
	if not _is_host_authoritative and not board_dict.is_empty():
		_display_board.apply_dict(board_dict)
	var a_clk: float = float(snap.get("alpha_clock", 600.0))
	var b_clk: float = float(snap.get("bravo_clock", 600.0))
	clocks_synced.emit(a_clk, b_clk)
	stage_snapshot_updated.emit(_stage_snapshot)
	state_synced.emit(_current_phase, _phase_time_remaining, _phase_duration, int(snap.get("fullmove_number", 1)))


# --- RPCs ---

@rpc("authority", "call_local", "reliable")
func _rpc_match_started(roster: Dictionary, board_dict: Dictionary, snap: Dictionary) -> void:
	_apply_match_started(roster, board_dict, snap)


@rpc("authority", "call_local", "reliable")
func _rpc_state_sync(snap: Dictionary, board_dict: Dictionary) -> void:
	_apply_state_sync(snap, board_dict)


@rpc("authority", "call_local", "reliable")
func _rpc_quiet_move(move_info: Dictionary) -> void:
	quiet_move_received.emit(move_info)


@rpc("authority", "call_local", "reliable")
func _rpc_auction_started(auction_state: Dictionary) -> void:
	auction_started.emit(auction_state)


@rpc("authority", "call_local", "reliable")
func _rpc_auction_resolved(result: Dictionary) -> void:
	_last_auction_summary = result.duplicate(true)
	auction_resolved.emit(result)


@rpc("authority", "call_local", "reliable")
func _rpc_duel_started(duel_state: Dictionary) -> void:
	_active_question = (duel_state.get("question", {}) as Dictionary).duplicate(true)
	var my_dl: float = float(duel_state.get("alpha_deadline" if _my_team == GameTypes.Team.ALPHA else "bravo_deadline", 10.0))
	_active_question["time_limit_sec"] = my_dl
	question_received.emit(_active_question, bool(duel_state.get("is_last_breath", false)), false)


@rpc("authority", "call_local", "reliable")
func _rpc_duel_question_updated(duel_state: Dictionary) -> void:
	_active_question = (duel_state.get("question", {}) as Dictionary).duplicate(true)
	var my_dl: float = float(duel_state.get("alpha_deadline" if _my_team == GameTypes.Team.ALPHA else "bravo_deadline", 10.0))
	_active_question["time_limit_sec"] = my_dl
	duel_question_updated.emit(duel_state)


@rpc("authority", "call_local", "reliable")
func _rpc_promotion_requested(piece_id: String, team: int) -> void:
	promotion_requested.emit(piece_id, team)


@rpc("authority", "call_local", "reliable")
func _rpc_tactical_tool_applied(piece_id: String, result: Dictionary) -> void:
	tactical_tool_applied.emit(piece_id, result)


@rpc("authority", "call_local", "reliable")
func _rpc_action_ack(action_type: String, accepted: bool, reason: String, target_arr: Array) -> void:
	var tc := Vector2i(int(target_arr[0]), int(target_arr[1])) if target_arr.size() >= 2 else Vector2i(-1, -1)
	action_acknowledged.emit(action_type, accepted, reason, tc)


@rpc("authority", "call_local", "reliable")
func _rpc_team_signal(team: int, seat_id: String, signal_id: int) -> void:
	team_signal_received.emit(team, seat_id, signal_id)


@rpc("authority", "call_local", "reliable")
func _rpc_turn_resolved(summary: Dictionary, next_phase: int) -> void:
	turn_resolution_received.emit(summary, next_phase)


@rpc("authority", "call_local", "reliable")
func _rpc_piece_promoted(piece_id: String, new_role: int) -> void:
	piece_promoted.emit(piece_id, new_role)


@rpc("authority", "call_local", "reliable")
func _rpc_draw_offer(from_team: int, from_seat_id: String) -> void:
	draw_offer_received.emit(from_team, from_seat_id)


@rpc("authority", "call_local", "reliable")
func _rpc_draw_cleared() -> void:
	draw_offer_cleared.emit()


@rpc("authority", "call_local", "reliable")
func _rpc_match_ended(winner: int, reason: String, final_turn: int, stats_dict: Dictionary) -> void:
	_final_stats_dict = stats_dict.duplicate(true)
	online_match_ended.emit(winner, reason, final_turn)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_chess_move(seat_id: String, from_arr: Array, to_arr: Array) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	if from_arr.size() < 2 or to_arr.size() < 2:
		return
	var fc := Vector2i(int(from_arr[0]), int(from_arr[1]))
	var tc := Vector2i(int(to_arr[0]), int(to_arr[1]))
	var res: Dictionary = _match_manager.submit_chess_move(seat_id, fc, tc)
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0:
		_rpc_action_ack.rpc_id(sender_id, "move", bool(res.get("ok", false)), str(res.get("error", "")), [tc.x, tc.y])
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_auction_bid(seat_id: String, bid_seconds: int) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.submit_auction_bid(seat_id, bid_seconds)
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_duel_answer(seat_id: String, answer: Variant, response_time_ms: int, fair_play_flags: Dictionary) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.submit_answer(seat_id, answer, response_time_ms, fair_play_flags)
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_promotion(seat_id: String, role: int) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.submit_promotion_choice(seat_id, role)
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_tactical_tool(seat_id: String, slot_idx: int, extra_param: String = "") -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	var res: Dictionary = _match_manager.use_tactical_tool(seat_id, slot_idx, extra_param)
	if res.has("duel_state") and typeof(res["duel_state"]) == TYPE_DICTIONARY:
		res["duel_state"] = _sanitize_duel_state_for_client(res["duel_state"] as Dictionary)
	_rpc_tactical_tool_applied.rpc(seat_id, res)
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_draw_offer(seat_id: String) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.offer_draw(seat_id)
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_draw_response(seat_id: String, accept: bool) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.respond_draw(seat_id, accept)
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_dismiss_resolution() -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.dismiss_resolution()
	_broadcast_state_sync()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_resign(seat_id: String) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.request_surrender(seat_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_team_signal(seat_id: String, signal_id: int) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_match_manager.send_team_signal(seat_id, signal_id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_request_rematch() -> void:
	if not _is_host_authoritative or _network_manager == null:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 0 and sender_id != _network_manager.get_room_owner_peer_id():
		return
	var roster: Dictionary = _network_manager.build_final_match_roster()
	host_start_match(roster, _match_manager.active_locale if _match_manager != null else "tr")
