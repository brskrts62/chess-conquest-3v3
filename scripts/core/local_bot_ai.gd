class_name LocalBotAI
extends RefCounted
## Smart 32-piece FIDE chess & trivia bot controller for LoreConquest v3.0.
## Evaluates all legal FIDE moves with 1-2 ply negamax/alpha-beta search,
## MVV-LVA capture ordering, center 4 control, hanging-piece safety,
## checkmate-in-1 priority, realistic Armageddon clock-second auction bids,
## draw offer evaluation, and collaborative team-mode duel answers.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")

var human_piece_id: String = "alpha_0"
var human_piece_ids: Array[String] = ["alpha_0"]
var bot_accuracy: float = 0.55
var bot_difficulty: int = GameTypes.BotDifficulty.MEDIUM

var _rng := RandomNumberGenerator.new()
var _active_phase: int = -1
var _active_turn_key: String = ""
var _phase_elapsed: float = 0.0
var _scheduled_actions: Array[Dictionary] = []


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
	bot_difficulty = difficulty
	bot_accuracy = clampf(GameTypes.get_bot_accuracy_for_difficulty(difficulty), 0.0, 1.0)


func _is_bot_seat(seat_id: String) -> bool:
	return not (seat_id in human_piece_ids)


func set_piece_controlled_by_bot(seat_id: String, match_manager: MatchManager = null) -> void:
	if seat_id.is_empty():
		return
	var idx: int = human_piece_ids.find(seat_id)
	if idx >= 0:
		human_piece_ids.remove_at(idx)
	human_piece_id = human_piece_ids[0] if not human_piece_ids.is_empty() else ""
	if match_manager != null and match_manager.get_phase() == _active_phase:
		_schedule_for_phase(match_manager, _active_phase)


func _compute_turn_key(cur_phase: int, match_manager: MatchManager) -> String:
	var b: BoardState = match_manager.get_board()
	var fm: int = b.fullmove_number if b != null else 1
	var stm: int = b.side_to_move if b != null else GameTypes.Team.ALPHA
	return "%d|%d|%d|%s" % [cur_phase, fm, stm, match_manager.get_active_seat_id()]


func on_phase_started(new_phase: int, match_manager: MatchManager) -> void:
	on_phase_changed(new_phase, match_manager)


func on_phase_changed(new_phase: int, match_manager: MatchManager) -> void:
	_active_phase = new_phase
	_active_turn_key = _compute_turn_key(new_phase, match_manager)
	_phase_elapsed = 0.0
	_scheduled_actions.clear()
	_schedule_for_phase(match_manager, new_phase)


func _schedule_for_phase(match_manager: MatchManager, phase: int) -> void:
	match phase:
		MatchManager.TurnPhase.SELECTION:
			var active_seat: String = match_manager.get_active_seat_id()
			if _is_bot_seat(active_seat):
				_scheduled_actions.append({
					"kind": "move",
					"seat_id": active_seat,
					"delay": _rng.randf_range(0.55, 1.05),
					"done": false,
				})

		MatchManager.TurnPhase.AUCTION:
			for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
				var team_has_human: bool = false
				for sid: String in match_manager.get_team_seat_ids(team):
					if not _is_bot_seat(sid):
						team_has_human = true
						break
				if not team_has_human:
					_scheduled_actions.append({
						"kind": "auction_bid",
						"team": team,
						"delay": _rng.randf_range(0.6, 1.4),
						"done": false,
					})

		MatchManager.TurnPhase.QUESTION:
			for sid: String in match_manager.get_all_seat_ids():
				if _is_bot_seat(sid):
					var base_delay: float = 3.2 if bot_difficulty == GameTypes.BotDifficulty.EASY else (2.4 if bot_difficulty == GameTypes.BotDifficulty.MEDIUM else 1.7)
					_scheduled_actions.append({
						"kind": "answer",
						"seat_id": sid,
						"delay": maxf(0.8, base_delay + _rng.randf_range(-0.6, 2.2)),
						"done": false,
					})

		MatchManager.TurnPhase.PROMOTION:
			var pending: Dictionary = match_manager.get_pending_promotion()
			var p_seat: String = str(pending.get("seat_id", ""))
			if not p_seat.is_empty() and _is_bot_seat(p_seat):
				_scheduled_actions.append({
					"kind": "promotion",
					"seat_id": p_seat,
					"delay": 0.45,
					"done": false,
				})


func tick(delta: float, match_manager: MatchManager) -> void:
	if match_manager == null:
		return
	var cur_phase: int = match_manager.get_phase()
	var turn_key: String = _compute_turn_key(cur_phase, match_manager)
	if cur_phase != _active_phase or turn_key != _active_turn_key:
		on_phase_changed(cur_phase, match_manager)
	if cur_phase == MatchManager.TurnPhase.MATCH_OVER:
		return

	_phase_elapsed += delta
	for entry: Dictionary in _scheduled_actions:
		if bool(entry.get("done", false)):
			continue
		if _phase_elapsed < float(entry.get("delay", 0.5)):
			continue
		entry["done"] = true
		var kind: String = str(entry.get("kind", ""))
		match kind:
			"move":
				var seat_id: String = str(entry["seat_id"])
				var team: int = match_manager.get_seat_team(seat_id)
				var mv: Dictionary = choose_chess_move(match_manager.get_board(), team, bot_difficulty)
				if not mv.is_empty():
					var verified: Dictionary = ChessEngine.find_legal_move(match_manager.get_board(), mv["from"], mv["to"], team)
					if not verified.is_empty():
						match_manager.submit_chess_move(seat_id, verified["from"], verified["to"])
			"auction_bid":
				var team: int = int(entry["team"])
				var duel: Dictionary = match_manager.get_pending_duel()
				var target_role: int = int(duel.get("captured_role", GameTypes.PieceRole.PAWN))
				var is_last_breath: bool = bool(duel.get("is_last_breath", false))
				var clock: float = match_manager.get_team_clock(team)
				var bid: int = choose_auction_bid(match_manager.get_board(), team, target_role, is_last_breath, clock, bot_difficulty)
				match_manager.submit_auction_bid(team, bid)
			"answer":
				var sid: String = str(entry["seat_id"])
				var duel: Dictionary = match_manager.get_pending_duel()
				var q: Dictionary = duel.get("question", {})
				if not q.is_empty():
					var ans: Variant = generate_bot_answer(q, match_manager.get_question_bank())
					var resp_ms: int = int(round(_phase_elapsed * 1000.0))
					match_manager.submit_answer(sid, ans, resp_ms)
			"promotion":
				var p_seat: String = str(entry["seat_id"])
				match_manager.submit_promotion_choice(p_seat, GameTypes.PieceRole.QUEEN)


func choose_chess_move(board: BoardState, team: int, difficulty: int = GameTypes.BotDifficulty.MEDIUM) -> Dictionary:
	var moves: Array[Dictionary] = ChessEngine.get_legal_moves(board, team)
	if moves.is_empty():
		return {}

	var enemy: int = GameTypes.get_enemy_team(team)
	var sign_mult: int = 1 if team == GameTypes.Team.ALPHA else -1

	# Check immediate checkmate-in-1 first
	for mv: Dictionary in moves:
		var sim: BoardState = board.clone()
		ChessEngine.apply_move(sim, mv, GameTypes.PieceRole.QUEEN)
		if ChessEngine.is_checkmate(sim, enemy):
			if difficulty != GameTypes.BotDifficulty.EASY or _rng.randf() < 0.70:
				return mv

	# MVV-LVA ordering so captures and center moves are evaluated first
	moves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = _move_order_score(a)
		var sb: int = _move_order_score(b)
		return sa > sb
	)

	var best_score: int = -9999999
	var best_move: Dictionary = moves[0]

	if difficulty == GameTypes.BotDifficulty.MASTER:
		# 2-ply alpha-beta search (top 18 ordered candidates for crisp WebGL speed)
		var limit: int = mini(moves.size(), 18)
		var alpha: int = -9999999
		var beta: int = 9999999
		for i: int in range(limit):
			var mv: Dictionary = moves[i]
			var sim: BoardState = board.clone()
			ChessEngine.apply_move(sim, mv, GameTypes.PieceRole.QUEEN)
			var score: int = -_negamax(sim, 1, -beta, -alpha, -sign_mult)
			if ChessEngine.is_threefold_repetition(sim) and score > -150:
				score -= 400
			score += _rng.randi_range(-8, 8)
			if score > best_score:
				best_score = score
				best_move = mv
			alpha = maxi(alpha, best_score)
	else:
		# EASY (1-ply + wider noise) / MEDIUM (1-ply + hanging-piece safety check)
		var noise: int = 160 if difficulty == GameTypes.BotDifficulty.EASY else 28
		for mv: Dictionary in moves:
			var sim: BoardState = board.clone()
			ChessEngine.apply_move(sim, mv, GameTypes.PieceRole.QUEEN)
			var score: int = ChessEngine.evaluate_position_cp(sim) * sign_mult
			if difficulty == GameTypes.BotDifficulty.MEDIUM:
				# Hanging piece / bad recapture penalty
				var to_coord: Vector2i = mv["to"]
				if ChessEngine.is_square_attacked(sim, to_coord, enemy):
					var moved_val: int = GameTypes.get_piece_centipawn_value(int(mv["role"]))
					var cap_val: int = GameTypes.get_piece_centipawn_value(int(mv["captured_role"])) if bool(mv.get("is_capture", false)) else 0
					if moved_val > cap_val:
						score -= int((moved_val - cap_val) * 0.65)
			if ChessEngine.is_threefold_repetition(sim) and score > -150:
				score -= 400
			score += _rng.randi_range(-noise, noise)
			if score > best_score:
				best_score = score
				best_move = mv

	return best_move


func _negamax(board: BoardState, depth: int, alpha: int, beta: int, sign_mult: int) -> int:
	var team: int = GameTypes.Team.ALPHA if sign_mult > 0 else GameTypes.Team.BRAVO
	if depth <= 0:
		return ChessEngine.evaluate_position_cp(board) * sign_mult
	var moves: Array[Dictionary] = ChessEngine.get_legal_moves(board, team)
	if moves.is_empty():
		if ChessEngine.is_in_check(board, team):
			return -100000
		return 0
	moves.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return _move_order_score(a) > _move_order_score(b)
	)
	var limit: int = mini(moves.size(), 12)
	var best: int = -9999999
	for i: int in range(limit):
		var mv: Dictionary = moves[i]
		var sim: BoardState = board.clone()
		ChessEngine.apply_move(sim, mv, GameTypes.PieceRole.QUEEN)
		var val: int = -_negamax(sim, depth - 1, -beta, -alpha, -sign_mult)
		if val > best:
			best = val
		alpha = maxi(alpha, best)
		if alpha >= beta:
			break
	return best


func _move_order_score(mv: Dictionary) -> int:
	var s: int = 0
	if bool(mv.get("is_capture", false)):
		s += 1000 + GameTypes.get_piece_centipawn_value(int(mv.get("captured_role", 0))) - int(GameTypes.get_piece_centipawn_value(int(mv.get("role", 0))) / 10)
	if bool(mv.get("is_promotion", false)):
		s += 900
	if bool(mv.get("is_castling", false)):
		s += 120
	if GameTypes.is_center_auction_square(mv.get("to", Vector2i(-1, -1))):
		s += 60
	return s


func choose_auction_bid(
	_board: BoardState,
	_team: int,
	target_role: int,
	is_last_breath: bool,
	remaining_clock: float,
	difficulty: int = GameTypes.BotDifficulty.MEDIUM
) -> int:
	var max_bid: int = GameTypes.get_max_auction_bid(remaining_clock)
	if max_bid <= 0:
		return 0
	if remaining_clock < 35.0 and not is_last_breath and target_role != GameTypes.PieceRole.QUEEN:
		return 0

	var frac: float = 0.15
	if is_last_breath:
		frac = _rng.randf_range(0.55, 0.85)
	elif target_role == GameTypes.PieceRole.QUEEN:
		frac = _rng.randf_range(0.45, 0.75)
	elif target_role == GameTypes.PieceRole.ROOK:
		frac = _rng.randf_range(0.25, 0.50)
	elif target_role == GameTypes.PieceRole.KNIGHT or target_role == GameTypes.PieceRole.BISHOP:
		frac = _rng.randf_range(0.10, 0.30)
	else:
		# Center pawn capture
		frac = _rng.randf_range(0.0, 0.18)

	if difficulty == GameTypes.BotDifficulty.EASY:
		frac *= 0.7
	elif difficulty == GameTypes.BotDifficulty.MASTER:
		frac = minf(1.0, frac * 1.1)

	return clampi(int(round(float(max_bid) * frac)), 0, max_bid)


func evaluate_draw_offer(board: BoardState, bot_team: int) -> bool:
	var eval_cp: int = ChessEngine.evaluate_position_cp(board)
	var bot_eval: int = eval_cp if bot_team == GameTypes.Team.ALPHA else -eval_cp
	if bot_eval <= -150:
		return true
	if absi(bot_eval) <= 50 and board.fullmove_number >= 30:
		return true
	return false


func generate_bot_answer(question: Dictionary, question_bank: QuestionBank) -> Variant:
	var q_id: String = str(question.get("id", ""))
	var raw_q: Dictionary = question_bank.get_question_raw(q_id)
	if raw_q.is_empty():
		return 0
	var q_type: String = str(raw_q.get("type", "multiple_choice"))
	var should_succeed: bool = (_rng.randf() < bot_accuracy)

	if q_type == "multiple_choice":
		var correct_idx: int = int(raw_q.get("correct_index", raw_q.get("answer_index", 0)))
		if should_succeed:
			return correct_idx
		var wrong: Array[int] = []
		for i: int in range(4):
			if i != correct_idx:
				wrong.append(i)
		return wrong[_rng.randi_range(0, wrong.size() - 1)]

	if q_type == "numeric_estimation":
		var correct_val: float = float(raw_q.get("correct_value", raw_q.get("answer", 0.0)))
		if should_succeed:
			return correct_val
		var offset: float = maxf(5.0, absf(correct_val) * _rng.randf_range(0.25, 0.75))
		return round(correct_val + (offset if _rng.randf() < 0.5 else -offset))

	return 0
