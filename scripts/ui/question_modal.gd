class_name QuestionModal
extends Control
## Studio modal dialog for White (multiple-choice) and Black (numeric/chess puzzle)
## questions, including 3v3 Joint Final Question header and Bishop 2-option elimination.

signal answer_submitted(answer: Variant, response_time_ms: int)
signal bishop_support_requested
signal joker_requested
signal tactical_tool_requested(slot_idx: int)
signal tactical_tool_with_param_requested(slot_idx: int, extra_param: String)

const GameTypes = preload("res://scripts/core/game_types.gd")
const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MiniChessBoard = preload("res://scripts/ui/mini_chess_board.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

var _question_bank: QuestionBank = null
var _current_payload: Dictionary = {}
var _is_final: bool = false
var _answered: bool = false
var _time_expired: bool = false
var _opened_msec: int = 0
var _can_bishop_support: bool = false
var _auction_summary: Dictionary = {}
var _joker_role: int = GameTypes.PieceRole.KNIGHT
var _joker_cooldown: int = 0
var _can_use_joker: bool = false
var _joker_active_this_turn: bool = false
var _double_answer_mode: bool = false
var _double_answer_first_idx: int = -1
var _joker_hint_text: String = ""
var _teammate_mc_hints: Dictionary = {}

var _card_panel: PanelContainer
var _outer_scroll: ScrollContainer
var _body_split: BoxContainer
var _board_col: CenterContainer
var _info_col: VBoxContainer

var _title_label: Label
var _lang_button: Button
var _category_badge_panel: PanelContainer
var _category_badge_icon: TextureRect
var _category_badge_label: Label
var _difficulty_badge_panel: PanelContainer
var _difficulty_badge_label: Label
var _clash_badge_panel: PanelContainer
var _clash_badge_label: Label
var _auction_banner_panel: PanelContainer
var _auction_banner_label: Label
var _timer_label: Label
var _timer_bar: ProgressBar
var _bishop_row: HBoxContainer
var _bishop_button: Button
var _bishop_active_label: Label
var _joker_row: HBoxContainer
var _joker_button: Button
var _joker_status_label: Label
var _tactical_tools_row: HBoxContainer
var _tactical_tools_count_lbl: Label
var _tactical_tool_buttons: Array[Button] = []
var _tactical_tools_state: Dictionary = {}
var _category_picker_row: HBoxContainer
var _pending_category_slot: int = -1
var _hint_banner_label: Label
var _prompt_label: Label

var _mc_container: GridContainer
var _mc_buttons: Array[Button] = []
var _mc_hint_rows: Array[HBoxContainer] = []

var _input_container: VBoxContainer
var _mate_side_label: Label
var _mini_board: MiniChessBoard
var _unit_label: Label
var _answer_input: LineEdit
var _submit_button: Button
var _numpad_container: VBoxContainer
var _numpad_buttons: Dictionary = {}
var _sent_label: Label
var _syncing_uci: bool = false


func _ready() -> void:
	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	for keep_key: String in ["captured_role", "attacker_role", "attacker_team", "defender_team", "from_coord", "target_coord", "target_square", "is_last_breath", "tier", "time_limit_sec", "hint_text"]:
		if localized.has(keep_key):
			refreshed[keep_key] = localized[keep_key]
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
	_double_answer_mode = false
	_double_answer_first_idx = -1
	_joker_hint_text = ""
	_teammate_mc_hints.clear()
	_opened_msec = Time.get_ticks_msec()
	_can_bishop_support = can_bishop_support
	_double_answer_mode = false
	_double_answer_first_idx = -1
	_joker_hint_text = ""
	_teammate_mc_hints.clear()
	_auction_summary = auction_summary.duplicate(true)
	if _auction_summary.is_empty() and payload.has("auction_summary") and typeof(payload["auction_summary"]) == TYPE_DICTIONARY:
		_auction_summary = (payload["auction_summary"] as Dictionary).duplicate(true)

	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	if _answer_input != null:
		_answer_input.text = ""
	var q_type_open: String = str(_current_payload.get("type", ""))
	var has_fen_open: bool = (q_type_open == "mate_in_1" or q_type_open == "chess_tactic") and not str(_current_payload.get("fen", "")).is_empty()
	if _board_col != null:
		_board_col.visible = has_fen_open
	if _mini_board != null and has_fen_open:
		_mini_board.visible = true
		_mini_board.custom_minimum_size = Vector2(250, 250)
		_mini_board.set_fen(str(_current_payload.get("fen", "")))
	_render_question()
	_schedule_height_fit()
	UiStyle.animate_modal_open(_card_panel, 0.18)


func set_tactical_tools_state(tools_state: Dictionary) -> void:
	_tactical_tools_state = tools_state.duplicate(true)
	if _tactical_tools_row != null:
		_render_tactical_tools_row()
		if visible:
			_schedule_height_fit()


func set_joker_state(role_id: int, cooldown: int, can_use: bool, active_now: bool = false) -> void:
	_joker_role = role_id
	_joker_cooldown = cooldown
	_can_use_joker = can_use
	_joker_active_this_turn = active_now
	if visible:
		_render_joker_row()
		_schedule_height_fit()


func apply_bishop_chess_hint(from_sq: String) -> void:
	if _mini_board != null and not from_sq.is_empty():
		_mini_board.set_hint_square(from_sq)
	_joker_hint_text = TranslationServer.translate("JOKER_CHESS_HINT_FMT") % from_sq.to_upper()
	_render_question()
	_schedule_height_fit()


func apply_bishop_numeric_range(hint_range: Array) -> void:
	if hint_range.size() >= 2:
		_joker_hint_text = TranslationServer.translate("JOKER_NUMERIC_RANGE_FMT") % [str(hint_range[0]), str(hint_range[1])]
		_render_question()
		_schedule_height_fit()


func replace_question_payload(new_payload: Dictionary) -> void:
	var unpacked: Dictionary = new_payload
	if new_payload.has("question") and typeof(new_payload["question"]) == TYPE_DICTIONARY:
		unpacked = (new_payload["question"] as Dictionary).duplicate(true)
		unpacked["attacker_role"] = int(new_payload.get("attacker_role", _current_payload.get("attacker_role", GameTypes.PieceRole.PAWN)))
		unpacked["captured_role"] = int(new_payload.get("captured_role", _current_payload.get("captured_role", GameTypes.PieceRole.PAWN)))
		unpacked["target_square"] = str(new_payload.get("target_square", _current_payload.get("target_square", "")))
		unpacked["target_coord"] = new_payload.get("target_coord", _current_payload.get("target_coord", Vector2i(-1, -1)))
		unpacked["tier"] = int(new_payload.get("tier", unpacked.get("difficulty", 1)))
	var active_loc: String = _get_active_locale()
	_current_payload = _localize_payload_for_locale(unpacked, active_loc) if not active_loc.is_empty() else unpacked.duplicate(true)
	_answered = false
	_time_expired = false
	_double_answer_mode = false
	_double_answer_first_idx = -1
	_teammate_mc_hints.clear()
	_joker_hint_text = ""
	if _answer_input != null:
		_answer_input.text = ""
	var q_type_open: String = str(_current_payload.get("type", ""))
	if _mini_board != null and (q_type_open == "mate_in_1" or q_type_open == "chess_tactic"):
		_mini_board.set_fen(str(_current_payload.get("fen", "")))
	_render_question()
	_schedule_height_fit()


func set_hint_text(hint_str: String) -> void:
	_joker_hint_text = hint_str
	if visible:
		_render_question()
		_schedule_height_fit()


func set_double_answer_active(enabled: bool) -> void:
	_double_answer_mode = enabled
	_double_answer_first_idx = -1
	if enabled:
		_joker_hint_text = TranslationServer.translate("JOKER_PAWN_PICK_TWO")
	_render_question()
	_schedule_height_fit()


func set_rook_time_shield_active(enabled: bool) -> void:
	if enabled:
		_joker_hint_text = TranslationServer.translate("JOKER_ROOK_SHIELD_ACTIVE")
	_render_question()
	_schedule_height_fit()


func set_queen_gambit_active(enabled: bool) -> void:
	if enabled:
		_joker_hint_text = TranslationServer.translate("JOKER_QUEEN_GAMBIT_ACTIVE")
	_render_question()
	_schedule_height_fit()


func apply_opponent_blitz_penalty() -> void:
	_joker_hint_text = TranslationServer.translate("JOKER_QUEEN_BLITZ_WARN")
	_render_question()
	_schedule_height_fit()


func set_teammate_mc_hint(piece_id: String, role_label: String, option_index: int) -> void:
	if piece_id.is_empty() or option_index < 0 or option_index >= 4:
		return
	_teammate_mc_hints[piece_id] = {"role_label": role_label, "option_index": option_index}
	_refresh_teammate_mc_hints()


func clear_teammate_mc_hints() -> void:
	_teammate_mc_hints.clear()
	_refresh_teammate_mc_hints()


func _schedule_height_fit() -> void:
	_update_card_width()
	call_deferred("_refresh_layout_after_open")


func _refresh_layout_after_open() -> void:
	if not visible:
		return
	_update_card_width()
	_fit_card_height_to_content()
	if _mini_board != null and _board_col != null and _board_col.visible:
		_mini_board.queue_redraw()


func _fit_card_height_to_content() -> void:
	if _card_panel == null:
		return
	_card_panel.reset_size()


func apply_bishop_elimination(eliminated_indices: Array) -> void:
	if _current_payload.is_empty():
		return
	_current_payload["eliminated_indices"] = eliminated_indices.duplicate()
	_can_bishop_support = false
	_render_question()
	_schedule_height_fit()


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
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_current_payload.clear()
	_auction_summary.clear()
	if _auction_banner_panel != null:
		_auction_banner_panel.visible = false
	_answered = false
	_time_expired = false
	_double_answer_mode = false
	_double_answer_first_idx = -1
	_joker_hint_text = ""
	_teammate_mc_hints.clear()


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


func _is_chess_puzzle_type(q_type: String) -> bool:
	return (q_type == "mate_in_1" or q_type == "chess_tactic")


func _update_card_width() -> void:
	if _card_panel == null:
		return
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	var is_landscape: bool = vp.x >= vp.y
	var q_type: String = str(_current_payload.get("type", "multiple_choice"))
	var is_chess: bool = _is_chess_puzzle_type(q_type) and not str(_current_payload.get("fen", "")).is_empty()

	var max_w: float = floorf(vp.x * 0.82)
	var max_h: float = floorf(vp.y * (0.72 if is_chess else 0.78))

	var target_w: float = max_w
	if is_landscape:
		if is_chess:
			target_w = minf(560.0, max_w)
		elif q_type == "numeric_estimation":
			target_w = minf(450.0, max_w)
		else:
			target_w = minf(470.0, max_w)
	else:
		target_w = maxf(260.0, minf(floorf(vp.x * 0.90), max_w))

	_card_panel.custom_minimum_size = Vector2(maxf(260.0, target_w), 0.0)
	_card_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	if _body_split != null:
		_body_split.vertical = not is_landscape
		_body_split.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_body_split.custom_minimum_size = Vector2(0.0, 0.0)
		_body_split.add_theme_constant_override("separation", 10 if is_landscape else 6)

	if _board_col != null:
		_board_col.visible = is_chess

	var board_side: float = 250.0
	if _mini_board != null and is_chess:
		if is_landscape:
			board_side = clampf(floorf(minf(vp.y * 0.35, 256.0)), 240.0, 260.0)
		else:
			board_side = clampf(floorf(minf(vp.x * 0.65, vp.y * 0.28)), 170.0, 240.0)
		_mini_board.custom_minimum_size = Vector2(board_side, board_side)

	if _mc_container != null:
		_mc_container.columns = 2 if is_landscape else 1
		for btn: Button in _mc_buttons:
			if btn != null:
				btn.custom_minimum_size = Vector2(0, 38 if is_landscape else 36)
				btn.add_theme_font_size_override("font_size", 13)

	if _mate_side_label != null:
		_mate_side_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if is_landscape else HORIZONTAL_ALIGNMENT_CENTER

	if _prompt_label != null:
		var prompt_sz: int = 15 if (q_type == "multiple_choice" and is_landscape) else (14 if is_landscape else 13)
		_prompt_label.add_theme_font_size_override("font_size", prompt_sz)

	_fit_card_height_to_content()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.04, 0.035, 0.84)
	add_child(backdrop)
	_apply_full_rect(backdrop)

	_outer_scroll = ScrollContainer.new()
	_outer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_outer_scroll)
	_apply_full_rect(_outer_scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outer_scroll.add_child(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(470, 0)
	_card_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_panel.add_theme_stylebox_override("panel", UiStyle.make_museum_modal_panel(18, 14, UiStyle.ACCENT_GOLD))
	center.add_child(_card_panel)

	_body_split = BoxContainer.new()
	_body_split.vertical = false
	_body_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_split.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_body_split.add_theme_constant_override("separation", 12)
	_card_panel.add_child(_body_split)

	# Left Column: Square Mini Chess Board (visible only for chess puzzles)
	_board_col = CenterContainer.new()
	_board_col.visible = false
	_board_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_body_split.add_child(_board_col)

	_mini_board = MiniChessBoard.new()
	_mini_board.custom_minimum_size = Vector2(250, 250)
	_mini_board.move_selected.connect(_on_mini_board_move_selected)
	_mini_board.selection_changed.connect(_on_mini_board_selection_changed)
	_board_col.add_child(_mini_board)

	# Right Column (or full width when non-chess): Question Details & Actions
	_info_col = VBoxContainer.new()
	_info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_info_col.add_theme_constant_override("separation", 6)
	_body_split.add_child(_info_col)

	# Header + Lang + Timer
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	_info_col.add_child(top_row)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 17)
	_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_title_label, true)
	top_row.add_child(_title_label)

	_lang_button = Button.new()
	_lang_button.custom_minimum_size = Vector2(0, 26)
	_lang_button.clip_text = false
	_lang_button.add_theme_font_size_override("font_size", 12)
	UiStyle.style_ghost_button(_lang_button, UiStyle.RADIUS_SM, 6, 3)
	_lang_button.pressed.connect(_on_lang_cycle_pressed)
	top_row.add_child(_lang_button)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 16)
	_timer_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	UiStyle.apply_tabular_nums(_timer_label)
	top_row.add_child(_timer_label)

	_info_col.add_child(UiStyle.make_diamond_divider(UiStyle.ACCENT_GOLD, 6.0))

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 8)
	_info_col.add_child(badge_row)

	_category_badge_panel = PanelContainer.new()
	_category_badge_panel.visible = false
	_category_badge_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 8, 2))
	badge_row.add_child(_category_badge_panel)

	var cat_badge_hbox := HBoxContainer.new()
	cat_badge_hbox.add_theme_constant_override("separation", 5)
	_category_badge_panel.add_child(cat_badge_hbox)

	_category_badge_icon = TextureRect.new()
	_category_badge_icon.custom_minimum_size = Vector2(14, 14)
	_category_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_category_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_category_badge_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_category_badge_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cat_badge_hbox.add_child(_category_badge_icon)

	_category_badge_label = Label.new()
	_category_badge_label.add_theme_font_size_override("font_size", 12)
	_category_badge_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	cat_badge_hbox.add_child(_category_badge_label)

	_difficulty_badge_panel = PanelContainer.new()
	_difficulty_badge_panel.visible = false
	_difficulty_badge_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 10, 3))
	badge_row.add_child(_difficulty_badge_panel)

	_difficulty_badge_label = Label.new()
	_difficulty_badge_label.add_theme_font_size_override("font_size", 12)
	_difficulty_badge_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_difficulty_badge_panel.add_child(_difficulty_badge_label)

	_clash_badge_panel = PanelContainer.new()
	_clash_badge_panel.visible = false
	_clash_badge_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_ELEVATED.lerp(UiStyle.DANGER, 0.16), Color(UiStyle.ACCENT_GOLD.r, UiStyle.ACCENT_GOLD.g, UiStyle.ACCENT_GOLD.b, 0.65), UiStyle.RADIUS_SM, 1, 8, 2))
	badge_row.add_child(_clash_badge_panel)

	_clash_badge_label = Label.new()
	_clash_badge_label.add_theme_font_size_override("font_size", 12)
	_clash_badge_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_clash_badge_panel.add_child(_clash_badge_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.max_value = 100.0
	_timer_bar.value = 100.0
	UiStyle.style_progress_bar(_timer_bar, 6, UiStyle.ACCENT_GOLD, 3)
	_info_col.add_child(_timer_bar)

	_auction_banner_panel = PanelContainer.new()
	_auction_banner_panel.visible = false
	_auction_banner_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auction_banner_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 1, 12, 6))
	_info_col.add_child(_auction_banner_panel)

	_auction_banner_label = Label.new()
	_auction_banner_label.add_theme_font_size_override("font_size", 13)
	_auction_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_auction_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auction_banner_panel.add_child(_auction_banner_label)

	# Bishop Support Row
	_bishop_row = HBoxContainer.new()
	_bishop_row.add_theme_constant_override("separation", 8)
	_info_col.add_child(_bishop_row)

	_bishop_button = Button.new()
	_bishop_button.custom_minimum_size = Vector2(0, 30)
	_bishop_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bishop_button.add_theme_font_size_override("font_size", 12)
	_bishop_button.clip_text = false
	UiStyle.style_secondary_button(_bishop_button, UiStyle.RADIUS_SM, 10, 4)
	_bishop_button.pressed.connect(func() -> void: bishop_support_requested.emit())
	_bishop_row.add_child(_bishop_button)

	_bishop_active_label = Label.new()
	_bishop_active_label.add_theme_font_size_override("font_size", 12)
	_bishop_active_label.add_theme_color_override("font_color", UiStyle.SUCCESS)
	_bishop_active_label.visible = false
	_bishop_row.add_child(_bishop_active_label)

	# Signature Joker Row
	_joker_row = HBoxContainer.new()
	_joker_row.add_theme_constant_override("separation", 6)
	_info_col.add_child(_joker_row)

	_joker_button = Button.new()
	_joker_button.custom_minimum_size = Vector2(0, 30)
	_joker_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_joker_button.add_theme_font_size_override("font_size", 12)
	_joker_button.clip_text = false
	UiStyle.style_chip_button(_joker_button, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 3)
	_joker_button.pressed.connect(func() -> void: joker_requested.emit())
	_joker_row.add_child(_joker_button)

	_joker_status_label = Label.new()
	_joker_status_label.add_theme_font_size_override("font_size", 12)
	_joker_status_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_joker_status_label.visible = false
	_joker_row.add_child(_joker_status_label)

	# Unified v3.0.2 Tactical Tools Row (synced 1:1 with HUD 3/3 charges)
	_tactical_tools_row = HBoxContainer.new()
	_tactical_tools_row.add_theme_constant_override("separation", 6)
	_tactical_tools_row.visible = false
	_info_col.add_child(_tactical_tools_row)

	_tactical_tool_buttons.clear()
	var t_hotkeys: Array[String] = ["Q", "W", "E"]
	for slot_i: int in range(3):
		var captured_slot: int = slot_i
		var t_btn := Button.new()
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.custom_minimum_size = Vector2(0, 28)
		t_btn.add_theme_font_size_override("font_size", 11)
		t_btn.clip_text = false
		t_btn.text = "[%s]" % t_hotkeys[slot_i]
		UiStyle.style_secondary_button(t_btn, UiStyle.RADIUS_SM, 6, 3)
		t_btn.pressed.connect(func() -> void:
			var tools_arr: Array = _tactical_tools_state.get("slots", _tactical_tools_state.get("tools", []))
			if captured_slot < tools_arr.size():
				var td_c: Dictionary = tools_arr[captured_slot] as Dictionary
				if bool(td_c.get("needs_category_choice", false)):
					_pending_category_slot = captured_slot
					if _category_picker_row != null:
						_category_picker_row.visible = not _category_picker_row.visible
					return
			tactical_tool_requested.emit(captured_slot)
		)
		_tactical_tools_row.add_child(t_btn)
		_tactical_tool_buttons.append(t_btn)

	_tactical_tools_count_lbl = Label.new()
	_tactical_tools_count_lbl.add_theme_font_size_override("font_size", 11)
	_tactical_tools_count_lbl.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_tactical_tools_count_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_tactical_tools_count_lbl.text = "3/3"
	_tactical_tools_row.add_child(_tactical_tools_count_lbl)

	# Inline category picker for Champion [E] Domain Will
	_category_picker_row = HBoxContainer.new()
	_category_picker_row.add_theme_constant_override("separation", 5)
	_category_picker_row.visible = false
	_info_col.add_child(_category_picker_row)
	for cat_id: String in QuestionBank.GENERAL_KNOWLEDGE_CATEGORIES:
		var c_id: String = cat_id
		var c_btn := Button.new()
		c_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c_btn.custom_minimum_size = Vector2(0, 26)
		c_btn.add_theme_font_size_override("font_size", 11)
		c_btn.text = TranslationServer.translate(QuestionBank.get_category_localization_key(c_id))
		UiStyle.style_chip_button(c_btn, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 4, 2)
		c_btn.pressed.connect(func() -> void:
			_category_picker_row.visible = false
			var s_idx: int = _pending_category_slot if _pending_category_slot >= 0 else 2
			_pending_category_slot = -1
			tactical_tool_with_param_requested.emit(s_idx, c_id)
		)
		_category_picker_row.add_child(c_btn)

	_hint_banner_label = Label.new()
	_hint_banner_label.add_theme_font_size_override("font_size", 13)
	_hint_banner_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_hint_banner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_banner_label.visible = false
	_info_col.add_child(_hint_banner_label)

	# Prompt
	_prompt_label = Label.new()
	_prompt_label.add_theme_font_size_override("font_size", 18)
	_prompt_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info_col.add_child(_prompt_label)

	# Multiple Choice 2x2 Grid
	_mc_container = GridContainer.new()
	_mc_container.columns = 2
	_mc_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mc_container.add_theme_constant_override("h_separation", 6)
	_mc_container.add_theme_constant_override("v_separation", 6)
	_info_col.add_child(_mc_container)

	for i: int in range(4):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.add_theme_font_size_override("font_size", 13)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = false
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiStyle.style_secondary_button(btn, 5, 10, 6)
		var option_idx: int = i
		btn.pressed.connect(func() -> void: _submit_mc_option(option_idx))
		var hint_row := HBoxContainer.new()
		hint_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hint_row.anchor_left = 1.0
		hint_row.anchor_right = 1.0
		hint_row.anchor_top = 0.0
		hint_row.anchor_bottom = 0.0
		hint_row.offset_left = -120.0
		hint_row.offset_right = -6.0
		hint_row.offset_top = 4.0
		hint_row.offset_bottom = 22.0
		hint_row.alignment = BoxContainer.ALIGNMENT_END
		hint_row.add_theme_constant_override("separation", 4)
		btn.add_child(hint_row)
		_mc_hint_rows.append(hint_row)
		_mc_container.add_child(btn)
		_mc_buttons.append(btn)

	# Numeric / Chess Puzzle Input Container
	_input_container = VBoxContainer.new()
	_input_container.add_theme_constant_override("separation", 8)
	_info_col.add_child(_input_container)

	_mate_side_label = Label.new()
	_mate_side_label.add_theme_font_size_override("font_size", 14)
	_mate_side_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_mate_side_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_mate_side_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_input_container.add_child(_mate_side_label)

	_unit_label = Label.new()
	_unit_label.add_theme_font_size_override("font_size", 14)
	_unit_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_input_container.add_child(_unit_label)

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 10)
	_input_container.add_child(input_row)

	_answer_input = LineEdit.new()
	_answer_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answer_input.custom_minimum_size = Vector2(0, 36)
	_answer_input.add_theme_font_size_override("font_size", 14)
	UiStyle.style_line_edit(_answer_input)
	_answer_input.text_changed.connect(_on_answer_input_changed)
	_answer_input.text_submitted.connect(func(_text: String) -> void: _submit_text_answer())
	input_row.add_child(_answer_input)

	_submit_button = Button.new()
	_submit_button.custom_minimum_size = Vector2(104, 36)
	_submit_button.clip_text = false
	_submit_button.add_theme_font_size_override("font_size", 14)
	UiStyle.style_primary_button(_submit_button, 5, 12, 6)
	_submit_button.pressed.connect(_submit_text_answer)
	input_row.add_child(_submit_button)

	# Compact Touch Numpad (visible only for numeric_estimation)
	_numpad_container = VBoxContainer.new()
	_numpad_container.add_theme_constant_override("separation", 6)
	_numpad_container.visible = false
	_input_container.add_child(_numpad_container)

	var numpad_grid := GridContainer.new()
	numpad_grid.columns = 3
	numpad_grid.add_theme_constant_override("h_separation", 6)
	numpad_grid.add_theme_constant_override("v_separation", 6)
	numpad_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_numpad_container.add_child(numpad_grid)

	var digit_keys: Array[String] = ["7", "8", "9", "4", "5", "6", "1", "2", "3", "-", "0", "."]
	for key: String in digit_keys:
		var n_btn := _create_numpad_button(key, false)
		numpad_grid.add_child(n_btn)
		_numpad_buttons[key] = n_btn

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 6)
	action_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_numpad_container.add_child(action_row)

	var back_btn := _create_numpad_button("<-", false)
	action_row.add_child(back_btn)
	_numpad_buttons["<-"] = back_btn

	var clear_btn := _create_numpad_button("C", true)
	action_row.add_child(clear_btn)
	_numpad_buttons["C"] = clear_btn

	# Submitted status label
	_sent_label = Label.new()
	_sent_label.add_theme_font_size_override("font_size", 15)
	_sent_label.add_theme_color_override("font_color", UiStyle.SUCCESS)
	_sent_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sent_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sent_label.visible = false
	_info_col.add_child(_sent_label)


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

	if bool(_current_payload.get("is_last_breath", false)):
		_title_label.text = TranslationServer.translate("DUEL_LAST_BREATH_TITLE")
		_title_label.add_theme_color_override("font_color", UiStyle.DANGER)
	elif _current_payload.has("captured_role"):
		var duel_title_base: String = TranslationServer.translate("DUEL_MODAL_TITLE")
		if duel_title_base == "DUEL_MODAL_TITLE":
			duel_title_base = TranslationServer.translate("DUEL_CAPTURE_TITLE")
		var type_key: String = "DUEL_TYPE_NUM" if q_type == "numeric_estimation" else "DUEL_TYPE_MC"
		var type_str: String = TranslationServer.translate(type_key)
		_title_label.text = "%s — %s" % [duel_title_base, type_str]
		_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	elif _is_final:
		_title_label.text = TranslationServer.translate("QUIZ_FINAL_3V3_TITLE")
		_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	elif q_type == "numeric_estimation":
		_title_label.text = TranslationServer.translate("QUIZ_BLACK_NUM_TITLE")
		_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	elif q_type == "mate_in_1":
		_title_label.text = TranslationServer.translate("QUIZ_BLACK_MATE_TITLE")
		_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	elif q_type == "chess_tactic":
		_title_label.text = TranslationServer.translate("QUIZ_BLACK_TACTIC_TITLE")
		_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	else:
		_title_label.text = TranslationServer.translate("QUIZ_WHITE_TITLE")
		_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)

	var cat: String = str(_current_payload.get("category", "")).strip_edges().to_lower()
	if _category_badge_panel != null and _category_badge_label != null:
		_category_badge_panel.visible = not cat.is_empty()
		if not cat.is_empty():
			var cat_key: String = QuestionBank.get_category_localization_key(cat)
			_category_badge_label.text = TranslationServer.translate(cat_key)
			if _category_badge_icon != null:
				_category_badge_icon.texture = UiStyle.get_category_icon(cat)
				_category_badge_icon.visible = (_category_badge_icon.texture != null)
			var accent: Color = _get_category_accent_color(cat)
			var style := _category_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
			if style != null:
				style.bg_color = UiStyle.BG_ELEVATED.lerp(accent, 0.14)
				style.border_color = Color(accent.r, accent.g, accent.b, 0.65)
			_category_badge_label.add_theme_color_override("font_color", accent.lightened(0.25))

	if _difficulty_badge_panel != null and _difficulty_badge_label != null:
		var tier: int = clampi(int(_current_payload.get("difficulty", 1)), 1, 3)
		_difficulty_badge_panel.visible = true
		var tier_key: String = "QUIZ_DIFF_TIER_%d" % tier
		_difficulty_badge_label.text = TranslationServer.translate(tier_key)
		var tier_col: Color = UiStyle.SUCCESS if tier == 1 else (UiStyle.ACCENT_GOLD if tier == 2 else UiStyle.DANGER)
		var d_style := _difficulty_badge_panel.get_theme_stylebox("panel") as StyleBoxFlat
		if d_style != null:
			d_style.bg_color = UiStyle.BG_ELEVATED.lerp(tier_col, 0.14)
			d_style.border_color = Color(tier_col.r, tier_col.g, tier_col.b, 0.65)
		_difficulty_badge_label.add_theme_color_override("font_color", tier_col.lightened(0.25))

	if _clash_badge_panel != null and _clash_badge_label != null:
		if _current_payload.has("captured_role"):
			var atk_r_name: String = GameTypes.translate_piece_role(int(_current_payload.get("attacker_role", GameTypes.PieceRole.PAWN)))
			var cap_r_name: String = GameTypes.translate_piece_role(int(_current_payload.get("captured_role", GameTypes.PieceRole.PAWN)))
			var sq_str: String = str(_current_payload.get("target_square", ""))
			if sq_str.is_empty() and _current_payload.has("target_coord") and _current_payload["target_coord"] is Vector2i:
				sq_str = GameTypes.coord_to_algebraic(_current_payload["target_coord"])
			_clash_badge_label.text = ("%s × %s • %s" % [atk_r_name, cap_r_name, sq_str]) if not sq_str.is_empty() else ("%s × %s" % [atk_r_name, cap_r_name])
			_clash_badge_panel.visible = true
		else:
			_clash_badge_panel.visible = false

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
				if _auction_summary.has("bonus_seconds") or _current_payload.has("captured_role"):
					var t_fmt: String = TranslationServer.translate("QUIZ_AUCTION_TIME_WINNER")
					_auction_banner_label.text = (t_fmt % [alpha_bid, bravo_bid, winner_short]) if t_fmt != "QUIZ_AUCTION_TIME_WINNER" else (TranslationServer.translate("QUIZ_AUCTION_SUMMARY_WINNER") % [alpha_bid, bravo_bid, winner_short, winning_bid])
				else:
					_auction_banner_label.text = TranslationServer.translate("QUIZ_AUCTION_SUMMARY_WINNER") % [
						alpha_bid, bravo_bid, winner_short, winning_bid
					]
				if auc_style != null:
					auc_style.bg_color = UiStyle.BG_ELEVATED
					auc_style.border_color = UiStyle.BORDER_GOLD
				_auction_banner_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
			else:
				_auction_banner_label.text = TranslationServer.translate("QUIZ_AUCTION_SUMMARY_PASS")
				if auc_style != null:
					auc_style.bg_color = UiStyle.BG_ELEVATED
					auc_style.border_color = UiStyle.BORDER_SUBTLE
				_auction_banner_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)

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
	_render_joker_row()
	_render_tactical_tools_row()
	if _hint_banner_label != null:
		_hint_banner_label.text = _joker_hint_text
		_hint_banner_label.visible = not _joker_hint_text.is_empty()

	if q_type == "multiple_choice":
		if _board_col != null:
			_board_col.visible = false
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
				var is_first_pick: bool = (_double_answer_mode and _double_answer_first_idx == i)
				btn.text = "[%d] %s) %s" % [i + 1, letters[i], str(options[i])]
				btn.disabled = is_locked or is_elim or is_first_pick
				if is_first_pick:
					UiStyle.style_chip_button(btn, true, UiStyle.ACCENT_GOLD, 5, 10, 6)
				else:
					UiStyle.style_secondary_button(btn, 5, 10, 6)
				btn.modulate = Color(0.55, 0.55, 0.55, 0.40) if is_elim else Color.WHITE
			else:
				btn.visible = false
		_refresh_teammate_mc_hints()
	else:
		_mc_container.visible = false
		_input_container.visible = true
		_submit_button.text = TranslationServer.translate("UI_BTN_SUBMIT")
		_submit_button.disabled = is_locked
		_answer_input.editable = not is_locked

		if q_type == "numeric_estimation":
			if _board_col != null:
				_board_col.visible = false
			_mate_side_label.visible = false
			_mini_board.visible = false
			_mini_board.set_interactive(false)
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
			if _board_col != null:
				_board_col.visible = has_fen
			_mini_board.visible = has_fen
			_mini_board.set_interactive(has_fen and not is_locked)
			_mate_side_label.visible = has_fen
			if has_fen:
				var side_key: String = "QUIZ_MATE_SIDE_BLACK" if _mini_board.get_side_to_move() == "b" else "QUIZ_MATE_SIDE_WHITE"
				_mate_side_label.text = "%s • %s" % [
					TranslationServer.translate(side_key),
					TranslationServer.translate("QUIZ_MATE_TAP_HINT"),
				]
			_answer_input.placeholder_text = TranslationServer.translate("QUIZ_INPUT_UCI_PLACEHOLDER")

	_update_card_width()


func _submit_mc_option(option_index: int) -> void:
	if _answered or _time_expired:
		return
	if _double_answer_mode:
		if _double_answer_first_idx < 0:
			_double_answer_first_idx = option_index
			_joker_hint_text = TranslationServer.translate("JOKER_PAWN_PICK_SECOND")
			_render_question()
			return
		if option_index == _double_answer_first_idx:
			return
		var pair: Array[int] = [_double_answer_first_idx, option_index]
		_answered = true
		var elapsed_ms_pair: int = maxi(1, Time.get_ticks_msec() - _opened_msec)
		_render_question()
		answer_submitted.emit(pair, elapsed_ms_pair)
		return
	_answered = true
	var elapsed_ms: int = maxi(1, Time.get_ticks_msec() - _opened_msec)
	_render_question()
	answer_submitted.emit(option_index, elapsed_ms)


func _render_joker_row() -> void:
	if _joker_row == null or _joker_button == null:
		return
	var is_v3_duel: bool = _current_payload.has("captured_role") or not _tactical_tools_state.is_empty()
	if is_v3_duel or (not _can_use_joker and not _joker_active_this_turn):
		_joker_row.visible = false
		return
	_joker_row.visible = true
	var j_name: String = TranslationServer.translate(_get_joker_name_key(_joker_role))
	var is_locked: bool = _answered or _time_expired
	if _joker_active_this_turn:
		_joker_button.visible = false
		if _joker_status_label != null:
			_joker_status_label.text = TranslationServer.translate("JOKER_BTN_ACTIVE_FMT") % j_name
			_joker_status_label.visible = true
	elif _joker_cooldown > 0:
		_joker_button.visible = true
		_joker_button.disabled = true
		_joker_button.text = TranslationServer.translate("JOKER_BTN_CD_FMT") % [j_name, _joker_cooldown]
		if _joker_status_label != null:
			_joker_status_label.visible = false
	else:
		_joker_button.visible = true
		_joker_button.disabled = is_locked or not _can_use_joker
		_joker_button.text = TranslationServer.translate("JOKER_BTN_READY_FMT") % j_name
		if _joker_status_label != null:
			_joker_status_label.visible = false


func _render_tactical_tools_row() -> void:
	if _tactical_tools_row == null:
		return
	var show_tools: bool = (not _tactical_tools_state.is_empty()) and (not _is_final)
	_tactical_tools_row.visible = show_tools
	if not show_tools:
		return
	var norm_state: Dictionary = DoctrineManager.normalize_tactical_tools_state(_tactical_tools_state)
	var tools: Array = norm_state.get("slots", norm_state.get("tools", []))
	var rem: int = int(norm_state.get("remaining_charges", GameTypes.TACTICAL_TOOL_MAX_CHARGES))
	var max_c: int = int(norm_state.get("max_charges", GameTypes.TACTICAL_TOOL_MAX_CHARGES))
	if _tactical_tools_count_lbl != null:
		_tactical_tools_count_lbl.text = "%d/%d" % [rem, max_c]
		_tactical_tools_count_lbl.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD if rem > 0 else UiStyle.TEXT_MUTED)
	var is_locked: bool = _answered or _time_expired
	var is_silenced: bool = bool(norm_state.get("silenced", false))
	if _category_picker_row != null and (is_locked or is_silenced):
		_category_picker_row.visible = false
	for i: int in range(mini(3, _tactical_tool_buttons.size())):
		var btn: Button = _tactical_tool_buttons[i]
		if i >= tools.size():
			btn.visible = false
			continue
		btn.visible = true
		var td: Dictionary = tools[i] as Dictionary
		var hotkey: String = str(td.get("hotkey", ["Q", "W", "E"][i]))
		var name_key: String = str(td.get("name_key", ""))
		var desc_key: String = str(td.get("desc_key", ""))
		var t_name: String = TranslationServer.translate(name_key)
		if t_name == name_key or t_name.is_empty():
			t_name = hotkey
		var t_desc: String = TranslationServer.translate(desc_key)
		btn.tooltip_text = t_desc if t_desc != desc_key else t_name
		var charges_val: int = int(td.get("charges", GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT))
		var is_used: bool = charges_val <= 0
		var server_can_use: bool = bool(td.get("can_use_now", td.get("usable", true)))
		var sealed_tag: String = TranslationServer.translate("TACTICAL_SEALED")
		if sealed_tag == "TACTICAL_SEALED":
			sealed_tag = "Mühürlü"
		btn.text = ("%s\n(%s)" % [t_name, sealed_tag]) if is_used else ("[%s] %s" % [hotkey, t_name])
		btn.disabled = is_locked or is_used or is_silenced or not server_can_use
		if is_used:
			UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 6, 3)
			btn.modulate = Color(0.55, 0.52, 0.48, 0.62)
		elif not btn.disabled:
			UiStyle.style_chip_button(btn, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 6, 3)
			btn.modulate = Color.WHITE
		else:
			UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 6, 3)
			btn.modulate = Color(0.80, 0.78, 0.74, 0.72)


func _refresh_teammate_mc_hints() -> void:
	for row_i: int in range(_mc_hint_rows.size()):
		var row: HBoxContainer = _mc_hint_rows[row_i]
		for ch: Node in row.get_children():
			ch.queue_free()
	for pid: Variant in _teammate_mc_hints.keys():
		var info: Dictionary = _teammate_mc_hints[pid] as Dictionary
		var opt_idx: int = int(info.get("option_index", -1))
		if opt_idx < 0 or opt_idx >= _mc_hint_rows.size():
			continue
		var badge := Label.new()
		badge.text = str(info.get("role_label", ""))
		badge.add_theme_font_size_override("font_size", 10)
		badge.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_mc_hint_rows[opt_idx].add_child(badge)


static func _get_joker_name_key(role_id: int) -> String:
	match role_id:
		GameTypes.PieceRole.BISHOP:
			return "JOKER_BISHOP_NAME"
		GameTypes.PieceRole.KNIGHT:
			return "JOKER_KNIGHT_NAME"
		GameTypes.PieceRole.PAWN:
			return "JOKER_PAWN_NAME"
		GameTypes.PieceRole.ROOK:
			return "JOKER_ROOK_NAME"
		GameTypes.PieceRole.QUEEN:
			return "JOKER_QUEEN_NAME"
	return "JOKER_KNIGHT_NAME"


func trigger_mc_hotkey(idx: int) -> bool:
	if not visible or _answered or _time_expired:
		return false
	if str(_current_payload.get("type", "")) != "multiple_choice":
		return false
	if idx < 0 or idx >= _mc_buttons.size():
		return false
	var btn: Button = _mc_buttons[idx]
	if btn == null or not btn.visible or btn.disabled:
		return false
	btn.emit_signal("pressed")
	return true


func set_fair_play_notice(text: String) -> void:
	_joker_hint_text = text
	if _hint_banner_label != null:
		_hint_banner_label.text = text
		_hint_banner_label.add_theme_color_override("font_color", UiStyle.DANGER.lightened(0.28))
		_hint_banner_label.visible = not text.is_empty()
	_schedule_height_fit()


func lock_for_fair_play(text: String) -> void:
	_answered = true
	_joker_hint_text = text
	_render_question()
	if _hint_banner_label != null:
		_hint_banner_label.text = text
		_hint_banner_label.add_theme_color_override("font_color", UiStyle.DANGER.lightened(0.28))
		_hint_banner_label.visible = true
	if _sent_label != null:
		_sent_label.text = text
		_sent_label.visible = true
	_schedule_height_fit()


func flash_correct_feedback() -> void:
	if _card_panel == null or not is_inside_tree():
		return
	var orig_mod: Color = _card_panel.modulate
	var tw := _card_panel.create_tween()
	tw.tween_property(_card_panel, "modulate", Color(1.12, 1.07, 0.92, 1.0), 0.14)
	tw.tween_property(_card_panel, "modulate", orig_mod, 0.22)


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


func _create_numpad_button(key: String, is_danger: bool) -> Button:
	var btn := Button.new()
	btn.text = key
	btn.custom_minimum_size = Vector2(0, 40)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 18)
	if is_danger:
		UiStyle.style_danger_button(btn, UiStyle.RADIUS_SM, 8, 4)
	else:
		UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 8, 4)
	btn.pressed.connect(func() -> void: press_numpad_key(key))
	return btn


func _get_category_accent_color(category: String) -> Color:
	match category:
		"history":
			return Color(0.86, 0.64, 0.32, 1.0)
		"geography":
			return Color(0.36, 0.72, 0.54, 1.0)
		"science":
			return Color(0.42, 0.68, 0.90, 1.0)
		"culture":
			return Color(0.76, 0.52, 0.82, 1.0)
		"sports":
			return Color(0.86, 0.44, 0.40, 1.0)
		"chess":
			return UiStyle.ACCENT_GOLD
	return UiStyle.TEXT_SECONDARY
