class_name RoleSelectView
extends Control
## Pre-match 5-Piece Role Selection screen for LoreConquest (Obsidyen & Antik Altın).
## Desktop 2-column layout (52% Role Cards | 48% Match Settings & Start) over a live 3D board backdrop,
## with a clean single-column scrollable fallback on portrait screens.

signal role_confirmed(selected_role: int)
signal back_requested

const GameTypes = preload("res://scripts/core/game_types.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")

const ROLE_DEFS: Array[Dictionary] = [
	{
		"role": GameTypes.PieceRole.KNIGHT,
		"code": "N",
		"name_key": "DOCTRINE_TACTICIAN_NAME",
		"move_key": "DOCTRINE_TACTICIAN_CREST",
		"skill_key": "DOCTRINE_TACTICIAN_DESC",
	},
	{
		"role": GameTypes.PieceRole.BISHOP,
		"code": "B",
		"name_key": "DOCTRINE_ANALYST_NAME",
		"move_key": "DOCTRINE_ANALYST_CREST",
		"skill_key": "DOCTRINE_ANALYST_DESC",
	},
	{
		"role": GameTypes.PieceRole.ROOK,
		"code": "R",
		"name_key": "DOCTRINE_STRATEGIST_NAME",
		"move_key": "DOCTRINE_STRATEGIST_CREST",
		"skill_key": "DOCTRINE_STRATEGIST_DESC",
	},
	{
		"role": GameTypes.PieceRole.QUEEN,
		"code": "Q",
		"name_key": "DOCTRINE_CHAMPION_NAME",
		"move_key": "DOCTRINE_CHAMPION_CREST",
		"skill_key": "DOCTRINE_CHAMPION_DESC",
	},
	{
		"role": GameTypes.PieceRole.PAWN,
		"code": "P",
		"name_key": "DOCTRINE_OPPORTUNIST_NAME",
		"move_key": "DOCTRINE_OPPORTUNIST_CREST",
		"skill_key": "DOCTRINE_OPPORTUNIST_DESC",
	},
]

var _selected_role: int = GameTypes.PieceRole.KNIGHT
var _hovered_role: int = -1
var _selected_match_settings: Dictionary = GameTypes.get_default_match_settings()

var _backdrop_3d: BoardView3D
var _top_bar: PanelContainer
var _top_right_spacer: Control
var _outer_scroll: ScrollContainer
var _root_margin: MarginContainer
var _columns: BoxContainer
var _roles_panel: PanelContainer
var _settings_panel: PanelContainer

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
var _q_mix_label: Label
var _bot_diff_buttons: Dictionary = {}
var _match_len_buttons: Dictionary = {}
var _timer_preset_buttons: Dictionary = {}
var _team_size_buttons: Dictionary = {}
var _q_mix_buttons: Dictionary = {}


func _ready() -> void:
	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	if not resized.is_connected(_apply_responsive_layout):
		resized.connect(_apply_responsive_layout)
	_apply_responsive_layout()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_signal("theme_changed"):
		if not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_changed"))

	refresh_texts()
	_update_selection_visuals()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _backdrop_3d != null:
		_backdrop_3d.set_render_active(is_visible_in_tree())


func get_selected_role() -> int:
	return _selected_role


func select_role(role_id: int) -> void:
	if role_id in [
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.PAWN,
	]:
		_select_role(role_id)


func get_selected_match_settings() -> Dictionary:
	return _selected_match_settings.duplicate(true)


func set_selected_match_settings(settings: Dictionary) -> void:
	_selected_match_settings = GameTypes.sanitize_match_settings(settings)
	_refresh_settings_visuals()


func refresh_texts() -> void:
	if _title_label == null:
		return

	_back_button.text = tr("UI_BTN_BACK")
	var doc_title: String = tr("DOCTRINE_SELECT_TITLE")
	_title_label.text = doc_title if doc_title != "DOCTRINE_SELECT_TITLE" else tr("ROLE_SELECT_TITLE")
	var doc_sub: String = tr("DOCTRINE_SELECT_SUBTITLE")
	_subtitle_label.text = doc_sub if doc_sub != "DOCTRINE_SELECT_SUBTITLE" else tr("ROLE_SELECT_SUBTITLE")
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
	# Layer 0: Obsidian canvas + live 3D board backdrop + dark translucent scrim
	var bg := ColorRect.new()
	bg.color = UiStyle.BG_CANVAS
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_apply_full_rect(bg)

	_backdrop_3d = BoardView3D.new()
	_backdrop_3d.name = "RoleSelectBackdrop3D"
	add_child(_backdrop_3d)
	_apply_full_rect(_backdrop_3d)
	_backdrop_3d.set_menu_backdrop_mode(true)

	var scrim := ColorRect.new()
	scrim.color = Color(0.043, 0.051, 0.067, 0.72)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	_apply_full_rect(scrim)

	# Root Shell: Slim Top Bar + 2-Column Body
	var shell_vbox := VBoxContainer.new()
	shell_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell_vbox.add_theme_constant_override("separation", 0)
	add_child(shell_vbox)
	_apply_full_rect(shell_vbox)

	# 1. Slim Top Bar
	_top_bar = PanelContainer.new()
	_top_bar.custom_minimum_size = Vector2(0, 52)
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_theme_stylebox_override("panel", UiStyle.make_docked_bar(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, 20, 6))
	shell_vbox.add_child(_top_bar)

	var header_row := HBoxContainer.new()
	header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_theme_constant_override("separation", 12)
	_top_bar.add_child(header_row)

	_back_button = Button.new()
	_back_button.custom_minimum_size = Vector2(0, 32)
	_back_button.clip_text = false
	_back_button.add_theme_font_size_override("font_size", 14)
	UiStyle.style_ghost_button(_back_button, UiStyle.RADIUS_SM, 10, 4)
	_back_button.pressed.connect(func() -> void: back_requested.emit())
	header_row.add_child(_back_button)

	var title_vbox := VBoxContainer.new()
	title_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_vbox.add_theme_constant_override("separation", 1)
	header_row.add_child(title_vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_title_label, false)
	title_vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 12)
	_subtitle_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_vbox.add_child(_subtitle_label)

	_top_right_spacer = Control.new()
	_top_right_spacer.custom_minimum_size = Vector2(90, 0)
	header_row.add_child(_top_right_spacer)

	# 2. Body Area (2-column landscape, 1-column portrait scroll)
	_outer_scroll = ScrollContainer.new()
	_outer_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	shell_vbox.add_child(_outer_scroll)

	_root_margin = MarginContainer.new()
	_root_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_theme_constant_override("margin_left", 20)
	_root_margin.add_theme_constant_override("margin_right", 20)
	_root_margin.add_theme_constant_override("margin_top", 14)
	_root_margin.add_theme_constant_override("margin_bottom", 14)
	_outer_scroll.add_child(_root_margin)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_child(center)

	_columns = BoxContainer.new()
	_columns.vertical = false
	_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_columns.add_theme_constant_override("separation", 16)
	center.add_child(_columns)

	# --- LEFT COLUMN (52%): 5 Piece Role Cards ---
	_roles_panel = PanelContainer.new()
	_roles_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roles_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roles_panel.size_flags_stretch_ratio = 0.52
	UiStyle.apply_crafted_panel(_roles_panel, UiStyle.BORDER_GOLD, UiStyle.RADIUS_MD, 14, 12, true)
	_columns.add_child(_roles_panel)

	var cards_vbox := VBoxContainer.new()
	cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_vbox.add_theme_constant_override("separation", 8)
	_roles_panel.add_child(cards_vbox)

	for def: Dictionary in ROLE_DEFS:
		var role_id: int = int(def["role"])
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 74)
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(func(ev: InputEvent) -> void:
			_on_card_gui_input(ev, role_id)
		)
		card.mouse_entered.connect(func() -> void:
			_hovered_role = role_id
			_update_selection_visuals()
		)
		card.mouse_exited.connect(func() -> void:
			if _hovered_role == role_id:
				_hovered_role = -1
				_update_selection_visuals()
		)
		cards_vbox.add_child(card)

		var hbox := HBoxContainer.new()
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 12)
		card.add_child(hbox)

		var badge_panel := PanelContainer.new()
		badge_panel.custom_minimum_size = Vector2(44, 44)
		badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hbox.add_child(badge_panel)

		var svg_icon := TextureRect.new()
		svg_icon.texture = UiStyle.get_piece_icon(role_id)
		svg_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		svg_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		svg_icon.custom_minimum_size = Vector2(28, 28)
		svg_icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		svg_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		svg_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_panel.add_child(svg_icon)

		var text_vbox := VBoxContainer.new()
		text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vbox.add_theme_constant_override("separation", 2)
		hbox.add_child(text_vbox)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_theme_constant_override("separation", 8)
		text_vbox.add_child(top_line)

		var name_lbl := Label.new()
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_lbl.add_theme_font_size_override("font_size", 15)
		name_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_line.add_child(name_lbl)

		var sel_badge := Label.new()
		sel_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sel_badge.add_theme_font_size_override("font_size", 11)
		sel_badge.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		top_line.add_child(sel_badge)

		var move_lbl := Label.new()
		move_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		move_lbl.add_theme_font_size_override("font_size", 12)
		move_lbl.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		move_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_vbox.add_child(move_lbl)

		var skill_lbl := Label.new()
		skill_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skill_lbl.add_theme_font_size_override("font_size", 12)
		skill_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
		skill_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_vbox.add_child(skill_lbl)

		_role_cards.append({
			"role": role_id,
			"card": card,
			"badge_panel": badge_panel,
			"name_key": def["name_key"],
			"move_key": def["move_key"],
			"skill_key": def["skill_key"],
			"name_label": name_lbl,
			"move_label": move_lbl,
			"skill_label": skill_lbl,
			"badge_label": sel_badge,
		})

	# --- RIGHT COLUMN (48%): Match Settings & Start Match ---
	_settings_panel = PanelContainer.new()
	_settings_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_settings_panel.size_flags_stretch_ratio = 0.48
	UiStyle.apply_crafted_panel(_settings_panel, UiStyle.BORDER_GOLD, UiStyle.RADIUS_MD, 16, 14, true)
	_columns.add_child(_settings_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 10)
	_settings_panel.add_child(right_vbox)

	_build_local_settings_card(right_vbox)

	var right_spacer := Control.new()
	right_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(right_spacer)

	_start_button = Button.new()
	_start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_button.custom_minimum_size = Vector2(0, 48)
	_start_button.clip_text = false
	_start_button.add_theme_font_size_override("font_size", 16)
	UiStyle.style_primary_button(_start_button, 5, 16, 10)
	_start_button.pressed.connect(func() -> void: role_confirmed.emit(_selected_role))
	right_vbox.add_child(_start_button)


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
		var role_id: int = int(card_info["role"])
		var is_selected: bool = (role_id == _selected_role)
		var is_hovered: bool = (role_id == _hovered_role)
		var card: PanelContainer = card_info["card"]
		var badge_panel: PanelContainer = card_info["badge_panel"]
		var badge_lbl: Label = card_info["badge_label"]
		badge_lbl.visible = is_selected

		if is_selected:
			card.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(
					UiStyle.BG_ELEVATED.lerp(UiStyle.ACCENT_GOLD, 0.13),
					UiStyle.ACCENT_GOLD,
					UiStyle.RADIUS_MD,
					2,
					12,
					8
				)
			)
			badge_panel.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_GOLD, 22, 1, 6, 6)
			)
		elif is_hovered:
			card.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_HOVER, UiStyle.RADIUS_MD, 1, 12, 8)
			)
			badge_panel.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_HOVER, 22, 1, 6, 6)
			)
		else:
			card.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_MD, 1, 12, 8)
			)
			badge_panel.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_SUBTLE, 22, 1, 6, 6)
			)
	_refresh_settings_visuals()


func _build_local_settings_card(parent: VBoxContainer) -> void:
	_settings_title_label = Label.new()
	_settings_title_label.add_theme_font_size_override("font_size", 16)
	_settings_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	parent.add_child(_settings_title_label)

	_bot_diff_label = Label.new()
	_bot_diff_label.add_theme_font_size_override("font_size", 13)
	_bot_diff_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	parent.add_child(_bot_diff_label)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	parent.add_child(diff_row)
	for diff_id: int in [GameTypes.BotDifficulty.EASY, GameTypes.BotDifficulty.MEDIUM, GameTypes.BotDifficulty.MASTER]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void: _on_local_setting_changed("bot_difficulty", diff_id))
		diff_row.add_child(b)
		_bot_diff_buttons[diff_id] = b

	_match_len_label = Label.new()
	_match_len_label.add_theme_font_size_override("font_size", 13)
	_match_len_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	parent.add_child(_match_len_label)
	var len_row := HBoxContainer.new()
	len_row.add_theme_constant_override("separation", 6)
	parent.add_child(len_row)
	for tc_id: int in [
		GameTypes.TimeControlPreset.BLITZ_5_0,
		GameTypes.TimeControlPreset.RAPID_10_0,
		GameTypes.TimeControlPreset.CLASSIC_15_10,
	]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(func() -> void: _on_local_setting_changed("time_control", tc_id))
		len_row.add_child(b)
		_match_len_buttons[tc_id] = b

	_timer_preset_label = Label.new()
	_timer_preset_label.add_theme_font_size_override("font_size", 13)
	_timer_preset_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	parent.add_child(_timer_preset_label)
	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 6)
	parent.add_child(timer_row)
	for t_id: int in [GameTypes.QuestionTimerPreset.FAST, GameTypes.QuestionTimerPreset.STANDARD, GameTypes.QuestionTimerPreset.RELAXED]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func() -> void: _on_local_setting_changed("question_timer", t_id))
		timer_row.add_child(b)
		_timer_preset_buttons[t_id] = b

	_team_size_label = Label.new()
	_team_size_label.add_theme_font_size_override("font_size", 13)
	_team_size_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	parent.add_child(_team_size_label)
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 6)
	parent.add_child(size_row)
	for sz: int in [1, 2, 3, 5]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 13)
		var captured_sz: int = sz
		b.pressed.connect(func() -> void: _on_local_setting_changed("team_size", captured_sz))
		size_row.add_child(b)
		_team_size_buttons[sz] = b

	_q_mix_label = Label.new()
	_q_mix_label.add_theme_font_size_override("font_size", 13)
	_q_mix_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	parent.add_child(_q_mix_label)
	var mix_row := HBoxContainer.new()
	mix_row.add_theme_constant_override("separation", 6)
	parent.add_child(mix_row)
	for mix_id: int in [GameTypes.QuestionMixProfile.BALANCED, GameTypes.QuestionMixProfile.PURE_TRIVIA, GameTypes.QuestionMixProfile.CHESS_PRO]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 36)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 12)
		var captured_mix: int = mix_id
		b.pressed.connect(func() -> void: _on_local_setting_changed("question_mix", captured_mix))
		mix_row.add_child(b)
		_q_mix_buttons[mix_id] = b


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
	_match_len_label.text = tr("SETTING_TIME_CONTROL_LABEL")
	_timer_preset_label.text = tr("SETTING_TIMER_LABEL")
	if _team_size_label != null:
		_team_size_label.text = tr("SETTING_FORMAT_LABEL")
	if _q_mix_label != null:
		_q_mix_label.text = tr("SETTING_QMIX_LABEL")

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
		GameTypes.MatchLengthPreset.EPIC_27: "SETTING_LEN_EPIC_27",
	}
	for k: Variant in _match_len_buttons.keys():
		(_match_len_buttons[k] as Button).text = tr(GameTypes.get_time_control_label_key(int(k)))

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
		5: "LOBBY_FORMAT_5V5",
	}
	for k: Variant in _team_size_buttons.keys():
		(_team_size_buttons[k] as Button).text = tr(str(size_keys[int(k)]))

	var mix_keys: Dictionary = {
		GameTypes.QuestionMixProfile.BALANCED: "SETTING_QMIX_BALANCED",
		GameTypes.QuestionMixProfile.PURE_TRIVIA: "SETTING_QMIX_TRIVIA",
		GameTypes.QuestionMixProfile.CHESS_PRO: "SETTING_QMIX_CHESS",
	}
	for k: Variant in _q_mix_buttons.keys():
		(_q_mix_buttons[k] as Button).text = tr(str(mix_keys[int(k)]))


func _refresh_settings_visuals() -> void:
	var cur_diff: int = int(_selected_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM))
	for k: Variant in _bot_diff_buttons.keys():
		_apply_setting_button_style(_bot_diff_buttons[k] as Button, int(k) == cur_diff)
	var cur_len: int = int(_selected_match_settings.get("time_control", GameTypes.TimeControlPreset.RAPID_10_0))
	for k: Variant in _match_len_buttons.keys():
		_apply_setting_button_style(_match_len_buttons[k] as Button, int(k) == cur_len)
	var cur_timer: int = int(_selected_match_settings.get("question_timer", GameTypes.QuestionTimerPreset.STANDARD))
	for k: Variant in _timer_preset_buttons.keys():
		_apply_setting_button_style(_timer_preset_buttons[k] as Button, int(k) == cur_timer)
	var cur_sz: int = int(_selected_match_settings.get("team_size", GameTypes.TEAM_SIZE))
	for k: Variant in _team_size_buttons.keys():
		_apply_setting_button_style(_team_size_buttons[k] as Button, int(k) == cur_sz)
	var cur_mix: int = int(_selected_match_settings.get("question_mix", GameTypes.QuestionMixProfile.BALANCED))
	for k: Variant in _q_mix_buttons.keys():
		_apply_setting_button_style(_q_mix_buttons[k] as Button, int(k) == cur_mix)


func _apply_setting_button_style(btn: Button, is_active: bool) -> void:
	if btn == null:
		return
	UiStyle.style_chip_button(btn, is_active, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 10, 6)


func _apply_responsive_layout() -> void:
	if _root_margin == null or _columns == null:
		return
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	var is_landscape: bool = (vp.x >= vp.y)
	var compact: bool = (vp.x <= 460.0)
	var h_margin: int = 10 if compact else 20
	var v_margin: int = 10 if compact else 14

	_root_margin.add_theme_constant_override("margin_left", h_margin)
	_root_margin.add_theme_constant_override("margin_right", h_margin)
	_root_margin.add_theme_constant_override("margin_top", v_margin)
	_root_margin.add_theme_constant_override("margin_bottom", v_margin)

	if _top_right_spacer != null:
		_top_right_spacer.custom_minimum_size = Vector2(0.0 if compact else 90.0, 0.0)

	_columns.vertical = not is_landscape
	_columns.add_theme_constant_override("separation", 16 if is_landscape else 12)
	if is_landscape:
		var col_w: float = minf(1220.0, maxf(640.0, floorf(vp.x - float(h_margin * 2))))
		var col_h: float = clampf(floorf(vp.y - 84.0), 480.0, 660.0)
		_columns.custom_minimum_size = Vector2(col_w, col_h)
	else:
		var port_w: float = maxf(280.0, floorf(vp.x - float(h_margin * 2)))
		_columns.custom_minimum_size = Vector2(port_w, 0.0)


func _on_locale_changed(_new_locale: String) -> void:
	refresh_texts()


func _on_theme_changed(new_theme_id: String) -> void:
	if _backdrop_3d != null:
		_backdrop_3d.set_board_theme(new_theme_id)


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
