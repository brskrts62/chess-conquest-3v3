class_name AuctionPanel
extends Control
## Secret Auction Panel for 3-Star Power Tiles (0 Pass, 10, 20, 30 Pts).
## Disables bid buttons exceeding the team's current score and locks after bidding.

signal bid_selected(amount: int)

const GameTypes = preload("res://scripts/core/game_types.gd")

var _card_panel: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _points_label: Label
var _timer_bar: ProgressBar
var _bid_buttons: Dictionary = {}
var _locked_label: Label

var _selected_bid: int = -1
var _team_points: int = 0


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	resized.connect(_update_card_width)
	_update_card_width()


func open_panel(coord_str: String, team_points: int, already_submitted: bool = false) -> void:
	_ensure_built()
	_team_points = team_points
	if not already_submitted:
		_selected_bid = -1

	_title_label.text = TranslationServer.translate("AUCTION_TITLE")
	_subtitle_label.text = TranslationServer.translate("AUCTION_SUBTITLE_FMT") % coord_str
	_points_label.text = TranslationServer.translate("AUCTION_YOUR_POINTS_FMT") % team_points

	for opt: int in GameTypes.AUCTION_BID_OPTIONS:
		var btn: Button = _bid_buttons.get(opt, null)
		if btn == null:
			continue
		btn.text = TranslationServer.translate("AUCTION_BID_PASS") if opt == 0 else (TranslationServer.translate("AUCTION_BID_PTS") % opt)
		btn.disabled = already_submitted or (opt > team_points)

	_locked_label.visible = already_submitted
	if already_submitted and _selected_bid >= 0:
		_locked_label.text = TranslationServer.translate("AUCTION_BID_LOCKED_FMT") % _selected_bid
	_timer_bar.value = 100.0
	visible = true
	_update_card_width()


func update_timer(time_remaining: float, total_duration: float) -> void:
	if not visible or _timer_bar == null:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_timer_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)


func set_locked_bid(amount: int) -> void:
	_ensure_built()
	_selected_bid = amount
	for opt: Variant in _bid_buttons.keys():
		var btn: Button = _bid_buttons[opt] as Button
		if btn != null:
			btn.disabled = true
	_locked_label.text = TranslationServer.translate("AUCTION_BID_LOCKED_FMT") % amount
	_locked_label.visible = true


func close_panel() -> void:
	visible = false
	_selected_bid = -1


func is_bid_button_enabled(amount: int) -> bool:
	var btn: Button = _bid_buttons.get(amount, null)
	return btn != null and not btn.disabled


func _ensure_built() -> void:
	if _card_panel == null:
		_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.05, 0.09, 0.80)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	add_child(center)
	_apply_full_rect(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(900, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.14, 0.20, 0.98)
	style.border_color = Color(0.35, 0.82, 1.0, 1.0)
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(28)
	_card_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 34)
	_title_label.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0, 1.0))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 22)
	_subtitle_label.add_theme_color_override("font_color", Color(0.90, 0.94, 1.0, 1.0))
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 24)
	_points_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.36, 1.0))
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_points_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 14)
	_timer_bar.max_value = 100.0
	_timer_bar.value = 100.0
	_timer_bar.show_percentage = false
	vbox.add_child(_timer_bar)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	for opt: int in GameTypes.AUCTION_BID_OPTIONS:
		var captured_opt: int = opt
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 80)
		btn.add_theme_font_size_override("font_size", 24)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.pressed.connect(func() -> void:
			set_locked_bid(captured_opt)
			bid_selected.emit(captured_opt)
		)
		btn_row.add_child(btn)
		_bid_buttons[captured_opt] = btn

	_locked_label = Label.new()
	_locked_label.add_theme_font_size_override("font_size", 22)
	_locked_label.add_theme_color_override("font_color", Color(0.40, 0.94, 0.58, 1.0))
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
	var target_w: float = floorf(size.x * 0.90) if size.x > 0.0 else 900.0
	_card_panel.custom_minimum_size = Vector2(maxf(320.0, target_w), 0.0)
