extends SceneTree
## Headless end-to-end 3v3 match simulation tests for Chess Conquest 3v3.
## Run: godot --headless --path . --script res://scripts/tests/test_match_flow.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Match Flow Tests ===")
	_test_question_bank_multilingual_and_types()
	_test_same_square_duel_and_bishop_support()
	_test_rook_fortification_castling_and_sudden_death()
	_test_final_question_3v3_and_victory()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_question_bank_multilingual_and_types() -> void:
	var bank := QuestionBank.new()
	var err: Error = bank.load_from_file()
	_assert_true(err == OK and bank.get_question_count() >= 12, "QuestionBank loads >= 12 questions from JSON")

	var q_tr: Dictionary = bank.get_localized_question("mc_01", "tr")
	var q_en: Dictionary = bank.get_localized_question("mc_01", "en")
	var q_ru: Dictionary = bank.get_localized_question("mc_01", "ru")
	_assert_true(
		not str(q_tr.get("prompt", "")).is_empty()
		and not str(q_en.get("prompt", "")).is_empty()
		and not str(q_ru.get("prompt", "")).is_empty(),
		"Multiple-choice question provides tr/en/ru prompts"
	)
	_assert_true(
		not q_tr.has("correct_index") and not q_en.has("correct_value") and not q_ru.has("solution_uci"),
		"Client question payload strips secret answer keys"
	)

	var mc_ok: Dictionary = bank.validate_answer("mc_01", 1)
	var num_ok: Dictionary = bank.validate_answer("num_01", 295.0)
	var mate_ok: Dictionary = bank.validate_answer("mate_01", "F2F7")
	_assert_true(bool(mc_ok.get("is_correct", false)), "Multiple-choice validation accepts correct index")
	_assert_true(bool(num_ok.get("is_correct", false)), "Numeric estimation validates within tolerance")
	_assert_true(bool(mate_ok.get("is_correct", false)), "Mate-in-1 validates UCI move case-insensitively")

	# Numeric duel comparison: closer guess wins even if slower.
	var cmp_num: int = bank.compare_duel_answers(
		"num_01",
		{"answer": 302.0, "response_time_ms": 4000},
		{"answer": 290.0, "response_time_ms": 1200}
	)
	_assert_true(cmp_num == 1, "Numeric duel awards closer estimation")


func _test_same_square_duel_and_bishop_support() -> void:
	var manager := MatchManager.new()
	var alpha_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	var bravo_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.QUEEN]
	var err: Error = manager.start_match(alpha_roles, bravo_roles, "tr")
	_assert_true(err == OK, "MatchManager starts match in Turkish locale")

	var board: BoardState = manager.get_board()
	# Position Alpha Knight (alpha_0) at (1,3) and Bravo Knight (bravo_0) at (1,7) to duel on White tile (2,5).
	board.get_piece("alpha_0").coord = Vector2i(1, 3)
	board.set_tile_owner(Vector2i(1, 3), GameTypes.Team.ALPHA)
	board.get_piece("bravo_0").coord = Vector2i(1, 7)
	board.set_tile_owner(Vector2i(1, 7), GameTypes.Team.BRAVO)
	board.recalculate_supply_lines()

	var duel_target := Vector2i(2, 5) # (2+5=7 -> White tile, multiple_choice)

	_assert_true(bool(manager.submit_move("alpha_0", duel_target).get("accepted", false)), "Alpha Knight submits move to (2,5)")
	_assert_true(bool(manager.submit_move("bravo_0", duel_target).get("accepted", false)), "Bravo Knight submits move to (2,5)")

	var assigned: Dictionary = manager.advance_to_question_phase()
	var alpha_q: Dictionary = assigned.get("alpha_0", {})
	var bravo_q: Dictionary = assigned.get("bravo_0", {})
	_assert_true(
		not alpha_q.is_empty() and alpha_q.get("id", "") == bravo_q.get("id", ""),
		"Opposing duelists receive the exact same question"
	)

	# Alpha Bishop (alpha_1) uses elimination support on Alpha Knight (alpha_0).
	var support_res: Dictionary = manager.use_bishop_support("alpha_1", "alpha_0")
	_assert_true(bool(support_res.get("ok", false)), "Bishop elimination support succeeds")
	_assert_true((support_res.get("eliminated_indices", []) as Array).size() == 2, "Bishop removes 2 wrong options")
	_assert_true(board.get_piece("alpha_1").ability_cooldown == GameTypes.BISHOP_ELIMINATION_COOLDOWN, "Bishop cooldown set to 2 turns")

	var q_raw: Dictionary = manager.get_question_bank().get_question_raw(str(alpha_q["id"]))
	var correct_idx: int = int(q_raw["correct_index"])
	_assert_true(correct_idx in (support_res.get("remaining_indices", []) as Array), "Correct option remains after Bishop elimination")

	# Both answer correctly; Alpha is faster (900ms vs 2400ms) -> Alpha wins duel.
	manager.submit_answer("alpha_0", correct_idx, 900)
	manager.submit_answer("bravo_0", correct_idx, 2400)
	var summary: Dictionary = manager.resolve_current_turn()

	_assert_true(board.get_piece("alpha_0").coord == duel_target, "Faster Alpha Knight wins duel and moves to (2,5)")
	_assert_true(board.get_piece("bravo_0").coord == Vector2i(1, 7), "Slower Bravo Knight remains at (1,7)")
	_assert_true(board.get_piece("alpha_1").ability_cooldown == 1, "Bishop cooldown ticks down after turn")
	_assert_true(int(summary.get("resolved_turn", 0)) == 1, "Turn 1 resolved cleanly")


func _test_rook_fortification_castling_and_sudden_death() -> void:
	var manager := MatchManager.new()
	var alpha_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	var bravo_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN]
	manager.start_match(alpha_roles, bravo_roles, "en")

	var board: BoardState = manager.get_board()
	# Check balanced middle power star placement across y=4 and y=5.
	var stars: Array[BoardTile] = board.get_power_star_tiles()
	_assert_true(
		stars.size() == 3 and stars[0].coord == Vector2i(2, 4) and stars[1].coord == Vector2i(4, 5) and stars[2].coord == Vector2i(6, 5),
		"3 power stars are balanced across middle rows y=4 and y=5"
	)

	# Turn 2: Alpha Rook castles via MatchManager.
	_assert_true(bool(manager.submit_castle("alpha_2").get("accepted", false)), "Alpha Rook submits castling")
	manager.advance_to_question_phase()
	manager.resolve_current_turn()
	_assert_true(board.get_king_coord(GameTypes.Team.ALPHA) == Vector2i(6, 0), "King shifts to (6,0) after castling")
	_assert_true(board.get_piece("alpha_2").coord == Vector2i(5, 0), "Rook shifts to (5,0) after castling")
	_assert_true(board.has_used_castling(GameTypes.Team.ALPHA), "Alpha castling right marked used")

	# Verify turn 40+ sudden death adds +1 damage.
	board.current_turn = GameTypes.SUDDEN_DEATH_TURN + 1
	board.set_tile_owner(Vector2i(5, 2), GameTypes.Team.BRAVO)
	var dmg_sd: int = MoveRules.calculate_attack_damage(board, "alpha_2", Vector2i(5, 2))
	_assert_true(dmg_sd == 2, "Sudden death (turn > 40) adds +1 attack damage")


func _test_final_question_3v3_and_victory() -> void:
	var manager := MatchManager.new()
	var alpha_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.QUEEN]
	var bravo_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN]
	manager.start_match(alpha_roles, bravo_roles, "ru")

	var ended_state: Dictionary = {"winner": GameTypes.Team.NONE, "reason": ""}
	manager.match_ended.connect(func(w_team: int, reason: String) -> void:
		ended_state["winner"] = w_team
		ended_state["reason"] = reason
	)

	var board: BoardState = manager.get_board()
	var bravo_king: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
	bravo_king.king_hp = 2 # Queen deals 2 damage -> would drop to 0, but Final Question must trigger at 1 HP.

	board.get_piece("alpha_2").coord = Vector2i(4, 8)
	board.set_tile_owner(Vector2i(4, 8), GameTypes.Team.ALPHA)
	board.recalculate_supply_lines()

	manager.submit_move("alpha_2", GameTypes.BRAVO_KING_START)
	var assigned: Dictionary = manager.advance_to_question_phase()
	var q_id: String = str(assigned["alpha_2"]["id"])
	var q_raw: Dictionary = manager.get_question_bank().get_question_raw(q_id)
	var answer_val: Variant = _extract_correct_answer(q_raw)

	manager.submit_answer("alpha_2", answer_val, 800)
	var turn_summary: Dictionary = manager.resolve_current_turn()

	_assert_true(bool(turn_summary.get("trigger_final_question", false)), "King attack triggers 6-player 3v3 Final Question")
	_assert_true(manager.get_phase() == TurnResolver.TurnPhase.FINAL_QUESTION, "MatchManager enters FINAL_QUESTION phase")
	_assert_true(bravo_king.king_hp == 1, "Defending King is held at 1 HP until Final Question resolves")

	# Round 1 of Final Question: Bravo (defenders) answer 3/3 correctly, Alpha answers 1/3 -> Bravo survives!
	var final_q: Dictionary = manager.get_final_question_payload()
	var final_raw: Dictionary = manager.get_question_bank().get_question_raw(str(final_q["id"]))
	var final_correct: Variant = _extract_correct_answer(final_raw)
	var final_wrong: Variant = _extract_wrong_answer(final_raw)

	manager.submit_answer("alpha_0", final_correct, 1000)
	manager.submit_answer("alpha_1", final_wrong, 1000)
	manager.submit_answer("alpha_2", final_wrong, 1000)
	manager.submit_answer("bravo_0", final_correct, 1200)
	manager.submit_answer("bravo_1", final_correct, 1300)
	manager.submit_answer("bravo_2", final_correct, 1400)

	var defend_res: Dictionary = manager.resolve_final_question()
	_assert_true(not bool(defend_res.get("match_ended", true)), "Defenders winning 3v3 Final Question keeps King alive")
	_assert_true(bravo_king.king_hp == 1 and bravo_king.fortification_hp >= 1, "Surviving King keeps 1 HP and gains fortification")
	_assert_true(manager.get_phase() == TurnResolver.TurnPhase.SELECTION, "Match returns to SELECTION phase after successful defense")

	# Round 2: Alpha Queen attacks 1-HP Bravo King again -> triggers Final Question, Alpha wins 3/3 vs 0/3 -> Victory!
	manager.submit_move("alpha_2", GameTypes.BRAVO_KING_START)
	var assigned2: Dictionary = manager.advance_to_question_phase()
	var q_raw2: Dictionary = manager.get_question_bank().get_question_raw(str(assigned2["alpha_2"]["id"]))
	manager.submit_answer("alpha_2", _extract_correct_answer(q_raw2), 700)
	manager.resolve_current_turn()

	var final_q2: Dictionary = manager.get_final_question_payload()
	var final_raw2: Dictionary = manager.get_question_bank().get_question_raw(str(final_q2["id"]))
	var final_correct2: Variant = _extract_correct_answer(final_raw2)
	var final_wrong2: Variant = _extract_wrong_answer(final_raw2)

	manager.submit_answer("alpha_0", final_correct2, 900)
	manager.submit_answer("alpha_1", final_correct2, 1000)
	manager.submit_answer("alpha_2", final_correct2, 1100)
	manager.submit_answer("bravo_0", final_wrong2, 1500)
	manager.submit_answer("bravo_1", final_wrong2, 1500)
	manager.submit_answer("bravo_2", final_wrong2, 1500)

	var win_res: Dictionary = manager.resolve_final_question()
	_assert_true(bool(win_res.get("match_ended", false)), "Attackers winning 3v3 Final Question ends the match")
	_assert_true(
		manager.get_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and int(ended_state["winner"]) == GameTypes.Team.ALPHA,
		"match_ended signal emits ALPHA victory"
	)
	_assert_true(bravo_king.king_hp == 0, "Defeated Bravo King drops to 0 HP")


func _extract_correct_answer(q_raw: Dictionary) -> Variant:
	var q_type: String = str(q_raw.get("type", ""))
	if q_type == "multiple_choice":
		return int(q_raw.get("correct_index", 0))
	if q_type == "numeric_estimation":
		return float(q_raw.get("correct_value", 0.0))
	if q_type == "mate_in_1":
		return str(q_raw.get("solution_uci", ""))
	return null


func _extract_wrong_answer(q_raw: Dictionary) -> Variant:
	var q_type: String = str(q_raw.get("type", ""))
	if q_type == "multiple_choice":
		return (int(q_raw.get("correct_index", 0)) + 1) % 4
	if q_type == "numeric_estimation":
		return float(q_raw.get("correct_value", 0.0)) + 99999.0
	if q_type == "mate_in_1":
		return "a1a2"
	return null
