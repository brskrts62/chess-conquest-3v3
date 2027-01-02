class_name MainMenuView
extends Control
## Magazine-cover Lichess-speed Main Menu for LoreConquest v3.1.3.
## Features a living orbiting 3D tournament table backdrop, frosted obsidian top bar
## with original SVG emblem, 3 one-click time control cards (5+0 / 10+0 / 15+10),
## 2 balanced secondary action cards, and compact 5-theme switcher.

signal local_match_requested
signal online_match_requested
signal private_room_requested
signal quick_play_requested(time_control_preset: int)
signal settings_requested
signal locale_selected(locale_code: String)

const GameTypes = preload("res://scripts/core/game_types.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

var _backdrop_3d: BoardView3D
var _vignette_rect: ColorRect

var _top_bar: PanelContainer
var _top_right_bar: HBoxContainer
var _emblem_rect: TextureRect
var _title_label: Label
var _version_label: Label
var _lang_buttons: Dictionary = {}
var _mute_button: Button
var _mute_icon: TextureRect
var _settings_button: Button

var _menu_card: PanelContainer
var _card_vbox: VBoxContainer
var _quick_play_cards: Array[Button] = []
var _local_match_button: Button
var _online_button: Button
var _private_room_button: Button
var _howto_button: Button

var _theme_buttons: Dictionary = {}
var _footer_label: Label
var _rules_modal: RulesModal
var _embedded_portal: bool = false


func set_embedded_portal(enabled: bool) -> void:
	_embedded_portal = enabled
	if _top_bar != null:
		var left_pad: int = 124 if _embedded_portal else 24
		_top_bar.add_theme_stylebox_override("panel", UiStyle.make_docked_bar(Color(0.031, 0.035, 0.047, 0.78), UiStyle.BORDER_SUBTLE, 24, 10))
		var sb := _top_bar.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.content_margin_left = left_pad


func _ready() -> void:
	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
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
	if sfx_mgr != null and sfx_mgr.has_signal("mute_changed"):
		if not sfx_mgr.is_connected("mute_changed", Callable(self, "_on_mute_changed")):
			sfx_mgr.connect("mute_changed", Callable(self, "_on_mute_changed"))

	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_signal("theme_changed"):
		if not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_changed"))

	refresh_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _backdrop_3d != null:
		_backdrop_3d.set_render_active(is_visible_in_tree())


func _tr_fb(key: String, fallback: String) -> String:
	var val: String = tr(key)
	return val if (not val.is_empty() and val != key) else fallback


func refresh_texts() -> void:
	if _title_label == null:
		return
	_title_label.text = _tr_fb("GAME_TITLE", "LoreConquest")
	if _local_match_button != null:
		_local_match_button.text = _tr_fb("MENU_BTN_PRACTICE_BOT", "Botla Pratik")
	if _private_room_button != null:
		_private_room_button.text = _tr_fb("MENU_BTN_PRIVATE_INVITE", "Ozel Oda / Davet Et")
	if _footer_label != null:
		_footer_label.text = _tr_fb("MENU_FOOTER_SUMMARY", "Saf FIDE Satranc  |  Tas Yeme = Bilgi Duellosu  |  Saat Acik Artirmasi")

	var qp_subs: Array[String] = [
		_tr_fb("MENU_QP_BLITZ_SUB", "Hizli Satranc & Keskin Duello"),
		_tr_fb("MENU_QP_RAPID_SUB", "Onerilen  •  Dengeli Arena"),
		_tr_fb("MENU_QP_CLASSIC_SUB", "Derin Strateji & Zaman Artirmasi"),
	]
	var qp_titles: Array[String] = ["5+0  •  Blitz", "10+0  •  Rapid", "15+10  •  Klasik"]
	for i: int in range(mini(_quick_play_cards.size(), 3)):
		var b: Button = _quick_play_cards[i]
		b.text = "%s\n%s" % [qp_titles[i], qp_subs[i]]

	var muted: bool = false
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("is_muted"):
		muted = bool(sfx_mgr.call("is_muted"))
	if _mute_icon != null:
		_mute_icon.texture = UiStyle.get_icon("volume_off" if muted else "volume_on")
	if _mute_button != null:
		_mute_button.tooltip_text = _tr_fb("UI_BTN_SOUND_OFF" if muted else "UI_BTN_SOUND_ON", "Ses")

	var active_locale: String = _get_active_locale()
	for code: String in ["tr", "en", "ru"]:
		var btn: Button = _lang_buttons.get(code, null)
		if btn != null:
			_apply_lang_button_style(btn, code == active_locale)

	var active_theme: String = _get_active_theme()
	for t_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		var t_btn: Button = _theme_buttons.get(t_id, null)
		if t_btn != null:
			t_btn.text = _tr_fb(str(ThemeManagerScript.THEME_NAME_KEYS.get(t_id, t_id)), t_id)
			_apply_theme_button_style(t_btn, t_id == active_theme)

	if _rules_modal != null:
		_rules_modal.refresh_texts()


func _build_ui() -> void:
	# Layer 0: Obsidian canvas fallback
	var bg := ColorRect.new()
	bg.color = UiStyle.BG_CANVAS
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_apply_full_rect(bg)

	# Layer 1: Living orbiting 3D tournament table
	_backdrop_3d = BoardView3D.new()
	_backdrop_3d.name = "MenuBackdrop3D"
	add_child(_backdrop_3d)
	_apply_full_rect(_backdrop_3d)
	_backdrop_3d.set_menu_backdrop_mode(true)

	# Layer 2: Soft frosted dark readability scrim (never swallows clicks)
	_vignette_rect = ColorRect.new()
	_vignette_rect.color = Color(0.043, 0.051, 0.067, 0.56)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette_rect)
	_apply_full_rect(_vignette_rect)

	# Layer 3: Root shell (Slim Top Bar | Centered Quick-Play Grid | Subtle Footer)
	var shell := VBoxContainer.new()
	shell.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shell.add_theme_constant_override("separation", 0)
	add_child(shell)

	# Top slim header bar
	_top_bar = PanelContainer.new()
	_top_bar.custom_minimum_size = Vector2(0, 62)
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_theme_stylebox_override("panel", UiStyle.make_docked_bar(Color(0.043, 0.051, 0.067, 0.72), UiStyle.BORDER_SUBTLE, 24, 10))
	shell.add_child(_top_bar)

	var top_row := HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override("separation", 12)
	_top_bar.add_child(top_row)
	_top_right_bar = top_row

	_emblem_rect = TextureRect.new()
	_emblem_rect.texture = UiStyle.get_icon("emblem")
	_emblem_rect.custom_minimum_size = Vector2(32, 32)
	_emblem_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(_emblem_rect)

	var brand_col := VBoxContainer.new()
	brand_col.add_theme_constant_override("separation", 0)
	brand_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(brand_col)

	_title_label = Label.new()
	_title_label.text = "LoreConquest"
	_title_label.add_theme_font_size_override("font_size", 22)
	_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	UiStyle.apply_display_font(_title_label, false)
	brand_col.add_child(_title_label)

	_version_label = Label.new()
	_version_label.text = "v3.1.3"
	_version_label.add_theme_font_size_override("font_size", 11)
	_version_label.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	brand_col.add_child(_version_label)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(top_spacer)

	# Language pills (TR | EN | RU)
	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 4)
	top_row.add_child(lang_row)
	for code: String in ["tr", "en", "ru"]:
		var c_code: String = code
		var lb := Button.new()
		lb.text = code.to_upper()
		lb.custom_minimum_size = Vector2(38, 30)
		lb.clip_text = false
		lb.add_theme_font_size_override("font_size", 12)
		lb.pressed.connect(func() -> void: _on_lang_pressed(c_code))
		lang_row.add_child(lb)
		_lang_buttons[code] = lb

	# Mute icon button
	_mute_button = Button.new()
	_mute_button.custom_minimum_size = Vector2(36, 32)
	_mute_button.clip_text = false
	UiStyle.style_ghost_button(_mute_button, UiStyle.RADIUS_SM, 6, 6)
	_mute_button.pressed.connect(_on_mute_pressed)
	top_row.add_child(_mute_button)

	_mute_icon = TextureRect.new()
	_mute_icon.texture = UiStyle.get_icon("volume_on")
	_mute_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_mute_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_mute_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 6)
	_mute_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_button.add_child(_mute_icon)

	# Settings icon button
	_settings_button = Button.new()
	_settings_button.custom_minimum_size = Vector2(36, 32)
	_settings_button.clip_text = false
	_settings_button.icon = UiStyle.get_icon("settings")
	_settings_button.expand_icon = true
	UiStyle.style_ghost_button(_settings_button, UiStyle.RADIUS_SM, 6, 6)
	_settings_button.pressed.connect(func() -> void: settings_requested.emit())
	top_row.add_child(_settings_button)

	# Center scrollable stage
	var center_scroll := ScrollContainer.new()
	center_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	center_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(center_scroll)

	var center_wrap := CenterContainer.new()
	center_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_wrap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_scroll.add_child(center_wrap)

	_menu_card = PanelContainer.new()
	_menu_card.custom_minimum_size = Vector2(340, 0)
	UiStyle.apply_crafted_panel(_menu_card, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_MD, 28, 26, false)
	center_wrap.add_child(_menu_card)

	_card_vbox = VBoxContainer.new()
	_card_vbox.name = "CardVBox"
	_card_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_vbox.add_theme_constant_override("separation", 18)
	_menu_card.add_child(_card_vbox)

	# Row 1: 3 Lichess-speed Quick-Play Time Control Cards (5+0 | 10+0 | 15+10)
	var qp_row := BoxContainer.new()
	qp_row.name = "QuickPlayRow"
	qp_row.vertical = false
	qp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qp_row.add_theme_constant_override("separation", 14)
	_card_vbox.add_child(qp_row)

	var qp_presets: Array[int] = [
		GameTypes.TimeControlPreset.BLITZ_5_0,
		GameTypes.TimeControlPreset.RAPID_10_0,
		GameTypes.TimeControlPreset.CLASSIC_15_10,
	]
	_quick_play_cards.clear()
	for idx: int in range(3):
		var preset_id: int = qp_presets[idx]
		var is_recommended: bool = (idx == 1)
		var qb := Button.new()
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.custom_minimum_size = Vector2(0, 108)
		qb.clip_text = false
		qb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		qb.add_theme_font_size_override("font_size", 18)
		if is_recommended:
			UiStyle.style_primary_button(qb, UiStyle.RADIUS_MD, 16, 14)
		else:
			UiStyle.style_secondary_button(qb, UiStyle.RADIUS_MD, 16, 14)
		qb.pressed.connect(func() -> void: quick_play_requested.emit(preset_id))
		qp_row.add_child(qb)
		_quick_play_cards.append(qb)

	# Row 2: 2 balanced secondary action cards (Practice vs Bot | Private Room / Invite)
	var sec_row := BoxContainer.new()
	sec_row.name = "SecondaryRow"
	sec_row.vertical = false
	sec_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sec_row.add_theme_constant_override("separation", 14)
	_card_vbox.add_child(sec_row)

	_local_match_button = Button.new()
	_local_match_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_match_button.custom_minimum_size = Vector2(0, 50)
	_local_match_button.clip_text = false
	_local_match_button.icon = UiStyle.get_icon("bot")
	_local_match_button.expand_icon = true
	_local_match_button.add_theme_font_size_override("font_size", 15)
	UiStyle.style_secondary_button(_local_match_button, UiStyle.RADIUS_SM, 16, 10)
	_local_match_button.pressed.connect(func() -> void: local_match_requested.emit())
	sec_row.add_child(_local_match_button)

	_private_room_button = Button.new()
	_private_room_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_private_room_button.custom_minimum_size = Vector2(0, 50)
	_private_room_button.clip_text = false
	_private_room_button.icon = UiStyle.get_icon("key")
	_private_room_button.expand_icon = true
	_private_room_button.add_theme_font_size_override("font_size", 15)
	UiStyle.style_secondary_button(_private_room_button, UiStyle.RADIUS_SM, 16, 10)
	_private_room_button.pressed.connect(func() -> void: private_room_requested.emit())
	sec_row.add_child(_private_room_button)

	# Hidden compatibility buttons (kept connected for API safety)
	_online_button = Button.new()
	_online_button.visible = false
	_online_button.pressed.connect(func() -> void: online_match_requested.emit())
	_card_vbox.add_child(_online_button)

	_howto_button = Button.new()
	_howto_button.visible = false
	_howto_button.pressed.connect(func() -> void:
		if _rules_modal != null:
			_rules_modal.open_modal(0)
	)
	_card_vbox.add_child(_howto_button)

	# Subtle 5-theme selector strip
	var theme_row := HFlowContainer.new()
	theme_row.name = "ThemeRow"
	theme_row.alignment = FlowContainer.ALIGNMENT_CENTER
	theme_row.add_theme_constant_override("h_separation", 8)
	theme_row.add_theme_constant_override("v_separation", 6)
	_card_vbox.add_child(theme_row)
	_theme_buttons.clear()
	for t_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		var cap_id: String = t_id
		var tb := Button.new()
		tb.custom_minimum_size = Vector2(0, 28)
		tb.clip_text = false
		tb.add_theme_font_size_override("font_size", 11)
		tb.pressed.connect(func() -> void: _on_theme_pressed(cap_id))
		theme_row.add_child(tb)
		_theme_buttons[t_id] = tb

	# Bottom single-line game summary footer
	var footer_panel := PanelContainer.new()
	footer_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var foot_sb := StyleBoxFlat.new()
	foot_sb.bg_color = Color(0.043, 0.051, 0.067, 0.56)
	foot_sb.content_margin_left = 16
	foot_sb.content_margin_right = 16
	foot_sb.content_margin_top = 10
	foot_sb.content_margin_bottom = 12
	footer_panel.add_theme_stylebox_override("panel", foot_sb)
	shell.add_child(footer_panel)

	_footer_label = Label.new()
	_footer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer_label.add_theme_font_size_override("font_size", 12)
	_footer_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_footer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer_panel.add_child(_footer_label)


func _build_howto_overlay() -> void:
	_rules_modal = RulesModal.new()
	_rules_modal.visible = false
	add_child(_rules_modal)


func _update_card_widths() -> void:
	var is_narrow: bool = size.x > 0.0 and size.x < 720.0
	if _top_bar != null:
		_top_bar.custom_minimum_size = Vector2(0, 48 if is_narrow else 62)
		_top_bar.add_theme_stylebox_override("panel", UiStyle.make_docked_bar(Color(0.043, 0.051, 0.067, 0.72), UiStyle.BORDER_SUBTLE, 8 if is_narrow else 24, 6 if is_narrow else 10))
	if _top_right_bar != null:
		_top_right_bar.add_theme_constant_override("separation", 4 if is_narrow else 12)
	if _emblem_rect != null:
		_emblem_rect.custom_minimum_size = Vector2(24, 24) if is_narrow else Vector2(32, 32)
	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", 16 if is_narrow else 22)
	if _version_label != null:
		_version_label.add_theme_font_size_override("font_size", 9 if is_narrow else 11)
	for code: String in ["tr", "en", "ru"]:
		var lb: Button = _lang_buttons.get(code, null)
		if lb != null:
			lb.custom_minimum_size = Vector2(28, 26) if is_narrow else Vector2(38, 30)
			lb.add_theme_font_size_override("font_size", 10 if is_narrow else 12)
	if _mute_button != null:
		_mute_button.custom_minimum_size = Vector2(28, 28) if is_narrow else Vector2(36, 32)
	if _settings_button != null:
		_settings_button.custom_minimum_size = Vector2(28, 28) if is_narrow else Vector2(36, 32)
	if _menu_card != null:
		var target_w: float = clampf(size.x - 16.0, 280.0, 780.0) if size.x > 0.0 else 760.0
		_menu_card.custom_minimum_size = Vector2(target_w, 0)
		UiStyle.apply_crafted_panel(_menu_card, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_MD, 14 if is_narrow else 28, 12 if is_narrow else 26, false)
		if _card_vbox != null:
			_card_vbox.add_theme_constant_override("separation", 10 if is_narrow else 18)
		var qp_row: BoxContainer = _menu_card.find_child("QuickPlayRow", true, false) as BoxContainer
		if qp_row != null:
			qp_row.vertical = is_narrow
			qp_row.add_theme_constant_override("separation", 8 if is_narrow else 14)
		var sec_row: BoxContainer = _menu_card.find_child("SecondaryRow", true, false) as BoxContainer
		if sec_row != null:
			sec_row.vertical = is_narrow
			sec_row.add_theme_constant_override("separation", 8 if is_narrow else 14)
		for qb: Button in _quick_play_cards:
			if qb != null:
				qb.custom_minimum_size = Vector2(0, 50 if is_narrow else 108)
				qb.add_theme_font_size_override("font_size", 13 if is_narrow else 18)
		if _local_match_button != null:
			_local_match_button.custom_minimum_size = Vector2(0, 38 if is_narrow else 50)
			_local_match_button.add_theme_font_size_override("font_size", 13 if is_narrow else 15)
		if _private_room_button != null:
			_private_room_button.custom_minimum_size = Vector2(0, 38 if is_narrow else 50)
			_private_room_button.add_theme_font_size_override("font_size", 13 if is_narrow else 15)
		for t_id: Variant in _theme_buttons.keys():
			var tb: Button = _theme_buttons[t_id] as Button
			if tb != null:
				tb.custom_minimum_size = Vector2(0, 22 if is_narrow else 28)
				tb.add_theme_font_size_override("font_size", 10 if is_narrow else 11)


func get_backdrop_3d() -> BoardView3D:
	return _backdrop_3d


func get_version_text() -> String:
	return _version_label.text if _version_label != null else ""


func get_title_text() -> String:
	return _title_label.text if _title_label != null else ""


func get_slogan_text() -> String:
	return _tr_fb("MENU_SLOGAN", "Kareleri Bilginle Fethet")


func is_howto_open() -> bool:
	return _rules_modal != null and _rules_modal.visible


func get_theme_buttons() -> Dictionary:
	return _theme_buttons.duplicate()


func get_quick_play_buttons() -> Array[Button]:
	return _quick_play_cards.duplicate()


func _apply_lang_button_style(btn: Button, active: bool) -> void:
	if active:
		btn.add_theme_stylebox_override("normal", UiStyle.make_panel(Color(0.773, 0.643, 0.404, 0.16), UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 1, 8, 4))
		btn.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	else:
		UiStyle.style_ghost_button(btn, UiStyle.RADIUS_SM, 8, 4)


func _apply_theme_button_style(btn: Button, active: bool) -> void:
	if active:
		btn.add_theme_stylebox_override("normal", UiStyle.make_panel(Color(0.773, 0.643, 0.404, 0.16), UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 1, 10, 4))
		btn.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	else:
		UiStyle.style_ghost_button(btn, UiStyle.RADIUS_SM, 10, 4)


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		return str(locale_mgr.call("get_locale")).to_lower()
	return TranslationServer.get_locale().substr(0, 2).to_lower()


func _get_active_theme() -> String:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("get_theme"):
		return str(theme_mgr.call("get_theme"))
	return ThemeManagerScript.DEFAULT_THEME


func _on_lang_pressed(code: String) -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", code)
	else:
		TranslationServer.set_locale(code)
	locale_selected.emit(code)
	refresh_texts()


func _on_mute_pressed() -> void:
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("toggle_mute"):
		sfx_mgr.call("toggle_mute")
	refresh_texts()


func _on_theme_pressed(theme_id: String) -> void:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("set_theme"):
		theme_mgr.call("set_theme", theme_id)
	if _backdrop_3d != null:
		_backdrop_3d.set_board_theme(theme_id)
	refresh_texts()


func _on_locale_changed(_loc: String) -> void:
	refresh_texts()


func _on_mute_changed(_muted: bool) -> void:
	refresh_texts()


func _on_theme_changed(theme_id: String) -> void:
	if _backdrop_3d != null:
		_backdrop_3d.set_board_theme(theme_id)
	refresh_texts()


func _apply_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0
