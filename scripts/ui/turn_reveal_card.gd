class_name TurnRevealCard
extends Control
## High-contrast 6-player Open Answer & Turn Result Card shown for 4-6s after each question.
## Displays exact correct answer, Alpha (left) vs Bravo (right) answers & correctness,
## tile capture/defense outcome, Center +5 bonus, Golden Final risk multipliers, and auto-progress bar.

signal continue_requested

const GameTypes = preload("res://scripts/core/game_types.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")

var _card_panel: PanelContainer
var _title_label: Label
var _outcome_label: Label
var _risk_banner: PanelContainer
var _risk_label: Label
var _correct_answer_label: Label
var _alpha_col: VBoxContainer
var _bravo_col: VBoxContainer
var _scores_label: Label
var _progress_bar: ProgressBar
var _continue_button: Button

var _last_reveal_data: Dictionary = {}
var _displayed_rows: Dictionary = {
	GameTypes.Team.ALPHA: [],
	GameTypes.Team.BRAVO: [],
}


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	resized.connect(_update_card_width)
	_update_card_width()


func open_reveal(
	reveal_data: Dictionary,
	question_bank: QuestionBank,
	seats_meta: Dictionary = {},
	local_piece_id: String = "",
	is_local_match: bool = false
) -> void:
	_ensure_built()
	_last_reveal_data = reveal_data.duplicate(true)
	_displayed_rows = {
		GameTypes.Team.ALPHA: [],
		GameTypes.Team.BRAVO: [],
	}

	var turn_num: int = int(reveal_data.get("turn", 1))
	var cat_key: String = QuestionBank.get_category_localization_key(str(reveal_data.get("category", "")))
	var turn_seg: String = (
		"%s • %s" % [TranslationServer.translate("ACT_OVERTIME"), TranslationServer.translate("HUD_TURN") % turn_num]
		if turn_num >= GameTypes.OVERTIME_START_TURN
		else TranslationServer.translate("HUD_TURN_OF_19") % turn_num
	)
	_title_label.text = "%s • %s • %s" % [
		TranslationServer.translate("REVEAL_TITLE"),
		turn_seg,
		TranslationServer.translate(cat_key),
	]

	var outcome_parts: Array[String] = []
	var captured_team: int = int(reveal_data.get("captured_by_team", GameTypes.Team.NONE))
	var blocked: bool = bool(reveal_data.get("move_blocked", false))
	var raw_coord: Array = reveal_data.get("target_coord", [-1, -1])
	var coord_str: String = _coord_to_algebraic(Vector2i(int(raw_coord[0]), int(raw_coord[1]))) if raw_coord.size() >= 2 else ""
	if captured_team != GameTypes.Team.NONE and not coord_str.is_empty():
		outcome_parts.append(TranslationServer.translate("REVEAL_TILE_CAPTURED") % [_team_label(captured_team), coord_str])
	elif blocked:
		outcome_parts.append(TranslationServer.translate("REVEAL_ATTACK_BLOCKED"))

	var center_team: int = int(reveal_data.get("center_bonus_team", GameTypes.Team.NONE))
	var center_pts: int = int(reveal_data.get("center_bonus_points", 0))
	if center_team != GameTypes.Team.NONE and center_pts > 0:
		outcome_parts.append("%s: +%d" % [_team_label(center_team), center_pts])

	var speed_tb: Dictionary = reveal_data.get("speed_tiebreaker", {})
	if bool(speed_tb.get("used", false)):
		outcome_parts.append(
			TranslationServer.translate("REVEAL_SPEED_TIEBREAKER_FMT") % [
				float(speed_tb.get("alpha_avg_sec", 0.0)),
				float(speed_tb.get("bravo_avg_sec", 0.0)),
			]
		)

	_outcome_label.text = "  •  ".join(outcome_parts)
	_outcome_label.visible = not outcome_parts.is_empty()

	# Golden Final risk banner (Turn 19).
	var risk_mults: Dictionary = reveal_data.get("risk_multipliers", {})
	if not risk_mults.is_empty():
		var mult_a: int = int(risk_mults.get(GameTypes.Team.ALPHA, risk_mults.get(str(GameTypes.Team.ALPHA), 1)))
		var mult_b: int = int(risk_mults.get(GameTypes.Team.BRAVO, risk_mults.get(str(GameTypes.Team.BRAVO), 1)))
		_risk_label.text = TranslationServer.translate("REVEAL_RISK_SUMMARY") % [mult_a, mult_b]
		_risk_banner.visible = true
	else:
		_risk_banner.visible = false

	# Exact correct answer.
	var q_id: String = str(reveal_data.get("question_id", ""))
	var correct_text: String = _format_answer_text(question_bank, q_id, reveal_data.get("correct_answer", null), true)
	_correct_answer_label.text = TranslationServer.translate("REVEAL_CORRECT_ANSWER") % correct_text

	# Populate Alpha (left) & Bravo (right) columns.
	_clear_container(_alpha_col)
	_clear_container(_bravo_col)
	_add_column_header(_alpha_col, TranslationServer.translate("TEAM_ALPHA"), Color(0.45, 0.78, 1.0, 1.0))
	_add_column_header(_bravo_col, TranslationServer.translate("TEAM_BRAVO"), Color(1.0, 0.45, 0.45, 1.0))

	var seats_data: Dictionary = reveal_data.get("seats", {})
	for seat_id: String in MatchStats.SEAT_IDS:
		var s_entry: Dictionary = seats_data.get(seat_id, {})
		if s_entry.is_empty() or not bool(s_entry.get("included_in_act", true)):
			continue
		var s_team: int = int(s_entry.get("team", GameTypes.Team.ALPHA))
		var meta: Dictionary = (seats_meta.get(seat_id, {}) as Dictionary).duplicate(true)
		for key_name: String in ["display_name", "player_name", "name", "is_bot", "is_human"]:
			if s_entry.has(key_name) and not meta.has(key_name):
				meta[key_name] = s_entry[key_name]
		if str(meta.get("display_name", meta.get("name", ""))).strip_edges().is_empty():
			var fallback_name: String = str(s_entry.get("display_name", s_entry.get("player_name", ""))).strip_edges()
			if not fallback_name.is_empty():
				meta["display_name"] = fallback_name
		var role_id: int = int(s_entry.get("role", GameTypes.PieceRole.KNIGHT))
		var p_name: String = MatchStats.format_seat_display_name(seat_id, meta, _get_piece_name(role_id), local_piece_id, is_local_match)
		var answered: bool = bool(s_entry.get("answered", false))
		var ans_str: String = (
			_format_answer_text(question_bank, q_id, s_entry.get("player_answer", null), false)
			if answered
			else TranslationServer.translate("REVEAL_NO_ANSWER")
		)
		var is_ok: bool = bool(s_entry.get("is_correct", false))
		var row_info: Dictionary = {
			"piece_id": seat_id,
			"label": p_name,
			"answer_text": ans_str,
			"is_correct": is_ok,
			"answered": answered,
		}
		(_displayed_rows[s_team] as Array).append(row_info)
		var target_col: VBoxContainer = _alpha_col if s_team == GameTypes.Team.ALPHA else _bravo_col
		_add_seat_row(target_col, p_name, ans_str, is_ok, answered)

	# Team scores summary.
	var before_map: Dictionary = reveal_data.get("team_scores_before", {})
	var after_map: Dictionary = reveal_data.get("team_scores_after", {})
	var a_bef: int = int(before_map.get(GameTypes.Team.ALPHA, before_map.get(str(GameTypes.Team.ALPHA), 0)))
	var a_aft: int = int(after_map.get(GameTypes.Team.ALPHA, after_map.get(str(GameTypes.Team.ALPHA), 0)))
	var b_bef: int = int(before_map.get(GameTypes.Team.BRAVO, before_map.get(str(GameTypes.Team.BRAVO), 0)))
	var b_aft: int = int(after_map.get(GameTypes.Team.BRAVO, after_map.get(str(GameTypes.Team.BRAVO), 0)))
	_scores_label.text = "%s: %d -> %d   |   %s: %d -> %d" % [
		TranslationServer.translate("TEAM_ALPHA"), a_bef, a_aft,
		TranslationServer.translate("TEAM_BRAVO"), b_bef, b_aft,
	]

	_continue_button.text = TranslationServer.translate("UI_BTN_CONTINUE")
	_progress_bar.value = 100.0
	visible = true
	_update_card_width()


func update_progress(time_remaining: float, total_duration: float) -> void:
	if not visible or _progress_bar == null:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_progress_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)


func close_reveal() -> void:
	visible = false


func get_last_reveal_data() -> Dictionary:
	return _last_reveal_data.duplicate(true)


func get_displayed_seat_rows() -> Dictionary:
	return _displayed_rows.duplicate(true)


func get_title_text() -> String:
	return _title_label.text if _title_label != null else ""


func _ensure_built() -> void:
	if _card_panel == null:
		_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.84)
	add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	add_child(center)
	_apply_full_rect(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(960, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.18, 0.98)
	style.border_color = Color(0.95, 0.76, 0.28, 0.96)
	style.set_border_width_all(3)
	style.set_corner_radius_all(18)
	style.set_content_margin_all(28)
	_card_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 30)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.36, 1.0))
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_title_label)

	_outcome_label = Label.new()
	_outcome_label.add_theme_font_size_override("font_size", 24)
	_outcome_label.add_theme_color_override("font_color", Color(0.84, 0.92, 1.0, 1.0))
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_outcome_label)

	_risk_banner = PanelContainer.new()
	_risk_banner.visible = false
	var r_style := StyleBoxFlat.new()
	r_style.bg_color = Color(0.24, 0.18, 0.06, 0.96)
	r_style.border_color = Color(1.0, 0.80, 0.24, 1.0)
	r_style.set_border_width_all(2)
	r_style.set_corner_radius_all(10)
	r_style.set_content_margin_all(10)
	_risk_banner.add_theme_stylebox_override("panel", r_style)
	vbox.add_child(_risk_banner)

	_risk_label = Label.new()
	_risk_label.add_theme_font_size_override("font_size", 22)
	_risk_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.35, 1.0))
	_risk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_risk_banner.add_child(_risk_label)

	var ans_box := PanelContainer.new()
	var a_style := StyleBoxFlat.new()
	a_style.bg_color = Color(0.10, 0.24, 0.16, 0.96)
	a_style.border_color = Color(0.28, 0.86, 0.48, 0.95)
	a_style.set_border_width_all(2)
	a_style.set_corner_radius_all(12)
	a_style.set_content_margin_all(14)
	ans_box.add_theme_stylebox_override("panel", a_style)
	vbox.add_child(ans_box)

	_correct_answer_label = Label.new()
	_correct_answer_label.add_theme_font_size_override("font_size", 26)
	_correct_answer_label.add_theme_color_override("font_color", Color(0.88, 1.0, 0.90, 1.0))
	_correct_answer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_correct_answer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ans_box.add_child(_correct_answer_label)

	var cols_row := HBoxContainer.new()
	cols_row.add_theme_constant_override("separation", 18)
	vbox.add_child(cols_row)

	_alpha_col = VBoxContainer.new()
	_alpha_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha_col.add_theme_constant_override("separation", 8)
	cols_row.add_child(_alpha_col)

	_bravo_col = VBoxContainer.new()
	_bravo_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bravo_col.add_theme_constant_override("separation", 8)
	cols_row.add_child(_bravo_col)

	_scores_label = Label.new()
	_scores_label.add_theme_font_size_override("font_size", 26)
	_scores_label.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
	_scores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_scores_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(0, 12)
	_progress_bar.max_value = 100.0
	_progress_bar.value = 100.0
	_progress_bar.show_percentage = false
	vbox.add_child(_progress_bar)

	_continue_button = Button.new()
	_continue_button.custom_minimum_size = Vector2(0, 64)
	_continue_button.add_theme_font_size_override("font_size", 24)
	_continue_button.pressed.connect(func() -> void: continue_requested.emit())
	vbox.add_child(_continue_button)


func _add_column_header(col: VBoxContainer, title: String, color: Color) -> void:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 24)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(lbl)


func _add_seat_row(col: VBoxContainer, player_name: String, ans_str: String, is_ok: bool, answered: bool) -> void:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.17, 0.24, 0.95)
	sb.border_color = Color(0.24, 0.84, 0.44, 0.95) if is_ok else (Color(0.86, 0.30, 0.30, 0.88) if answered else Color(0.32, 0.36, 0.44, 0.80))
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	panel.add_child(hbox)

	var name_lbl := Label.new()
	name_lbl.text = player_name
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 20)
	hbox.add_child(name_lbl)

	var ans_lbl := Label.new()
	var mark: String = "[OK]" if is_ok else ("[X]" if answered else "[-]")
	ans_lbl.text = "%s %s" % [ans_str, mark]
	ans_lbl.add_theme_font_size_override("font_size", 20)
	ans_lbl.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55, 1.0) if is_ok else (Color(1.0, 0.50, 0.50, 1.0) if answered else Color(0.68, 0.72, 0.80, 1.0)))
	hbox.add_child(ans_lbl)

	col.add_child(panel)


func _clear_container(ctrl: Control) -> void:
	if ctrl == null:
		return
	for child: Node in ctrl.get_children():
		child.queue_free()


func _format_answer_text(bank: QuestionBank, q_id: String, ans: Variant, _is_correct_val: bool) -> String:
	if ans == null:
		return TranslationServer.translate("REVEAL_NO_ANSWER")
	if bank == null or q_id.is_empty():
		return str(ans)
	var raw_q: Dictionary = bank.get_question_raw(q_id)
	var q_type: String = str(raw_q.get("type", ""))
	if q_type == "multiple_choice":
		var idx: int = int(ans)
		var loc_q: Dictionary = bank.get_localized_question(q_id, TranslationServer.get_locale())
		var opts: Array = loc_q.get("options", [])
		if idx >= 0 and idx < opts.size():
			return "%s) %s" % ["ABCD".substr(idx, 1), str(opts[idx])]
		return str(idx)
	if q_type == "numeric_estimation":
		var loc_q: Dictionary = bank.get_localized_question(q_id, TranslationServer.get_locale())
		var unit_str: String = str(loc_q.get("unit", ""))
		var num_str: String = str(snappedf(float(ans), 0.01))
		if num_str.ends_with(".0"):
			num_str = num_str.left(num_str.length() - 2)
		return ("%s %s" % [num_str, unit_str]).strip_edges()
	return str(ans).to_upper()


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
	var target_w: float = floorf(size.x * 0.92) if size.x > 0.0 else 960.0
	_card_panel.custom_minimum_size = Vector2(maxf(320.0, target_w), 0.0)


func _team_label(team: int) -> String:
	return TranslationServer.translate("TEAM_ALPHA") if team == GameTypes.Team.ALPHA else TranslationServer.translate("TEAM_BRAVO")


func _coord_to_algebraic(coord: Vector2i) -> String:
	if not GameTypes.is_valid_coord(coord):
		return ""
	var files := "abcdefgh"
	return "%s%d" % [files.substr(coord.x, 1), coord.y + 1]


func _get_piece_name(role: int) -> String:
	match role:
		GameTypes.PieceRole.KNIGHT:
			return TranslationServer.translate("PIECE_KNIGHT_NAME")
		GameTypes.PieceRole.ROOK:
			return TranslationServer.translate("PIECE_ROOK_NAME")
		GameTypes.PieceRole.BISHOP:
			return TranslationServer.translate("PIECE_BISHOP_NAME")
		GameTypes.PieceRole.QUEEN:
			return TranslationServer.translate("PIECE_QUEEN_NAME")
		GameTypes.PieceRole.PAWN:
			return TranslationServer.translate("PIECE_PAWN_NAME")
	return ""
