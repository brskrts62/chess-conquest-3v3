extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const RoleSelectView = preload("res://scripts/ui/role_select_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v1.9.1 UI Polish Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	await _test_role_select_2col_and_cards()
	await _test_lobby_copy_and_role_buttons()
	await _test_turn_reveal_card_polish()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V19_1_TESTS_PASSED")
	quit(0)


func _collect_visible_labels(node: Node, out: Array[Label]) -> void:
	if node is Control and not (node as Control).visible:
		return
	if node is Label:
		out.append(node as Label)
	for child in node.get_children():
		_collect_visible_labels(child, out)


func _rect_inside(rect: Rect2, vp: Vector2, tol: float = 2.0) -> bool:
	return (
		rect.position.x >= -tol
		and rect.position.y >= -tol
		and rect.end.x <= vp.x + tol
		and rect.end.y <= vp.y + tol
	)


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _test_role_select_2col_and_cards() -> void:
	var rs := RoleSelectView.new()
	root.add_child(rs)
	rs.set_anchors_preset(Control.PRESET_TOP_LEFT)
	rs.size = Vector2(1280, 720)
	rs._apply_responsive_layout()
	await process_frame
	await process_frame

	_assert(rs._backdrop_3d != null and rs._backdrop_3d.visible, "RoleSelectView renders live 3D backdrop")
	_assert(not rs._columns.vertical, "RoleSelectView uses horizontal 2-column layout at 1280x720")

	var roles_rect: Rect2 = rs._roles_panel.get_global_rect()
	var settings_rect: Rect2 = rs._settings_panel.get_global_rect()
	_assert(roles_rect.position.x < settings_rect.position.x, "Role cards column is strictly left of settings column")
	_assert(not roles_rect.intersects(settings_rect), "Role cards column and settings column do not overlap")
	_assert(_rect_inside(roles_rect, Vector2(1280, 720)), "Role cards column fits inside 1280x720")
	_assert(_rect_inside(settings_rect, Vector2(1280, 720)), "Settings column fits inside 1280x720")
	_assert(_rect_inside(rs._start_button.get_global_rect(), Vector2(1280, 720)), "Start Match button fits inside 1280x720")

	_assert(rs._role_cards.size() == 5, "RoleSelectView displays all 5 piece roles")
	for info: Dictionary in rs._role_cards:
		var card: PanelContainer = info["card"]
		var crect: Rect2 = card.get_global_rect()
		_assert(card.visible and crect.size.y >= 48.0, "Role card %s is visible and uncrushed (h=%.1f)" % [str(info["name_key"]), crect.size.y])
		_assert(_rect_inside(crect, Vector2(1280, 720)), "Role card %s fits inside 1280x720" % str(info["name_key"]))

	# Portrait fallback check
	rs.size = Vector2(360, 640)
	rs._apply_responsive_layout()
	await process_frame
	_assert(rs._columns.vertical, "RoleSelectView falls back to single column on portrait 360x640")

	root.remove_child(rs)
	rs.free()


func _test_lobby_copy_and_role_buttons() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null:
		locale_mgr.call("set_locale", "tr", false)
	else:
		TranslationServer.set_locale("tr")

	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)
	lobby.set_anchors_preset(Control.PRESET_TOP_LEFT)
	lobby.size = Vector2(1280, 720)
	lobby._apply_responsive_layout()

	for web_flag: bool in [false, true]:
		lobby.set_web_mode_for_test(web_flag)
		lobby.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
		await process_frame
		await process_frame

		var labels: Array[Label] = []
		_collect_visible_labels(lobby, labels)
		for lbl: Label in labels:
			_assert(not lbl.text.contains("WebSocket sunucu URL"), "No technical 'WebSocket sunucu URL' in lobby (web=%s)" % str(web_flag))
			_assert(not lbl.text.contains("WebSocket server URL"), "No technical 'WebSocket server URL' in lobby (web=%s)" % str(web_flag))

	for r_id: Variant in lobby._role_buttons.keys():
		var btn: Button = lobby._role_buttons[r_id] as Button
		var sb_norm: StyleBoxFlat = btn.get_theme_stylebox("normal") as StyleBoxFlat
		var sb_dis: StyleBoxFlat = btn.get_theme_stylebox("disabled") as StyleBoxFlat
		_assert(sb_norm != null and sb_norm.border_width_top >= 1, "Lobby role button %s has normal border" % btn.text)
		_assert(sb_dis != null and sb_dis.border_width_top >= 1, "Lobby role button %s has disabled border" % btn.text)

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)
	root.remove_child(lobby)
	lobby.free()


func _test_turn_reveal_card_polish() -> void:
	var bank := QuestionBank.new()
	_assert(bank.load_from_file() == OK, "QuestionBank loads for TurnRevealCard test")

	var mc_id: String = ""
	var num_id: String = ""
	for q_id: String in bank.get_all_question_ids():
		var raw_q: Dictionary = bank.get_question_raw(q_id)
		var q_type: String = str(raw_q.get("type", ""))
		if mc_id.is_empty() and q_type == "multiple_choice":
			mc_id = q_id
		elif num_id.is_empty() and q_type == "numeric_estimation":
			num_id = q_id
		if not mc_id.is_empty() and not num_id.is_empty():
			break

	_assert(not mc_id.is_empty(), "Found sample multiple_choice question")
	_assert(not num_id.is_empty(), "Found sample numeric_estimation question")

	var card := TurnRevealCard.new()
	root.add_child(card)
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.size = Vector2(1280, 720)

	# Pass an unloaded QuestionBank.new() to verify TurnRevealCard auto-loads options instead of leaking '0'/'1'
	var mc_raw: Dictionary = bank.get_question_raw(mc_id)
	var mc_correct_idx: int = int(mc_raw.get("correct_index", 0))
	var mc_wrong_idx: int = (mc_correct_idx + 1) % 4
	card.open_reveal({
		"turn": 3,
		"category": str(mc_raw.get("category", "history")),
		"question_id": mc_id,
		"question_type": "multiple_choice",
		"correct_answer": mc_correct_idx,
		"captured_by_team": GameTypes.Team.ALPHA,
		"target_coord": [3, 4],
		"team_scores_before": {GameTypes.Team.ALPHA: 10, GameTypes.Team.BRAVO: 10},
		"team_scores_after": {GameTypes.Team.ALPHA: 20, GameTypes.Team.BRAVO: 10},
		"seats": {
			"alpha_0": {"team": GameTypes.Team.ALPHA, "role": GameTypes.PieceRole.KNIGHT, "answered": true, "player_answer": mc_correct_idx, "is_correct": true, "included_in_act": true},
			"bravo_0": {"team": GameTypes.Team.BRAVO, "role": GameTypes.PieceRole.ROOK, "answered": true, "player_answer": mc_wrong_idx, "is_correct": false, "included_in_act": true},
		},
	}, QuestionBank.new(), {}, "alpha_0", true)
	await process_frame
	await process_frame

	_assert(_rect_inside(card._card_panel.get_global_rect(), Vector2(1280, 720)), "TurnRevealCard fits inside 1280x720")
	var expected_prefix: String = "%s) " % "ABCD".substr(mc_correct_idx, 1)
	_assert(card._correct_answer_label.text.contains(expected_prefix), "TurnRevealCard displays formatted option text (got '%s')" % card._correct_answer_label.text)
	_assert(not card._correct_answer_label.text.ends_with(": %d" % mc_correct_idx), "TurnRevealCard does not leak raw option index")

	var labels: Array[Label] = []
	_collect_visible_labels(card, labels)
	for lbl: Label in labels:
		_assert(not lbl.text.contains("[OK]") and not lbl.text.contains("[X]"), "No raw '[OK]' or '[X]' in TurnRevealCard (got '%s')" % lbl.text)

	# Numeric estimation test
	var num_raw: Dictionary = bank.get_question_raw(num_id)
	var num_val: float = float(num_raw.get("correct_value", 300))
	card.open_reveal({
		"turn": 8,
		"category": str(num_raw.get("category", "science")),
		"question_id": num_id,
		"question_type": "numeric_estimation",
		"correct_answer": num_val,
		"team_scores_before": {GameTypes.Team.ALPHA: 20, GameTypes.Team.BRAVO: 10},
		"team_scores_after": {GameTypes.Team.ALPHA: 20, GameTypes.Team.BRAVO: 20},
		"seats": {
			"alpha_0": {"team": GameTypes.Team.ALPHA, "role": GameTypes.PieceRole.KNIGHT, "answered": true, "player_answer": num_val, "is_correct": true, "included_in_act": true},
		},
	}, bank, {}, "alpha_0", true)
	await process_frame
	var num_labels: Array[Label] = []
	_collect_visible_labels(card, num_labels)
	for lbl: Label in num_labels:
		_assert(not lbl.text.contains("[OK]") and not lbl.text.contains("[X]"), "Numeric TurnRevealCard has no raw '[OK]' or '[X]'")

	root.remove_child(card)
	card.free()
