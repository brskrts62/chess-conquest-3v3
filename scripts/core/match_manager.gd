class_name MatchManager
extends RefCounted
## Authoritative LoreConquest v3.0 Match Orchestrator.
## Full 32-piece FIDE chess, quiet moves free, captures trigger General Knowledge
## duels (with Parry defense), Armageddon clock-time auctions on Rook/Queen/Center/LastBreath,
## Blitz/Rapid/Classic chess clocks (tick ONLY in SELECTION), team-mode rotation +
## collaborative duels, draw offers, resign, and 3 basic tactical doctrine tools.

signal phase_changed(new_phase: int, duration_seconds: float)
signal turn_resolved(turn_summary: Dictionary)
signal match_ended(winner_team: int, reason: String)
signal auction_started(auction_state: Dictionary)
signal auction_resolved(result: Dictionary)
signal duel_started(duel_state: Dictionary)
signal duel_question_updated(duel_state: Dictionary)
signal promotion_requested(piece_id: String, team: int)
signal piece_promoted(piece_id: String, new_role: int)
signal quiet_move_executed(move_info: Dictionary)
signal draw_offer_received(from_team: int, from_seat_id: String)
signal draw_offer_cleared()
signal clocks_updated(alpha_sec: float, bravo_sec: float)
signal team_signal_emitted(team: int, seat_id: String, signal_id: int)

enum TurnPhase {
	SELECTION = 0,
	AUCTION = 1,
	QUESTION = 2,
	PROMOTION = 3,
	RESOLUTION = 4,
	MATCH_OVER = 5,
}

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")

const REVEAL_DURATION_SECONDS: float = 3.5

var board: BoardState = BoardState.new()
var question_bank: QuestionBank = QuestionBank.new()
var match_stats: MatchStats = MatchStats.new()

var active_locale: String = "tr"
var winner_team: int = GameTypes.Team.NONE
var end_reason: String = ""
var match_settings: Dictionary = GameTypes.get_default_match_settings()

var time_control_preset: int = GameTypes.TimeControlPreset.RAPID_10_0
var team_clocks: Dictionary = {
	GameTypes.Team.ALPHA: 600.0,
	GameTypes.Team.BRAVO: 600.0,
}
var clock_increment_sec: float = 0.0

var seats: Dictionary = {}
var team_seat_order: Dictionary = {
	GameTypes.Team.ALPHA: [],
	GameTypes.Team.BRAVO: [],
}
var team_seat_cursor: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}
var _human_seat_ids: Array[String] = []

var _phase: int = TurnPhase.SELECTION
var _phase_time_remaining: float = 0.0
var _auction_time_remaining: float = 0.0
var _auction_state: Dictionary = {}
var _last_auction_summary: Dictionary = {}

var _pending_duel: Dictionary = {}
var _duel_elapsed: float = 0.0
var _team_deadlines: Dictionary = {
	GameTypes.Team.ALPHA: 10.0,
	GameTypes.Team.BRAVO: 10.0,
}
var _submitted_answers: Dictionary = {}
var _eliminated_indices_by_team: Dictionary = {
	GameTypes.Team.ALPHA: [],
	GameTypes.Team.BRAVO: [],
}
var _hint_text_by_team: Dictionary = {
	GameTypes.Team.ALPHA: "",
	GameTypes.Team.BRAVO: "",
}
var _used_question_ids: Dictionary = {}
var _used_topic_keys: Dictionary = {}
var _iron_defense_team: int = GameTypes.Team.NONE
var _counter_strike_team: int = GameTypes.Team.NONE
var _shield_seal_teams: Dictionary = {}
var _silenced_teams: Dictionary = {}
var _double_answer_teams: Dictionary = {}
var _plunder_teams: Dictionary = {}
var _gambit_teams: Dictionary = {}
var _tempo_cuts_by_team: Dictionary = {}
var _numeric_range_by_team: Dictionary = {}
var _doctrine_effects_log: Array[Dictionary] = []

var _pending_promotion: Dictionary = {}
var _pending_draw_offer: Dictionary = {}
var _tactical_charges: Dictionary = {}
var _last_turn_summary: Dictionary = {}
var _player_streaks: Dictionary = {}


func apply_match_settings(settings: Dictionary) -> void:
	match_settings = GameTypes.sanitize_match_settings(settings)
	time_control_preset = int(match_settings.get("time_control", GameTypes.TimeControlPreset.RAPID_10_0))
	clock_increment_sec = GameTypes.get_time_control_increment_seconds(time_control_preset)


func get_match_settings() -> Dictionary:
	return match_settings.duplicate(true)


func get_time_control_preset() -> int:
	return time_control_preset


func get_bot_difficulty() -> int:
	return int(match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM))


func get_question_timer_preset() -> int:
	return int(match_settings.get("question_timer", GameTypes.QuestionTimerPreset.STANDARD))


func start_match(
	alpha_roles: Array[int] = [],
	bravo_roles: Array[int] = [],
	questions_path: String = QuestionBank.DEFAULT_QUESTIONS_PATH,
	locale: String = "tr",
	alpha_seat_ids: Array[String] = [],
	bravo_seat_ids: Array[String] = [],
	_board_seed: int = 0
) -> Error:
	active_locale = question_bank.resolve_locale(locale)
	var err: Error = question_bank.load_from_file(questions_path)
	if err != OK:
		return err

	question_bank.reset_match_used_questions()
	question_bank.reset_decks(true)
	_used_question_ids.clear()
	_used_topic_keys.clear()
	_clear_all_buffers()

	time_control_preset = int(match_settings.get("time_control", GameTypes.TimeControlPreset.RAPID_10_0))
	var base_sec: float = GameTypes.get_time_control_base_seconds(time_control_preset)
	clock_increment_sec = GameTypes.get_time_control_increment_seconds(time_control_preset)
	team_clocks = {
		GameTypes.Team.ALPHA: base_sec,
		GameTypes.Team.BRAVO: base_sec,
	}

	board = BoardState.new()
	ChessEngine.setup_standard_position(board)

	# Configure player seats (separate from 32 board pieces)
	seats.clear()
	team_seat_order = {
		GameTypes.Team.ALPHA: [],
		GameTypes.Team.BRAVO: [],
	}
	team_seat_cursor = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_tactical_charges.clear()
	_player_streaks.clear()

	var default_role: Array[int] = [GameTypes.PieceRole.QUEEN]
	var resolved_a_roles: Array[int] = alpha_roles if not alpha_roles.is_empty() else default_role
	var resolved_b_roles: Array[int] = bravo_roles if not bravo_roles.is_empty() else default_role

	for i: int in range(mini(resolved_a_roles.size(), GameTypes.MAX_TEAM_SIZE)):
		var sid: String = alpha_seat_ids[i] if alpha_seat_ids.size() == resolved_a_roles.size() else ("alpha_%d" % i)
		_register_seat(sid, GameTypes.Team.ALPHA, resolved_a_roles[i], "Alpha %d" % (i + 1), true)
	for i: int in range(mini(resolved_b_roles.size(), GameTypes.MAX_TEAM_SIZE)):
		var sid: String = bravo_seat_ids[i] if bravo_seat_ids.size() == resolved_b_roles.size() else ("bravo_%d" % i)
		_register_seat(sid, GameTypes.Team.BRAVO, resolved_b_roles[i], "Bravo %d" % (i + 1), true)

	match_stats.reset(null, seats)
	winner_team = GameTypes.Team.NONE
	end_reason = ""
	_enter_phase(TurnPhase.SELECTION, base_sec)
	clocks_updated.emit(float(team_clocks[GameTypes.Team.ALPHA]), float(team_clocks[GameTypes.Team.BRAVO]))
	return OK


func _register_seat(seat_id: String, team: int, doctrine_role: int, display_name: String, is_bot: bool) -> void:
	seats[seat_id] = {
		"seat_id": seat_id,
		"piece_id": seat_id,
		"team": team,
		"role": doctrine_role,
		"display_name": display_name,
		"name": display_name,
		"is_bot": is_bot,
		"is_human": not is_bot,
	}
	(team_seat_order[team] as Array).append(seat_id)
	_tactical_charges[seat_id] = [
		GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT,
		GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT,
		GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT,
	]
	_player_streaks[seat_id] = 0


func set_human_pieces(seat_ids: Array[String]) -> void:
	_human_seat_ids = seat_ids.duplicate()
	for sid: String in seats.keys():
		var is_h: bool = sid in _human_seat_ids
		var entry: Dictionary = seats[sid]
		entry["is_human"] = is_h
		entry["is_bot"] = not is_h
		seats[sid] = entry
	match_stats.apply_roster_metadata(seats)


func set_roster_metadata(roster_seats: Dictionary) -> void:
	for sid: String in roster_seats.keys():
		if not seats.has(sid):
			continue
		var src: Dictionary = roster_seats[sid] as Dictionary
		var dst: Dictionary = seats[sid]
		if src.has("name"):
			dst["display_name"] = str(src["name"])
			dst["name"] = str(src["name"])
		if src.has("display_name"):
			dst["display_name"] = str(src["display_name"])
			dst["name"] = str(src["display_name"])
		if src.has("role"):
			dst["role"] = int(src["role"])
		if src.has("is_bot"):
			dst["is_bot"] = bool(src["is_bot"])
			dst["is_human"] = not bool(src["is_bot"])
		seats[sid] = dst
	match_stats.apply_roster_metadata(seats)


func _clear_all_buffers() -> void:
	_auction_state.clear()
	_last_auction_summary.clear()
	_pending_duel.clear()
	_submitted_answers.clear()
	_eliminated_indices_by_team = {GameTypes.Team.ALPHA: [], GameTypes.Team.BRAVO: []}
	_hint_text_by_team = {GameTypes.Team.ALPHA: "", GameTypes.Team.BRAVO: ""}
	_pending_promotion.clear()
	_pending_draw_offer.clear()
	_last_turn_summary.clear()
	_duel_elapsed = 0.0
	_auction_time_remaining = 0.0


func get_phase() -> int:
	return _phase


func get_board() -> BoardState:
	return board


func get_question_bank() -> QuestionBank:
	return question_bank


func get_match_stats() -> MatchStats:
	return match_stats


func get_winner_team() -> int:
	return winner_team


func get_end_reason() -> String:
	return end_reason


func get_active_team() -> int:
	return board.side_to_move


func get_active_seat_id() -> String:
	var team: int = get_active_team()
	var order: Array = team_seat_order.get(team, [])
	if order.is_empty():
		return "alpha_0" if team == GameTypes.Team.ALPHA else "bravo_0"
	var idx: int = int(team_seat_cursor.get(team, 0)) % order.size()
	return str(order[idx])


func get_seat_team(seat_id: String) -> int:
	if seats.has(seat_id):
		return int((seats[seat_id] as Dictionary).get("team", GameTypes.Team.NONE))
	if seat_id.begins_with("alpha"):
		return GameTypes.Team.ALPHA
	if seat_id.begins_with("bravo"):
		return GameTypes.Team.BRAVO
	return GameTypes.Team.NONE


func get_team_seat_ids(team: int) -> Array[String]:
	var out: Array[String] = []
	for sid: Variant in team_seat_order.get(team, []):
		out.append(str(sid))
	return out


func get_all_seat_ids() -> Array[String]:
	var out: Array[String] = []
	out.append_array(get_team_seat_ids(GameTypes.Team.ALPHA))
	out.append_array(get_team_seat_ids(GameTypes.Team.BRAVO))
	return out


func get_team_clock(team: int) -> float:
	return maxf(0.0, float(team_clocks.get(team, 0.0)))


func get_team_clocks() -> Dictionary:
	return {
		GameTypes.Team.ALPHA: get_team_clock(GameTypes.Team.ALPHA),
		GameTypes.Team.BRAVO: get_team_clock(GameTypes.Team.BRAVO),
	}


func get_material_totals() -> Dictionary:
	return ChessEngine.get_material_totals(board)


func is_in_check(team: int) -> bool:
	return ChessEngine.is_in_check(board, team)


func get_pending_duel() -> Dictionary:
	return _pending_duel.duplicate(true)


func get_pending_promotion() -> Dictionary:
	return _pending_promotion.duplicate(true)


func get_pending_draw_offer() -> Dictionary:
	return _pending_draw_offer.duplicate(true)


func get_last_auction_summary() -> Dictionary:
	return _last_auction_summary.duplicate(true)


func get_last_turn_summary() -> Dictionary:
	return _last_turn_summary.duplicate(true)


func get_player_streaks() -> Dictionary:
	return _player_streaks.duplicate(true)


func get_duel_elapsed() -> float:
	return _duel_elapsed


func get_team_duel_deadline(team: int) -> float:
	return float(_team_deadlines.get(team, 10.0))


func get_team_duel_time_remaining(team: int) -> float:
	return maxf(0.0, get_team_duel_deadline(team) - _duel_elapsed)


func get_phase_time_remaining() -> float:
	match _phase:
		TurnPhase.SELECTION:
			return get_team_clock(get_active_team())
		TurnPhase.AUCTION:
			return maxf(0.0, _auction_time_remaining)
		TurnPhase.QUESTION:
			var max_dl: float = maxf(get_team_duel_deadline(GameTypes.Team.ALPHA), get_team_duel_deadline(GameTypes.Team.BRAVO))
			return maxf(0.0, max_dl - _duel_elapsed)
		TurnPhase.RESOLUTION:
			return maxf(0.0, _phase_time_remaining)
	return 0.0


func get_phase_total_duration() -> float:
	match _phase:
		TurnPhase.SELECTION:
			return GameTypes.get_time_control_base_seconds(time_control_preset)
		TurnPhase.AUCTION:
			return float(GameTypes.AUCTION_PHASE_SECONDS)
		TurnPhase.QUESTION:
			return maxf(get_team_duel_deadline(GameTypes.Team.ALPHA), get_team_duel_deadline(GameTypes.Team.BRAVO))
		TurnPhase.RESOLUTION:
			return REVEAL_DURATION_SECONDS
	return 0.0


func get_duel_question_for_team(team: int) -> Dictionary:
	if _pending_duel.is_empty():
		return {}
	var q: Dictionary = (_pending_duel.get("question", {}) as Dictionary).duplicate(true)
	if q.is_empty():
		return {}
	q["eliminated_indices"] = (_eliminated_indices_by_team.get(team, []) as Array).duplicate()
	q["hint_text"] = str(_hint_text_by_team.get(team, ""))
	q["is_last_breath"] = bool(_pending_duel.get("is_last_breath", false))
	q["attacker_role"] = int(_pending_duel.get("attacker_role", GameTypes.PieceRole.PAWN))
	q["attacker_team"] = int(_pending_duel.get("attacker_team", GameTypes.Team.ALPHA))
	q["defender_team"] = int(_pending_duel.get("defender_team", GameTypes.Team.BRAVO))
	q["captured_role"] = int(_pending_duel.get("captured_role", GameTypes.PieceRole.PAWN))
	var mv_duel: Dictionary = _pending_duel.get("move", {}) as Dictionary
	var to_c: Vector2i = mv_duel.get("to", Vector2i(-1, -1))
	q["from_coord"] = mv_duel.get("from", Vector2i(-1, -1))
	q["target_coord"] = to_c
	q["target_square"] = GameTypes.coord_to_algebraic(to_c)
	q["tier"] = int(_pending_duel.get("tier", 1))
	q["time_limit_sec"] = get_team_duel_deadline(team)
	return q


func get_public_auction_snapshot() -> Dictionary:
	if _auction_state.is_empty():
		return {}
	var atk_team: int = int(_auction_state.get("attacker_team", GameTypes.Team.ALPHA))
	var def_team: int = int(_auction_state.get("defender_team", GameTypes.Team.BRAVO))
	return {
		"active": _phase == TurnPhase.AUCTION,
		"attacker_team": atk_team,
		"defender_team": def_team,
		"attacker_role": int(_auction_state.get("attacker_role", GameTypes.PieceRole.PAWN)),
		"captured_role": int(_auction_state.get("captured_role", GameTypes.PieceRole.PAWN)),
		"from_coord": _auction_state.get("from_coord", Vector2i(-1, -1)),
		"target_coord": _auction_state.get("target_coord", Vector2i(-1, -1)),
		"is_last_breath": bool(_auction_state.get("is_last_breath", false)),
		"reason_key": str(_auction_state.get("reason_key", "AUCTION_REASON_CENTER")),
		"time_remaining": maxf(0.0, _auction_time_remaining),
		"alpha_max_bid": GameTypes.get_max_auction_bid(get_team_clock(GameTypes.Team.ALPHA)),
		"bravo_max_bid": GameTypes.get_max_auction_bid(get_team_clock(GameTypes.Team.BRAVO)),
		"alpha_submitted": (_auction_state.get("bids", {}) as Dictionary).has(GameTypes.Team.ALPHA),
		"bravo_submitted": (_auction_state.get("bids", {}) as Dictionary).has(GameTypes.Team.BRAVO),
	}


func get_stage_snapshot() -> Dictionary:
	var active_team: int = get_active_team()
	var mats: Dictionary = get_material_totals()
	return {
		"protocol_version": 3,
		"phase": _phase,
		"active_team": active_team,
		"active_seat_id": get_active_seat_id(),
		"alpha_clock": get_team_clock(GameTypes.Team.ALPHA),
		"bravo_clock": get_team_clock(GameTypes.Team.BRAVO),
		"time_control": time_control_preset,
		"increment_sec": clock_increment_sec,
		"phase_time_remaining": get_phase_time_remaining(),
		"phase_duration": get_phase_total_duration(),
		"material": mats,
		"alpha_in_check": is_in_check(GameTypes.Team.ALPHA),
		"bravo_in_check": is_in_check(GameTypes.Team.BRAVO),
		"fullmove_number": board.fullmove_number,
		"halfmove_clock": board.halfmove_clock,
		"winner_team": winner_team,
		"end_reason": end_reason,
		"pending_draw_offer": get_pending_draw_offer(),
		"pending_promotion": get_pending_promotion(),
		"eval_cp": ChessEngine.evaluate_position_cp(board),
		"auction": get_public_auction_snapshot(),
		"last_move": board.last_move.duplicate(true),
		"tactical_tools": get_all_tactical_tools_state(),
		"player_streaks": get_player_streaks(),
		"seats": seats.duplicate(true),
	}


func _enter_phase(new_phase: int, duration_seconds: float = 0.0) -> void:
	_phase = new_phase
	_phase_time_remaining = maxf(0.0, duration_seconds)
	phase_changed.emit(new_phase, duration_seconds)


func _advance_team_seat_cursor(team: int) -> void:
	var order: Array = team_seat_order.get(team, [])
	if order.size() <= 1:
		return
	team_seat_cursor[team] = (int(team_seat_cursor.get(team, 0)) + 1) % order.size()


func _validate_active_mover(seat_id: String) -> Dictionary:
	if _phase != TurnPhase.SELECTION:
		return {"ok": false, "error": "wrong_phase"}
	var active_team: int = get_active_team()
	var seat_team: int = get_seat_team(seat_id)
	if seat_team != active_team:
		return {"ok": false, "error": "not_your_team_turn"}
	var order: Array = team_seat_order.get(active_team, [])
	if order.size() > 1 and seat_id != get_active_seat_id():
		return {"ok": false, "error": "not_your_seat_turn"}
	return {"ok": true, "team": active_team}


func submit_chess_move(seat_id: String, from_coord: Vector2i, to_coord: Vector2i) -> Dictionary:
	var auth: Dictionary = _validate_active_mover(seat_id)
	if not bool(auth.get("ok", false)):
		return auth
	var team: int = int(auth["team"])
	var move: Dictionary = ChessEngine.find_legal_move(board, from_coord, to_coord, team)
	if move.is_empty():
		return {"ok": false, "error": "illegal_move"}

	if not _pending_draw_offer.is_empty():
		_pending_draw_offer.clear()
		draw_offer_cleared.emit()

	# QUIET MOVE (free, no trivia duel!)
	if not bool(move.get("is_capture", false)):
		if bool(move.get("is_promotion", false)):
			_pending_promotion = {
				"move": move,
				"seat_id": seat_id,
				"team": team,
				"is_capture": false,
			}
			_enter_phase(TurnPhase.PROMOTION, 0.0)
			promotion_requested.emit(str(move["piece_id"]), team)
			return {"ok": true, "type": "promotion_required", "move": move}

		var applied: Dictionary = ChessEngine.apply_move(board, move)
		_add_increment(team)
		_advance_team_seat_cursor(team)
		match_stats.record_move(seat_id, false)
		quiet_move_executed.emit(applied)
		_check_post_move_end_state()
		return {"ok": true, "type": "quiet_move", "move": applied}

	# CAPTURE MOVE (triggers Knowledge Duel, with optional Armageddon Auction!)
	var is_last_breath: bool = ChessEngine.does_capture_deliver_checkmate(board, move)
	var captured_role: int = int(move.get("captured_role", GameTypes.PieceRole.PAWN))
	var tier: int = GameTypes.get_capture_duel_tier(captured_role, is_last_breath)
	var base_sec: float = GameTypes.get_capture_duel_seconds(captured_role, is_last_breath)
	var def_team: int = GameTypes.get_enemy_team(team)
	var needs_auction: bool = ChessEngine.should_trigger_auction(move, is_last_breath)

	var attacker_role: int = int(move.get("role", GameTypes.PieceRole.PAWN))
	_pending_duel = {
		"move": move,
		"attacker_seat_id": seat_id,
		"attacker_team": team,
		"defender_team": def_team,
		"attacker_role": attacker_role,
		"captured_role": captured_role,
		"from_coord": move["from"],
		"target_coord": move["to"],
		"is_last_breath": is_last_breath,
		"tier": tier,
		"base_seconds": base_sec,
		"auction_triggered": needs_auction,
		"auction_result": {},
		"question": {},
	}
	_last_auction_summary.clear()

	if needs_auction:
		var reason_key: String = "AUCTION_REASON_CENTER"
		if is_last_breath:
			reason_key = "AUCTION_REASON_LAST_BREATH"
		elif captured_role == GameTypes.PieceRole.QUEEN or captured_role == GameTypes.PieceRole.ROOK:
			reason_key = "AUCTION_REASON_MAJOR_PIECE"

		_auction_state = {
			"attacker_team": team,
			"defender_team": def_team,
			"attacker_role": attacker_role,
			"captured_role": captured_role,
			"from_coord": move["from"],
			"target_coord": move["to"],
			"is_last_breath": is_last_breath,
			"reason_key": reason_key,
			"bids": {},
		}
		_auction_time_remaining = float(GameTypes.AUCTION_PHASE_SECONDS)
		_enter_phase(TurnPhase.AUCTION, _auction_time_remaining)
		auction_started.emit(get_public_auction_snapshot())
		return {"ok": true, "type": "auction_started", "is_last_breath": is_last_breath, "move": move}

	_start_capture_duel()
	return {"ok": true, "type": "duel_started", "is_last_breath": is_last_breath, "move": move}


func submit_auction_bid(team_or_seat: Variant, bid_seconds: int) -> Dictionary:
	if _phase != TurnPhase.AUCTION or _auction_state.is_empty():
		return {"ok": false, "error": "not_in_auction"}
	var team: int = GameTypes.Team.NONE
	if typeof(team_or_seat) == TYPE_INT:
		team = int(team_or_seat)
	else:
		team = get_seat_team(str(team_or_seat))
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return {"ok": false, "error": "invalid_team"}

	var max_bid: int = GameTypes.get_max_auction_bid(get_team_clock(team))
	var clamped: int = clampi(bid_seconds, 0, max_bid)
	var bids: Dictionary = _auction_state["bids"]
	bids[team] = clamped
	_auction_state["bids"] = bids

	if bids.has(GameTypes.Team.ALPHA) and bids.has(GameTypes.Team.BRAVO):
		return resolve_auction()
	return {"ok": true, "team": team, "bid": clamped, "waiting": true}


func resolve_auction() -> Dictionary:
	if _phase != TurnPhase.AUCTION or _auction_state.is_empty():
		return {"ok": false, "error": "not_in_auction"}

	var bids: Dictionary = _auction_state.get("bids", {})
	var alpha_bid: int = clampi(int(bids.get(GameTypes.Team.ALPHA, 0)), 0, GameTypes.get_max_auction_bid(get_team_clock(GameTypes.Team.ALPHA)))
	var bravo_bid: int = clampi(int(bids.get(GameTypes.Team.BRAVO, 0)), 0, GameTypes.get_max_auction_bid(get_team_clock(GameTypes.Team.BRAVO)))
	var atk_team: int = int(_auction_state.get("attacker_team", GameTypes.Team.ALPHA))

	var auc_winner: int = GameTypes.Team.NONE
	var winning_bid: int = 0
	if alpha_bid == 0 and bravo_bid == 0:
		auc_winner = GameTypes.Team.NONE
		winning_bid = 0
	elif alpha_bid > bravo_bid:
		auc_winner = GameTypes.Team.ALPHA
		winning_bid = alpha_bid
	elif bravo_bid > alpha_bid:
		auc_winner = GameTypes.Team.BRAVO
		winning_bid = bravo_bid
	else:
		# Ties go to attacker
		auc_winner = atk_team
		winning_bid = alpha_bid

	if auc_winner != GameTypes.Team.NONE and winning_bid > 0:
		team_clocks[auc_winner] = maxf(0.0, get_team_clock(auc_winner) - float(winning_bid))
		clocks_updated.emit(get_team_clock(GameTypes.Team.ALPHA), get_team_clock(GameTypes.Team.BRAVO))
		var winner_seat: String = str(_pending_duel.get("attacker_seat_id", "")) if auc_winner == atk_team else str((team_seat_order.get(auc_winner, [""]) as Array)[0])
		if not winner_seat.is_empty() and match_stats._seats.has(winner_seat):
			var st: Dictionary = match_stats._seats[winner_seat]
			st["auctions_won"] = int(st.get("auctions_won", 0)) + 1
			match_stats._seats[winner_seat] = st

	_last_auction_summary = {
		"alpha_bid": alpha_bid,
		"bravo_bid": bravo_bid,
		"winner_team": auc_winner,
		"winning_bid": winning_bid,
		"bonus_seconds": GameTypes.AUCTION_BONUS_TIME_SECONDS if winning_bid > 0 else 0.0,
		"attacker_team": atk_team,
	}
	_pending_duel["auction_result"] = _last_auction_summary.duplicate(true)
	_auction_state.clear()
	auction_resolved.emit(_last_auction_summary.duplicate(true))
	_start_capture_duel()
	return {"ok": true, "auction_result": _last_auction_summary.duplicate(true)}


func _reset_duel_doctrine_state() -> void:
	_iron_defense_team = GameTypes.Team.NONE
	_counter_strike_team = GameTypes.Team.NONE
	_shield_seal_teams.clear()
	_silenced_teams.clear()
	_double_answer_teams.clear()
	_plunder_teams.clear()
	_gambit_teams.clear()
	_tempo_cuts_by_team.clear()
	_numeric_range_by_team.clear()
	_doctrine_effects_log.clear()


func _draw_and_track_duel_question(tier: int, preferred_category: String = "", exclude_category: String = "") -> Dictionary:
	var q: Dictionary = question_bank.draw_general_knowledge_question(
		tier,
		active_locale,
		_used_question_ids,
		preferred_category,
		exclude_category,
		_used_topic_keys
	)
	if not q.is_empty():
		var qid: String = str(q.get("id", ""))
		if not qid.is_empty():
			_used_question_ids[qid] = true
		var tkey: String = str(q.get("topic_key", "")).strip_edges().to_lower()
		if not tkey.is_empty():
			_used_topic_keys[tkey] = true
	return q


func _build_duel_payload() -> Dictionary:
	var auc: Dictionary = _pending_duel.get("auction_result", {})
	var mv: Dictionary = _pending_duel.get("move", {})
	var to_coord: Vector2i = _pending_duel.get("target_coord", mv.get("to", Vector2i(-1, -1)))
	return {
		"move": mv,
		"attacker_team": _pending_duel.get("attacker_team", GameTypes.Team.ALPHA),
		"defender_team": _pending_duel.get("defender_team", GameTypes.Team.BRAVO),
		"attacker_role": int(_pending_duel.get("attacker_role", GameTypes.PieceRole.PAWN)),
		"captured_role": int(_pending_duel.get("captured_role", GameTypes.PieceRole.PAWN)),
		"from_coord": _pending_duel.get("from_coord", Vector2i(-1, -1)),
		"target_coord": to_coord,
		"target_square": GameTypes.coord_to_algebraic(to_coord),
		"is_last_breath": bool(_pending_duel.get("is_last_breath", false)),
		"tier": int(_pending_duel.get("tier", 1)),
		"alpha_deadline": float(_team_deadlines.get(GameTypes.Team.ALPHA, 10.0)),
		"bravo_deadline": float(_team_deadlines.get(GameTypes.Team.BRAVO, 10.0)),
		"auction_result": auc,
		"question": _pending_duel.get("question", {}),
	}


func _start_capture_duel() -> void:
	var tier: int = int(_pending_duel.get("tier", 1))
	var base_sec: float = float(_pending_duel.get("base_seconds", 10.0))
	var q: Dictionary = _draw_and_track_duel_question(tier)
	_pending_duel["question"] = q

	var auc: Dictionary = _pending_duel.get("auction_result", {})
	var auc_winner: int = int(auc.get("winner_team", GameTypes.Team.NONE))
	var auc_bid: int = int(auc.get("winning_bid", 0))
	var bonus: float = GameTypes.AUCTION_BONUS_TIME_SECONDS if auc_bid > 0 else 0.0

	_team_deadlines = {
		GameTypes.Team.ALPHA: base_sec + (bonus if auc_winner == GameTypes.Team.ALPHA else 0.0),
		GameTypes.Team.BRAVO: base_sec + (bonus if auc_winner == GameTypes.Team.BRAVO else 0.0),
	}
	_duel_elapsed = 0.0
	_submitted_answers.clear()
	_eliminated_indices_by_team = {GameTypes.Team.ALPHA: [], GameTypes.Team.BRAVO: []}
	_hint_text_by_team = {GameTypes.Team.ALPHA: "", GameTypes.Team.BRAVO: ""}
	_reset_duel_doctrine_state()

	var max_deadline: float = maxf(float(_team_deadlines[GameTypes.Team.ALPHA]), float(_team_deadlines[GameTypes.Team.BRAVO]))
	_enter_phase(TurnPhase.QUESTION, max_deadline)
	duel_started.emit(_build_duel_payload())


func submit_answer(
	seat_id: String,
	answer: Variant,
	response_time_ms: int = -1,
	fair_play_flags: Dictionary = {}
) -> Dictionary:
	if _phase != TurnPhase.QUESTION or _pending_duel.is_empty():
		return {"ok": false, "error": "not_in_duel"}
	var team: int = get_seat_team(seat_id)
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return {"ok": false, "error": "invalid_seat"}
	if _submitted_answers.has(seat_id):
		return {"ok": false, "error": "already_answered"}

	var elapsed_ms: int = response_time_ms if response_time_ms >= 0 else int(round(_duel_elapsed * 1000.0))
	var deadline_ms: int = int(round(get_team_duel_deadline(team) * 1000.0))
	if elapsed_ms > deadline_ms + 250:
		return {"ok": false, "error": "time_expired"}

	var q: Dictionary = _pending_duel.get("question", {})
	var q_id: String = str(q.get("id", ""))
	var safe_answer: Variant = answer
	if typeof(safe_answer) == TYPE_ARRAY and not bool(_double_answer_teams.get(team, false)):
		var arr_in: Array = safe_answer as Array
		safe_answer = arr_in[0] if not arr_in.is_empty() else -1
	var is_correct: bool = false
	var invalidated: bool = bool(fair_play_flags.get("answer_invalidated", false))
	if not invalidated and not q_id.is_empty():
		var eval_res: Dictionary = question_bank.validate_answer(q_id, safe_answer)
		is_correct = bool(eval_res.get("is_correct", false))

	_submitted_answers[seat_id] = {
		"seat_id": seat_id,
		"team": team,
		"answer": safe_answer,
		"is_correct": is_correct,
		"response_time_ms": elapsed_ms,
		"invalidated": invalidated,
	}

	if _all_seats_answered():
		return resolve_current_turn()
	return {"ok": true, "seat_id": seat_id, "accepted": true, "waiting": true}


func _all_seats_answered() -> bool:
	for sid: String in get_all_seat_ids():
		if not _submitted_answers.has(sid):
			return false
	return true


func resolve_current_turn() -> Dictionary:
	if _phase != TurnPhase.QUESTION or _pending_duel.is_empty():
		return {"ok": false, "error": "not_in_duel"}

	var move: Dictionary = _pending_duel["move"]
	var move_num: int = board.fullmove_number
	var atk_team: int = int(_pending_duel["attacker_team"])
	var def_team: int = int(_pending_duel["defender_team"])
	var atk_seat: String = str(_pending_duel["attacker_seat_id"])
	var atk_role: int = int(_pending_duel.get("attacker_role", move.get("role", GameTypes.PieceRole.PAWN)))
	var cap_role: int = int(_pending_duel.get("captured_role", GameTypes.PieceRole.PAWN))
	var to_coord: Vector2i = move.get("to", Vector2i(-1, -1))
	var target_sq: String = GameTypes.coord_to_algebraic(to_coord)
	var is_last_breath: bool = bool(_pending_duel.get("is_last_breath", false))
	var auc: Dictionary = _pending_duel.get("auction_result", {})
	var auc_winner: int = int(auc.get("winner_team", GameTypes.Team.NONE))
	var auc_bid: int = int(auc.get("winning_bid", 0))
	var q: Dictionary = _pending_duel.get("question", {})
	var q_id: String = str(q.get("id", ""))
	var q_type: String = str(q.get("type", "multiple_choice"))
	var q_cat: String = str(q.get("category", ""))
	var raw_q: Dictionary = question_bank.get_question_raw(q_id)
	if q_cat.is_empty():
		q_cat = str(raw_q.get("category", ""))
	var loc_q: Dictionary = question_bank.get_localized_question(q_id, active_locale) if not q_id.is_empty() else q
	var q_prompt: String = str(loc_q.get("prompt", q.get("prompt", "")))
	var correct_answer: Variant = MatchStats._extract_correct_answer(raw_q)
	var correct_answer_text: String = QuestionBank.format_answer_text(raw_q, loc_q, correct_answer)
	var fact_text: String = question_bank.get_question_fact(q_id, active_locale) if not q_id.is_empty() else ""

	var atk_team_lbl: String = TranslationServer.translate("TEAM_WHITE_SHORT" if atk_team == GameTypes.Team.ALPHA else "TEAM_BLACK_SHORT")
	if atk_team_lbl == "TEAM_WHITE_SHORT":
		atk_team_lbl = "Beyaz"
	elif atk_team_lbl == "TEAM_BLACK_SHORT":
		atk_team_lbl = "Siyah"
	var def_team_lbl: String = TranslationServer.translate("TEAM_WHITE_SHORT" if def_team == GameTypes.Team.ALPHA else "TEAM_BLACK_SHORT")
	if def_team_lbl == "TEAM_WHITE_SHORT":
		def_team_lbl = "Beyaz"
	elif def_team_lbl == "TEAM_BLACK_SHORT":
		def_team_lbl = "Siyah"
	var atk_role_name: String = GameTypes.translate_piece_role(atk_role)
	var cap_role_name: String = GameTypes.translate_piece_role(cap_role)
	var capture_summary: String = "%s %s × %s %s • %s" % [atk_team_lbl, atk_role_name, def_team_lbl, cap_role_name, target_sq]

	# Compute team best answer summaries first so we can store opponent_answer_text on each entry
	var alpha_best: Dictionary = _pick_team_best_submission(GameTypes.Team.ALPHA)
	var bravo_best: Dictionary = _pick_team_best_submission(GameTypes.Team.BRAVO)
	var alpha_ans_text: String = QuestionBank.format_answer_text(raw_q, loc_q, alpha_best.get("answer", null)) if not alpha_best.is_empty() else TranslationServer.translate("REVEAL_NO_ANSWER")
	var bravo_ans_text: String = QuestionBank.format_answer_text(raw_q, loc_q, bravo_best.get("answer", null)) if not bravo_best.is_empty() else TranslationServer.translate("REVEAL_NO_ANSWER")

	var alpha_summary: Dictionary = {
		"team": GameTypes.Team.ALPHA,
		"answered": not alpha_best.is_empty(),
		"is_correct": bool(alpha_best.get("is_correct", false)),
		"answer_text": alpha_ans_text,
		"response_time_ms": int(alpha_best.get("response_time_ms", 0)),
		"response_time": float(alpha_best.get("response_time_ms", 0)) / 1000.0,
	}
	var bravo_summary: Dictionary = {
		"team": GameTypes.Team.BRAVO,
		"answered": not bravo_best.is_empty(),
		"is_correct": bool(bravo_best.get("is_correct", false)),
		"answer_text": bravo_ans_text,
		"response_time_ms": int(bravo_best.get("response_time_ms", 0)),
		"response_time": float(bravo_best.get("response_time_ms", 0)) / 1000.0,
	}

	# Team-mode best answer aggregation (fastest correct answer on each team counts)
	var atk_correct: bool = false
	var atk_best_ms: int = 999999
	var def_correct: bool = false
	var def_best_ms: int = 999999
	var def_best_seat: String = ""

	for sid: String in get_all_seat_ids():
		var sub: Dictionary = _submitted_answers.get(sid, {})
		var s_team: int = get_seat_team(sid)
		var s_ok: bool = bool(sub.get("is_correct", false))
		var s_ms: int = int(sub.get("response_time_ms", 0)) if not sub.is_empty() else 0
		var s_ans_text: String = QuestionBank.format_answer_text(raw_q, loc_q, sub.get("answer", null)) if not sub.is_empty() else TranslationServer.translate("REVEAL_NO_ANSWER")
		var opp_ans_text: String = bravo_ans_text if s_team == GameTypes.Team.ALPHA else alpha_ans_text
		match_stats.record_question_result(sid, s_ok)
		match_stats.record_answer_entry(
			sid,
			move_num,
			q_id,
			q_type,
			sub.get("answer", null),
			correct_answer,
			s_ok,
			is_last_breath,
			s_ms,
			"",
			{
				"move_number": move_num,
				"category": q_cat,
				"question_text": q_prompt,
				"player_answer_text": s_ans_text,
				"opponent_answer_text": opp_ans_text,
				"correct_answer_text": correct_answer_text,
				"response_time": float(s_ms) / 1000.0,
				"capture_summary": capture_summary,
				"fact": fact_text,
			}
		)
		if s_ok:
			_player_streaks[sid] = int(_player_streaks.get(sid, 0)) + 1
			if s_team == atk_team:
				atk_correct = true
				atk_best_ms = mini(atk_best_ms, s_ms if s_ms > 0 else 999999)
			elif s_team == def_team:
				def_correct = true
				if (s_ms if s_ms > 0 else 999999) < def_best_ms:
					def_best_ms = s_ms if s_ms > 0 else 999999
					def_best_seat = sid
		else:
			_player_streaks[sid] = 0

	# Armageddon bluff penalty: if auction winner answers wrong (or times out),
	# their bid seconds are ALSO added to opponent's clock!
	var bluff_penalty_transferred: int = 0
	var bluff_recipient: int = GameTypes.Team.NONE
	if auc_winner != GameTypes.Team.NONE and auc_bid > 0:
		var auc_winner_ok: bool = atk_correct if auc_winner == atk_team else def_correct
		if not auc_winner_ok:
			bluff_recipient = GameTypes.get_enemy_team(auc_winner)
			team_clocks[bluff_recipient] = get_team_clock(bluff_recipient) + float(auc_bid)
			bluff_penalty_transferred = auc_bid
			clocks_updated.emit(get_team_clock(GameTypes.Team.ALPHA), get_team_clock(GameTypes.Team.BRAVO))

	# Determine duel winner (v3.0-B: Attacker-wins capture rule)
	var attacker_wins: bool = false
	var tiebreak_reason: String = ""
	var defender_clock_bonus: int = 0
	var iron_defense_triggered: bool = false
	var counter_strike_triggered: bool = false
	var clock_dirty: bool = false

	if atk_correct and not def_correct:
		attacker_wins = true
	elif def_correct and not atk_correct:
		attacker_wins = false
		defender_clock_bonus = int(GameTypes.DEFENDER_PARRY_CLOCK_BONUS_SECONDS)
		team_clocks[def_team] = get_team_clock(def_team) + GameTypes.DEFENDER_PARRY_CLOCK_BONUS_SECONDS
		clock_dirty = true
	elif atk_correct and def_correct:
		# Exception 1: Defender won Time Auction priority
		if auc_winner == def_team and auc_bid > 0:
			attacker_wins = false
			tiebreak_reason = "auction_defense"
		# Exception 2: Strategist [W] Iron Defense (unless Attacker cancelled with Shield Seal)
		elif _iron_defense_team == def_team and not _shield_seal_teams.has(atk_team):
			attacker_wins = false
			tiebreak_reason = "iron_defense"
			iron_defense_triggered = true
		else:
			# New v3.0-B rule: Attacker captures even if defender also answers correctly!
			attacker_wins = true
			tiebreak_reason = "attacker_priority"
	else:
		# Both wrong or timeout -> Parry (defender survives!)
		attacker_wins = false
		tiebreak_reason = "both_wrong"

	# Post-duel Doctrine clock effects: Tactician [E] Clock Plunder & Champion [Q] Queen's Gambit
	var clock_deltas: Dictionary = {GameTypes.Team.ALPHA: 0.0, GameTypes.Team.BRAVO: 0.0}
	if defender_clock_bonus > 0:
		clock_deltas[def_team] = float(clock_deltas[def_team]) + float(defender_clock_bonus)

	for p_team_var: Variant in _plunder_teams.keys():
		var p_team: int = int(p_team_var)
		var p_enemy: int = GameTypes.get_enemy_team(p_team)
		if _shield_seal_teams.has(p_enemy):
			continue
		var p_won: bool = (p_team == atk_team and attacker_wins) or (p_team == def_team and not attacker_wins and def_correct)
		if p_won:
			var steal: float = minf(GameTypes.DOCTRINE_CLOCK_PLUNDER_SECONDS, get_team_clock(p_enemy))
			if steal > 0.0:
				team_clocks[p_enemy] = maxf(0.0, get_team_clock(p_enemy) - steal)
				team_clocks[p_team] = get_team_clock(p_team) + steal
				clock_deltas[p_enemy] = float(clock_deltas[p_enemy]) - steal
				clock_deltas[p_team] = float(clock_deltas[p_team]) + steal
				clock_dirty = true

	for g_team_var: Variant in _gambit_teams.keys():
		var g_team: int = int(g_team_var)
		var g_won: bool = (g_team == atk_team and attacker_wins) or (g_team == def_team and not attacker_wins and def_correct)
		var g_ok: bool = atk_correct if g_team == atk_team else def_correct
		if g_won:
			team_clocks[g_team] = get_team_clock(g_team) + GameTypes.DOCTRINE_GAMBIT_WIN_CLOCK_BONUS
			clock_deltas[g_team] = float(clock_deltas[g_team]) + GameTypes.DOCTRINE_GAMBIT_WIN_CLOCK_BONUS
			clock_dirty = true
		elif not g_ok:
			var pen: float = minf(GameTypes.DOCTRINE_GAMBIT_LOSS_CLOCK_PENALTY, get_team_clock(g_team))
			team_clocks[g_team] = maxf(0.0, get_team_clock(g_team) - pen)
			clock_deltas[g_team] = float(clock_deltas[g_team]) - pen
			clock_dirty = true

	if clock_dirty:
		clocks_updated.emit(get_team_clock(GameTypes.Team.ALPHA), get_team_clock(GameTypes.Team.BRAVO))

	var parried: bool = not attacker_wins
	var applied_move: Dictionary = {}
	var needs_promotion: bool = false

	if attacker_wins:
		if bool(move.get("is_promotion", false)):
			# Apply capture, keep pawn on rank until promotion role is chosen
			applied_move = ChessEngine.apply_move(board, move, GameTypes.PieceRole.PAWN)
			# Revert turn switch temporarily so promotion UI belongs to attacker
			board.side_to_move = atk_team
			match_stats.record_move(atk_seat, true)
			needs_promotion = true
			_pending_promotion = {
				"move": move,
				"piece_id": str(move["piece_id"]),
				"seat_id": atk_seat,
				"team": atk_team,
				"is_capture": true,
				"already_moved": true,
			}
		else:
			applied_move = ChessEngine.apply_move(board, move)
			_add_increment(atk_team)
			_advance_team_seat_cursor(atk_team)
			match_stats.record_move(atk_seat, true)
	else:
		# Check Opportunist [W] Counter-Strike (defender right, attacker wrong, King immune)
		if (
			def_correct
			and not atk_correct
			and _counter_strike_team == def_team
			and not _shield_seal_teams.has(atk_team)
			and atk_role != GameTypes.PieceRole.KING
		):
			applied_move = ChessEngine.apply_counter_strike(board, move)
			counter_strike_triggered = bool(applied_move.get("counter_struck", false))
		else:
			# PARRY (BLOK!): target survives, castling rights untouched, turn passes to defender
			applied_move = ChessEngine.apply_parry(board, move)
		_advance_team_seat_cursor(atk_team)
		var parry_seat: String = def_best_seat
		if parry_seat.is_empty():
			var d_order: Array = team_seat_order.get(def_team, [])
			if not d_order.is_empty():
				parry_seat = str(d_order[0])
		if not parry_seat.is_empty():
			match_stats.record_parry(parry_seat)

	_last_turn_summary = {
		"is_duel_reveal": true,
		"move": applied_move,
		"move_number": move_num,
		"attacker_team": atk_team,
		"defender_team": def_team,
		"attacker_seat_id": atk_seat,
		"attacker_role": atk_role,
		"captured_role": cap_role,
		"target_coord": to_coord,
		"target_square": target_sq,
		"capture_summary": capture_summary,
		"is_last_breath": is_last_breath,
		"attacker_wins": attacker_wins,
		"parried": parried,
		"tiebreak_reason": tiebreak_reason,
		"defender_clock_bonus": defender_clock_bonus,
		"iron_defense_triggered": iron_defense_triggered,
		"counter_strike_triggered": counter_strike_triggered,
		"doctrine_effects": _doctrine_effects_log.duplicate(true),
		"clock_deltas": clock_deltas,
		"attacker_correct": atk_correct,
		"defender_correct": def_correct,
		"attacker_best_ms": atk_best_ms if atk_correct else -1,
		"defender_best_ms": def_best_ms if def_correct else -1,
		"alpha_summary": alpha_summary,
		"bravo_summary": bravo_summary,
		"auction_result": auc.duplicate(true),
		"bluff_penalty_transferred": bluff_penalty_transferred,
		"bluff_recipient": bluff_recipient,
		"category": q_cat,
		"question_id": q_id,
		"question_type": q_type,
		"question_prompt": q_prompt,
		"correct_answer": correct_answer,
		"correct_answer_text": correct_answer_text,
		"fact": fact_text,
		"submitted_answers": _submitted_answers.duplicate(true),
		"needs_promotion": needs_promotion,
	}
	_pending_duel.clear()
	_submitted_answers.clear()

	if needs_promotion:
		turn_resolved.emit(_last_turn_summary.duplicate(true))
		_enter_phase(TurnPhase.PROMOTION, 0.0)
		promotion_requested.emit(str(move["piece_id"]), atk_team)
		return _last_turn_summary.duplicate(true)

	# Check checkmate (including Last Breath loss) / stalemate / draws
	var end_info: Dictionary = ChessEngine.check_game_end_state(board)
	if bool(end_info.get("ended", false)):
		turn_resolved.emit(_last_turn_summary.duplicate(true))
		_finish_match(int(end_info["winner"]), str(end_info["reason"]))
		return _last_turn_summary.duplicate(true)

	_enter_phase(TurnPhase.RESOLUTION, REVEAL_DURATION_SECONDS)
	turn_resolved.emit(_last_turn_summary.duplicate(true))
	return _last_turn_summary.duplicate(true)


func submit_promotion_choice(seat_id: String, chosen_role: int) -> Dictionary:
	if _phase != TurnPhase.PROMOTION or _pending_promotion.is_empty():
		return {"ok": false, "error": "not_in_promotion"}
	var team: int = int(_pending_promotion.get("team", GameTypes.Team.NONE))
	if get_seat_team(seat_id) != team:
		return {"ok": false, "error": "wrong_team"}
	if not (chosen_role in GameTypes.PROMOTION_ROLES):
		chosen_role = GameTypes.PieceRole.QUEEN

	var move: Dictionary = _pending_promotion["move"]
	var piece_id: String = str(move["piece_id"])
	if bool(_pending_promotion.get("already_moved", false)):
		var piece: BoardState.PieceState = board.get_piece(piece_id)
		if piece != null:
			piece.role = chosen_role
			piece.has_promoted = true
		board.side_to_move = GameTypes.get_enemy_team(team)
		board.last_move["promotion_role"] = chosen_role
		board.last_move["notation"] = ChessEngine.format_move_notation(move, chosen_role)
	else:
		ChessEngine.apply_move(board, move, chosen_role)
		match_stats.record_move(seat_id, false)

	_add_increment(team)
	_advance_team_seat_cursor(team)
	_pending_promotion.clear()
	piece_promoted.emit(piece_id, chosen_role)
	_check_post_move_end_state()
	return {"ok": true, "piece_id": piece_id, "role": chosen_role}


func _check_post_move_end_state() -> void:
	var end_info: Dictionary = ChessEngine.check_game_end_state(board)
	if bool(end_info.get("ended", false)):
		_finish_match(int(end_info["winner"]), str(end_info["reason"]))
		return
	_enter_phase(TurnPhase.SELECTION, get_team_clock(get_active_team()))


func dismiss_resolution() -> void:
	if _phase == TurnPhase.RESOLUTION:
		_enter_phase(TurnPhase.SELECTION, get_team_clock(get_active_team()))


func tick(delta: float) -> void:
	if delta <= 0.0 or _phase == TurnPhase.MATCH_OVER:
		return

	match _phase:
		TurnPhase.SELECTION:
			# Chess clocks tick ONLY while choosing a board move!
			var active: int = get_active_team()
			var next_t: float = maxf(0.0, get_team_clock(active) - delta)
			team_clocks[active] = next_t
			clocks_updated.emit(get_team_clock(GameTypes.Team.ALPHA), get_team_clock(GameTypes.Team.BRAVO))
			if next_t <= 0.0:
				_finish_match(GameTypes.get_enemy_team(active), "timeout")

		TurnPhase.AUCTION:
			# Chess clocks strictly PAUSED during auction
			_auction_time_remaining = maxf(0.0, _auction_time_remaining - delta)
			if _auction_time_remaining <= 0.0:
				resolve_auction()

		TurnPhase.QUESTION:
			# Chess clocks strictly PAUSED during knowledge duel
			_duel_elapsed += delta
			var max_dl: float = maxf(float(_team_deadlines[GameTypes.Team.ALPHA]), float(_team_deadlines[GameTypes.Team.BRAVO]))
			if _duel_elapsed >= max_dl:
				resolve_current_turn()

		TurnPhase.PROMOTION:
			# Chess clocks strictly PAUSED during promotion choice
			pass

		TurnPhase.RESOLUTION:
			# Chess clocks strictly PAUSED during resolution/reveal
			_phase_time_remaining = maxf(0.0, _phase_time_remaining - delta)
			if _phase_time_remaining <= 0.0:
				_enter_phase(TurnPhase.SELECTION, get_team_clock(get_active_team()))


func _add_increment(team: int) -> void:
	if clock_increment_sec > 0.0:
		team_clocks[team] = get_team_clock(team) + clock_increment_sec
		clocks_updated.emit(get_team_clock(GameTypes.Team.ALPHA), get_team_clock(GameTypes.Team.BRAVO))


func offer_draw(seat_id: String) -> Dictionary:
	if _phase == TurnPhase.MATCH_OVER:
		return {"ok": false, "error": "match_over"}
	var team: int = get_seat_team(seat_id)
	if team == GameTypes.Team.NONE:
		return {"ok": false, "error": "invalid_seat"}
	_pending_draw_offer = {
		"from_team": team,
		"from_seat_id": seat_id,
	}
	draw_offer_received.emit(team, seat_id)
	return {"ok": true, "from_team": team, "from_seat_id": seat_id}


func respond_draw(seat_id: String, accept: bool) -> Dictionary:
	if _phase == TurnPhase.MATCH_OVER or _pending_draw_offer.is_empty():
		return {"ok": false, "error": "no_draw_offer"}
	var team: int = get_seat_team(seat_id)
	if team == int(_pending_draw_offer.get("from_team", GameTypes.Team.NONE)):
		return {"ok": false, "error": "cannot_accept_own_draw"}
	_pending_draw_offer.clear()
	draw_offer_cleared.emit()
	if accept:
		_finish_match(GameTypes.Team.NONE, "draw_agreement")
		return {"ok": true, "accepted": true}
	return {"ok": true, "accepted": false}


func request_surrender(seat_id: String) -> Dictionary:
	if _phase == TurnPhase.MATCH_OVER:
		return {"ok": false, "error": "match_over"}
	var team: int = get_seat_team(seat_id)
	if team == GameTypes.Team.NONE:
		return {"ok": false, "error": "invalid_seat"}
	_finish_match(GameTypes.get_enemy_team(team), "resign")
	return {"ok": true, "winner": winner_team, "reason": "resign"}


func send_team_signal(seat_id: String, signal_id: int) -> Dictionary:
	var team: int = get_seat_team(seat_id)
	if team == GameTypes.Team.NONE:
		return {"ok": false, "error": "invalid_seat"}
	team_signal_emitted.emit(team, seat_id, signal_id)
	return {"ok": true}


func get_all_tactical_tools_state() -> Dictionary:
	var out: Dictionary = {}
	for sid: String in get_all_seat_ids():
		out[sid] = get_piece_tactical_tools_state(sid)
	return out


func get_piece_tactical_tools_state(seat_id: String) -> Dictionary:
	var per_slot: int = GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT
	var charges: Array = _tactical_charges.get(seat_id, [])
	if charges.size() < 3:
		charges = [per_slot, per_slot, per_slot]
		if seats.has(seat_id):
			_tactical_charges[seat_id] = charges
	var total_rem: int = int(charges[0]) + int(charges[1]) + int(charges[2])
	var total_max: int = GameTypes.TACTICAL_TOOL_MAX_CHARGES
	var role: int = int((seats.get(seat_id, {}) as Dictionary).get("role", GameTypes.PieceRole.KNIGHT))
	var doc: Dictionary = DoctrineManager.get_doctrine(role)
	var raw_seals: Array = doc.get("seals", [])
	var team: int = get_seat_team(seat_id)
	var in_duel: bool = (_phase == TurnPhase.QUESTION and not _pending_duel.is_empty())
	var is_defender: bool = in_duel and (team == int(_pending_duel.get("defender_team", GameTypes.Team.NONE)))
	var q: Dictionary = _pending_duel.get("question", {}) if in_duel else {}
	var q_type: String = str(q.get("type", "multiple_choice"))
	var tier: int = int(_pending_duel.get("tier", 1)) if in_duel else 1
	var is_silenced: bool = in_duel and bool(_silenced_teams.get(team, false))
	var already_answered: bool = in_duel and _submitted_answers.has(seat_id)

	var slots: Array[Dictionary] = []
	for i: int in range(mini(raw_seals.size(), 3)):
		var s: Dictionary = raw_seals[i] as Dictionary
		var rem: int = int(charges[i])
		var chk: Dictionary = DoctrineManager.can_use_seal(s, {
			"charges": rem,
			"in_duel": in_duel,
			"already_answered": already_answered,
			"silenced": is_silenced,
			"is_defender": is_defender,
			"q_type": q_type,
			"tier": tier,
		})
		var can_use: bool = bool(chk.get("ok", false))
		slots.append({
			"slot": i,
			"hotkey": str(s.get("hotkey", ["Q", "W", "E"][i])),
			"id": str(s.get("id", "")),
			"name_key": str(s.get("name_key", "")),
			"desc_key": str(s.get("desc_key", "")),
			"icon": str(s.get("icon", "tool_strike")),
			"defense_only": bool(s.get("defense_only", false)),
			"mc_only": bool(s.get("mc_only", false)),
			"requires_tier_below_3": bool(s.get("requires_tier_below_3", false)),
			"needs_category_choice": bool(s.get("needs_category_choice", false)),
			"charges": rem,
			"max_charges": per_slot,
			"usable": can_use,
			"can_use_now": can_use,
			"used": rem <= 0,
			"active_now": false,
		})
	return {
		"seat_id": seat_id,
		"role": role,
		"doctrine_id": str(doc.get("id", "tactician")),
		"doctrine_name_key": str(doc.get("name_key", "DOCTRINE_TACTICIAN_NAME")),
		"doctrine_crest_key": str(doc.get("crest_key", "DOCTRINE_TACTICIAN_CREST")),
		"silenced": is_silenced,
		"slots": slots,
		"tools": slots,
		"charges": charges.duplicate(),
		"remaining_charges": total_rem,
		"max_charges": total_max,
	}


func use_tactical_tool(seat_id: String, slot_idx: int, extra_param: String = "") -> Dictionary:
	if _phase != TurnPhase.QUESTION or _pending_duel.is_empty():
		return {"ok": false, "error": "only_during_duel"}
	if slot_idx < 0 or slot_idx > 2:
		return {"ok": false, "error": "invalid_slot"}
	var per_slot: int = GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT
	var charges: Array = _tactical_charges.get(seat_id, [])
	if charges.size() < 3:
		charges = [per_slot, per_slot, per_slot] if seats.has(seat_id) else [0, 0, 0]
		if seats.has(seat_id):
			_tactical_charges[seat_id] = charges
	if int(charges[slot_idx]) <= 0:
		return {"ok": false, "error": "no_charges"}
	var team: int = get_seat_team(seat_id)
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return {"ok": false, "error": "invalid_seat"}
	if _submitted_answers.has(seat_id):
		return {"ok": false, "error": "already_answered"}

	var role: int = int((seats.get(seat_id, {}) as Dictionary).get("role", GameTypes.PieceRole.KNIGHT))
	var seal: Dictionary = DoctrineManager.get_seal(role, slot_idx)
	var seal_id: String = str(seal.get("id", ""))
	var enemy_team: int = GameTypes.get_enemy_team(team)
	var is_defender: bool = (team == int(_pending_duel.get("defender_team", GameTypes.Team.NONE)))
	var q: Dictionary = _pending_duel.get("question", {})
	var q_id: String = str(q.get("id", ""))
	var q_type: String = str(q.get("type", "multiple_choice"))
	var q_cat: String = str(q.get("category", ""))
	var tier: int = int(_pending_duel.get("tier", 1))
	var is_silenced: bool = bool(_silenced_teams.get(team, false))

	if is_silenced:
		return {"ok": false, "error": "silenced"}
	if bool(seal.get("defense_only", false)) and not is_defender:
		return {"ok": false, "error": "defense_only"}
	if bool(seal.get("mc_only", false)) and q_type != "multiple_choice":
		return {"ok": false, "error": "only_multiple_choice"}
	if bool(seal.get("requires_tier_below_3", false)) and tier >= 3:
		return {"ok": false, "error": "already_tier_3"}

	charges[slot_idx] = int(charges[slot_idx]) - 1
	_tactical_charges[seat_id] = charges

	var res: Dictionary = {
		"ok": true,
		"seal_id": seal_id,
		"effect": seal_id,
		"slot": slot_idx,
		"team": team,
		"seat_id": seat_id,
		"name_key": str(seal.get("name_key", "")),
	}

	match seal_id:
		"tactician_swap":
			var new_q: Dictionary = _draw_and_track_duel_question(tier)
			_pending_duel["question"] = new_q
			_duel_elapsed = 0.0
			_submitted_answers.clear()
			_eliminated_indices_by_team = {GameTypes.Team.ALPHA: [], GameTypes.Team.BRAVO: []}
			_hint_text_by_team = {GameTypes.Team.ALPHA: "", GameTypes.Team.BRAVO: ""}
			_numeric_range_by_team.clear()
			_phase_time_remaining = maxf(float(_team_deadlines[GameTypes.Team.ALPHA]), float(_team_deadlines[GameTypes.Team.BRAVO]))
			var payload_swap: Dictionary = _build_duel_payload()
			duel_question_updated.emit(payload_swap)
			res["replace_question"] = true
			res["duel_state"] = payload_swap

		"tactician_tempo":
			if not _shield_seal_teams.has(enemy_team):
				var cur_dl: float = float(_team_deadlines.get(enemy_team, 10.0))
				var floor_dl: float = maxf(_duel_elapsed + 1.0, GameTypes.DOCTRINE_MIN_DUEL_SECONDS)
				var new_dl: float = maxf(floor_dl, cur_dl - GameTypes.DOCTRINE_TEMPO_CUT_SECONDS)
				var applied_cut: float = maxf(0.0, cur_dl - new_dl)
				_team_deadlines[enemy_team] = new_dl
				_tempo_cuts_by_team[enemy_team] = float(_tempo_cuts_by_team.get(enemy_team, 0.0)) + applied_cut
				res["target_team"] = enemy_team
				res["new_deadline"] = new_dl
				res["cut_seconds"] = applied_cut
			else:
				res["blocked_by_shield"] = true

		"tactician_plunder":
			_plunder_teams[team] = true
			res["plunder_active"] = true

		"analyst_split":
			if q_type == "multiple_choice":
				var elim: Array = question_bank.get_bishop_eliminated_indices(q_id)
				_eliminated_indices_by_team[team] = elim
				res["kind"] = "mc_eliminate"
				res["eliminated_indices"] = elim
			else:
				var rng_info: Dictionary = question_bank.get_numeric_narrow_range(q_id, active_locale)
				_numeric_range_by_team[team] = rng_info
				res["kind"] = "numeric_range"
				res["numeric_range"] = rng_info

		"analyst_hint":
			var hint_txt: String = question_bank.get_question_hint(q_id, active_locale)
			if hint_txt.is_empty():
				var cat_key: String = QuestionBank.get_category_localization_key(q_cat)
				hint_txt = "%s • S%d" % [TranslationServer.translate(cat_key), tier]
			_hint_text_by_team[team] = hint_txt
			res["hint_text"] = hint_txt

		"analyst_domain_shift":
			var shifted_q: Dictionary = _draw_and_track_duel_question(tier, "", q_cat)
			_pending_duel["question"] = shifted_q
			_duel_elapsed = 0.0
			_submitted_answers.clear()
			_eliminated_indices_by_team = {GameTypes.Team.ALPHA: [], GameTypes.Team.BRAVO: []}
			_hint_text_by_team = {GameTypes.Team.ALPHA: "", GameTypes.Team.BRAVO: ""}
			_numeric_range_by_team.clear()
			_phase_time_remaining = maxf(float(_team_deadlines[GameTypes.Team.ALPHA]), float(_team_deadlines[GameTypes.Team.BRAVO]))
			var payload_shift: Dictionary = _build_duel_payload()
			duel_question_updated.emit(payload_shift)
			res["replace_question"] = true
			res["duel_state"] = payload_shift

		"strategist_time":
			var own_dl: float = float(_team_deadlines.get(team, 10.0)) + GameTypes.DOCTRINE_EXTRA_TIME_SECONDS
			_team_deadlines[team] = own_dl
			_phase_time_remaining = maxf(_phase_time_remaining, own_dl - _duel_elapsed)
			res["new_deadline"] = own_dl

		"strategist_iron_defense":
			_iron_defense_team = team
			res["iron_defense_active"] = true

		"strategist_shield_seal":
			_shield_seal_teams[team] = true
			_plunder_teams.erase(enemy_team)
			_gambit_teams.erase(enemy_team)
			_double_answer_teams.erase(enemy_team)
			_silenced_teams.erase(team)
			if _iron_defense_team == enemy_team:
				_iron_defense_team = GameTypes.Team.NONE
			if _counter_strike_team == enemy_team:
				_counter_strike_team = GameTypes.Team.NONE
			var restored: float = float(_tempo_cuts_by_team.get(team, 0.0))
			if restored > 0.0:
				_team_deadlines[team] = float(_team_deadlines.get(team, 10.0)) + restored
				_tempo_cuts_by_team.erase(team)
			res["shield_seal_active"] = true

		"champion_gambit":
			_gambit_teams[team] = true
			if not _shield_seal_teams.has(enemy_team):
				var g_cur_dl: float = float(_team_deadlines.get(enemy_team, 10.0))
				var g_floor: float = maxf(_duel_elapsed + 1.0, GameTypes.DOCTRINE_MIN_DUEL_SECONDS)
				var g_new_dl: float = maxf(g_floor, g_cur_dl - GameTypes.DOCTRINE_GAMBIT_CUT_SECONDS)
				var g_cut: float = maxf(0.0, g_cur_dl - g_new_dl)
				_team_deadlines[enemy_team] = g_new_dl
				_tempo_cuts_by_team[enemy_team] = float(_tempo_cuts_by_team.get(enemy_team, 0.0)) + g_cut
				res["target_team"] = enemy_team
				res["new_deadline"] = g_new_dl
			else:
				res["blocked_by_shield"] = true

		"champion_escalate":
			_pending_duel["tier"] = 3
			var hard_q: Dictionary = _draw_and_track_duel_question(3)
			_pending_duel["question"] = hard_q
			_duel_elapsed = 0.0
			_submitted_answers.clear()
			_eliminated_indices_by_team = {GameTypes.Team.ALPHA: [], GameTypes.Team.BRAVO: []}
			_hint_text_by_team = {GameTypes.Team.ALPHA: "", GameTypes.Team.BRAVO: ""}
			_numeric_range_by_team.clear()
			_phase_time_remaining = maxf(float(_team_deadlines[GameTypes.Team.ALPHA]), float(_team_deadlines[GameTypes.Team.BRAVO]))
			var payload_esc: Dictionary = _build_duel_payload()
			duel_question_updated.emit(payload_esc)
			res["replace_question"] = true
			res["duel_state"] = payload_esc

		"champion_domain_will":
			var target_cat: String = extra_param.strip_edges().to_lower()
			if not (target_cat in QuestionBank.GENERAL_KNOWLEDGE_CATEGORIES):
				for cand: String in QuestionBank.GENERAL_KNOWLEDGE_CATEGORIES:
					if cand != q_cat:
						target_cat = cand
						break
			var chosen_q: Dictionary = _draw_and_track_duel_question(tier, target_cat)
			_pending_duel["question"] = chosen_q
			_duel_elapsed = 0.0
			_submitted_answers.clear()
			_eliminated_indices_by_team = {GameTypes.Team.ALPHA: [], GameTypes.Team.BRAVO: []}
			_hint_text_by_team = {GameTypes.Team.ALPHA: "", GameTypes.Team.BRAVO: ""}
			_numeric_range_by_team.clear()
			_phase_time_remaining = maxf(float(_team_deadlines[GameTypes.Team.ALPHA]), float(_team_deadlines[GameTypes.Team.BRAVO]))
			var payload_will: Dictionary = _build_duel_payload()
			duel_question_updated.emit(payload_will)
			res["replace_question"] = true
			res["preferred_category"] = target_cat
			res["duel_state"] = payload_will

		"opportunist_double":
			_double_answer_teams[team] = true
			res["double_answer_active"] = true

		"opportunist_counter":
			_counter_strike_team = team
			res["counter_strike_active"] = true

		"opportunist_silence":
			if not _shield_seal_teams.has(enemy_team):
				_silenced_teams[enemy_team] = true
				res["silenced_team"] = enemy_team
			else:
				res["blocked_by_shield"] = true

	_doctrine_effects_log.append({
		"team": team,
		"seat_id": seat_id,
		"seal_id": seal_id,
		"name_key": str(seal.get("name_key", "")),
	})
	res["tools_state"] = get_piece_tactical_tools_state(seat_id)
	return res


func _pick_team_best_submission(team: int) -> Dictionary:
	var best: Dictionary = {}
	for sid: String in get_team_seat_ids(team):
		var sub: Dictionary = _submitted_answers.get(sid, {})
		if sub.is_empty():
			continue
		if best.is_empty():
			best = sub
			continue
		var cur_ok: bool = bool(sub.get("is_correct", false))
		var best_ok: bool = bool(best.get("is_correct", false))
		if cur_ok and not best_ok:
			best = sub
		elif cur_ok == best_ok and int(sub.get("response_time_ms", 999999)) < int(best.get("response_time_ms", 999999)):
			best = sub
	return best


func _finish_match(w_team: int, reason: String) -> void:
	winner_team = w_team
	end_reason = reason
	_pending_draw_offer.clear()
	question_bank.save_seen_history()
	_enter_phase(TurnPhase.MATCH_OVER, 0.0)
	match_ended.emit(winner_team, reason)
