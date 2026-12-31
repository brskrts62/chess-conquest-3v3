class_name OnlineMatchBridge
extends Node
## Server-authoritative 3v3 match bridge.
## MatchManager and LocalBotAI run ONLY on the Host; clients send move/ability/answer
## requests via RPC and receive validated board state, phase, timer, and questions.

signal online_match_started(roster: Dictionary, my_piece_id: String, my_team: int)
signal state_synced(phase: int, time_remaining: float, phase_duration: float, turn_number: int)
signal question_received(question_payload: Dictionary, is_final: bool, can_bishop_support: bool)
signal bishop_support_applied(bishop_id: String, ally_piece_id: String, eliminated_indices: Array)
signal action_acknowledged(action_type: String, accepted: bool, reason: String, target_coord: Vector2i)
signal turn_resolution_received(summary: Dictionary, next_phase: int)
signal online_match_ended(winner_team: int, reason: String, final_turn: int)
signal bot_takeover_notice(piece_id: String, player_name: String)
signal team_votes_updated(team: int, votes: Dictionary, locked_action: Dictionary)
signal team_signal_received(team: int, piece_id: String, signal_id: int)
signal captain_updated(team: int, new_captain_id: String, reason: String)
signal captain_transfer_vote_updated(team: int, voter_piece_id: String, vote_count: int)
signal captain_vote_state_updated(team: int, state: Dictionary)
signal surrender_vote_updated(team: int, state: Dictionary)
signal stage_snapshot_updated(snapshot: Dictionary)
signal player_reconnected(piece_id: String, player_name: String)
signal auction_resolved(result: Dictionary)
signal piece_promoted(piece_id: String, new_role: int)
signal piece_joker_applied(piece_id: String, result: Dictionary)
signal tactical_tool_applied(piece_id: String, result: Dictionary)
signal teammate_mc_hint_received(piece_id: String, option_index: int)
signal king_escaped(team: int, old_coord: Vector2i, new_coord: Vector2i)
signal returned_to_lobby

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")

const SYNC_BROADCAST_INTERVAL: float = 0.4

var _network_manager: NetworkManager = null

# Host-only authoritative instances
var _match_manager: MatchManager = null
var _bot_ai: LocalBotAI = null
var _is_host_authoritative: bool = false
var _roster: Dictionary = {}
var _acted_humans: Dictionary = {}
var _host_resolution_pause: float = 0.0
var _post_resolution_phase: int = TurnResolver.TurnPhase.IDLE
var _sync_broadcast_accum: float = 0.0

# Client & shared display state
var _client_board: BoardState = BoardState.new()
var _current_phase: int = TurnResolver.TurnPhase.IDLE
var _phase_time_remaining: float = 0.0
var _phase_duration: float = 0.0
var _my_piece_id: String = "alpha_0"
var _my_team: int = GameTypes.Team.ALPHA
var _active_question: Dictionary = {}
var _final_stats_dict: Dictionary = {}
var _client_stage_snapshot: Dictionary = {}
var _last_auction_summary: Dictionary = {}
var _player_streaks: Dictionary = {}
var _last_winner_team: int = GameTypes.Team.NONE
var _last_end_reason: String = ""
var _last_final_turn: int = 1
var _match_end_broadcasted: bool = false
var _is_active: bool = false
var _rematch_seen_question_ids: Array[String] = []
var _server_seen_question_ids: Array[String] = []
var _server_recent_question_ids: Array[String] = []
var _series_wins: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}


func bind_network_manager(net_mgr: NetworkManager) -> void:
	_network_manager = net_mgr
	if _network_manager != null:
		if not _network_manager.player_disconnected_mid_match.is_connected(_on_player_disconnected_mid_match):
			_network_manager.player_disconnected_mid_match.connect(_on_player_disconnected_mid_match)
		if not _network_manager.player_reconnected_mid_match.is_connected(_on_player_reconnected_mid_match):
			_network_manager.player_reconnected_mid_match.connect(_on_player_reconnected_mid_match)


func _capture_server_question_history() -> void:
	if _match_manager != null and _match_manager.get_question_bank() != null:
		var bank: QuestionBank = _match_manager.get_question_bank()
		_server_seen_question_ids = bank.export_seen_question_ids()
		_server_recent_question_ids = bank.export_recent_question_ids()
		_rematch_seen_question_ids = _server_seen_question_ids.duplicate()


func get_server_recent_question_ids() -> Array[String]:
	if _match_manager != null and _match_manager.get_question_bank() != null:
		return _match_manager.get_question_bank().export_recent_question_ids()
	return _server_recent_question_ids.duplicate()


func stop_match(reset_series: bool = true) -> void:
	_capture_server_question_history()
	_is_active = false
	_is_host_authoritative = false
	_match_manager = null
	_bot_ai = null
	_roster.clear()
	_acted_humans.clear()
	_active_question.clear()
	_last_auction_summary.clear()
	_player_streaks.clear()
	_final_stats_dict.clear()
	_host_resolution_pause = 0.0
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE
	_current_phase = TurnResolver.TurnPhase.IDLE
	_last_winner_team = GameTypes.Team.NONE
	_last_end_reason = ""
	_last_final_turn = 1
	_match_end_broadcasted = false
	if reset_series:
		reset_series_wins()
	if _network_manager != null:
		_network_manager.set_in_match(false)


func get_series_wins() -> Dictionary:
	return _series_wins.duplicate(true)


func get_series_total_matches() -> int:
	return int(_series_wins.get(GameTypes.Team.ALPHA, 0)) + int(_series_wins.get(GameTypes.Team.BRAVO, 0))


func reset_series_wins() -> void:
	_series_wins = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}


func _apply_series_wins_dict(raw: Variant) -> void:
	if typeof(raw) != TYPE_DICTIONARY:
		return
	var d: Dictionary = raw as Dictionary
	_series_wins = {
		GameTypes.Team.ALPHA: maxi(0, int(d.get(GameTypes.Team.ALPHA, d.get(str(GameTypes.Team.ALPHA), 0)))),
		GameTypes.Team.BRAVO: maxi(0, int(d.get(GameTypes.Team.BRAVO, d.get(str(GameTypes.Team.BRAVO), 0)))),
	}


func is_match_active() -> bool:
	return _is_active


func is_host_authoritative() -> bool:
	return _is_host_authoritative


func get_display_board() -> BoardState:
	if _is_host_authoritative and _match_manager != null:
		return _match_manager.get_board()
	return _client_board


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
	if _is_host_authoritative and _match_manager != null:
		return _match_manager.get_last_auction_summary()
	return _last_auction_summary.duplicate(true)


func get_player_streaks() -> Dictionary:
	if _is_host_authoritative and _match_manager != null:
		return _match_manager.get_player_streaks()
	return _player_streaks.duplicate()


static func sanitize_client_question_payload(payload: Dictionary) -> Dictionary:
	var clean: Dictionary = payload.duplicate(true)
	for secret_key: String in ["correct_index", "correct_value", "solution_uci", "answer", "correct_answer"]:
		clean.erase(secret_key)
	return clean


func get_final_stats_dict() -> Dictionary:
	var stored_seats: Variant = _final_stats_dict.get("seats", {})
	if typeof(stored_seats) == TYPE_DICTIONARY and not (stored_seats as Dictionary).is_empty():
		return _final_stats_dict.duplicate(true)
	if _is_host_authoritative and _match_manager != null:
		var host_stats: Dictionary = _match_manager.get_match_stats().to_dict()
		var h_seats: Variant = host_stats.get("seats", {})
		if typeof(h_seats) == TYPE_DICTIONARY and not (h_seats as Dictionary).is_empty():
			host_stats["series_wins"] = _series_wins.duplicate(true)
			_final_stats_dict = host_stats.duplicate(true)
			return host_stats
	var snap_stats_v: Variant = _client_stage_snapshot.get("final_stats_dict", {})
	if typeof(snap_stats_v) == TYPE_DICTIONARY:
		var snap_stats: Dictionary = snap_stats_v as Dictionary
		var s_seats: Variant = snap_stats.get("seats", {})
		if typeof(s_seats) == TYPE_DICTIONARY and not (s_seats as Dictionary).is_empty():
			_final_stats_dict = snap_stats.duplicate(true)
			return snap_stats.duplicate(true)
	# Guaranteed fallback so Match Over modal can never render empty
	var board_ref: BoardState = get_display_board()
	if board_ref != null and board_ref.get_all_piece_ids().is_empty():
		board_ref = null
	var fallback_ms := MatchStats.new()
	fallback_ms.reset(board_ref, get_seats_metadata())
	fallback_ms.finalize_match(_last_winner_team, _last_end_reason, _last_final_turn)
	var fb_dict: Dictionary = fallback_ms.to_dict()
	fb_dict["series_wins"] = _series_wins.duplicate(true)
	return fb_dict


func get_stage_snapshot() -> Dictionary:
	if _is_host_authoritative and _match_manager != null:
		var snap: Dictionary = _match_manager.get_stage_snapshot()
		snap["series_wins"] = _series_wins.duplicate(true)
		return snap
	return _client_stage_snapshot.duplicate(true)


func get_seats_metadata() -> Dictionary:
	var merged: Dictionary = {}
	var roster_seats: Dictionary = _roster.get("seats", {})
	var snap_seats: Dictionary = {}
	if _is_host_authoritative and _match_manager != null:
		snap_seats = _match_manager.get_match_stats().to_dict().get("seats", {})
	else:
		snap_seats = _client_stage_snapshot.get("seats", {})

	for seat_id: String in NetworkManager.SEAT_IDS:
		var r_entry: Dictionary = (roster_seats.get(seat_id, {}) as Dictionary).duplicate(true)
		var s_entry: Dictionary = (snap_seats.get(seat_id, {}) as Dictionary).duplicate(true)
		if r_entry.is_empty() and s_entry.is_empty():
			continue
		var combined: Dictionary = s_entry.duplicate(true)
		for k: Variant in r_entry.keys():
			combined[k] = r_entry[k]
		var disp: String = str(r_entry.get("display_name", r_entry.get("name", s_entry.get("display_name", "")))).strip_edges()
		if not disp.is_empty():
			combined["name"] = disp
			combined["display_name"] = disp
			combined["player_name"] = disp
		var is_bot_val: bool = bool(r_entry.get("is_bot", s_entry.get("is_bot", true)))
		combined["is_bot"] = is_bot_val
		combined["is_human"] = not is_bot_val
		merged[seat_id] = combined
	return merged


func host_start_match(
	roster: Dictionary,
	host_locale: String = "en",
	questions_path: String = QuestionBank.DEFAULT_QUESTIONS_PATH
) -> Error:
	_roster = roster.duplicate(true)
	_is_host_authoritative = true
	_is_active = true
	_acted_humans.clear()
	_active_question.clear()
	_last_auction_summary.clear()
	_player_streaks.clear()
	_final_stats_dict.clear()
	_host_resolution_pause = 0.0
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE
	_sync_broadcast_accum = 0.0
	_last_winner_team = GameTypes.Team.NONE
	_last_end_reason = ""
	_last_final_turn = 1
	_match_end_broadcasted = false

	var alpha_roles: Array[int] = []
	for r: Variant in roster.get("alpha_roles", []):
		alpha_roles.append(int(r))
	var bravo_roles: Array[int] = []
	for r: Variant in roster.get("bravo_roles", []):
		bravo_roles.append(int(r))
	if alpha_roles.is_empty() or bravo_roles.is_empty():
		stop_match()
		return ERR_INVALID_PARAMETER
	var alpha_piece_ids: Array[String] = []
	for pid: Variant in roster.get("alpha_piece_ids", []):
		alpha_piece_ids.append(str(pid))
	var bravo_piece_ids: Array[String] = []
	for pid: Variant in roster.get("bravo_piece_ids", []):
		bravo_piece_ids.append(str(pid))
	var human_piece_ids: Array[String] = []
	for pid: Variant in roster.get("human_piece_ids", []):
		human_piece_ids.append(str(pid))

	var raw_settings: Dictionary = {}
	if roster.has("match_settings") and typeof(roster["match_settings"]) == TYPE_DICTIONARY:
		raw_settings = roster["match_settings"] as Dictionary
	elif _network_manager != null:
		raw_settings = _network_manager.get_match_settings()
	var match_settings: Dictionary = GameTypes.sanitize_match_settings(raw_settings)
	_roster["match_settings"] = match_settings.duplicate(true)
	roster["match_settings"] = match_settings.duplicate(true)
	_roster["series_wins"] = _series_wins.duplicate(true)
	roster["series_wins"] = _series_wins.duplicate(true)

	_match_manager = MatchManager.new()
	_bot_ai = LocalBotAI.new()
	var bot_acc: float = GameTypes.get_bot_accuracy_for_difficulty(int(match_settings["bot_difficulty"]))
	_bot_ai.configure_humans(human_piece_ids, bot_acc)

	_match_manager.phase_changed.connect(_on_host_phase_changed)
	_match_manager.turn_resolved.connect(_on_host_turn_resolved)
	_match_manager.match_ended.connect(_on_host_match_ended)
	_match_manager.captain_changed.connect(_on_host_captain_changed)
	_match_manager.captain_transfer_vote_updated.connect(_on_host_captain_vote_updated)
	_match_manager.surrender_vote_updated.connect(_on_host_surrender_vote_updated)
	_match_manager.team_signal_emitted.connect(_on_host_team_signal_emitted)
	_match_manager.auction_resolved.connect(_on_host_auction_resolved)
	_match_manager.piece_promoted.connect(_on_host_piece_promoted)
	_match_manager.king_escaped.connect(_on_host_king_escaped)

	var err: Error = _match_manager.start_match(alpha_roles, bravo_roles, host_locale, questions_path, match_settings, alpha_piece_ids, bravo_piece_ids)
	if err != OK:
		stop_match()
		return err

	if not _server_seen_question_ids.is_empty():
		_match_manager.get_question_bank().import_seen_question_ids(_server_seen_question_ids)
	if not _server_recent_question_ids.is_empty():
		_match_manager.get_question_bank().import_recent_question_ids(_server_recent_question_ids)
	_match_manager.get_question_bank().reset_decks(true)

	_match_manager.set_roster_metadata(roster.get("seats", {}))

	if _network_manager != null:
		_network_manager.set_in_match(true)

	var board_dict: Dictionary = _match_manager.get_board().to_dict()
	var dur: float = _match_manager.get_phase_duration(TurnResolver.TurnPhase.SELECTION)

	if _can_send_rpc():
		_rpc_match_started.rpc(roster, board_dict, dur)
	else:
		_apply_match_started(roster, board_dict, dur)

	_broadcast_state_sync()
	_bot_ai.on_phase_started(TurnResolver.TurnPhase.SELECTION, _match_manager)
	return OK


func process_host_tick(delta: float) -> void:
	if not _is_active:
		return

	if not _is_host_authoritative or _match_manager == null:
		_phase_time_remaining = maxf(0.0, _phase_time_remaining - maxf(0.0, delta))
		return

	var current_phase: int = _match_manager.get_phase()
	if current_phase == TurnResolver.TurnPhase.MATCH_OVER or current_phase == TurnResolver.TurnPhase.IDLE:
		return

	if _host_resolution_pause > 0.0:
		_host_resolution_pause = maxf(0.0, _host_resolution_pause - maxf(0.0, delta))
		_phase_time_remaining = _host_resolution_pause
		if _host_resolution_pause <= 0.0:
			_finish_host_resolution_pause()
		return

	var bot_events: Array[Dictionary] = _bot_ai.tick(delta, _match_manager)
	for ev: Dictionary in bot_events:
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "bishop_support":
			var bishop_id: String = str(ev.get("bishop_id", ""))
			var ally_id: String = str(ev.get("ally_id", ""))
			var res: Dictionary = ev.get("result", {})
			_broadcast_bishop_support(bishop_id, ally_id, res.get("eliminated_indices", []))
		elif ev_type == "bot_answer" and str(ev.get("question_type", "")) == "multiple_choice":
			var ans_val: Variant = ev.get("answer", null)
			if typeof(ans_val) == TYPE_INT or typeof(ans_val) == TYPE_FLOAT:
				_broadcast_teammate_mc_hint(str(ev.get("piece_id", "")), int(ev.get("team", GameTypes.Team.NONE)), int(ans_val))

	var phase_before_tick: int = current_phase
	_match_manager.tick(delta)
	current_phase = _match_manager.get_phase()
	if _host_resolution_pause > 0.0 or current_phase == TurnResolver.TurnPhase.MATCH_OVER:
		return

	if current_phase == phase_before_tick:
		if current_phase == TurnResolver.TurnPhase.AUCTION:
			if _match_manager.has_all_auction_bids() and _bot_ai.all_bots_ready(current_phase):
				_match_manager.resolve_auction()
				return
		elif current_phase == TurnResolver.TurnPhase.SELECTION and _match_manager.get_current_act() == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL and _match_manager.has_all_risk_multipliers():
			_match_manager.advance_to_question_phase()
			return
		elif _all_active_humans_acted() and _bot_ai.all_bots_ready(current_phase):
			if current_phase == TurnResolver.TurnPhase.SELECTION:
				_match_manager.advance_to_question_phase()
				return
			elif current_phase == TurnResolver.TurnPhase.QUESTION and _match_manager.has_all_active_players_answered():
				_match_manager.resolve_current_turn()
				return
			elif current_phase == TurnResolver.TurnPhase.FINAL_QUESTION and _match_manager.has_all_active_players_answered():
				_match_manager.resolve_final_question()
				return

	_phase_time_remaining = _match_manager.turn_resolver.phase_time_remaining
	_phase_duration = _match_manager.get_phase_duration(current_phase)

	_sync_broadcast_accum += delta
	if _sync_broadcast_accum >= SYNC_BROADCAST_INTERVAL:
		_sync_broadcast_accum = 0.0
		_broadcast_state_sync()


# --- Client Request API ---

func request_move(target_coord: Vector2i) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_move(1, target_coord)
		action_acknowledged.emit("move", bool(res.get("accepted", false)), str(res.get("reason", "")), target_coord)
		return
	if _can_send_rpc():
		_rpc_submit_move.rpc_id(1, target_coord.x, target_coord.y)


func request_castle() -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_castle(1)
		action_acknowledged.emit("castle", bool(res.get("accepted", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_submit_castle.rpc_id(1)


func request_king_escape(target_coord: Vector2i) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_king_escape(1, target_coord)
		action_acknowledged.emit("king_escape", bool(res.get("accepted", false)), str(res.get("reason", "")), target_coord)
		return
	if _can_send_rpc():
		_rpc_submit_king_escape.rpc_id(1, target_coord.x, target_coord.y)


func has_human_opponent() -> bool:
	var enemy_team: int = GameTypes.get_enemy_team(_my_team)
	var seats: Dictionary = get_seats_metadata()
	for seat_id: Variant in seats.keys():
		var entry: Dictionary = seats[seat_id] as Dictionary
		var s_team: int = int(entry.get("team", GameTypes.Team.BRAVO if str(seat_id).begins_with("bravo") else GameTypes.Team.ALPHA))
		if s_team != enemy_team:
			continue
		var is_bot_val: bool = bool(entry.get("is_bot", not bool(entry.get("is_human", false))))
		if not is_bot_val:
			return true
	var human_ids: Array = _roster.get("human_piece_ids", [])
	var enemy_prefix: String = "bravo_" if enemy_team == GameTypes.Team.BRAVO else "alpha_"
	for hid_v: Variant in human_ids:
		if str(hid_v).begins_with(enemy_prefix):
			return true
	return false


func request_pass() -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_pass(1)
		action_acknowledged.emit("pass", bool(res.get("accepted", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_submit_pass.rpc_id(1)


func request_bishop_support(ally_piece_id: String = "") -> void:
	if _is_host_authoritative:
		server_handle_bishop_support(1, ally_piece_id)
		return
	if _can_send_rpc():
		_rpc_request_bishop_support.rpc_id(1, ally_piece_id)


func request_knight_shield_pierce() -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_knight_shield_pierce(1)
		action_acknowledged.emit("knight_shield_pierce", bool(res.get("ok", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_activate_knight_shield_pierce.rpc_id(1)


func request_queen_critical_pressure() -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_queen_critical_pressure(1)
		action_acknowledged.emit("queen_critical_pressure", bool(res.get("ok", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_activate_queen_critical_pressure.rpc_id(1)


func request_piece_joker() -> void:
	if _is_host_authoritative:
		server_handle_piece_joker(1)
		return
	if _can_send_rpc():
		_rpc_use_piece_joker.rpc_id(1)


func can_local_piece_joker() -> bool:
	if _current_phase != TurnResolver.TurnPhase.QUESTION and _current_phase != TurnResolver.TurnPhase.FINAL_QUESTION:
		return false
	if _active_question.is_empty():
		return false
	var board: BoardState = get_display_board()
	if board == null:
		return false
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	if piece == null or piece.joker_cooldown > 0:
		return false
	if piece.role == GameTypes.PieceRole.PAWN and str(_active_question.get("type", "")) != "multiple_choice":
		return false
	return true


func get_local_joker_cooldown() -> int:
	var board: BoardState = get_display_board()
	if board == null:
		return 0
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	return piece.joker_cooldown if piece != null else 0


func get_match_settings() -> Dictionary:
	if _is_host_authoritative and _match_manager != null:
		return _match_manager.get_match_settings()
	var snap_settings: Variant = _client_stage_snapshot.get("match_settings", _roster.get("match_settings", {}))
	if typeof(snap_settings) == TYPE_DICTIONARY and not (snap_settings as Dictionary).is_empty():
		return GameTypes.sanitize_match_settings(snap_settings as Dictionary)
	return GameTypes.get_default_match_settings()


func request_answer(answer: Variant, response_time_ms: int, fair_play_flags: Dictionary = {}) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_answer(1, answer, response_time_ms, fair_play_flags)
		action_acknowledged.emit("answer", bool(res.get("accepted", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_submit_answer.rpc_id(1, answer, response_time_ms, fair_play_flags)


func request_tactical_tool(slot_idx: int) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_tactical_tool(1, slot_idx)
		action_acknowledged.emit("tactical_tool", bool(res.get("ok", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_use_tactical_tool.rpc_id(1, slot_idx)


func request_team_move_vote(target_piece_id: String, target_coord: Vector2i) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_team_move_vote(1, target_piece_id, target_coord)
		action_acknowledged.emit("team_vote", bool(res.get("accepted", false)), str(res.get("reason", "")), target_coord)
		return
	if _can_send_rpc():
		_rpc_submit_team_move_vote.rpc_id(1, target_piece_id, target_coord.x, target_coord.y)


func request_team_signal(signal_id: int) -> void:
	if _is_host_authoritative:
		server_handle_team_signal(1, signal_id)
		return
	if _can_send_rpc():
		_rpc_send_team_signal.rpc_id(1, signal_id)


func request_captain_transfer() -> void:
	if _is_host_authoritative:
		server_handle_captain_transfer(1)
		return
	if _can_send_rpc():
		_rpc_request_captain_transfer.rpc_id(1)


func request_captain_transfer_vote(agree: bool) -> void:
	if _is_host_authoritative:
		server_handle_captain_transfer_vote(1, agree)
		return
	if _can_send_rpc():
		_rpc_request_captain_transfer_vote.rpc_id(1, agree)


func request_surrender() -> void:
	if _is_host_authoritative:
		server_handle_surrender(1)
		return
	if _can_send_rpc():
		_rpc_request_surrender.rpc_id(1)


func request_surrender_vote(agree: bool) -> void:
	if _is_host_authoritative:
		server_handle_surrender_vote(1, agree)
		return
	if _can_send_rpc():
		_rpc_vote_surrender.rpc_id(1, agree)


func request_risk_multiplier(multiplier: int) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_risk_multiplier(1, multiplier)
		action_acknowledged.emit("risk", bool(res.get("accepted", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_submit_risk_multiplier.rpc_id(1, multiplier)


func request_auction_bid(bid_amount: int) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_auction_bid(1, bid_amount)
		action_acknowledged.emit("auction_bid", bool(res.get("accepted", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_submit_auction_bid.rpc_id(1, bid_amount)


func request_promotion_choice(chosen_role: int) -> void:
	if _is_host_authoritative:
		var res: Dictionary = server_handle_promotion_choice(1, chosen_role)
		action_acknowledged.emit("promotion", bool(res.get("accepted", false)), str(res.get("reason", "")), Vector2i(-1, -1))
		return
	if _can_send_rpc():
		_rpc_submit_promotion_choice.rpc_id(1, chosen_role)


func can_local_castle() -> bool:
	if _current_phase != TurnResolver.TurnPhase.SELECTION:
		return false
	var board: BoardState = get_display_board()
	if board == null or board.has_used_castling(_my_team):
		return false
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	if piece == null or piece.role != GameTypes.PieceRole.ROOK:
		return false
	return MoveRules.can_castle(board, _my_team, _my_piece_id)


func can_local_bishop_support() -> bool:
	if _current_phase != TurnResolver.TurnPhase.QUESTION:
		return false
	if _active_question.is_empty():
		return false
	if str(_active_question.get("type", "")) != "multiple_choice":
		return false
	if _active_question.has("eliminated_indices"):
		return false
	var board: BoardState = get_display_board()
	if board == null:
		return false
	for piece: BoardState.PieceState in board.get_team_pieces(_my_team):
		if piece.role == GameTypes.PieceRole.BISHOP and piece.ability_cooldown == 0:
			return true
	return false


func get_local_bishop_cooldown() -> int:
	var board: BoardState = get_display_board()
	if board == null:
		return 0
	for piece: BoardState.PieceState in board.get_team_pieces(_my_team):
		if piece.role == GameTypes.PieceRole.BISHOP:
			return piece.ability_cooldown
	return 0


func can_local_knight_shield_pierce() -> bool:
	if _current_phase != TurnResolver.TurnPhase.SELECTION:
		return false
	var board: BoardState = get_display_board()
	if board == null:
		return false
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	if piece == null or piece.role != GameTypes.PieceRole.KNIGHT:
		return false
	if piece.ability_cooldown > 0 or piece.shield_pierce_active:
		return false
	var m_len: int = int(get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
	var act: int = GameTypes.get_match_act(board.current_turn, m_len)
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		return GameTypes.get_act1_active_piece_id_for_rosters(
			board.current_turn,
			board.get_team_piece_ids(GameTypes.Team.ALPHA),
			board.get_team_piece_ids(GameTypes.Team.BRAVO),
			m_len
		) == _my_piece_id
	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return GameTypes.get_act2_active_piece_id_for_rosters(
			board.current_turn,
			board.get_team_piece_ids(GameTypes.Team.ALPHA),
			board.get_team_piece_ids(GameTypes.Team.BRAVO),
			m_len
		) == _my_piece_id
	return false


func is_local_knight_shield_pierce_active() -> bool:
	var board: BoardState = get_display_board()
	if board == null:
		return false
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	return piece != null and piece.role == GameTypes.PieceRole.KNIGHT and piece.shield_pierce_active


func get_local_knight_cooldown() -> int:
	var board: BoardState = get_display_board()
	if board == null:
		return 0
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	if piece != null and piece.role == GameTypes.PieceRole.KNIGHT:
		return piece.ability_cooldown
	return 0


func can_local_queen_critical_pressure() -> bool:
	if _current_phase != TurnResolver.TurnPhase.SELECTION and _current_phase != TurnResolver.TurnPhase.QUESTION:
		return false
	var board: BoardState = get_display_board()
	if board == null:
		return false
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	if piece == null or piece.role != GameTypes.PieceRole.QUEEN:
		return false
	if piece.ability_cooldown > 0 or piece.critical_pressure_active:
		return false
	var m_len: int = int(get_match_settings().get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
	var act: int = GameTypes.get_match_act(board.current_turn, m_len)
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		return GameTypes.get_act1_active_piece_id_for_rosters(
			board.current_turn,
			board.get_team_piece_ids(GameTypes.Team.ALPHA),
			board.get_team_piece_ids(GameTypes.Team.BRAVO),
			m_len
		) == _my_piece_id
	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return GameTypes.get_act2_active_piece_id_for_rosters(
			board.current_turn,
			board.get_team_piece_ids(GameTypes.Team.ALPHA),
			board.get_team_piece_ids(GameTypes.Team.BRAVO),
			m_len
		) == _my_piece_id
	return act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL


func is_local_queen_critical_pressure_active() -> bool:
	var board: BoardState = get_display_board()
	if board == null:
		return false
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	return piece != null and piece.role == GameTypes.PieceRole.QUEEN and piece.critical_pressure_active


func get_local_queen_cooldown() -> int:
	var board: BoardState = get_display_board()
	if board == null:
		return 0
	var piece: BoardState.PieceState = board.get_piece(_my_piece_id)
	if piece != null and piece.role == GameTypes.PieceRole.QUEEN:
		return piece.ability_cooldown
	return 0


# --- Server-Authoritative Handlers (Directly Testable) ---

func _ensure_resolution_pause_ended_before_action() -> void:
	if _host_resolution_pause > 0.0:
		_host_resolution_pause = 0.0
		_finish_host_resolution_pause()


func server_handle_move(sender_peer_id: int, target_coord: Vector2i) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	_ensure_resolution_pause_ended_before_action()

	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}

	var res: Dictionary = _match_manager.submit_move(piece_id, target_coord)
	if bool(res.get("accepted", false)):
		_acted_humans[piece_id] = true
	return res


func server_handle_castle(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	_ensure_resolution_pause_ended_before_action()

	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}

	var res: Dictionary = _match_manager.submit_castle(piece_id)
	if bool(res.get("accepted", false)):
		_acted_humans[piece_id] = true
	return res


func server_handle_king_escape(sender_peer_id: int, target_coord: Vector2i) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	_ensure_resolution_pause_ended_before_action()

	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}

	var res: Dictionary = _match_manager.execute_king_escape(piece_id, target_coord)
	if bool(res.get("accepted", false)):
		_broadcast_state_sync()
	return res


func server_handle_pass(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	_ensure_resolution_pause_ended_before_action()

	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}

	var res: Dictionary = _match_manager.submit_pass(piece_id)
	if bool(res.get("accepted", false)):
		_acted_humans[piece_id] = true
	return res


func server_handle_bishop_support(sender_peer_id: int, ally_piece_id: String = "") -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}

	var requester_piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if requester_piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}

	var board: BoardState = _match_manager.get_board()
	var requester_piece: BoardState.PieceState = board.get_piece(requester_piece_id)
	if requester_piece == null:
		return {"ok": false, "reason": "unknown_piece"}

	var target_ally_id: String = ally_piece_id if not ally_piece_id.is_empty() else requester_piece_id
	var bishop_id: String = ""
	if requester_piece.role == GameTypes.PieceRole.BISHOP and requester_piece.ability_cooldown == 0:
		bishop_id = requester_piece_id
	else:
		for ally: BoardState.PieceState in board.get_team_pieces(requester_piece.team):
			if ally.role == GameTypes.PieceRole.BISHOP and ally.ability_cooldown == 0:
				bishop_id = ally.piece_id
				break

	if bishop_id.is_empty():
		return {"ok": false, "reason": "no_available_bishop"}

	var res: Dictionary = _match_manager.use_bishop_support(bishop_id, target_ally_id)
	if bool(res.get("ok", false)):
		_broadcast_bishop_support(bishop_id, target_ally_id, res.get("eliminated_indices", []))
	return res


func server_handle_knight_shield_pierce(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.activate_knight_shield_pierce(piece_id)
	if bool(res.get("ok", false)):
		_broadcast_state_sync()
	return res


func server_handle_queen_critical_pressure(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.activate_queen_critical_pressure(piece_id)
	if bool(res.get("ok", false)):
		_broadcast_state_sync()
	return res


func server_handle_piece_joker(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.use_piece_joker(piece_id)
	if not bool(res.get("ok", false)):
		return res
	var joker_kind: String = str(res.get("joker", ""))
	if joker_kind == "knight_swap":
		var seats: Dictionary = _roster.get("seats", {})
		var seat: Dictionary = seats.get(piece_id, {})
		var p_loc: String = str(seat.get("locale", _match_manager.active_locale))
		var swapped_q: Dictionary = res.get("question_payload", {}) as Dictionary
		var q_id: String = str(swapped_q.get("id", ""))
		var loc_q: Dictionary = _match_manager.get_question_bank().get_localized_question(q_id, p_loc) if not q_id.is_empty() else swapped_q
		var auc_sum: Dictionary = _match_manager.get_last_auction_summary()
		if not loc_q.is_empty() and not auc_sum.is_empty():
			loc_q["auction_summary"] = auc_sum
		res["question_payload"] = loc_q
		_phase_duration = _match_manager._current_question_duration
		_phase_time_remaining = _match_manager.turn_resolver.phase_time_remaining
	elif joker_kind == "rook_time_shield":
		_phase_duration = _match_manager._current_question_duration
		_phase_time_remaining = _match_manager.turn_resolver.phase_time_remaining
	_broadcast_joker_applied(piece_id, res, sender_peer_id)
	_broadcast_state_sync()
	return res


func server_handle_answer(sender_peer_id: int, answer: Variant, response_time_ms: int, fair_play_flags: Dictionary = {}) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}

	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}

	var max_ms: int = int(roundf(_match_manager.get_phase_duration(_match_manager.get_phase()) * 1000.0))
	var clamped_ms: int = clampi(response_time_ms, 0, maxi(1000, max_ms))
	var res: Dictionary = _match_manager.submit_answer(piece_id, answer, clamped_ms, fair_play_flags)
	if bool(res.get("accepted", false)):
		_acted_humans[piece_id] = true
		if not bool(res.get("answer_invalidated", false)) and (typeof(answer) == TYPE_INT or typeof(answer) == TYPE_FLOAT):
			var p_obj: BoardState.PieceState = _match_manager.get_board().get_piece(piece_id)
			var q_d: Dictionary = _match_manager.get_assigned_question(piece_id)
			if p_obj != null and str(q_d.get("type", "")) == "multiple_choice":
				_broadcast_teammate_mc_hint(piece_id, p_obj.team, int(answer))
	return res


func server_handle_tactical_tool(sender_peer_id: int, slot_idx: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.use_tactical_tool(piece_id, slot_idx)
	if bool(res.get("ok", false)):
		if _can_send_rpc():
			if sender_peer_id == 1:
				tactical_tool_applied.emit(piece_id, res)
			else:
				_rpc_tactical_tool_applied.rpc_id(sender_peer_id, piece_id, res)
		else:
			tactical_tool_applied.emit(piece_id, res)
		_broadcast_state_sync()
	return res


func server_handle_risk_multiplier(sender_peer_id: int, multiplier: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	_ensure_resolution_pause_ended_before_action()
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.submit_risk_multiplier(piece_id, multiplier)
	if bool(res.get("accepted", false)):
		var submitted_team: int = int(res.get("team", GameTypes.Team.NONE))
		var prefix: String = "alpha_" if submitted_team == GameTypes.Team.ALPHA else ("bravo_" if submitted_team == GameTypes.Team.BRAVO else "")
		for h_id: Variant in _roster.get("human_piece_ids", []):
			var hs: String = str(h_id)
			if not prefix.is_empty() and hs.begins_with(prefix):
				_acted_humans[hs] = true
		var all_human_teams_locked: bool = true
		for h_team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			var t_prefix: String = "alpha_" if h_team == GameTypes.Team.ALPHA else "bravo_"
			var team_has_human: bool = false
			for h_id2: Variant in _roster.get("human_piece_ids", []):
				if str(h_id2).begins_with(t_prefix):
					team_has_human = true
					break
			if team_has_human and _match_manager.get_team_risk_multiplier(h_team) <= 0:
				all_human_teams_locked = false
				break
		if all_human_teams_locked and _bot_ai != null:
			_bot_ai.flush_risk_selections(_match_manager)
		if _match_manager.has_all_risk_multipliers() and _match_manager.get_phase() == TurnResolver.TurnPhase.SELECTION:
			_match_manager.advance_to_question_phase()
		else:
			_broadcast_state_sync()
	return res


func server_handle_auction_bid(sender_peer_id: int, bid_amount: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.submit_auction_bid(piece_id, bid_amount)
	if bool(res.get("accepted", false)):
		_acted_humans[piece_id] = true
		_broadcast_state_sync()
	return res


func server_handle_promotion_choice(sender_peer_id: int, chosen_role: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}
	return _match_manager.submit_promotion_choice(piece_id, chosen_role)


func server_handle_surrender(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	if _match_manager.get_phase() == TurnResolver.TurnPhase.MATCH_OVER:
		var board_dict: Dictionary = _match_manager.get_board().to_dict()
		if _can_send_rpc():
			if sender_peer_id == 1:
				_apply_match_ended(_last_winner_team, _last_end_reason, _last_final_turn, board_dict, _final_stats_dict)
			else:
				_rpc_match_ended.rpc_id(sender_peer_id, _last_winner_team, _last_end_reason, _last_final_turn, board_dict, _final_stats_dict)
		else:
			_apply_match_ended(_last_winner_team, _last_end_reason, _last_final_turn, board_dict, _final_stats_dict)
		return {"ok": true, "already_over": true}
	return _match_manager.request_surrender(piece_id)


func server_handle_surrender_vote(sender_peer_id: int, agree: bool) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	return _match_manager.vote_surrender(piece_id, agree)


func server_handle_team_move_vote(sender_peer_id: int, target_piece_id: String, target_coord: Vector2i) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"accepted": false, "reason": "not_host"}
	_ensure_resolution_pause_ended_before_action()
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"accepted": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.submit_team_move_vote(piece_id, target_piece_id, target_coord)
	if bool(res.get("accepted", false)):
		_acted_humans[piece_id] = true
		var team: int = _match_manager.get_active_attacking_team()
		_broadcast_team_votes(team, _match_manager.get_team_move_votes(), _match_manager.get_locked_stage_action())
	return res


func server_handle_team_signal(sender_peer_id: int, signal_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	return _match_manager.send_team_signal(piece_id, signal_id)


func server_handle_captain_transfer(sender_peer_id: int) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.request_captain_transfer(piece_id)
	if bool(res.get("ok", false)):
		if bool(res.get("transferred", false)):
			_broadcast_state_sync()
		else:
			var team: int = int(res.get("team", GameTypes.Team.ALPHA))
			var vote_count: int = int(res.get("vote_count", 1))
			if _can_send_rpc():
				_rpc_captain_transfer_vote_updated.rpc(team, piece_id, vote_count)
			else:
				captain_transfer_vote_updated.emit(team, piece_id, vote_count)
	return res


func server_handle_captain_transfer_vote(sender_peer_id: int, agree: bool) -> Dictionary:
	if not _is_host_authoritative or _match_manager == null:
		return {"ok": false, "reason": "not_host"}
	var piece_id: String = _get_piece_id_for_peer(sender_peer_id)
	if piece_id.is_empty():
		return {"ok": false, "reason": "unknown_peer"}
	var res: Dictionary = _match_manager.vote_captain_transfer(piece_id, agree)
	if bool(res.get("ok", false)) and bool(res.get("transferred", false)):
		_broadcast_state_sync()
	return res


func server_handle_disconnect_takeover(peer_id: int, piece_id: String, player_name: String) -> void:
	if not _is_host_authoritative or not _is_active:
		return

	var peer_to_piece: Dictionary = _roster.get("peer_to_piece", {})
	var piece_to_peer: Dictionary = _roster.get("piece_to_peer", {})
	peer_to_piece.erase(peer_id)
	piece_to_peer.erase(piece_id)
	_roster["peer_to_piece"] = peer_to_piece
	_roster["piece_to_peer"] = piece_to_peer

	var human_ids: Array = _roster.get("human_piece_ids", [])
	human_ids.erase(piece_id)
	_roster["human_piece_ids"] = human_ids

	var seats: Dictionary = _roster.get("seats", {})
	if seats.has(piece_id):
		var seat: Dictionary = seats[piece_id]
		seat["peer_id"] = 0
		seat["is_bot"] = true
		seat["is_human"] = false
		seats[piece_id] = seat
		_roster["seats"] = seats

	_acted_humans.erase(piece_id)
	if _bot_ai != null:
		_bot_ai.set_piece_controlled_by_bot(piece_id, _match_manager)
	if _match_manager != null:
		_match_manager.set_roster_metadata(seats)

	if _can_send_rpc():
		_rpc_bot_takeover.rpc(piece_id, player_name)
	else:
		bot_takeover_notice.emit(piece_id, player_name)
	_broadcast_state_sync()


func server_handle_reconnect_restore(new_peer_id: int, piece_id: String, player_name: String) -> Dictionary:
	if not _is_host_authoritative or not _is_active or _match_manager == null:
		return {"ok": false, "reason": "not_active"}

	var peer_to_piece: Dictionary = _roster.get("peer_to_piece", {})
	var piece_to_peer: Dictionary = _roster.get("piece_to_peer", {})
	var old_peer: int = int(piece_to_peer.get(piece_id, 0))
	if old_peer > 0:
		peer_to_piece.erase(old_peer)
	peer_to_piece[new_peer_id] = piece_id
	piece_to_peer[piece_id] = new_peer_id
	_roster["peer_to_piece"] = peer_to_piece
	_roster["piece_to_peer"] = piece_to_peer

	var human_ids: Array = _roster.get("human_piece_ids", [])
	if not (piece_id in human_ids):
		human_ids.append(piece_id)
	_roster["human_piece_ids"] = human_ids

	var seats: Dictionary = _roster.get("seats", {})
	if seats.has(piece_id):
		var seat: Dictionary = seats[piece_id] as Dictionary
		seat["peer_id"] = new_peer_id
		seat["is_bot"] = false
		seat["is_human"] = true
		seat["name"] = player_name
		seat["display_name"] = player_name
		seat["player_name"] = player_name
		seats[piece_id] = seat
		_roster["seats"] = seats

	if _bot_ai != null:
		_bot_ai.set_piece_controlled_by_human(piece_id)
	_match_manager.set_roster_metadata(seats)

	var board_dict: Dictionary = _match_manager.get_board().to_dict()
	var stage_snap: Dictionary = _match_manager.get_stage_snapshot()
	var phase: int = _current_phase
	var remaining: float = 0.0 if phase == TurnResolver.TurnPhase.MATCH_OVER else _phase_time_remaining
	var dur: float = _phase_duration
	var active_q: Dictionary = {}
	if phase == TurnResolver.TurnPhase.QUESTION:
		active_q = _match_manager.get_assigned_question(piece_id)
		var auc_sum: Dictionary = _match_manager.get_last_auction_summary()
		if not active_q.is_empty() and not auc_sum.is_empty():
			active_q["auction_summary"] = auc_sum
	if not active_q.is_empty():
		active_q = sanitize_client_question_payload(active_q)
	if phase == TurnResolver.TurnPhase.MATCH_OVER and _final_stats_dict.is_empty():
		_final_stats_dict = _match_manager.get_match_stats().to_dict()

	var reconnect_payload: Dictionary = {
		"roster": _roster.duplicate(true),
		"my_piece_id": piece_id,
		"player_name": player_name,
		"board_dict": board_dict,
		"stage_snapshot": stage_snap,
		"phase": phase,
		"remaining": remaining,
		"duration": dur,
		"active_question": active_q,
		"last_auction_summary": _match_manager.get_last_auction_summary(),
		"player_streaks": _match_manager.get_player_streaks(),
		"series_wins": _series_wins.duplicate(true),
		"winner_team": _match_manager.get_winner_team(),
		"end_reason": _last_end_reason,
		"final_turn": _match_manager.get_board().current_turn,
		"final_stats_dict": _final_stats_dict.duplicate(true),
	}

	if _can_send_rpc():
		if new_peer_id > 1:
			_rpc_reconnect_snapshot.rpc_id(new_peer_id, reconnect_payload)
		_rpc_peer_seat_restored.rpc(piece_id, player_name, seats)
	else:
		player_reconnected.emit(piece_id, player_name)
	_broadcast_state_sync()

	return {"ok": true, "piece_id": piece_id, "payload": reconnect_payload}


func request_rematch() -> void:
	if _is_host_authoritative:
		server_handle_rematch(1)
		return
	if _can_send_rpc():
		_rpc_request_rematch.rpc_id(1)


func request_return_to_lobby() -> void:
	if _is_host_authoritative:
		server_handle_return_to_lobby(1)
		return
	if _can_send_rpc():
		_rpc_request_return_to_lobby.rpc_id(1)


func _is_server_authority() -> bool:
	return _is_host_authoritative or (_network_manager != null and _network_manager.is_host())


func server_handle_rematch(sender_peer_id: int) -> Dictionary:
	if not _is_server_authority() or _network_manager == null:
		return {"ok": false, "reason": "not_host"}
	if not _network_manager.is_room_owner(sender_peer_id):
		return {"ok": false, "reason": "not_room_owner"}

	var locale: String = _match_manager.active_locale if _match_manager != null else "en"
	_capture_server_question_history()
	stop_match(false)
	_network_manager.reset_room_for_rematch()
	var fresh_roster: Dictionary = _network_manager.build_final_match_roster()
	var err: Error = host_start_match(fresh_roster, locale)
	return {"ok": err == OK, "error": err}


func server_handle_return_to_lobby(sender_peer_id: int) -> Dictionary:
	if not _is_server_authority() or _network_manager == null:
		return {"ok": false, "reason": "not_host"}
	if not _network_manager.is_room_owner(sender_peer_id):
		return {"ok": false, "reason": "not_room_owner"}

	_capture_server_question_history()
	stop_match(true)
	_network_manager.reset_room_for_rematch()
	if _can_send_rpc():
		_rpc_returned_to_lobby.rpc()
	else:
		returned_to_lobby.emit()
	return {"ok": true}


func _on_player_reconnected_mid_match(new_peer_id: int, piece_id: String, player_name: String) -> void:
	server_handle_reconnect_restore(new_peer_id, piece_id, player_name)


# --- Host Event Callbacks ---

func _on_player_disconnected_mid_match(peer_id: int, piece_id: String, player_name: String) -> void:
	server_handle_disconnect_takeover(peer_id, piece_id, player_name)


func _on_host_phase_changed(new_phase: int, duration: float) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return

	if _host_resolution_pause > 0.0:
		_post_resolution_phase = new_phase
		return

	if new_phase == TurnResolver.TurnPhase.RESOLUTION:
		return

	_acted_humans.clear()
	_current_phase = new_phase
	_phase_duration = duration
	_phase_time_remaining = duration

	if new_phase == TurnResolver.TurnPhase.SELECTION:
		_active_question.clear()
		_last_auction_summary.clear()
		if _bot_ai != null:
			_bot_ai.on_phase_started(new_phase, _match_manager)
		_broadcast_state_sync()
	elif new_phase == TurnResolver.TurnPhase.AUCTION:
		if _bot_ai != null:
			_bot_ai.on_phase_started(new_phase, _match_manager)
		_broadcast_state_sync()
	elif new_phase == TurnResolver.TurnPhase.PROMOTION:
		_broadcast_state_sync()
	elif new_phase == TurnResolver.TurnPhase.QUESTION:
		if _bot_ai != null:
			_bot_ai.on_phase_started(new_phase, _match_manager)
		_broadcast_state_sync()
		_send_questions_to_humans(false)
	elif new_phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		if _bot_ai != null:
			_bot_ai.on_phase_started(new_phase, _match_manager)
		_broadcast_state_sync()
		_send_questions_to_humans(true)


func _on_host_turn_resolved(summary: Dictionary) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return

	var reveal_data: Dictionary = summary.get("reveal_data", {})
	var res_dur: float = (
		GameTypes.REVEAL_CARD_DURATION_SECONDS
		if not str(reveal_data.get("question_id", "")).is_empty()
		else float(GameTypes.RESOLUTION_PHASE_SECONDS)
	)
	_host_resolution_pause = res_dur
	var next_p: int = int(summary.get("next_phase", _match_manager.get_phase()))
	if next_p == TurnResolver.TurnPhase.RESOLUTION or next_p == TurnResolver.TurnPhase.IDLE:
		next_p = TurnResolver.TurnPhase.SELECTION
	_post_resolution_phase = next_p
	_current_phase = TurnResolver.TurnPhase.RESOLUTION
	_phase_duration = res_dur
	_phase_time_remaining = _host_resolution_pause

	var board_dict: Dictionary = _match_manager.get_board().to_dict()
	var next_stage_snap: Dictionary = _match_manager.get_stage_snapshot()
	next_stage_snap["series_wins"] = _series_wins.duplicate(true)
	if _can_send_rpc():
		_rpc_turn_resolution.rpc(summary, board_dict, _post_resolution_phase, next_stage_snap)
	else:
		_apply_turn_resolution(summary, board_dict, _post_resolution_phase, next_stage_snap)


func _finish_host_resolution_pause() -> void:
	if _match_manager == null:
		return
	if _match_manager.get_phase() == TurnResolver.TurnPhase.MATCH_OVER:
		var reason: String = _last_end_reason if not _last_end_reason.is_empty() else "score_victory"
		_on_host_match_ended(_match_manager.get_winner_team(), reason)
		return
	var next_phase: int = _post_resolution_phase
	if next_phase == TurnResolver.TurnPhase.IDLE or next_phase == TurnResolver.TurnPhase.RESOLUTION:
		next_phase = _match_manager.get_phase()
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE
	if _match_manager.get_locked_stage_action().is_empty():
		_acted_humans.clear()
	_current_phase = next_phase
	_phase_duration = _match_manager.get_phase_duration(next_phase)
	_phase_time_remaining = _match_manager.turn_resolver.phase_time_remaining

	if _bot_ai != null and (next_phase == TurnResolver.TurnPhase.SELECTION or next_phase == TurnResolver.TurnPhase.FINAL_QUESTION):
		_bot_ai.on_phase_started(next_phase, _match_manager)

	_broadcast_state_sync()
	if next_phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		_send_questions_to_humans(true)


func _on_host_match_ended(winner_team: int, reason: String) -> void:
	if not _is_host_authoritative or _match_manager == null:
		return
	_capture_server_question_history()

	_host_resolution_pause = 0.0
	_post_resolution_phase = TurnResolver.TurnPhase.IDLE
	_current_phase = TurnResolver.TurnPhase.MATCH_OVER
	_phase_time_remaining = 0.0
	_phase_duration = 0.0
	var final_turn: int = _match_manager.get_board().current_turn
	var board_dict: Dictionary = _match_manager.get_board().to_dict()
	var stats_dict: Dictionary = _match_manager.get_match_stats().to_dict()
	if not _match_end_broadcasted:
		_match_end_broadcasted = true
		if winner_team == GameTypes.Team.ALPHA or winner_team == GameTypes.Team.BRAVO:
			_series_wins[winner_team] = int(_series_wins.get(winner_team, 0)) + 1
	stats_dict["series_wins"] = _series_wins.duplicate(true)
	_last_winner_team = winner_team
	_last_end_reason = reason
	_last_final_turn = final_turn
	_final_stats_dict = stats_dict.duplicate(true)

	if _can_send_rpc():
		_rpc_match_ended.rpc(winner_team, reason, final_turn, board_dict, stats_dict)
	else:
		_apply_match_ended(winner_team, reason, final_turn, board_dict, stats_dict)
	_broadcast_state_sync()


# --- Host -> Client Broadcast Helpers ---

func _broadcast_state_sync() -> void:
	if _match_manager == null:
		return
	var board: BoardState = _match_manager.get_board()
	var board_dict: Dictionary = board.to_dict()
	var stage_snap: Dictionary = _match_manager.get_stage_snapshot()
	stage_snap["series_wins"] = _series_wins.duplicate(true)
	var phase: int = _current_phase
	if phase == TurnResolver.TurnPhase.MATCH_OVER:
		var fin_seats: Variant = _final_stats_dict.get("seats", {})
		if typeof(fin_seats) != TYPE_DICTIONARY or (fin_seats as Dictionary).is_empty():
			_final_stats_dict = _match_manager.get_match_stats().to_dict()
			_final_stats_dict["series_wins"] = _series_wins.duplicate(true)
		stage_snap["final_stats_dict"] = _final_stats_dict.duplicate(true)
		stage_snap["end_reason"] = _last_end_reason
		stage_snap["winner_team"] = _last_winner_team
		stage_snap["final_turn"] = _last_final_turn
	var remaining: float = _phase_time_remaining
	var dur: float = _phase_duration
	var turn_num: int = board.current_turn

	if _can_send_rpc():
		_rpc_sync_state.rpc(phase, remaining, dur, turn_num, board_dict, stage_snap)
	else:
		_apply_state_sync(phase, remaining, dur, turn_num, board_dict, stage_snap)


func _send_questions_to_humans(is_final: bool) -> void:
	if _match_manager == null:
		return

	var peer_to_piece: Dictionary = _roster.get("peer_to_piece", {})
	var seats: Dictionary = _roster.get("seats", {})
	var bank: QuestionBank = _match_manager.get_question_bank()

	for raw_peer: Variant in peer_to_piece.keys():
		var peer_id: int = int(raw_peer)
		var piece_id: String = str(peer_to_piece[raw_peer])
		var seat: Dictionary = seats.get(piece_id, {})
		var player_locale: String = str(seat.get("locale", _match_manager.active_locale))

		var base_payload: Dictionary = (
			_match_manager.get_final_question_payload()
			if is_final
			else _match_manager.get_assigned_question(piece_id)
		)
		var localized_payload: Dictionary = {}
		if not base_payload.is_empty():
			var q_id: String = str(base_payload.get("id", ""))
			localized_payload = bank.get_localized_question(q_id, player_locale)
			if base_payload.has("eliminated_indices"):
				localized_payload["eliminated_indices"] = (base_payload["eliminated_indices"] as Array).duplicate()
			if base_payload.has("remaining_indices"):
				localized_payload["remaining_indices"] = (base_payload["remaining_indices"] as Array).duplicate()
			if not is_final:
				var auc_sum: Dictionary = _match_manager.get_last_auction_summary()
				if not auc_sum.is_empty():
					localized_payload["auction_summary"] = auc_sum

		if localized_payload.is_empty():
			_acted_humans[piece_id] = true
		else:
			localized_payload = sanitize_client_question_payload(localized_payload)

		if _can_send_rpc():
			if peer_id == 1:
				_apply_question_received(localized_payload, is_final)
			else:
				_rpc_receive_question.rpc_id(peer_id, localized_payload, is_final)
		elif peer_id == 1:
			_apply_question_received(localized_payload, is_final)


func _broadcast_bishop_support(bishop_id: String, ally_piece_id: String, eliminated_indices: Array) -> void:
	if _can_send_rpc():
		_rpc_bishop_support_applied.rpc(bishop_id, ally_piece_id, eliminated_indices)
	else:
		_apply_bishop_support(bishop_id, ally_piece_id, eliminated_indices)


func _broadcast_joker_applied(piece_id: String, result: Dictionary, target_peer_id: int) -> void:
	if not _can_send_rpc():
		_apply_joker_applied(piece_id, result)
		return
	var joker_kind: String = str(result.get("joker", ""))
	if joker_kind == "queen_gambit":
		_rpc_joker_applied.rpc(piece_id, result)
	elif target_peer_id == 1:
		_apply_joker_applied(piece_id, result)
	elif target_peer_id > 1:
		_rpc_joker_applied.rpc_id(target_peer_id, piece_id, result)


func _broadcast_teammate_mc_hint(piece_id: String, team: int, option_index: int) -> void:
	if _match_manager != null and _match_manager.get_board().get_team_pieces(team).size() <= 1:
		return
	var target_peers: Array[int] = get_same_team_peers(team)
	if not _can_send_rpc():
		if team == _my_team and piece_id != _my_piece_id:
			teammate_mc_hint_received.emit(piece_id, option_index)
		return
	for peer_id: int in target_peers:
		if peer_id == 1:
			if team == _my_team and piece_id != _my_piece_id:
				teammate_mc_hint_received.emit(piece_id, option_index)
		elif peer_id > 1:
			_rpc_teammate_mc_hint.rpc_id(peer_id, piece_id, option_index)


# --- Client RPC Receivers & State Applicators ---

@rpc("authority", "call_local", "reliable")
func _rpc_match_started(roster: Dictionary, board_dict: Dictionary, selection_duration: float) -> void:
	_apply_match_started(roster, board_dict, selection_duration)


func _apply_match_started(roster: Dictionary, board_dict: Dictionary, selection_duration: float) -> void:
	_roster = roster.duplicate(true)
	_is_active = true
	_current_phase = TurnResolver.TurnPhase.SELECTION
	_phase_duration = selection_duration
	_phase_time_remaining = selection_duration
	_active_question.clear()
	_last_auction_summary.clear()
	_player_streaks.clear()
	if roster.has("series_wins"):
		_apply_series_wins_dict(roster["series_wins"])
	_client_board.apply_dict(board_dict)

	var local_peer: int = _get_local_peer_id()
	var peer_to_piece: Dictionary = _roster.get("peer_to_piece", {})
	_my_piece_id = str(peer_to_piece.get(local_peer, "alpha_0"))
	_my_team = GameTypes.Team.BRAVO if _my_piece_id.begins_with("bravo") else GameTypes.Team.ALPHA

	online_match_started.emit(_roster, _my_piece_id, _my_team)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_state(phase: int, remaining: float, dur: float, turn_num: int, board_dict: Dictionary, stage_snap: Dictionary = {}) -> void:
	_apply_state_sync(phase, remaining, dur, turn_num, board_dict, stage_snap)


func _apply_state_sync(phase: int, remaining: float, dur: float, turn_num: int, board_dict: Dictionary, stage_snap: Dictionary = {}) -> void:
	if not _is_host_authoritative:
		_client_board.apply_dict(board_dict)
	if not stage_snap.is_empty():
		_client_stage_snapshot = stage_snap.duplicate(true)
		if stage_snap.has("series_wins"):
			_apply_series_wins_dict(stage_snap["series_wins"])
		if stage_snap.has("final_stats_dict") and typeof(stage_snap["final_stats_dict"]) == TYPE_DICTIONARY:
			var incoming_fin: Dictionary = stage_snap["final_stats_dict"] as Dictionary
			var incoming_seats: Variant = incoming_fin.get("seats", {})
			if typeof(incoming_seats) == TYPE_DICTIONARY and not (incoming_seats as Dictionary).is_empty():
				_final_stats_dict = incoming_fin.duplicate(true)
		if phase == TurnResolver.TurnPhase.MATCH_OVER:
			if stage_snap.has("end_reason"):
				_last_end_reason = str(stage_snap["end_reason"])
			if stage_snap.has("winner_team"):
				_last_winner_team = int(stage_snap["winner_team"])
			if stage_snap.has("final_turn"):
				_last_final_turn = int(stage_snap["final_turn"])
		if stage_snap.has("player_streaks") and typeof(stage_snap["player_streaks"]) == TYPE_DICTIONARY:
			_player_streaks = (stage_snap["player_streaks"] as Dictionary).duplicate()
		if stage_snap.has("last_auction_summary") and typeof(stage_snap["last_auction_summary"]) == TYPE_DICTIONARY:
			_last_auction_summary = (stage_snap["last_auction_summary"] as Dictionary).duplicate(true)
		elif phase in [TurnResolver.TurnPhase.SELECTION, TurnResolver.TurnPhase.RESOLUTION, TurnResolver.TurnPhase.MATCH_OVER]:
			_last_auction_summary.clear()
		stage_snapshot_updated.emit(_client_stage_snapshot)
	elif phase in [TurnResolver.TurnPhase.SELECTION, TurnResolver.TurnPhase.RESOLUTION, TurnResolver.TurnPhase.MATCH_OVER]:
		_last_auction_summary.clear()
	_current_phase = phase
	_phase_time_remaining = remaining
	_phase_duration = dur
	state_synced.emit(phase, remaining, dur, turn_num)


@rpc("authority", "call_local", "reliable")
func _rpc_receive_question(payload: Dictionary, is_final: bool) -> void:
	_apply_question_received(payload, is_final)


func _apply_question_received(payload: Dictionary, is_final: bool) -> void:
	_active_question = sanitize_client_question_payload(payload)
	if not is_final and not _active_question.is_empty():
		if _active_question.has("auction_summary") and typeof(_active_question["auction_summary"]) == TYPE_DICTIONARY:
			_last_auction_summary = (_active_question["auction_summary"] as Dictionary).duplicate(true)
		elif not _last_auction_summary.is_empty():
			_active_question["auction_summary"] = _last_auction_summary.duplicate(true)
	var can_bishop: bool = (not is_final) and can_local_bishop_support()
	question_received.emit(_active_question, is_final, can_bishop)


@rpc("authority", "call_local", "reliable")
func _rpc_bishop_support_applied(bishop_id: String, ally_piece_id: String, eliminated_indices: Array) -> void:
	_apply_bishop_support(bishop_id, ally_piece_id, eliminated_indices)


func _apply_bishop_support(bishop_id: String, ally_piece_id: String, eliminated_indices: Array) -> void:
	if ally_piece_id == _my_piece_id and not _active_question.is_empty():
		_active_question["eliminated_indices"] = eliminated_indices.duplicate()
	bishop_support_applied.emit(bishop_id, ally_piece_id, eliminated_indices)


@rpc("authority", "call_local", "reliable")
func _rpc_turn_resolution(summary: Dictionary, board_dict: Dictionary, next_phase: int, next_stage_snap: Dictionary = {}) -> void:
	_apply_turn_resolution(summary, board_dict, next_phase, next_stage_snap)


func _apply_turn_resolution(summary: Dictionary, board_dict: Dictionary, next_phase: int, next_stage_snap: Dictionary = {}) -> void:
	if not _is_host_authoritative:
		_client_board.apply_dict(board_dict)
		if not next_stage_snap.is_empty():
			_client_stage_snapshot = next_stage_snap.duplicate(true)
			if next_stage_snap.has("series_wins"):
				_apply_series_wins_dict(next_stage_snap["series_wins"])
		if summary.has("team_scores") and typeof(summary["team_scores"]) == TYPE_DICTIONARY:
			_client_stage_snapshot["team_scores"] = (summary["team_scores"] as Dictionary).duplicate(true)
		if summary.has("player_streaks") and typeof(summary["player_streaks"]) == TYPE_DICTIONARY:
			_player_streaks = (summary["player_streaks"] as Dictionary).duplicate()
			_client_stage_snapshot["player_streaks"] = _player_streaks.duplicate()
	var reveal_data: Dictionary = summary.get("reveal_data", {})
	var res_dur: float = (
		GameTypes.REVEAL_CARD_DURATION_SECONDS
		if not str(reveal_data.get("question_id", "")).is_empty()
		else float(GameTypes.RESOLUTION_PHASE_SECONDS)
	)
	_current_phase = TurnResolver.TurnPhase.RESOLUTION
	_phase_duration = res_dur
	_phase_time_remaining = res_dur
	_active_question.clear()
	_last_auction_summary.clear()
	turn_resolution_received.emit(summary, next_phase)


@rpc("authority", "call_local", "reliable")
func _rpc_match_ended(winner_team: int, reason: String, final_turn: int, board_dict: Dictionary, stats_dict: Dictionary = {}) -> void:
	_apply_match_ended(winner_team, reason, final_turn, board_dict, stats_dict)


func _apply_match_ended(winner_team: int, reason: String, final_turn: int, board_dict: Dictionary, stats_dict: Dictionary = {}) -> void:
	if not _is_host_authoritative:
		_client_board.apply_dict(board_dict)
	_last_winner_team = winner_team
	_last_end_reason = reason
	_last_final_turn = final_turn
	var incoming_seats: Variant = stats_dict.get("seats", {})
	if typeof(incoming_seats) == TYPE_DICTIONARY and not (incoming_seats as Dictionary).is_empty():
		_final_stats_dict = stats_dict.duplicate(true)
	if stats_dict.has("series_wins"):
		_apply_series_wins_dict(stats_dict["series_wins"])
	_phase_time_remaining = 0.0
	_current_phase = TurnResolver.TurnPhase.MATCH_OVER
	online_match_ended.emit(winner_team, reason, final_turn)


@rpc("authority", "call_local", "reliable")
func _rpc_bot_takeover(piece_id: String, player_name: String) -> void:
	bot_takeover_notice.emit(piece_id, player_name)


@rpc("authority", "call_local", "reliable")
func _rpc_action_ack(action_type: String, accepted: bool, reason: String, tx: int, ty: int) -> void:
	action_acknowledged.emit(action_type, accepted, reason, Vector2i(tx, ty))


# --- Client -> Host RPCs ---

@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_move(tx: int, ty: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_move(sender_id, Vector2i(tx, ty))
	_send_ack(sender_id, "move", bool(res.get("accepted", false)), str(res.get("reason", "")), tx, ty)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_castle() -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_castle(sender_id)
	_send_ack(sender_id, "castle", bool(res.get("accepted", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_king_escape(tx: int, ty: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_king_escape(sender_id, Vector2i(tx, ty))
	_send_ack(sender_id, "king_escape", bool(res.get("accepted", false)), str(res.get("reason", "")), tx, ty)


func _on_host_king_escaped(team: int, old_coord: Vector2i, new_coord: Vector2i) -> void:
	if _can_send_rpc():
		_rpc_king_escaped.rpc(team, old_coord.x, old_coord.y, new_coord.x, new_coord.y)
	else:
		king_escaped.emit(team, old_coord, new_coord)


@rpc("authority", "call_local", "reliable")
func _rpc_king_escaped(team: int, ox: int, oy: int, nx: int, ny: int) -> void:
	king_escaped.emit(team, Vector2i(ox, oy), Vector2i(nx, ny))


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_pass() -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_pass(sender_id)
	_send_ack(sender_id, "pass", bool(res.get("accepted", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_bishop_support(ally_piece_id: String) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	server_handle_bishop_support(sender_id, ally_piece_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_activate_knight_shield_pierce() -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_knight_shield_pierce(sender_id)
	_send_ack(sender_id, "knight_shield_pierce", bool(res.get("ok", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_activate_queen_critical_pressure() -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_queen_critical_pressure(sender_id)
	_send_ack(sender_id, "queen_critical_pressure", bool(res.get("ok", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_use_piece_joker() -> void:
	if not _is_host_authoritative:
		return
	server_handle_piece_joker(_get_rpc_sender_id())


@rpc("authority", "call_local", "reliable")
func _rpc_joker_applied(piece_id: String, result: Dictionary) -> void:
	_apply_joker_applied(piece_id, result)


func _apply_joker_applied(piece_id: String, result: Dictionary) -> void:
	var joker_kind: String = str(result.get("joker", ""))
	if piece_id == _my_piece_id:
		if joker_kind == "knight_swap" and result.has("question_payload"):
			_active_question = (result["question_payload"] as Dictionary).duplicate(true)
			_phase_duration = float(result.get("duration", _phase_duration))
			_phase_time_remaining = float(result.get("time_remaining", _phase_time_remaining))
		elif joker_kind == "rook_time_shield":
			_phase_duration = float(result.get("duration", _phase_duration))
			_phase_time_remaining = float(result.get("time_remaining", _phase_time_remaining))
	elif joker_kind == "queen_gambit" and int(result.get("enemy_team", GameTypes.Team.NONE)) == _my_team:
		var cap_sec: float = float(result.get("enemy_time_cap", _phase_time_remaining))
		_phase_time_remaining = minf(_phase_time_remaining, cap_sec)
	piece_joker_applied.emit(piece_id, result)


@rpc("authority", "call_local", "reliable")
func _rpc_teammate_mc_hint(piece_id: String, option_index: int) -> void:
	if piece_id != _my_piece_id:
		teammate_mc_hint_received.emit(piece_id, option_index)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_answer(answer: Variant, response_time_ms: int, fair_play_flags: Dictionary = {}) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_answer(sender_id, answer, response_time_ms, fair_play_flags)
	_send_ack(sender_id, "answer", bool(res.get("accepted", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_use_tactical_tool(slot_idx: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_tactical_tool(sender_id, slot_idx)
	_send_ack(sender_id, "tactical_tool", bool(res.get("ok", false)), str(res.get("reason", "")), -1, -1)


@rpc("authority", "call_local", "reliable")
func _rpc_tactical_tool_applied(piece_id: String, result: Dictionary) -> void:
	tactical_tool_applied.emit(piece_id, result)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_team_move_vote(target_piece_id: String, tx: int, ty: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_team_move_vote(sender_id, target_piece_id, Vector2i(tx, ty))
	_send_ack(sender_id, "team_vote", bool(res.get("accepted", false)), str(res.get("reason", "")), tx, ty)


@rpc("any_peer", "call_local", "reliable")
func _rpc_send_team_signal(signal_id: int) -> void:
	if not _is_host_authoritative:
		return
	server_handle_team_signal(_get_rpc_sender_id(), signal_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_captain_transfer() -> void:
	if not _is_host_authoritative:
		return
	server_handle_captain_transfer(_get_rpc_sender_id())


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_captain_transfer_vote(agree: bool) -> void:
	if not _is_host_authoritative:
		return
	server_handle_captain_transfer_vote(_get_rpc_sender_id(), agree)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_surrender() -> void:
	if not _is_host_authoritative:
		return
	server_handle_surrender(_get_rpc_sender_id())


@rpc("any_peer", "call_local", "reliable")
func _rpc_vote_surrender(agree: bool) -> void:
	if not _is_host_authoritative:
		return
	server_handle_surrender_vote(_get_rpc_sender_id(), agree)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_risk_multiplier(multiplier: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_risk_multiplier(sender_id, multiplier)
	_send_ack(sender_id, "risk", bool(res.get("accepted", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_auction_bid(bid_amount: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_auction_bid(sender_id, bid_amount)
	_send_ack(sender_id, "auction_bid", bool(res.get("accepted", false)), str(res.get("reason", "")), -1, -1)


@rpc("any_peer", "call_local", "reliable")
func _rpc_submit_promotion_choice(chosen_role: int) -> void:
	if not _is_host_authoritative:
		return
	var sender_id: int = _get_rpc_sender_id()
	var res: Dictionary = server_handle_promotion_choice(sender_id, chosen_role)
	_send_ack(sender_id, "promotion", bool(res.get("accepted", false)), str(res.get("reason", "")), -1, -1)


func _on_host_auction_resolved(result: Dictionary) -> void:
	_last_auction_summary = result.duplicate(true)
	if _can_send_rpc():
		_rpc_auction_resolved.rpc(result)
	else:
		auction_resolved.emit(result)


func _on_host_piece_promoted(piece_id: String, new_role: int) -> void:
	var seats: Dictionary = _roster.get("seats", {})
	if seats.has(piece_id):
		var seat: Dictionary = seats[piece_id] as Dictionary
		seat["role"] = new_role
		seats[piece_id] = seat
		_roster["seats"] = seats
	if _can_send_rpc():
		_rpc_piece_promoted.rpc(piece_id, new_role)
	else:
		piece_promoted.emit(piece_id, new_role)
	_broadcast_state_sync()


@rpc("authority", "call_local", "reliable")
func _rpc_auction_resolved(result: Dictionary) -> void:
	_last_auction_summary = result.duplicate(true)
	auction_resolved.emit(result)


@rpc("authority", "call_local", "reliable")
func _rpc_piece_promoted(piece_id: String, new_role: int) -> void:
	var seats: Dictionary = _roster.get("seats", {})
	if seats.has(piece_id):
		var seat: Dictionary = seats[piece_id] as Dictionary
		seat["role"] = new_role
		seats[piece_id] = seat
		_roster["seats"] = seats
	piece_promoted.emit(piece_id, new_role)


func _on_host_captain_changed(team: int, new_captain_id: String, reason: String) -> void:
	if _can_send_rpc():
		_rpc_captain_updated.rpc(team, new_captain_id, reason)
	else:
		captain_updated.emit(team, new_captain_id, reason)


func _on_host_surrender_vote_updated(team: int, state: Dictionary) -> void:
	if _can_send_rpc():
		_rpc_surrender_vote_updated.rpc(team, state)
	else:
		surrender_vote_updated.emit(team, state)


func _on_host_captain_vote_updated(team: int, state: Dictionary) -> void:
	if _can_send_rpc():
		_rpc_captain_vote_state_updated.rpc(team, state)
	else:
		captain_vote_state_updated.emit(team, state)
	if str(state.get("status", "")) == "approved":
		_broadcast_state_sync()


func get_same_team_peers(team: int) -> Array[int]:
	var peers: Array[int] = []
	var prefix: String = "alpha_" if team == GameTypes.Team.ALPHA else ("bravo_" if team == GameTypes.Team.BRAVO else "")
	if prefix.is_empty():
		return peers
	var peer_to_piece: Dictionary = _roster.get("peer_to_piece", {})
	for raw_peer: Variant in peer_to_piece.keys():
		var piece_id: String = str(peer_to_piece[raw_peer])
		if piece_id.begins_with(prefix):
			peers.append(int(raw_peer))
	return peers


func _on_host_team_signal_emitted(team: int, piece_id: String, signal_id: int) -> void:
	var target_peers: Array[int] = get_same_team_peers(team)
	if not _can_send_rpc():
		if team == _my_team or target_peers.is_empty():
			team_signal_received.emit(team, piece_id, signal_id)
		return
	for peer_id: int in target_peers:
		if peer_id == 1:
			if team == _my_team:
				team_signal_received.emit(team, piece_id, signal_id)
		elif peer_id > 1:
			_rpc_team_signal_received.rpc_id(peer_id, team, piece_id, signal_id)


func _broadcast_team_votes(team: int, votes: Dictionary, locked_action: Dictionary) -> void:
	if _can_send_rpc():
		_rpc_team_votes_updated.rpc(team, votes, locked_action)
	else:
		team_votes_updated.emit(team, votes, locked_action)


@rpc("authority", "call_local", "reliable")
func _rpc_team_votes_updated(team: int, votes: Dictionary, locked_action: Dictionary) -> void:
	if team == _my_team:
		team_votes_updated.emit(team, votes, locked_action)


@rpc("authority", "call_local", "reliable")
func _rpc_team_signal_received(team: int, piece_id: String, signal_id: int) -> void:
	if team == _my_team:
		team_signal_received.emit(team, piece_id, signal_id)


@rpc("authority", "call_local", "reliable")
func _rpc_captain_updated(team: int, new_captain_id: String, reason: String) -> void:
	if _client_stage_snapshot.is_empty():
		_client_stage_snapshot = {}
	var caps: Dictionary = (_client_stage_snapshot.get("team_captains", {}) as Dictionary).duplicate()
	caps[team] = new_captain_id
	_client_stage_snapshot["team_captains"] = caps
	captain_updated.emit(team, new_captain_id, reason)


@rpc("authority", "call_local", "reliable")
func _rpc_captain_transfer_vote_updated(team: int, voter_piece_id: String, vote_count: int) -> void:
	if team == _my_team:
		captain_transfer_vote_updated.emit(team, voter_piece_id, vote_count)


@rpc("authority", "call_local", "reliable")
func _rpc_peer_seat_restored(piece_id: String, player_name: String, seats_dict: Dictionary) -> void:
	if not _is_host_authoritative:
		if not seats_dict.is_empty():
			_roster["seats"] = seats_dict.duplicate(true)
			if not _client_stage_snapshot.is_empty():
				var snap_seats: Dictionary = (_client_stage_snapshot.get("seats", {}) as Dictionary).duplicate(true)
				if seats_dict.has(piece_id):
					var r_seat: Dictionary = seats_dict[piece_id] as Dictionary
					var s_seat: Dictionary = (snap_seats.get(piece_id, {}) as Dictionary).duplicate(true)
					s_seat["display_name"] = player_name
					s_seat["name"] = player_name
					s_seat["player_name"] = player_name
					s_seat["is_bot"] = false
					s_seat["is_human"] = true
					if r_seat.has("role"):
						s_seat["role"] = r_seat["role"]
					snap_seats[piece_id] = s_seat
					_client_stage_snapshot["seats"] = snap_seats
	player_reconnected.emit(piece_id, player_name)


@rpc("authority", "call_local", "reliable")
func _rpc_surrender_vote_updated(team: int, state: Dictionary) -> void:
	if team == _my_team:
		surrender_vote_updated.emit(team, state)


@rpc("authority", "call_local", "reliable")
func _rpc_captain_vote_state_updated(team: int, state: Dictionary) -> void:
	if not _is_active:
		return
	if team == _my_team:
		captain_vote_state_updated.emit(team, state)


@rpc("authority", "reliable")
func _rpc_reconnect_snapshot(payload: Dictionary) -> void:
	apply_reconnect_snapshot(payload)


func apply_reconnect_snapshot(payload: Dictionary) -> void:
	_roster = (payload.get("roster", {}) as Dictionary).duplicate(true)
	_is_active = true
	_my_piece_id = str(payload.get("my_piece_id", "alpha_0"))
	_my_team = GameTypes.Team.BRAVO if _my_piece_id.begins_with("bravo") else GameTypes.Team.ALPHA
	var restored_name: String = str(payload.get("player_name", "")).strip_edges()

	var r_seats: Dictionary = (_roster.get("seats", {}) as Dictionary).duplicate(true)
	if r_seats.has(_my_piece_id):
		var my_r_seat: Dictionary = r_seats[_my_piece_id] as Dictionary
		if restored_name.is_empty():
			restored_name = str(my_r_seat.get("name", my_r_seat.get("display_name", ""))).strip_edges()
		my_r_seat["is_bot"] = false
		my_r_seat["is_human"] = true
		if not restored_name.is_empty():
			my_r_seat["name"] = restored_name
			my_r_seat["display_name"] = restored_name
			my_r_seat["player_name"] = restored_name
		r_seats[_my_piece_id] = my_r_seat
		_roster["seats"] = r_seats

	_client_board.apply_dict(payload.get("board_dict", {}))
	var stage_snap: Dictionary = (payload.get("stage_snapshot", {}) as Dictionary).duplicate(true)
	var s_seats: Dictionary = (stage_snap.get("seats", {}) as Dictionary).duplicate(true)
	if s_seats.has(_my_piece_id):
		var my_s_seat: Dictionary = s_seats[_my_piece_id] as Dictionary
		my_s_seat["is_bot"] = false
		my_s_seat["is_human"] = true
		if not restored_name.is_empty():
			my_s_seat["display_name"] = restored_name
			my_s_seat["name"] = restored_name
			my_s_seat["player_name"] = restored_name
		s_seats[_my_piece_id] = my_s_seat
		stage_snap["seats"] = s_seats
	_client_stage_snapshot = stage_snap
	_current_phase = int(payload.get("phase", TurnResolver.TurnPhase.SELECTION))
	_phase_time_remaining = float(payload.get("remaining", 0.0))
	_phase_duration = float(payload.get("duration", float(GameTypes.SELECTION_PHASE_SECONDS)))
	_active_question = (payload.get("active_question", {}) as Dictionary).duplicate(true)
	var raw_auc: Variant = payload.get("last_auction_summary", stage_snap.get("last_auction_summary", {}))
	_last_auction_summary = (raw_auc as Dictionary).duplicate(true) if typeof(raw_auc) == TYPE_DICTIONARY else {}
	var raw_streaks: Variant = payload.get("player_streaks", stage_snap.get("player_streaks", {}))
	_player_streaks = (raw_streaks as Dictionary).duplicate() if typeof(raw_streaks) == TYPE_DICTIONARY else {}
	if payload.has("series_wins"):
		_apply_series_wins_dict(payload["series_wins"])
	elif stage_snap.has("series_wins"):
		_apply_series_wins_dict(stage_snap["series_wins"])
	if _current_phase == TurnResolver.TurnPhase.QUESTION and not _active_question.is_empty() and not _last_auction_summary.is_empty() and not _active_question.has("auction_summary"):
		_active_question["auction_summary"] = _last_auction_summary.duplicate(true)

	if _current_phase == TurnResolver.TurnPhase.MATCH_OVER:
		_phase_time_remaining = 0.0
		_last_winner_team = int(payload.get("winner_team", stage_snap.get("winner_team", GameTypes.Team.NONE)))
		_last_end_reason = str(payload.get("end_reason", ""))
		_last_final_turn = int(payload.get("final_turn", _client_board.current_turn))
		var fin_stats: Variant = payload.get("final_stats_dict", {})
		if typeof(fin_stats) == TYPE_DICTIONARY:
			_final_stats_dict = (fin_stats as Dictionary).duplicate(true)

	online_match_started.emit(_roster, _my_piece_id, _my_team)
	if not stage_snap.is_empty():
		stage_snapshot_updated.emit(stage_snap)
	state_synced.emit(_current_phase, _phase_time_remaining, _phase_duration, _client_board.current_turn)
	if _current_phase == TurnResolver.TurnPhase.MATCH_OVER:
		online_match_ended.emit(_last_winner_team, _last_end_reason, _last_final_turn)
	elif _current_phase == TurnResolver.TurnPhase.QUESTION and not _active_question.is_empty():
		question_received.emit(_active_question, false, can_local_bishop_support())
	player_reconnected.emit(_my_piece_id, restored_name)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_rematch() -> void:
	if not _is_server_authority():
		return
	server_handle_rematch(_get_rpc_sender_id())


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_return_to_lobby() -> void:
	if not _is_server_authority():
		return
	server_handle_return_to_lobby(_get_rpc_sender_id())


@rpc("authority", "call_local", "reliable")
func _rpc_returned_to_lobby() -> void:
	stop_match(true)
	returned_to_lobby.emit()


# --- Internal Helpers ---

func _send_ack(peer_id: int, action_type: String, accepted: bool, reason: String, tx: int, ty: int) -> void:
	if _can_send_rpc():
		if peer_id == 1:
			action_acknowledged.emit(action_type, accepted, reason, Vector2i(tx, ty))
		else:
			_rpc_action_ack.rpc_id(peer_id, action_type, accepted, reason, tx, ty)


func _all_active_humans_acted() -> bool:
	var human_ids: Array = _roster.get("human_piece_ids", [])
	if _match_manager != null and _match_manager.get_phase() == TurnResolver.TurnPhase.SELECTION:
		var act: int = _match_manager.get_current_act()
		if act == GameTypes.MatchAct.ACT_1_OPENING:
			var active_pid: String = _match_manager.get_active_piece_id()
			if active_pid in human_ids:
				return _acted_humans.has(active_pid)
			return true
		elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			var active_pid2: String = _match_manager.get_active_piece_id()
			if active_pid2 in human_ids:
				return _acted_humans.has(active_pid2)
			return true
		elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			if _match_manager.has_all_risk_multipliers():
				return true
			for h_team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
				var t_prefix: String = "alpha_" if h_team == GameTypes.Team.ALPHA else "bravo_"
				var team_has_human: bool = false
				for h_id: Variant in human_ids:
					if str(h_id).begins_with(t_prefix):
						team_has_human = true
						break
				if team_has_human and _match_manager.get_team_risk_multiplier(h_team) <= 0:
					return false
			return true
		elif act == GameTypes.MatchAct.OVERTIME:
			return true

	for pid: Variant in human_ids:
		if not _acted_humans.has(str(pid)):
			return false
	return true


func _get_piece_id_for_peer(peer_id: int) -> String:
	var peer_to_piece: Dictionary = _roster.get("peer_to_piece", {})
	if peer_to_piece.has(peer_id):
		return str(peer_to_piece[peer_id])
	if peer_to_piece.has(str(peer_id)):
		return str(peer_to_piece[str(peer_id)])
	return ""


func _get_rpc_sender_id() -> int:
	if is_inside_tree() and multiplayer != null:
		var sid: int = multiplayer.get_remote_sender_id()
		return sid if sid > 0 else 1
	return 1


func _get_local_peer_id() -> int:
	if _network_manager != null:
		return _network_manager.get_local_peer_id()
	if _is_host_authoritative:
		return 1
	if is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1


func _can_send_rpc() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer()
