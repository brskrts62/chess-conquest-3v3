class_name MainMenuView
extends Control
## Vertical mobile Main Menu panel for Chess Conquest 3v3 (1080x1920 portrait).
## Provides instant TR/EN/RU switching, Local Match entry, passive Online 3v3 placeholder,
## and a localized How-to-Play modal overlay.

signal local_match_requested
signal online_match_requested
signal locale_selected(locale_code: String)

const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")

var _menu_card: PanelContainer
var _mute_button: Button
var _mute_icon: ChessPieceIcons.SpeakerIconControl
var _mute_label: Label
var _title_label: Label
var _subtitle_label: Label
var _lang_header_label: Label
var _lang_buttons: Dictionary = {}
var _local_match_button: Button
var _online_button: Button
var _howto_button: Button
var _footer_label: Label
var _version_label: Label

var _howto_overlay: Control
var _howto_card: PanelContainer
var _howto_title_label: Label
var _howto_sections: Array[Dictionary] = []
var _howto_close_button: Button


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

	refresh_texts()


func refresh_texts() -> void:
	if _title_label == null:
		return

	_title_label.text = tr("GAME_TITLE")
	_subtitle_label.text = tr("MENU_SUBTITLE")
	_lang_header_label.text = tr("MENU_LANG_LABEL")
	_local_match_button.text = tr("MENU_BTN_LOCAL_MATCH")
	_online_button.text = tr("MENU_BTN_ONLINE_3V3")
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

	_howto_title_label.text = tr("HOWTO_TITLE")
	_howto_close_button.text = tr("UI_BTN_CLOSE")
	for sec: Dictionary in _howto_sections:
		var title_lbl: Label = sec["title_label"]
		var desc_lbl: Label = sec["desc_label"]
		title_lbl.text = tr(str(sec["title_key"]))
		desc_lbl.text = tr(str(sec["desc_key"]))


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.07, 0.08, 0.11, 1.0)
	add_child(bg)
	_apply_full_rect(bg)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 48)
	margin.add_theme_constant_override("margin_bottom", 48)
	add_child(margin)
	_apply_full_rect(margin)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(center)

	_menu_card = PanelContainer.new()
	_menu_card.custom_minimum_size = Vector2(900, 0)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.11, 0.13, 0.18, 0.98)
	card_style.border_color = Color(0.28, 0.36, 0.50, 1.0)
	card_style.set_border_width_all(2)
	card_style.set_corner_radius_all(24)
	card_style.set_content_margin_all(40)
	_menu_card.add_theme_stylebox_override("panel", card_style)
	center.add_child(_menu_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 24)
	_menu_card.add_child(vbox)

	# Top utility row (Mute Toggle)
	var util_row := HBoxContainer.new()
	util_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(util_row)

	_mute_button = Button.new()
	_mute_button.custom_minimum_size = Vector2(220, 56)
	_mute_button.pressed.connect(_on_mute_button_pressed)
	util_row.add_child(_mute_button)

	var mute_hbox := HBoxContainer.new()
	mute_hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mute_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	mute_hbox.add_theme_constant_override("separation", 10)
	mute_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mute_button.add_child(mute_hbox)

	_mute_icon = ChessPieceIcons.SpeakerIconControl.new()
	_mute_icon.custom_minimum_size = Vector2(36, 36)
	mute_hbox.add_child(_mute_icon)

	_mute_label = Label.new()
	_mute_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_label.add_theme_font_size_override("font_size", 22)
	mute_hbox.add_child(_mute_label)

	# Title & Subtitle
	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 64)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 30)
	_subtitle_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.92, 1.0))
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	# Language Selector
	var lang_box := VBoxContainer.new()
	lang_box.add_theme_constant_override("separation", 10)
	vbox.add_child(lang_box)

	_lang_header_label = Label.new()
	_lang_header_label.add_theme_font_size_override("font_size", 24)
	_lang_header_label.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78, 1.0))
	_lang_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lang_box.add_child(_lang_header_label)

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 14)
	lang_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lang_box.add_child(lang_row)

	var lang_labels := {"tr": "TR", "en": "EN", "ru": "RU"}
	for code: String in ["tr", "en", "ru"]:
		var btn := Button.new()
		btn.text = lang_labels[code]
		btn.custom_minimum_size = Vector2(180, 68)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.add_theme_font_size_override("font_size", 28)
		var target_code: String = code
		btn.pressed.connect(func() -> void: _on_lang_button_pressed(target_code))
		lang_row.add_child(btn)
		_lang_buttons[code] = btn

	# Primary Play Button (Local Match)
	_local_match_button = Button.new()
	_local_match_button.custom_minimum_size = Vector2(0, 96)
	_local_match_button.add_theme_font_size_override("font_size", 32)
	_local_match_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_primary_button_style(_local_match_button)
	_local_match_button.pressed.connect(func() -> void: local_match_requested.emit())
	vbox.add_child(_local_match_button)

	# Online 3v3 Lobby Button
	_online_button = Button.new()
	_online_button.custom_minimum_size = Vector2(0, 88)
	_online_button.add_theme_font_size_override("font_size", 30)
	_online_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_secondary_button_style(_online_button)
	_online_button.pressed.connect(func() -> void: online_match_requested.emit())
	vbox.add_child(_online_button)

	# How to Play Button
	_howto_button = Button.new()
	_howto_button.custom_minimum_size = Vector2(0, 80)
	_howto_button.add_theme_font_size_override("font_size", 28)
	_howto_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_howto_button.pressed.connect(_open_howto_modal)
	vbox.add_child(_howto_button)

	# Footer Hint
	_footer_label = Label.new()
	_footer_label.add_theme_font_size_override("font_size", 22)
	_footer_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72, 1.0))
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_footer_label)

	_version_label = Label.new()
	_version_label.text = "v1.0"
	_version_label.add_theme_font_size_override("font_size", 18)
	_version_label.add_theme_color_override("font_color", Color(0.55, 0.62, 0.72, 0.55))
	_version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_version_label.anchor_left = 1.0
	_version_label.anchor_top = 1.0
	_version_label.anchor_right = 1.0
	_version_label.anchor_bottom = 1.0
	_version_label.offset_left = -96.0
	_version_label.offset_top = -40.0
	_version_label.offset_right = -16.0
	_version_label.offset_bottom = -12.0
	add_child(_version_label)


func get_version_text() -> String:
	return _version_label.text if _version_label != null else ""


func _build_howto_overlay() -> void:
	_howto_overlay = Control.new()
	_howto_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_howto_overlay.visible = false
	add_child(_howto_overlay)
	_apply_full_rect(_howto_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.86)
	_howto_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	_howto_overlay.add_child(center)
	_apply_full_rect(center)

	_howto_card = PanelContainer.new()
	_howto_card.custom_minimum_size = Vector2(920, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.20, 0.98)
	style.border_color = Color(0.42, 0.56, 0.80, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(20)
	style.set_content_margin_all(34)
	_howto_card.add_theme_stylebox_override("panel", style)
	center.add_child(_howto_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	_howto_card.add_child(vbox)

	_howto_title_label = Label.new()
	_howto_title_label.add_theme_font_size_override("font_size", 40)
	_howto_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
	_howto_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_howto_title_label)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 680)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 16)
	scroll.add_child(list_vbox)

	var section_keys: Array[Array] = [
		["HOWTO_BOARD_TITLE", "HOWTO_BOARD_DESC"],
		["HOWTO_KING_TITLE", "HOWTO_KING_DESC"],
		["HOWTO_TILES_TITLE", "HOWTO_TILES_DESC"],
		["HOWTO_STARS_TITLE", "HOWTO_STARS_DESC"],
	]
	for pair: Array in section_keys:
		var sec_panel := PanelContainer.new()
		var sec_style := StyleBoxFlat.new()
		sec_style.bg_color = Color(0.16, 0.19, 0.26, 1.0)
		sec_style.set_corner_radius_all(12)
		sec_style.set_content_margin_all(18)
		sec_panel.add_theme_stylebox_override("panel", sec_style)
		list_vbox.add_child(sec_panel)

		var sec_vbox := VBoxContainer.new()
		sec_vbox.add_theme_constant_override("separation", 6)
		sec_panel.add_child(sec_vbox)

		var t_lbl := Label.new()
		t_lbl.add_theme_font_size_override("font_size", 28)
		t_lbl.add_theme_color_override("font_color", Color(0.45, 0.80, 1.0, 1.0))
		t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sec_vbox.add_child(t_lbl)

		var d_lbl := Label.new()
		d_lbl.add_theme_font_size_override("font_size", 24)
		d_lbl.add_theme_color_override("font_color", Color(0.88, 0.90, 0.95, 1.0))
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sec_vbox.add_child(d_lbl)

		_howto_sections.append({
			"title_key": pair[0],
			"desc_key": pair[1],
			"title_label": t_lbl,
			"desc_label": d_lbl,
		})

	_howto_close_button = Button.new()
	_howto_close_button.custom_minimum_size = Vector2(0, 78)
	_howto_close_button.add_theme_font_size_override("font_size", 30)
	_howto_close_button.pressed.connect(func() -> void: _howto_overlay.visible = false)
	vbox.add_child(_howto_close_button)


func _open_howto_modal() -> void:
	refresh_texts()
	_update_card_widths()
	_howto_overlay.visible = true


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


func _update_card_widths() -> void:
	var target_w: float = minf(920.0, maxf(280.0, floorf(size.x * 0.90))) if size.x > 0.0 else 920.0
	if _menu_card != null:
		_menu_card.custom_minimum_size = Vector2(target_w, 0.0)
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
