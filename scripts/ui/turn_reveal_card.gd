class_name TurnRevealCard
extends Control
## High-contrast 6-player Open Answer & Turn Result Card shown for 4-6s after each question.
## Displays exact correct answer, Alpha (left) vs Bravo (right) answers & correctness badges,
## tile capture/defense outcome, Center +5 bonus, Golden Final risk multipliers, and auto-progress bar.

signal continue_requested

const GameTypes = preload("res://scripts/core/game_types.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

var _card_panel: PanelContainer
var _title_label: Label
var _outcome_label: Label
var _risk_banner: PanelContainer
var _risk_label: Label
var _correct_answer_label: Label
var _fact_label: Label
var _alpha_col: VBoxContainer
var _bravo_col: VBoxContainer
var _seats_scroll: ScrollContainer
var _scores_panel: PanelContainer
var _alpha_score_label: Label
var _bravo_score_label: Label
var _scores_label: Label
var _progress_bar: ProgressBar
var _continue_button: Button

var _fallback_question_bank: QuestionBank = null
var _last_reveal_data: Dictionary = {}
var _displayed_rows: Dictionary = {
	GameTypes.Team.ALPHA: [],
	GameTypes.Team.BRAVO: [],
}


func _ready() -> void:
	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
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

	var active_bank: QuestionBank = _resolve_question_bank(question_bank)
	var is_duel_reveal: bool = bool(reveal_data.get("is_duel_reveal", false)) or reveal_data.has("attacker_team")
	if is_duel_reveal:
		_open_duel_reveal(reveal_data, active_bank)
		return

	var turn_num: int = int(reveal_data.get("turn", 1))
	var total_turns: int = int(reveal_data.get("total_turns", GameTypes.GOLDEN_FINAL_TURN))
	var overtime_start: int = int(reveal_data.get("overtime_start_turn", total_turns + 1))
	var cat_key: String = QuestionBank.get_category_localization_key(str(reveal_data.get("category", "")))
	var turn_seg: String = ""
	if turn_num >= overtime_start:
		turn_seg = "%s • %s" % [TranslationServer.translate("ACT_OVERTIME"), TranslationServer.translate("HUD_TURN") % turn_num]
	elif total_turns == 19:
		turn_seg = TranslationServer.translate("HUD_TURN_OF_19") % turn_num
	else:
		turn_seg = TranslationServer.translate("HUD_TURN_OF_N") % [turn_num, total_turns]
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
	var q_type_hint: String = str(reveal_data.get("question_type", ""))
	var correct_text: String = _format_answer_text(active_bank, q_id, reveal_data.get("correct_answer", null), true, q_type_hint)
	_correct_answer_label.text = TranslationServer.translate("REVEAL_CORRECT_ANSWER") % correct_text
	if _fact_label != null:
		var fact_str: String = active_bank.get_question_fact(q_id) if active_bank != null and active_bank.has_method("get_question_fact") else ""
		if fact_str.is_empty():
			_fact_label.visible = false
		else:
			_fact_label.text = TranslationServer.translate("REVEAL_FACT_PREFIX") % fact_str
			_fact_label.visible = true

	# Populate Alpha (left) & Bravo (right) columns.
	_clear_container(_alpha_col)
	_clear_container(_bravo_col)
	_add_column_header(_alpha_col, TranslationServer.translate("TEAM_ALPHA"), UiStyle.TEAM_ALPHA)
	_add_column_header(_bravo_col, TranslationServer.translate("TEAM_BRAVO"), UiStyle.TEAM_BRAVO)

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
			_format_answer_text(active_bank, q_id, s_entry.get("player_answer", null), false, q_type_hint)
			if answered
			else TranslationServer.translate("REVEAL_NO_ANSWER")
		)
		var is_ok: bool = bool(s_entry.get("is_correct", false))
		var seat_streak: int = int(s_entry.get("streak", 0))
		var has_speed_bonus: bool = bool(s_entry.get("speed_bonus", false))
		var bonus_tags: Array[String] = []
		if seat_streak >= GameTypes.HOT_STREAK_THRESHOLD:
			bonus_tags.append(TranslationServer.translate("HUD_STREAK_BADGE_FMT") % seat_streak)
		if has_speed_bonus:
			bonus_tags.append(TranslationServer.translate("REVEAL_SPEED_BONUS_BADGE"))
		var row_info: Dictionary = {
			"piece_id": seat_id,
			"label": p_name,
			"answer_text": ans_str,
			"is_correct": is_ok,
			"answered": answered,
		}
		(_displayed_rows[s_team] as Array).append(row_info)
		var target_col: VBoxContainer = _alpha_col if s_team == GameTypes.Team.ALPHA else _bravo_col
		_add_seat_row(target_col, p_name, ans_str, is_ok, answered, " ".join(bonus_tags))

	if _seats_scroll != null:
		var max_rows: int = maxi((_displayed_rows[GameTypes.Team.ALPHA] as Array).size(), (_displayed_rows[GameTypes.Team.BRAVO] as Array).size())
		var est_h: float = 28.0 + float(maxi(1, max_rows)) * 31.0
		_seats_scroll.custom_minimum_size = Vector2(0.0, minf(196.0, est_h))

	if _scores_panel != null:
		_scores_panel.visible = true
	if _bravo_score_label != null:
		_bravo_score_label.visible = true
	if _alpha_score_label != null:
		_alpha_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_alpha_score_label.add_theme_color_override("font_color", UiStyle.TEAM_ALPHA)
	_outcome_label.add_theme_font_size_override("font_size", 12)
	_outcome_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	if _scores_panel != null and _scores_panel.get_child_count() > 0:
		var s_hbox := _scores_panel.get_child(0)
		if s_hbox != null and s_hbox.get_child_count() > 1:
			s_hbox.get_child(1).visible = not (bool(_last_reveal_data.get("is_duel_reveal", false)) or _last_reveal_data.has("attacker_team"))
	# Team scores summary.
	var before_map: Dictionary = reveal_data.get("team_scores_before", {})
	var after_map: Dictionary = reveal_data.get("team_scores_after", {})
	var a_bef: int = int(before_map.get(GameTypes.Team.ALPHA, before_map.get(str(GameTypes.Team.ALPHA), 0)))
	var a_aft: int = int(after_map.get(GameTypes.Team.ALPHA, after_map.get(str(GameTypes.Team.ALPHA), 0)))
	var b_bef: int = int(before_map.get(GameTypes.Team.BRAVO, before_map.get(str(GameTypes.Team.BRAVO), 0)))
	var b_aft: int = int(after_map.get(GameTypes.Team.BRAVO, after_map.get(str(GameTypes.Team.BRAVO), 0)))
	var a_text: String = _format_team_score_change(TranslationServer.translate("TEAM_ALPHA"), a_bef, a_aft)
	var b_text: String = _format_team_score_change(TranslationServer.translate("TEAM_BRAVO"), b_bef, b_aft)
	if _alpha_score_label != null:
		_alpha_score_label.text = a_text
	if _bravo_score_label != null:
		_bravo_score_label.text = b_text
	if _scores_label != null:
		_scores_label.text = "%s   |   %s" % [a_text, b_text]

	_continue_button.text = TranslationServer.translate("UI_BTN_CONTINUE")
	_progress_bar.value = 100.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_update_card_width()
	UiStyle.animate_modal_open(_card_panel, 0.18)


func _open_duel_reveal(reveal_data: Dictionary, active_bank: QuestionBank) -> void:
	var atk_team: int = int(reveal_data.get("attacker_team", GameTypes.Team.ALPHA))
	var def_team: int = int(reveal_data.get("defender_team", GameTypes.get_enemy_team(atk_team)))
	var atk_wins: bool = bool(reveal_data.get("attacker_wins", false))
	var parried: bool = bool(reveal_data.get("parried", not atk_wins))
	var capture_summary: String = str(reveal_data.get("capture_summary", "")).strip_edges()
	if capture_summary.is_empty():
		var atk_name: String = TranslationServer.translate("HUD_WHITE_ALPHA" if atk_team == GameTypes.Team.ALPHA else "HUD_BLACK_BRAVO")
		var def_name: String = TranslationServer.translate("HUD_WHITE_ALPHA" if def_team == GameTypes.Team.ALPHA else "HUD_BLACK_BRAVO")
		var sq: String = str(reveal_data.get("target_square", ""))
		capture_summary = "%s × %s%s" % [atk_name, def_name, (" • %s" % sq) if not sq.is_empty() else ""]

	_title_label.text = capture_summary
	_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)

	var verdict_key: String = "DUEL_RESULT_PARRIED" if parried else "DUEL_RESULT_CAPTURED"
	var verdict_txt: String = TranslationServer.translate(verdict_key)
	_outcome_label.text = verdict_txt
	_outcome_label.add_theme_color_override("font_color", UiStyle.DANGER.lightened(0.25) if parried else UiStyle.SUCCESS.lightened(0.22))
	_outcome_label.add_theme_font_size_override("font_size", 15)
	_outcome_label.visible = true

	_risk_banner.visible = false

	# Correct answer box + optional 1-line fact
	var q_id: String = str(reveal_data.get("question_id", ""))
	var q_type_hint: String = str(reveal_data.get("question_type", ""))
	var correct_text: String = str(reveal_data.get("correct_answer_text", "")).strip_edges()
	if correct_text.is_empty():
		correct_text = _format_answer_text(active_bank, q_id, reveal_data.get("correct_answer", null), true, q_type_hint)
	_correct_answer_label.text = TranslationServer.translate("REVEAL_CORRECT_ANSWER") % correct_text
	if _fact_label != null:
		var fact_str: String = str(reveal_data.get("fact", "")).strip_edges()
		if fact_str.is_empty() and active_bank != null and not q_id.is_empty():
			fact_str = active_bank.get_question_fact(q_id)
		if fact_str.is_empty():
			_fact_label.visible = false
		else:
			_fact_label.text = TranslationServer.translate("REVEAL_FACT_PREFIX") % fact_str
			_fact_label.visible = true

	# Side-by-side comparison: Alpha (left) vs Bravo (right)
	_clear_container(_alpha_col)
	_clear_container(_bravo_col)
	_add_column_header(_alpha_col, TranslationServer.translate("HUD_WHITE_ALPHA"), UiStyle.TEAM_ALPHA)
	_add_column_header(_bravo_col, TranslationServer.translate("HUD_BLACK_BRAVO"), UiStyle.TEAM_BRAVO)

	var a_sum: Dictionary = reveal_data.get("alpha_summary", {}) as Dictionary
	var b_sum: Dictionary = reveal_data.get("bravo_summary", {}) as Dictionary
	_add_duel_side_card(_alpha_col, a_sum, GameTypes.Team.ALPHA)
	_add_duel_side_card(_bravo_col, b_sum, GameTypes.Team.BRAVO)

	if _seats_scroll != null:
		_seats_scroll.custom_minimum_size = Vector2(0.0, 108.0)

	# Single-line modifier strip: tiebreak / defense +5s / counter-strike / auction / bluff / doctrines
	var mod_parts: Array[String] = []
	var tiebreak_reason: String = str(reveal_data.get("tiebreak_reason", ""))
	var auc: Dictionary = reveal_data.get("auction_result", {}) as Dictionary
	var auc_winner: int = int(auc.get("winner_team", GameTypes.Team.NONE))
	var auc_bid: int = int(auc.get("winning_bid", 0))
	if tiebreak_reason == "attacker_priority":
		var ap_lbl: String = TranslationServer.translate("REVEAL_TIEBREAK_ATTACKER")
		mod_parts.append(ap_lbl if ap_lbl != "REVEAL_TIEBREAK_ATTACKER" else "Saldıran önceliğiyle taşı aldı!")
	elif tiebreak_reason == "iron_defense" or bool(reveal_data.get("iron_defense_triggered", false)):
		var id_lbl: String = TranslationServer.translate("REVEAL_TIEBREAK_IRON_DEFENSE")
		mod_parts.append(id_lbl if id_lbl != "REVEAL_TIEBREAK_IRON_DEFENSE" else "Demir Savunma taşı kurtardı!")
	elif (tiebreak_reason == "auction_defense" or tiebreak_reason == "auction") and auc_winner != GameTypes.Team.NONE and auc_bid > 0:
		var aw_lbl: String = TranslationServer.translate("TEAM_ALPHA" if auc_winner == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		if tiebreak_reason == "auction_defense":
			var ad_fmt: String = TranslationServer.translate("REVEAL_TIEBREAK_AUCTION_DEF")
			mod_parts.append((ad_fmt % [aw_lbl, auc_bid]) if ad_fmt != "REVEAL_TIEBREAK_AUCTION_DEF" else (TranslationServer.translate("DUEL_MOD_AUCTION_FMT") % [aw_lbl, auc_bid]))
		else:
			mod_parts.append(TranslationServer.translate("DUEL_MOD_AUCTION_FMT") % [aw_lbl, auc_bid])
	elif tiebreak_reason == "speed":
		var win_team_s: int = atk_team if atk_wins else def_team
		var win_lbl_s: String = TranslationServer.translate("TEAM_ALPHA" if win_team_s == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		var win_ms: int = int(reveal_data.get("attacker_best_ms" if atk_wins else "defender_best_ms", 0))
		mod_parts.append(TranslationServer.translate("DUEL_MOD_SPEED_FMT") % [win_lbl_s, maxf(0.0, float(win_ms) / 1000.0)])
	var def_clock_bonus: int = int(reveal_data.get("defender_clock_bonus", 0))
	if def_clock_bonus > 0:
		var db_fmt: String = TranslationServer.translate("REVEAL_DEFENSE_CLOCK_BONUS")
		mod_parts.append((db_fmt % def_clock_bonus) if db_fmt != "REVEAL_DEFENSE_CLOCK_BONUS" else ("Savunma ödülü: +%d sn" % def_clock_bonus))
	if bool(reveal_data.get("counter_strike_triggered", false)):
		var cs_lbl: String = TranslationServer.translate("REVEAL_COUNTER_STRIKE")
		mod_parts.append(cs_lbl if cs_lbl != "REVEAL_COUNTER_STRIKE" else "Karşı Darbe! Saldıran taş silindi!")
	var bluff_sec: int = int(reveal_data.get("bluff_penalty_transferred", 0))
	var bluff_rec: int = int(reveal_data.get("bluff_recipient", GameTypes.Team.NONE))
	if bluff_sec > 0 and bluff_rec != GameTypes.Team.NONE:
		var rec_lbl: String = TranslationServer.translate("TEAM_ALPHA" if bluff_rec == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		mod_parts.append(TranslationServer.translate("DUEL_MOD_BLUFF_FMT") % [bluff_sec, rec_lbl])
	var doc_effects: Array = reveal_data.get("doctrine_effects", [])
	if not doc_effects.is_empty():
		var seal_names: Array[String] = []
		for eff_var: Variant in doc_effects:
			if typeof(eff_var) != TYPE_DICTIONARY:
				continue
			var nk: String = str((eff_var as Dictionary).get("name_key", ""))
			if not nk.is_empty():
				var tr_n: String = TranslationServer.translate(nk)
				seal_names.append(tr_n if tr_n != nk else nk)
		if not seal_names.is_empty():
			mod_parts.append("⚔ " + ", ".join(seal_names))

	var mod_line: String = "  •  ".join(mod_parts)
	if _scores_panel != null:
		_scores_panel.visible = not mod_line.is_empty()
	if _alpha_score_label != null:
		_alpha_score_label.text = mod_line
		_alpha_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_alpha_score_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	if _bravo_score_label != null:
		_bravo_score_label.text = ""
		_bravo_score_label.visible = false
	if _scores_label != null:
		_scores_label.text = mod_line

	var cont_txt: String = TranslationServer.translate("UI_BTN_CONTINUE_SPACE")
	_continue_button.text = cont_txt if cont_txt != "UI_BTN_CONTINUE_SPACE" else TranslationServer.translate("UI_BTN_CONTINUE")
	_progress_bar.value = 100.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_update_card_width()
	UiStyle.animate_modal_open(_card_panel, 0.18)


func _add_duel_side_card(col: VBoxContainer, summary: Dictionary, team: int) -> void:
	var answered: bool = bool(summary.get("answered", false))
	var is_ok: bool = bool(summary.get("is_correct", false))
	var ans_text: String = str(summary.get("answer_text", "")).strip_edges()
	if ans_text.is_empty():
		ans_text = TranslationServer.translate("REVEAL_NO_ANSWER")
	var time_sec: float = float(summary.get("response_time", float(summary.get("response_time_ms", 0)) / 1000.0))
	var accent: Color = UiStyle.SUCCESS if is_ok else (UiStyle.DANGER if answered else UiStyle.TEXT_MUTED)
	var border_col: Color = Color(accent.r, accent.g, accent.b, 0.62) if (is_ok or answered) else UiStyle.BORDER_SUBTLE

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, border_col, UiStyle.RADIUS_SM, 1, 10, 8)
	)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	vbox.add_child(top_row)

	var time_lbl := Label.new()
	time_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	time_lbl.text = ("%.1f sn" % time_sec) if (answered and time_sec > 0.0) else "—"
	time_lbl.add_theme_font_size_override("font_size", 11)
	time_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	top_row.add_child(time_lbl)

	var badge_panel := PanelContainer.new()
	badge_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_ELEVATED.lerp(accent, 0.22), Color(accent.r, accent.g, accent.b, 0.78), UiStyle.RADIUS_SM, 1, 7, 2)
	)
	top_row.add_child(badge_panel)

	var badge_lbl := Label.new()
	var badge_key: String = "REVEAL_BADGE_CORRECT" if is_ok else ("REVEAL_BADGE_WRONG" if answered else "REVEAL_BADGE_NONE")
	badge_lbl.text = TranslationServer.translate(badge_key)
	badge_lbl.add_theme_font_size_override("font_size", 11)
	badge_lbl.add_theme_color_override("font_color", accent.lightened(0.28) if (is_ok or answered) else UiStyle.TEXT_SECONDARY)
	badge_panel.add_child(badge_lbl)

	var ans_lbl := Label.new()
	ans_lbl.text = ans_text
	ans_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ans_lbl.add_theme_font_size_override("font_size", 13)
	ans_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY if answered else UiStyle.TEXT_MUTED)
	vbox.add_child(ans_lbl)

	(_displayed_rows[team] as Array).append({
		"team": team,
		"answer_text": ans_text,
		"is_correct": is_ok,
		"answered": answered,
		"response_time": time_sec,
	})
	col.add_child(panel)


func update_progress(time_remaining: float, total_duration: float) -> void:
	if not visible or _progress_bar == null:
		return
	var safe_total: float = maxf(0.01, total_duration)
	_progress_bar.value = clampf((time_remaining / safe_total) * 100.0, 0.0, 100.0)


func close_reveal() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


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
	backdrop.color = Color(0.04, 0.04, 0.035, 0.84)
	add_child(backdrop)
	_apply_full_rect(backdrop)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(scroll)
	_apply_full_rect(scroll)

	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)

	_card_panel = PanelContainer.new()
	_card_panel.custom_minimum_size = Vector2(440, 0)
	_card_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_card_panel.add_theme_stylebox_override("panel", UiStyle.make_museum_modal_panel(16, 12, UiStyle.ACCENT_GOLD))
	center.add_child(_card_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_card_panel.add_child(vbox)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 17)
	_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_title_label, true)
	vbox.add_child(_title_label)
	vbox.add_child(UiStyle.make_diamond_divider(UiStyle.ACCENT_GOLD, 6.0))

	_outcome_label = Label.new()
	_outcome_label.add_theme_font_size_override("font_size", 12)
	_outcome_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_outcome_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_outcome_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_outcome_label)

	_risk_banner = PanelContainer.new()
	_risk_banner.visible = false
	_risk_banner.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_ELEVATED.lerp(UiStyle.ACCENT_GOLD, 0.14), UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 1, 12, 8)
	)
	vbox.add_child(_risk_banner)

	_risk_label = Label.new()
	_risk_label.add_theme_font_size_override("font_size", 14)
	_risk_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_risk_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_risk_banner.add_child(_risk_label)

	var ans_box := PanelContainer.new()
	ans_box.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_SURFACE_INSET.lerp(UiStyle.SUCCESS, 0.16), UiStyle.SUCCESS, UiStyle.RADIUS_SM, 1, 12, 8)
	)
	vbox.add_child(ans_box)

	var ans_vbox := VBoxContainer.new()
	ans_vbox.add_theme_constant_override("separation", 3)
	ans_box.add_child(ans_vbox)

	_correct_answer_label = Label.new()
	_correct_answer_label.add_theme_font_size_override("font_size", 13)
	_correct_answer_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_correct_answer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_correct_answer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ans_vbox.add_child(_correct_answer_label)

	_fact_label = Label.new()
	_fact_label.add_theme_font_size_override("font_size", 12)
	_fact_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_fact_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_fact_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_fact_label.visible = false
	ans_vbox.add_child(_fact_label)

	_seats_scroll = ScrollContainer.new()
	_seats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_seats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_seats_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(_seats_scroll)

	var cols_row := HBoxContainer.new()
	cols_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols_row.add_theme_constant_override("separation", 10)
	_seats_scroll.add_child(cols_row)

	_alpha_col = VBoxContainer.new()
	_alpha_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha_col.add_theme_constant_override("separation", 4)
	cols_row.add_child(_alpha_col)

	_bravo_col = VBoxContainer.new()
	_bravo_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bravo_col.add_theme_constant_override("separation", 4)
	cols_row.add_child(_bravo_col)

	_scores_panel = PanelContainer.new()
	_scores_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 12, 6)
	)
	vbox.add_child(_scores_panel)

	var scores_hbox := HBoxContainer.new()
	scores_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	scores_hbox.add_theme_constant_override("separation", 12)
	_scores_panel.add_child(scores_hbox)

	_alpha_score_label = Label.new()
	_alpha_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_alpha_score_label.add_theme_font_size_override("font_size", 14)
	_alpha_score_label.add_theme_color_override("font_color", UiStyle.TEAM_ALPHA)
	scores_hbox.add_child(_alpha_score_label)

	var score_div := Label.new()
	score_div.text = "|"
	score_div.add_theme_font_size_override("font_size", 14)
	score_div.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	scores_hbox.add_child(score_div)

	_bravo_score_label = Label.new()
	_bravo_score_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bravo_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_bravo_score_label.add_theme_font_size_override("font_size", 14)
	_bravo_score_label.add_theme_color_override("font_color", UiStyle.TEAM_BRAVO)
	scores_hbox.add_child(_bravo_score_label)

	# Keep _scores_label as a hidden summary label for API/test compatibility.
	_scores_label = Label.new()
	_scores_label.visible = false
	vbox.add_child(_scores_label)

	_progress_bar = ProgressBar.new()
	_progress_bar.max_value = 100.0
	_progress_bar.value = 100.0
	UiStyle.style_progress_bar(_progress_bar, 6, UiStyle.ACCENT_GOLD, 3)
	vbox.add_child(_progress_bar)

	_continue_button = Button.new()
	_continue_button.custom_minimum_size = Vector2(0, 32)
	_continue_button.clip_text = false
	_continue_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_primary_button(_continue_button, 5, 12, 3)
	_continue_button.pressed.connect(func() -> void: continue_requested.emit())
	vbox.add_child(_continue_button)


func _add_column_header(col: VBoxContainer, title: String, color: Color) -> void:
	var lbl := Label.new()
	lbl.text = title
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", color)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(lbl)


func _add_seat_row(col: VBoxContainer, player_name: String, ans_str: String, is_ok: bool, answered: bool, bonus_text: String = "") -> void:
	var accent: Color = UiStyle.SUCCESS if is_ok else (UiStyle.DANGER if answered else UiStyle.TEXT_MUTED)
	var border_col: Color = Color(accent.r, accent.g, accent.b, 0.55) if (is_ok or answered) else UiStyle.BORDER_SUBTLE
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, border_col, UiStyle.RADIUS_SM, 1, 6, 3)
	)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	panel.add_child(hbox)

	var name_lbl := Label.new()
	name_lbl.text = player_name if bonus_text.is_empty() else ("%s  %s" % [player_name, bonus_text])
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.add_theme_font_size_override("font_size", 12)
	name_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	hbox.add_child(name_lbl)

	var ans_lbl := Label.new()
	ans_lbl.text = ans_str
	ans_lbl.add_theme_font_size_override("font_size", 12)
	ans_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY if answered else UiStyle.TEXT_MUTED)
	ans_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hbox.add_child(ans_lbl)

	var badge_panel := PanelContainer.new()
	badge_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_ELEVATED.lerp(accent, 0.18), Color(accent.r, accent.g, accent.b, 0.72), UiStyle.RADIUS_SM, 1, 8, 2)
	)
	hbox.add_child(badge_panel)

	var badge_lbl := Label.new()
	var badge_key: String = "REVEAL_BADGE_CORRECT" if is_ok else ("REVEAL_BADGE_WRONG" if answered else "REVEAL_BADGE_NONE")
	badge_lbl.text = TranslationServer.translate(badge_key)
	badge_lbl.add_theme_font_size_override("font_size", 12)
	badge_lbl.add_theme_color_override("font_color", accent.lightened(0.25) if (is_ok or answered) else UiStyle.TEXT_SECONDARY)
	badge_panel.add_child(badge_lbl)

	col.add_child(panel)


func _clear_container(ctrl: Control) -> void:
	if ctrl == null:
		return
	for child: Node in ctrl.get_children():
		child.queue_free()


func _resolve_question_bank(bank: QuestionBank) -> QuestionBank:
	if bank != null:
		if bank.get_question_count() == 0:
			bank.load_from_file()
		return bank
	if _fallback_question_bank == null:
		_fallback_question_bank = QuestionBank.new()
	if _fallback_question_bank.get_question_count() == 0:
		_fallback_question_bank.load_from_file()
	return _fallback_question_bank


func _format_team_score_change(team_name: String, before_val: int, after_val: int) -> String:
	var delta: int = after_val - before_val
	if delta > 0:
		return "%s  %d -> %d (+%d)" % [team_name, before_val, after_val, delta]
	if delta < 0:
		return "%s  %d -> %d (%d)" % [team_name, before_val, after_val, delta]
	return "%s  %d -> %d" % [team_name, before_val, after_val]


func _format_answer_text(
	bank: QuestionBank,
	q_id: String,
	ans: Variant,
	_is_correct_val: bool,
	q_type_hint: String = ""
) -> String:
	if ans == null:
		return TranslationServer.translate("REVEAL_NO_ANSWER")
	if bank == null or q_id.is_empty():
		return str(ans)
	var raw_q: Dictionary = bank.get_question_raw(q_id)
	var q_type: String = str(raw_q.get("type", q_type_hint))
	if q_type == "multiple_choice":
		if typeof(ans) == TYPE_ARRAY:
			var arr_parts: Array[String] = []
			for item: Variant in (ans as Array):
				var a_idx: int = int(item)
				if a_idx >= 0 and a_idx < 4:
					arr_parts.append("ABCD".substr(a_idx, 1))
			return " / ".join(arr_parts) if not arr_parts.is_empty() else str(ans)
		var idx: int = -1
		if typeof(ans) == TYPE_INT or typeof(ans) == TYPE_FLOAT:
			idx = int(ans)
		elif str(ans).strip_edges().is_valid_int():
			idx = str(ans).strip_edges().to_int()
		var loc_q: Dictionary = bank.get_localized_question(q_id, TranslationServer.get_locale())
		var opts: Array = loc_q.get("options", [])
		if idx >= 0 and idx < opts.size():
			return "%s) %s" % ["ABCD".substr(idx, 1), str(opts[idx])]
		if idx >= 0 and idx < 4:
			return "ABCD".substr(idx, 1)
		return str(ans)
	if q_type == "numeric_estimation":
		var loc_q: Dictionary = bank.get_localized_question(q_id, TranslationServer.get_locale())
		var unit_str: String = str(loc_q.get("unit", "")).strip_edges()
		var num_val: float = float(ans)
		var num_str: String = (
			str(int(roundf(num_val)))
			if is_equal_approx(num_val, roundf(num_val))
			else str(snappedf(num_val, 0.01))
		)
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
	var is_duel: bool = bool(_last_reveal_data.get("is_duel_reveal", false)) or _last_reveal_data.has("attacker_team")
	var base_w: float = 520.0 if is_duel else 440.0
	var target_w: float = minf(base_w, floorf(size.x * 0.88)) if size.x > 0.0 else base_w
	_card_panel.custom_minimum_size = Vector2(maxf(300.0, target_w), 0.0)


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
