class_name SettingsDrawer
extends Control
## Slide-out frosted obsidian chess Settings Drawer for LoreConquest v3.0.4.
## Never blocks input when closed (visible=false, mouse_filter=MOUSE_FILTER_IGNORE).

signal flip_board_toggled(flipped: bool)
signal auto_queen_toggled(enabled: bool)
signal coordinates_toggled(enabled: bool)
signal view_mode_selected(is_3d: bool)
signal theme_selected(theme_id: String)
signal volume_changed(vol: float)
signal locale_selected(locale_code: String)
signal fullscreen_toggled()
signal rules_requested()
signal return_to_menu_requested()
signal closed()

const UiStyle = preload("res://scripts/ui/ui_style.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")

const DRAWER_WIDTH: float = 340.0

var _is_open: bool = false
var _in_match: bool = false
var _state: Dictionary = {
	"board_flipped": false,
	"auto_queen": false,
	"show_coordinates": true,
	"view_mode_3d": true,
	"master_volume": 0.85,
	"theme_id": ThemeManagerScript.DEFAULT_THEME,
	"locale": "tr",
}

var _backdrop: ColorRect
var _drawer_panel: PanelContainer
var _slide_tween: Tween

var _title_label: Label
var _close_button: Button
var _flip_button: Button
var _auto_queen_button: Button
var _coords_button: Button
var _view_3d_button: Button
var _view_2d_button: Button
var _theme_title_label: Label
var _theme_buttons: Dictionary = {}
var _volume_title_label: Label
var _volume_value_label: Label
var _volume_slider: HSlider
var _lang_title_label: Label
var _lang_buttons: Dictionary = {}
var _fullscreen_button: Button
var _rules_button: Button
var _return_menu_button: Button


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()


func _ready() -> void:
	theme = UiStyle.create_app_theme()
	refresh_texts()


func is_open() -> bool:
	return _is_open


func get_flip_button() -> Button:
	return _flip_button


func get_auto_queen_button() -> Button:
	return _auto_queen_button


func get_coordinates_button() -> Button:
	return _coords_button


func sync_state(new_state: Dictionary) -> void:
	for k: Variant in new_state.keys():
		_state[k] = new_state[k]
	if _volume_slider != null and not is_equal_approx(_volume_slider.value, float(_state.get("master_volume", 0.85)) * 100.0):
		_volume_slider.set_value_no_signal(float(_state.get("master_volume", 0.85)) * 100.0)
	refresh_texts()


func open_drawer(in_match: bool = false) -> void:
	_in_match = in_match
	_is_open = true
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _return_menu_button != null:
		_return_menu_button.visible = _in_match
	refresh_texts()
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	if _backdrop != null:
		_backdrop.modulate = Color(1, 1, 1, 0)
	if _drawer_panel != null:
		_drawer_panel.offset_left = 0.0
		_drawer_panel.offset_right = DRAWER_WIDTH
	if is_inside_tree():
		_slide_tween = create_tween()
		_slide_tween.set_parallel(true)
		_slide_tween.set_trans(Tween.TRANS_CUBIC)
		_slide_tween.set_ease(Tween.EASE_OUT)
		if _backdrop != null:
			_slide_tween.tween_property(_backdrop, "modulate:a", 1.0, 0.18)
		if _drawer_panel != null:
			_slide_tween.tween_property(_drawer_panel, "offset_left", -DRAWER_WIDTH, 0.22)
			_slide_tween.tween_property(_drawer_panel, "offset_right", 0.0, 0.22)
	else:
		if _backdrop != null:
			_backdrop.modulate = Color.WHITE
		if _drawer_panel != null:
			_drawer_panel.offset_left = -DRAWER_WIDTH
			_drawer_panel.offset_right = 0.0


func close_drawer() -> void:
	if not _is_open and not visible:
		return
	_is_open = false
	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	closed.emit()


func _tr_fallback(key: String, fallback: String) -> String:
	var val: String = TranslationServer.translate(key)
	return val if (not val.is_empty() and val != key) else fallback


func refresh_texts() -> void:
	if _title_label == null:
		return
	_title_label.text = _tr_fallback("SETTINGS_TITLE", "Ayarlar")
	var on_lbl: String = _tr_fallback("SETTINGS_ON", "Acik")
	var off_lbl: String = _tr_fallback("SETTINGS_OFF", "Kapali")

	var flipped: bool = bool(_state.get("board_flipped", false))
	_flip_button.text = "%s  (%s)" % [_tr_fallback("SETTINGS_FLIP_BOARD", "Tahtayi Cevir"), on_lbl if flipped else off_lbl]
	_style_toggle_btn(_flip_button, flipped)

	var auto_q: bool = bool(_state.get("auto_queen", false))
	_auto_queen_button.text = "%s  (%s)" % [_tr_fallback("SETTINGS_AUTO_QUEEN", "Otomatik Vezir Terfisi"), on_lbl if auto_q else off_lbl]
	_style_toggle_btn(_auto_queen_button, auto_q)

	var show_c: bool = bool(_state.get("show_coordinates", true))
	_coords_button.text = "%s  (%s)" % [_tr_fallback("SETTINGS_COORDINATES", "Kare Koordinatlari"), on_lbl if show_c else off_lbl]
	_style_toggle_btn(_coords_button, show_c)

	var is_3d: bool = bool(_state.get("view_mode_3d", true))
	_view_3d_button.text = _tr_fallback("SETTINGS_VIEW_3D", "3D Masa")
	_view_2d_button.text = _tr_fallback("SETTINGS_VIEW_2D", "2D Klasik")
	_style_segment_btn(_view_3d_button, is_3d)
	_style_segment_btn(_view_2d_button, not is_3d)

	_theme_title_label.text = _tr_fallback("SETTINGS_THEME", "Tahta Temasi")
	var active_theme: String = str(_state.get("theme_id", ThemeManagerScript.DEFAULT_THEME))
	for t_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		var tb: Button = _theme_buttons.get(t_id, null)
		if tb != null:
			tb.text = _tr_fallback(str(ThemeManagerScript.THEME_NAME_KEYS.get(t_id, t_id)), t_id)
			_style_segment_btn(tb, t_id == active_theme)

	_volume_title_label.text = _tr_fallback("SETTINGS_VOLUME", "Ses Seviyesi")
	var pct: int = int(round(clampf(float(_state.get("master_volume", 0.85)), 0.0, 1.0) * 100.0))
	_volume_value_label.text = "%d%%" % pct

	_lang_title_label.text = _tr_fallback("SETTINGS_LANGUAGE", "Dil")
	var active_loc: String = str(_state.get("locale", "tr")).to_lower()
	for code: String in ["tr", "en", "ru"]:
		var lb: Button = _lang_buttons.get(code, null)
		if lb != null:
			_style_segment_btn(lb, code == active_loc)

	_fullscreen_button.text = _tr_fallback("SETTINGS_FULLSCREEN", "Tam Ekran")
	_rules_button.text = _tr_fallback("SETTINGS_HOW_TO_PLAY", "Nasil Oynanir")
	_return_menu_button.text = _tr_fallback("SETTINGS_RETURN_MENU", "Ana Menuye Don")
	_return_menu_button.visible = _in_match


func _style_toggle_btn(btn: Button, active: bool) -> void:
	if btn == null:
		return
	if active:
		btn.add_theme_stylebox_override("normal", UiStyle.make_panel(Color(0.773, 0.643, 0.404, 0.16), UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 1, 12, 9))
		btn.add_theme_stylebox_override("hover", UiStyle.make_panel(Color(0.773, 0.643, 0.404, 0.24), UiStyle.ACCENT_GOLD_HOVER, UiStyle.RADIUS_SM, 1, 12, 9))
		btn.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	else:
		UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 12, 9)


func _style_segment_btn(btn: Button, active: bool) -> void:
	if btn == null:
		return
	if active:
		UiStyle.style_primary_button(btn, UiStyle.RADIUS_SM, 10, 7)
	else:
		UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 10, 7)


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.color = Color(0.03, 0.04, 0.055, 0.56)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
			close_drawer()
	)
	add_child(_backdrop)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 1.0
	_drawer_panel.anchor_right = 1.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_bottom = 1.0
	_drawer_panel.offset_left = -DRAWER_WIDTH
	_drawer_panel.offset_right = 0.0
	_drawer_panel.offset_top = 0.0
	_drawer_panel.offset_bottom = 0.0
	_drawer_panel.custom_minimum_size = Vector2(DRAWER_WIDTH, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.067, 0.082, 0.114, 0.94)
	sb.border_color = UiStyle.BORDER_SUBTLE
	sb.border_width_left = 1
	sb.border_width_top = 0
	sb.border_width_right = 0
	sb.border_width_bottom = 0
	sb.content_margin_left = 20
	sb.content_margin_right = 20
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	_drawer_panel.add_theme_stylebox_override("panel", sb)
	add_child(_drawer_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_drawer_panel.add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 12)
	scroll.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	_title_label = Label.new()
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	UiStyle.apply_display_font(_title_label, false)
	header.add_child(_title_label)

	_close_button = Button.new()
	_close_button.custom_minimum_size = Vector2(34, 34)
	_close_button.icon = UiStyle.get_icon("close")
	_close_button.expand_icon = true
	UiStyle.style_ghost_button(_close_button, UiStyle.RADIUS_SM, 6, 6)
	_close_button.pressed.connect(close_drawer)
	header.add_child(_close_button)

	# 1. Flip Board / Auto-Queen / Coordinates toggles
	_flip_button = Button.new()
	_flip_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_flip_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_flip_button.icon = UiStyle.get_icon("flip_board")
	_flip_button.expand_icon = true
	_flip_button.custom_minimum_size = Vector2(0, 40)
	_flip_button.pressed.connect(func() -> void:
		var next_val: bool = not bool(_state.get("board_flipped", false))
		_state["board_flipped"] = next_val
		refresh_texts()
		flip_board_toggled.emit(next_val)
	)
	vbox.add_child(_flip_button)

	_auto_queen_button = Button.new()
	_auto_queen_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_auto_queen_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_auto_queen_button.custom_minimum_size = Vector2(0, 40)
	_auto_queen_button.pressed.connect(func() -> void:
		var next_val: bool = not bool(_state.get("auto_queen", false))
		_state["auto_queen"] = next_val
		refresh_texts()
		auto_queen_toggled.emit(next_val)
	)
	vbox.add_child(_auto_queen_button)

	_coords_button = Button.new()
	_coords_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_coords_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_coords_button.custom_minimum_size = Vector2(0, 40)
	_coords_button.pressed.connect(func() -> void:
		var next_val: bool = not bool(_state.get("show_coordinates", true))
		_state["show_coordinates"] = next_val
		refresh_texts()
		coordinates_toggled.emit(next_val)
	)
	vbox.add_child(_coords_button)

	# 2. View Mode (3D / 2D)
	var vm_row := HBoxContainer.new()
	vm_row.add_theme_constant_override("separation", 8)
	vbox.add_child(vm_row)

	_view_3d_button = Button.new()
	_view_3d_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view_3d_button.custom_minimum_size = Vector2(0, 36)
	_view_3d_button.pressed.connect(func() -> void:
		_state["view_mode_3d"] = true
		refresh_texts()
		view_mode_selected.emit(true)
	)
	vm_row.add_child(_view_3d_button)

	_view_2d_button = Button.new()
	_view_2d_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_view_2d_button.custom_minimum_size = Vector2(0, 36)
	_view_2d_button.pressed.connect(func() -> void:
		_state["view_mode_3d"] = false
		refresh_texts()
		view_mode_selected.emit(false)
	)
	vm_row.add_child(_view_2d_button)

	# 3. Board Theme swatches
	_theme_title_label = Label.new()
	_theme_title_label.add_theme_font_size_override("font_size", 12)
	_theme_title_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_theme_title_label)

	var theme_list := VBoxContainer.new()
	theme_list.add_theme_constant_override("separation", 6)
	vbox.add_child(theme_list)
	for t_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		var captured_id: String = t_id
		var t_row := HBoxContainer.new()
		t_row.add_theme_constant_override("separation", 8)
		theme_list.add_child(t_row)

		var raw_sw: Array = ThemeManagerScript.THEME_SWATCHES.get(t_id, ThemeManagerScript.THEME_SWATCHES[ThemeManagerScript.DEFAULT_THEME])
		var sw_light := ColorRect.new()
		sw_light.custom_minimum_size = Vector2(14, 24)
		sw_light.color = raw_sw[0] if raw_sw.size() > 0 else Color("#CEC2AE")
		t_row.add_child(sw_light)
		var sw_dark := ColorRect.new()
		sw_dark.custom_minimum_size = Vector2(14, 24)
		sw_dark.color = raw_sw[1] if raw_sw.size() > 1 else Color("#3A3229")
		t_row.add_child(sw_dark)

		var tb := Button.new()
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.custom_minimum_size = Vector2(0, 30)
		tb.add_theme_font_size_override("font_size", 12)
		tb.pressed.connect(func() -> void:
			_state["theme_id"] = captured_id
			refresh_texts()
			theme_selected.emit(captured_id)
		)
		t_row.add_child(tb)
		_theme_buttons[t_id] = tb

	# 4. Volume Slider
	var vol_header := HBoxContainer.new()
	vbox.add_child(vol_header)
	_volume_title_label = Label.new()
	_volume_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_volume_title_label.add_theme_font_size_override("font_size", 12)
	_volume_title_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vol_header.add_child(_volume_title_label)
	_volume_value_label = Label.new()
	_volume_value_label.add_theme_font_size_override("font_size", 12)
	_volume_value_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	UiStyle.apply_tabular_nums(_volume_value_label)
	vol_header.add_child(_volume_value_label)

	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 100.0
	_volume_slider.step = 5.0
	_volume_slider.value = float(_state.get("master_volume", 0.85)) * 100.0
	_volume_slider.value_changed.connect(func(v: float) -> void:
		var lin: float = clampf(v / 100.0, 0.0, 1.0)
		_state["master_volume"] = lin
		_volume_value_label.text = "%d%%" % int(round(lin * 100.0))
		volume_changed.emit(lin)
	)
	vbox.add_child(_volume_slider)

	# 5. Language pills (TR / EN / RU)
	_lang_title_label = Label.new()
	_lang_title_label.add_theme_font_size_override("font_size", 12)
	_lang_title_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_lang_title_label)

	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 6)
	vbox.add_child(lang_row)
	for code: String in ["tr", "en", "ru"]:
		var c_code: String = code
		var lb := Button.new()
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lb.custom_minimum_size = Vector2(0, 32)
		lb.text = code.to_upper()
		lb.pressed.connect(func() -> void:
			_state["locale"] = c_code
			refresh_texts()
			locale_selected.emit(c_code)
		)
		lang_row.add_child(lb)
		_lang_buttons[code] = lb

	# 6. Fullscreen / How to Play / Return to Menu
	_fullscreen_button = Button.new()
	_fullscreen_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fullscreen_button.custom_minimum_size = Vector2(0, 36)
	_fullscreen_button.icon = UiStyle.get_icon("fullscreen")
	_fullscreen_button.expand_icon = true
	UiStyle.style_secondary_button(_fullscreen_button, UiStyle.RADIUS_SM, 12, 7)
	_fullscreen_button.pressed.connect(func() -> void: fullscreen_toggled.emit())
	vbox.add_child(_fullscreen_button)

	_rules_button = Button.new()
	_rules_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules_button.custom_minimum_size = Vector2(0, 36)
	UiStyle.style_secondary_button(_rules_button, UiStyle.RADIUS_SM, 12, 7)
	_rules_button.pressed.connect(func() -> void:
		close_drawer()
		rules_requested.emit()
	)
	vbox.add_child(_rules_button)

	_return_menu_button = Button.new()
	_return_menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_return_menu_button.custom_minimum_size = Vector2(0, 38)
	UiStyle.style_ghost_button(_return_menu_button, UiStyle.RADIUS_SM, 12, 7)
	_return_menu_button.pressed.connect(func() -> void:
		close_drawer()
		return_to_menu_requested.emit()
	)
	_return_menu_button.visible = false
	vbox.add_child(_return_menu_button)
