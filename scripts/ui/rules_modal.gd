class_name RulesModal
extends Control
## Unified v1.1 How to Play modal with 4 scannable tabs, responsive 360x640 mobile layout,
## and ESC / Close button dismissal.

const TAB_DEFS: Array[Dictionary] = [
	{
		"tab_key": "RULES_TAB_FLOW",
		"title_key": "RULES_FLOW_TITLE",
		"body_key": "RULES_FLOW_BODY",
	},
	{
		"tab_key": "RULES_TAB_AUCTION",
		"title_key": "RULES_AUCTION_TITLE",
		"body_key": "RULES_AUCTION_BODY",
	},
	{
		"tab_key": "RULES_TAB_PIECES",
		"title_key": "RULES_PIECES_TITLE",
		"body_key": "RULES_PIECES_BODY",
	},
	{
		"tab_key": "RULES_TAB_TEAM",
		"title_key": "RULES_TEAM_TITLE",
		"body_key": "RULES_TEAM_BODY",
	},
]

var _card_panel: PanelContainer
var _title_label: Label
var _tab_buttons: Array[Button] = []
var _scroll: ScrollContainer
var _section_title_label: Label
var _section_body_label: Label
var _close_button: Button
var _active_tab: int = 0


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	resized.connect(_update_card_dimensions)
	_update_card_dimensions()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))

	refresh_texts()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var key_ev: InputEventKey = event as InputEventKey
		if key_ev.pressed and not key_ev.echo and key_ev.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()


func open_modal(initial_tab: int = 0) -> void:
	_active_tab = clampi(initial_tab, 0, TAB_DEFS.size() - 1)
	refresh_texts()
	_update_card_dimensions()
	visible = true


func close_modal() -> void:
	visible = false


func is_open() -> bool:
	return visible


func select_tab(tab_idx: int) -> void:
	_active_tab = clampi(tab_idx, 0, TAB_DEFS.size() - 1)
	refresh_texts()


func get_active_tab() -> int:
	return _active_tab


func get_tab_count() -> int:
	return TAB_DEFS.size()


func get_active_title_text() -> String:
	return _section_title_label.text if _section_title_label != null else ""


func get_active_body_text() -> String:
	return _section_body_label.text if _section_body_label != null else ""


func refresh_texts() -> void:
	if _title_label == null:
		return
	_title_label.text = tr("RULES_MODAL_TITLE")
	_close_button.text = tr("UI_BTN_CLOSE")

	for i: int in range(_tab_buttons.size()):
		var btn: Button = _tab_buttons[i]
		btn.text = tr(str(TAB_DEFS[i]["tab_key"]))
		_apply_tab_style(btn, i == _active_tab)

	var active_def: Dictionary = TAB_DEFS[_active_tab]
	_section_title_label.text = tr(str(active_def["title_key"]))
	_section_body_label.text = tr(str(active_def["body_key"]))


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.86)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	add_child(center)
	_apply_full_rect(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(920.0, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.19, 0.98)
	style.border_color = Color(0.42, 0.58, 0.84, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(22)
	_card_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 34)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	var tab_grid := GridContainer.new()
	tab_grid.columns = 2
	tab_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_grid.add_theme_constant_override("h_separation", 8)
	tab_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(tab_grid)

	for i: int in range(TAB_DEFS.size()):
		var tab_idx: int = i
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 52.0)
		btn.add_theme_font_size_override("font_size", 20)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.pressed.connect(func() -> void: select_tab(tab_idx))
		tab_grid.add_child(btn)
		_tab_buttons.append(btn)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.custom_minimum_size = Vector2(0.0, 520.0)
	vbox.add_child(_scroll)

	var body_panel := PanelContainer.new()
	body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bp_style := StyleBoxFlat.new()
	bp_style.bg_color = Color(0.15, 0.18, 0.25, 1.0)
	bp_style.set_corner_radius_all(12)
	bp_style.set_content_margin_all(16)
	body_panel.add_theme_stylebox_override("panel", bp_style)
	_scroll.add_child(body_panel)

	var body_vbox := VBoxContainer.new()
	body_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_vbox.add_theme_constant_override("separation", 10)
	body_panel.add_child(body_vbox)

	_section_title_label = Label.new()
	_section_title_label.add_theme_font_size_override("font_size", 26)
	_section_title_label.add_theme_color_override("font_color", Color(0.45, 0.80, 1.0, 1.0))
	_section_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_vbox.add_child(_section_title_label)

	_section_body_label = Label.new()
	_section_body_label.add_theme_font_size_override("font_size", 21)
	_section_body_label.add_theme_color_override("font_color", Color(0.90, 0.92, 0.97, 1.0))
	_section_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_vbox.add_child(_section_body_label)

	_close_button = Button.new()
	_close_button.custom_minimum_size = Vector2(0.0, 68.0)
	_close_button.add_theme_font_size_override("font_size", 26)
	_close_button.pressed.connect(close_modal)
	vbox.add_child(_close_button)


func _update_card_dimensions() -> void:
	if _card_panel != null:
		var target_w: float = minf(920.0, maxf(280.0, floorf(size.x * 0.92))) if size.x > 0.0 else 920.0
		_card_panel.custom_minimum_size = Vector2(target_w, 0.0)
	if _scroll != null:
		var target_h: float = clampf(floorf(size.y * 0.52), 200.0, 680.0) if size.y > 0.0 else 520.0
		_scroll.custom_minimum_size = Vector2(0.0, target_h)


func _on_locale_changed(_new_locale: String) -> void:
	refresh_texts()


func _apply_tab_style(btn: Button, is_active: bool) -> void:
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
