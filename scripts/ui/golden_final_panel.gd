class_name GoldenFinalPanel
extends Control
## Turn 19 Golden Final Risk Multiplier Selector (x1 Safe, x2 Bold, x3 All-In).
## Shows the open category and live Alpha vs Bravo score gap while keeping the question hidden.

signal risk_selected(multiplier: int)

const GameTypes = preload("res://scripts/core/game_types.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")

var _card_panel: PanelContainer
var _title_label: Label
var _category_label: Label
var _gap_label: Label
var _timer_bar: ProgressBar
var _btn_x1: Button
var _btn_x2: Button
var _btn_x3: Button
var _locked_label: Label

var _selected_multiplier: int = 0
var _displayed_category: String = ""


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build_ui()
	resized.connect(_update_card_width)
	_update_card_width()


func open_panel(category: String, alpha_score: int, bravo_score: int, local_team: int) -> void:
	_ensure_built()
	_displayed_category = category
	_selected_multiplier = 0

	var cat_key: String = QuestionBank.get_category_localization_key(category)
	_title_label.text = TranslationServer.translate("GOLDEN_FINAL_TITLE")
	_category_label.text = TranslationServer.translate("GOLDEN_FINAL_CATEGORY_FMT") % TranslationServer.translate(cat_key)

	var my_score: int = alpha_score if local_team == GameTypes.Team.ALPHA else bravo_score
	var opp_score: int = bravo_score if local_team == GameTypes.Team.ALPHA else alpha_score
	var gap: int = my_score - opp_score
	var gap_str: String = ("+%d" % gap) if gap > 0 else str(gap)
	_gap_label.text = TranslationServer.translate("GOLDEN_FINAL_GAP_FMT") % [alpha_score, bravo_score, gap_str]

	_btn_x1.text = "%s (%s)" % [TranslationServer.translate("RISK_SAFE"), TranslationServer.translate("GOLDEN_FINAL_STAKE_FMT") % GameTypes.GOLDEN_FINAL_BASE_POINTS]
	_btn_x2.text = "%s (%s)" % [TranslationServer.translate("RISK_BOLD"), TranslationServer.translate("GOLDEN_FINAL_STAKE_FMT") % (GameTypes.GOLDEN_FINAL_BASE_POINTS * 2)]
	_btn_x3.text = "%s (%s)" % [TranslationServer.translate("RISK_ALL_IN"), TranslationServer.translate("GOLDEN_FINAL_STAKE_FMT") % (GameTypes.GOLDEN_FINAL_BASE_POINTS * 3)]

	_btn_x1.disabled = false
	_btn_x2.disabled = false
	_btn_x3.disabled = false
	_locked_label.visible = false
	_timer_bar.value = 100.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_update_card_width()


func update_open_context(category: String, alpha_score: int, bravo_score: int, local_team: int) -> void:
	_ensure_built()
	_displayed_category = category
	var cat_key: String = QuestionBank.get_category_localization_key(category)
	_title_label.text = TranslationServer.translate("GOLDEN_FINAL_TITLE")
	_category_label.text = TranslationServer.translate("GOLDEN_FINAL_CATEGORY_FMT") % TranslationServer.translate(cat_key)

	var my_score: int = alpha_score if local_team == GameTypes.Team.ALPHA else bravo_score
	var opp_score: int = bravo_score if local_team == GameTypes.Team.ALPHA else alpha_score
	var gap: int = my_score - opp_score
	var gap_str: String = ("+%d" % gap) if gap > 0 else str(gap)
	_gap_label.text = TranslationServer.translate("GOLDEN_FINAL_GAP_FMT") % [alpha_score, bravo_score, gap_str]


func update_timer(time_remaining: float, total_duration: float) -> void:
	if not visible or _timer_bar == null:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_timer_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)


func set_locked_multiplier(multiplier: int) -> void:
	_ensure_built()
	_selected_multiplier = multiplier
	_btn_x1.disabled = true
	_btn_x2.disabled = true
	_btn_x3.disabled = true
	_locked_label.text = TranslationServer.translate("GOLDEN_FINAL_LOCKED_FMT") % multiplier
	_locked_label.visible = true


func close_panel() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func get_selected_multiplier() -> int:
	return _selected_multiplier


func get_displayed_category() -> String:
	return _displayed_category


func _ensure_built() -> void:
	if _card_panel == null:
		_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.04, 0.07, 0.80)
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
	vbox.add_theme_constant_override("separation", 6)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.30, 1.0))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_title_label)

	_category_label = Label.new()
	_category_label.add_theme_font_size_override("font_size", 14)
	_category_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	_category_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_category_label)

	_gap_label = Label.new()
	_gap_label.add_theme_font_size_override("font_size", 13)
	_gap_label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.98, 1.0))
	_gap_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_gap_label)

	_timer_bar = ProgressBar.new()
	_timer_bar.custom_minimum_size = Vector2(0, 6)
	_timer_bar.max_value = 100.0
	_timer_bar.value = 100.0
	_timer_bar.show_percentage = false
	vbox.add_child(_timer_bar)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vbox.add_child(btn_row)

	_btn_x1 = _make_risk_button(GameTypes.RiskMultiplier.SAFE)
	_btn_x2 = _make_risk_button(GameTypes.RiskMultiplier.BOLD)
	_btn_x3 = _make_risk_button(GameTypes.RiskMultiplier.ALL_IN)
	btn_row.add_child(_btn_x1)
	btn_row.add_child(_btn_x2)
	btn_row.add_child(_btn_x3)

	_locked_label = Label.new()
	_locked_label.add_theme_font_size_override("font_size", 13)
	_locked_label.add_theme_color_override("font_color", Color(0.35, 0.95, 0.55, 1.0))
	_locked_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_locked_label.visible = false
	vbox.add_child(_locked_label)


func _make_risk_button(mult: int) -> Button:
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 38)
	btn.add_theme_font_size_override("font_size", 13)
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if mult == GameTypes.RiskMultiplier.ALL_IN:
		UiStyle.style_primary_button(btn, UiStyle.RADIUS_SM, 8, 4)
	else:
		UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 8, 4)
	btn.pressed.connect(func() -> void:
		set_locked_multiplier(mult)
		risk_selected.emit(mult)
	)
	return btn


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
	var target_w: float = minf(440.0, maxf(300.0, floorf(size.x * 0.86))) if size.x > 0.0 else 440.0
	_card_panel.custom_minimum_size = Vector2(target_w, 0.0)
