class_name PromotionPanel
extends Control
## Compact Pawn Promotion Role Selector (Queen, Rook, Bishop, Knight).
## Defaults to Queen on timeout.

signal promotion_selected(role: int)

const GameTypes = preload("res://scripts/core/game_types.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

const ROLE_NAME_KEYS: Dictionary = {
	GameTypes.PieceRole.QUEEN: "PIECE_QUEEN_NAME",
	GameTypes.PieceRole.ROOK: "PIECE_ROOK_NAME",
	GameTypes.PieceRole.BISHOP: "PIECE_BISHOP_NAME",
	GameTypes.PieceRole.KNIGHT: "PIECE_KNIGHT_NAME",
}

var _card_panel: PanelContainer
var _title_label: Label
var _subtitle_label: Label
var _timer_bar: ProgressBar
var _role_buttons: Dictionary = {}
var _waiting_label: Label


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	resized.connect(_update_card_width)
	_update_card_width()


func open_panel(is_promoting_player: bool) -> void:
	_ensure_built()
	_title_label.text = TranslationServer.translate("PROMOTION_TITLE")
	_subtitle_label.text = TranslationServer.translate("PROMOTION_SUBTITLE")
	_waiting_label.text = TranslationServer.translate("PROMOTION_WAITING")

	for r: int in GameTypes.PROMOTION_ROLES:
		var btn: Button = _role_buttons.get(r, null)
		if btn != null:
			btn.text = TranslationServer.translate(str(ROLE_NAME_KEYS.get(r, "PIECE_QUEEN_NAME")))
			btn.visible = is_promoting_player
			btn.disabled = not is_promoting_player

	_subtitle_label.visible = is_promoting_player
	_waiting_label.visible = not is_promoting_player
	_timer_bar.value = 100.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_update_card_width()


func update_timer(time_remaining: float, total_duration: float) -> void:
	if not visible or _timer_bar == null:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_timer_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)


func close_panel() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	_card_panel.custom_minimum_size = Vector2(440, 0)
	_card_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	UiStyle.apply_crafted_panel(_card_panel, UiStyle.BORDER_GOLD, 8, 14, 12, true)
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.add_theme_font_size_override("font_size", 13)
	_subtitle_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_subtitle_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.max_value = 100.0
	_timer_bar.value = 100.0
	UiStyle.style_progress_bar(_timer_bar, 6, UiStyle.ACCENT_GOLD, 3)
	vbox.add_child(_timer_bar)

	var btn_grid := GridContainer.new()
	btn_grid.columns = 2
	btn_grid.add_theme_constant_override("h_separation", 8)
	btn_grid.add_theme_constant_override("v_separation", 8)
	vbox.add_child(btn_grid)

	for r: int in GameTypes.PROMOTION_ROLES:
		var captured_role: int = r
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 38)
		btn.add_theme_font_size_override("font_size", 13)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 10, 4)
		btn.pressed.connect(func() -> void:
			close_panel()
			promotion_selected.emit(captured_role)
		)
		btn_grid.add_child(btn)
		_role_buttons[captured_role] = btn

	_waiting_label = Label.new()
	_waiting_label.add_theme_font_size_override("font_size", 14)
	_waiting_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waiting_label.visible = false
	vbox.add_child(_waiting_label)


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
	var target_w: float = minf(440.0, maxf(280.0, floorf(size.x * 0.86))) if size.x > 0.0 else 440.0
	_card_panel.custom_minimum_size = Vector2(target_w, 0.0)
