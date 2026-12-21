class_name QuestionModal
extends Control
## Pure GDScript modal dialog for White (multiple-choice) and Black (numeric/mate-in-1)
## questions, including 3v3 Joint Final Question header and Bishop 2-option elimination.

signal answer_submitted(answer: Variant, response_time_ms: int)
signal bishop_support_requested

const GameTypes = preload("res://scripts/core/game_types.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MiniChessBoard = preload("res://scripts/ui/mini_chess_board.gd")

var _question_bank: QuestionBank = null
var _current_payload: Dictionary = {}
var _is_final: bool = false
var _answered: bool = false
var _time_expired: bool = false
var _opened_msec: int = 0
var _can_bishop_support: bool = false
var _auction_summary: Dictionary = {}

var _card_panel: PanelContainer
var _title_label: Label
var _lang_button: Button
var _category_badge_panel: PanelContainer
var _category_badge_label: Label
var _difficulty_badge_panel: PanelContainer
var _difficulty_badge_label: Label
var _auction_banner_panel: PanelContainer
var _auction_banner_label: Label
var _timer_label: Label
var _timer_bar: ProgressBar
var _bishop_row: HBoxContainer
var _bishop_button: Button
var _bishop_active_label: Label
var _prompt_label: Label

var _mc_container: VBoxContainer
var _mc_buttons: Array[Button] = []

var _input_container: VBoxContainer
var _mate_side_label: Label
var _mini_board: MiniChessBoard
var _fen_raw_label: Label
var _unit_label: Label
var _answer_input: LineEdit
var _submit_button: Button
var _numpad_container: VBoxContainer
var _numpad_buttons: Dictionary = {}
var _sent_label: Label
var _syncing_uci: bool = false


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	resized.connect(_update_card_width)
	_update_card_width()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))


func set_question_bank(bank: QuestionBank) -> void:
	_question_bank = bank


func _ensure_question_bank() -> void:
	if _question_bank == null:
		_question_bank = QuestionBank.new()
		_question_bank.load_from_file()


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		var loc: String = str(locale_mgr.call("get_locale"))
		if not loc.is_empty():
			return loc
	var ts_loc: String = TranslationServer.get_locale()
	return ts_loc if not ts_loc.is_empty() else "tr"


func _localize_payload_for_locale(payload: Dictionary, target_locale: String) -> Dictionary:
	var localized: Dictionary = payload.duplicate(true)
	var q_id: String = str(localized.get("id", ""))
	if q_id.is_empty() or target_locale.is_empty():
		return localized
	_ensure_question_bank()
	var refreshed: Dictionary = _question_bank.get_localized_question(q_id, target_locale)
	if refreshed.is_empty():
		return localized
	if localized.has("eliminated_indices"):
		refreshed["eliminated_indices"] = (localized["eliminated_indices"] as Array).duplicate()
	if localized.has("remaining_indices"):
		refreshed["remaining_indices"] = (localized["remaining_indices"] as Array).duplicate()
	if localized.has("auction_summary") and typeof(localized["auction_summary"]) == TYPE_DICTIONARY:
		refreshed["auction_summary"] = (localized["auction_summary"] as Dictionary).duplicate(true)
	return refreshed


func open_question(
	payload: Dictionary,
	is_final: bool = false,
	can_bishop_support: bool = false,
	auction_summary: Dictionary = {}
) -> void:
	var active_loc: String = _get_active_locale()
	_current_payload = _localize_payload_for_locale(payload, active_loc) if not active_loc.is_empty() else payload.duplicate(true)
	_is_final = is_final
	_answered = false
	_time_expired = false
	_opened_msec = Time.get_ticks_msec()
	_can_bishop_support = can_bishop_support
	_auction_summary = auction_summary.duplicate(true)
	if _auction_summary.is_empty() and payload.has("auction_summary") and typeof(payload["auction_summary"]) == TYPE_DICTIONARY:
		_auction_summary = (payload["auction_summary"] as Dictionary).duplicate(true)

	visible = true
	_update_card_width()
	if _answer_input != null:
		_answer_input.text = ""
	var q_type_open: String = str(_current_payload.get("type", ""))
	if _mini_board != null and (q_type_open == "mate_in_1" or q_type_open == "chess_tactic"):
		_mini_board.set_fen(str(_current_payload.get("fen", "")))
	_render_question()


func apply_bishop_elimination(eliminated_indices: Array) -> void:
	if _current_payload.is_empty():
		return
	_current_payload["eliminated_indices"] = eliminated_indices.duplicate()
	_can_bishop_support = false
	_render_question()


func update_timer(time_remaining: float, total_duration: float) -> void:
	if not visible:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_timer_label.text = TranslationServer.translate("HUD_TIMER_SEC") % int(ceilf(time_remaining))
	_timer_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)
	if time_remaining <= 0.0 and not _time_expired:
		_time_expired = true
		_render_question()


func close_modal() -> void:
	visible = false
	_current_payload.clear()
	_auction_summary.clear()
	if _auction_banner_panel != null:
		_auction_banner_panel.visible = false
	_answered = false
	_time_expired = false


func _apply_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0
	ctrl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ctrl.grow_vertical = Control.GROW_DIRECTION_BOTH


func _update_card_width() -> void:
	if _card_panel == null:
		return
	var target_w: float = floorf(size.x * 0.90) if size.x > 0.0 else 972.0
	_card_panel.custom_minimum_size = Vector2(maxf(320.0, target_w), 0.0)


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.05, 0.08, 0.82)
	add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	add_child(center)
	_apply_full_rect(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(972, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.15, 0.20, 0.98)
	style.border_color = Color(0.42, 0.54, 0.76, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(32)
	_card_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	_card_panel.add_child(vbox)

	# Header + Timer
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 14)
	vbox.add_child(top_row)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 38)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	top_row.add_child(_title_label)

	_lang_button = Button.new()
	_lang_button.custom_minimum_size = Vector2(108, 52)
	_lang_button.add_theme_font_size_override("font_size", 22)
	_lang_button.pressed.connect(_on_lang_cycle_pressed)
	top_row.add_child(_lang_button)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 30)
	top_row.add_child(_timer_label)

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 10)
	vbox.add_child(badge_row)

	_category_badge_panel = PanelContainer.new()
	_category_badge_panel.visible = false
	var cat_style := StyleBoxFlat.new()
	cat_style.bg_color = Color(0.18, 0.28, 0.46, 0.96)
	cat_style.border_color = Color(0.45, 0.72, 1.0, 0.95)
	cat_style.set_border_width_all(2)
	cat_style.set_corner_radius_all(10)
	cat_style.set_content_margin_all(6)
	cat_style.content_margin_left = 14
	cat_style.content_margin_right = 14
	_category_badge_panel.add_theme_stylebox_override("panel", cat_style)
	badge_row.add_child(_category_badge_panel)

	_category_badge_label = Label.new()
	_category_badge_label.add_theme_font_size_override("font_size", 20)
	_category_badge_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	_category_badge_panel.add_child(_category_badge_label)

	_difficulty_badge_panel = PanelContainer.new()
	_difficulty_badge_panel.visible = false
	var diff_style := StyleBoxFlat.new()
	diff_style.bg_color = Color(0.18, 0.24, 0.20, 0.96)
	diff_style.border_color = Color(0.45, 0.85, 0.55, 0.95)
	diff_style.set_border_width_all(2)
	diff_style.set_corner_radius_all(10)
	diff_style.set_content_margin_all(6)
	diff_style.content_margin_left = 12
	diff_style.content_margin_right = 12
	_difficulty_badge_panel.add_theme_stylebox_override("panel", diff_style)
	badge_row.add_child(_difficulty_badge_panel)

	_difficulty_badge_label = Label.new()
	_difficulty_badge_label.add_theme_font_size_override("font_size", 20)
	_difficulty_badge_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	_difficulty_badge_panel.add_child(_difficulty_badge_label)

	_auction_banner_panel = PanelContainer.new()
	_auction_banner_panel.visible = false
	_auction_banner_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var auc_style := StyleBoxFlat.new()
	auc_style.bg_color = Color(0.24, 0.19, 0.08, 0.96)
	auc_style.border_color = Color(1.0, 0.80, 0.28, 0.95)
	auc_style.set_border_width_all(2)
	auc_style.set_corner_radius_all(10)
	auc_style.content_margin_left = 14
	auc_style.content_margin_right = 14
	auc_style.content_margin_top = 8
	auc_style.content_margin_bottom = 8
	_auction_banner_panel.add_theme_stylebox_override("panel", auc_style)
	vbox.add_child(_auction_banner_panel)

	_auction_banner_label = Label.new()
	_auction_banner_label.add_theme_font_size_override("font_size", 22)
	_auction_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auction_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auction_banner_panel.add_child(_auction_banner_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 22)
	_timer_bar.max_value = 100.0
	_timer_bar.value = 100.0
	_timer_bar.show_percentage = false
	vbox.add_child(_timer_bar)

	# Bishop Support Row
	_bishop_row = HBoxContainer.new()
	_bishop_row.add_theme_constant_override("separation", 12)
	vbox.add_child(_bishop_row)

	_bishop_button = Button.new()
	_bishop_button.custom_minimum_size = Vector2(0, 72)
	_bishop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bishop_button.add_theme_font_size_override("font_size", 26)
	_bishop_button.pressed.connect(func() -> void: bishop_support_requested.emit())
	_bishop_row.add_child(_bishop_button)

	_bishop_active_label = Label.new()
	_bishop_active_label.add_theme_font_size_override("font_size", 26)
	_bishop_active_label.add_theme_color_override("font_color", Color(0.45, 0.90, 0.55, 1.0))
	_bishop_active_label.visible = false
	_bishop_row.add_child(_bishop_active_label)

	# Prompt
	_prompt_label = Label.new()
	_prompt_label.add_theme_font_size_override("font_size", 30)
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_prompt_label)

	# Multiple Choice Options
	_mc_container = VBoxContainer.new()
	_mc_container.add_theme_constant_override("separation", 14)
	vbox.add_child(_mc_container)

	for i: int in range(4):
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 84)
		btn.add_theme_font_size_override("font_size", 28)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var option_idx: int = i
		btn.pressed.connect(func() -> void: _submit_mc_option(option_idx))
		_mc_container.add_child(btn)
		_mc_buttons.append(btn)

	# Numeric / Mate-in-1 Input Container
	_input_container = VBoxContainer.new()
	_input_container.add_theme_constant_override("separation", 12)
	vbox.add_child(_input_container)

	_mate_side_label = Label.new()
	_mate_side_label.add_theme_font_size_override("font_size", 22)
	_mate_side_label.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 1.0))
	_mate_side_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mate_side_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_input_container.add_child(_mate_side_label)

	_mini_board = MiniChessBoard.new()
	_mini_board.custom_minimum_size = Vector2(0, 430)
	_mini_board.move_selected.connect(_on_mini_board_move_selected)
	_mini_board.selection_changed.connect(_on_mini_board_selection_changed)
	_input_container.add_child(_mini_board)

	_fen_raw_label = Label.new()
	_fen_raw_label.add_theme_font_size_override("font_size", 16)
	_fen_raw_label.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78, 1.0))
	_fen_raw_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fen_raw_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_input_container.add_child(_fen_raw_label)

	_unit_label = Label.new()
	_unit_label.add_theme_font_size_override("font_size", 26)
	_input_container.add_child(_unit_label)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 12)
	_input_container.add_child(input_row)

	_answer_input = LineEdit.new()
	_answer_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answer_input.custom_minimum_size = Vector2(0, 76)
	_answer_input.add_theme_font_size_override("font_size", 28)
	_answer_input.text_changed.connect(_on_answer_input_changed)
	_answer_input.text_submitted.connect(func(_text: String) -> void: _submit_text_answer())
	input_row.add_child(_answer_input)

	_submit_button = Button.new()
	_submit_button.custom_minimum_size = Vector2(220, 76)
	_submit_button.add_theme_font_size_override("font_size", 28)
	_submit_button.pressed.connect(_submit_text_answer)
	input_row.add_child(_submit_button)

	# Compact Touch Numpad (visible only for numeric_estimation)
	_numpad_container = VBoxContainer.new()
	_numpad_container.add_theme_constant_override("separation", 8)
	_numpad_container.visible = false
	_input_container.add_child(_numpad_container)

	var numpad_grid := GridContainer.new()
	numpad_grid.columns = 3
	numpad_grid.add_theme_constant_override("h_separation", 8)
	numpad_grid.add_theme_constant_override("v_separation", 8)
	numpad_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_numpad_container.add_child(numpad_grid)

	var digit_keys: Array[String] = ["7", "8", "9", "4", "5", "6", "1", "2", "3", "-", "0", "."]
	for key: String in digit_keys:
		var n_btn := _create_numpad_button(key, Color(0.18, 0.22, 0.30, 1.0), Color(0.36, 0.46, 0.64, 1.0))
		numpad_grid.add_child(n_btn)
		_numpad_buttons[key] = n_btn

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_numpad_container.add_child(action_row)

	var back_btn := _create_numpad_button("<-", Color(0.28, 0.24, 0.16, 1.0), Color(0.76, 0.58, 0.28, 1.0))
	action_row.add_child(back_btn)
	_numpad_buttons["<-"] = back_btn

	var clear_btn := _create_numpad_button("C", Color(0.34, 0.18, 0.20, 1.0), Color(0.82, 0.36, 0.38, 1.0))
	action_row.add_child(clear_btn)
	_numpad_buttons["C"] = clear_btn

	# Submitted status label
	_sent_label = Label.new()
	_sent_label.add_theme_font_size_override("font_size", 26)
	_sent_label.add_theme_color_override("font_color", Color(0.45, 0.92, 0.55, 1.0))
	_sent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sent_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sent_label.visible = false
	vbox.add_child(_sent_label)


func _on_lang_cycle_pressed() -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("cycle_locale"):
		locale_mgr.call("cycle_locale")


func _on_locale_changed(new_locale: String) -> void:
	if _lang_button != null:
		_lang_button.text = TranslationServer.translate("UI_BTN_LANG")
	if not visible or _current_payload.is_empty():
		return
	_current_payload = _localize_payload_for_locale(_current_payload, new_locale)
	_render_question()


func _render_question() -> void:
	if _current_payload.is_empty():
		return

	if _lang_button != null:
		_lang_button.text = TranslationServer.translate("UI_BTN_LANG")

	var q_type: String = str(_current_payload.get("type", "multiple_choice"))

	if _is_final:
		_title_label.text = TranslationServer.translate("QUIZ_FINAL_3V3_TITLE")
		_title_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.25, 1.0))
	elif q_type == "numeric_estimation":
		_title_label.text = TranslationServer.translate("QUIZ_BLACK_NUM_TITLE")
		_title_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95, 1.0))
	elif q_type == "mate_in_1":
		_title_label.text = TranslationServer.translate("QUIZ_BLACK_MATE_TITLE")
		_title_label.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95, 1.0))
	elif q_type == "chess_tactic":
		_title_label.text = TranslationServer.translate("QUIZ_BLACK_TACTIC_TITLE")
		_title_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.56, 1.0))
	else:
		_title_label.text = TranslationServer.translate("QUIZ_WHITE_TITLE")
		_title_label.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0, 1.0))

	var cat: String = str(_current_payload.get("category", "")).strip_edges().to_lower()
	if _category_badge_panel != null and _category_badge_label != null:
		_category_badge_panel.visible = not cat.is_empty()
		if not cat.is_empty():
			var cat_key: String = QuestionBank.get_category_localization_key(cat)
			_category_badge_label.text = TranslationServer.translate(cat_key)
			var accent: Color = _get_category_accent_color(cat)
			var style := _category_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
			if style != null:
				style.bg_color = Color(accent.r * 0.28, accent.g * 0.28, accent.b * 0.28, 0.96)
				style.border_color = accent
			_category_badge_label.add_theme_color_override("font_color", accent.lightened(0.35))

	if _difficulty_badge_panel != null and _difficulty_badge_label != null:
		var tier: int = clampi(int(_current_payload.get("difficulty", 1)), 1, 3)
		_difficulty_badge_panel.visible = true
		var tier_key: String = "QUIZ_DIFF_TIER_%d" % tier
		_difficulty_badge_label.text = TranslationServer.translate(tier_key)
		var tier_col: Color = Color(0.32, 0.86, 0.48, 0.95) if tier == 1 else (Color(1.0, 0.78, 0.24, 0.95) if tier == 2 else Color(1.0, 0.36, 0.34, 0.95))
		var d_style := _difficulty_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if d_style != null:
			d_style.bg_color = Color(tier_col.r * 0.26, tier_col.g * 0.26, tier_col.b * 0.26, 0.96)
			d_style.border_color = tier_col
		_difficulty_badge_label.add_theme_color_override("font_color", tier_col.lightened(0.35))

	if _auction_banner_panel != null and _auction_banner_label != null:
		var show_auction: bool = (not _is_final and not _auction_summary.is_empty())
		_auction_banner_panel.visible = show_auction
		if show_auction:
			var alpha_bid: int = int(_auction_summary.get("alpha_bid", 0))
			var bravo_bid: int = int(_auction_summary.get("bravo_bid", 0))
			var winner_team: int = int(_auction_summary.get("winner_team", GameTypes.Team.NONE))
			var winning_bid: int = int(_auction_summary.get("winning_bid", 0))
			var auc_style := _auction_banner_panel.get_theme_stylebox("panel") as StyleBoxFlat
			if winning_bid > 0 and winner_team != GameTypes.Team.NONE:
				var alpha_short: String = TranslationServer.translate("TEAM_ALPHA_SHORT")
				var bravo_short: String = TranslationServer.translate("TEAM_BRAVO_SHORT")
				var winner_short: String = alpha_short if winner_team == GameTypes.Team.ALPHA else bravo_short
				_auction_banner_label.text = TranslationServer.translate("QUIZ_AUCTION_SUMMARY_WINNER") % [
					alpha_bid, bravo_bid, winner_short, winning_bid
				]
				if auc_style != null:
					auc_style.bg_color = Color(0.24, 0.19, 0.08, 0.96)
					auc_style.border_color = Color(1.0, 0.80, 0.28, 0.95)
				_auction_banner_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.62, 1.0))
			else:
				_auction_banner_label.text = TranslationServer.translate("QUIZ_AUCTION_SUMMARY_PASS")
				if auc_style != null:
					auc_style.bg_color = Color(0.16, 0.20, 0.28, 0.96)
					auc_style.border_color = Color(0.55, 0.65, 0.82, 0.90)
				_auction_banner_label.add_theme_color_override("font_color", Color(0.86, 0.90, 0.98, 1.0))

	_prompt_label.text = str(_current_payload.get("prompt", ""))
	_sent_label.text = TranslationServer.translate("QUIZ_ANSWER_SENT")
	_sent_label.visible = _answered

	var is_locked: bool = _answered or _time_expired
	var eliminated: Array = _current_payload.get("eliminated_indices", [])
	var has_elim: bool = not eliminated.is_empty()

	_bishop_row.visible = (q_type == "multiple_choice" and not _is_final) and (_can_bishop_support or has_elim)
	_bishop_button.visible = _can_bishop_support and not has_elim and not is_locked
	_bishop_button.text = TranslationServer.translate("UI_BTN_BISHOP_SUPPORT")
	_bishop_active_label.visible = has_elim
	_bishop_active_label.text = TranslationServer.translate("QUIZ_BISHOP_ACTIVE")

	if q_type == "multiple_choice":
		_mc_container.visible = true
		_input_container.visible = false
		if _numpad_container != null:
			_numpad_container.visible = false
		var options: Array = _current_payload.get("options", [])
		var letters: Array[String] = ["A", "B", "C", "D"]
		for i: int in range(_mc_buttons.size()):
			var btn: Button = _mc_buttons[i]
			if i < options.size():
				btn.visible = true
				var is_elim: bool = i in eliminated
				btn.text = "%s) %s" % [letters[i], str(options[i])]
				btn.disabled = is_locked or is_elim
				btn.modulate = Color(0.55, 0.55, 0.55, 0.45) if is_elim else Color.WHITE
			else:
				btn.visible = false
	else:
		_mc_container.visible = false
		_input_container.visible = true
		_submit_button.text = TranslationServer.translate("UI_BTN_SUBMIT")
		_submit_button.disabled = is_locked
		_answer_input.editable = not is_locked

		if q_type == "numeric_estimation":
			_mate_side_label.visible = false
			_mini_board.visible = false
			_mini_board.set_interactive(false)
			_fen_raw_label.visible = false
			var unit_str: String = str(_current_payload.get("unit", ""))
			_unit_label.visible = not unit_str.is_empty()
			_unit_label.text = TranslationServer.translate("QUIZ_UNIT_LABEL") % unit_str
			_answer_input.placeholder_text = TranslationServer.translate("QUIZ_INPUT_NUM_PLACEHOLDER")
			_answer_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
			if _numpad_container != null:
				_numpad_container.visible = true
			for n_btn: Button in _numpad_buttons.values():
				n_btn.disabled = is_locked
		else:
			if _numpad_container != null:
				_numpad_container.visible = false
			_answer_input.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
			_unit_label.visible = false
			var fen_str: String = str(_current_payload.get("fen", ""))
			var has_fen: bool = not fen_str.is_empty()
			_mini_board.visible = has_fen
			_mini_board.set_interactive(has_fen and not is_locked)
			_mate_side_label.visible = has_fen
			if has_fen:
				var side_key: String = "QUIZ_MATE_SIDE_BLACK" if _mini_board.get_side_to_move() == "b" else "QUIZ_MATE_SIDE_WHITE"
				_mate_side_label.text = "%s • %s" % [
					TranslationServer.translate(side_key),
					TranslationServer.translate("QUIZ_MATE_TAP_HINT"),
				]
			_fen_raw_label.visible = has_fen
			_fen_raw_label.text = TranslationServer.translate("QUIZ_FEN_LABEL") % fen_str
			_answer_input.placeholder_text = TranslationServer.translate("QUIZ_INPUT_UCI_PLACEHOLDER")


func _submit_mc_option(option_index: int) -> void:
	if _answered or _time_expired:
		return
	_answered = true
	var elapsed_ms: int = maxi(1, Time.get_ticks_msec() - _opened_msec)
	_render_question()
	answer_submitted.emit(option_index, elapsed_ms)


static func sanitize_numeric_input(raw_text: String) -> String:
	var cleaned: String = raw_text.strip_edges().replace(",", ".")
	if cleaned.is_empty():
		return ""
	if cleaned.ends_with(".") and cleaned.count(".") == 1:
		cleaned = cleaned.substr(0, cleaned.length() - 1)
	if cleaned.begins_with("."):
		cleaned = "0" + cleaned
	elif cleaned.begins_with("-."):
		cleaned = "-0." + cleaned.substr(2)
	if cleaned.is_empty() or not cleaned.is_valid_float():
		return ""
	return cleaned


func _submit_text_answer() -> void:
	if _answered or _time_expired:
		return
	var raw_text: String = _answer_input.text.strip_edges()
	if raw_text.is_empty():
		return

	var q_type: String = str(_current_payload.get("type", ""))
	var parsed_answer: Variant = raw_text
	if q_type == "numeric_estimation":
		var normalized: String = sanitize_numeric_input(raw_text)
		if normalized.is_empty():
			return
		_answer_input.text = normalized
		parsed_answer = normalized.to_float()

	_answered = true
	var elapsed_ms: int = maxi(1, Time.get_ticks_msec() - _opened_msec)
	_render_question()
	answer_submitted.emit(parsed_answer, elapsed_ms)


func _on_mini_board_move_selected(uci: String) -> void:
	if _answered:
		return
	_syncing_uci = true
	_answer_input.text = uci
	_syncing_uci = false


func _on_mini_board_selection_changed(_from_sq: String, _to_sq: String) -> void:
	var sfx: Node = get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method("play_tile_select"):
		sfx.call("play_tile_select")


func _on_answer_input_changed(new_text: String) -> void:
	if _syncing_uci or _mini_board == null or not _mini_board.visible:
		return
	_mini_board.set_move_from_uci(new_text)


func press_numpad_key(key: String) -> void:
	if _answered or _time_expired or _answer_input == null:
		return
	if str(_current_payload.get("type", "")) != "numeric_estimation":
		return
	var current: String = _answer_input.text
	match key:
		"C":
			_answer_input.text = ""
		"<-":
			if current.length() > 0:
				_answer_input.text = current.substr(0, current.length() - 1)
		"-":
			if current.is_empty():
				_answer_input.text = "-"
		".":
			if current.find(".") == -1 and current.find(",") == -1:
				if current.is_empty() or current == "-":
					_answer_input.text = current + "0."
				else:
					_answer_input.text = current + "."
		_:
			if key.length() == 1 and key >= "0" and key <= "9":
				_answer_input.text = current + key
	_answer_input.caret_column = _answer_input.text.length()


func get_numpad_button(key: String) -> Button:
	return _numpad_buttons.get(key, null)


func is_numpad_visible() -> bool:
	return _numpad_container != null and _numpad_container.visible and _input_container != null and _input_container.visible


func get_answer_input_text() -> String:
	return _answer_input.text if _answer_input != null else ""


func is_auction_banner_visible() -> bool:
	return _auction_banner_panel != null and _auction_banner_panel.visible


func get_auction_banner_text() -> String:
	return _auction_banner_label.text if _auction_banner_label != null else ""


func is_difficulty_badge_visible() -> bool:
	return _difficulty_badge_panel != null and _difficulty_badge_panel.visible


func get_difficulty_badge_text() -> String:
	return _difficulty_badge_label.text if _difficulty_badge_label != null else ""


func submit_current_answer() -> void:
	_submit_text_answer()


func _create_numpad_button(key: String, bg: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.text = key
	btn.custom_minimum_size = Vector2(0, 84)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 30)
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(10)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.15)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = bg.darkened(0.35)
	disabled.border_color = border.darkened(0.4)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.pressed.connect(func() -> void: press_numpad_key(key))
	return btn


func _get_category_accent_color(category: String) -> Color:
	match category:
		"history":
			return Color(0.92, 0.64, 0.28, 1.0)
		"geography":
			return Color(0.28, 0.78, 0.56, 1.0)
		"science":
			return Color(0.36, 0.72, 1.0, 1.0)
		"culture":
			return Color(0.84, 0.48, 0.92, 1.0)
		"sports":
			return Color(0.95, 0.42, 0.38, 1.0)
		"chess":
			return Color(1.0, 0.84, 0.28, 1.0)
	return Color(0.65, 0.75, 0.90, 1.0)
