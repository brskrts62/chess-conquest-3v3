class_name MainMenuView
extends Control
## Responsive Studio Main Menu for LoreConquest (Widescreen 16:9 Desktop & Portrait Mobile).
## Provides instant TR/EN/RU switching, 5 free 3D themes, Local Match, Online 3v3,
## Private Room, and How-to-Play modal.

signal local_match_requested
signal online_match_requested
signal private_room_requested
signal locale_selected(locale_code: String)

const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")

var _menu_card: PanelContainer
var _root_margin: MarginContainer
var _body_grid: GridContainer
var _mute_button: Button
var _mute_icon: ChessPieceIcons.SpeakerIconControl
var _mute_label: Label
var _title_label: Label
var _slogan_label: Label
var _subtitle_label: Label
var _lang_header_label: Label
var _lang_buttons: Dictionary = {}
var _theme_header_label: Label
var _theme_buttons: Dictionary = {}
var _local_match_button: Button
var _online_button: Button
var _private_room_button: Button
var _howto_button: Button
var _footer_label: Label
var _version_label: Label

var _howto_overlay: Control
var _howto_card: PanelContainer
var _howto_title_label: Label
var _howto_sections: Array[Dictionary] = []
var _howto_close_button: Button
var _rules_modal: RulesModal


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_build_howto_overlay()
	resized.connect(_update_card_widths)
	_update_card_widths()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))

	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null:
		if sfx_mgr.has_signal("mute_changed") and not sfx_mgr.is_connected("mute_changed", Callable(self, "_on_mute_changed")):
			sfx_mgr.connect("mute_changed", Callable(self, "_on_mute_changed"))

	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_signal("theme_changed"):
		if not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_changed"))

	refresh_texts()


func refresh_texts() -> void:
	if _title_label == null:
		return

	_title_label.text = tr("GAME_TITLE")
	if _slogan_label != null:
		_slogan_label.text = tr("MENU_SLOGAN")
	_subtitle_label.text = tr("MENU_SUBTITLE")
	_lang_header_label.text = tr("MENU_LANG_LABEL")
	_local_match_button.text = tr("MENU_BTN_LOCAL_MATCH")
	_online_button.text = tr("MENU_BTN_ONLINE_3V3")
	if _private_room_button != null:
		_private_room_button.text = tr("MENU_BTN_PRIVATE_ROOM")
	_howto_button.text = tr("MENU_BTN_HOW_TO_PLAY")
	_footer_label.text = tr("MENU_FOOTER_HINT")

	var muted: bool = false
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("is_muted"):
		muted = bool(sfx_mgr.call("is_muted"))
	if _mute_icon != null:
		_mute_icon.set_muted(muted)
	if _mute_label != null:
		_mute_label.text = tr("UI_BTN_SOUND_OFF" if muted else "UI_BTN_SOUND_ON")

	var active_locale: String = _get_active_locale()
	for code: String in ["tr", "en", "ru"]:
		var btn: Button = _lang_buttons.get(code, null)
		if btn != null:
			_apply_lang_button_style(btn, code == active_locale)

	if _theme_header_label != null:
		_theme_header_label.text = tr("MENU_THEME_LABEL")
	var active_theme: String = _get_active_theme()
	for t_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		var t_btn: Button = _theme_buttons.get(t_id, null)
		if t_btn != null:
			t_btn.text = tr(str(ThemeManagerScript.THEME_NAME_KEYS.get(t_id, t_id)))
			_apply_theme_button_style(t_btn, t_id, t_id == active_theme)

	if _rules_modal != null:
		_rules_modal.refresh_texts()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09, 1.0)
	add_child(bg)
	_apply_full_rect(bg)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	_apply_full_rect(scroll)

	_root_margin = MarginContainer.new()
	_root_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_theme_constant_override("margin_left", 24)
	_root_margin.add_theme_constant_override("margin_right", 24)
	_root_margin.add_theme_constant_override("margin_top", 20)
	_root_margin.add_theme_constant_override("margin_bottom", 20)
	scroll.add_child(_root_margin)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_child(center)

	_menu_card = PanelContainer.new()
	_menu_card.custom_minimum_size = Vector2(940, 0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.10, 0.11, 0.15, 0.98)
	card_style.border_color = Color(0.76, 0.62, 0.30, 0.85)
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(20)
	card_style.content_margin_left = 34
	card_style.content_margin_right = 34
	card_style.content_margin_top = 24
	card_style.content_margin_bottom = 24
	_menu_card.add_theme_stylebox_override("panel", card_style)
	center.add_child(_menu_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_menu_card.add_child(vbox)

	# Top utility row (Mute Toggle)
	var util_row := HBoxContainer.new()
	util_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(util_row)

	_mute_button = Button.new()
	_mute_button.custom_minimum_size = Vector2(180, 44)
	_mute_button.pressed.connect(_on_mute_button_pressed)
	util_row.add_child(_mute_button)

	var mute_hbox := HBoxContainer.new()
	mute_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mute_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mute_hbox.add_theme_constant_override("separation", 8)
	mute_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mute_button.add_child(mute_hbox)

	_mute_icon = ChessPieceIcons.SpeakerIconControl.new()
	_mute_icon.custom_minimum_size = Vector2(28, 28)
	mute_hbox.add_child(_mute_icon)

	_mute_label = Label.new()
	_mute_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_label.add_theme_font_size_override("font_size", 18)
	mute_hbox.add_child(_mute_label)

	# Title, Slogan & Subtitle
	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 52)
	_title_label.add_theme_color_override("font_color", Color(0.96, 0.80, 0.32, 1.0))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	_slogan_label = Label.new()
	_slogan_label.add_theme_font_size_override("font_size", 22)
	_slogan_label.add_theme_color_override("font_color", Color(0.92, 0.86, 0.66, 1.0))
	_slogan_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_slogan_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_slogan_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 18)
	_subtitle_label.add_theme_color_override("font_color", Color(0.70, 0.76, 0.86, 1.0))
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	# Studio 2-Column Body Grid (2 cols on landscape desktop, 1 col on portrait)
	_body_grid = GridContainer.new()
	_body_grid.columns = 2
	_body_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_grid.add_theme_constant_override("h_separation", 24)
	_body_grid.add_theme_constant_override("v_separation", 14)
	vbox.add_child(_body_grid)

	var play_col := VBoxContainer.new()
	play_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_col.add_theme_constant_override("separation", 12)
	_body_grid.add_child(play_col)

	var prefs_col := VBoxContainer.new()
	prefs_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prefs_col.add_theme_constant_override("separation", 14)
	_body_grid.add_child(prefs_col)

	# Primary Play Button (Local Match)
	_local_match_button = Button.new()
	_local_match_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_match_button.custom_minimum_size = Vector2(0, 62)
	_local_match_button.add_theme_font_size_override("font_size", 24)
	_local_match_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_primary_button_style(_local_match_button)
	_local_match_button.pressed.connect(func() -> void: local_match_requested.emit())
	play_col.add_child(_local_match_button)

	# Online Public Lobby Button
	_online_button = Button.new()
	_online_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_button.custom_minimum_size = Vector2(0, 56)
	_online_button.add_theme_font_size_override("font_size", 22)
	_online_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_secondary_button_style(_online_button)
	_online_button.pressed.connect(func() -> void: online_match_requested.emit())
	play_col.add_child(_online_button)

	# Private Room (Invite Friends) Button
	_private_room_button = Button.new()
	_private_room_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_private_room_button.custom_minimum_size = Vector2(0, 54)
	_private_room_button.add_theme_font_size_override("font_size", 21)
	_private_room_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_private_button_style(_private_room_button)
	_private_room_button.pressed.connect(func() -> void: private_room_requested.emit())
	play_col.add_child(_private_room_button)

	# How to Play Button
	_howto_button = Button.new()
	_howto_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_howto_button.custom_minimum_size = Vector2(0, 52)
	_howto_button.add_theme_font_size_override("font_size", 20)
	_howto_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_howto_button.pressed.connect(_open_howto_modal)
	play_col.add_child(_howto_button)

	# Language Selector
	var lang_box := VBoxContainer.new()
	lang_box.add_theme_constant_override("separation", 8)
	prefs_col.add_child(lang_box)

	_lang_header_label = Label.new()
	_lang_header_label.add_theme_font_size_override("font_size", 18)
	_lang_header_label.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84, 1.0))
	_lang_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lang_box.add_child(_lang_header_label)

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 10)
	lang_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lang_box.add_child(lang_row)

	var lang_labels := {"tr": "TR", "en": "EN", "ru": "RU"}
	for code: String in ["tr", "en", "ru"]:
		var btn := Button.new()
		btn.text = lang_labels[code]
		btn.custom_minimum_size = Vector2(80, 48)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 22)
		var target_code: String = code
		btn.pressed.connect(func() -> void: _on_lang_button_pressed(target_code))
		lang_row.add_child(btn)
		_lang_buttons[code] = btn

	# 3D Theme Selector (100% Free & Open)
	var theme_box := VBoxContainer.new()
	theme_box.add_theme_constant_override("separation", 8)
	prefs_col.add_child(theme_box)

	_theme_header_label = Label.new()
	_theme_header_label.add_theme_font_size_override("font_size", 18)
	_theme_header_label.add_theme_color_override("font_color", Color(0.84, 0.78, 0.62, 1.0))
	_theme_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	theme_box.add_child(_theme_header_label)

	var theme_grid := GridContainer.new()
	theme_grid.columns = 2
	theme_grid.add_theme_constant_override("h_separation", 8)
	theme_grid.add_theme_constant_override("v_separation", 8)
	theme_box.add_child(theme_grid)

	for i: int in range(ThemeManagerScript.SUPPORTED_THEMES.size()):
		var t_id: String = ThemeManagerScript.SUPPORTED_THEMES[i]
		var t_btn := Button.new()
		t_btn.custom_minimum_size = Vector2(0, 44)
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.add_theme_font_size_override("font_size", 16)
		t_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var target_theme: String = t_id
		t_btn.pressed.connect(func() -> void: _on_theme_button_pressed(target_theme))
		if i < 4:
			theme_grid.add_child(t_btn)
		else:
			theme_box.add_child(t_btn)
		_theme_buttons[t_id] = t_btn

	# Footer Hint
	_footer_label = Label.new()
	_footer_label.add_theme_font_size_override("font_size", 17)
	_footer_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72, 1.0))
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_footer_label)

	_version_label = Label.new()
	_version_label.text = "v1.7"
	_version_label.add_theme_font_size_override("font_size", 16)
	_version_label.add_theme_color_override("font_color", Color(0.84, 0.74, 0.42, 0.75))
	_version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_version_label.anchor_left = 1.0
	_version_label.anchor_top = 1.0
	_version_label.anchor_right = 1.0
	_version_label.anchor_bottom = 1.0
	_version_label.offset_left = -96.0
	_version_label.offset_top = -36.0
	_version_label.offset_right = -16.0
	_version_label.offset_bottom = -10.0
	add_child(_version_label)


func get_version_text() -> String:
	return _version_label.text if _version_label != null else ""


func get_title_text() -> String:
	return _title_label.text if _title_label != null else ""


func get_slogan_text() -> String:
	return _slogan_label.text if _slogan_label != null else ""


func get_theme_buttons() -> Dictionary:
	return _theme_buttons.duplicate()


func _on_theme_button_pressed(theme_id: String) -> void:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("set_theme"):
		theme_mgr.call("set_theme", theme_id, true)
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("play_tile_select"):
		sfx_mgr.call("play_tile_select")
	refresh_texts()


func _on_theme_changed(_new_theme_id: String) -> void:
	refresh_texts()


func _get_active_theme() -> String:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("get_theme"):
		return str(theme_mgr.call("get_theme"))
	return ThemeManagerScript.DEFAULT_THEME


func _apply_theme_button_style(btn: Button, theme_id: String, is_active: bool) -> void:
	var swatches: Array = ThemeManagerScript.THEME_SWATCHES.get(theme_id, [Color("#3B1C16"), Color("#E0D5C2"), Color("#D8B35E")])
	var accent: Color = swatches[2] if swatches.size() >= 3 else Color(0.85, 0.72, 0.35, 1.0)
	var base_bg: Color = swatches[0] if swatches.size() >= 1 else Color(0.14, 0.16, 0.22, 1.0)

	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(12)
	style.set_border_width_all(3 if is_active else 2)
	if is_active:
		style.bg_color = base_bg.lerp(Color(0.20, 0.28, 0.42, 1.0), 0.35)
		style.border_color = accent
	else:
		style.bg_color = Color(0.14, 0.16, 0.22, 1.0)
		style.border_color = accent.darkened(0.45)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.86, 1.0) if is_active else Color(0.82, 0.86, 0.92, 1.0))


func _build_howto_overlay() -> void:
	_rules_modal = RulesModal.new()
	add_child(_rules_modal)


func _open_howto_modal() -> void:
	if _rules_modal != null:
		_rules_modal.open_modal(0)


func is_howto_open() -> bool:
	return _rules_modal != null and _rules_modal.is_open()


func _on_lang_button_pressed(code: String) -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", code, true)
	else:
		TranslationServer.set_locale(code)
	locale_selected.emit(code)
	refresh_texts()


func _on_locale_changed(_new_locale: String) -> void:
	refresh_texts()


func _on_mute_button_pressed() -> void:
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("toggle_mute"):
		sfx_mgr.call("toggle_mute")
		if sfx_mgr.has_method("play_tile_select"):
			sfx_mgr.call("play_tile_select")


func _on_mute_changed(_is_muted: bool) -> void:
	refresh_texts()


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		return str(locale_mgr.call("get_locale"))
	return TranslationServer.get_locale().split("_")[0].to_lower()


func _apply_lang_button_style(btn: Button, is_active: bool) -> void:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(12)
	style.set_border_width_all(2)
	if is_active:
		style.bg_color = Color(0.20, 0.45, 0.85, 1.0)
		style.border_color = Color(0.50, 0.80, 1.0, 1.0)
	else:
		style.bg_color = Color(0.16, 0.18, 0.24, 1.0)
		style.border_color = Color(0.28, 0.32, 0.42, 1.0)
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	btn.add_theme_stylebox_override("pressed", style)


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


func _apply_secondary_button_style(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.18, 0.38, 0.72, 1.0)
	normal.border_color = Color(0.42, 0.70, 1.0, 1.0)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(14)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.24, 0.46, 0.82, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _apply_private_button_style(btn: Button) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.26, 0.28, 0.62, 1.0)
	normal.border_color = Color(0.60, 0.68, 1.0, 1.0)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(14)

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.32, 0.35, 0.72, 1.0)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _update_card_widths() -> void:
	var is_wide: bool = (size.x <= 0.0 or (size.x >= size.y and size.x >= 720.0))
	var target_w: float = 940.0
	if size.x > 0.0:
		target_w = minf(960.0 if is_wide else 900.0, maxf(260.0, floorf(size.x * 0.90)))
	if _menu_card != null:
		_menu_card.custom_minimum_size = Vector2(target_w, 0.0)
	if _body_grid != null:
		_body_grid.columns = 2 if is_wide else 1
	if _root_margin != null:
		var m_h: int = 24 if is_wide else 14
		var m_v: int = 20 if is_wide else 16
		_root_margin.add_theme_constant_override("margin_left", m_h)
		_root_margin.add_theme_constant_override("margin_right", m_h)
		_root_margin.add_theme_constant_override("margin_top", m_v)
		_root_margin.add_theme_constant_override("margin_bottom", m_v)
	if _howto_card != null:
		_howto_card.custom_minimum_size = Vector2(target_w, 0.0)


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
