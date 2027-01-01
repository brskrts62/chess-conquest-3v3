class_name MainMenuView
extends Control
## Studio Main Menu for LoreConquest (Obsidyen & Antik Altın).
## Features a live 3D chessboard backdrop, soft gradient vignette, left studio column,
## minimal top-right TR|EN|RU + sound controls, and compact 5-theme switcher.

signal local_match_requested
signal online_match_requested
signal private_room_requested
signal locale_selected(locale_code: String)

const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

var _backdrop_3d: BoardView3D
var _vignette_rect: TextureRect
var _vignette_gradient: Gradient

var _menu_card: PanelContainer
var _column_margin: MarginContainer
var _column_vbox: VBoxContainer
var _brand_accent: ColorRect
var _title_label: Label
var _slogan_label: Label

var _local_match_button: Button
var _online_button: Button
var _private_room_button: Button
var _howto_button: Button

var _theme_grid: GridContainer
var _theme_buttons: Dictionary = {}

var _top_right_bar: HBoxContainer
var _lang_buttons: Dictionary = {}
var _mute_button: Button
var _mute_icon: ChessPieceIcons.SpeakerIconControl

var _version_label: Label
var _rules_modal: RulesModal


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
	if sfx_mgr != null:
		if sfx_mgr.has_signal("mute_changed") and not sfx_mgr.is_connected("mute_changed", Callable(self, "_on_mute_changed")):
			sfx_mgr.connect("mute_changed", Callable(self, "_on_mute_changed"))

	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_signal("theme_changed"):
		if not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_changed"))

	refresh_texts()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _backdrop_3d != null:
		_backdrop_3d.set_render_active(is_visible_in_tree())


func refresh_texts() -> void:
	if _title_label == null:
		return

	_title_label.text = tr("GAME_TITLE")
	if _slogan_label != null:
		_slogan_label.text = tr("MENU_SLOGAN")
	_local_match_button.text = tr("MENU_BTN_LOCAL_MATCH")
	_online_button.text = tr("MENU_BTN_ONLINE_3V3")
	if _private_room_button != null:
		_private_room_button.text = tr("MENU_BTN_PRIVATE_ROOM")
	_howto_button.text = tr("MENU_BTN_HOW_TO_PLAY")

	var muted: bool = false
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("is_muted"):
		muted = bool(sfx_mgr.call("is_muted"))
	if _mute_icon != null:
		_mute_icon.set_muted(muted)
	if _mute_button != null:
		_mute_button.tooltip_text = tr("UI_BTN_SOUND_OFF" if muted else "UI_BTN_SOUND_ON")

	var active_locale: String = _get_active_locale()
	for code: String in ["tr", "en", "ru"]:
		var btn: Button = _lang_buttons.get(code, null)
		if btn != null:
			_apply_lang_button_style(btn, code == active_locale)

	var active_theme: String = _get_active_theme()
	for t_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		var t_btn: Button = _theme_buttons.get(t_id, null)
		if t_btn != null:
			t_btn.text = tr(str(ThemeManagerScript.THEME_NAME_KEYS.get(t_id, t_id)))
			_apply_theme_button_style(t_btn, t_id, t_id == active_theme)

	if _rules_modal != null:
		_rules_modal.refresh_texts()


func _build_ui() -> void:
	# Layer 0: Obsidian canvas fallback
	var bg := ColorRect.new()
	bg.color = UiStyle.BG_CANVAS
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_apply_full_rect(bg)

	# Layer 1: Live 3D chessboard backdrop
	_backdrop_3d = BoardView3D.new()
	_backdrop_3d.name = "MenuBackdrop3D"
	add_child(_backdrop_3d)
	_apply_full_rect(_backdrop_3d)
	_backdrop_3d.set_menu_backdrop_mode(true)

	# Layer 2: Soft dark left-to-right gradient vignette for readability
	_vignette_gradient = Gradient.new()
	_vignette_gradient.offsets = PackedFloat32Array([0.0, 0.36, 0.62, 1.0])
	_vignette_gradient.colors = PackedColorArray([
		Color(0.067, 0.063, 0.059, 0.96),
		Color(0.067, 0.063, 0.059, 0.88),
		Color(0.067, 0.063, 0.059, 0.36),
		Color(0.067, 0.063, 0.059, 0.10),
	])
	var grad_tex := GradientTexture2D.new()
	grad_tex.gradient = _vignette_gradient
	grad_tex.width = 256
	grad_tex.height = 16
	grad_tex.fill_from = Vector2(0.0, 0.5)
	grad_tex.fill_to = Vector2(1.0, 0.5)

	_vignette_rect = TextureRect.new()
	_vignette_rect.texture = grad_tex
	_vignette_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette_rect.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_vignette_rect)
	_apply_full_rect(_vignette_rect)

	# Layer 3: Left Studio Column (anchored left, full height)
	_menu_card = PanelContainer.new()
	_menu_card.anchor_left = 0.0
	_menu_card.anchor_top = 0.0
	_menu_card.anchor_right = 0.0
	_menu_card.anchor_bottom = 1.0
	_menu_card.offset_left = 0.0
	_menu_card.offset_top = 0.0
	_menu_card.offset_right = 460.0
	_menu_card.offset_bottom = 0.0
	_menu_card.custom_minimum_size = Vector2(440, 0)
	var col_sb := StyleBoxFlat.new()
	col_sb.bg_color = Color(0.067, 0.063, 0.059, 0.62)
	col_sb.border_color = UiStyle.BORDER_SUBTLE
	col_sb.border_width_left = 0
	col_sb.border_width_top = 0
	col_sb.border_width_bottom = 0
	col_sb.border_width_right = 1
	_menu_card.add_theme_stylebox_override("panel", col_sb)
	add_child(_menu_card)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu_card.add_child(scroll)

	_column_margin = MarginContainer.new()
	_column_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column_margin.add_theme_constant_override("margin_left", 36)
	_column_margin.add_theme_constant_override("margin_right", 32)
	_column_margin.add_theme_constant_override("margin_top", 34)
	_column_margin.add_theme_constant_override("margin_bottom", 26)
	scroll.add_child(_column_margin)

	_column_vbox = VBoxContainer.new()
	_column_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_column_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_column_vbox.add_theme_constant_override("separation", 18)
	_column_margin.add_child(_column_vbox)

	# Brand Header
	var header_box := VBoxContainer.new()
	header_box.add_theme_constant_override("separation", 8)
	_column_vbox.add_child(header_box)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 42)
	_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_title_label, false)
	header_box.add_child(_title_label)

	var brand_div := UiStyle.make_diamond_divider(UiStyle.ACCENT_GOLD, 10.0)
	header_box.add_child(brand_div)

	_brand_accent = ColorRect.new()
	_brand_accent.color = UiStyle.ACCENT_GOLD
	_brand_accent.custom_minimum_size = Vector2(44, 2)
	_brand_accent.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_brand_accent.visible = false
	header_box.add_child(_brand_accent)

	_slogan_label = Label.new()
	_slogan_label.add_theme_font_size_override("font_size", 15)
	_slogan_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_slogan_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_slogan_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_box.add_child(_slogan_label)

	# Play Mode Buttons
	var modes_box := VBoxContainer.new()
	modes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	modes_box.add_theme_constant_override("separation", 10)
	_column_vbox.add_child(modes_box)

	_local_match_button = Button.new()
	_local_match_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_local_match_button.custom_minimum_size = Vector2(0, 48)
	_local_match_button.add_theme_font_size_override("font_size", 17)
	_local_match_button.clip_text = false
	_local_match_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_primary_button(_local_match_button, 5, 16, 10)
	_local_match_button.pressed.connect(func() -> void: local_match_requested.emit())
	modes_box.add_child(_local_match_button)

	_online_button = Button.new()
	_online_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_button.custom_minimum_size = Vector2(0, 44)
	_online_button.add_theme_font_size_override("font_size", 16)
	_online_button.clip_text = false
	_online_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_online_button, 5, 14, 8)
	_online_button.pressed.connect(func() -> void: online_match_requested.emit())
	modes_box.add_child(_online_button)

	_private_room_button = Button.new()
	_private_room_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_private_room_button.custom_minimum_size = Vector2(0, 44)
	_private_room_button.add_theme_font_size_override("font_size", 16)
	_private_room_button.clip_text = false
	_private_room_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_private_room_button, 5, 14, 8)
	_private_room_button.pressed.connect(func() -> void: private_room_requested.emit())
	modes_box.add_child(_private_room_button)

	_howto_button = Button.new()
	_howto_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_howto_button.custom_minimum_size = Vector2(0, 34)
	_howto_button.add_theme_font_size_override("font_size", 14)
	_howto_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_howto_button.clip_text = false
	UiStyle.style_ghost_button(_howto_button, 4, 4, 4)
	_howto_button.pressed.connect(_open_howto_modal)
	modes_box.add_child(_howto_button)

	# Flexible spacer pushes compact theme switcher toward bottom of left column
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, 8)
	_column_vbox.add_child(spacer)

	# Compact 5-Theme Selector
	var theme_box := VBoxContainer.new()
	theme_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	theme_box.add_theme_constant_override("separation", 6)
	_column_vbox.add_child(theme_box)

	_theme_grid = GridContainer.new()
	_theme_grid.columns = 2
	_theme_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_theme_grid.add_theme_constant_override("h_separation", 6)
	_theme_grid.add_theme_constant_override("v_separation", 6)
	theme_box.add_child(_theme_grid)

	for i: int in range(ThemeManagerScript.SUPPORTED_THEMES.size()):
		var t_id: String = ThemeManagerScript.SUPPORTED_THEMES[i]
		var t_btn := Button.new()
		t_btn.custom_minimum_size = Vector2(0, 34)
		t_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t_btn.add_theme_font_size_override("font_size", 13)
		t_btn.clip_text = false
		t_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var target_theme: String = t_id
		t_btn.pressed.connect(func() -> void: _on_theme_button_pressed(target_theme))
		if i < 4:
			_theme_grid.add_child(t_btn)
		else:
			theme_box.add_child(t_btn)
		_theme_buttons[t_id] = t_btn

	# Layer 4 & 5: Safe-margin Overlay for Top-Right Controls and Bottom-Right Version Label
	var overlay_margin := MarginContainer.new()
	overlay_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_margin.add_theme_constant_override("margin_left", 24)
	overlay_margin.add_theme_constant_override("margin_right", 24)
	overlay_margin.add_theme_constant_override("margin_top", 20)
	overlay_margin.add_theme_constant_override("margin_bottom", 20)
	add_child(overlay_margin)
	_apply_full_rect(overlay_margin)

	var overlay_vbox := VBoxContainer.new()
	overlay_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay_margin.add_child(overlay_vbox)

	_top_right_bar = HBoxContainer.new()
	_top_right_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right_bar.size_flags_horizontal = Control.SIZE_SHRINK_END
	_top_right_bar.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top_right_bar.alignment = BoxContainer.ALIGNMENT_END
	_top_right_bar.add_theme_constant_override("separation", 8)
	overlay_vbox.add_child(_top_right_bar)

	var lang_pill := PanelContainer.new()
	lang_pill.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, 4, 1, 4, 2))
	_top_right_bar.add_child(lang_pill)

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 2)
	lang_pill.add_child(lang_row)

	var lang_labels := {"tr": "TR", "en": "EN", "ru": "RU"}
	var lang_codes := ["tr", "en", "ru"]
	for idx: int in range(lang_codes.size()):
		var code: String = lang_codes[idx]
		var btn := Button.new()
		btn.text = lang_labels[code]
		btn.custom_minimum_size = Vector2(34, 28)
		btn.clip_text = false
		btn.add_theme_font_size_override("font_size", 13)
		var target_code: String = code
		btn.pressed.connect(func() -> void: _on_lang_button_pressed(target_code))
		lang_row.add_child(btn)
		_lang_buttons[code] = btn
		if idx < lang_codes.size() - 1:
			var sep := Label.new()
			sep.text = "|"
			sep.add_theme_font_size_override("font_size", 12)
			sep.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
			sep.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lang_row.add_child(sep)

	_mute_button = Button.new()
	_mute_button.custom_minimum_size = Vector2(36, 34)
	UiStyle.style_secondary_button(_mute_button, 4, 6, 4)
	_mute_button.pressed.connect(_on_mute_button_pressed)
	_top_right_bar.add_child(_mute_button)

	_mute_icon = ChessPieceIcons.SpeakerIconControl.new()
	_mute_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mute_button.add_child(_mute_icon)

	var overlay_spacer := Control.new()
	overlay_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	overlay_vbox.add_child(overlay_spacer)

	_version_label = Label.new()
	_version_label.text = "v3.0.3"
	_version_label.add_theme_font_size_override("font_size", 13)
	_version_label.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	_version_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_version_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_version_label.size_flags_vertical = Control.SIZE_SHRINK_END
	overlay_vbox.add_child(_version_label)


func get_backdrop_3d() -> BoardView3D:
	return _backdrop_3d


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
	if _backdrop_3d != null:
		_backdrop_3d.set_board_theme(theme_id)
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("play_tile_select"):
		sfx_mgr.call("play_tile_select")
	refresh_texts()


func _on_theme_changed(new_theme_id: String) -> void:
	if _backdrop_3d != null:
		_backdrop_3d.set_board_theme(new_theme_id)
	refresh_texts()


func _get_active_theme() -> String:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("get_theme"):
		return str(theme_mgr.call("get_theme"))
	return ThemeManagerScript.DEFAULT_THEME


func _apply_theme_button_style(btn: Button, theme_id: String, is_active: bool) -> void:
	var swatches: Array = ThemeManagerScript.THEME_SWATCHES.get(theme_id, [Color("#3B1C16"), Color("#E0D5C2"), UiStyle.ACCENT_GOLD])
	var accent: Color = swatches[2] if swatches.size() >= 3 else UiStyle.ACCENT_GOLD
	UiStyle.style_chip_button(btn, is_active, accent, UiStyle.RADIUS_SM, 10, 4)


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
	if is_active:
		UiStyle.style_chip_button(btn, true, UiStyle.ACCENT_GOLD, 3, 6, 2)
		btn.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	else:
		UiStyle.style_ghost_button(btn, 3, 6, 2)


func _update_card_widths() -> void:
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	var is_wide: bool = (vp.x >= vp.y and vp.x >= 720.0)

	if _menu_card != null:
		if is_wide:
			var col_w: float = clampf(floorf(vp.x * 0.36), 360.0, 480.0)
			_menu_card.anchor_left = 0.0
			_menu_card.anchor_top = 0.0
			_menu_card.anchor_right = 0.0
			_menu_card.anchor_bottom = 1.0
			_menu_card.offset_left = 0.0
			_menu_card.offset_top = 0.0
			_menu_card.offset_right = col_w
			_menu_card.offset_bottom = 0.0
			_menu_card.custom_minimum_size = Vector2(col_w, 0.0)
		else:
			var port_w: float = maxf(260.0, vp.x)
			_menu_card.anchor_left = 0.0
			_menu_card.anchor_top = 0.0
			_menu_card.anchor_right = 1.0
			_menu_card.anchor_bottom = 1.0
			_menu_card.offset_left = 0.0
			_menu_card.offset_top = 58.0
			_menu_card.offset_right = 0.0
			_menu_card.offset_bottom = -34.0
			_menu_card.custom_minimum_size = Vector2(port_w, 0.0)

	if _column_margin != null:
		var m_h: int = 36 if is_wide else 20
		var m_top: int = 34 if is_wide else 12
		var m_bot: int = 26 if is_wide else 12
		_column_margin.add_theme_constant_override("margin_left", m_h)
		_column_margin.add_theme_constant_override("margin_right", 32 if is_wide else 20)
		_column_margin.add_theme_constant_override("margin_top", m_top)
		_column_margin.add_theme_constant_override("margin_bottom", m_bot)

	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", 40 if is_wide else 32)

	if _theme_grid != null:
		_theme_grid.columns = 2

	if _vignette_gradient != null:
		if is_wide:
			_vignette_gradient.colors = PackedColorArray([
				Color(0.067, 0.063, 0.059, 0.96),
				Color(0.067, 0.063, 0.059, 0.88),
				Color(0.067, 0.063, 0.059, 0.36),
				Color(0.067, 0.063, 0.059, 0.10),
			])
		else:
			_vignette_gradient.colors = PackedColorArray([
				Color(0.067, 0.063, 0.059, 0.92),
				Color(0.067, 0.063, 0.059, 0.86),
				Color(0.067, 0.063, 0.059, 0.82),
				Color(0.067, 0.063, 0.059, 0.78),
			])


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
