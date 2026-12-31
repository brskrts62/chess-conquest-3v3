class_name MatchManager
extends RefCounted
## Server-authoritative 19-turn (+ Overtime) 2+1 Act Single-Stage match orchestrator
## combining BoardState, MoveRules, QuestionBank, TurnResolver, Dynamic Captaincy,
## Zero-Floor Scoring, Center 4-Square Control, and Turn 12+ Surrender Protocol.

signal phase_changed(new_phase: int, duration_seconds: float)
signal turn_resolved(turn_summary: Dictionary)
signal match_ended(winner_team: int, reason: String)
signal captain_changed(team: int, new_captain_id: String, reason: String)
signal captain_transfer_vote_updated(team: int, state: Dictionary)
signal surrender_vote_updated(team: int, state: Dictionary)
signal team_signal_emitted(team: int, piece_id: String, signal_id: int)
signal auction_resolved(result: Dictionary)
signal promotion_requested(piece_id: String, team: int)
signal piece_promoted(piece_id: String, new_role: int)
signal king_escaped(team: int, old_coord: Vector2i, new_coord: Vector2i)

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")

const LEADER_VOTE_TIMEOUT_SECONDS: float = 6.0
const LEADER_VOTE_BOT_DELAY_FIRST: float = 1.0
const LEADER_VOTE_BOT_DELAY_STEP: float = 0.4

var board: BoardState = BoardState.new()
var question_bank: QuestionBank = QuestionBank.new()
var turn_resolver: TurnResolver = TurnResolver.new()
var match_stats: MatchStats = MatchStats.new()

var active_locale: String = "tr"
var winner_team: int = GameTypes.Team.NONE

var team_scores: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}
var individual_scores: Dictionary = {}
var black_tile_correct: Dictionary = {}
var team_captains: Dictionary = {
	GameTypes.Team.ALPHA: "",
	GameTypes.Team.BRAVO: "",
}

var _captain_override_streak: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}
var _captain_transfer_requests: Dictionary = {
	GameTypes.Team.ALPHA: {},
	GameTypes.Team.BRAVO: {},
}

var _pending_actions: Dictionary = {}
var _team_move_votes: Dictionary = {}
var _locked_stage_action: Dictionary = {}
var _assigned_questions: Dictionary = {}
var _submitted_answers: Dictionary = {}
var _final_question_payload: Dictionary = {}
var _pending_final_attack: Dictionary = {}
var _golden_final_question: Dictionary = {}
var _team_risk_multipliers: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}

var _human_piece_ids: Array[String] = []
var _surrender_initiators: Dictionary = {}
var _active_surrender_votes: Dictionary = {}
var _active_captain_votes: Dictionary = {}
var _turn_signal_counts: Dictionary = {}
var _auction_state: Dictionary = {}
var _auction_completed_for_turn: bool = false
var _auction_advantage_team: int = GameTypes.Team.NONE
var _last_auction_winning_bid: int = 0
var _last_auction_summary: Dictionary = {}
var _pending_promotion: Dictionary = {}
var player_streaks: Dictionary = {}
var _current_question_duration: float = float(GameTypes.QUESTION_PHASE_SECONDS)
var match_settings: Dictionary = GameTypes.get_default_match_settings()
var _active_jokers_this_turn: Dictionary = {}
var _pawn_double_answer_pieces: Dictionary = {}
var _rook_time_shield_pieces: Dictionary = {}
var _queen_gambit_pieces: Dictionary = {}
var _enemy_time_caps: Dictionary = {}
var _turn_seat_bonuses: Dictionary = {}
var _tactical_tool_used: Dictionary = {}
var _blitz_focus_pieces: Dictionary = {}
var _stone_wall_pieces: Dictionary = {}
var _royal_surge_pieces: Dictionary = {}
var _grit_seal_pieces: Dictionary = {}
var _king_escaped_teams_this_turn: Dictionary = {}
var _phase_seq: int = 0


func apply_match_settings(settings: Dictionary) -> void:
	match_settings = GameTypes.sanitize_match_settings(settings)


func get_match_settings() -> Dictionary:
	return match_settings.duplicate(true)


func get_match_length() -> int:
	return int(match_settings.get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))


func get_question_timer_preset() -> int:
	return int(match_settings.get("question_timer", GameTypes.QuestionTimerPreset.STANDARD))


func get_bot_difficulty() -> int:
	return int(match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM))


func get_total_turns() -> int:
	var cfg: Dictionary = GameTypes.get_match_length_config(get_match_length())
	return int(cfg.get("total_turns", GameTypes.GOLDEN_FINAL_TURN))


func start_match(
	alpha_roles: Array[int] = [],
	bravo_roles: Array[int] = [],
	locale: String = "",
	questions_path: String = QuestionBank.DEFAULT_QUESTIONS_PATH,
	settings: Dictionary = {},
	alpha_piece_ids: Array[String] = [],
	bravo_piece_ids: Array[String] = []
) -> Error:
	if not settings.is_empty():
		apply_match_settings(settings)
	var prev_seen: Array[String] = question_bank.export_seen_question_ids()
	var prev_recent: Array[String] = question_bank.export_recent_question_ids()
	var load_err: Error = question_bank.load_from_file(questions_path)
	if load_err != OK:
		return load_err
	if not prev_seen.is_empty():
		question_bank.import_seen_question_ids(prev_seen)
	if not prev_recent.is_empty():
		question_bank.import_recent_question_ids(prev_recent)
	question_bank.reset_match_used_questions()

	active_locale = question_bank.resolve_locale(locale)
	var q_mix: int = int(match_settings.get("question_mix", GameTypes.QuestionMixProfile.BALANCED))
	board.setup_default_board(alpha_roles, bravo_roles, alpha_piece_ids, bravo_piece_ids, q_mix)
	match_stats.reset(board)
	winner_team = GameTypes.Team.NONE

	team_scores = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	individual_scores.clear()
	black_tile_correct.clear()
	player_streaks.clear()
	for seat_id: String in board.get_all_piece_ids():
		individual_scores[seat_id] = 0
		black_tile_correct[seat_id] = 0
		player_streaks[seat_id] = 0

	team_captains = {
		GameTypes.Team.ALPHA: "",
		GameTypes.Team.BRAVO: "",
	}
	_captain_override_streak = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_captain_transfer_requests = {
		GameTypes.Team.ALPHA: {},
		GameTypes.Team.BRAVO: {},
	}
	_team_risk_multipliers = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_surrender_initiators.clear()
	_active_surrender_votes.clear()
	_active_captain_votes.clear()
	_turn_signal_counts.clear()
	_golden_final_question.clear()
	_auction_state.clear()
	_auction_completed_for_turn = false
	_auction_advantage_team = GameTypes.Team.NONE
	_last_auction_winning_bid = 0
	_last_auction_summary.clear()
	_active_jokers_this_turn.clear()
	_pawn_double_answer_pieces.clear()
	_rook_time_shield_pieces.clear()
	_queen_gambit_pieces.clear()
	_enemy_time_caps.clear()
	_turn_seat_bonuses.clear()
	_tactical_tool_used.clear()
	_blitz_focus_pieces.clear()
	_stone_wall_pieces.clear()
	_royal_surge_pieces.clear()
	_grit_seal_pieces.clear()
	_king_escaped_teams_this_turn.clear()
	_pending_promotion.clear()
	_clear_turn_buffers()
	_final_question_payload.clear()
	_pending_final_attack.clear()

	_enter_phase(TurnResolver.TurnPhase.SELECTION)
	return OK


func get_phase() -> int:
	return turn_resolver.current_phase


func get_board() -> BoardState:
	return board


func get_question_bank() -> QuestionBank:
	return question_bank


func get_assigned_question(piece_id: String) -> Dictionary:
	return _assigned_questions.get(piece_id, {})


func get_final_question_payload() -> Dictionary:
	return _final_question_payload.duplicate(true)


func get_winner_team() -> int:
	return winner_team


func get_match_stats() -> MatchStats:
	return match_stats


func get_current_act() -> int:
	return GameTypes.get_match_act(board.current_turn, get_match_length())


func get_active_piece_id() -> String:
	var act: int = get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		return GameTypes.get_act1_active_piece_id_for_rosters(
			board.current_turn,
			board.get_team_piece_ids(GameTypes.Team.ALPHA),
			board.get_team_piece_ids(GameTypes.Team.BRAVO),
			get_match_length()
		)
	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return GameTypes.get_act2_active_piece_id_for_rosters(
			board.current_turn,
			board.get_team_piece_ids(GameTypes.Team.ALPHA),
			board.get_team_piece_ids(GameTypes.Team.BRAVO),
			get_match_length()
		)
	return ""


func get_active_attacking_team() -> int:
	var act: int = get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		var active_pid: String = get_active_piece_id()
		var p: BoardState.PieceState = board.get_piece(active_pid)
		return p.team if p != null else GameTypes.Team.NONE
	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return GameTypes.get_act2_attacking_team(board.current_turn, get_match_length())
	return GameTypes.Team.NONE


func get_team_score(team: int) -> int:
	return int(team_scores.get(team, 0))


func add_team_score(team: int, delta: int) -> int:
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return 0
	var next_score: int = maxi(0, get_team_score(team) + delta)
	team_scores[team] = next_score
	return next_score


func get_individual_score(piece_id: String) -> int:
	return int(individual_scores.get(piece_id, 0))


func get_black_tile_correct_count(piece_id: String) -> int:
	return int(black_tile_correct.get(piece_id, 0))


func get_team_captain(team: int) -> String:
	return str(team_captains.get(team, ""))


func get_locked_stage_action() -> Dictionary:
	return _locked_stage_action.duplicate(true)


func get_team_move_votes() -> Dictionary:
	return _team_move_votes.duplicate(true)


func get_golden_final_category() -> String:
	return str(_golden_final_question.get("category", ""))


func get_team_risk_multiplier(team: int) -> int:
	return int(_team_risk_multipliers.get(team, 0))


func has_all_risk_multipliers() -> bool:
	return int(_team_risk_multipliers.get(GameTypes.Team.ALPHA, 0)) > 0 and int(_team_risk_multipliers.get(GameTypes.Team.BRAVO, 0)) > 0


func get_stage_snapshot() -> Dictionary:
	var len_cfg: Dictionary = GameTypes.get_match_length_config(get_match_length())
	var alpha_sz: int = board.get_team_pieces(GameTypes.Team.ALPHA).size()
	var bravo_sz: int = board.get_team_pieces(GameTypes.Team.BRAVO).size()
	return {
		"turn": board.current_turn,
		"act": get_current_act(),
		"phase": get_phase(),
		"active_piece_id": get_active_piece_id(),
		"attacking_team": get_active_attacking_team(),
		"team_scores": team_scores.duplicate(),
		"team_captains": team_captains.duplicate(),
		"team_sizes": {
			GameTypes.Team.ALPHA: alpha_sz,
			GameTypes.Team.BRAVO: bravo_sz,
		},
		"format_label": GameTypes.format_match_roster_label(alpha_sz, bravo_sz),
		"center_counts": board.get_center_control_counts(),
		"center_owner": board.get_center_control_owner(),
		"locked_action": _locked_stage_action.duplicate(true),
		"golden_final_category": get_golden_final_category(),
		"risk_multipliers": _team_risk_multipliers.duplicate(),
		"winner_team": winner_team,
		"auction_state": get_public_auction_snapshot(),
		"last_auction_summary": _last_auction_summary.duplicate(true),
		"pending_promotion": _pending_promotion.duplicate(true),
		"player_streaks": player_streaks.duplicate(),
		"piece_joker_cooldowns": get_piece_joker_cooldowns(),
		"king_shield_turns": board._king_shield_turns.duplicate(),
		"king_escape_cooldown": board._king_escape_cooldown.duplicate(),
		"tactical_tools": get_all_tactical_tools_state(),
		"tile_categories": board.get_tile_categories_map(),
		"seats": match_stats.to_dict().get("seats", {}),
		"match_settings": get_match_settings(),
		"total_turns": int(len_cfg["total_turns"]),
		"overtime_start_turn": int(len_cfg["overtime_start"]),
		"surrender_min_turn": int(len_cfg["surrender_min_turn"]),
	}


func set_human_pieces(piece_ids: Array[String]) -> void:
	_human_piece_ids.clear()
	for pid: String in piece_ids:
		if not pid.is_empty() and not (pid in _human_piece_ids):
			_human_piece_ids.append(pid)


func set_roster_metadata(roster_seats: Dictionary) -> void:
	match_stats.apply_roster_metadata(roster_seats)
	var detected_humans: Array[String] = []
	for seat_id: String in board.get_all_piece_ids():
		if not roster_seats.has(seat_id):
			continue
		var seat: Dictionary = roster_seats[seat_id] as Dictionary
		var is_bot_val: bool = bool(seat.get("is_bot", not bool(seat.get("is_human", false))))
		if not is_bot_val:
			detected_humans.append(seat_id)
	if not roster_seats.is_empty():
		set_human_pieces(detected_humans)


func submit_move(piece_id: String, target_coord: Vector2i) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}

	var act: int = get_current_act()
	if act != GameTypes.MatchAct.ACT_1_OPENING and act != GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return {"accepted": false, "reason": "no_move_in_act"}

	if piece_id != get_active_piece_id():
		return {"accepted": false, "reason": "not_active_player"}

	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}

	if not MoveRules.is_valid_move(board, piece_id, target_coord):
		return {"accepted": false, "reason": "invalid_move"}

	var action: Dictionary = {
		"type": "move",
		"piece_id": piece_id,
		"target_coord": target_coord,
		"locked_by": "active_player",
	}
	_pending_actions[piece_id] = action
	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		_team_move_votes[piece_id] = action
	_locked_stage_action = action.duplicate(true)
	return {
		"accepted": true,
		"type": "move",
		"piece_id": piece_id,
		"target_coord": target_coord,
		"locked": true,
		"locked_by": "active_player",
	}


func submit_team_move_vote(voter_piece_id: String, target_piece_id: String, target_coord: Vector2i) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}
	if get_current_act() != GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return {"accepted": false, "reason": "wrong_act"}

	var atk_team: int = get_active_attacking_team()
	var voter: BoardState.PieceState = board.get_piece(voter_piece_id)
	var target_piece: BoardState.PieceState = board.get_piece(target_piece_id)
	if voter == null or target_piece == null:
		return {"accepted": false, "reason": "unknown_piece"}
	if voter.team != atk_team or target_piece.team != atk_team:
		return {"accepted": false, "reason": "not_attacking_team"}
	if _is_human_piece(voter_piece_id) and voter_piece_id != target_piece_id:
		return {"accepted": false, "reason": "not_own_piece"}

	var active_pid: String = get_active_piece_id()
	if _is_human_piece(active_pid):
		if voter_piece_id != active_pid:
			return {"accepted": false, "reason": "human_active_turn_protected"}
		if not MoveRules.is_valid_move(board, target_piece_id, target_coord):
			return {"accepted": false, "reason": "invalid_move"}
		var direct_lock_reason: String = "solo_player" if board.get_team_pieces(atk_team).size() <= 1 else "active_player"
		var direct_action: Dictionary = {
			"type": "move",
			"piece_id": target_piece_id,
			"target_coord": target_coord,
			"locked_by": direct_lock_reason,
		}
		_team_move_votes[voter_piece_id] = direct_action
		_pending_actions[voter_piece_id] = direct_action
		_locked_stage_action = direct_action.duplicate(true)
		return {
			"accepted": true,
			"type": "move",
			"piece_id": target_piece_id,
			"target_coord": target_coord,
			"locked": true,
			"locked_by": direct_lock_reason,
		}

	if not MoveRules.is_valid_move(board, target_piece_id, target_coord):
		return {"accepted": false, "reason": "invalid_move"}

	var vote: Dictionary = {
		"type": "move",
		"piece_id": target_piece_id,
		"target_coord": target_coord,
	}
	_team_move_votes[voter_piece_id] = vote
	_pending_actions[voter_piece_id] = vote

	var majority: Dictionary = _find_majority_team_vote()
	if not majority.is_empty():
		var lock_reason: String = "solo_player" if board.get_team_pieces(atk_team).size() <= 1 else "majority_2_of_3"
		_locked_stage_action = majority.duplicate(true)
		_locked_stage_action["locked_by"] = lock_reason
		return {
			"accepted": true,
			"type": "move",
			"piece_id": target_piece_id,
			"target_coord": target_coord,
			"locked": true,
			"locked_by": lock_reason,
		}

	return {
		"accepted": true,
		"type": "move",
		"piece_id": target_piece_id,
		"target_coord": target_coord,
		"locked": false,
	}


func submit_castle(piece_id: String) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}

	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}

	var act: int = get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		if piece_id != get_active_piece_id():
			return {"accepted": false, "reason": "not_active_player"}
		if not MoveRules.can_castle(board, piece.team, piece_id):
			return {"accepted": false, "reason": "castling_not_allowed"}
		var action: Dictionary = {
			"type": "castle",
			"piece_id": piece_id,
			"locked_by": "active_player",
		}
		_pending_actions[piece_id] = action
		_locked_stage_action = action.duplicate(true)
		return {"accepted": true, "type": "castle", "locked": true}

	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		if piece.team != get_active_attacking_team():
			return {"accepted": false, "reason": "not_attacking_team"}
		if not MoveRules.can_castle(board, piece.team, piece_id):
			return {"accepted": false, "reason": "castling_not_allowed"}
		var vote: Dictionary = {"type": "castle", "piece_id": piece_id}
		_team_move_votes[piece_id] = vote
		_pending_actions[piece_id] = vote
		if piece_id == get_active_piece_id() and _is_human_piece(piece_id):
			_locked_stage_action = vote.duplicate(true)
			_locked_stage_action["locked_by"] = "active_player"
			return {"accepted": true, "type": "castle", "locked": true, "locked_by": "active_player"}
		var majority: Dictionary = _find_majority_team_vote()
		if not majority.is_empty():
			var lock_reason_c: String = "solo_player" if board.get_team_pieces(piece.team).size() <= 1 else "majority_2_of_3"
			_locked_stage_action = majority.duplicate(true)
			_locked_stage_action["locked_by"] = lock_reason_c
			return {"accepted": true, "type": "castle", "locked": true, "locked_by": lock_reason_c}
		return {"accepted": true, "type": "castle", "locked": false}

	return {"accepted": false, "reason": "no_move_in_act"}


func execute_king_escape(piece_id: String, target_coord: Vector2i) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}
	var act: int = get_current_act()
	if act != GameTypes.MatchAct.ACT_1_OPENING and act != GameTypes.MatchAct.ACT_2_TEAM_WAR:
		return {"accepted": false, "reason": "no_move_in_act"}
	if piece_id != get_active_piece_id():
		return {"accepted": false, "reason": "not_active_player"}
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}
	if not board.can_use_king_escape(piece.team):
		return {"accepted": false, "reason": "king_escape_cooldown", "cooldown": board.get_king_escape_cooldown(piece.team)}

	var esc_res: Dictionary = MoveRules.execute_king_escape(board, piece.team, target_coord)
	if not bool(esc_res.get("success", false)):
		return {"accepted": false, "reason": str(esc_res.get("reason", "king_escape_not_allowed"))}

	_king_escaped_teams_this_turn[piece.team] = true
	king_escaped.emit(piece.team, esc_res["old_coord"], esc_res["new_coord"])
	return {
		"accepted": true,
		"success": true,
		"team": piece.team,
		"old_coord": esc_res["old_coord"],
		"new_coord": esc_res["new_coord"],
		"cooldown": esc_res["cooldown"],
	}


func submit_pass(piece_id: String) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}

	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}

	var act: int = get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		if piece_id != get_active_piece_id():
			return {"accepted": false, "reason": "not_active_player"}
		var action: Dictionary = {"type": "pass", "piece_id": piece_id, "locked_by": "active_player"}
		_pending_actions[piece_id] = action
		_locked_stage_action = action.duplicate(true)
		return {"accepted": true, "type": "pass", "locked": true}

	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		if piece.team != get_active_attacking_team():
			return {"accepted": false, "reason": "not_attacking_team"}
		var vote: Dictionary = {"type": "pass", "piece_id": piece_id}
		_team_move_votes[piece_id] = vote
		_pending_actions[piece_id] = vote
		if piece_id == get_active_piece_id() and _is_human_piece(piece_id):
			_locked_stage_action = vote.duplicate(true)
			_locked_stage_action["locked_by"] = "active_player"
			return {"accepted": true, "type": "pass", "locked": true, "locked_by": "active_player"}
		var majority: Dictionary = _find_majority_team_vote()
		if not majority.is_empty():
			var lock_reason_p: String = "solo_player" if board.get_team_pieces(piece.team).size() <= 1 else "majority_2_of_3"
			_locked_stage_action = majority.duplicate(true)
			_locked_stage_action["locked_by"] = lock_reason_p
			return {"accepted": true, "type": "pass", "locked": true, "locked_by": lock_reason_p}
		return {"accepted": true, "type": "pass", "locked": false}

	return {"accepted": true, "type": "pass"}


func submit_risk_multiplier(team_or_piece: Variant, multiplier: int) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}
	if get_current_act() != GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		return {"accepted": false, "reason": "not_golden_final"}
	if not (multiplier in [GameTypes.RiskMultiplier.SAFE, GameTypes.RiskMultiplier.BOLD, GameTypes.RiskMultiplier.ALL_IN]):
		return {"accepted": false, "reason": "invalid_multiplier"}

	var team: int = GameTypes.Team.NONE
	if typeof(team_or_piece) == TYPE_INT:
		team = int(team_or_piece)
	elif typeof(team_or_piece) == TYPE_STRING:
		var piece: BoardState.PieceState = board.get_piece(str(team_or_piece))
		if piece != null:
			team = piece.team

	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return {"accepted": false, "reason": "invalid_team"}

	_team_risk_multipliers[team] = multiplier
	return {"accepted": true, "team": team, "multiplier": multiplier}


func _is_human_piece(piece_id: String) -> bool:
	return piece_id in _human_piece_ids


func request_captain_transfer(voter_piece_id: String) -> Dictionary:
	var act: int = get_current_act()
	if act < GameTypes.MatchAct.ACT_2_TEAM_WAR or (act != GameTypes.MatchAct.ACT_2_TEAM_WAR and act != GameTypes.MatchAct.ACT_3_GOLDEN_FINAL):
		return {"ok": false, "reason": "not_in_act2"}
	var piece: BoardState.PieceState = board.get_piece(voter_piece_id)
	if piece == null:
		return {"ok": false, "reason": "unknown_piece"}
	var team: int = piece.team
	if board.get_team_pieces(team).size() <= 1:
		return {"ok": false, "reason": "solo_team"}
	var current_cap: String = get_team_captain(team)
	if current_cap.is_empty():
		_elect_initial_captains_for_act2()
		current_cap = get_team_captain(team)
	if voter_piece_id == current_cap:
		return {"ok": false, "reason": "captain_cannot_request"}

	if _active_captain_votes.has(team):
		return vote_captain_transfer(voter_piece_id, true)

	var votes: Dictionary = {voter_piece_id: true}
	var declines: Dictionary = {}
	var pending_bots: Array[Dictionary] = []

	var cap_is_human: bool = _is_human_piece(current_cap)
	var voter_is_human: bool = _is_human_piece(voter_piece_id)
	if not cap_is_human and voter_is_human:
		var bot_idx: int = 0
		for teammate: BoardState.PieceState in board.get_team_pieces(team):
			if teammate.piece_id != current_cap and teammate.piece_id != voter_piece_id and not _is_human_piece(teammate.piece_id):
				pending_bots.append({
					"piece_id": teammate.piece_id,
					"remaining": LEADER_VOTE_BOT_DELAY_FIRST + float(bot_idx) * LEADER_VOTE_BOT_DELAY_STEP,
					"agree": true,
				})
				bot_idx += 1

	var vote_state: Dictionary = {
		"team": team,
		"initiator": voter_piece_id,
		"current_captain": current_cap,
		"votes": votes,
		"declines": declines,
		"time_remaining": LEADER_VOTE_TIMEOUT_SECONDS,
		"status": "active",
		"new_captain_id": "",
		"pending_bot_votes": pending_bots,
	}
	_active_captain_votes[team] = vote_state
	_captain_transfer_requests[team] = votes.duplicate()
	captain_transfer_vote_updated.emit(team, _make_public_captain_vote_state(vote_state))
	return {
		"ok": true,
		"transferred": false,
		"vote_started": true,
		"team": team,
		"vote_count": votes.size(),
	}


func vote_captain_transfer(voter_piece_id: String, agree: bool) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece(voter_piece_id)
	if piece == null:
		return {"ok": false, "reason": "unknown_piece"}
	var team: int = piece.team
	if board.get_team_pieces(team).size() <= 1:
		return {"ok": false, "reason": "solo_team"}
	if not _active_captain_votes.has(team):
		return {"ok": false, "reason": "no_active_vote"}

	var vote_state: Dictionary = _active_captain_votes[team] as Dictionary
	var current_cap: String = str(vote_state.get("current_captain", get_team_captain(team)))
	if voter_piece_id == current_cap:
		return {"ok": false, "reason": "captain_cannot_vote"}

	var votes: Dictionary = vote_state.get("votes", {})
	var declines: Dictionary = vote_state.get("declines", {})
	if votes.has(voter_piece_id) or declines.has(voter_piece_id):
		return {"ok": false, "reason": "already_voted"}

	if agree:
		votes[voter_piece_id] = true
	else:
		declines[voter_piece_id] = true
	vote_state["votes"] = votes
	vote_state["declines"] = declines
	_captain_transfer_requests[team] = votes.duplicate()

	var initiator: String = str(vote_state.get("initiator", ""))
	var team_sz: int = maxi(1, board.get_team_pieces(team).size())
	if votes.size() >= 2:
		var preferred: String = initiator if (not _is_human_piece(current_cap) and _is_human_piece(initiator)) else ""
		var new_cap: String = _transfer_captain(team, current_cap, "transfer_vote", preferred)
		_active_captain_votes.erase(team)
		captain_transfer_vote_updated.emit(team, {
			"team": team,
			"initiator": initiator,
			"current_captain": current_cap,
			"votes": votes.duplicate(true),
			"declines": declines.duplicate(true),
			"vote_count": votes.size(),
			"total_members": team_sz,
			"status": "approved",
			"new_captain_id": new_cap,
			"time_remaining": 0.0,
		})
		return {
			"ok": true,
			"transferred": true,
			"team": team,
			"new_captain_id": new_cap,
			"vote_count": votes.size(),
		}

	if team_sz - 1 - declines.size() < 2:
		_active_captain_votes.erase(team)
		_captain_transfer_requests[team] = {}
		captain_transfer_vote_updated.emit(team, {
			"team": team,
			"initiator": initiator,
			"current_captain": current_cap,
			"votes": votes.duplicate(true),
			"declines": declines.duplicate(true),
			"vote_count": votes.size(),
			"total_members": team_sz,
			"status": "rejected",
			"rejected_by": voter_piece_id,
			"new_captain_id": "",
			"time_remaining": 0.0,
		})
		return {
			"ok": true,
			"transferred": false,
			"rejected": true,
			"team": team,
			"vote_count": votes.size(),
		}

	_active_captain_votes[team] = vote_state
	captain_transfer_vote_updated.emit(team, _make_public_captain_vote_state(vote_state))
	return {
		"ok": true,
		"transferred": false,
		"team": team,
		"vote_count": votes.size(),
	}


func get_active_captain_vote(team: int) -> Dictionary:
	if not _active_captain_votes.has(team):
		return {}
	return _make_public_captain_vote_state(_active_captain_votes[team] as Dictionary)


func _make_public_captain_vote_state(vote_state: Dictionary) -> Dictionary:
	var votes: Dictionary = vote_state.get("votes", {})
	var declines: Dictionary = vote_state.get("declines", {})
	var v_team: int = int(vote_state.get("team", GameTypes.Team.NONE))
	var team_sz: int = maxi(1, board.get_team_pieces(v_team).size())
	return {
		"team": v_team,
		"initiator": str(vote_state.get("initiator", "")),
		"current_captain": str(vote_state.get("current_captain", "")),
		"votes": votes.duplicate(true),
		"declines": declines.duplicate(true),
		"vote_count": votes.size(),
		"total_members": team_sz,
		"status": str(vote_state.get("status", "active")),
		"new_captain_id": str(vote_state.get("new_captain_id", "")),
		"time_remaining": float(vote_state.get("time_remaining", 0.0)),
	}


func _cancel_active_captain_votes() -> void:
	if _active_captain_votes.is_empty():
		return
	var teams: Array = _active_captain_votes.keys()
	_active_captain_votes.clear()
	for t_var: Variant in teams:
		var team: int = int(t_var)
		_captain_transfer_requests[team] = {}
		captain_transfer_vote_updated.emit(team, {
			"team": team,
			"status": "cancelled",
			"cancelled": true,
			"vote_count": 0,
			"total_members": maxi(1, board.get_team_pieces(team).size()),
		})


func tick_captain_votes(delta: float) -> void:
	if _active_captain_votes.is_empty():
		return
	var dt: float = maxf(0.0, delta)
	for t_var: Variant in _active_captain_votes.keys():
		var team: int = int(t_var)
		if not _active_captain_votes.has(team):
			continue
		var vote_state: Dictionary = _active_captain_votes[team] as Dictionary
		vote_state["time_remaining"] = maxf(0.0, float(vote_state.get("time_remaining", 0.0)) - dt)

		var pending: Array = vote_state.get("pending_bot_votes", [])
		var remaining_pending: Array[Dictionary] = []
		var due_bots: Array[Dictionary] = []
		for item_v: Variant in pending:
			var item: Dictionary = item_v as Dictionary
			var rem: float = float(item.get("remaining", 0.0)) - dt
			if rem <= 0.0:
				due_bots.append(item)
			else:
				item["remaining"] = rem
				remaining_pending.append(item)
		vote_state["pending_bot_votes"] = remaining_pending
		_active_captain_votes[team] = vote_state

		for bot_item: Dictionary in due_bots:
			if not _active_captain_votes.has(team):
				break
			vote_captain_transfer(str(bot_item.get("piece_id", "")), bool(bot_item.get("agree", true)))

		if _active_captain_votes.has(team):
			var refreshed: Dictionary = _active_captain_votes[team] as Dictionary
			if float(refreshed.get("time_remaining", 0.0)) <= 0.0:
				var votes: Dictionary = refreshed.get("votes", {})
				var initiator: String = str(refreshed.get("initiator", ""))
				_active_captain_votes.erase(team)
				_captain_transfer_requests[team] = {}
				captain_transfer_vote_updated.emit(team, {
					"team": team,
					"initiator": initiator,
					"status": "expired",
					"cancelled": true,
					"vote_count": votes.size(),
					"total_members": maxi(1, board.get_team_pieces(team).size()),
				})


func send_team_signal(piece_id: String, signal_id: int) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"ok": false, "reason": "unknown_piece"}
	if not (signal_id in [
		GameTypes.TeamSignal.GOT_THIS,
		GameTypes.TeamSignal.PUSH_KING,
		GameTypes.TeamSignal.HOLD_CENTER,
		GameTypes.TeamSignal.PLAY_SAFE,
	]):
		return {"ok": false, "reason": "invalid_signal"}

	var used: int = int(_turn_signal_counts.get(piece_id, 0))
	if used >= GameTypes.TEAM_SIGNAL_MAX_PER_TURN:
		return {"ok": false, "reason": "signal_rate_limited", "remaining": 0}

	_turn_signal_counts[piece_id] = used + 1
	team_signal_emitted.emit(piece.team, piece_id, signal_id)
	return {
		"ok": true,
		"team": piece.team,
		"piece_id": piece_id,
		"signal_id": signal_id,
		"remaining": GameTypes.TEAM_SIGNAL_MAX_PER_TURN - (used + 1),
	}


func request_surrender(requester_piece_id: String) -> Dictionary:
	if get_phase() == TurnResolver.TurnPhase.MATCH_OVER:
		return {"ok": false, "reason": "match_already_over"}
	var min_surr_turn: int = int(GameTypes.get_match_length_config(get_match_length())["surrender_min_turn"])
	if board.current_turn < min_surr_turn:
		return {"ok": false, "reason": "surrender_too_early", "min_turn": min_surr_turn}
	if _surrender_initiators.has(requester_piece_id):
		return {"ok": false, "reason": "surrender_already_used"}

	var piece: BoardState.PieceState = board.get_piece(requester_piece_id)
	if piece == null:
		return {"ok": false, "reason": "unknown_piece"}

	var team: int = piece.team
	_surrender_initiators[requester_piece_id] = true

	var human_teammates: Array[String] = _get_active_human_teammates(team)
	if human_teammates.size() <= 1:
		_execute_surrender(team)
		return {
			"ok": true,
			"surrendered": true,
			"team": team,
			"winner_team": winner_team,
		}

	var votes: Dictionary = {}
	for h_id: String in human_teammates:
		votes[h_id] = (h_id == requester_piece_id)
	var required_majority: int = int(human_teammates.size() / 2) + 1
	var vote_state: Dictionary = {
		"initiator": requester_piece_id,
		"required": human_teammates.duplicate(),
		"required_majority": required_majority,
		"votes": votes,
		"declines": {},
	}
	_active_surrender_votes[team] = vote_state
	surrender_vote_updated.emit(team, vote_state.duplicate(true))
	return {
		"ok": true,
		"surrendered": false,
		"pending_majority": true,
		"pending_unanimity": true,
		"required_count": human_teammates.size(),
		"required_majority": required_majority,
	}


func vote_surrender(voter_piece_id: String, agree: bool) -> Dictionary:
	if get_phase() == TurnResolver.TurnPhase.MATCH_OVER:
		return {"ok": false, "reason": "match_already_over"}
	var piece: BoardState.PieceState = board.get_piece(voter_piece_id)
	if piece == null:
		return {"ok": false, "reason": "unknown_piece"}

	var team: int = piece.team
	if board.get_team_pieces(team).size() <= 1:
		return {"ok": false, "reason": "solo_team"}
	if not _active_surrender_votes.has(team):
		return {"ok": false, "reason": "no_active_vote"}

	var vote_state: Dictionary = _active_surrender_votes[team] as Dictionary
	var required: Array = vote_state.get("required", [])
	if not (voter_piece_id in required):
		return {"ok": false, "reason": "not_eligible_voter"}

	var required_majority: int = int(vote_state.get("required_majority", int(required.size() / 2) + 1))
	var votes: Dictionary = vote_state.get("votes", {})
	var declines: Dictionary = vote_state.get("declines", {})

	if agree:
		votes[voter_piece_id] = true
		declines.erase(voter_piece_id)
	else:
		declines[voter_piece_id] = true
		votes[voter_piece_id] = false

	vote_state["votes"] = votes
	vote_state["declines"] = declines
	_active_surrender_votes[team] = vote_state

	var agree_count: int = 0
	var decline_count: int = 0
	for req_id: Variant in required:
		var s_req: String = str(req_id)
		if bool(votes.get(s_req, false)):
			agree_count += 1
		elif bool(declines.get(s_req, false)):
			decline_count += 1

	if agree_count >= required_majority:
		_active_surrender_votes.erase(team)
		_execute_surrender(team)
		return {"ok": true, "resolved": true, "surrendered": true, "winner_team": winner_team}

	if (required.size() - decline_count) < required_majority:
		_active_surrender_votes.erase(team)
		surrender_vote_updated.emit(team, {"cancelled": true, "rejected_by": voter_piece_id})
		return {"ok": true, "resolved": true, "surrendered": false, "reason": "surrender_rejected"}

	surrender_vote_updated.emit(team, vote_state.duplicate(true))
	return {"ok": true, "resolved": false, "surrendered": false}


func get_public_auction_snapshot() -> Dictionary:
	if _auction_state.is_empty():
		return {}
	var bids: Dictionary = _auction_state.get("bids", {})
	var submitted: Dictionary = {}
	for t: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		submitted[t] = bids.has(t)
	return {
		"active": true,
		"target_coord": _auction_state.get("target_coord", [-1, -1]),
		"attacking_team": int(_auction_state.get("attacking_team", GameTypes.Team.NONE)),
		"submitted": submitted,
		"team_scores": team_scores.duplicate(),
	}


func has_all_auction_bids() -> bool:
	if _auction_state.is_empty():
		return false
	var bids: Dictionary = _auction_state.get("bids", {})
	return bids.has(GameTypes.Team.ALPHA) and bids.has(GameTypes.Team.BRAVO)


func submit_auction_bid(team_or_piece: Variant, bid_amount: int) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.AUCTION or _auction_state.is_empty():
		return {"accepted": false, "reason": "wrong_phase"}
	if bid_amount < 0:
		return {"accepted": false, "reason": "invalid_bid"}
	if bid_amount > GameTypes.AUCTION_MAX_BID:
		return {"accepted": false, "reason": "bid_exceeds_max"}

	var team: int = GameTypes.Team.NONE
	if typeof(team_or_piece) == TYPE_INT:
		team = int(team_or_piece)
	elif typeof(team_or_piece) == TYPE_STRING:
		var piece: BoardState.PieceState = board.get_piece(str(team_or_piece))
		if piece != null:
			team = piece.team
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return {"accepted": false, "reason": "invalid_team"}

	var bids: Dictionary = _auction_state.get("bids", {})
	if bids.has(team):
		return {"accepted": false, "reason": "already_bid"}
	if bid_amount > get_team_score(team):
		return {"accepted": false, "reason": "insufficient_points"}

	bids[team] = bid_amount
	_auction_state["bids"] = bids
	if typeof(team_or_piece) == TYPE_STRING:
		var submitters: Dictionary = _auction_state.get("bid_submitters", {})
		submitters[team] = str(team_or_piece)
		_auction_state["bid_submitters"] = submitters
	return {"accepted": true, "team": team, "bid": bid_amount}


func resolve_auction() -> Dictionary:
	if _auction_state.is_empty():
		return {"winner_team": GameTypes.Team.NONE, "winning_bid": 0}

	var bids: Dictionary = _auction_state.get("bids", {})
	var atk_team: int = int(_auction_state.get("attacking_team", GameTypes.Team.ALPHA))
	var bid_a: int = int(bids.get(GameTypes.Team.ALPHA, 0))
	var bid_b: int = int(bids.get(GameTypes.Team.BRAVO, 0))

	var win_team: int = GameTypes.Team.NONE
	var win_bid: int = 0
	if bid_a > bid_b:
		win_team = GameTypes.Team.ALPHA
		win_bid = bid_a
	elif bid_b > bid_a:
		win_team = GameTypes.Team.BRAVO
		win_bid = bid_b
	elif bid_a > 0:
		win_team = atk_team
		win_bid = bid_a

	var pending_stake: int = 0
	if win_team != GameTypes.Team.NONE and win_bid > 0:
		pending_stake = win_bid
		var submitters: Dictionary = _auction_state.get("bid_submitters", {})
		var win_pid: String = str(submitters.get(win_team, ""))
		if win_pid.is_empty():
			var act_pid: String = get_active_piece_id()
			var act_piece: BoardState.PieceState = board.get_piece(act_pid)
			if act_piece != null and act_piece.team == win_team:
				win_pid = act_pid
		if win_pid.is_empty():
			win_pid = get_team_captain(win_team)
		if win_pid.is_empty():
			var team_pieces: Array[BoardState.PieceState] = board.get_team_pieces(win_team)
			if not team_pieces.is_empty():
				win_pid = team_pieces[0].piece_id
		if not win_pid.is_empty():
			match_stats.record_auction_win(win_pid)

	_auction_advantage_team = win_team
	_last_auction_winning_bid = win_bid
	_auction_completed_for_turn = true
	var result: Dictionary = {
		"winner_team": win_team,
		"winning_bid": win_bid,
		"pending_stake": pending_stake,
		"transferred_to_team": GameTypes.Team.NONE,
		"alpha_bid": bid_a,
		"bravo_bid": bid_b,
		"target_coord": _auction_state.get("target_coord", [-1, -1]),
	}
	_last_auction_summary = result.duplicate(true)
	_auction_state.clear()
	auction_resolved.emit(result)
	advance_to_question_phase()
	return result


func get_last_auction_summary() -> Dictionary:
	return _last_auction_summary.duplicate(true)


func _settle_pending_auction_stake(round_winner_team: int, events: Array[Dictionary]) -> Dictionary:
	if _auction_advantage_team == GameTypes.Team.NONE or _last_auction_winning_bid <= 0:
		return {}
	if round_winner_team == GameTypes.Team.NONE or round_winner_team == _auction_advantage_team:
		return {}
	var loser_team: int = _auction_advantage_team
	if _team_has_rook_time_shield(loser_team):
		var shield_ev: Dictionary = {
			"type": "rook_time_shield_protected",
			"team": loser_team,
			"bid_protected": _last_auction_winning_bid,
		}
		events.append(shield_ev)
		return shield_ev
	var seize_team: int = GameTypes.get_enemy_team(loser_team)
	var available: int = get_team_score(loser_team)
	var seized: int = mini(_last_auction_winning_bid, maxi(0, available))
	if seized > 0:
		add_team_score(loser_team, -seized)
		add_team_score(seize_team, seized)
	var ev: Dictionary = {
		"type": "auction_bid_seized",
		"loser_team": loser_team,
		"winner_team": seize_team,
		"bid_seized": seized,
	}
	events.append(ev)
	return ev


func submit_promotion_choice(piece_id: String, chosen_role: int) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.PROMOTION or _pending_promotion.is_empty():
		return {"accepted": false, "reason": "wrong_phase"}
	var pending_pid: String = str(_pending_promotion.get("piece_id", ""))
	if piece_id != pending_pid:
		return {"accepted": false, "reason": "not_promoting_piece"}

	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if not MoveRules.apply_promotion_choice(piece, chosen_role):
		return {"accepted": false, "reason": "invalid_promotion_role"}

	var promo_turn: int = int(_pending_promotion.get("turn", maxi(1, board.current_turn - 1)))
	board.recalculate_supply_lines()
	match_stats.sync_roles_from_board(board)
	match_stats.record_promotion(piece_id, chosen_role, promo_turn)
	_pending_promotion.clear()
	piece_promoted.emit(piece_id, chosen_role)

	_clear_turn_buffers()
	var len_cfg_promo: Dictionary = GameTypes.get_match_length_config(get_match_length())
	if board.current_turn == int(len_cfg_promo["act2_start"]):
		_elect_initial_captains_for_act2()
	elif board.current_turn == int(len_cfg_promo["golden_final_turn"]):
		_golden_final_question = question_bank.draw_question_for_golden_final(active_locale)
	_enter_phase(TurnResolver.TurnPhase.SELECTION)
	return {"accepted": true, "piece_id": piece_id, "new_role": chosen_role}


func advance_to_question_phase() -> Dictionary:
	var cur_phase: int = get_phase()
	if cur_phase != TurnResolver.TurnPhase.SELECTION and cur_phase != TurnResolver.TurnPhase.AUCTION:
		return {}

	_assigned_questions.clear()
	_submitted_answers.clear()

	var act: int = get_current_act()
	if cur_phase == TurnResolver.TurnPhase.SELECTION and act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		_ensure_captains_elected()
		_finalize_act2_selection()

	if act == GameTypes.MatchAct.ACT_1_OPENING or act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		var action_type: String = str(_locked_stage_action.get("type", ""))
		if action_type == "move":
			var target_coord: Vector2i = _locked_stage_action.get("target_coord", Vector2i(-1, -1))
			var tile: BoardTile = board.get_tile(target_coord)
			if tile != null:
				if cur_phase == TurnResolver.TurnPhase.SELECTION and tile.is_power_star() and not _auction_completed_for_turn:
					if get_team_score(GameTypes.Team.ALPHA) <= 0 and get_team_score(GameTypes.Team.BRAVO) <= 0:
						_auction_completed_for_turn = true
						_auction_advantage_team = GameTypes.Team.NONE
						_last_auction_winning_bid = 0
						_last_auction_summary.clear()
					else:
						_auction_state = {
							"target_coord": [target_coord.x, target_coord.y],
							"attacking_team": get_active_attacking_team(),
							"bids": {},
						}
						_enter_phase(TurnResolver.TurnPhase.AUCTION)
						return {}
				var q_payload: Dictionary = {}
				if tile.is_king_base():
					var q_mix_cfg: int = int(match_settings.get("question_mix", GameTypes.QuestionMixProfile.BALANCED))
					q_payload = question_bank.draw_question_for_king_siege(active_locale, q_mix_cfg)
				else:
					var preferred_tiers: Array[int] = [1, 2]
					if tile.is_power_star():
						preferred_tiers = [3, 2]
					elif GameTypes.is_center_2_star_coord(target_coord) or tile.base_color_type == GameTypes.TileType.BLACK or act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
						preferred_tiers = [2, 3, 1]
					q_payload = question_bank.draw_question_for_tile(
						tile.tile_type,
						tile.base_color_type,
						active_locale,
						false,
						tile.category,
						preferred_tiers
					)
				_assign_shared_question_to_all(q_payload)
	elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			if int(_team_risk_multipliers.get(team, 0)) <= 0:
				_team_risk_multipliers[team] = GameTypes.RiskMultiplier.SAFE
		if _golden_final_question.is_empty():
			_golden_final_question = question_bank.draw_question_for_golden_final(active_locale)
		_assign_shared_question_to_all(_golden_final_question)
	elif act == GameTypes.MatchAct.OVERTIME:
		var ot_payload: Dictionary = question_bank.draw_question_for_golden_final(active_locale)
		_assign_shared_question_to_all(ot_payload)

	_enter_phase(TurnResolver.TurnPhase.QUESTION)
	return _assigned_questions.duplicate(true)


func use_bishop_support(bishop_id: String, ally_piece_id: String) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.QUESTION:
		return {"ok": false, "reason": "wrong_phase"}

	var bishop: BoardState.PieceState = board.get_piece(bishop_id)
	var ally: BoardState.PieceState = board.get_piece(ally_piece_id)
	if bishop == null or ally == null:
		return {"ok": false, "reason": "unknown_piece"}
	if bishop.role != GameTypes.PieceRole.BISHOP:
		return {"ok": false, "reason": "not_a_bishop"}
	if bishop.team != ally.team:
		return {"ok": false, "reason": "not_an_ally"}
	if bishop.ability_cooldown > 0:
		return {"ok": false, "reason": "on_cooldown", "cooldown": bishop.ability_cooldown}

	var assigned_q: Dictionary = _assigned_questions.get(ally_piece_id, {})
	if assigned_q.is_empty():
		return {"ok": false, "reason": "ally_has_no_question"}

	var q_id: String = str(assigned_q.get("id", ""))
	var elim_res: Dictionary = question_bank.apply_bishop_elimination(q_id, 2)
	if not bool(elim_res.get("ok", false)):
		return elim_res

	bishop.ability_cooldown = GameTypes.BISHOP_ELIMINATION_COOLDOWN
	assigned_q["eliminated_indices"] = elim_res["eliminated_indices"]
	assigned_q["remaining_indices"] = elim_res["remaining_indices"]
	_assigned_questions[ally_piece_id] = assigned_q

	return {
		"ok": true,
		"ally_piece_id": ally_piece_id,
		"question_id": q_id,
		"eliminated_indices": elim_res["eliminated_indices"],
		"remaining_indices": elim_res["remaining_indices"],
		"cooldown_set": bishop.ability_cooldown,
	}


func activate_knight_shield_pierce(piece_id: String) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"ok": false, "reason": "wrong_phase"}
	var knight: BoardState.PieceState = board.get_piece(piece_id)
	if knight == null:
		return {"ok": false, "reason": "unknown_piece"}
	if knight.role != GameTypes.PieceRole.KNIGHT:
		return {"ok": false, "reason": "not_a_knight"}
	if knight.ability_cooldown > 0:
		return {"ok": false, "reason": "on_cooldown", "cooldown": knight.ability_cooldown}
	if knight.shield_pierce_active:
		return {"ok": false, "reason": "already_active"}

	var act: int = get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		if piece_id != get_active_piece_id():
			return {"ok": false, "reason": "not_active_player"}
	elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		if knight.team != get_active_attacking_team():
			return {"ok": false, "reason": "not_attacking_team"}
	else:
		return {"ok": false, "reason": "wrong_act"}

	knight.shield_pierce_active = true
	return {
		"ok": true,
		"piece_id": piece_id,
		"team": knight.team,
		"ability": "shield_pierce",
		"active": true,
	}


func activate_queen_critical_pressure(piece_id: String) -> Dictionary:
	var phase: int = get_phase()
	if phase != TurnResolver.TurnPhase.SELECTION and phase != TurnResolver.TurnPhase.QUESTION:
		return {"ok": false, "reason": "wrong_phase"}
	var queen: BoardState.PieceState = board.get_piece(piece_id)
	if queen == null:
		return {"ok": false, "reason": "unknown_piece"}
	if queen.role != GameTypes.PieceRole.QUEEN:
		return {"ok": false, "reason": "not_a_queen"}
	if queen.ability_cooldown > 0:
		return {"ok": false, "reason": "on_cooldown", "cooldown": queen.ability_cooldown}
	if queen.critical_pressure_active:
		return {"ok": false, "reason": "already_active"}

	var act: int = get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		if piece_id != get_active_piece_id():
			return {"ok": false, "reason": "not_active_player"}
	elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		if queen.team != get_active_attacking_team():
			return {"ok": false, "reason": "not_attacking_team"}
	elif act != GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		return {"ok": false, "reason": "wrong_act"}

	queen.critical_pressure_active = true
	return {
		"ok": true,
		"piece_id": piece_id,
		"team": queen.team,
		"ability": "critical_pressure",
		"active": true,
	}


func _find_active_critical_pressure_queen(team: int) -> BoardState.PieceState:
	for piece: BoardState.PieceState in board.get_team_pieces(team):
		if piece.role == GameTypes.PieceRole.QUEEN and piece.critical_pressure_active:
			return piece
	return null


func get_player_streaks() -> Dictionary:
	return player_streaks.duplicate()


func get_player_streak(piece_id: String) -> int:
	return int(player_streaks.get(piece_id, 0))


func get_piece_joker_cooldowns() -> Dictionary:
	var out: Dictionary = {}
	for seat_id: String in board.get_all_piece_ids():
		var p: BoardState.PieceState = board.get_piece(seat_id)
		if p != null:
			out[seat_id] = p.joker_cooldown
	return out


func get_enemy_time_cap(team: int) -> float:
	return float(_enemy_time_caps.get(team, -1.0))


func _team_has_rook_time_shield(team: int) -> bool:
	for pid_var: Variant in _rook_time_shield_pieces.keys():
		var p: BoardState.PieceState = board.get_piece(str(pid_var))
		if p != null and p.team == team:
			return true
	return false


func is_pawn_double_answer_active(piece_id: String) -> bool:
	return bool(_pawn_double_answer_pieces.get(piece_id, false))


func has_used_joker_this_turn(piece_id: String) -> bool:
	return _active_jokers_this_turn.has(piece_id)


func can_use_piece_joker(piece_id: String) -> bool:
	var phase: int = get_phase()
	if phase != TurnResolver.TurnPhase.QUESTION and phase != TurnResolver.TurnPhase.FINAL_QUESTION:
		return false
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null or piece.joker_cooldown > 0:
		return false
	if _active_jokers_this_turn.has(piece_id) or _submitted_answers.has(piece_id):
		return false
	var q_payload: Dictionary = (
		_final_question_payload
		if phase == TurnResolver.TurnPhase.FINAL_QUESTION and not _final_question_payload.is_empty()
		else _assigned_questions.get(piece_id, {})
	)
	if q_payload.is_empty():
		return false
	if piece.role == GameTypes.PieceRole.PAWN and str(q_payload.get("type", "")) != "multiple_choice":
		return false
	return true


func use_piece_joker(piece_id: String) -> Dictionary:
	if not can_use_piece_joker(piece_id):
		return {"ok": false, "reason": "joker_unavailable"}
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	var phase: int = get_phase()
	var assigned_q: Dictionary = (
		_assigned_questions.get(piece_id, {})
		if _assigned_questions.has(piece_id)
		else _final_question_payload.duplicate(true)
	)
	var q_id: String = str(assigned_q.get("id", ""))
	var q_type: String = str(assigned_q.get("type", "multiple_choice"))
	var result: Dictionary = {"ok": true, "piece_id": piece_id, "role": piece.role, "team": piece.team}

	match piece.role:
		GameTypes.PieceRole.BISHOP:
			var insight: Dictionary = question_bank.apply_bishop_insight(q_id)
			if not bool(insight.get("ok", false)):
				return insight
			var kind: String = str(insight.get("kind", ""))
			result["joker"] = "bishop_insight"
			result["kind"] = kind
			if kind == "mc_eliminate":
				assigned_q["eliminated_indices"] = insight["eliminated_indices"]
				assigned_q["remaining_indices"] = insight["remaining_indices"]
				result["eliminated_indices"] = insight["eliminated_indices"]
			elif kind == "chess_hint":
				assigned_q["hint_from_square"] = insight["hint_from_square"]
				result["hint_from_square"] = insight["hint_from_square"]
			elif kind == "numeric_range":
				assigned_q["hint_range"] = insight["hint_range"]
				result["hint_range"] = insight["hint_range"]
			_assigned_questions[piece_id] = assigned_q

		GameTypes.PieceRole.KNIGHT:
			var swapped: Dictionary = question_bank.draw_replacement_question(q_id, active_locale)
			if swapped.is_empty():
				return {"ok": false, "reason": "no_replacement_question"}
			_assigned_questions[piece_id] = swapped
			var new_dur: float = turn_resolver.get_phase_duration(phase, get_current_act(), str(swapped.get("type", q_type)), get_question_timer_preset())
			turn_resolver.phase_time_remaining = maxf(turn_resolver.phase_time_remaining, new_dur)
			_current_question_duration = maxf(_current_question_duration, new_dur)
			result["joker"] = "knight_swap"
			result["question_payload"] = swapped.duplicate(true)
			result["duration"] = _current_question_duration
			result["time_remaining"] = turn_resolver.phase_time_remaining

		GameTypes.PieceRole.PAWN:
			_pawn_double_answer_pieces[piece_id] = true
			result["joker"] = "pawn_double_answer"

		GameTypes.PieceRole.ROOK:
			_rook_time_shield_pieces[piece_id] = true
			turn_resolver.phase_time_remaining += GameTypes.ROOK_TIME_SHIELD_BONUS_SEC
			_current_question_duration += GameTypes.ROOK_TIME_SHIELD_BONUS_SEC
			result["joker"] = "rook_time_shield"
			result["bonus_seconds"] = GameTypes.ROOK_TIME_SHIELD_BONUS_SEC
			result["duration"] = _current_question_duration
			result["time_remaining"] = turn_resolver.phase_time_remaining

		GameTypes.PieceRole.QUEEN:
			_queen_gambit_pieces[piece_id] = true
			var enemy_team: int = GameTypes.get_enemy_team(piece.team)
			var capped: float = maxf(
				GameTypes.QUEEN_GAMBIT_MIN_OPPONENT_SEC,
				turn_resolver.phase_time_remaining - GameTypes.QUEEN_GAMBIT_TIME_PENALTY_SEC
			)
			_enemy_time_caps[enemy_team] = capped
			result["joker"] = "queen_gambit"
			result["enemy_team"] = enemy_team
			result["enemy_time_cap"] = capped

		_:
			return {"ok": false, "reason": "unknown_role"}

	piece.joker_cooldown = GameTypes.PIECE_JOKER_COOLDOWN
	result["cooldown_set"] = piece.joker_cooldown
	_active_jokers_this_turn[piece_id] = result.duplicate(true)
	return result


func _get_question_id_for_seat(seat_id: String, fallback_q_id: String) -> String:
	if _assigned_questions.has(seat_id):
		var q_d: Dictionary = _assigned_questions[seat_id] as Dictionary
		var q_id: String = str(q_d.get("id", ""))
		if not q_id.is_empty():
			return q_id
	return fallback_q_id


func _get_seat_question_ids_map() -> Dictionary:
	var out: Dictionary = {}
	for pid: Variant in _assigned_questions.keys():
		var q_d: Dictionary = _assigned_questions[pid] as Dictionary
		var q_id: String = str(q_d.get("id", ""))
		if not q_id.is_empty():
			out[str(pid)] = q_id
	return out


func submit_answer(piece_id: String, answer: Variant, response_time_ms: int = -1, fair_play_flags: Dictionary = {}) -> Dictionary:
	var phase: int = get_phase()
	if phase != TurnResolver.TurnPhase.QUESTION and phase != TurnResolver.TurnPhase.FINAL_QUESTION:
		return {"accepted": false, "reason": "wrong_phase"}

	if board.get_piece(piece_id) == null:
		return {"accepted": false, "reason": "unknown_piece"}

	if phase == TurnResolver.TurnPhase.QUESTION and not _assigned_questions.has(piece_id):
		return {"accepted": false, "reason": "no_assigned_question"}

	var max_ms: int = maxi(1000, int(roundf(_current_question_duration * 1000.0)))
	var final_ms: int = 0
	if response_time_ms < 0:
		var elapsed_sec: float = maxf(0.0, _current_question_duration - turn_resolver.phase_time_remaining)
		final_ms = clampi(int(roundf(elapsed_sec * 1000.0)), 0, max_ms)
	else:
		final_ms = clampi(response_time_ms, 0, max_ms)

	var speed_revoked: bool = bool(fair_play_flags.get("speed_bonus_revoked", false))
	var invalidated: bool = bool(fair_play_flags.get("answer_invalidated", false))
	var stored_answer: Variant = null if invalidated else answer

	_submitted_answers[piece_id] = {
		"answer": stored_answer,
		"response_time_ms": final_ms,
		"answer_time_sec": float(final_ms) / 1000.0,
		"speed_bonus_revoked": speed_revoked,
		"answer_invalidated": invalidated,
	}
	return {"accepted": true, "answer_invalidated": invalidated, "speed_bonus_revoked": speed_revoked}


func resolve_current_turn() -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.QUESTION and get_phase() != TurnResolver.TurnPhase.RESOLUTION:
		return {}

	_enter_phase(TurnResolver.TurnPhase.RESOLUTION)

	var act: int = get_current_act()
	var resolved_turn: int = board.current_turn
	var shared_q_id: String = _get_shared_question_id()
	var scores_before: Dictionary = team_scores.duplicate()
	var active_pid_snapshot: String = get_active_piece_id()
	var atk_team_snapshot: int = get_active_attacking_team()
	var locked_snapshot: Dictionary = _locked_stage_action.duplicate(true)
	var assignments_ids: Dictionary = {}
	for pid: String in _assigned_questions.keys():
		assignments_ids[pid] = str((_assigned_questions[pid] as Dictionary).get("id", ""))

	var events: Array[Dictionary] = []
	var end_reason: String = ""
	var match_should_end: bool = false
	var keep_same_turn_for_ot: bool = false
	var speed_tiebreaker: Dictionary = {}

	if act == GameTypes.MatchAct.ACT_1_OPENING:
		var res1: Dictionary = _resolve_act1_turn(shared_q_id)
		events = res1.get("events", [])
		speed_tiebreaker = res1.get("speed_tiebreaker", {})
		if bool(res1.get("king_knockout", false)):
			match_should_end = true
			winner_team = int(res1.get("winner_team", GameTypes.Team.NONE))
			end_reason = "king_knockout"
	elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		var res2: Dictionary = _resolve_act2_turn(shared_q_id)
		events = res2.get("events", [])
		speed_tiebreaker = res2.get("speed_tiebreaker", {})
		if bool(res2.get("king_knockout", false)):
			match_should_end = true
			winner_team = int(res2.get("winner_team", GameTypes.Team.NONE))
			end_reason = "king_knockout"
	elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		var res3: Dictionary = _resolve_act3_golden_final(shared_q_id)
		events = res3.get("events", [])
		speed_tiebreaker = res3.get("speed_tiebreaker", {})
		if bool(res3.get("king_knockout", false)):
			match_should_end = true
			winner_team = int(res3.get("winner_team", GameTypes.Team.NONE))
			end_reason = "king_knockout"
	elif act == GameTypes.MatchAct.OVERTIME:
		var res_ot: Dictionary = _resolve_overtime_turn(shared_q_id)
		events = res_ot.get("events", [])
		if bool(res_ot.get("overtime_decided", false)):
			match_should_end = true
			winner_team = int(res_ot.get("winner_team", GameTypes.Team.NONE))
			end_reason = "overtime_victory"

	var bid_seized: int = 0
	var bid_seized_by_team: int = GameTypes.Team.NONE
	for ev_v: Variant in events:
		if typeof(ev_v) == TYPE_DICTIONARY:
			var ev_d: Dictionary = ev_v as Dictionary
			if str(ev_d.get("type", "")) == "auction_bid_seized":
				bid_seized = int(ev_d.get("bid_seized", 0))
				bid_seized_by_team = int(ev_d.get("winner_team", GameTypes.Team.NONE))
				break

	# Record per-seat question stats before advancing turn.
	var summary: Dictionary = {
		"turn": resolved_turn,
		"resolved_turn": resolved_turn,
		"next_turn": resolved_turn if match_should_end else resolved_turn + 1,
		"act": act,
		"sudden_death_active": false,
		"trigger_final_question": false,
		"final_attack_info": {},
		"events": events,
		"scores_before": scores_before,
		"team_scores": team_scores.duplicate(),
		"bid_seized": bid_seized,
		"bid_seized_by_team": bid_seized_by_team,
		"speed_tiebreaker": speed_tiebreaker.duplicate(true),
		"player_streaks": player_streaks.duplicate(),
	}
	match_stats.record_turn_summary(summary, board, question_bank, assignments_ids, _submitted_answers)
	match_stats.sync_roles_from_board(board)

	# Center 4-square passive +5 bonus at end of turn (if not already knocked out).
	var center_bonus_team: int = GameTypes.Team.NONE
	var center_bonus_points: int = 0
	if not match_should_end:
		var center_owner: int = board.get_center_control_owner()
		if center_owner == GameTypes.Team.ALPHA or center_owner == GameTypes.Team.BRAVO:
			add_team_score(center_owner, GameTypes.CENTER_CONTROL_BONUS_POINTS)
			center_bonus_team = center_owner
			center_bonus_points = GameTypes.CENTER_CONTROL_BONUS_POINTS
			events.append({
				"type": "center_control_bonus",
				"team": center_owner,
				"points": GameTypes.CENTER_CONTROL_BONUS_POINTS,
			})
			summary["team_scores"] = team_scores.duplicate()

	summary["reveal_data"] = _build_reveal_data(
		resolved_turn,
		act,
		shared_q_id,
		active_pid_snapshot,
		atk_team_snapshot,
		locked_snapshot,
		events,
		scores_before,
		team_scores.duplicate(),
		center_bonus_team,
		center_bonus_points,
		speed_tiebreaker
	)

	# Check Turn 19 final score decision after Center bonus.
	if not match_should_end and act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		var score_a: int = get_team_score(GameTypes.Team.ALPHA)
		var score_b: int = get_team_score(GameTypes.Team.BRAVO)
		if score_a != score_b:
			match_should_end = true
			winner_team = GameTypes.Team.ALPHA if score_a > score_b else GameTypes.Team.BRAVO
			end_reason = "score_victory"
		else:
			# Tied after Turn 19 -> Automatic Overtime (Turn 20)!
			events.append({
				"type": "overtime_triggered",
				"alpha_score": score_a,
				"bravo_score": score_b,
			})
			keep_same_turn_for_ot = false

	# Check if Center bonus broke an Overtime tie.
	if not match_should_end and act == GameTypes.MatchAct.OVERTIME:
		var score_a_ot: int = get_team_score(GameTypes.Team.ALPHA)
		var score_b_ot: int = get_team_score(GameTypes.Team.BRAVO)
		if score_a_ot != score_b_ot:
			match_should_end = true
			winner_team = GameTypes.Team.ALPHA if score_a_ot > score_b_ot else GameTypes.Team.BRAVO
			end_reason = "overtime_victory"

	# Tick down Bishop cooldowns, 1-turn Power Star shields, King recovery shields, and King escape cooldowns.
	var newly_shielded: Array[Vector2i] = []
	var newly_shielded_king_teams: Array[int] = []
	for ev: Dictionary in events:
		var ev_kind: String = str(ev.get("type", ""))
		if ev_kind == "power_star_shielded":
			var sc: Vector2i = ev.get("coord", Vector2i(-1, -1))
			if GameTypes.is_valid_coord(sc):
				newly_shielded.append(sc)
		elif ev_kind == "king_shield_activated":
			var k_team: int = int(ev.get("team", GameTypes.Team.NONE))
			if k_team != GameTypes.Team.NONE:
				newly_shielded_king_teams.append(k_team)
	board.tick_tile_shields(newly_shielded)
	board.tick_king_shields(GameTypes.Team.NONE, newly_shielded_king_teams)
	var escaped_teams: Array[int] = []
	for e_team_var: Variant in _king_escaped_teams_this_turn.keys():
		escaped_teams.append(int(e_team_var))
	board.tick_king_escape_cooldowns(escaped_teams)

	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in board.get_team_pieces(team):
			if piece.ability_cooldown > 0:
				piece.ability_cooldown -= 1
			if piece.joker_cooldown > 0 and not _active_jokers_this_turn.has(piece.piece_id):
				piece.joker_cooldown -= 1
			if piece.shield_pierce_active:
				piece.shield_pierce_active = false
				piece.ability_cooldown = GameTypes.KNIGHT_SHIELD_PIERCE_COOLDOWN
			if piece.critical_pressure_active:
				piece.critical_pressure_active = false
				piece.ability_cooldown = GameTypes.QUEEN_CRITICAL_PRESSURE_COOLDOWN

	# Score-overtake captaincy check in Act 2.
	if not match_should_end and act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		_check_score_overtake_captaincy(GameTypes.Team.ALPHA)
		_check_score_overtake_captaincy(GameTypes.Team.BRAVO)

	var promo_piece_id: String = ""
	if not match_should_end:
		for ev: Dictionary in events:
			var ev_t: String = str(ev.get("type", ""))
			if ev_t == "move_succeeded" or ev_t == "duel_resolved":
				var m_res: Dictionary = ev.get("move_result", {})
				if bool(m_res.get("needs_promotion", false)):
					var cand_pid: String = str(ev.get("piece_id", ev.get("winner_piece_id", "")))
					if not cand_pid.is_empty():
						if _is_human_piece(cand_pid):
							promo_piece_id = cand_pid
						else:
							var bot_role: int = _pick_bot_promotion_role(board, cand_pid)
							var p_obj: BoardState.PieceState = board.get_piece(cand_pid)
							if MoveRules.apply_promotion_choice(p_obj, bot_role):
								board.recalculate_supply_lines()
								match_stats.sync_roles_from_board(board)
								match_stats.record_promotion(cand_pid, bot_role, resolved_turn)
								piece_promoted.emit(cand_pid, bot_role)

	if not match_should_end and not keep_same_turn_for_ot:
		board.current_turn += 1
		summary["next_turn"] = board.current_turn

	var next_p: int = TurnResolver.TurnPhase.SELECTION
	if match_should_end:
		next_p = TurnResolver.TurnPhase.MATCH_OVER
	elif not promo_piece_id.is_empty():
		next_p = TurnResolver.TurnPhase.PROMOTION
		var promo_piece: BoardState.PieceState = board.get_piece(promo_piece_id)
		_pending_promotion = {
			"piece_id": promo_piece_id,
			"team": promo_piece.team if promo_piece != null else GameTypes.Team.ALPHA,
			"turn": resolved_turn,
		}
	summary["next_phase"] = next_p
	# Clear turn buffers BEFORE emitting turn_resolved so listeners querying
	# get_stage_snapshot() (e.g. OnlineMatchBridge) never leak the previous turn's
	# locked_action into the upcoming turn's state payload.
	_clear_turn_buffers()
	var len_cfg_pre_emit: Dictionary = GameTypes.get_match_length_config(get_match_length())
	if not match_should_end and promo_piece_id.is_empty() and board.current_turn == int(len_cfg_pre_emit["golden_final_turn"]) and _golden_final_question.is_empty():
		_golden_final_question = question_bank.draw_question_for_golden_final(active_locale)
	turn_resolved.emit(summary)

	if match_should_end:
		match_stats.finalize_match(winner_team, end_reason, board.current_turn)
		_enter_phase(TurnResolver.TurnPhase.MATCH_OVER)
		match_ended.emit(winner_team, end_reason)
		return summary

	if not promo_piece_id.is_empty():
		_enter_phase(TurnResolver.TurnPhase.PROMOTION)
		promotion_requested.emit(promo_piece_id, int(_pending_promotion.get("team", GameTypes.Team.ALPHA)))
		return summary

	if board.current_turn == int(len_cfg_pre_emit["act2_start"]):
		_elect_initial_captains_for_act2()
	elif board.current_turn == int(len_cfg_pre_emit["golden_final_turn"]) and _golden_final_question.is_empty():
		_golden_final_question = question_bank.draw_question_for_golden_final(active_locale)

	_enter_phase(TurnResolver.TurnPhase.SELECTION)
	return summary


func resolve_final_question() -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.FINAL_QUESTION:
		return {}
	return {}


func tick(delta: float) -> void:
	tick_captain_votes(delta)
	var phase_before: int = get_phase()
	var seq_before: int = _phase_seq
	if not turn_resolver.tick(delta):
		return
	if _phase_seq != seq_before or get_phase() != phase_before:
		return

	match phase_before:
		TurnResolver.TurnPhase.SELECTION:
			advance_to_question_phase()
		TurnResolver.TurnPhase.AUCTION:
			resolve_auction()
		TurnResolver.TurnPhase.QUESTION:
			resolve_current_turn()
		TurnResolver.TurnPhase.FINAL_QUESTION:
			resolve_final_question()
		TurnResolver.TurnPhase.PROMOTION:
			var promo_pid: String = str(_pending_promotion.get("piece_id", ""))
			if not promo_pid.is_empty():
				submit_promotion_choice(promo_pid, GameTypes.PieceRole.QUEEN)


# --- Internal Act Resolution Helpers ---

func _resolve_act1_turn(q_id: String) -> Dictionary:
	var events: Array[Dictionary] = []
	var action_type: String = str(_locked_stage_action.get("type", ""))
	var active_pid: String = str(_locked_stage_action.get("piece_id", get_active_piece_id()))

	if action_type == "castle":
		var piece: BoardState.PieceState = board.get_piece(active_pid)
		if piece != null:
			var castle_res: Dictionary = MoveRules.execute_castle(board, piece.team, active_pid)
			events.append({
				"type": "castle",
				"piece_id": active_pid,
				"team": piece.team,
				"result": castle_res,
			})
		return {"events": events, "king_knockout": false}

	if action_type != "move" or q_id.is_empty():
		return {"events": events, "king_knockout": false}

	var target_coord: Vector2i = _locked_stage_action.get("target_coord", Vector2i(-1, -1))
	var active_piece: BoardState.PieceState = board.get_piece(active_pid)
	var atk_team: int = active_piece.team if active_piece != null else GameTypes.Team.ALPHA
	var def_team: int = GameTypes.get_enemy_team(atk_team)
	var target_tile_before: BoardTile = board.get_tile(target_coord)
	var owner_before: int = target_tile_before.owner_team if target_tile_before != null else GameTypes.Team.NONE
	var was_enemy_king: bool = target_tile_before != null and target_tile_before.is_king_base() and owner_before == def_team
	var king_hp_before: int = target_tile_before.king_hp if was_enemy_king else 0
	var was_enemy_tile: bool = (owner_before == def_team and not was_enemy_king)
	var had_enemy_guard_pawn: bool = board.get_guard_pawn_team(target_coord) == def_team
	var target_occupant: BoardState.PieceState = board.get_piece_at(target_coord)
	var had_enemy_piece: bool = target_occupant != null and target_occupant.team == def_team
	var was_power_star: bool = target_tile_before != null and target_tile_before.is_power_star()
	var tile_type_before: int = target_tile_before.tile_type if target_tile_before != null else GameTypes.TileType.WHITE
	var base_color_before: int = target_tile_before.base_color_type if target_tile_before != null else GameTypes.TileType.WHITE

	_record_all_seat_question_scores(q_id, active_pid, atk_team)
	var active_q_id: String = _get_question_id_for_seat(active_pid, q_id)

	var active_sub: Dictionary = _submitted_answers.get(active_pid, {})
	if active_sub.is_empty():
		events.append({
			"type": "move_failed_no_answer",
			"piece_id": active_pid,
			"target_coord": target_coord,
			"was_enemy_king": was_enemy_king,
		})
		if was_enemy_king and king_hp_before > 0:
			board.set_king_shield_turns(def_team, GameTypes.KING_RECOVERY_SHIELD_TURNS)
			events.append({"type": "king_shield_activated", "team": def_team, "turns": GameTypes.KING_RECOVERY_SHIELD_TURNS})
		_apply_queen_gambit_backfire(atk_team, active_pid, active_q_id, events)
		_settle_pending_auction_stake(def_team, events)
		return {"events": events, "king_knockout": false}

	var active_eval: Dictionary = question_bank.validate_answer(active_q_id, active_sub.get("answer", null))
	if not bool(active_eval.get("is_correct", false)):
		events.append({
			"type": "move_failed_wrong_answer",
			"piece_id": active_pid,
			"target_coord": target_coord,
			"was_enemy_king": was_enemy_king,
		})
		if was_enemy_king and king_hp_before > 0:
			board.set_king_shield_turns(def_team, GameTypes.KING_RECOVERY_SHIELD_TURNS)
			events.append({"type": "king_shield_activated", "team": def_team, "turns": GameTypes.KING_RECOVERY_SHIELD_TURNS})
		_apply_queen_gambit_backfire(atk_team, active_pid, active_q_id, events)
		_settle_pending_auction_stake(def_team, events)
		return {"events": events, "king_knockout": false}

	# Check secret defense block from opposing team (contested targets: enemy tile/King/Power Star/Guard Pawn/piece).
	var is_contested_target: bool = was_enemy_tile or was_enemy_king or was_power_star or had_enemy_guard_pawn or had_enemy_piece
	var seat_q_map: Dictionary = _get_seat_question_ids_map()
	var def_stats: Dictionary = turn_resolver.score_team_answers(board, question_bank, q_id, def_team, _submitted_answers, get_question_timer_preset(), seat_q_map)
	var best_def_pid: String = str(def_stats.get("best_piece_id", ""))
	var best_def_sub: Dictionary = def_stats.get("best_submission", {})
	var blocked_by_defense: bool = false
	var speed_tiebreaker: Dictionary = {}
	if is_contested_target and not best_def_sub.is_empty():
		var best_def_q_id: String = _get_question_id_for_seat(best_def_pid, q_id)
		var def_eval: Dictionary = question_bank.validate_answer(best_def_q_id, best_def_sub.get("answer", null))
		if bool(def_eval.get("is_correct", false)):
			var raw_q1: Dictionary = question_bank.get_question_raw(best_def_q_id)
			var q_type1: String = str(raw_q1.get("type", "multiple_choice"))
			if _auction_advantage_team == def_team:
				blocked_by_defense = true
			elif _auction_advantage_team == atk_team:
				blocked_by_defense = false
			elif q_type1 == "numeric_estimation":
				var cmp: int = question_bank.compare_duel_answers(q_id, active_sub, best_def_sub)
				if cmp < 0:
					blocked_by_defense = true
			else:
				var atk_ms: int = int(active_sub.get("response_time_ms", int(roundf(_current_question_duration * 1000.0))))
				var def_ms: int = int(def_stats.get("correct_avg_time_ms", best_def_sub.get("response_time_ms", atk_ms)))
				if def_ms < atk_ms:
					blocked_by_defense = true
					speed_tiebreaker = {
						"used": true,
						"winner_team": def_team,
						"alpha_avg_sec": float(atk_ms if atk_team == GameTypes.Team.ALPHA else def_ms) / 1000.0,
						"bravo_avg_sec": float(atk_ms if atk_team == GameTypes.Team.BRAVO else def_ms) / 1000.0,
					}
				elif atk_ms < def_ms:
					blocked_by_defense = false
					speed_tiebreaker = {
						"used": true,
						"winner_team": atk_team,
						"alpha_avg_sec": float(atk_ms if atk_team == GameTypes.Team.ALPHA else def_ms) / 1000.0,
						"bravo_avg_sec": float(atk_ms if atk_team == GameTypes.Team.BRAVO else def_ms) / 1000.0,
					}
				else:
					blocked_by_defense = false

	if blocked_by_defense:
		var def_pts: int = GameTypes.get_defense_points(was_power_star)
		add_team_score(def_team, def_pts)
		if not best_def_pid.is_empty():
			individual_scores[best_def_pid] = int(individual_scores.get(best_def_pid, 0)) + def_pts
		events.append({
			"type": "move_blocked_by_defense",
			"piece_id": active_pid,
			"defender_piece_id": best_def_pid,
			"target_coord": target_coord,
			"defense_points": def_pts,
			"was_enemy_king": was_enemy_king,
		})
		if was_enemy_king and king_hp_before > 0:
			board.set_king_shield_turns(def_team, GameTypes.KING_RECOVERY_SHIELD_TURNS)
			events.append({"type": "king_shield_activated", "team": def_team, "turns": GameTypes.KING_RECOVERY_SHIELD_TURNS})
		_settle_pending_auction_stake(def_team, events)
		return {"events": events, "king_knockout": false, "speed_tiebreaker": speed_tiebreaker}

	var move_outcome: Dictionary = turn_resolver.execute_single_stage_move(board, active_pid, target_coord, false)
	var target_tile_after: BoardTile = board.get_tile(target_coord)
	var was_shield_pierced: bool = bool(move_outcome.get("shield_pierced", false))
	if was_shield_pierced:
		events.append({"type": "knight_shield_pierced", "piece_id": active_pid, "coord": target_coord, "team": atk_team})
	if target_tile_after != null and target_tile_after.is_power_star() and bool(move_outcome.get("captured_tile", false)) and not was_shield_pierced:
		target_tile_after.shield_turns = GameTypes.POWER_STAR_SHIELD_TURNS
		events.append({"type": "power_star_shielded", "coord": target_coord, "team": atk_team})
	var capture_pts: int = GameTypes.TILE_CAPTURE_POINTS_1_STAR
	if was_enemy_king:
		var king_hp_lost: int = maxi(0, king_hp_before - (target_tile_after.king_hp if target_tile_after != null else 0))
		capture_pts = (GameTypes.KING_DAMAGE_BONUS_POINTS * king_hp_lost) if king_hp_lost > 0 else GameTypes.TILE_CAPTURE_POINTS_1_STAR
	elif bool(move_outcome.get("captured_tile", false)):
		capture_pts = GameTypes.get_tile_capture_points(tile_type_before, base_color_before, target_coord) + (GameTypes.ENEMY_TILE_STEAL_BONUS if was_enemy_tile else 0)
	var crit_queen: BoardState.PieceState = _find_active_critical_pressure_queen(atk_team)
	if crit_queen != null:
		capture_pts += GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS
		var extra_king_dmg: int = 0
		if was_enemy_king and target_tile_after != null and target_tile_after.king_hp > 0:
			extra_king_dmg = mini(target_tile_after.king_hp, GameTypes.QUEEN_CRITICAL_PRESSURE_KING_DAMAGE)
			target_tile_after.king_hp = maxi(0, target_tile_after.king_hp - extra_king_dmg)
			move_outcome["damage_dealt"] = int(move_outcome.get("damage_dealt", 0)) + extra_king_dmg
			if target_tile_after.king_hp <= 0:
				move_outcome["king_knockout"] = true
				move_outcome["winner_team"] = atk_team
		events.append({
			"type": "queen_critical_pressure",
			"piece_id": crit_queen.piece_id,
			"team": atk_team,
			"bonus_points": GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS,
			"extra_king_damage": extra_king_dmg,
		})
	add_team_score(atk_team, capture_pts)
	individual_scores[active_pid] = int(individual_scores.get(active_pid, 0)) + capture_pts
	if _queen_gambit_pieces.has(active_pid):
		add_team_score(atk_team, capture_pts)
		individual_scores[active_pid] = int(individual_scores.get(active_pid, 0)) + capture_pts
		capture_pts *= 2
		if was_enemy_king and target_tile_after != null and target_tile_after.king_hp > 0 and crit_queen == null:
			var gambit_king_dmg: int = mini(target_tile_after.king_hp, 1)
			target_tile_after.king_hp = maxi(0, target_tile_after.king_hp - gambit_king_dmg)
			move_outcome["damage_dealt"] = int(move_outcome.get("damage_dealt", 0)) + gambit_king_dmg
			if target_tile_after.king_hp <= 0:
				move_outcome["king_knockout"] = true
				move_outcome["winner_team"] = atk_team
		events.append({"type": "queen_gambit_reward", "piece_id": active_pid, "team": atk_team, "points": capture_pts})
	if was_enemy_king and target_tile_after != null and target_tile_after.king_hp > 0:
		board.set_king_shield_turns(def_team, GameTypes.KING_RECOVERY_SHIELD_TURNS)
		events.append({"type": "king_shield_activated", "team": def_team, "turns": GameTypes.KING_RECOVERY_SHIELD_TURNS})
	events.append({
		"type": "move_succeeded",
		"piece_id": active_pid,
		"team": atk_team,
		"target_coord": target_coord,
		"move_result": move_outcome,
		"was_enemy_king": was_enemy_king,
		"was_power_star": was_power_star,
		"guard_pawn_broken": bool(move_outcome.get("guard_pawn_broken", false)),
		"repelled_piece_id": str(move_outcome.get("repelled_piece_id", "")),
		"repelled_to": move_outcome.get("repelled_to", Vector2i(-1, -1)),
		"hit_and_retreat": bool(move_outcome.get("hit_and_retreat", false)),
		"points_awarded": capture_pts,
		"auction_winner_team": _auction_advantage_team,
		"auction_winning_bid": _last_auction_winning_bid,
	})
	_settle_pending_auction_stake(atk_team, events)
	return {
		"events": events,
		"king_knockout": bool(move_outcome.get("king_knockout", false)),
		"winner_team": int(move_outcome.get("winner_team", GameTypes.Team.NONE)),
		"speed_tiebreaker": speed_tiebreaker,
	}


func _resolve_act2_turn(q_id: String) -> Dictionary:
	var events: Array[Dictionary] = []
	var action_type: String = str(_locked_stage_action.get("type", ""))
	var atk_team: int = get_active_attacking_team()
	var def_team: int = GameTypes.get_enemy_team(atk_team)
	var actor_pid: String = str(_locked_stage_action.get("piece_id", ""))

	if action_type == "castle":
		var castle_res: Dictionary = MoveRules.execute_castle(board, atk_team, actor_pid)
		events.append({
			"type": "castle",
			"piece_id": actor_pid,
			"team": atk_team,
			"result": castle_res,
		})
		return {"events": events, "king_knockout": false}

	if action_type != "move" or q_id.is_empty():
		return {"events": events, "king_knockout": false}

	_record_all_seat_question_scores(q_id)

	var target_coord: Vector2i = _locked_stage_action.get("target_coord", Vector2i(-1, -1))
	var target_tile_before: BoardTile = board.get_tile(target_coord)
	var owner_before: int = target_tile_before.owner_team if target_tile_before != null else GameTypes.Team.NONE
	var was_king: bool = target_tile_before != null and target_tile_before.is_king_base()
	var was_enemy_king: bool = was_king and owner_before == def_team
	var king_hp_before: int = target_tile_before.king_hp if was_enemy_king else 0
	var was_enemy_tile: bool = (owner_before == def_team and not was_enemy_king)
	var had_enemy_guard_pawn2: bool = board.get_guard_pawn_team(target_coord) == def_team
	var target_occupant2: BoardState.PieceState = board.get_piece_at(target_coord)
	var had_enemy_piece2: bool = target_occupant2 != null and target_occupant2.team == def_team
	var was_power_star: bool = target_tile_before != null and target_tile_before.is_power_star()
	var tile_type_before: int = target_tile_before.tile_type if target_tile_before != null else GameTypes.TileType.WHITE
	var base_color_before: int = target_tile_before.base_color_type if target_tile_before != null else GameTypes.TileType.WHITE
	var is_contested_target: bool = was_enemy_tile or was_enemy_king or was_power_star or had_enemy_guard_pawn2 or had_enemy_piece2

	var seat_q_map2: Dictionary = _get_seat_question_ids_map()
	var atk_stats: Dictionary = turn_resolver.score_team_answers(board, question_bank, q_id, atk_team, _submitted_answers, get_question_timer_preset(), seat_q_map2)
	var def_stats: Dictionary = turn_resolver.score_team_answers(board, question_bank, q_id, def_team, _submitted_answers, get_question_timer_preset(), seat_q_map2)
	var atk_correct: int = int(atk_stats.get("correct_count", 0))
	var atk_ratio: float = float(atk_stats.get("correct_ratio", 0.0))
	var def_ratio: float = float(def_stats.get("correct_ratio", 0.0))
	var cmp: int = turn_resolver.compare_team_answers(question_bank, q_id, atk_stats, def_stats)
	var speed_tiebreaker: Dictionary = {}

	var actor_sub: Dictionary = _submitted_answers.get(actor_pid, {})
	var actor_q_id: String = _get_question_id_for_seat(actor_pid, q_id)
	var actor_correct: bool = false
	if not actor_sub.is_empty():
		var actor_eval: Dictionary = question_bank.validate_answer(actor_q_id, actor_sub.get("answer", null))
		actor_correct = bool(actor_eval.get("is_correct", false))

	if not is_contested_target:
		# Neutral or friendly non-power-star, non-king square: active attacker answering correctly captures and advances.
		if actor_correct or (actor_sub.is_empty() and atk_correct > 0):
			cmp = 1
		else:
			cmp = -1
	else:
		# Contested target (enemy tile, 3-star Power Star, or King): protect human actor from bot teammates' misses.
		if _is_human_piece(actor_pid) and actor_correct:
			var eff_atk_stats: Dictionary = atk_stats.duplicate(true)
			eff_atk_stats["correct_ratio"] = 1.0
			eff_atk_stats["correct_count"] = maxi(1, atk_correct)
			eff_atk_stats["correct_avg_time_ms"] = int(actor_sub.get("response_time_ms", atk_stats.get("correct_avg_time_ms", 0)))
			atk_ratio = 1.0
			atk_correct = int(eff_atk_stats["correct_count"])
			cmp = turn_resolver.compare_team_answers(question_bank, q_id, eff_atk_stats, def_stats)
			if is_equal_approx(atk_ratio, def_ratio):
				if _auction_advantage_team != GameTypes.Team.NONE:
					cmp = 1 if _auction_advantage_team == atk_team else -1
				else:
					var h_ms: int = int(eff_atk_stats.get("correct_avg_time_ms", 0))
					var d_ms: int = int(def_stats.get("correct_avg_time_ms", def_stats.get("avg_time_ms", 0)))
					if h_ms != d_ms and cmp != 0:
						speed_tiebreaker = {
							"used": true,
							"winner_team": atk_team if cmp > 0 else def_team,
							"alpha_avg_sec": float(h_ms if atk_team == GameTypes.Team.ALPHA else d_ms) / 1000.0,
							"bravo_avg_sec": float(h_ms if atk_team == GameTypes.Team.BRAVO else d_ms) / 1000.0,
						}
					elif cmp == 0:
						cmp = 1
		elif is_equal_approx(atk_ratio, def_ratio):
			if _auction_advantage_team != GameTypes.Team.NONE:
				cmp = 1 if _auction_advantage_team == atk_team else -1
			elif atk_correct > 0:
				var atk_corr_ms: int = int(atk_stats.get("correct_avg_time_ms", atk_stats.get("avg_time_ms", 0)))
				var def_corr_ms: int = int(def_stats.get("correct_avg_time_ms", def_stats.get("avg_time_ms", 0)))
				if atk_corr_ms != def_corr_ms and cmp != 0:
					speed_tiebreaker = {
						"used": true,
						"winner_team": atk_team if cmp > 0 else def_team,
						"alpha_avg_sec": float(atk_corr_ms if atk_team == GameTypes.Team.ALPHA else def_corr_ms) / 1000.0,
						"bravo_avg_sec": float(atk_corr_ms if atk_team == GameTypes.Team.BRAVO else def_corr_ms) / 1000.0,
					}
				elif cmp == 0:
					cmp = 1
			else:
				cmp = -1

	if cmp > 0:
		var move_outcome: Dictionary = turn_resolver.execute_single_stage_move(board, actor_pid, target_coord, false)
		var target_tile_after: BoardTile = board.get_tile(target_coord)
		var was_shield_pierced2: bool = bool(move_outcome.get("shield_pierced", false))
		if was_shield_pierced2:
			events.append({"type": "knight_shield_pierced", "piece_id": actor_pid, "coord": target_coord, "team": atk_team})
		if target_tile_after != null and target_tile_after.is_power_star() and bool(move_outcome.get("captured_tile", false)) and not was_shield_pierced2:
			target_tile_after.shield_turns = GameTypes.POWER_STAR_SHIELD_TURNS
			events.append({"type": "power_star_shielded", "coord": target_coord, "team": atk_team})
		var act2_pts: int = GameTypes.TILE_CAPTURE_POINTS_1_STAR
		if was_enemy_king:
			var king_hp_lost2: int = maxi(0, king_hp_before - (target_tile_after.king_hp if target_tile_after != null else 0))
			act2_pts = (GameTypes.KING_DAMAGE_BONUS_POINTS * king_hp_lost2) if king_hp_lost2 > 0 else GameTypes.TILE_CAPTURE_POINTS_1_STAR
		elif bool(move_outcome.get("captured_tile", false)):
			act2_pts = GameTypes.get_tile_capture_points(tile_type_before, base_color_before, target_coord) + (GameTypes.ENEMY_TILE_STEAL_BONUS if was_enemy_tile else 0)
		var crit_queen2: BoardState.PieceState = _find_active_critical_pressure_queen(atk_team)
		if crit_queen2 != null:
			act2_pts += GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS
			var extra_king_dmg2: int = 0
			if was_enemy_king and target_tile_after != null and target_tile_after.king_hp > 0:
				extra_king_dmg2 = mini(target_tile_after.king_hp, GameTypes.QUEEN_CRITICAL_PRESSURE_KING_DAMAGE)
				target_tile_after.king_hp = maxi(0, target_tile_after.king_hp - extra_king_dmg2)
				move_outcome["damage_dealt"] = int(move_outcome.get("damage_dealt", 0)) + extra_king_dmg2
				if target_tile_after.king_hp <= 0:
					move_outcome["king_knockout"] = true
					move_outcome["winner_team"] = atk_team
			events.append({
				"type": "queen_critical_pressure",
				"piece_id": crit_queen2.piece_id,
				"team": atk_team,
				"bonus_points": GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS,
				"extra_king_damage": extra_king_dmg2,
			})
		add_team_score(atk_team, act2_pts)
		var best_atk_pid: String = str(atk_stats.get("best_piece_id", actor_pid))
		if not best_atk_pid.is_empty():
			individual_scores[best_atk_pid] = int(individual_scores.get(best_atk_pid, 0)) + act2_pts
		for q_pid_var: Variant in _queen_gambit_pieces.keys():
			var q_pid: String = str(q_pid_var)
			var q_piece: BoardState.PieceState = board.get_piece(q_pid)
			if q_piece != null and q_piece.team == atk_team:
				var q_sub: Dictionary = _submitted_answers.get(q_pid, {})
				var q_eval: Dictionary = question_bank.validate_answer(_get_question_id_for_seat(q_pid, q_id), q_sub.get("answer", null)) if not q_sub.is_empty() else {"is_correct": false}
				if bool(q_eval.get("is_correct", false)):
					add_team_score(atk_team, act2_pts)
					individual_scores[q_pid] = int(individual_scores.get(q_pid, 0)) + act2_pts
					act2_pts *= 2
					if was_enemy_king and target_tile_after != null and target_tile_after.king_hp > 0 and crit_queen2 == null:
						var g_dmg2: int = mini(target_tile_after.king_hp, 1)
						target_tile_after.king_hp = maxi(0, target_tile_after.king_hp - g_dmg2)
						move_outcome["damage_dealt"] = int(move_outcome.get("damage_dealt", 0)) + g_dmg2
						if target_tile_after.king_hp <= 0:
							move_outcome["king_knockout"] = true
							move_outcome["winner_team"] = atk_team
					events.append({"type": "queen_gambit_reward", "piece_id": q_pid, "team": atk_team, "points": act2_pts})
				else:
					_apply_queen_gambit_backfire(atk_team, q_pid, _get_question_id_for_seat(q_pid, q_id), events)
		if was_enemy_king and target_tile_after != null and target_tile_after.king_hp > 0:
			board.set_king_shield_turns(def_team, GameTypes.KING_RECOVERY_SHIELD_TURNS)
			events.append({"type": "king_shield_activated", "team": def_team, "turns": GameTypes.KING_RECOVERY_SHIELD_TURNS})
		events.append({
			"type": "move_succeeded",
			"piece_id": actor_pid,
			"team": atk_team,
			"target_coord": target_coord,
			"move_result": move_outcome,
			"was_enemy_king": was_enemy_king,
			"was_power_star": was_power_star,
			"guard_pawn_broken": bool(move_outcome.get("guard_pawn_broken", false)),
			"repelled_piece_id": str(move_outcome.get("repelled_piece_id", "")),
			"repelled_to": move_outcome.get("repelled_to", Vector2i(-1, -1)),
			"hit_and_retreat": bool(move_outcome.get("hit_and_retreat", false)),
			"points_awarded": act2_pts,
			"auction_winner_team": _auction_advantage_team,
			"auction_winning_bid": _last_auction_winning_bid,
			"attack_stats": atk_stats,
			"defend_stats": def_stats,
		})
		_settle_pending_auction_stake(atk_team, events)
		return {
			"events": events,
			"king_knockout": bool(move_outcome.get("king_knockout", false)),
			"winner_team": int(move_outcome.get("winner_team", GameTypes.Team.NONE)),
			"speed_tiebreaker": speed_tiebreaker,
		}

	var def_pts2: int = GameTypes.get_defense_points(was_power_star)
	add_team_score(def_team, def_pts2)
	_apply_queen_gambit_backfire_for_team(atk_team, q_id, events)
	_apply_queen_gambit_backfire_for_team(def_team, q_id, events)
	var correct_defenders: Array[String] = []
	for def_piece: BoardState.PieceState in board.get_team_pieces(def_team):
		var d_sub: Dictionary = _submitted_answers.get(def_piece.piece_id, {})
		if not d_sub.is_empty():
			var d_eval: Dictionary = question_bank.validate_answer(q_id, d_sub.get("answer", null))
			if bool(d_eval.get("is_correct", false)):
				correct_defenders.append(def_piece.piece_id)
	events.append({
		"type": "team_attack_blocked",
		"piece_id": actor_pid,
		"attacking_team": atk_team,
		"defending_team": def_team,
		"target_coord": target_coord,
		"was_enemy_king": was_enemy_king,
		"defense_points": def_pts2,
		"correct_defender_ids": correct_defenders,
		"attack_stats": atk_stats,
		"defend_stats": def_stats,
	})
	if was_enemy_king and king_hp_before > 0:
		board.set_king_shield_turns(def_team, GameTypes.KING_RECOVERY_SHIELD_TURNS)
		events.append({"type": "king_shield_activated", "team": def_team, "turns": GameTypes.KING_RECOVERY_SHIELD_TURNS})
	_settle_pending_auction_stake(def_team, events)
	return {"events": events, "king_knockout": false, "speed_tiebreaker": speed_tiebreaker}


func _resolve_act3_golden_final(q_id: String) -> Dictionary:
	var events: Array[Dictionary] = []
	if q_id.is_empty():
		return {"events": events, "king_knockout": false}

	_record_all_seat_question_scores(q_id)
	var score_changes: Dictionary = {}
	var team_stats_map: Dictionary = {}

	var seat_q_map3: Dictionary = _get_seat_question_ids_map()
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var stats: Dictionary = turn_resolver.score_team_answers(board, question_bank, q_id, team, _submitted_answers, get_question_timer_preset(), seat_q_map3)
		team_stats_map[team] = stats
		var mult: int = clampi(int(_team_risk_multipliers.get(team, GameTypes.RiskMultiplier.SAFE)), 1, 3)
		var correct_cnt: int = int(stats.get("correct_count", 0))
		var correct_ratio: float = float(stats.get("correct_ratio", 0.0))
		var delta: int = (GameTypes.GOLDEN_FINAL_BASE_POINTS * mult) if correct_ratio >= 0.5 else -(GameTypes.GOLDEN_FINAL_BASE_POINTS * mult)
		if delta < 0 and _team_has_rook_time_shield(team):
			delta = 0
		var before_score: int = get_team_score(team)
		var after_score: int = add_team_score(team, delta)
		score_changes[team] = {
			"multiplier": mult,
			"correct_count": correct_cnt,
			"delta": delta,
			"before": before_score,
			"after": after_score,
		}

	var alpha_stats: Dictionary = team_stats_map[GameTypes.Team.ALPHA]
	var bravo_stats: Dictionary = team_stats_map[GameTypes.Team.BRAVO]
	var cmp: int = turn_resolver.compare_team_answers(question_bank, q_id, alpha_stats, bravo_stats)
	var alpha_corr: int = int(alpha_stats.get("correct_count", 0))
	var bravo_corr: int = int(bravo_stats.get("correct_count", 0))
	var alpha_ratio: float = float(alpha_stats.get("correct_ratio", 0.0))
	var bravo_ratio: float = float(bravo_stats.get("correct_ratio", 0.0))
	var gf_winner_team: int = GameTypes.Team.NONE
	if cmp > 0 and alpha_corr > 0:
		gf_winner_team = GameTypes.Team.ALPHA
	elif cmp < 0 and bravo_corr > 0:
		gf_winner_team = GameTypes.Team.BRAVO

	var speed_tiebreaker: Dictionary = {}
	if is_equal_approx(alpha_ratio, bravo_ratio) and alpha_corr > 0 and cmp != 0:
		var a_ms: int = int(alpha_stats.get("correct_avg_time_ms", alpha_stats.get("avg_time_ms", 0)))
		var b_ms: int = int(bravo_stats.get("correct_avg_time_ms", bravo_stats.get("avg_time_ms", 0)))
		if a_ms != b_ms:
			speed_tiebreaker = {
				"used": true,
				"winner_team": gf_winner_team,
				"alpha_avg_sec": float(a_ms) / 1000.0,
				"bravo_avg_sec": float(b_ms) / 1000.0,
			}

	var king_knockout: bool = false
	var ko_winner_team: int = GameTypes.Team.NONE
	if gf_winner_team != GameTypes.Team.NONE:
		var enemy_team: int = GameTypes.get_enemy_team(gf_winner_team)
		var enemy_king: BoardTile = board.get_king_tile(enemy_team)
		var gf_crit_queen: BoardState.PieceState = _find_active_critical_pressure_queen(gf_winner_team)
		var total_gf_dmg: int = GameTypes.GOLDEN_FINAL_KING_DAMAGE
		if gf_crit_queen != null:
			add_team_score(gf_winner_team, GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS)
			total_gf_dmg += GameTypes.QUEEN_CRITICAL_PRESSURE_KING_DAMAGE
			events.append({
				"type": "queen_critical_pressure",
				"piece_id": gf_crit_queen.piece_id,
				"team": gf_winner_team,
				"bonus_points": GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS,
				"extra_king_damage": GameTypes.QUEEN_CRITICAL_PRESSURE_KING_DAMAGE,
			})
		if enemy_king != null:
			enemy_king.king_hp = maxi(0, enemy_king.king_hp - total_gf_dmg)
			events.append({
				"type": "golden_final_king_strike",
				"winner_team": gf_winner_team,
				"target_team": enemy_team,
				"damage": total_gf_dmg,
				"remaining_hp": enemy_king.king_hp,
			})
			if enemy_king.king_hp <= 0:
				king_knockout = true
				ko_winner_team = gf_winner_team

	events.append({
		"type": "golden_final_resolved",
		"question_id": q_id,
		"winner_team": gf_winner_team,
		"score_changes": score_changes,
	})
	return {
		"events": events,
		"king_knockout": king_knockout,
		"winner_team": ko_winner_team,
		"speed_tiebreaker": speed_tiebreaker,
	}


func _resolve_overtime_turn(q_id: String) -> Dictionary:
	var events: Array[Dictionary] = []
	if q_id.is_empty():
		return {"events": events, "overtime_decided": false}

	_record_all_seat_question_scores(q_id)
	var seat_q_map_ot: Dictionary = _get_seat_question_ids_map()
	var alpha_stats: Dictionary = turn_resolver.score_team_answers(board, question_bank, q_id, GameTypes.Team.ALPHA, _submitted_answers, get_question_timer_preset(), seat_q_map_ot)
	var bravo_stats: Dictionary = turn_resolver.score_team_answers(board, question_bank, q_id, GameTypes.Team.BRAVO, _submitted_answers, get_question_timer_preset(), seat_q_map_ot)
	var cmp: int = turn_resolver.compare_team_answers(question_bank, q_id, alpha_stats, bravo_stats)

	var decided: bool = (cmp != 0)
	var win_team: int = GameTypes.Team.NONE
	if cmp > 0:
		win_team = GameTypes.Team.ALPHA
		add_team_score(GameTypes.Team.ALPHA, GameTypes.OVERTIME_WIN_POINTS)
	elif cmp < 0:
		win_team = GameTypes.Team.BRAVO
		add_team_score(GameTypes.Team.BRAVO, GameTypes.OVERTIME_WIN_POINTS)

	events.append({
		"type": "overtime_resolved",
		"question_id": q_id,
		"decided": decided,
		"winner_team": win_team,
		"alpha_stats": alpha_stats,
		"bravo_stats": bravo_stats,
	})
	return {
		"events": events,
		"overtime_decided": decided,
		"winner_team": win_team,
	}


func _apply_queen_gambit_backfire(team: int, piece_id: String, seat_q_id: String, events: Array[Dictionary]) -> void:
	if not _queen_gambit_pieces.has(piece_id):
		return
	var sub: Dictionary = _submitted_answers.get(piece_id, {})
	var eval_res: Dictionary = question_bank.validate_answer(seat_q_id, sub.get("answer", null)) if not sub.is_empty() else {"is_correct": false}
	if bool(eval_res.get("is_correct", false)):
		return
	var enemy_team: int = GameTypes.get_enemy_team(team)
	add_team_score(enemy_team, GameTypes.QUEEN_GAMBIT_FAIL_PENALTY_POINTS)
	events.append({
		"type": "queen_gambit_backfire",
		"piece_id": piece_id,
		"bonus_team": enemy_team,
		"points": GameTypes.QUEEN_GAMBIT_FAIL_PENALTY_POINTS,
	})


func _apply_queen_gambit_backfire_for_team(team: int, fallback_q_id: String, events: Array[Dictionary]) -> void:
	for q_pid_var: Variant in _queen_gambit_pieces.keys():
		var q_pid: String = str(q_pid_var)
		var q_piece: BoardState.PieceState = board.get_piece(q_pid)
		if q_piece != null and q_piece.team == team:
			_apply_queen_gambit_backfire(team, q_pid, _get_question_id_for_seat(q_pid, fallback_q_id), events)


func _record_all_seat_question_scores(q_id: String, active_pid: String = "", atk_team: int = GameTypes.Team.NONE) -> void:
	var act: int = get_current_act()
	var def_team: int = GameTypes.get_enemy_team(atk_team)
	for seat_id: String in board.get_all_piece_ids():
		var seat_team: int = GameTypes.Team.BRAVO if seat_id.begins_with("bravo") else GameTypes.Team.ALPHA
		var participated: bool = true
		if act == GameTypes.MatchAct.ACT_1_OPENING and not active_pid.is_empty():
			participated = (seat_id == active_pid) or (seat_team == def_team)
		var sub: Dictionary = _submitted_answers.get(seat_id, {})
		if sub.is_empty():
			if participated:
				player_streaks[seat_id] = 0
				_turn_seat_bonuses[seat_id] = {"streak": 0, "streak_mult_active": false, "speed_bonus": false}
			continue
		var seat_q_id: String = _get_question_id_for_seat(seat_id, q_id)
		var raw_q: Dictionary = question_bank.get_question_raw(seat_q_id)
		var is_black_tile: bool = str(raw_q.get("tile_color", "white")) == "black"
		var eval_res: Dictionary = question_bank.validate_answer(seat_q_id, sub.get("answer", null))
		if bool(eval_res.get("is_correct", false)):
			var base_pts: int = 15 if is_black_tile else 10
			var prev_streak: int = int(player_streaks.get(seat_id, 0)) + 1
			player_streaks[seat_id] = prev_streak
			var hot_active: bool = prev_streak >= GameTypes.HOT_STREAK_THRESHOLD
			var pts: int = int(roundf(float(base_pts) * GameTypes.HOT_STREAK_SCORE_MULTIPLIER)) if hot_active else base_pts
			if hot_active:
				var p_obj: BoardState.PieceState = board.get_piece(seat_id)
				if p_obj != null and p_obj.joker_cooldown > 0:
					p_obj.joker_cooldown = maxi(0, p_obj.joker_cooldown - 1)
			var resp_ms: int = int(sub.get("response_time_ms", 999999))
			var speed_revoked: bool = bool(sub.get("speed_bonus_revoked", false))
			var speed_window: int = GameTypes.SPEED_BONUS_THRESHOLD_MS + (3000 if _blitz_focus_pieces.has(seat_id) else 0)
			var speed_ok: bool = (not speed_revoked) and resp_ms > 0 and resp_ms <= speed_window
			if speed_ok:
				pts += GameTypes.SPEED_BONUS_POINTS
			if _royal_surge_pieces.has(seat_id):
				pts += 3
			if _grit_seal_pieces.has(seat_id):
				pts += 2
			individual_scores[seat_id] = int(individual_scores.get(seat_id, 0)) + pts
			if is_black_tile:
				black_tile_correct[seat_id] = int(black_tile_correct.get(seat_id, 0)) + 1
			_turn_seat_bonuses[seat_id] = {
				"streak": prev_streak,
				"streak_mult_active": hot_active,
				"speed_bonus": speed_ok,
				"speed_bonus_revoked": speed_revoked,
			}
		elif participated:
			if not (_stone_wall_pieces.has(seat_id) or _grit_seal_pieces.has(seat_id)):
				player_streaks[seat_id] = 0
			_turn_seat_bonuses[seat_id] = {
				"streak": int(player_streaks.get(seat_id, 0)),
				"streak_mult_active": false,
				"speed_bonus": false,
				"speed_bonus_revoked": bool(sub.get("speed_bonus_revoked", false)),
				"answer_invalidated": bool(sub.get("answer_invalidated", false)),
			}


# --- Dynamic Captaincy & 2/3 Majority Helpers ---

func _find_majority_team_vote() -> Dictionary:
	var atk_team: int = get_active_attacking_team()
	var team_count: int = maxi(1, board.get_team_pieces(atk_team).size())
	var needed: int = 1 if team_count <= 1 else 2
	var counts: Dictionary = {}
	var actions_by_key: Dictionary = {}
	for voter_id: Variant in _team_move_votes.keys():
		var vote: Dictionary = _team_move_votes[voter_id] as Dictionary
		var key: String = _vote_key(vote)
		counts[key] = int(counts.get(key, 0)) + 1
		actions_by_key[key] = vote
		if int(counts[key]) >= needed:
			return vote
	return {}


func _vote_key(vote: Dictionary) -> String:
	var v_type: String = str(vote.get("type", ""))
	var v_pid: String = str(vote.get("piece_id", ""))
	var v_coord: Vector2i = vote.get("target_coord", Vector2i(-1, -1))
	return "%s|%s|%d,%d" % [v_type, v_pid, v_coord.x, v_coord.y]


func _ensure_captains_elected() -> void:
	if str(team_captains.get(GameTypes.Team.ALPHA, "")).is_empty() or str(team_captains.get(GameTypes.Team.BRAVO, "")).is_empty():
		_elect_initial_captains_for_act2()


func _elect_initial_captains_for_act2() -> void:
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var ranked: Array[String] = _rank_team_seats(team)
		if not ranked.is_empty():
			var cap_id: String = ranked[0]
			team_captains[team] = cap_id
			_captain_override_streak[team] = 0
			_captain_transfer_requests[team] = {}
			captain_changed.emit(team, cap_id, "act2_election")


func _rank_team_seats(team: int, exclude_seat: String = "") -> Array[String]:
	var seats: Array[String] = []
	for sid: String in board.get_team_piece_ids(team):
		if sid != exclude_seat:
			seats.append(sid)

	seats.sort_custom(func(a: String, b: String) -> bool:
		var score_a: int = get_individual_score(a)
		var score_b: int = get_individual_score(b)
		if score_a != score_b:
			return score_a > score_b
		var blk_a: int = get_black_tile_correct_count(a)
		var blk_b: int = get_black_tile_correct_count(b)
		if blk_a != blk_b:
			return blk_a > blk_b
		return a < b
	)
	return seats


func _transfer_captain(team: int, current_cap: String, reason: String, preferred_candidate: String = "") -> String:
	var new_cap: String = ""
	if not preferred_candidate.is_empty() and preferred_candidate != current_cap:
		var pref_piece: BoardState.PieceState = board.get_piece(preferred_candidate)
		if pref_piece != null and pref_piece.team == team:
			new_cap = preferred_candidate
	if new_cap.is_empty():
		var candidates: Array[String] = _rank_team_seats(team, current_cap)
		new_cap = candidates[0] if not candidates.is_empty() else current_cap
	team_captains[team] = new_cap
	_captain_override_streak[team] = 0
	_captain_transfer_requests[team] = {}
	captain_changed.emit(team, new_cap, reason)
	return new_cap


func _check_score_overtake_captaincy(team: int) -> void:
	var current_cap: String = get_team_captain(team)
	if current_cap.is_empty():
		return
	var cap_score: int = get_individual_score(current_cap)
	var ranked: Array[String] = _rank_team_seats(team)
	if ranked.is_empty():
		return
	var top_seat: String = ranked[0]
	if top_seat != current_cap and get_individual_score(top_seat) > cap_score:
		_transfer_captain(team, current_cap, "score_overtake")


func _finalize_act2_selection() -> void:
	var atk_team: int = get_active_attacking_team()
	var cap_id: String = get_team_captain(atk_team)

	if not cap_id.is_empty() and not _team_move_votes.has(cap_id):
		cap_id = _transfer_captain(atk_team, cap_id, "captain_afk")

	if not _locked_stage_action.is_empty():
		if str(_locked_stage_action.get("locked_by", "")) == "majority_2_of_3" and not cap_id.is_empty():
			var locked_key: String = _vote_key(_locked_stage_action)
			var cap_vote: Dictionary = _team_move_votes.get(cap_id, {})
			var cap_key: String = _vote_key(cap_vote) if not cap_vote.is_empty() else ""
			if cap_key != locked_key:
				var streak: int = int(_captain_override_streak.get(atk_team, 0)) + 1
				if streak >= 2:
					_transfer_captain(atk_team, cap_id, "overridden_twice")
				else:
					_captain_override_streak[atk_team] = streak
			else:
				_captain_override_streak[atk_team] = 0
		return

	# 1-1-1 split or timeout -> Captain decides, or first valid vote, or pass.
	if not cap_id.is_empty() and _team_move_votes.has(cap_id):
		_locked_stage_action = (_team_move_votes[cap_id] as Dictionary).duplicate(true)
		_locked_stage_action["locked_by"] = "captain_tiebreak"
		return

	for piece: BoardState.PieceState in board.get_team_pieces(atk_team):
		if _team_move_votes.has(piece.piece_id):
			_locked_stage_action = (_team_move_votes[piece.piece_id] as Dictionary).duplicate(true)
			_locked_stage_action["locked_by"] = "first_vote_fallback"
			return

	_locked_stage_action = {
		"type": "pass",
		"piece_id": "",
		"locked_by": "timeout_pass",
	}


# --- Surrender Helpers ---

func _get_active_human_teammates(team: int) -> Array[String]:
	var prefix: String = "alpha_" if team == GameTypes.Team.ALPHA else "bravo_"
	var result: Array[String] = []
	for pid: String in _human_piece_ids:
		if pid.begins_with(prefix):
			result.append(pid)
	if result.is_empty():
		var stats_dict: Dictionary = match_stats.to_dict()
		var seats: Dictionary = stats_dict.get("seats", {})
		for sid: String in board.get_team_piece_ids(team):
			var entry: Dictionary = seats.get(sid, {})
			if entry.has("is_bot") and not bool(entry.get("is_bot", true)):
				result.append(sid)
	return result


func _execute_surrender(team: int) -> void:
	var king_tile: BoardTile = board.get_king_tile(team)
	if king_tile != null:
		king_tile.king_hp = 0
	winner_team = GameTypes.get_enemy_team(team)
	_active_surrender_votes.clear()
	_golden_final_question.clear()
	_auction_state.clear()
	_pending_promotion.clear()
	_auction_completed_for_turn = false
	_auction_advantage_team = GameTypes.Team.NONE
	_last_auction_winning_bid = 0
	_last_auction_summary.clear()
	_active_jokers_this_turn.clear()
	_pawn_double_answer_pieces.clear()
	_rook_time_shield_pieces.clear()
	_queen_gambit_pieces.clear()
	_enemy_time_caps.clear()
	_turn_seat_bonuses.clear()
	_team_risk_multipliers = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_clear_turn_buffers()
	match_stats.finalize_match(winner_team, "surrender", board.current_turn)
	_enter_phase(TurnResolver.TurnPhase.MATCH_OVER)
	match_ended.emit(winner_team, "surrender")


# --- Shared Helpers ---

func _assign_shared_question_to_all(q_payload: Dictionary) -> void:
	if q_payload.is_empty():
		return
	for seat_id: String in board.get_all_piece_ids():
		_assigned_questions[seat_id] = q_payload.duplicate(true)


func _get_shared_question_id() -> String:
	for pid: Variant in _assigned_questions.keys():
		var q_dict: Dictionary = _assigned_questions[pid] as Dictionary
		var q_id: String = str(q_dict.get("id", ""))
		if not q_id.is_empty():
			return q_id
	return ""


func get_all_tactical_tools_state() -> Dictionary:
	var out: Dictionary = {}
	for seat_id: String in board.get_all_piece_ids():
		out[seat_id] = get_piece_tactical_tools_state(seat_id)
	return out


func get_piece_tactical_tools_state(piece_id: String) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	var role_id: int = piece.role if piece != null else GameTypes.PieceRole.KNIGHT
	var defs: Array = GameTypes.get_piece_tactical_tools(role_id)
	var used_map: Dictionary = _tactical_tool_used.get(piece_id, {}) as Dictionary
	var phase: int = get_phase()
	var in_selection: bool = (phase == TurnResolver.TurnPhase.SELECTION)
	var in_question: bool = (phase == TurnResolver.TurnPhase.QUESTION or phase == TurnResolver.TurnPhase.FINAL_QUESTION)
	var remaining: int = 0
	var tools_out: Array[Dictionary] = []

	for def_v: Variant in defs:
		var def_d: Dictionary = def_v as Dictionary
		var t_id: String = str(def_d.get("id", ""))
		var is_used: bool = bool(used_map.get(t_id, false))
		if not is_used:
			remaining += 1
		var target_phase: String = str(def_d.get("phase", "question"))
		var can_now: bool = (not is_used) and (piece != null) and (
			(target_phase == "selection" and in_selection)
			or (target_phase == "question" and in_question and not _submitted_answers.has(piece_id))
		)
		var active_now: bool = false
		match t_id:
			"blitz_focus":
				active_now = _blitz_focus_pieces.has(piece_id)
			"stone_wall":
				active_now = _stone_wall_pieces.has(piece_id)
			"royal_surge":
				active_now = _royal_surge_pieces.has(piece_id)
			"grit_seal":
				active_now = _grit_seal_pieces.has(piece_id)
			"pawn_double_answer":
				active_now = _pawn_double_answer_pieces.has(piece_id)
			"rook_time_shield":
				active_now = _rook_time_shield_pieces.has(piece_id)
			"queen_gambit":
				active_now = _queen_gambit_pieces.has(piece_id)
			"shield_pierce":
				active_now = (piece != null and piece.shield_pierce_active)
			"critical_pressure":
				active_now = (piece != null and piece.critical_pressure_active)
		tools_out.append({
			"id": t_id,
			"slot": int(def_d.get("slot", 0)),
			"hotkey": str(def_d.get("hotkey", "Q")),
			"name_key": str(def_d.get("name_key", "")),
			"desc_key": str(def_d.get("desc_key", "")),
			"phase": target_phase,
			"icon": str(def_d.get("icon", "tool_strike")),
			"used": is_used,
			"can_use_now": can_now,
			"active_now": active_now,
		})

	return {
		"role": role_id,
		"remaining_charges": remaining,
		"max_charges": GameTypes.TACTICAL_TOOL_MAX_CHARGES,
		"tools": tools_out,
	}


func use_tactical_tool(piece_id: String, slot_idx: int) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null or slot_idx < 0 or slot_idx > 2:
		return {"ok": false, "reason": "invalid_slot"}
	var defs: Array = GameTypes.get_piece_tactical_tools(piece.role)
	if slot_idx >= defs.size():
		return {"ok": false, "reason": "invalid_slot"}
	var def_d: Dictionary = defs[slot_idx] as Dictionary
	var t_id: String = str(def_d.get("id", ""))
	var used_map: Dictionary = _tactical_tool_used.get(piece_id, {}) as Dictionary
	if bool(used_map.get(t_id, false)):
		return {"ok": false, "reason": "already_used"}

	var phase: int = get_phase()
	var target_phase: String = str(def_d.get("phase", "question"))
	if target_phase == "selection" and phase != TurnResolver.TurnPhase.SELECTION:
		return {"ok": false, "reason": "wrong_phase"}
	if target_phase == "question" and phase != TurnResolver.TurnPhase.QUESTION and phase != TurnResolver.TurnPhase.FINAL_QUESTION:
		return {"ok": false, "reason": "wrong_phase"}
	if target_phase == "question" and _submitted_answers.has(piece_id):
		return {"ok": false, "reason": "already_answered"}

	var res: Dictionary = {"ok": false, "reason": "unsupported"}
	match t_id:
		"shield_pierce":
			res = activate_knight_shield_pierce(piece_id)
			res["ok"] = bool(res.get("accepted", res.get("ok", false)))
		"royal_castle":
			res = submit_castle(piece_id)
			res["ok"] = bool(res.get("accepted", res.get("ok", false)))
		"critical_pressure":
			res = activate_queen_critical_pressure(piece_id)
			res["ok"] = bool(res.get("accepted", res.get("ok", false)))
		"bishop_support":
			res = use_bishop_support(piece_id, piece_id)
			res["ok"] = bool(res.get("accepted", res.get("ok", false)))
		"knight_swap", "rook_time_shield", "bishop_insight", "queen_gambit", "pawn_double_answer":
			res = use_piece_joker(piece_id)
		"blitz_focus":
			_blitz_focus_pieces[piece_id] = true
			res = {"ok": true, "effect": "blitz_focus"}
		"stone_wall":
			_stone_wall_pieces[piece_id] = true
			res = {"ok": true, "effect": "stone_wall"}
		"royal_surge":
			_royal_surge_pieces[piece_id] = true
			res = {"ok": true, "effect": "royal_surge"}
		"grit_seal":
			_grit_seal_pieces[piece_id] = true
			res = {"ok": true, "effect": "grit_seal"}
		"scholar_grace", "vanguard_hint":
			var assigned_q: Dictionary = _assigned_questions.get(piece_id, {}) as Dictionary
			var q_id: String = str(assigned_q.get("id", ""))
			if not q_id.is_empty():
				var elim: Dictionary = question_bank.apply_bishop_elimination(q_id, 1)
				var elim_arr: Array = elim.get("eliminated_indices", [])
				if not elim_arr.is_empty():
					assigned_q["eliminated_indices"] = elim_arr
					_assigned_questions[piece_id] = assigned_q
				res = {"ok": true, "effect": t_id, "eliminated_indices": elim_arr}
			else:
				res = {"ok": true, "effect": t_id}

	if bool(res.get("ok", false)):
		used_map[t_id] = true
		_tactical_tool_used[piece_id] = used_map
		var updated_state: Dictionary = get_piece_tactical_tools_state(piece_id)
		res["tool_id"] = t_id
		res["slot"] = slot_idx
		res["remaining_charges"] = int(updated_state.get("remaining_charges", 0))
	return res


func _get_shared_question_type() -> String:
	for pid: Variant in _assigned_questions.keys():
		var q_dict: Dictionary = _assigned_questions[pid] as Dictionary
		var q_type: String = str(q_dict.get("type", ""))
		if not q_type.is_empty():
			return q_type
	return ""


func get_phase_duration(phase: int) -> float:
	var q_type: String = ""
	if phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		q_type = str(_final_question_payload.get("type", ""))
	elif phase == TurnResolver.TurnPhase.QUESTION:
		q_type = _get_shared_question_type()
	return turn_resolver.get_phase_duration(phase, get_current_act(), q_type, get_question_timer_preset())


func has_all_active_players_answered() -> bool:
	var phase: int = get_phase()
	if phase != TurnResolver.TurnPhase.QUESTION and phase != TurnResolver.TurnPhase.FINAL_QUESTION:
		return false
	if phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		for pid: String in board.get_all_piece_ids():
			if not _submitted_answers.has(pid):
				return false
		return true
	if _assigned_questions.is_empty():
		return true
	for pid_var: Variant in _assigned_questions.keys():
		if not _submitted_answers.has(str(pid_var)):
			return false
	return true


func _enter_phase(new_phase: int) -> void:
	_phase_seq += 1
	if new_phase != TurnResolver.TurnPhase.SELECTION:
		_cancel_active_captain_votes()
	elif get_current_act() == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL and _golden_final_question.is_empty():
		_golden_final_question = question_bank.draw_question_for_golden_final(active_locale)
	var duration: float = get_phase_duration(new_phase)
	if new_phase == TurnResolver.TurnPhase.QUESTION or new_phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		duration = maxf(1.0, duration)
		_current_question_duration = duration
	turn_resolver.start_phase(new_phase)
	turn_resolver.phase_time_remaining = duration
	phase_changed.emit(new_phase, duration)


func _clear_turn_buffers() -> void:
	_cancel_active_captain_votes()
	_pending_actions.clear()
	_team_move_votes.clear()
	_locked_stage_action.clear()
	_assigned_questions.clear()
	_submitted_answers.clear()
	_turn_signal_counts.clear()
	_auction_state.clear()
	_auction_completed_for_turn = false
	_auction_advantage_team = GameTypes.Team.NONE
	_last_auction_winning_bid = 0
	_last_auction_summary.clear()
	_active_jokers_this_turn.clear()
	_pawn_double_answer_pieces.clear()
	_rook_time_shield_pieces.clear()
	_queen_gambit_pieces.clear()
	_enemy_time_caps.clear()
	_turn_seat_bonuses.clear()
	_blitz_focus_pieces.clear()
	_stone_wall_pieces.clear()
	_royal_surge_pieces.clear()
	_grit_seal_pieces.clear()
	_king_escaped_teams_this_turn.clear()


func _pick_bot_promotion_role(_p_board: BoardState, _piece_id: String) -> int:
	return GameTypes.PieceRole.QUEEN


func _build_reveal_data(
	resolved_turn: int,
	act: int,
	q_id: String,
	active_pid: String,
	atk_team: int,
	locked_action: Dictionary,
	events: Array[Dictionary],
	scores_before: Dictionary,
	scores_after: Dictionary,
	center_bonus_team: int,
	center_bonus_points: int,
	speed_tiebreaker: Dictionary = {}
) -> Dictionary:
	var raw_q: Dictionary = question_bank.get_question_raw(q_id) if not q_id.is_empty() else {}
	var q_type: String = str(raw_q.get("type", ""))
	var category: String = str(raw_q.get("category", ""))
	var correct_ans: Variant = MatchStats._extract_correct_answer(raw_q) if not raw_q.is_empty() else null

	var target_coord: Vector2i = locked_action.get("target_coord", Vector2i(-1, -1))
	var captured_by_team: int = GameTypes.Team.NONE
	var move_blocked: bool = false
	var golden_changes: Dictionary = {}

	for ev: Dictionary in events:
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "move_succeeded":
			var pid: String = str(ev.get("piece_id", ""))
			var p: BoardState.PieceState = board.get_piece(pid)
			captured_by_team = p.team if p != null else atk_team
		elif ev_type == "move_blocked_by_defense" or ev_type == "team_attack_blocked":
			move_blocked = true
		elif ev_type == "golden_final_resolved":
			golden_changes = (ev.get("score_changes", {}) as Dictionary).duplicate(true)

	var def_team: int = GameTypes.get_enemy_team(atk_team)
	var seats_out: Dictionary = {}
	for seat_id: String in board.get_all_piece_ids():
		var piece: BoardState.PieceState = board.get_piece(seat_id)
		var seat_team: int = piece.team if piece != null else (GameTypes.Team.BRAVO if seat_id.begins_with("bravo") else GameTypes.Team.ALPHA)
		var seat_role: int = piece.role if piece != null else GameTypes.PieceRole.KNIGHT
		var sub: Dictionary = _submitted_answers.get(seat_id, {})
		var answered: bool = not sub.is_empty()
		var player_ans: Variant = sub.get("answer", null) if answered else null
		var is_ok: bool = false
		var seat_q_id_rev: String = _get_question_id_for_seat(seat_id, q_id)
		if answered and not seat_q_id_rev.is_empty():
			var eval_res: Dictionary = question_bank.validate_answer(seat_q_id_rev, player_ans)
			is_ok = bool(eval_res.get("is_correct", false))
		var included: bool = true
		if act == GameTypes.MatchAct.ACT_1_OPENING:
			included = (seat_id == active_pid) or (seat_team == def_team)

		var stat_entry: Dictionary = match_stats.get_seat_stats(seat_id)
		var seat_is_human: bool = (seat_id in _human_piece_ids) or (not bool(stat_entry.get("is_bot", true)))
		var seat_name: String = str(stat_entry.get("display_name", "")).strip_edges()
		var bonus_info: Dictionary = _turn_seat_bonuses.get(seat_id, {})
		seats_out[seat_id] = {
			"team": seat_team,
			"role": seat_role,
			"display_name": seat_name,
			"player_name": seat_name,
			"is_bot": not seat_is_human,
			"is_human": seat_is_human,
			"answered": answered,
			"player_answer": player_ans,
			"is_correct": is_ok,
			"response_time_ms": int(sub.get("response_time_ms", 0)) if answered else 0,
			"included_in_act": included,
			"streak": int(bonus_info.get("streak", get_player_streak(seat_id))),
			"streak_mult_active": bool(bonus_info.get("streak_mult_active", false)),
			"speed_bonus": bool(bonus_info.get("speed_bonus", false)),
		}

	var len_cfg_rev: Dictionary = GameTypes.get_match_length_config(get_match_length())
	return {
		"turn": resolved_turn,
		"total_turns": int(len_cfg_rev["total_turns"]),
		"overtime_start_turn": int(len_cfg_rev["overtime_start"]),
		"act": act,
		"question_id": q_id,
		"question_type": q_type,
		"category": category,
		"correct_answer": correct_ans,
		"target_coord": [target_coord.x, target_coord.y],
		"captured_by_team": captured_by_team,
		"move_blocked": move_blocked,
		"active_piece_id": active_pid,
		"attacking_team": atk_team,
		"center_bonus_team": center_bonus_team,
		"center_bonus_points": center_bonus_points,
		"team_scores_before": scores_before,
		"team_scores_after": scores_after,
		"risk_multipliers": _team_risk_multipliers.duplicate() if act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL else {},
		"golden_score_changes": golden_changes,
		"speed_tiebreaker": speed_tiebreaker.duplicate(true),
		"player_streaks": player_streaks.duplicate(),
		"seats": seats_out,
	}
