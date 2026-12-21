class_name RoleSelectView
extends Control
## Pre-match 5-Piece Role Selection screen for Chess Conquest 3v3 (1080x1920 portrait).
## Player chooses one of Knight, Rook, Bishop, Queen, or Pawn as Alpha Player 1.

signal role_confirmed(selected_role: int)
signal back_requested

const GameTypes = preload("res://scripts/core/game_types.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")

const ROLE_DEFS: Array[Dictionary] = [
	{
		"role": GameTypes.PieceRole.KNIGHT,
		"code": "N",
		"name_key": "PIECE_KNIGHT_NAME",
		"move_key": "ROLE_KNIGHT_MOVE",
		"skill_key": "ROLE_KNIGHT_SKILL",
	},
	{
		"role": GameTypes.PieceRole.ROOK,
		"code": "R",
		"name_key": "PIECE_ROOK_NAME",
		"move_key": "ROLE_ROOK_MOVE",
		"skill_key": "ROLE_ROOK_SKILL",
	},
	{
		"role": GameTypes.PieceRole.BISHOP,
		"code": "B",
		"name_key": "PIECE_BISHOP_NAME",
		"move_key": "ROLE_BISHOP_MOVE",
		"skill_key": "ROLE_BISHOP_SKILL",
	},
	{
		"role": GameTypes.PieceRole.QUEEN,
		"code": "Q",
		"name_key": "PIECE_QUEEN_NAME",
		"move_key": "ROLE_QUEEN_MOVE",
		"skill_key": "ROLE_QUEEN_SKILL",
	},
	{
		"role": GameTypes.PieceRole.PAWN,
		"code": "P",
		"name_key": "PIECE_PAWN_NAME",
		"move_key": "ROLE_PAWN_MOVE",
		"skill_key": "ROLE_PAWN_SKILL",
	},
]

var _selected_role: int = GameTypes.PieceRole.KNIGHT
var _selected_match_settings: Dictionary = GameTypes.get_default_match_settings()
var _back_button: Button
var _title_label: Label
var _subtitle_label: Label
var _start_button: Button
var _role_cards: Array[Dictionary] = []
var _settings_title_label: Label
var _bot_diff_label: Label
var _match_len_label: Label
var _timer_preset_label: Label
var _team_size_label: Label
var _bot_diff_buttons: Dictionary = {}
var _match_len_buttons: Dictionary = {}
var _timer_preset_buttons: Dictionary = {}
var _team_size_buttons: Dictionary = {}


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))

	refresh_texts()
	_update_selection_visuals()


func get_selected_role() -> int:
	return _selected_role


func get_selected_match_settings() -> Dictionary:
	return _selected_match_settings.duplicate(true)


func set_selected_match_settings(settings: Dictionary) -> void:
	_selected_match_settings = GameTypes.sanitize_match_settings(settings)
	_refresh_settings_visuals()


func refresh_texts() -> void:
	if _title_label == null:
		return

	_back_button.text = tr("UI_BTN_BACK")
	_title_label.text = tr("ROLE_SELECT_TITLE")
	_subtitle_label.text = tr("ROLE_SELECT_SUBTITLE")
	_start_button.text = tr("ROLE_BTN_START_MATCH")

	for card_info: Dictionary in _role_cards:
		var name_lbl: Label = card_info["name_label"]
		var move_lbl: Label = card_info["move_label"]
		var skill_lbl: Label = card_info["skill_label"]
		var badge_lbl: Label = card_info["badge_label"]
		name_lbl.text = tr(str(card_info["name_key"]))
		move_lbl.text = tr(str(card_info["move_key"]))
		skill_lbl.text = tr(str(card_info["skill_key"]))
		badge_lbl.text = tr("ROLE_SELECTED_BADGE")

	_refresh_settings_texts()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09, 1.0)
	add_child(bg)
	_apply_full_rect(bg)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)
	_apply_full_rect(margin)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(center)

	var studio_card := PanelContainer.new()
	studio_card.custom_minimum_size = Vector2(960, 0)
	studio_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	studio_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sc_style := StyleBoxFlat.new()
	sc_style.bg_color = Color(0.10, 0.11, 0.15, 0.98)
	sc_style.border_color = Color(0.76, 0.62, 0.30, 0.80)
	sc_style.set_border_width_all(2)
	sc_style.set_corner_radius_all(18)
	sc_style.set_content_margin_all(22)
	studio_card.add_theme_stylebox_override("panel", sc_style)
	center.add_child(studio_card)
	resized.connect(func() -> void:
		var target_w: float = minf(1020.0, maxf(280.0, floorf(size.x - 48.0))) if size.x > 0.0 else 960.0
		var target_h: float = maxf(300.0, floorf(size.y - 40.0)) if size.y > 0.0 else 640.0
		studio_card.custom_minimum_size = Vector2(target_w, target_h)
	)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	studio_card.add_child(root_vbox)

	# Header Row
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header_row)

	_back_button = Button.new()
	_back_button.custom_minimum_size = Vector2(150, 72)
	_back_button.add_theme_font_size_override("font_size", 26)
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	header_row.add_child(_back_button)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 38)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_row.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 24)
	_subtitle_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94, 1.0))
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root_vbox.add_child(_subtitle_label)

	# Scrollable Role Cards
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(scroll)

	var cards_vbox := VBoxContainer.new()
	cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_vbox.add_theme_constant_override("separation", 14)
	scroll.add_child(cards_vbox)

	for def: Dictionary in ROLE_DEFS:
		var role_id: int = int(def["role"])
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.gui_input.connect(func(ev: InputEvent) -> void:
			_on_card_gui_input(ev, role_id)
		)
		cards_vbox.add_child(card)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 18)
		card.add_child(hbox)

		# Left Piece Code Badge
		var badge_panel := PanelContainer.new()
		badge_panel.custom_minimum_size = Vector2(88, 88)
		badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var b_style := StyleBoxFlat.new()
		b_style.bg_color = Color(0.16, 0.44, 0.88, 1.0)
		b_style.border_color = Color(0.85, 0.92, 1.0, 0.9)
		b_style.set_border_width_all(2)
		b_style.set_corner_radius_all(44)
		badge_panel.add_theme_stylebox_override("panel", b_style)
		hbox.add_child(badge_panel)

		var piece_icon := ChessPieceIcons.PieceIconControl.new()
		piece_icon.custom_minimum_size = Vector2(72, 72)
		piece_icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		piece_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		piece_icon.configure(
			ChessPieceIcons.role_to_kind(role_id),
			Color(0.98, 0.99, 1.0, 1.0),
			Color(0.08, 0.12, 0.20, 0.96)
		)
		badge_panel.add_child(piece_icon)

		# Center Text Column
		var text_vbox := VBoxContainer.new()
		text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vbox.add_theme_constant_override("separation", 6)
		hbox.add_child(text_vbox)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_theme_constant_override("separation", 10)
		text_vbox.add_child(top_line)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 32)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_line.add_child(name_lbl)

		var sel_badge := Label.new()
		sel_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sel_badge.add_theme_font_size_override("font_size", 22)
		sel_badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
		top_line.add_child(sel_badge)

		var move_lbl := Label.new()
		move_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		move_lbl.add_theme_font_size_override("font_size", 23)
		move_lbl.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0, 1.0))
		move_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_vbox.add_child(move_lbl)

		var skill_lbl := Label.new()
		skill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skill_lbl.add_theme_font_size_override("font_size", 22)
		skill_lbl.add_theme_color_override("font_color", Color(0.86, 0.89, 0.94, 1.0))
		skill_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_vbox.add_child(skill_lbl)

		_role_cards.append({
			"role": role_id,
			"card": card,
			"name_key": def["name_key"],
			"move_key": def["move_key"],
			"skill_key": def["skill_key"],
			"name_label": name_lbl,
			"move_label": move_lbl,
			"skill_label": skill_lbl,
			"badge_label": sel_badge,
		})

	# Compact Match Settings Card
	_build_local_settings_card(root_vbox)

	# Bottom Start Match Button
	_start_button = Button.new()
	_start_button.custom_minimum_size = Vector2(0, 88)
	_start_button.add_theme_font_size_override("font_size", 32)
	_apply_primary_button_style(_start_button)
	_start_button.pressed.connect(func() -> void: role_confirmed.emit(_selected_role))
	root_vbox.add_child(_start_button)


func _on_card_gui_input(event: InputEvent, role_id: int) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_select_role(role_id)
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event as InputEventScreenTouch
		if st.pressed:
			_select_role(role_id)


func _select_role(role_id: int) -> void:
	_selected_role = role_id
	_update_selection_visuals()
	var sfx: Node = get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method("play_tile_select"):
		sfx.call("play_tile_select")


func _update_selection_visuals() -> void:
	for card_info: Dictionary in _role_cards:
		var is_selected: bool = int(card_info["role"]) == _selected_role
		var card: PanelContainer = card_info["card"]
		var badge_lbl: Label = card_info["badge_label"]
		badge_lbl.visible = is_selected

		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(16)
		style.set_content_margin_all(18)
		if is_selected:
			style.bg_color = Color(0.15, 0.22, 0.34, 1.0)
			style.border_color = Color(1.0, 0.84, 0.25, 1.0)
			style.set_border_width_all(3)
		else:
			style.bg_color = Color(0.11, 0.13, 0.18, 0.96)
			style.border_color = Color(0.24, 0.28, 0.38, 1.0)
			style.set_border_width_all(2)
		card.add_theme_stylebox_override("panel", style)
	_refresh_settings_visuals()


func _build_local_settings_card(parent: VBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.13, 0.18, 0.96)
	st.border_color = Color(0.24, 0.30, 0.42, 1.0)
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", st)
	parent.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	_settings_title_label = Label.new()
	_settings_title_label.add_theme_font_size_override("font_size", 20)
	_settings_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28, 1.0))
	vbox.add_child(_settings_title_label)

	_bot_diff_label = Label.new()
	_bot_diff_label.add_theme_font_size_override("font_size", 17)
	vbox.add_child(_bot_diff_label)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	vbox.add_child(diff_row)
	for diff_id: int in [GameTypes.BotDifficulty.EASY, GameTypes.BotDifficulty.MEDIUM, GameTypes.BotDifficulty.MASTER]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: _on_local_setting_changed("bot_difficulty", diff_id))
		diff_row.add_child(b)
		_bot_diff_buttons[diff_id] = b

	_match_len_label = Label.new()
	_match_len_label.add_theme_font_size_override("font_size", 17)
	vbox.add_child(_match_len_label)
	var len_row := HBoxContainer.new()
	len_row.add_theme_constant_override("separation", 6)
	vbox.add_child(len_row)
	for len_id: int in [GameTypes.MatchLengthPreset.FAST_11, GameTypes.MatchLengthPreset.STANDARD_19]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: _on_local_setting_changed("match_length", len_id))
		len_row.add_child(b)
		_match_len_buttons[len_id] = b

	_timer_preset_label = Label.new()
	_timer_preset_label.add_theme_font_size_override("font_size", 17)
	vbox.add_child(_timer_preset_label)
	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 6)
	vbox.add_child(timer_row)
	for t_id: int in [GameTypes.QuestionTimerPreset.FAST, GameTypes.QuestionTimerPreset.STANDARD, GameTypes.QuestionTimerPreset.RELAXED]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: _on_local_setting_changed("question_timer", t_id))
		timer_row.add_child(b)
		_timer_preset_buttons[t_id] = b

	_team_size_label = Label.new()
	_team_size_label.add_theme_font_size_override("font_size", 17)
	vbox.add_child(_team_size_label)
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	vbox.add_child(size_row)
	for sz: int in [1, 2, 3]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 42)
		b.add_theme_font_size_override("font_size", 18)
		var captured_sz: int = sz
		b.pressed.connect(func() -> void: _on_local_setting_changed("team_size", captured_sz))
		size_row.add_child(b)
		_team_size_buttons[sz] = b


func _on_local_setting_changed(key: String, val: int) -> void:
	var updated: Dictionary = _selected_match_settings.duplicate(true)
	updated[key] = val
	_selected_match_settings = GameTypes.sanitize_match_settings(updated)
	_refresh_settings_visuals()


func _refresh_settings_texts() -> void:
	if _settings_title_label == null:
		return
	_settings_title_label.text = tr("LOBBY_SETTINGS_TITLE")
	_bot_diff_label.text = tr("SETTING_BOT_DIFF_LABEL")
	_match_len_label.text = tr("SETTING_MATCH_LEN_LABEL")
	_timer_preset_label.text = tr("SETTING_TIMER_LABEL")
	if _team_size_label != null:
		_team_size_label.text = tr("SETTING_FORMAT_LABEL")

	var diff_keys: Dictionary = {
		GameTypes.BotDifficulty.EASY: "SETTING_BOT_EASY",
		GameTypes.BotDifficulty.MEDIUM: "SETTING_BOT_MEDIUM",
		GameTypes.BotDifficulty.MASTER: "SETTING_BOT_MASTER",
	}
	for k: Variant in _bot_diff_buttons.keys():
		(_bot_diff_buttons[k] as Button).text = tr(str(diff_keys[int(k)]))

	var len_keys: Dictionary = {
		GameTypes.MatchLengthPreset.FAST_11: "SETTING_LEN_FAST_11",
		GameTypes.MatchLengthPreset.STANDARD_19: "SETTING_LEN_STANDARD_19",
	}
	for k: Variant in _match_len_buttons.keys():
		(_match_len_buttons[k] as Button).text = tr(str(len_keys[int(k)]))

	var timer_keys: Dictionary = {
		GameTypes.QuestionTimerPreset.FAST: "SETTING_TIMER_FAST",
		GameTypes.QuestionTimerPreset.STANDARD: "SETTING_TIMER_STANDARD",
		GameTypes.QuestionTimerPreset.RELAXED: "SETTING_TIMER_RELAXED",
	}
	for k: Variant in _timer_preset_buttons.keys():
		(_timer_preset_buttons[k] as Button).text = tr(str(timer_keys[int(k)]))

	var size_keys: Dictionary = {
		1: "LOBBY_FORMAT_1V1",
		2: "LOBBY_FORMAT_2V2",
		3: "LOBBY_FORMAT_3V3",
	}
	for k: Variant in _team_size_buttons.keys():
		(_team_size_buttons[k] as Button).text = tr(str(size_keys[int(k)]))


func _refresh_settings_visuals() -> void:
	var cur_diff: int = int(_selected_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM))
	for k: Variant in _bot_diff_buttons.keys():
		_apply_setting_button_style(_bot_diff_buttons[k] as Button, int(k) == cur_diff)
	var cur_len: int = int(_selected_match_settings.get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
	for k: Variant in _match_len_buttons.keys():
		_apply_setting_button_style(_match_len_buttons[k] as Button, int(k) == cur_len)
	var cur_timer: int = int(_selected_match_settings.get("question_timer", GameTypes.QuestionTimerPreset.STANDARD))
	for k: Variant in _timer_preset_buttons.keys():
		_apply_setting_button_style(_timer_preset_buttons[k] as Button, int(k) == cur_timer)
	var cur_sz: int = int(_selected_match_settings.get("team_size", GameTypes.TEAM_SIZE))
	for k: Variant in _team_size_buttons.keys():
		_apply_setting_button_style(_team_size_buttons[k] as Button, int(k) == cur_sz)


func _apply_setting_button_style(btn: Button, is_active: bool) -> void:
	if btn == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.20, 0.42, 0.76, 1.0) if is_active else Color(0.14, 0.16, 0.22, 1.0)
	sb.border_color = Color(1.0, 0.84, 0.25, 1.0) if is_active else Color(0.28, 0.34, 0.44, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	btn.add_theme_stylebox_override("normal", sb)
	var hover := sb.duplicate() as StyleBoxFlat
	hover.bg_color = sb.bg_color.lightened(0.08)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _on_locale_changed(_new_locale: String) -> void:
	refresh_texts()


func _apply_primary_button_style(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.16, 0.54, 0.34, 1.0)
	normal.border_color = Color(0.32, 0.88, 0.56, 1.0)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(14)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.20, 0.64, 0.40, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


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
