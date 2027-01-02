class_name AuctionPanel
extends Control
## Secret Auction Panel for 3-Star Power Tiles.
## Allows teams to bid any integer amount from 0 up to their current team score
## using a slider, fine-adjust buttons (-5, -1, +1, +5), Pass (0), and Submit Bid.

signal bid_selected(amount: int)

const GameTypes = preload("res://scripts/core/game_types.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

var _card_panel: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _points_label: Label
var _timer_bar: ProgressBar
var _selected_bid_label: Label
var _bid_slider: HSlider
var _adjust_buttons: Dictionary = {}
var _pass_button: Button
var _submit_button: Button
var _rule_note_label: Label
var _locked_label: Label

var _current_bid: int = 0
var _selected_bid: int = -1
var _team_points: int = 0
var _max_bid: int = 0
var _is_locked: bool = false


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	resized.connect(_update_card_width)
	_update_card_width()


func open_panel(
	coord_str: String,
	remaining_clock_sec: float,
	already_submitted: bool = false,
	reason_key: String = "",
	clash_summary: String = ""
) -> void:
	_ensure_built()
	_team_points = maxi(0, int(floor(maxf(0.0, remaining_clock_sec))))
	_max_bid = GameTypes.get_max_auction_bid(remaining_clock_sec)
	_is_locked = already_submitted
	if not already_submitted:
		_selected_bid = -1
		_current_bid = 0

	_title_label.text = TranslationServer.translate("AUCTION_TIME_TITLE")
	var reason_txt: String = TranslationServer.translate(reason_key) if not reason_key.is_empty() else coord_str
	var header_left: String = clash_summary.strip_edges() if not clash_summary.strip_edges().is_empty() else coord_str
	_subtitle_label.text = "%s • %s" % [header_left, reason_txt]
	_points_label.text = TranslationServer.translate("AUCTION_YOUR_CLOCK_FMT") % [GameTypes.format_clock_mmss(remaining_clock_sec), _max_bid]
	_pass_button.text = TranslationServer.translate("AUCTION_BID_PASS_SEC")
	_submit_button.text = TranslationServer.translate("AUCTION_BTN_SUBMIT")
	if _rule_note_label != null:
		_rule_note_label.text = TranslationServer.translate("AUCTION_TIME_RULE_NOTE")

	_bid_slider.min_value = 0.0
	_bid_slider.max_value = float(_max_bid)
	_bid_slider.step = 1.0
	_bid_slider.set_value_no_signal(float(_current_bid))

	_locked_label.visible = already_submitted
	if already_submitted and _selected_bid >= 0:
		_locked_label.text = TranslationServer.translate("AUCTION_BID_LOCKED_SEC_FMT") % _selected_bid
	_timer_bar.value = 100.0
	_sync_controls()
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_update_card_width()


func update_timer(time_remaining: float, total_duration: float) -> void:
	if not visible or _timer_bar == null:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_timer_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)


func set_locked_bid(amount: int) -> void:
	_ensure_built()
	var clamped: int = clampi(amount, 0, _max_bid)
	_current_bid = clamped
	_selected_bid = clamped
	_is_locked = true
	_bid_slider.set_value_no_signal(float(clamped))
	_sync_controls()
	_locked_label.text = TranslationServer.translate("AUCTION_BID_LOCKED_SEC_FMT") % clamped
	_locked_label.visible = true


func close_panel() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_selected_bid = -1
	_current_bid = 0
	_is_locked = false


func get_selected_bid() -> int:
	return _current_bid


func get_slider_max() -> int:
	return int(_bid_slider.max_value) if _bid_slider != null else 0


func get_rule_note_text() -> String:
	return _rule_note_label.text if _rule_note_label != null else ""


func set_bid_value(amount: int) -> void:
	_ensure_built()
	if _is_locked:
		return
	_current_bid = clampi(amount, 0, _max_bid)
	_bid_slider.set_value_no_signal(float(_current_bid))
	_sync_controls()


func adjust_bid(delta: int) -> void:
	set_bid_value(_current_bid + delta)


func submit_current_bid() -> void:
	if _is_locked:
		return
	var bid_to_send: int = clampi(_current_bid, 0, _max_bid)
	set_locked_bid(bid_to_send)
	bid_selected.emit(bid_to_send)


func is_adjust_button_enabled(delta: int) -> bool:
	var btn: Button = _adjust_buttons.get(delta, null)
	return btn != null and not btn.disabled


func is_submit_enabled() -> bool:
	return _submit_button != null and not _submit_button.disabled


func is_pass_enabled() -> bool:
	return _pass_button != null and not _pass_button.disabled


func _sync_controls() -> void:
	if _selected_bid_label != null:
		_selected_bid_label.text = (
			TranslationServer.translate("AUCTION_BID_PASS_SEC")
			if _current_bid == 0
			else (TranslationServer.translate("AUCTION_BID_SEC") % _current_bid)
		)
	if _bid_slider != null:
		_bid_slider.editable = not _is_locked and _max_bid > 0
	for delta_var: Variant in _adjust_buttons.keys():
		var delta: int = int(delta_var)
		var btn: Button = _adjust_buttons[delta] as Button
		if btn == null:
			continue
		if _is_locked or _max_bid <= 0:
			btn.disabled = true
		elif delta < 0:
			btn.disabled = (_current_bid <= 0)
		else:
			btn.disabled = (_current_bid >= _max_bid)
	if _pass_button != null:
		_pass_button.disabled = _is_locked
	if _submit_button != null:
		_submit_button.disabled = _is_locked


func _on_slider_value_changed(new_val: float) -> void:
	if _is_locked:
		return
	_current_bid = clampi(int(roundf(new_val)), 0, _max_bid)
	_sync_controls()


func _ensure_built() -> void:
	if _card_panel == null:
		_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.04, 0.035, 0.72)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(center)
	_apply_full_rect(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(360, 0)
	_card_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_panel.add_theme_stylebox_override("panel", UiStyle.make_museum_modal_panel(18, 14, UiStyle.ACCENT_GOLD))
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_title_label, false)
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 12)
	_subtitle_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 13)
	_points_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_points_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_points_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 5)
	_timer_bar.max_value = 100.0
	_timer_bar.value = 100.0
	_timer_bar.show_percentage = false
	vbox.add_child(_timer_bar)

	_selected_bid_label = Label.new()
	_selected_bid_label.add_theme_font_size_override("font_size", 18)
	_selected_bid_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_selected_bid_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_selected_bid_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_selected_bid_label)

	_bid_slider = HSlider.new()
	_bid_slider.custom_minimum_size = Vector2(0, 18)
	_bid_slider.min_value = 0.0
	_bid_slider.max_value = 0.0
	_bid_slider.step = 1.0
	_bid_slider.value_changed.connect(_on_slider_value_changed)
	vbox.add_child(_bid_slider)

	var adjust_row := HBoxContainer.new()
	adjust_row.add_theme_constant_override("separation", 6)
	vbox.add_child(adjust_row)

	for delta: int in [-5, -1, 1, 5]:
		var captured_delta: int = delta
		var adj_btn := Button.new()
		adj_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		adj_btn.custom_minimum_size = Vector2(0, 24)
		adj_btn.add_theme_font_size_override("font_size", 12)
		adj_btn.text = ("+%d" % delta) if delta > 0 else str(delta)
		UiStyle.style_secondary_button(adj_btn, UiStyle.RADIUS_SM, 6, 2)
		adj_btn.pressed.connect(func() -> void: adjust_bid(captured_delta))
		adjust_row.add_child(adj_btn)
		_adjust_buttons[captured_delta] = adj_btn

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	vbox.add_child(action_row)

	_pass_button = Button.new()
	_pass_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pass_button.custom_minimum_size = Vector2(0, 30)
	_pass_button.add_theme_font_size_override("font_size", 13)
	_pass_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_pass_button, UiStyle.RADIUS_SM, 8, 3)
	_pass_button.pressed.connect(func() -> void:
		set_locked_bid(0)
		bid_selected.emit(0)
	)
	action_row.add_child(_pass_button)

	_submit_button = Button.new()
	_submit_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_submit_button.size_flags_stretch_ratio = 1.4
	_submit_button.custom_minimum_size = Vector2(0, 30)
	_submit_button.add_theme_font_size_override("font_size", 13)
	_submit_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_primary_button(_submit_button, UiStyle.RADIUS_SM, 8, 3)
	_submit_button.pressed.connect(submit_current_bid)
	action_row.add_child(_submit_button)

	_rule_note_label = Label.new()
	_rule_note_label.add_theme_font_size_override("font_size", 11)
	_rule_note_label.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	_rule_note_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rule_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_rule_note_label)

	_locked_label = Label.new()
	_locked_label.add_theme_font_size_override("font_size", 12)
	_locked_label.add_theme_color_override("font_color", UiStyle.SUCCESS)
	_locked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_locked_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_locked_label.visible = false
	vbox.add_child(_locked_label)


func _apply_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0


func _update_card_width() -> void:
	if _card_panel == null:
		return
	var target_w: float = 360.0
	if size.x > 0.0:
		if size.x >= 720.0:
			target_w = minf(360.0, floorf(size.x * 0.34))
		else:
			target_w = minf(360.0, maxf(280.0, floorf(size.x * 0.88)))
	_card_panel.custom_minimum_size = Vector2(target_w, 0.0)
