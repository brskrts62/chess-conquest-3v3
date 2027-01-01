extends SceneTree

const MainSceneRes: PackedScene = preload("res://scenes/main.tscn")
const OnlineMatchBridgeScript := preload("res://scripts/network/online_match_bridge.gd")
const MatchManagerScript := preload("res://scripts/core/match_manager.gd")
const BoardStateScript := preload("res://scripts/core/board_state.gd")
const ChessEngineScript := preload("res://scripts/core/chess_engine.gd")
const GameTypesScript := preload("res://scripts/core/game_types.gd")
const QuestionBankScript := preload("res://scripts/core/question_bank.gd")

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: " + msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", "tr")
	root.size = Vector2i(1280, 720)

	var scene: Node = MainSceneRes.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	# 1. Start Local Match from MainScene
	scene.call("_on_role_confirmed", GameTypesScript.PieceRole.PAWN)
	await process_frame
	await process_frame

	_assert(int(scene.get("_screen_state")) == 2, "MainScene should be in IN_MATCH state (2), got %d" % int(scene.get("_screen_state")))

	var mm = scene.get("_match_manager")
	_assert(mm != null, "MatchManager should exist")
	_assert(int(mm.get_phase()) == MatchManagerScript.TurnPhase.SELECTION, "Local match must start directly in SELECTION phase, not READY/Hazir (got %d)" % int(mm.get_phase()))

	var hud = scene.get("_hud")
	_assert(hud != null, "HudPanel should exist")
	var turn_text: String = str(hud.call("get_turn_label_text"))
	_assert(turn_text.contains("Rapid (10+0)"), "Top-left bar should contain 'Rapid (10+0)', got: %s" % turn_text)
	_assert(turn_text.contains("Hamle 1"), "Top-left bar should contain 'Hamle 1', got: %s" % turn_text)
	_assert(turn_text.to_upper().contains("BEYAZ"), "Top-left bar should contain 'BEYAZIN SIRASI', got: %s" % turn_text)
	_assert(not turn_text.contains("1. Perde"), "Top-left bar must NOT contain '1. Perde', got: %s" % turn_text)
	_assert(not turn_text.contains("1/19"), "Top-left bar must NOT contain '1/19', got: %s" % turn_text)
	_assert(not turn_text.contains("Hazır"), "Top-left bar must NOT contain 'Hazır', got: %s" % turn_text)

	var banner: Label = hud.get("_turn_banner_label")
	_assert(banner != null and banner.visible, "Top-center turn banner should be visible at match start")
	_assert(banner != null and banner.text.to_upper().contains("BEYAZ"), "Top-center turn banner should indicate White's turn, got: %s" % (banner.text if banner else ""))

	var alpha_hp: Label = hud.get("_alpha_hp_label")
	var bravo_hp: Label = hud.get("_bravo_hp_label")
	var alpha_score: Label = hud.get("_alpha_score_label")
	var bravo_score: Label = hud.get("_bravo_score_label")
	_assert(alpha_hp != null and alpha_hp.text.contains("BEYAZ (Alfa)"), "Alpha header should be 'BEYAZ (Alfa)', got: %s" % (alpha_hp.text if alpha_hp else ""))
	_assert(bravo_hp != null and bravo_hp.text.contains("SİYAH (Bravo)"), "Bravo header should be 'SİYAH (Bravo)', got: %s" % (bravo_hp.text if bravo_hp else ""))
	_assert(alpha_hp != null and not alpha_hp.text.contains("HP"), "Alpha header must NOT contain 'HP', got: %s" % alpha_hp.text)
	_assert(bravo_hp != null and not bravo_hp.text.contains("HP"), "Bravo header must NOT contain 'HP', got: %s" % bravo_hp.text)
	_assert(alpha_score != null and not alpha_score.text.contains("Puan"), "Alpha diff must NOT contain 'Puan', got: %s" % alpha_score.text)
	_assert(bravo_score != null and not bravo_score.text.contains("Puan"), "Bravo diff must NOT contain 'Puan', got: %s" % bravo_score.text)

	# Check single Surrender + Draw Offer row
	var surrender_btn: Button = hud.get("_surrender_button")
	var draw_btn: Button = hud.get("_offer_draw_button")
	_assert(surrender_btn != null and surrender_btn.visible and not surrender_btn.disabled, "Surrender button should be visible and enabled")
	_assert(draw_btn != null and draw_btn.visible, "Draw offer button should be visible")
	var surrender_count: int = _count_buttons_matching(scene, "Teslim Ol")
	_assert(surrender_count == 1, "There should be exactly 1 'Teslim Ol' button in HUD, found %d" % surrender_count)

	# Check tactical tool medallions have non-empty labels
	var tool_btns: Array = hud.get("_tactical_tool_buttons")
	_assert(tool_btns.size() == 3, "Should have 3 tactical medallion buttons, got %d" % tool_btns.size())
	for btn_var in tool_btns:
		var btn: Button = btn_var
		_assert(btn != null and btn.text.strip_edges().length() > 3, "Tactical medallion button should have non-empty label, got: '%s'" % (btn.text if btn else ""))

	# Check closed overlays are invisible and MOUSE_FILTER_IGNORE
	for overlay_name in ["_question_modal", "_auction_panel", "_turn_reveal_card", "_promotion_panel", "_rules_modal", "_golden_final_panel", "_surrender_confirm_overlay"]:
		var ov: Node = scene.get(overlay_name)
		if ov != null and ov is Control:
			var ctrl: Control = ov
			_assert(not ctrl.visible, "Overlay %s must be hidden at match start" % overlay_name)
			_assert(ctrl.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed overlay %s must have MOUSE_FILTER_IGNORE (got %d)" % [overlay_name, ctrl.mouse_filter])

	# Check 3D board hides Inlay_3Star_* and creates CenterGoldTicks
	var b3d = scene.get("_board_view_3d")
	_assert(b3d != null, "BoardView3D should exist")
	if b3d != null:
		var stars_visible: int = _count_visible_3star_inlays(b3d)
		_assert(stars_visible == 0, "All Inlay_3Star_* meshes must be hidden in v3.0.1, found %d visible" % stars_visible)
		var ticks_node: Node = b3d.find_child("CenterGoldTicks", true, false)
		_assert(ticks_node != null, "BoardView3D should have CenterGoldTicks node for d4/e4/d5/e5")

	# 2. Check clocks tick immediately on White's turn
	var before_w: float = float(mm.get_team_clock(GameTypesScript.Team.ALPHA))
	var before_b: float = float(mm.get_team_clock(GameTypesScript.Team.BRAVO))
	scene.call("_process", 1.2)
	var after_w: float = float(mm.get_team_clock(GameTypesScript.Team.ALPHA))
	var after_b: float = float(mm.get_team_clock(GameTypesScript.Team.BRAVO))
	_assert(after_w < before_w - 0.5, "White clock must tick down during SELECTION (before=%.2f, after=%.2f)" % [before_w, after_w])
	_assert(is_equal_approx(after_b, before_b), "Black clock must NOT tick during White's turn (before=%.2f, after=%.2f)" % [before_b, after_b])

	# 3. Real board move e2 -> e4 and Black bot reply
	var e2 := Vector2i(4, 1)
	var e4 := Vector2i(4, 3)
	if b3d != null:
		var selected_ok: bool = bool(b3d.call("select_piece_at", e2))
		_assert(selected_ok, "Selecting White pawn on e2 should succeed")
		b3d.emit_signal("chess_move_selected", e2, e4)
	else:
		mm.submit_chess_move("alpha_0", e2, e4)

	await process_frame
	var board: BoardState = mm.get_board()
	_assert(board.get_piece_at(e2) == null, "e2 should be empty after e2->e4")
	_assert(board.get_piece_at(e4) != null, "e4 should have White pawn after e2->e4")
	_assert(board.side_to_move == GameTypesScript.Team.BRAVO, "Turn should pass to Black after e2->e4")

	# Step _process so LocalBotAI executes Black's move
	var bot_replied: bool = false
	for _i in range(40):
		scene.call("_process", 0.2)
		if mm.get_board().side_to_move == GameTypesScript.Team.ALPHA or int(mm.get_phase()) != MatchManagerScript.TurnPhase.SELECTION:
			bot_replied = true
			break
	_assert(bot_replied, "Black bot should reply with a legal move or trigger duel after quiet move e2->e4")

	# 4. Trigger center capture duel (e4 x d5) cleanly on MatchManager
	var mm2 := MatchManagerScript.new()
	mm2.apply_match_settings({"time_control": GameTypesScript.TimeControlPreset.RAPID_10_0})
	var start_err: Error = mm2.start_match([], [], QuestionBankScript.DEFAULT_QUESTIONS_PATH, "tr")
	_assert(start_err == OK, "MatchManager2 start_match should succeed")
	var m1: Dictionary = mm2.submit_chess_move("alpha_0", Vector2i(4, 1), Vector2i(4, 3))
	_assert(bool(m1.get("ok", false)), "Setup e2->e4 should succeed")
	var m2: Dictionary = mm2.submit_chess_move("bravo_0", Vector2i(3, 6), Vector2i(3, 4))
	_assert(bool(m2.get("ok", false)), "Setup d7->d5 should succeed")
	var cap: Dictionary = mm2.submit_chess_move("alpha_0", Vector2i(4, 3), Vector2i(3, 4))
	_assert(bool(cap.get("ok", false)), "Capture e4xd5 should be accepted")
	_assert(int(mm2.get_phase()) == MatchManagerScript.TurnPhase.AUCTION, "Center capture e4xd5 should enter AUCTION phase (got %d)" % int(mm2.get_phase()))
	mm2.submit_auction_bid("alpha_0", 10)
	mm2.submit_auction_bid("bravo_0", 5)
	_assert(int(mm2.get_phase()) == MatchManagerScript.TurnPhase.QUESTION, "After auction bids, phase should enter QUESTION (got %d)" % int(mm2.get_phase()))
	var q_payload: Dictionary = mm2.get_duel_question_for_team(GameTypesScript.Team.ALPHA)
	_assert(not q_payload.is_empty(), "QUESTION phase should provide an active question payload")
	mm2.submit_answer("alpha_0", 0)
	_assert(int(mm2.get_phase()) in [MatchManagerScript.TurnPhase.QUESTION, MatchManagerScript.TurnPhase.RESOLUTION, MatchManagerScript.TurnPhase.SELECTION], "Submitting duel answer should keep match flowing (got %d)" % int(mm2.get_phase()))

	# 5. Test HUD buttons: Tema, Dil, ?, Teslim Ol, Menü
	scene.call("_on_theme_cycle_requested")
	await process_frame
	var theme_mgr: Node = root.get_node_or_null("ThemeManager")
	if theme_mgr != null:
		theme_mgr.call("set_theme", "royal_gold", false)
		theme_mgr.call("clear_saved_theme")
	scene.call("_on_language_cycle_requested")
	await process_frame
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", "tr")
	hud.call("_refresh_localized_texts")
	await process_frame
	scene.call("_open_rules_modal")
	await process_frame
	var rules_modal = scene.get("_rules_modal")
	_assert(rules_modal != null and rules_modal.visible, "Rules modal '?' button should open RulesModal")
	if rules_modal != null:
		rules_modal.call("close_modal")
	await process_frame
	_assert(rules_modal != null and not rules_modal.visible, "RulesModal should close cleanly")
	scene.call("_on_surrender_requested")
	await process_frame
	_assert(bool(scene.call("is_surrender_confirm_visible")), "Surrender button should open confirmation overlay")
	scene.call("_on_surrender_confirm_cancelled")
	await process_frame
	_assert(not bool(scene.call("is_surrender_confirm_visible")), "Cancelling surrender should close confirmation overlay")
	scene.call("_on_menu_requested")
	await process_frame
	_assert(int(scene.get("_screen_state")) == 0, "Menu button should return to MAIN_MENU (0), got %d" % int(scene.get("_screen_state")))

	# 6. OnlineMatchBridge start + legacy server warning check
	var bridge := OnlineMatchBridgeScript.new()
	root.add_child(bridge)
	await process_frame
	var warn_box := {"keys": []}
	bridge.server_compatibility_warning.connect(func(k: String) -> void:
		warn_box["keys"].append(k)
	)
	var b_start := BoardStateScript.new()
	ChessEngineScript.setup_standard_position(b_start)
	var roster := {
		"alpha_0": {"seat_id": "alpha_0", "team": GameTypesScript.Team.ALPHA, "peer_id": 1, "is_bot": false, "name": "White"},
		"bravo_0": {"seat_id": "bravo_0", "team": GameTypesScript.Team.BRAVO, "peer_id": 2, "is_bot": false, "name": "Black"},
	}
	var snap_v3 := {
		"protocol_version": 3,
		"phase": MatchManagerScript.TurnPhase.SELECTION,
		"phase_time_remaining": 600.0,
		"phase_duration": 600.0,
		"alpha_clock": 600.0,
		"bravo_clock": 600.0,
		"side_to_move": GameTypesScript.Team.ALPHA,
		"fullmove_number": 1,
		"settings": {"time_control": GameTypesScript.TimeControlPreset.RAPID_10_0},
	}
	bridge.call("_apply_match_started", roster, b_start.to_dict(), snap_v3)
	_assert(int(bridge.get_current_phase()) == MatchManagerScript.TurnPhase.SELECTION, "OnlineMatchBridge v3 start must enter SELECTION immediately")
	_assert(warn_box["keys"].is_empty(), "v3 server snapshot should NOT emit compatibility warning")

	# Legacy server snapshot (missing protocol_version and alpha_clock)
	var snap_legacy := {
		"phase": 0,
		"turn_number": 1,
	}
	bridge.call("_apply_match_started", roster, b_start.to_dict(), snap_legacy)
	_assert(warn_box["keys"].has("ERR_SERVER_VERSION_MISMATCH"), "Legacy server snapshot must emit ERR_SERVER_VERSION_MISMATCH warning")
	_assert(int(bridge.get_current_phase()) == MatchManagerScript.TurnPhase.SELECTION, "Legacy server fallback must still stay playable in SELECTION")

	bridge.queue_free()
	scene.queue_free()
	await process_frame

	if _failures.is_empty():
		print("PASS: test_v30_1_playable_end_to_end")
		quit(0)
	else:
		print("FAIL: test_v30_1_playable_end_to_end (%d failures)" % _failures.size())
		quit(1)


func _count_buttons_matching(node: Node, substr: String) -> int:
	var count: int = 0
	if node is Button and node.visible and (node as Button).text.contains(substr):
		count += 1
	for ch in node.get_children():
		count += _count_buttons_matching(ch, substr)
	return count


func _count_visible_3star_inlays(node: Node) -> int:
	var count: int = 0
	if node is MeshInstance3D and String(node.name).contains("3Star") and (node as MeshInstance3D).visible:
		count += 1
	for ch in node.get_children():
		count += _count_visible_3star_inlays(ch)
	return count
