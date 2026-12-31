class_name LocalBotAI
extends RefCounted
## Local bot AI controller for the 5 non-human seats (2 Alpha allies + 3 Bravo opponents).
## Schedules realistic delays for selection, Bishop support, and question answering.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")

var human_piece_id: String = "alpha_0"
var human_piece_ids: Array[String] = ["alpha_0"]
var bot_accuracy: float = 0.55

var _rng := RandomNumberGenerator.new()
var _active_phase: int = TurnResolver.TurnPhase.IDLE
var _phase_elapsed: float = 0.0
var _scheduled_actions: Array[Dictionary] = []
var _reserved_team_targets: Dictionary = {}


func _init() -> void:
	_rng.randomize()


func configure(p_human_piece_id: String = "alpha_0", p_accuracy: float = 0.55) -> void:
	human_piece_id = p_human_piece_id
	human_piece_ids.clear()
	if not p_human_piece_id.is_empty():
		human_piece_ids.append(p_human_piece_id)
	bot_accuracy = clampf(p_accuracy, 0.0, 1.0)


func configure_humans(p_human_piece_ids: Array[String], p_accuracy: float = 0.55) -> void:
	human_piece_ids.clear()
	for pid: String in p_human_piece_ids:
		if not pid.is_empty() and not (pid in human_piece_ids):
			human_piece_ids.append(pid)
	human_piece_id = human_piece_ids[0] if not human_piece_ids.is_empty() else ""
	bot_accuracy = clampf(p_accuracy, 0.0, 1.0)


func apply_bot_difficulty(difficulty: int) -> void:
	bot_accuracy = clampf(GameTypes.get_bot_accuracy_for_difficulty(difficulty), 0.0, 1.0)


func set_piece_controlled_by_bot(piece_id: String, match_manager: MatchManager = null) -> void:
	if piece_id.is_empty():
		return
	var idx: int = human_piece_ids.find(piece_id)
	if idx >= 0:
		human_piece_ids.remove_at(idx)
	human_piece_id = human_piece_ids[0] if not human_piece_ids.is_empty() else ""

	if match_manager == null:
		return

	var current_phase: int = match_manager.get_phase()
	if current_phase != _active_phase:
		return

	for entry: Dictionary in _scheduled_actions:
		if str(entry.get("piece_id", "")) == piece_id and str(entry.get("kind", "")) in ["selection", "answer"]:
			return

	if current_phase == TurnResolver.TurnPhase.SELECTION:
		var act: int = match_manager.get_current_act()
		if act == GameTypes.MatchAct.ACT_1_OPENING and piece_id != match_manager.get_active_piece_id():
			return
		var piece_obj: BoardState.PieceState = match_manager.get_board().get_piece(piece_id)
		if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			if piece_obj == null or piece_obj.team != match_manager.get_active_attacking_team():
				return
			var active_act2_pid: String = match_manager.get_active_piece_id()
			if not active_act2_pid.is_empty() and piece_id != active_act2_pid:
				return
		if act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL or act == GameTypes.MatchAct.OVERTIME:
			return
		_scheduled_actions.append({
			"kind": "selection",
			"piece_id": piece_id,
			"delay": _phase_elapsed + 0.3,
			"done": false,
		})
	elif current_phase == TurnResolver.TurnPhase.QUESTION or current_phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		var is_final: bool = (current_phase == TurnResolver.TurnPhase.FINAL_QUESTION)
		if not is_final and match_manager.get_assigned_question(piece_id).is_empty():
			return
		_scheduled_actions.append({
			"kind": "answer",
			"piece_id": piece_id,
			"is_final": is_final,
			"delay": _phase_elapsed + 0.8,
			"done": false,
		})


func set_piece_controlled_by_human(piece_id: String) -> void:
	if piece_id.is_empty():
		return
	if not (piece_id in human_piece_ids):
		human_piece_ids.append(piece_id)
	if human_piece_id.is_empty():
		human_piece_id = piece_id
	for i: int in range(_scheduled_actions.size() - 1, -1, -1):
		var entry: Dictionary = _scheduled_actions[i]
		if str(entry.get("piece_id", "")) == piece_id and not bool(entry.get("done", false)):
			_scheduled_actions.remove_at(i)


func on_phase_started(phase: int, match_manager: MatchManager) -> void:
	_active_phase = phase
	_phase_elapsed = 0.0
	_scheduled_actions.clear()
	_reserved_team_targets.clear()

	if match_manager == null:
		return

	var board: BoardState = match_manager.get_board()
	if board == null:
		return

	if phase == TurnResolver.TurnPhase.SELECTION:
		_schedule_selection_actions(board, match_manager)
	elif phase == TurnResolver.TurnPhase.AUCTION:
		_schedule_auction_bids(match_manager)
	elif phase == TurnResolver.TurnPhase.QUESTION:
		_schedule_question_actions(board, match_manager, false)
	elif phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		_schedule_question_actions(board, match_manager, true)


func tick(delta: float, match_manager: MatchManager) -> Array[Dictionary]:
	var emitted_events: Array[Dictionary] = []
	if match_manager == null:
		return emitted_events

	var phase: int = match_manager.get_phase()
	if phase != _active_phase:
		return emitted_events

	_phase_elapsed += maxf(0.0, delta)

	for entry: Dictionary in _scheduled_actions:
		if bool(entry.get("done", false)):
			continue
		if _phase_elapsed < float(entry.get("delay", 0.0)):
			continue

		entry["done"] = true
		var kind: String = str(entry.get("kind", ""))
		var piece_id: String = str(entry.get("piece_id", ""))

		if kind == "selection":
			var board: BoardState = match_manager.get_board()
			var res: Dictionary = _execute_selection_for_bot(board, match_manager, piece_id)
			emitted_events.append({
				"type": "bot_selection",
				"piece_id": piece_id,
				"result": res,
			})
		elif kind == "auction_bid":
			var bid_team: int = int(entry.get("team", GameTypes.Team.BRAVO))
			var bid_val: int = _pick_smart_auction_bid(match_manager, bid_team)
			var res: Dictionary = match_manager.submit_auction_bid(bid_team, bid_val)
			emitted_events.append({
				"type": "bot_auction_bid",
				"team": bid_team,
				"bid": bid_val,
				"accepted": bool(res.get("accepted", false)),
			})
		elif kind == "risk":
			var team_id: int = int(entry.get("team", GameTypes.Team.BRAVO))
			var mult: int = _pick_smart_risk_multiplier(match_manager, team_id)
			var res: Dictionary = match_manager.submit_risk_multiplier(team_id, mult)
			emitted_events.append({
				"type": "bot_risk",
				"team": team_id,
				"multiplier": mult,
				"accepted": bool(res.get("accepted", false)),
			})
		elif kind == "signal":
			var sig_id: int = int(entry.get("signal_id", GameTypes.TeamSignal.GOT_THIS))
			var res: Dictionary = match_manager.send_team_signal(piece_id, sig_id)
			if bool(res.get("ok", false)):
				emitted_events.append({
					"type": "bot_signal",
					"piece_id": piece_id,
					"team": int(res.get("team", GameTypes.Team.ALPHA)),
					"signal_id": sig_id,
				})
		elif kind == "bishop_support":
			var ally_id: String = str(entry.get("ally_id", ""))
			var res: Dictionary = match_manager.use_bishop_support(piece_id, ally_id)
			if bool(res.get("ok", false)):
				emitted_events.append({
					"type": "bishop_support",
					"bishop_id": piece_id,
					"ally_id": ally_id,
					"result": res,
				})
		elif kind == "answer":
			var is_final: bool = bool(entry.get("is_final", false))
			var q_payload: Dictionary = (
				match_manager.get_final_question_payload()
				if is_final
				else match_manager.get_assigned_question(piece_id)
			)
			if not q_payload.is_empty():
				var answer: Variant = _generate_bot_answer(match_manager.get_question_bank(), q_payload)
				var response_ms: int = int(roundf(_phase_elapsed * 1000.0))
				var res: Dictionary = match_manager.submit_answer(piece_id, answer, response_ms)
				var b_piece: BoardState.PieceState = match_manager.get_board().get_piece(piece_id)
				emitted_events.append({
					"type": "bot_answer",
					"piece_id": piece_id,
					"team": b_piece.team if b_piece != null else GameTypes.Team.NONE,
					"answer": answer,
					"question_type": str(q_payload.get("type", "")),
					"accepted": bool(res.get("accepted", false)),
				})

	return emitted_events


func all_bots_ready(phase: int) -> bool:
	if phase != _active_phase:
		return false
	for entry: Dictionary in _scheduled_actions:
		if not bool(entry.get("done", false)):
			return false
	return true


func flush_risk_selections(match_manager: MatchManager) -> Array[Dictionary]:
	var emitted_events: Array[Dictionary] = []
	if match_manager == null:
		return emitted_events
	if match_manager.get_phase() != TurnResolver.TurnPhase.SELECTION:
		return emitted_events
	if match_manager.get_current_act() != GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		return emitted_events

	for entry: Dictionary in _scheduled_actions:
		if bool(entry.get("done", false)) or str(entry.get("kind", "")) != "risk":
			continue
		entry["done"] = true
		var team_id: int = int(entry.get("team", GameTypes.Team.BRAVO))
		var mult: int = _pick_smart_risk_multiplier(match_manager, team_id)
		var res: Dictionary = match_manager.submit_risk_multiplier(team_id, mult)
		emitted_events.append({
			"type": "bot_risk",
			"team": team_id,
			"multiplier": mult,
			"accepted": bool(res.get("accepted", false)),
		})

	for team_id: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		if match_manager.get_team_risk_multiplier(team_id) > 0:
			continue
		var prefix: String = "alpha_" if team_id == GameTypes.Team.ALPHA else "bravo_"
		var has_human: bool = false
		for h_id: String in human_piece_ids:
			if h_id.begins_with(prefix):
				has_human = true
				break
		if not has_human:
			var mult2: int = _pick_smart_risk_multiplier(match_manager, team_id)
			var res2: Dictionary = match_manager.submit_risk_multiplier(team_id, mult2)
			emitted_events.append({
				"type": "bot_risk",
				"team": team_id,
				"multiplier": mult2,
				"accepted": bool(res2.get("accepted", false)),
			})

	return emitted_events


func _schedule_selection_actions(board: BoardState, match_manager: MatchManager) -> void:
	var act: int = match_manager.get_current_act()
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		var active_pid: String = match_manager.get_active_piece_id()
		if not active_pid.is_empty() and not (active_pid in human_piece_ids):
			_scheduled_actions.append({
				"kind": "selection",
				"piece_id": active_pid,
				"delay": _rng.randf_range(0.4, 1.4),
				"done": false,
			})
	elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		var atk_team: int = match_manager.get_active_attacking_team()
		var active_pid: String = match_manager.get_active_piece_id()
		if not active_pid.is_empty() and not (active_pid in human_piece_ids):
			_scheduled_actions.append({
				"kind": "selection",
				"piece_id": active_pid,
				"delay": _rng.randf_range(0.7, 1.8),
				"done": false,
			})

		var signal_scheduled: bool = false
		for piece: BoardState.PieceState in board.get_team_pieces(atk_team):
			if not (piece.piece_id in human_piece_ids) and piece.piece_id != active_pid:
				if not signal_scheduled and _rng.randf() < 0.45:
					signal_scheduled = true
					var sig_choices: Array[int] = [
						GameTypes.TeamSignal.GOT_THIS,
						GameTypes.TeamSignal.PUSH_KING,
						GameTypes.TeamSignal.HOLD_CENTER,
						GameTypes.TeamSignal.PLAY_SAFE,
					]
					_scheduled_actions.append({
						"kind": "signal",
						"piece_id": piece.piece_id,
						"signal_id": sig_choices[_rng.randi_range(0, sig_choices.size() - 1)],
						"delay": _rng.randf_range(1.2, 2.8),
						"done": false,
					})
	elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		for team_id: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			var prefix: String = "alpha_" if team_id == GameTypes.Team.ALPHA else "bravo_"
			var has_human: bool = false
			for h_id: String in human_piece_ids:
				if h_id.begins_with(prefix):
					has_human = true
					break
			if not has_human:
				_scheduled_actions.append({
					"kind": "risk",
					"team": team_id,
					"piece_id": "",
					"delay": _rng.randf_range(0.5, 1.5),
					"done": false,
				})


func _schedule_auction_bids(match_manager: MatchManager) -> void:
	for team_id: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var prefix: String = "alpha_" if team_id == GameTypes.Team.ALPHA else "bravo_"
		var has_human: bool = false
		for h_id: String in human_piece_ids:
			if h_id.begins_with(prefix):
				has_human = true
				break
		if not has_human:
			_scheduled_actions.append({
				"kind": "auction_bid",
				"team": team_id,
				"piece_id": "",
				"delay": _rng.randf_range(0.7, 1.5),
				"done": false,
			})


func _pick_smart_auction_bid(match_manager: MatchManager, team_id: int) -> int:
	var score: int = match_manager.get_team_score(team_id)
	var max_bid: int = mini(score, GameTypes.AUCTION_MAX_BID)
	if max_bid <= 0:
		return 0
	var roll: float = _rng.randf()
	if roll < 0.25:
		return 0
	if max_bid <= 5:
		return _rng.randi_range(mini(2, max_bid), max_bid)
	return clampi(int(roundf(float(max_bid) * _rng.randf_range(0.30, 0.85))), 1, max_bid)


func _pick_smart_risk_multiplier(match_manager: MatchManager, team_id: int) -> int:
	var my_score: int = match_manager.get_team_score(team_id)
	var enemy_score: int = match_manager.get_team_score(GameTypes.get_enemy_team(team_id))
	var diff: int = my_score - enemy_score
	if diff <= -20:
		return GameTypes.RiskMultiplier.ALL_IN
	if diff >= 25:
		return GameTypes.RiskMultiplier.SAFE
	return GameTypes.RiskMultiplier.BOLD if _rng.randf() < 0.6 else GameTypes.RiskMultiplier.SAFE


func _schedule_question_actions(board: BoardState, match_manager: MatchManager, is_final: bool) -> void:
	var bot_ids: Array[String] = _get_bot_piece_ids(board)

	# Schedule Bishop support early in QUESTION phase for teammates with multiple-choice questions.
	if not is_final:
		for bot_id: String in bot_ids:
			var bishop: BoardState.PieceState = board.get_piece(bot_id)
			if bishop == null or bishop.role != GameTypes.PieceRole.BISHOP or bishop.ability_cooldown > 0:
				continue
			var ally_id: String = _find_bishop_support_target(board, match_manager, bishop)
			if not ally_id.is_empty():
				_scheduled_actions.append({
					"kind": "bishop_support",
					"piece_id": bot_id,
					"ally_id": ally_id,
					"delay": _rng.randf_range(1.0, 2.5),
					"done": false,
				})

	for bot_id: String in bot_ids:
		var q_payload: Dictionary = (
			match_manager.get_final_question_payload()
			if is_final
			else match_manager.get_assigned_question(bot_id)
		)
		if q_payload.is_empty():
			continue
		var q_type: String = str(q_payload.get("type", "multiple_choice"))
		var answer_delay: float = _pick_question_delay(q_type)
		_scheduled_actions.append({
			"kind": "answer",
			"piece_id": bot_id,
			"is_final": is_final,
			"delay": answer_delay,
			"done": false,
		})


func _pick_question_delay(q_type: String) -> float:
	match q_type:
		"numeric_estimation":
			return _rng.randf_range(3.0, 12.5)
		"mate_in_1", "chess_tactic", "chess":
			return _rng.randf_range(4.0, 16.0)
	return _rng.randf_range(2.0, 9.5)


func _get_bot_piece_ids(board: BoardState) -> Array[String]:
	var result: Array[String] = []
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in board.get_team_pieces(team):
			if not (piece.piece_id in human_piece_ids):
				result.append(piece.piece_id)
	return result


func _execute_selection_for_bot(
	board: BoardState,
	match_manager: MatchManager,
	piece_id: String
) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {"accepted": false, "reason": "unknown_piece"}

	# If own King is threatened and King Escape is ready, occasionally slide King to safety.
	var my_king_coord: Vector2i = board.get_king_coord(piece.team)
	var my_enemy_team: int = GameTypes.get_enemy_team(piece.team)
	if board.can_use_king_escape(piece.team) and MoveRules.is_square_attacked_by_team(board, my_king_coord, my_enemy_team):
		var esc_moves: Array[Vector2i] = MoveRules.get_king_escape_moves(board, piece.team)
		if not esc_moves.is_empty():
			var chosen_esc: Vector2i = esc_moves[_rng.randi_range(0, esc_moves.size() - 1)]
			match_manager.execute_king_escape(piece_id, chosen_esc)

	# Consider Rook castling when King is pressured or occasionally after turn 1.
	if piece.role == GameTypes.PieceRole.ROOK and MoveRules.can_castle(board, piece.team, piece_id):
		var king_tile: BoardTile = board.get_king_tile(piece.team)
		var king_hp: int = king_tile.king_hp if king_tile != null else GameTypes.KING_INITIAL_HP
		if king_hp <= 3 or (board.current_turn >= 2 and _rng.randf() < 0.25):
			return match_manager.submit_castle(piece_id)

	# Consider Knight Shield Pierce if an enemy shielded tile is within jump range.
	if piece.role == GameTypes.PieceRole.KNIGHT and piece.ability_cooldown == 0 and not piece.shield_pierce_active:
		var enemy_team: int = GameTypes.get_enemy_team(piece.team)
		for offset: Vector2i in MoveRules.KNIGHT_OFFSETS:
			var cand: Vector2i = piece.coord + offset
			if not GameTypes.is_valid_coord(cand):
				continue
			var cand_tile: BoardTile = board.get_tile(cand)
			if cand_tile != null and cand_tile.owner_team == enemy_team and cand_tile.is_shielded():
				match_manager.activate_knight_shield_pierce(piece_id)
				break

	var valid_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, piece_id)
	if valid_moves.is_empty():
		return match_manager.submit_pass(piece_id)

	var best_coord: Vector2i = _pick_best_move(board, piece, valid_moves)
	if piece.role == GameTypes.PieceRole.QUEEN and piece.ability_cooldown == 0 and not piece.critical_pressure_active:
		var target_tile: BoardTile = board.get_tile(best_coord)
		var enemy_team_q: int = GameTypes.get_enemy_team(piece.team)
		if target_tile != null and (
			(target_tile.is_king_base() and target_tile.owner_team == enemy_team_q)
			or (target_tile.is_power_star() and target_tile.owner_team != piece.team)
			or (target_tile.owner_team == enemy_team_q and _rng.randf() < 0.5)
		):
			match_manager.activate_queen_critical_pressure(piece_id)

	if not _reserved_team_targets.has(piece.team):
		_reserved_team_targets[piece.team] = []
	(_reserved_team_targets[piece.team] as Array).append(best_coord)

	return match_manager.submit_move(piece_id, best_coord)


func _pick_best_move(
	board: BoardState,
	piece: BoardState.PieceState,
	valid_moves: Array[Vector2i]
) -> Vector2i:
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)
	var forward_dir: int = GameTypes.get_forward_direction(piece.team)
	var reserved: Array = _reserved_team_targets.get(piece.team, [])
	var my_king_coord: Vector2i = board.get_king_coord(piece.team)
	var king_threatened: bool = MoveRules.is_square_attacked_by_team(board, my_king_coord, enemy_team)

	var best_score: float = -INF
	var best_coord: Vector2i = valid_moves[0]

	for coord: Vector2i in valid_moves:
		var tile: BoardTile = board.get_tile(coord)
		if tile == null:
			continue

		var score: float = 0.0
		var target_piece: BoardState.PieceState = board.get_piece_at(coord)
		var hits_enemy_guard: bool = board.get_guard_pawn_team(coord) == enemy_team

		if tile.is_king_base() and tile.owner_team == enemy_team and not board.is_king_shielded(enemy_team):
			score += 120.0
		elif hits_enemy_guard:
			score += 60.0
		elif target_piece != null and target_piece.team == enemy_team:
			score += 45.0
		elif tile.is_power_star() and tile.owner_team != piece.team:
			score += 52.0
		elif GameTypes.is_center_2_star_coord(coord) and tile.owner_team != piece.team:
			score += 36.0
		elif tile.owner_team == enemy_team:
			score += 24.0
		elif tile.owner_team == GameTypes.Team.NONE:
			score += 14.0
		else:
			score += 2.0

		# Reward screening a threatened King ray or capturing the sniper.
		if king_threatened:
			if target_piece != null and target_piece.team == enemy_team and MoveRules.is_square_attacked_by_team(board, my_king_coord, enemy_team):
				var dx_t: int = absi(target_piece.coord.x - my_king_coord.x)
				var dy_t: int = absi(target_piece.coord.y - my_king_coord.y)
				if dx_t == 0 or dy_t == 0 or dx_t == dy_t or (dx_t == 1 and dy_t == 2) or (dx_t == 2 and dy_t == 1):
					score += 40.0
			var dx_c: int = absi(coord.x - my_king_coord.x)
			var dy_c: int = absi(coord.y - my_king_coord.y)
			if (dx_c == 0 or dy_c == 0 or dx_c == dy_c) and maxi(dx_c, dy_c) <= 2:
				score += 22.0

		# Reward advancing toward enemy back row.
		var delta_y: int = (coord.y - piece.coord.y) * forward_dir
		score += float(delta_y) * 2.0

		# Avoid stacking teammates onto the exact same square.
		if coord in reserved:
			score -= 25.0

		score += _rng.randf_range(0.0, 4.0)
		if score > best_score:
			best_score = score
			best_coord = coord

	return best_coord


func _find_bishop_support_target(
	board: BoardState,
	match_manager: MatchManager,
	bishop: BoardState.PieceState
) -> String:
	var allies: Array[BoardState.PieceState] = board.get_team_pieces(bishop.team)
	var fallback_id: String = ""

	for ally: BoardState.PieceState in allies:
		var q_payload: Dictionary = match_manager.get_assigned_question(ally.piece_id)
		if q_payload.is_empty():
			continue
		if str(q_payload.get("type", "")) != "multiple_choice":
			continue
		if q_payload.has("eliminated_indices"):
			continue
		if ally.piece_id in human_piece_ids:
			return ally.piece_id
		if fallback_id.is_empty():
			fallback_id = ally.piece_id

	return fallback_id


func _generate_bot_answer(question_bank: QuestionBank, q_payload: Dictionary) -> Variant:
	var q_id: String = str(q_payload.get("id", ""))
	var raw_q: Dictionary = question_bank.get_question_raw(q_id)
	var q_type: String = str(q_payload.get("type", "multiple_choice"))
	var should_answer_correctly: bool = _rng.randf() < bot_accuracy

	if q_type == "multiple_choice":
		var correct_idx: int = int(raw_q.get("correct_index", 0))
		if should_answer_correctly:
			return correct_idx

		var options: Array = q_payload.get("options", [])
		var eliminated: Array = q_payload.get("eliminated_indices", [])
		var wrong_candidates: Array[int] = []
		for i: int in range(options.size()):
			if i != correct_idx and not (i in eliminated):
				wrong_candidates.append(i)
		if wrong_candidates.is_empty():
			return correct_idx
		return wrong_candidates[_rng.randi_range(0, wrong_candidates.size() - 1)]

	if q_type == "numeric_estimation":
		var correct_val: float = float(raw_q.get("correct_value", 0.0))
		var tolerance: float = maxf(1.0, float(raw_q.get("tolerance", 1.0)))
		if should_answer_correctly:
			return correct_val + _rng.randf_range(-0.8 * tolerance, 0.8 * tolerance)
		var sign_dir: float = -1.0 if _rng.randf() < 0.5 else 1.0
		return correct_val + sign_dir * _rng.randf_range(1.5 * tolerance, 4.0 * tolerance)

	if q_type == "mate_in_1" or q_type == "chess_tactic":
		var solution_uci: String = str(raw_q.get("solution_uci", "a1a2"))
		return solution_uci if should_answer_correctly else "a1a2"

	return 0
