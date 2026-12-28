class_name TurnResolver
extends RefCounted
## Deterministic turn state machine, duel & capture resolver,
## sudden death (turn 40+), and 6-player (3v3) final question evaluator.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")

enum TurnPhase {
	IDLE = 0,
	SELECTION = 1,
	QUESTION = 2,
	RESOLUTION = 3,
	FINAL_QUESTION = 4,
	MATCH_OVER = 5,
	AUCTION = 6,
	PROMOTION = 7,
}

var current_phase: int = TurnPhase.IDLE
var phase_time_remaining: float = 0.0


func get_phase_duration(
	phase: int,
	act: int = GameTypes.MatchAct.ACT_1_OPENING,
	question_type: String = "",
	timer_preset: int = GameTypes.QuestionTimerPreset.STANDARD
) -> float:
	match phase:
		TurnPhase.SELECTION:
			if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
				return float(GameTypes.ACT_2_SELECTION_SECONDS)
			if act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
				return float(GameTypes.ACT_3_SELECTION_SECONDS)
			return float(GameTypes.SELECTION_PHASE_SECONDS)
		TurnPhase.QUESTION:
			if not question_type.is_empty():
				return GameTypes.get_question_duration_seconds(question_type, timer_preset)
			return GameTypes.get_question_duration_seconds("multiple_choice", timer_preset)
		TurnPhase.RESOLUTION:
			return float(GameTypes.RESOLUTION_PHASE_SECONDS)
		TurnPhase.FINAL_QUESTION:
			if not question_type.is_empty():
				return GameTypes.get_question_duration_seconds(question_type, timer_preset)
			return GameTypes.get_question_duration_seconds("multiple_choice", timer_preset)
		TurnPhase.AUCTION:
			return float(GameTypes.AUCTION_PHASE_SECONDS)
		TurnPhase.PROMOTION:
			return float(GameTypes.PROMOTION_PHASE_SECONDS)
	return 0.0


func start_phase(phase: int) -> float:
	current_phase = phase
	phase_time_remaining = get_phase_duration(phase)
	return phase_time_remaining


func tick(delta: float) -> bool:
	if current_phase == TurnPhase.IDLE or current_phase == TurnPhase.MATCH_OVER:
		return false
	phase_time_remaining = maxf(0.0, phase_time_remaining - maxf(0.0, delta))
	return phase_time_remaining <= 0.0


func resolve_turn(
	board: BoardState,
	question_bank: QuestionBank,
	actions: Dictionary,
	answers: Dictionary,
	assignments: Dictionary
) -> Dictionary:
	var events: Array[Dictionary] = []
	var moves_by_target: Dictionary = {}

	# 1) Process Castling actions first (once per match per team).
	for piece_id: String in actions.keys():
		var action: Dictionary = actions[piece_id]
		if str(action.get("type", "")) == "castle":
			var piece: BoardState.PieceState = board.get_piece(piece_id)
			if piece != null:
				var castle_res: Dictionary = MoveRules.execute_castle(board, piece.team, piece_id)
				events.append({
					"type": "castle",
					"piece_id": piece_id,
					"team": piece.team,
					"result": castle_res,
				})

	# 2) Group move/attack actions by target coordinate to detect same-square duels.
	for piece_id: String in actions.keys():
		var action: Dictionary = actions[piece_id]
		if str(action.get("type", "")) != "move":
			continue
		var target_coord: Vector2i = action.get("target_coord", Vector2i(-1, -1))
		if not moves_by_target.has(target_coord):
			moves_by_target[target_coord] = []
		(moves_by_target[target_coord] as Array).append(piece_id)

	var trigger_final_question: bool = false
	var final_attack_info: Dictionary = {}

	# 3) Resolve each target coordinate deterministically.
	var sorted_targets: Array = moves_by_target.keys()
	sorted_targets.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a.y * GameTypes.BOARD_WIDTH + a.x) < (b.y * GameTypes.BOARD_WIDTH + b.x)
	)

	for target_coord: Vector2i in sorted_targets:
		var contenders: Array = moves_by_target[target_coord]
		var alpha_contenders: Array[String] = []
		var bravo_contenders: Array[String] = []

		for pid: String in contenders:
			var p: BoardState.PieceState = board.get_piece(pid)
			if p == null:
				continue
			if p.team == GameTypes.Team.ALPHA:
				alpha_contenders.append(pid)
			elif p.team == GameTypes.Team.BRAVO:
				bravo_contenders.append(pid)

		if not alpha_contenders.is_empty() and not bravo_contenders.is_empty():
			# Cross-team duel on the same square.
			var alpha_pid: String = alpha_contenders[0]
			var bravo_pid: String = bravo_contenders[0]
			var q_id: String = str(assignments.get(alpha_pid, assignments.get(bravo_pid, "")))
			var sub_a: Dictionary = answers.get(alpha_pid, {})
			var sub_b: Dictionary = answers.get(bravo_pid, {})

			var duel_cmp: int = question_bank.compare_duel_answers(q_id, sub_a, sub_b)
			if duel_cmp == 0:
				events.append({
					"type": "duel_draw",
					"target_coord": target_coord,
					"alpha_piece_id": alpha_pid,
					"bravo_piece_id": bravo_pid,
				})
				continue

			var winner_pid: String = alpha_pid if duel_cmp > 0 else bravo_pid
			var loser_pid: String = bravo_pid if duel_cmp > 0 else alpha_pid
			var move_outcome: Dictionary = _apply_validated_attack(board, winner_pid, target_coord)
			events.append({
				"type": "duel_resolved",
				"target_coord": target_coord,
				"winner_piece_id": winner_pid,
				"loser_piece_id": loser_pid,
				"move_result": move_outcome,
			})
			if move_outcome.get("trigger_final_question", false):
				trigger_final_question = true
				final_attack_info = move_outcome.get("final_attack_info", {})
		else:
			# Single-team move/attack (pick first contender if teammates targeted same square).
			var active_pid: String = str(contenders[0])
			var q_id: String = str(assignments.get(active_pid, ""))
			var sub: Dictionary = answers.get(active_pid, {})

			if sub.is_empty():
				events.append({
					"type": "move_failed_no_answer",
					"piece_id": active_pid,
					"target_coord": target_coord,
				})
				continue

			var eval_res: Dictionary = question_bank.validate_answer(q_id, sub.get("answer", null))
			if not bool(eval_res.get("is_correct", false)):
				events.append({
					"type": "move_failed_wrong_answer",
					"piece_id": active_pid,
					"target_coord": target_coord,
				})
				continue

			var move_outcome: Dictionary = _apply_validated_attack(board, active_pid, target_coord)
			events.append({
				"type": "move_succeeded",
				"piece_id": active_pid,
				"target_coord": target_coord,
				"move_result": move_outcome,
			})
			if move_outcome.get("trigger_final_question", false):
				trigger_final_question = true
				final_attack_info = move_outcome.get("final_attack_info", {})

	# 4) Tick down piece ability cooldowns and advance turn counter.
	for team in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece in board.get_team_pieces(team):
			if piece.ability_cooldown > 0:
				piece.ability_cooldown -= 1

	board.current_turn += 1
	var sudden_death_active: bool = board.current_turn > GameTypes.SUDDEN_DEATH_TURN

	return {
		"resolved_turn": board.current_turn - 1,
		"next_turn": board.current_turn,
		"sudden_death_active": sudden_death_active,
		"trigger_final_question": trigger_final_question,
		"final_attack_info": final_attack_info,
		"events": events,
	}


func _apply_validated_attack(
	board: BoardState,
	piece_id: String,
	target_coord: Vector2i
) -> Dictionary:
	var target_tile: BoardTile = board.get_tile(target_coord)
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if target_tile == null or piece == null:
		return {"success": false}

	var was_enemy_king: bool = target_tile.is_king_base() and target_tile.owner_team == GameTypes.get_enemy_team(piece.team)
	var king_hp_before: int = target_tile.king_hp if was_enemy_king else 0

	var move_res: Dictionary = MoveRules.execute_move(board, piece_id, target_coord)
	if not bool(move_res.get("success", false)):
		return move_res

	if was_enemy_king:
		# King cannot drop straight to 0 HP without passing through the 6-player 3v3 Final Question.
		if target_tile.king_hp <= GameTypes.KING_FINAL_QUESTION_HP or king_hp_before <= GameTypes.KING_FINAL_QUESTION_HP:
			target_tile.king_hp = GameTypes.KING_FINAL_QUESTION_HP
			move_res["trigger_final_question"] = true
			move_res["final_attack_info"] = {
				"attacking_team": piece.team,
				"defending_team": target_tile.owner_team,
				"attacker_piece_id": piece_id,
				"king_coord": target_coord,
			}

	return move_res


func resolve_final_question(
	board: BoardState,
	question_bank: QuestionBank,
	final_question_id: String,
	final_attack_info: Dictionary,
	team_answers: Dictionary
) -> Dictionary:
	var attacking_team: int = int(final_attack_info.get("attacking_team", GameTypes.Team.NONE))
	var defending_team: int = int(final_attack_info.get("defending_team", GameTypes.Team.NONE))

	var attack_stats: Dictionary = _score_team_final_answers(
		board, question_bank, final_question_id, attacking_team, team_answers
	)
	var defend_stats: Dictionary = _score_team_final_answers(
		board, question_bank, final_question_id, defending_team, team_answers
	)

	var atk_ratio: float = float(attack_stats.get("correct_ratio", float(attack_stats.get("correct_count", 0)) / float(maxi(1, int(attack_stats.get("team_size", GameTypes.TEAM_SIZE))))))
	var def_ratio: float = float(defend_stats.get("correct_ratio", float(defend_stats.get("correct_count", 0)) / float(maxi(1, int(defend_stats.get("team_size", GameTypes.TEAM_SIZE))))))
	var attackers_win: bool = false
	if not is_equal_approx(atk_ratio, def_ratio):
		attackers_win = atk_ratio > def_ratio
	elif not is_equal_approx(float(attack_stats["avg_error"]), float(defend_stats["avg_error"])):
		attackers_win = float(attack_stats["avg_error"]) < float(defend_stats["avg_error"])
	elif int(attack_stats["avg_time_ms"]) != int(defend_stats["avg_time_ms"]):
		attackers_win = int(attack_stats["avg_time_ms"]) < int(defend_stats["avg_time_ms"])
	else:
		# Tie defaults to defending King surviving at 1 HP.
		attackers_win = false

	var king_tile: BoardTile = board.get_king_tile(defending_team)
	if attackers_win:
		if king_tile != null:
			king_tile.king_hp = 0
		return {
			"attackers_win": true,
			"match_ended": true,
			"winner_team": attacking_team,
			"attack_stats": attack_stats,
			"defend_stats": defend_stats,
		}

	if king_tile != null:
		king_tile.king_hp = GameTypes.KING_FINAL_QUESTION_HP
		king_tile.fortification_hp = maxi(king_tile.fortification_hp, 1)

	return {
		"attackers_win": false,
		"match_ended": false,
		"winner_team": GameTypes.Team.NONE,
		"attack_stats": attack_stats,
		"defend_stats": defend_stats,
	}


func _score_team_final_answers(
	board: BoardState,
	question_bank: QuestionBank,
	question_id: String,
	team: int,
	team_answers: Dictionary
) -> Dictionary:
	var correct_count: int = 0
	var total_time_ms: int = 0
	var total_error: float = 0.0
	var answered_count: int = 0

	for piece in board.get_team_pieces(team):
		var sub: Dictionary = team_answers.get(piece.piece_id, {})
		if sub.is_empty():
			total_time_ms += GameTypes.QUESTION_PHASE_SECONDS * 1000
			total_error += 1000.0
			continue

		answered_count += 1
		var eval_res: Dictionary = question_bank.validate_answer(question_id, sub.get("answer", null))
		if bool(eval_res.get("is_correct", false)):
			correct_count += 1
		var err_dist: float = float(eval_res.get("error_distance", 1.0))
		total_error += 1000.0 if is_inf(err_dist) else err_dist
		total_time_ms += int(sub.get("response_time_ms", GameTypes.QUESTION_PHASE_SECONDS * 1000))

	var team_size: int = maxi(1, board.get_team_pieces(team).size())
	return {
		"team": team,
		"team_size": team_size,
		"correct_count": correct_count,
		"correct_ratio": float(correct_count) / float(team_size),
		"answered_count": answered_count,
		"avg_time_ms": int(total_time_ms / team_size),
		"avg_error": total_error / float(team_size),
	}


func score_team_answers(
	board: BoardState,
	question_bank: QuestionBank,
	question_id: String,
	team: int,
	answers: Dictionary,
	timer_preset: int = GameTypes.QuestionTimerPreset.STANDARD,
	seat_question_ids: Dictionary = {}
) -> Dictionary:
	var correct_count: int = 0
	var total_time_ms: int = 0
	var correct_time_ms_sum: int = 0
	var total_error: float = 0.0
	var answered_count: int = 0
	var best_piece_id: String = ""
	var best_submission: Dictionary = {}
	var per_seat: Dictionary = {}
	var raw_q_meta: Dictionary = question_bank.get_question_raw(question_id)
	var max_q_ms: int = int(roundf(GameTypes.get_question_duration_seconds(str(raw_q_meta.get("type", "multiple_choice")), timer_preset) * 1000.0))

	for piece: BoardState.PieceState in board.get_team_pieces(team):
		var sub: Dictionary = answers.get(piece.piece_id, {})
		if sub.is_empty():
			total_time_ms += max_q_ms
			total_error += 1000.0
			per_seat[piece.piece_id] = {
				"answered": false,
				"is_correct": false,
				"error_distance": INF,
				"response_time_ms": max_q_ms,
			}
			continue

		answered_count += 1
		var seat_q_id: String = str(seat_question_ids.get(piece.piece_id, question_id))
		var eval_res: Dictionary = question_bank.validate_answer(seat_q_id, sub.get("answer", null))
		var is_ok: bool = bool(eval_res.get("is_correct", false))
		var err_dist: float = float(eval_res.get("error_distance", 1.0))
		total_error += 1000.0 if is_inf(err_dist) else err_dist
		var resp_ms: int = int(sub.get("response_time_ms", max_q_ms))
		total_time_ms += resp_ms
		if is_ok:
			correct_count += 1
			correct_time_ms_sum += resp_ms

		per_seat[piece.piece_id] = {
			"answered": true,
			"is_correct": is_ok,
			"error_distance": err_dist,
			"response_time_ms": resp_ms,
		}

		if best_piece_id.is_empty():
			best_piece_id = piece.piece_id
			best_submission = sub
		else:
			var cmp: int = question_bank.compare_duel_answers(seat_q_id, sub, best_submission)
			if cmp > 0:
				best_piece_id = piece.piece_id
				best_submission = sub

	var team_size: int = maxi(1, board.get_team_pieces(team).size())
	var correct_avg_time_ms: int = int(roundf(float(correct_time_ms_sum) / float(correct_count))) if correct_count > 0 else max_q_ms
	return {
		"team": team,
		"team_size": team_size,
		"correct_count": correct_count,
		"correct_ratio": float(correct_count) / float(team_size),
		"answered_count": answered_count,
		"avg_time_ms": int(total_time_ms / team_size),
		"correct_avg_time_ms": correct_avg_time_ms,
		"correct_avg_time_sec": float(correct_avg_time_ms) / 1000.0,
		"avg_error": total_error / float(team_size),
		"best_piece_id": best_piece_id,
		"best_submission": best_submission,
		"per_seat": per_seat,
	}


func compare_team_answers(
	question_bank: QuestionBank,
	question_id: String,
	attack_stats: Dictionary,
	defend_stats: Dictionary
) -> int:
	var atk_correct: int = int(attack_stats.get("correct_count", 0))
	var def_correct: int = int(defend_stats.get("correct_count", 0))
	var atk_size: int = maxi(1, int(attack_stats.get("team_size", GameTypes.TEAM_SIZE)))
	var def_size: int = maxi(1, int(defend_stats.get("team_size", GameTypes.TEAM_SIZE)))
	var atk_ratio: float = float(attack_stats.get("correct_ratio", float(atk_correct) / float(atk_size)))
	var def_ratio: float = float(defend_stats.get("correct_ratio", float(def_correct) / float(def_size)))
	if not is_equal_approx(atk_ratio, def_ratio):
		return 1 if atk_ratio > def_ratio else -1

	var raw_q: Dictionary = question_bank.get_question_raw(question_id)
	var q_type: String = str(raw_q.get("type", "multiple_choice"))
	var atk_err: float = float(attack_stats.get("avg_error", 0.0))
	var def_err: float = float(defend_stats.get("avg_error", 0.0))
	if (q_type == "numeric_estimation" or not is_equal_approx(atk_err, def_err)) and not is_equal_approx(atk_err, def_err):
		return 1 if atk_err < def_err else -1

	if atk_correct > 0:
		var atk_corr_time: int = int(attack_stats.get("correct_avg_time_ms", attack_stats.get("avg_time_ms", 0)))
		var def_corr_time: int = int(defend_stats.get("correct_avg_time_ms", defend_stats.get("avg_time_ms", 0)))
		if atk_corr_time != def_corr_time:
			return 1 if atk_corr_time < def_corr_time else -1

	var atk_time: int = int(attack_stats.get("avg_time_ms", 0))
	var def_time: int = int(defend_stats.get("avg_time_ms", 0))
	if atk_time != def_time:
		return 1 if atk_time < def_time else -1

	return 0


func execute_single_stage_move(
	board: BoardState,
	piece_id: String,
	target_coord: Vector2i,
	auto_promote: bool = true
) -> Dictionary:
	var target_tile: BoardTile = board.get_tile(target_coord)
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if target_tile == null or piece == null:
		return {"success": false, "reason": "invalid_target"}

	var was_enemy_king: bool = target_tile.is_king_base() and target_tile.owner_team == GameTypes.get_enemy_team(piece.team)
	var move_res: Dictionary = MoveRules.execute_move(board, piece_id, target_coord, auto_promote)
	if not bool(move_res.get("success", false)):
		return move_res

	if was_enemy_king and target_tile.king_hp <= 0:
		move_res["king_knockout"] = true
		move_res["winner_team"] = piece.team
	else:
		move_res["king_knockout"] = false
	return move_res
