class_name MatchManager
extends RefCounted
## Server-authoritative match orchestrator combining BoardState, MoveRules,
## QuestionBank, and TurnResolver for 3v3 online matches.

signal phase_changed(new_phase: int, duration_seconds: float)
signal turn_resolved(turn_summary: Dictionary)
signal match_ended(winner_team: int, reason: String)

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")

var board: BoardState = BoardState.new()
var question_bank: QuestionBank = QuestionBank.new()
var turn_resolver: TurnResolver = TurnResolver.new()
var match_stats: MatchStats = MatchStats.new()

var active_locale: String = "en"
var winner_team: int = GameTypes.Team.NONE

var _pending_actions: Dictionary = {}
var _assigned_questions: Dictionary = {}
var _submitted_answers: Dictionary = {}
var _final_question_payload: Dictionary = {}
var _pending_final_attack: Dictionary = {}


func start_match(
	alpha_roles: Array[int] = [],
	bravo_roles: Array[int] = [],
	locale: String = "",
	questions_path: String = QuestionBank.DEFAULT_QUESTIONS_PATH
) -> Error:
	var load_err: Error = question_bank.load_from_file(questions_path)
	if load_err != OK:
		return load_err

	active_locale = question_bank.resolve_locale(locale)
	board.setup_default_board(alpha_roles, bravo_roles)
	match_stats.reset(board)
	winner_team = GameTypes.Team.NONE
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


func set_roster_metadata(roster_seats: Dictionary) -> void:
	match_stats.apply_roster_metadata(roster_seats)


func submit_move(piece_id: String, target_coord: Vector2i) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}

	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}

	if not MoveRules.is_valid_move(board, piece_id, target_coord):
		return {"accepted": false, "reason": "invalid_move"}

	_pending_actions[piece_id] = {
		"type": "move",
		"target_coord": target_coord,
	}
	return {"accepted": true, "type": "move", "target_coord": target_coord}


func submit_castle(piece_id: String) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}

	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}

	if not MoveRules.can_castle(board, piece.team, piece_id):
		return {"accepted": false, "reason": "castling_not_allowed"}

	_pending_actions[piece_id] = {"type": "castle"}
	return {"accepted": true, "type": "castle"}


func submit_pass(piece_id: String) -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {"accepted": false, "reason": "wrong_phase"}

	if board.get_piece(piece_id) == null:
		return {"accepted": false, "reason": "unknown_piece"}

	_pending_actions[piece_id] = {"type": "pass"}
	return {"accepted": true, "type": "pass"}


func advance_to_question_phase() -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.SELECTION:
		return {}

	_assigned_questions.clear()
	_submitted_answers.clear()

	# Share the exact same question when two opposing players target the same square.
	var shared_by_target: Dictionary = {}
	var sorted_pids: Array = _pending_actions.keys()
	sorted_pids.sort()

	for pid: String in sorted_pids:
		var action: Dictionary = _pending_actions[pid]
		if str(action.get("type", "")) != "move":
			continue

		var target_coord: Vector2i = action.get("target_coord", Vector2i(-1, -1))
		if shared_by_target.has(target_coord):
			_assigned_questions[pid] = (shared_by_target[target_coord] as Dictionary).duplicate(true)
			continue

		var tile: BoardTile = board.get_tile(target_coord)
		if tile == null:
			continue

		var q_payload: Dictionary = question_bank.draw_question_for_tile(
			tile.tile_type,
			tile.base_color_type,
			active_locale,
			false
		)
		shared_by_target[target_coord] = q_payload
		_assigned_questions[pid] = q_payload.duplicate(true)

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


func submit_answer(piece_id: String, answer: Variant, response_time_ms: int = 1000) -> Dictionary:
	var phase: int = get_phase()
	if phase != TurnResolver.TurnPhase.QUESTION and phase != TurnResolver.TurnPhase.FINAL_QUESTION:
		return {"accepted": false, "reason": "wrong_phase"}

	if board.get_piece(piece_id) == null:
		return {"accepted": false, "reason": "unknown_piece"}

	if phase == TurnResolver.TurnPhase.QUESTION and not _assigned_questions.has(piece_id):
		return {"accepted": false, "reason": "no_assigned_question"}

	_submitted_answers[piece_id] = {
		"answer": answer,
		"response_time_ms": maxi(0, response_time_ms),
	}
	return {"accepted": true}


func resolve_current_turn() -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.QUESTION and get_phase() != TurnResolver.TurnPhase.RESOLUTION:
		return {}

	_enter_phase(TurnResolver.TurnPhase.RESOLUTION)

	var assignments_ids: Dictionary = {}
	for pid: String in _assigned_questions.keys():
		assignments_ids[pid] = str((_assigned_questions[pid] as Dictionary).get("id", ""))

	var summary: Dictionary = turn_resolver.resolve_turn(
		board,
		question_bank,
		_pending_actions,
		_submitted_answers,
		assignments_ids
	)
	match_stats.record_turn_summary(summary, board, question_bank, assignments_ids, _submitted_answers)
	match_stats.sync_roles_from_board(board)
	turn_resolved.emit(summary)

	if bool(summary.get("trigger_final_question", false)):
		_pending_final_attack = summary.get("final_attack_info", {})
		_submitted_answers.clear()
		_final_question_payload = question_bank.draw_question_for_tile(
			GameTypes.TileType.KING_BASE,
			GameTypes.TileType.WHITE,
			active_locale,
			true
		)
		_enter_phase(TurnResolver.TurnPhase.FINAL_QUESTION)
	else:
		_clear_turn_buffers()
		_enter_phase(TurnResolver.TurnPhase.SELECTION)

	return summary


func resolve_final_question() -> Dictionary:
	if get_phase() != TurnResolver.TurnPhase.FINAL_QUESTION:
		return {}

	var final_q_id: String = str(_final_question_payload.get("id", ""))
	var result: Dictionary = turn_resolver.resolve_final_question(
		board,
		question_bank,
		final_q_id,
		_pending_final_attack,
		_submitted_answers
	)
	match_stats.record_final_question_answers(board, question_bank, final_q_id, _submitted_answers)

	_clear_turn_buffers()
	_final_question_payload.clear()
	_pending_final_attack.clear()

	if bool(result.get("match_ended", false)):
		winner_team = int(result.get("winner_team", GameTypes.Team.NONE))
		_enter_phase(TurnResolver.TurnPhase.MATCH_OVER)
		match_ended.emit(winner_team, "king_captured_final_question")
	else:
		_enter_phase(TurnResolver.TurnPhase.SELECTION)

	return result


func tick(delta: float) -> void:
	if not turn_resolver.tick(delta):
		return

	match get_phase():
		TurnResolver.TurnPhase.SELECTION:
			advance_to_question_phase()
		TurnResolver.TurnPhase.QUESTION:
			resolve_current_turn()
		TurnResolver.TurnPhase.FINAL_QUESTION:
			resolve_final_question()


func _enter_phase(new_phase: int) -> void:
	var duration: float = turn_resolver.start_phase(new_phase)
	phase_changed.emit(new_phase, duration)


func _clear_turn_buffers() -> void:
	_pending_actions.clear()
	_assigned_questions.clear()
	_submitted_answers.clear()
