extends SceneTree
## LoreConquest v2.2.3 verification suite:
## 1) 5v5 seat locking/unlocking (idle preview + server sync, locked blocks join & Fill Bots)
## 2) Act 3 Golden Final (11/19/27) banner clarity (never "YOUR TURN") & seamless risk -> question flow
## 3) Cross-match question variety: 3 consecutive 19-turn matches (57 questions, 0 repeats,
##    balanced categories, zero childish filler, dynamic board categories, flexible tier fallback)

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.2.3 Seat Lock, Golden Final & Question Variety Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	await _test_invariants_version_and_localization()
	await _test_5v5_seat_lock_and_fill_bots()
	await _test_golden_final_banner_and_seamless_flow()
	await _test_question_variety_cross_match_and_dynamic_board()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V22_3_TESTS_PASSED")
	quit(0)


func _test_invariants_version_and_localization() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(
		str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility",
		"Web renderer remains gl_compatibility"
	)

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(
		exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false,
		"Web export thread_support remains false"
	)

	var menu := MainMenuView.new()
	root.add_child(menu)
	await process_frame
	_assert(menu.get_version_text() == "v2.3.2", "MainMenuView version label is v2.3.2 (got '%s')" % menu.get_version_text())
	root.remove_child(menu)
	menu.free()

	var prev_loc: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var gf_banner: String = TranslationServer.translate("TURN_BANNER_GOLDEN_FINAL")
		var lock_txt: String = TranslationServer.translate("LOBBY_SEAT_BTN_LOCK")
		var open_txt: String = TranslationServer.translate("LOBBY_SEAT_BTN_OPEN")
		_assert(
			gf_banner != "TURN_BANNER_GOLDEN_FINAL" and not gf_banner.is_empty()
			and lock_txt != "LOBBY_SEAT_BTN_LOCK" and open_txt != "LOBBY_SEAT_BTN_OPEN",
			"Locale '%s' resolves Golden Final banner and Lock/Open seat labels" % loc
		)
	TranslationServer.set_locale(prev_loc)


func _test_5v5_seat_lock_and_fill_bots() -> void:
	var prev_loc: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	root.size = Vector2i(1280, 720)

	var net := NetworkManager.new()
	net.configure_server_room_for_test("LK55", NetworkManager.TransportMode.WEBSOCKET, false)
	var lobby := OnlineLobbyView.new()
	lobby.bind_network_manager(net)
	root.add_child(lobby)
	lobby.set_anchors_preset(Control.PRESET_TOP_LEFT)
	lobby.size = Vector2(1280, 720)
	lobby.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
	await process_frame

	# 1) Local idle preview lock/unlock toggle works and displays "• Kilitli" / "Aç"
	var preview_actions: Dictionary = lobby._seat_action_buttons.get("alpha_4", {})
	var preview_lock_btn: Button = preview_actions.get("lock", null)
	_assert(
		preview_lock_btn != null and preview_lock_btn.visible and preview_lock_btn.text == tr("LOBBY_SEAT_BTN_LOCK"),
		"Idle preview shows 'Kilitle' button on open seat alpha_4"
	)
	lobby._on_seat_lock_toggle_pressed("alpha_4")
	await process_frame
	var a4_btn: Button = lobby._seat_buttons.get("alpha_4", null)
	_assert(
		a4_btn != null and a4_btn.text.contains(tr("LOBBY_SEAT_LOCKED"))
		and preview_lock_btn.visible and preview_lock_btn.text == tr("LOBBY_SEAT_BTN_OPEN"),
		"Idle preview lock toggle shows '• Kilitli' and switches button to 'Aç' (got '%s' / '%s')" % [a4_btn.text if a4_btn != null else "", preview_lock_btn.text]
	)
	lobby._on_seat_lock_toggle_pressed("alpha_4")
	await process_frame
	_assert(
		a4_btn != null and a4_btn.text.contains(tr("LOBBY_SEAT_OPEN"))
		and preview_lock_btn.text == tr("LOBBY_SEAT_BTN_LOCK"),
		"Idle preview unlock restores open state and 'Kilitle' button"
	)

	# 2) Connected host: + Bot and Kilitle both visible on every empty open seat
	net.server_register_player(1, "HostAlpha", "tr", "LK55", "tok_h")
	lobby.show_connected_room()
	lobby._render_lobby_snapshot(net.get_lobby_snapshot())
	await process_frame

	var b4_actions: Dictionary = lobby._seat_action_buttons.get("bravo_4", {})
	var b4_bot: Button = b4_actions.get("bot", null)
	var b4_lock: Button = b4_actions.get("lock", null)
	_assert(
		b4_bot != null and b4_bot.visible and b4_lock != null and b4_lock.visible and b4_lock.text == tr("LOBBY_SEAT_BTN_LOCK"),
		"Connected host sees both '+ Bot' and 'Kilitle' on empty open seat bravo_4"
	)

	# Lock bravo_3, bravo_4, alpha_3, alpha_4 -> verify seat.locked == true & Fill Bots skips them
	for sid: String in ["alpha_3", "alpha_4", "bravo_3", "bravo_4"]:
		lobby._on_seat_lock_toggle_pressed(sid)
	await process_frame

	var snap_after_lock: Dictionary = net.get_lobby_snapshot()
	var locked_sync_ok: bool = true
	for sid: String in ["alpha_3", "alpha_4", "bravo_3", "bravo_4"]:
		var seat: Dictionary = (snap_after_lock.get("seats", {}) as Dictionary).get(sid, {})
		if not bool(seat.get("locked", false)) or str(seat.get("seat_mode", "")) != GameTypes.SEAT_MODE_LOCKED:
			locked_sync_ok = false
	_assert(locked_sync_ok, "Locked seats persist seat.locked=true and seat_mode='locked' in server state")

	# External player tries to move into locked seat -> rejected with ERR_SEAT_LOCKED
	var join_res: Dictionary = net.server_register_player(2, "GuestBravo", "tr", "LK55", "tok_g")
	var move_res: Dictionary = net.server_move_player_to_seat(2, "bravo_4")
	_assert(
		bool(join_res.get("ok", false)) and str(join_res.get("piece_id", "")) != "bravo_4"
		and not bool(move_res.get("ok", true)) and str(move_res.get("reason", "")) == "ERR_SEAT_LOCKED",
		"External players cannot join or move into locked seat bravo_4"
	)

	# Fill open seats with bots -> locked seats MUST remain locked (no bots placed there)
	var fill_res: Dictionary = net.server_fill_open_seats_with_bots(1)
	lobby._render_lobby_snapshot(net.get_lobby_snapshot())
	var snap_after_fill: Dictionary = net.get_lobby_snapshot()
	var seats_after_fill: Dictionary = snap_after_fill.get("seats", {})
	var locked_untouched: bool = true
	for sid: String in ["alpha_3", "alpha_4", "bravo_3", "bravo_4"]:
		var s: Dictionary = seats_after_fill.get(sid, {})
		if bool(s.get("is_bot", false)) or not bool(s.get("locked", false)) or str(s.get("seat_mode", "")) != GameTypes.SEAT_MODE_LOCKED:
			locked_untouched = false
	var counts: Dictionary = net.get_active_participant_counts()
	_assert(
		bool(fill_res.get("ok", false)) and locked_untouched
		and int(counts.get("alpha", 0)) == 3 and int(counts.get("bravo", 0)) == 3,
		"Fill Bots skips all 4 locked seats and produces clean 3v3 roster (alpha=%d, bravo=%d)" % [int(counts.get("alpha", 0)), int(counts.get("bravo", 0))]
	)

	# Unlock alpha_4 -> becomes open again
	lobby._on_seat_lock_toggle_pressed("alpha_4")
	await process_frame
	var a4_unlocked: Dictionary = (net.get_lobby_snapshot().get("seats", {}) as Dictionary).get("alpha_4", {})
	_assert(
		not bool(a4_unlocked.get("locked", true)) and str(a4_unlocked.get("seat_mode", "")) == GameTypes.SEAT_MODE_OPEN,
		"Clicking 'Aç' unlocks alpha_4 back to open state"
	)

	# Check mobile 360x640 portrait width still fits cleanly with Kilitle button visible
	lobby.custom_minimum_size = Vector2(360, 640)
	lobby.size = Vector2(360, 640)
	lobby._apply_responsive_layout()
	await process_frame
	var conn_min_x: float = lobby.get_combined_minimum_size().x
	_assert(conn_min_x <= 360.0, "OnlineLobbyView with + Bot and Kilitle fits 360px mobile portrait (min_x=%.1f)" % conn_min_x)

	root.remove_child(lobby)
	lobby.free()
	net.free()
	TranslationServer.set_locale(prev_loc)


func _test_golden_final_banner_and_seamless_flow() -> void:
	var prev_loc: String = TranslationServer.get_locale()
	root.size = Vector2i(1280, 720)

	# 1) Banner clarity across TR, EN, RU and all 3 match lengths (11 / 19 / 27)
	var hud := HudPanel.new()
	var banner := hud.create_board_turn_banner()
	root.add_child(banner)
	var forbidden: Dictionary = {
		"tr": "SENİN SIRAN",
		"en": "YOUR TURN",
		"ru": "ВАШ ХОД",
	}
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var expected_gf: String = TranslationServer.translate("TURN_BANNER_GOLDEN_FINAL")
		for m_len: int in [GameTypes.MatchLengthPreset.FAST_11, GameTypes.MatchLengthPreset.STANDARD_19, GameTypes.MatchLengthPreset.EPIC_27]:
			var act: int = GameTypes.get_match_act(m_len, m_len)
			hud.set_active_turn_banner(GameTypes.Team.ALPHA, true, "Player", act)
			var txt: String = hud.get_turn_banner_text()
			_assert(
				act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL
				and txt == expected_gf
				and not txt.contains(str(forbidden[loc])),
				"Golden Final banner (%s, len=%d) shows no-move text and never '%s' (got '%s')" % [loc, m_len, str(forbidden[loc]), txt]
			)
	root.remove_child(banner)
	banner.free()
	TranslationServer.set_locale("tr")

	# 2) Local match: Turn 19 opens GoldenFinalPanel immediately, risk selection advances directly to QuestionModal
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame
	scene._start_new_match(GameTypes.PieceRole.QUEEN)
	await process_frame

	var mm: MatchManager = scene._match_manager
	mm.get_board().current_turn = 19
	mm._clear_turn_buffers()
	mm._enter_phase(TurnResolver.TurnPhase.SELECTION)
	await process_frame

	_assert(
		scene._golden_final_panel.visible and not mm.get_golden_final_category().is_empty(),
		"Local Turn 19 Golden Final opens Risk Selector immediately with category '%s'" % mm.get_golden_final_category()
	)
	_assert(
		not scene._hud.get_turn_banner_text().contains("SENİN SIRAN")
		and scene._hud.get_turn_banner_text() == TranslationServer.translate("TURN_BANNER_GOLDEN_FINAL"),
		"Local Turn 19 top banner shows Golden Final text instead of SENİN SIRAN (got '%s')" % scene._hud.get_turn_banner_text()
	)
	scene._on_golden_risk_selected(GameTypes.RiskMultiplier.BOLD)
	await process_frame
	_assert(
		mm.get_phase() == TurnResolver.TurnPhase.QUESTION
		and not scene._golden_final_panel.visible
		and scene._question_modal.visible,
		"Local risk selection immediately advances to Final Question modal with zero idle wait"
	)

	# 3) Online match: early Continue during Turn 18 -> 19 pause still opens GoldenFinalPanel and risk advances immediately
	var net: NetworkManager = scene._network_manager
	var bridge: OnlineMatchBridge = scene._online_bridge
	net.configure_server_room_for_test("GF19", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "HostGF", "tr", "GF19", "tok_h")
	net.server_set_seat_mode(1, "bravo_0", GameTypes.SEAT_MODE_BOT)
	bridge.host_start_match(net.build_final_match_roster(), "tr")
	await process_frame

	var omm: MatchManager = bridge.get_host_match_manager()
	omm.get_board().current_turn = 19
	omm._clear_turn_buffers()
	omm._golden_final_question.clear()
	omm._enter_phase(TurnResolver.TurnPhase.SELECTION)
	bridge._broadcast_state_sync()
	await process_frame

	_assert(
		scene._golden_final_panel.visible and not omm.get_golden_final_category().is_empty(),
		"Online Turn 19 Golden Final opens Risk Selector immediately with category '%s'" % omm.get_golden_final_category()
	)
	bridge.server_handle_risk_multiplier(1, GameTypes.RiskMultiplier.ALL_IN)
	await process_frame
	_assert(
		omm.get_phase() == TurnResolver.TurnPhase.QUESTION
		and not scene._golden_final_panel.visible
		and scene._question_modal.visible,
		"Online risk selection immediately flushes bot risk and opens Final Question modal"
	)

	bridge.stop_match()
	root.remove_child(scene)
	scene.free()
	TranslationServer.set_locale(prev_loc)


func _test_question_variety_cross_match_and_dynamic_board() -> void:
	# 1) Verify no filler question exists anywhere in questions_sample.json
	var bank := QuestionBank.new()
	bank.configure_history_persistence("", false)
	_assert(bank.load_from_file() == OK, "QuestionBank loads upgraded questions_sample.json")
	_assert(bank.get_question_count() >= 355, "Question bank retains >= 355 questions (got %d)" % bank.get_question_count())
	var filler_found: bool = false
	for q_id: String in bank.get_all_question_ids():
		var raw: Dictionary = bank.get_question_raw(q_id)
		var tr_p: String = str((raw.get("prompt", {}) as Dictionary).get("tr", "")).to_lower()
		if tr_p.contains("basketbolda üç sayı") or tr_p.contains("basketbolda serbest atış"):
			filler_found = true
	_assert(not filler_found, "No childish basketball filler questions remain in questions_sample.json")

	# 2) Dynamic board category layout: two different boards are NOT identical, and d4/e5 vary across boards
	var b1 := BoardState.new()
	b1.setup_default_board()
	var b2 := BoardState.new()
	b2.setup_default_board()
	var maps_differ: bool = (b1.get_tile_categories_map() != b2.get_tile_categories_map())
	var d4_cats: Dictionary = {}
	var e5_cats: Dictionary = {}
	for i: int in range(25):
		var bi := BoardState.new()
		bi.setup_default_board([], [], [], [], GameTypes.QuestionMixProfile.BALANCED, 1000 + i * 37)
		d4_cats[bi.get_tile_category(Vector2i(3, 3))] = true
		e5_cats[bi.get_tile_category(Vector2i(4, 4))] = true
	_assert(maps_differ, "Two consecutive matches generate different board category layouts")
	_assert(d4_cats.size() >= 3 and e5_cats.size() >= 3, "Power star tiles d4 (%d cats) and e5 (%d cats) are not fixed" % [d4_cats.size(), e5_cats.size()])

	# 3) 3 consecutive 19-turn matches (57 questions) across server OnlineMatchBridge with return-to-lobby
	var net := NetworkManager.new()
	net.configure_server_room_for_test("VAR3", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "HostVar", "tr", "VAR3", "tok_v")
	net.server_set_seat_mode(1, "bravo_0", GameTypes.SEAT_MODE_BOT)
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge._server_recent_question_ids.clear()

	var seen_across_3: Dictionary = {}
	var repeat_count: int = 0
	var trivia_cat_counts: Dictionary = {
		"history": 0, "geography": 0, "science": 0, "culture": 0, "sports": 0
	}
	var cats_order: Array[String] = ["history", "geography", "science", "culture", "sports"]

	for match_idx: int in range(3):
		var roster: Dictionary = net.build_final_match_roster()
		_assert(bridge.host_start_match(roster, "tr") == OK, "Match %d started on OnlineMatchBridge" % (match_idx + 1))
		var q_bank: QuestionBank = bridge.get_host_match_manager().get_question_bank()
		q_bank.configure_history_persistence("", false)
		for turn: int in range(1, 20):
			var cat: String = cats_order[(match_idx * 19 + turn - 1) % cats_order.size()]
			var q: Dictionary = {}
			if turn == 19:
				q = q_bank.draw_question_for_golden_final("tr")
			else:
				q = q_bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "tr", false, cat, [1, 2, 3])
			var qid: String = str(q.get("id", ""))
			if qid.is_empty() or seen_across_3.has(qid):
				repeat_count += 1
			seen_across_3[qid] = true
			var drawn_cat: String = str(q.get("category", ""))
			if trivia_cat_counts.has(drawn_cat):
				trivia_cat_counts[drawn_cat] = int(trivia_cat_counts[drawn_cat]) + 1
		bridge.server_handle_return_to_lobby(1)

	var recent_retained: int = bridge.get_server_recent_question_ids().size()
	var min_cat: int = 999
	var max_cat: int = 0
	for c: String in cats_order:
		var cnt: int = int(trivia_cat_counts[c])
		min_cat = mini(min_cat, cnt)
		max_cat = maxi(max_cat, cnt)
	_assert(
		repeat_count == 0 and seen_across_3.size() == 57,
		"3 consecutive 19-turn matches drew 57 unique questions with 0 repeats (unique=%d, repeats=%d)" % [seen_across_3.size(), repeat_count]
	)
	_assert(
		recent_retained >= 57,
		"Server preserves recent_question_ids across matches & return-to-lobby (count=%d)" % recent_retained
	)
	_assert(
		min_cat >= 8 and max_cat <= 14,
		"All 5 trivia categories stay balanced across 3 matches (counts=%s)" % str(trivia_cat_counts)
	)

	# 4) Flexible difficulty fallback: exhaust all Tier-1 science questions -> draws Tier-2/3 science before leaving science
	var fb_bank := QuestionBank.new()
	fb_bank.configure_history_persistence("", false)
	fb_bank.load_from_file()
	var sci_t1_total: int = 0
	for q_id: String in fb_bank.get_all_question_ids():
		var rq: Dictionary = fb_bank.get_question_raw(q_id)
		if str(rq.get("category", "")) == "science" and int(rq.get("difficulty", 0)) == 1:
			sci_t1_total += 1
	for _k: int in range(sci_t1_total):
		fb_bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "tr", false, "science", [1])
	var next_sci: Dictionary = fb_bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "tr", false, "science", [1])
	_assert(
		str(next_sci.get("category", "")) == "science" and int(next_sci.get("difficulty", 0)) in [2, 3],
		"Exhausted (science, T1) falls back to fresh science T2/T3 question (got cat=%s, tier=%d)" % [str(next_sci.get("category", "")), int(next_sci.get("difficulty", 0))]
	)

	bridge.free()
	net.free()
