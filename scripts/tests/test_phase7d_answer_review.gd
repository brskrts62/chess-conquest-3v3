extends SceneTree
## Headless unit tests for Phase 7D:
## - MatchStats per-seat answer history recording (turn + final question) and to_dict/from_dict
## - MatchManager live answer history recording
## - QuestionModal numeric estimation trailing-dot & invalid format sanitization
## - TR/EN/RU REVIEW_* localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase7d_answer_review.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 7D Answer Review & Numeric Input Tests ===")
	_test_match_stats_answer_history_and_serialization()
	_test_match_manager_records_answer_history()
	_test_numeric_input_sanitization_and_modal_submit()
	_test_review_localization_keys()
	_test_online_client_answer_review_and_reset()
	_test_numeric_review_exact_value_display()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)
	return true


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_match_stats_answer_history_and_serialization() -> void:
	var bank := QuestionBank.new()
	_assert_true(bank.load_from_file() == OK, "QuestionBank loads for Phase 7D tests")

	var mc_id: String = ""
	var num_id: String = ""
	var mate_id: String = ""
	for q_id: String in bank.get_all_question_ids():
		var q: Dictionary = bank.get_question_raw(q_id)
		var q_type: String = str(q.get("type", ""))
		if q_type == "multiple_choice" and mc_id.is_empty():
			mc_id = q_id
		elif q_type == "numeric_estimation" and num_id.is_empty():
			num_id = q_id
		elif q_type == "mate_in_1" and mate_id.is_empty():
			mate_id = q_id
		if not mc_id.is_empty() and not num_id.is_empty() and not mate_id.is_empty():
			break

	var mc_raw: Dictionary = bank.get_question_raw(mc_id)
	var num_raw: Dictionary = bank.get_question_raw(num_id)
	var mate_raw: Dictionary = bank.get_question_raw(mate_id)

	var mc_correct: int = int(mc_raw.get("correct_index", 0))
	var mc_wrong: int = (mc_correct + 1) % 4
	var num_correct: float = float(num_raw.get("correct_value", 0.0))
	var num_tol: float = float(num_raw.get("tolerance", 1.0))
	var mate_correct: String = str(mate_raw.get("solution_uci", ""))

	var board := BoardState.new()
	board.setup_default_board()
	board.current_turn = 4

	var stats := MatchStats.new()
	stats.reset(board)

	var summary := {
		"resolved_turn": 3,
		"events": [],
	}
	var assignments := {
		"alpha_0": mc_id,
		"alpha_1": num_id,
		"bravo_0": mate_id,
	}
	var submissions := {
		"alpha_0": {"answer": mc_correct, "response_time_ms": 900},
		"alpha_1": {"answer": num_correct + num_tol + 100.0, "response_time_ms": 1100},
		# bravo_0 omitted -> timeout / no answer
	}
	stats.record_turn_summary(summary, board, bank, assignments, submissions)

	# Record a final question on turn 4
	var final_submissions := {
		"alpha_0": {"answer": mate_correct, "response_time_ms": 1200},
	}
	stats.record_final_question_answers(board, bank, mate_id, final_submissions)

	var a0_hist: Array = stats.get_seat_answer_history("alpha_0")
	var a1_hist: Array = stats.get_seat_answer_history("alpha_1")
	var b0_hist: Array = stats.get_seat_answer_history("bravo_0")

	_assert_true(
		a0_hist.size() == 2
		and int(a0_hist[0]["turn"]) == 3
		and str(a0_hist[0]["question_id"]) == mc_id
		and str(a0_hist[0]["question_type"]) == "multiple_choice"
		and int(a0_hist[0]["player_answer"]) == mc_correct
		and int(a0_hist[0]["correct_answer"]) == mc_correct
		and bool(a0_hist[0]["is_correct"]) == true
		and bool(a0_hist[0]["is_final"]) == false,
		"MatchStats records turn answer history accurately for alpha_0"
	)
	_assert_true(
		bool(a0_hist[1]["is_final"]) == true
		and int(a0_hist[1]["turn"]) == 4
		and str(a0_hist[1]["question_id"]) == mate_id
		and str(a0_hist[1]["question_type"]) == "mate_in_1"
		and str(a0_hist[1]["player_answer"]) == mate_correct
		and str(a0_hist[1]["correct_answer"]) == mate_correct
		and bool(a0_hist[1]["is_correct"]) == true,
		"MatchStats records final question answer history with is_final=true"
	)
	_assert_true(
		a1_hist.size() == 2
		and bool(a1_hist[0]["is_correct"]) == false
		and is_equal_approx(float(a1_hist[0]["correct_answer"]), num_correct)
		and bool(a1_hist[1]["is_final"]) == true,
		"MatchStats records wrong numeric answer and correct_answer value"
	)
	_assert_true(
		b0_hist.size() == 2
		and b0_hist[0]["player_answer"] == null
		and bool(b0_hist[0]["is_correct"]) == false
		and str(b0_hist[0]["correct_answer"]) == mate_correct,
		"MatchStats records timed-out answer with player_answer=null and solution_uci"
	)

	var roundtrip: MatchStats = MatchStats.create_from_dict(stats.to_dict())
	var rt_a0: Array = roundtrip.get_seat_answer_history("alpha_0")
	var rt_b0: Array = roundtrip.get_seat_answer_history("bravo_0")
	_assert_true(
		rt_a0.size() == 2
		and str(rt_a0[0]["question_id"]) == mc_id
		and int(rt_a0[0]["player_answer"]) == mc_correct
		and bool(rt_a0[1]["is_final"]) == true
		and rt_b0.size() == 2
		and rt_b0[0]["player_answer"] == null
		and str(rt_b0[0]["correct_answer"]) == mate_correct,
		"MatchStats to_dict/create_from_dict round-trips answer_history cleanly"
	)


func _test_match_manager_records_answer_history() -> void:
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
	var q_a0: Dictionary = assigned.get("alpha_0", {})
	var raw_q: Dictionary = manager.get_question_bank().get_question_raw(str(q_a0.get("id", "")))
	manager.submit_answer("alpha_0", raw_q.get("correct_index", 0), 750)
	manager.resolve_current_turn()

	var a0_hist: Array = manager.get_match_stats().get_seat_answer_history("alpha_0")
	var b0_hist: Array = manager.get_match_stats().get_seat_answer_history("bravo_0")
	_assert_true(
		a0_hist.size() == 1
		and int(a0_hist[0]["turn"]) == 1
		and bool(a0_hist[0]["is_correct"]) == true
		and bool(a0_hist[0]["is_final"]) == false
		and b0_hist.size() == 1
		and b0_hist[0]["player_answer"] == null
		and bool(b0_hist[0]["is_correct"]) == false,
		"MatchManager records answer_history for both answered and unanswered seats"
	)


func _test_numeric_input_sanitization_and_modal_submit() -> void:
	_assert_true(QuestionModal.sanitize_numeric_input("533.") == "533", "sanitize_numeric_input('533.') -> '533'")
	_assert_true(QuestionModal.sanitize_numeric_input("-42.") == "-42", "sanitize_numeric_input('-42.') -> '-42'")
	_assert_true(QuestionModal.sanitize_numeric_input("533,") == "533", "sanitize_numeric_input('533,') -> '533'")
	_assert_true(QuestionModal.sanitize_numeric_input("5,5") == "5.5", "sanitize_numeric_input('5,5') -> '5.5'")
	_assert_true(QuestionModal.sanitize_numeric_input("-0,25") == "-0.25", "sanitize_numeric_input('-0,25') -> '-0.25'")
	_assert_true(QuestionModal.sanitize_numeric_input(".5") == "0.5", "sanitize_numeric_input('.5') -> '0.5'")
	_assert_true(QuestionModal.sanitize_numeric_input("-.5") == "-0.5", "sanitize_numeric_input('-.5') -> '-0.5'")
	_assert_true(QuestionModal.sanitize_numeric_input(".") == "", "sanitize_numeric_input('.') rejects lone dot")
	_assert_true(QuestionModal.sanitize_numeric_input("-.") == "", "sanitize_numeric_input('-.') rejects '-.'")
	_assert_true(QuestionModal.sanitize_numeric_input("533..") == "", "sanitize_numeric_input('533..') rejects double dot")
	_assert_true(QuestionModal.sanitize_numeric_input("abc") == "", "sanitize_numeric_input('abc') rejects non-numeric")

	var modal := QuestionModal.new()
	root.add_child(modal)

	var num_payload := {
		"id": "num_dot_test",
		"type": "numeric_estimation",
		"category": "science",
		"prompt": "Dot test",
		"unit": "m",
	}
	modal.open_question(num_payload, false, false)

	var submitted_holder: Array = []
	modal.answer_submitted.connect(func(ans: Variant, _ms: int) -> void:
		submitted_holder.append(ans)
	)

	# Typing '.' only should be rejected
	modal._answer_input.text = "."
	modal.submit_current_answer()
	_assert_true(submitted_holder.is_empty(), "QuestionModal refuses to submit lone '.'")

	# Typing '533.' via numpad should sanitize and emit 533.0
	modal._answer_input.text = ""
	modal.press_numpad_key("5")
	modal.press_numpad_key("3")
	modal.press_numpad_key("3")
	modal.press_numpad_key(".")
	modal.submit_current_answer()
	_assert_true(
		submitted_holder.size() == 1
		and is_equal_approx(float(submitted_holder[0]), 533.0)
		and modal.get_answer_input_text() == "533",
		"QuestionModal sanitizes '533.' to '533' and emits 533.0 float"
	)

	# Typing '5,5' should convert comma to dot and emit 5.5
	submitted_holder.clear()
	modal.open_question(num_payload, false, false)
	modal._answer_input.text = "5,5"
	modal.submit_current_answer()
	_assert_true(
		submitted_holder.size() == 1
		and is_equal_approx(float(submitted_holder[0]), 5.5)
		and modal.get_answer_input_text() == "5.5",
		"QuestionModal sanitizes '5,5' to '5.5' and emits 5.5 float"
	)

	root.remove_child(modal)
	modal.free()


func _test_review_localization_keys() -> void:
	var keys: Array[String] = [
		"REVIEW_TAB_STATS",
		"REVIEW_TAB_ANSWERS",
		"REVIEW_FILTER_WRONG_ONLY",
		"REVIEW_YOUR_ANSWER",
		"REVIEW_CORRECT_ANSWER",
		"REVIEW_NO_ANSWER",
		"REVIEW_STATUS_CORRECT",
		"REVIEW_STATUS_WRONG",
		"REVIEW_STATUS_TIMEOUT",
		"REVIEW_FINAL_TAG",
		"REVIEW_EMPTY",
		"REVIEW_NO_WRONG",
	]
	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var val: String = TranslationServer.translate(k)
			if val.is_empty() or val == k:
				all_ok = false
				printerr("[FAIL] Missing translation for %s in %s" % [k, loc])
		_assert_true(all_ok, "All 12 REVIEW_* keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)


func _collect_label_texts(node: Node) -> String:
	var acc: String = ""
	if node is Label:
		acc += (node as Label).text + "\n"
	for child: Node in node.get_children():
		acc += _collect_label_texts(child)
	return acc


func _test_online_client_answer_review_and_reset() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var bank := QuestionBank.new()
	bank.load_from_file()

	var mc_id: String = ""
	for q_id: String in bank.get_all_question_ids():
		var q: Dictionary = bank.get_question_raw(q_id)
		if str(q.get("type", "")) == "multiple_choice":
			mc_id = q_id
			break

	var q_en: Dictionary = bank.get_localized_question(mc_id, "en")
	var q_tr: Dictionary = bank.get_localized_question(mc_id, "tr")
	var q_raw: Dictionary = bank.get_question_raw(mc_id)
	var correct_idx: int = int(q_raw.get("correct_index", 0))
	var wrong_idx: int = (correct_idx + 1) % 4

	var stats := MatchStats.new()
	stats.record_answer_entry("bravo_1", 2, mc_id, "multiple_choice", wrong_idx, correct_idx, false, false)
	var stats_dict: Dictionary = stats.to_dict()

	var scene := MainScene.new()
	root.add_child(scene)

	# Simulate remote online client where _match_manager.start_match() was never called.
	scene._is_online_match = true
	scene._local_piece_id = "bravo_1"
	scene._local_team = GameTypes.Team.BRAVO
	scene._online_bridge._final_stats_dict = stats_dict

	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", "en", false)
	else:
		TranslationServer.set_locale("en")
	scene._on_online_match_ended(GameTypes.Team.BRAVO, "king_captured_final_question", 7)

	_assert_true(
		scene._match_over_active_tab == 0
		and scene._stats_panel.visible
		and not scene._answers_panel.visible,
		"Online match-over defaults to Stats tab (tab 0)"
	)

	scene._select_match_over_tab(1)
	var en_texts: String = _collect_label_texts(scene._answers_list)
	_assert_true(
		scene._answers_panel.visible
		and en_texts.find(str(q_en.get("prompt", ""))) != -1
		and en_texts.find(str((q_en.get("options", []) as Array)[correct_idx])) != -1,
		"Remote online client renders localized EN question and options without local start_match()"
	)

	scene._wrong_only_toggle.button_pressed = true
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", "tr", false)
	else:
		TranslationServer.set_locale("tr")
		scene._on_locale_changed("tr")
	var tr_texts: String = _collect_label_texts(scene._answers_list)
	_assert_true(
		scene._winner_label.text == TranslationServer.translate("GAME_WIN_BRAVO")
		and tr_texts.find(str(q_tr.get("prompt", ""))) != -1,
		"Locale switch on online match-over preserves Bravo winner title and updates answer review to TR"
	)

	# Simulate Play Again / new match start
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	_assert_true(
		scene._match_over_active_tab == 0
		and not scene._review_wrong_only
		and not scene._wrong_only_toggle.button_pressed,
		"Starting new match resets match-over tab to Stats and disables wrong-only filter"
	)

	TranslationServer.set_locale(prev_locale)
	root.remove_child(scene)
	scene.free()


func _test_numeric_review_exact_value_display() -> void:
	var bank := QuestionBank.new()
	bank.load_from_file()

	var num_id: String = ""
	var q_raw: Dictionary = {}
	for q_id: String in bank.get_all_question_ids():
		var q: Dictionary = bank.get_question_raw(q_id)
		if str(q.get("type", "")) == "numeric_estimation" and float(q.get("tolerance", 0.0)) > 0.0:
			num_id = q_id
			q_raw = q
			break

	_assert_true(not num_id.is_empty(), "Found numeric_estimation question with positive tolerance")
	if num_id.is_empty():
		return

	var correct_val: float = float(q_raw.get("correct_value", 0.0))
	var tol: float = float(q_raw.get("tolerance", 1.0))
	var tolerated_guess: float = correct_val + (1.0 if tol >= 1.0 else tol * 0.5)

	var stats := MatchStats.new()
	stats.record_answer_entry("alpha_0", 1, num_id, "numeric_estimation", tolerated_guess, correct_val, true, false)
	stats.record_answer_entry("alpha_0", 2, num_id, "numeric_estimation", correct_val, correct_val, true, false)

	var scene := MainScene.new()
	root.add_child(scene)
	scene._is_online_match = true
	scene._local_piece_id = "alpha_0"
	scene._local_team = GameTypes.Team.ALPHA
	scene._online_bridge._final_stats_dict = stats.to_dict()

	scene._on_online_match_ended(GameTypes.Team.ALPHA, "king_captured", 2)
	scene._select_match_over_tab(1)

	_assert_true(
		scene._answers_list.get_child_count() == 2,
		"Numeric review renders 2 answer cards"
	)

	if scene._answers_list.get_child_count() == 2:
		var loc: String = scene._get_active_locale()
		var localized_q: Dictionary = bank.get_localized_question(num_id, loc)
		var expected_correct_label: String = TranslationServer.translate("REVIEW_CORRECT_ANSWER") % scene._format_review_answer(correct_val, "numeric_estimation", localized_q)
		var status_correct: String = TranslationServer.translate("REVIEW_STATUS_CORRECT")

		var tolerated_card_text: String = _collect_label_texts(scene._answers_list.get_child(0))
		var exact_card_text: String = _collect_label_texts(scene._answers_list.get_child(1))

		_assert_true(
			tolerated_card_text.find(status_correct) != -1
			and tolerated_card_text.find(expected_correct_label) != -1,
			"Tolerated-correct numeric review card shows both Correct status and exact correct value"
		)
		_assert_true(
			exact_card_text.find(status_correct) != -1
			and exact_card_text.find(expected_correct_label) == -1,
			"Exact-match numeric review card shows Correct status without duplicate correct value"
		)

	root.remove_child(scene)
	scene.free()
