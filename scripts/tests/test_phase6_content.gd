extends SceneTree
## Headless unit tests for Phase 6A: 108+ categorized trilingual question bank,
## no-repeat shuffled decks, MatchStats MVP & serialization, and MiniChessBoard
## strict side-to-move selection & legal target computation.
## Run: godot --headless --path . --script res://scripts/tests/test_phase6_content.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const MiniChessBoard = preload("res://scripts/ui/mini_chess_board.gd")

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Phase 6A Content & Stats Tests ===")
	_test_question_pool_108_and_validation()
	_test_no_repeat_shuffled_decks()
	_test_match_stats_mvp_and_serialization()
	_test_match_manager_live_stats_tracking()
	_test_mini_chess_board_side_to_move_and_targets()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_question_pool_108_and_validation() -> void:
	var bank := QuestionBank.new()
	var err: Error = bank.load_from_file()
	_assert_true(err == OK, "QuestionBank loads questions_sample.json cleanly")

	var all_ids: Array[String] = bank.get_all_question_ids()
	_assert_true(all_ids.size() >= 108, "Question pool has at least 108 unique questions (got %d)" % all_ids.size())

	var mc_count: int = 0
	var num_count: int = 0
	var mate_count: int = 0
	var black_to_move_mates: int = 0
	var seen_ids: Dictionary = {}

	var invalid_cat: int = 0
	var missing_lang: int = 0
	var bad_mc: int = 0
	var bad_num: int = 0
	var bad_mate: int = 0

	for q_id: String in all_ids:
		seen_ids[q_id] = true
		var q: Dictionary = bank.get_question_raw(q_id)
		var cat: String = str(q.get("category", ""))
		if not (cat in QuestionBank.VALID_CATEGORIES):
			invalid_cat += 1

		var prompt_map: Dictionary = q.get("prompt", {})
		for loc: String in QuestionBank.SUPPORTED_LOCALES:
			if str(prompt_map.get(loc, "")).strip_edges().is_empty():
				missing_lang += 1

		var q_type: String = str(q.get("type", ""))
		if q_type == "multiple_choice":
			mc_count += 1
			var opts: Dictionary = q.get("options", {})
			var c_idx: int = int(q.get("correct_index", -1))
			if c_idx < 0 or c_idx >= 4:
				bad_mc += 1
			for loc: String in QuestionBank.SUPPORTED_LOCALES:
				var arr: Variant = opts.get(loc, [])
				if typeof(arr) != TYPE_ARRAY or (arr as Array).size() != 4:
					bad_mc += 1
				else:
					for opt_v: Variant in (arr as Array):
						if str(opt_v).strip_edges().is_empty():
							bad_mc += 1
		elif q_type == "numeric_estimation":
			num_count += 1
			var val_v: Variant = q.get("correct_value", null)
			var tol: float = float(q.get("tolerance", 0.0))
			if (typeof(val_v) != TYPE_INT and typeof(val_v) != TYPE_FLOAT) or tol <= 0.0:
				bad_num += 1
			var unit_map: Dictionary = q.get("unit", {})
			for loc: String in QuestionBank.SUPPORTED_LOCALES:
				if str(unit_map.get(loc, "")).strip_edges().is_empty():
					bad_num += 1
		elif q_type == "mate_in_1":
			mate_count += 1
			var fen: String = str(q.get("fen", ""))
			var sol: String = str(q.get("solution_uci", "")).strip_edges().to_lower()
			var parsed: Dictionary = MiniChessBoard.parse_fen(fen)
			var pieces: Dictionary = parsed.get("pieces", {})
			var side: String = str(parsed.get("side_to_move", ""))
			if side == "b":
				black_to_move_mates += 1

			var has_w_king: bool = false
			var has_b_king: bool = false
			for p_var: Variant in pieces.values():
				var p: Dictionary = p_var as Dictionary
				if int(p.get("kind", -1)) == ChessPieceIcons.PieceKind.KING:
					if bool(p.get("is_white", true)):
						has_w_king = true
					else:
						has_b_king = true

			var from_sq: Vector2i = MiniChessBoard.algebraic_to_coord(sol.substr(0, 2)) if sol.length() == 4 else Vector2i(-1, -1)
			var to_sq: Vector2i = MiniChessBoard.algebraic_to_coord(sol.substr(2, 2)) if sol.length() == 4 else Vector2i(-1, -1)
			var moving_ok: bool = false
			if pieces.has(from_sq):
				var fp: Dictionary = pieces[from_sq] as Dictionary
				var fp_white: bool = bool(fp.get("is_white", true))
				moving_ok = (fp_white and side == "w") or (not fp_white and side == "b")

			var legal_targets: Array[Vector2i] = MiniChessBoard.compute_basic_targets(pieces, from_sq)
			if not has_w_king or not has_b_king or not moving_ok or not (to_sq in legal_targets):
				bad_mate += 1

	_assert_true(seen_ids.size() == all_ids.size(), "All question IDs are unique")
	_assert_true(mc_count >= 60, "Pool has >= 60 multiple-choice questions (got %d)" % mc_count)
	_assert_true(num_count >= 28, "Pool has >= 28 numeric estimation questions (got %d)" % num_count)
	_assert_true(mate_count >= 20, "Pool has >= 20 Mate-in-1 puzzles (got %d)" % mate_count)
	_assert_true(black_to_move_mates >= 2, "Mate-in-1 pool includes >= 2 Black-to-move puzzles (got %d)" % black_to_move_mates)
	_assert_true(invalid_cat == 0, "All questions use canonical categories (invalid=%d)" % invalid_cat)
	_assert_true(missing_lang == 0, "All questions have non-empty tr/en/ru prompts (missing=%d)" % missing_lang)
	_assert_true(bad_mc == 0, "All multiple-choice questions have 4 tr/en/ru options & valid index (bad=%d)" % bad_mc)
	_assert_true(bad_num == 0, "All numeric questions have valid values, tolerances, and units (bad=%d)" % bad_num)
	_assert_true(bad_mate == 0, "All Mate-in-1 puzzles have valid FENs & legal solution_uci (bad=%d)" % bad_mate)


func _test_no_repeat_shuffled_decks() -> void:
	var bank := QuestionBank.new()
	bank.load_from_file()
	bank.reset_decks(true, 12345)

	var white_n: int = bank.get_white_deck_size()
	var white_seen: Dictionary = {}
	for _i: int in range(white_n):
		var q: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "tr", false)
		white_seen[str(q.get("id", ""))] = true
	_assert_true(white_seen.size() == white_n, "White deck draws all %d unique questions before repeating" % white_n)

	bank.reset_match_used_questions()
	var black_n: int = bank.get_black_deck_size()
	var black_seen: Dictionary = {}
	for _i: int in range(black_n):
		var q: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.BLACK, GameTypes.TileType.BLACK, "ru", false)
		black_seen[str(q.get("id", ""))] = true
	_assert_true(black_seen.size() == black_n, "Black deck draws all %d unique questions before repeating" % black_n)

	_assert_true(
		QuestionBank.get_category_localization_key("chess") == "CAT_CHESS"
		and QuestionBank.get_category_localization_key("science") == "CAT_SCIENCE"
		and QuestionBank.get_category_localization_key("unknown") == "CAT_GENERAL",
		"Category localization key mapping works for valid categories and fallback"
	)


func _test_match_stats_mvp_and_serialization() -> void:
	var stats := MatchStats.new()
	stats.apply_roster_metadata({
		"alpha_0": {"name": "Alice", "role": GameTypes.PieceRole.QUEEN, "is_bot": false},
		"bravo_0": {"name": "Bob", "role": GameTypes.PieceRole.KNIGHT, "is_bot": false},
	})

	# alpha_0: 2 captures (40) + 2/3 correct (30) + 3 dmg (75) = 145 MVP
	stats.record_tile_capture("alpha_0")
	stats.record_tile_capture("alpha_0")
	stats.record_question_result("alpha_0", true)
	stats.record_question_result("alpha_0", true)
	stats.record_question_result("alpha_0", false)
	stats.record_damage("alpha_0", 3)

	# bravo_0: 1 capture (20) + 1/1 correct (15) + 1 duel (10) = 45 MVP
	stats.record_tile_capture("bravo_0")
	stats.record_question_result("bravo_0", true)
	stats.record_duel_win("bravo_0")

	var a0: Dictionary = stats.get_seat_stats("alpha_0")
	_assert_true(
		int(a0.get("mvp_score", 0)) == 145
		and int(a0.get("accuracy_pct", 0)) == 67
		and stats.get_mvp_piece_id() == "alpha_0",
		"MatchStats computes MVP score (145), accuracy (67%), and selects alpha_0 as MVP"
	)

	var roundtrip: MatchStats = MatchStats.create_from_dict(stats.to_dict())
	var rt_a0: Dictionary = roundtrip.get_seat_stats("alpha_0")
	_assert_true(
		roundtrip.get_mvp_piece_id() == "alpha_0"
		and str(rt_a0.get("display_name", "")) == "Alice"
		and int(rt_a0.get("king_fort_damage", 0)) == 3
		and int(rt_a0.get("mvp_score", 0)) == 145,
		"MatchStats to_dict/create_from_dict round-trips all fields accurately"
	)


func _test_match_manager_live_stats_tracking() -> void:
	var manager := MatchManager.new()
	var alpha_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	var bravo_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.QUEEN]
	manager.start_match(alpha_roles, bravo_roles, "en")

	var t22 = manager.get_board().get_tile(Vector2i(2, 2))
	if t22 != null:
		t22.base_color_type = GameTypes.TileType.WHITE
		t22.tile_type = GameTypes.TileType.WHITE
		t22.category = "history"
	manager.submit_move("alpha_0", Vector2i(2, 2))
	var assigned: Dictionary = manager.advance_to_question_phase()
	var q_a: Dictionary = assigned.get("alpha_0", {})
	var raw_q: Dictionary = manager.get_question_bank().get_question_raw(str(q_a.get("id", "")))
	manager.submit_answer("alpha_0", raw_q.get("correct_index", 0), 800)
	manager.resolve_current_turn()

	var a0_stats: Dictionary = manager.get_match_stats().get_seat_stats("alpha_0")
	_assert_true(
		int(a0_stats.get("tiles_captured", 0)) == 1
		and int(a0_stats.get("questions_correct", 0)) == 1
		and int(a0_stats.get("questions_answered", 0)) == 1
		and int(a0_stats.get("mvp_score", 0)) > 0,
		"MatchManager automatically updates MatchStats after turn resolution"
	)


func _test_mini_chess_board_side_to_move_and_targets() -> void:
	var mini := MiniChessBoard.new()
	# mate_19: Black to move ("b") with Black Rook at d8 -> d1
	mini.set_fen("3r2k1/5ppp/8/8/8/8/5PPP/6K1 b - - 0 1")
	_assert_true(mini.get_side_to_move() == "b", "MiniChessBoard detects Black-to-move ('b') from FEN")

	# Clicking White King on g1 must be ignored because it's Black's turn
	var g1: Vector2i = MiniChessBoard.algebraic_to_coord("g1")
	mini.select_coord(g1)
	_assert_true(mini.get_valid_targets().is_empty() and mini.get_selected_uci().is_empty(), "MiniChessBoard rejects selecting White piece on Black's turn")

	# Clicking Black Rook on d8 populates legal targets including d1
	var d8: Vector2i = MiniChessBoard.algebraic_to_coord("d8")
	var d1: Vector2i = MiniChessBoard.algebraic_to_coord("d1")
	var h1: Vector2i = MiniChessBoard.algebraic_to_coord("h1")
	mini.select_coord(d8)
	var targets: Array[Vector2i] = mini.get_valid_targets()
	_assert_true(d1 in targets and not (h1 in targets), "Black Rook on d8 highlights d1 as legal target and excludes illegal h1")

	# Clicking illegal target h1 must be rejected
	var bad_uci: String = mini.select_coord(h1)
	_assert_true(bad_uci.is_empty() and mini.get_selected_uci().is_empty(), "MiniChessBoard rejects illegal destination h1 for Rook on d8")

	# Clicking legal target d1 completes 'd8d1'
	var ok_uci: String = mini.select_coord(d1)
	_assert_true(ok_uci == "d8d1" and mini.get_selected_uci() == "d8d1", "MiniChessBoard accepts legal destination d1 and emits 'd8d1'")

	mini.free()
