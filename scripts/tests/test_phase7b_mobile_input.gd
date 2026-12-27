extends SceneTree
## Headless unit tests for Phase 7B:
## - QuestionModal on-screen numeric numpad input, locking, and visibility rules
## - OnlineLobbyView Web edit prompt buttons & export_presets.cfg virtual keyboard
## - Web-safe glyph checks across data/localization.csv, scripts/ui/, and scripts/core/
## Run: godot --headless --path . --script res://scripts/tests/test_phase7b_mobile_input.gd

const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 7B Mobile Input & Web Glyph Tests ===")
	_test_numeric_numpad_input_and_submit()
	_test_web_mobile_keyboard_and_lobby_prompt()
	_test_no_tofu_glyphs_in_ui_and_localization()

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


func _test_numeric_numpad_input_and_submit() -> void:
	var modal := QuestionModal.new()
	root.add_child(modal)

	var num_payload: Dictionary = {
		"id": "num_test",
		"type": "numeric_estimation",
		"category": "history",
		"prompt": "Test numeric prompt",
		"unit": "year",
	}
	modal.open_question(num_payload, false, false)

	_assert_true(modal.is_numpad_visible(), "Numeric question shows on-screen numpad")
	_assert_true(
		modal.get_numpad_button("1") != null
		and modal.get_numpad_button("<-") != null
		and modal.get_numpad_button("C") != null
		and modal.get_numpad_button("-") != null
		and modal.get_numpad_button(".") != null,
		"Numpad exposes digit, minus, dot, backspace (<-), and clear (C) buttons"
	)
	_assert_true(
		not modal.get_numpad_button("1").disabled and not modal.get_numpad_button("C").disabled,
		"Numpad buttons are enabled while numeric question is active"
	)

	modal.press_numpad_key("1")
	modal.press_numpad_key("9")
	modal.press_numpad_key("6")
	modal.press_numpad_key("1")
	_assert_true(
		modal.get_answer_input_text() == "1961",
		"Pressing 1,9,6,1 updates input text to '1961' (got '%s')" % modal.get_answer_input_text()
	)

	modal.press_numpad_key("<-")
	_assert_true(
		modal.get_answer_input_text() == "196",
		"Pressing <- removes last character ('196')"
	)

	modal.press_numpad_key("C")
	_assert_true(
		modal.get_answer_input_text().is_empty(),
		"Pressing C clears numeric input text"
	)

	modal.press_numpad_key("-")
	modal.press_numpad_key("-")
	modal.press_numpad_key("4")
	modal.press_numpad_key("2")
	modal.press_numpad_key("-")
	modal.press_numpad_key(".")
	modal.press_numpad_key(".")
	modal.press_numpad_key("5")
	_assert_true(
		modal.get_answer_input_text() == "-42.5",
		"Numpad enforces single leading '-' and single '.' ('-42.5', got '%s')" % modal.get_answer_input_text()
	)

	var submitted_holder: Array = []
	modal.answer_submitted.connect(func(ans: Variant, _ms: int) -> void:
		submitted_holder.append(ans)
	)
	modal.submit_current_answer()
	_assert_true(
		submitted_holder.size() == 1 and is_equal_approx(float(submitted_holder[0]), -42.5),
		"Submitting numpad input emits -42.5 float"
	)
	_assert_true(
		modal.get_numpad_button("1").disabled and modal.get_numpad_button("C").disabled,
		"Numpad buttons lock after answer submission"
	)

	# Re-open and test timeout locking
	modal.open_question(num_payload, false, false)
	modal.update_timer(0.0, 15.0)
	_assert_true(
		modal.get_numpad_button("9").disabled and modal.get_numpad_button("<-").disabled,
		"Numpad buttons lock when timer reaches 0"
	)
	modal.press_numpad_key("9")
	_assert_true(
		modal.get_answer_input_text().is_empty(),
		"Locked numpad ignores key presses after timeout"
	)

	# Hidden for multiple_choice and mate_in_1
	modal.open_question({
		"id": "mc_test",
		"type": "multiple_choice",
		"prompt": "MC prompt",
		"options": ["A", "B", "C", "D"],
	}, false, false)
	_assert_true(not modal.is_numpad_visible(), "Numpad is hidden for multiple_choice questions")

	modal.open_question({
		"id": "mate_test",
		"type": "mate_in_1",
		"prompt": "Mate prompt",
		"fen": "6k1/5ppp/8/8/8/8/5QPP/6K1 w - - 0 1",
	}, false, false)
	_assert_true(not modal.is_numpad_visible(), "Numpad is hidden for mate_in_1 questions")

	root.remove_child(modal)
	modal.free()


func _test_web_mobile_keyboard_and_lobby_prompt() -> void:
	var exp_cfg := ConfigFile.new()
	var exp_err: Error = exp_cfg.load("res://export_presets.cfg")
	_assert_true(exp_err == OK, "export_presets.cfg loads cleanly")
	_assert_true(
		bool(exp_cfg.get_value("preset.0.options", "html/experimental_virtual_keyboard", false)) == true,
		"export_presets.cfg enables html/experimental_virtual_keyboard=true for Web"
	)

	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)

	lobby.set_web_mode_for_test(false)
	_assert_true(
		not lobby._name_edit_button.visible
		and not lobby._ws_url_edit_button.visible
		and not lobby._room_code_edit_button.visible,
		"OnlineLobbyView hides Web edit buttons on Desktop"
	)

	lobby.set_web_mode_for_test(true, "https:", "play.example.org")
	_assert_true(
		not lobby._name_edit_button.visible
		and not lobby._ws_url_edit_button.visible
		and not lobby._room_code_edit_button.visible,
		"OnlineLobbyView keeps legacy mobile Edit buttons hidden in Web-first v1.9 desktop lobby"
	)

	var applied_name: bool = lobby._apply_web_prompt_result(lobby._name_input, "  Baris  ", false)
	var applied_url: bool = lobby._apply_web_prompt_result(lobby._ws_url_input, " wss://srv.example.com ", false)
	var applied_code: bool = lobby._apply_web_prompt_result(lobby._room_code_input, "ab34", true)
	var cancelled_code: bool = lobby._apply_web_prompt_result(lobby._room_code_input, null, true)
	_assert_true(
		applied_name and lobby._name_input.text == "Baris"
		and applied_url and lobby._ws_url_input.text == "wss://srv.example.com"
		and applied_code and lobby._room_code_input.text == "AB34"
		and not cancelled_code and lobby._room_code_input.text == "AB34",
		"OnlineLobbyView prompt result helper trims, normalizes room code, and ignores null cancel"
	)

	root.remove_child(lobby)
	lobby.free()


func _test_no_tofu_glyphs_in_ui_and_localization() -> void:
	var forbidden: Array[String] = ["→", "←", "↑", "↓", "★", "☆", "⌫", "🏆"]

	var csv_text: String = FileAccess.get_file_as_string("res://data/localization.csv")
	_assert_true(not csv_text.is_empty(), "data/localization.csv loads cleanly")
	_assert_true(
		not _contains_forbidden_or_emoji(csv_text, forbidden),
		"data/localization.csv contains no arrow/star/emoji tofu glyphs"
	)

	for dir_path: String in ["res://scripts/ui", "res://scripts/core"]:
		var dir := DirAccess.open(dir_path)
		_assert_true(dir != null, "Directory %s opens cleanly" % dir_path)
		if dir != null:
			var files: PackedStringArray = dir.get_files()
			var all_clean: bool = true
			for fn: String in files:
				if not fn.ends_with(".gd"):
					continue
				var src: String = FileAccess.get_file_as_string("%s/%s" % [dir_path, fn])
				if _contains_forbidden_or_emoji(src, forbidden):
					all_clean = false
					printerr("[FAIL] Tofu/emoji glyph found in %s/%s" % [dir_path, fn])
			_assert_true(all_clean, "All .gd files in %s are free of arrow/star/emoji tofu glyphs" % dir_path)

	var prev_locale: String = TranslationServer.get_locale()
	var res_keys: Array[String] = [
		"RES_SUMMARY_CAPTURE",
		"RES_SUMMARY_DAMAGE",
		"RES_SUMMARY_KING_HIT",
		"RES_SUMMARY_FAIL",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		for key: String in res_keys:
			var val: String = TranslationServer.translate(key)
			_assert_true(
				val.find("->") != -1 and val.find("→") == -1,
				"%s (%s) uses ASCII '->' instead of '→' (got '%s')" % [key, loc, val]
			)
	TranslationServer.set_locale(prev_locale)


func _contains_forbidden_or_emoji(text: String, forbidden: Array[String]) -> bool:
	for glyph: String in forbidden:
		if text.find(glyph) != -1:
			return true
	for i: int in range(text.length()):
		if text.unicode_at(i) >= 0x1F300:
			return true
	return false
