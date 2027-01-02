extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.0.2 Click & Overlay Hit-Test Audit ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants_and_web_shell()
	await _test_main_menu_and_lobby_hit_test_audit()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V20_2_CLICK_AUDIT_TESTS_PASSED")
	quit(0)


func _test_invariants_and_web_shell() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")

	var shell: String = FileAccess.get_file_as_string("res://web/custom_shell.html")
	_assert(shell.contains("pointer-events: auto"), "custom_shell.html sets pointer-events: auto on #canvas")
	_assert(shell.contains("statusOverlay.style.pointerEvents = 'none'"), "custom_shell.html disables pointerEvents on #status when hidden")
	_assert(shell.contains("statusOverlay.style.display = 'none'"), "custom_shell.html sets display: none on #status when hidden")
	_assert(shell.contains("statusOverlay.remove()"), "custom_shell.html removes #status from DOM when hidden")


func _collect_visible_controls_preorder(node: Node, out: Array[Control]) -> void:
	if node is Control:
		var ctrl: Control = node as Control
		if not ctrl.visible:
			return
		out.append(ctrl)
	for child in node.get_children():
		_collect_visible_controls_preorder(child, out)


func _assert_no_overlay_blocks_buttons(root_ctrl: Control, scope: Control, label_prefix: String) -> int:
	var all_vis: Array[Control] = []
	_collect_visible_controls_preorder(root_ctrl, all_vis)
	var checked_buttons: int = 0
	for i: int in range(all_vis.size()):
		var ctrl: Control = all_vis[i]
		if not (ctrl is Button and scope.is_ancestor_of(ctrl)):
			continue
		var btn: Button = ctrl as Button
		var rect: Rect2 = btn.get_global_rect()
		if rect.size.x <= 0.0 or rect.size.y <= 0.0:
			continue
		checked_buttons += 1
		var center: Vector2 = rect.get_center()
		var blockers: Array[String] = []
		for j: int in range(i + 1, all_vis.size()):
			var other: Control = all_vis[j]
			if other.is_ancestor_of(btn) or btn.is_ancestor_of(other):
				continue
			if other.mouse_filter != Control.MOUSE_FILTER_IGNORE and other.get_global_rect().has_point(center):
				blockers.append("%s(%s,mf=%d)" % [other.name, other.get_class(), other.mouse_filter])
		_assert(blockers.is_empty(), "%s button '%s' at %s is unblocked (blockers=%s)" % [label_prefix, btn.text, str(center), str(blockers)])
	return checked_buttons


func _click_control_via_input(ctrl: Control) -> void:
	var center: Vector2 = ctrl.get_global_rect().get_center()
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = center
	down.global_position = center
	root.push_input(down)

	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = center
	up.global_position = center
	root.push_input(up)


func _test_main_menu_and_lobby_hit_test_audit() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null:
		locale_mgr.call("set_locale", "tr", false)
	else:
		TranslationServer.set_locale("tr")

	root.size = Vector2i(1280, 720)
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame
	await process_frame

	# 1. Verify all hidden modals start with visible == false
	_assert(not scene._question_modal.visible, "QuestionModal starts hidden")
	_assert(not scene._turn_reveal_card.visible, "TurnRevealCard starts hidden")
	_assert(not scene._golden_final_panel.visible, "GoldenFinalPanel starts hidden")
	_assert(not scene._auction_panel.visible, "AuctionPanel starts hidden")
	_assert(not scene._promotion_panel.visible, "PromotionPanel starts hidden")
	_assert(not scene._surrender_confirm_overlay.visible, "Surrender confirm overlay starts hidden")
	_assert(not scene._match_over_overlay.visible, "Match over overlay starts hidden")
	_assert(not scene._rules_modal.visible, "RulesModal starts hidden")
	_assert(not scene._online_lobby_view._server_settings_overlay.visible, "Server settings overlay starts hidden")

	# 2. Main Menu hit-test audit at 1280x720
	var menu: MainMenuView = scene._main_menu_view
	_assert(menu.visible, "MainMenuView is visible on startup")
	var menu_btn_count: int = _assert_no_overlay_blocks_buttons(scene, menu, "MainMenu")
	_assert(menu_btn_count >= 13, "Audited all >= 13 visible MainMenu buttons (count=%d)" % menu_btn_count)

	# Programmatic + synthetic input verification on Main Menu (v3.0.4 layout)
	_click_control_via_input(menu._settings_button)
	await process_frame
	_assert(scene._settings_drawer != null and scene._settings_drawer.is_open(), "MainMenu Settings button opens SettingsDrawer via mouse click")
	scene._settings_drawer.close_drawer()
	await process_frame

	_click_control_via_input(menu._lang_buttons["en"])
	await process_frame
	_assert(TranslationServer.get_locale().begins_with("en"), "MainMenu 'EN' button responds to mouse click")

	_click_control_via_input(menu._lang_buttons["tr"])
	await process_frame

	_click_control_via_input(menu._local_match_button)
	await process_frame
	_assert(scene._screen_state == MainScene.ScreenState.ROLE_SELECT and scene._role_select_view.visible, "MainMenu 'Yerel Maç' transitions to ROLE_SELECT via mouse click")

	scene._show_screen(MainScene.ScreenState.MAIN_MENU)
	await process_frame
	_click_control_via_input(menu._private_room_button)
	await process_frame
	await process_frame

	# 3. Online Lobby hit-test audit at 1280x720
	var lobby: OnlineLobbyView = scene._online_lobby_view
	_assert(scene._screen_state == MainScene.ScreenState.ONLINE_LOBBY and lobby.visible, "MainMenu 'Özel Oda' transitions to ONLINE_LOBBY via mouse click")
	var lobby_btn_count: int = _assert_no_overlay_blocks_buttons(scene, lobby, "OnlineLobby")
	_assert(lobby_btn_count >= 20, "Audited all >= 20 visible OnlineLobby buttons (count=%d)" % lobby_btn_count)

	# Test interactive lobby controls via synthetic mouse clicks
	_click_control_via_input(lobby._private_room_mode_button)
	await process_frame
	_assert(lobby.get_room_entry_mode() == OnlineLobbyView.LobbyEntryMode.PRIVATE, "Lobby 'Özel Oda (Davet)' switches mode via mouse click")

	if lobby._format_buttons.has(GameTypes.LobbyFormatPreset.FORMAT_2V2):
		_click_control_via_input(lobby._format_buttons[GameTypes.LobbyFormatPreset.FORMAT_2V2])
		await process_frame
		_assert(lobby._selected_format_preset == GameTypes.LobbyFormatPreset.FORMAT_2V2, "Lobby '2v2' format button updates selected preset via mouse click")

	_click_control_via_input(lobby._bot_diff_buttons[GameTypes.BotDifficulty.MASTER])
	await process_frame
	_assert(int(lobby.get_displayed_match_settings()["bot_difficulty"]) == GameTypes.BotDifficulty.MASTER, "Lobby 'Usta' bot difficulty button updates via mouse click")

	_click_control_via_input(lobby._match_len_buttons[GameTypes.TimeControlPreset.BLITZ_5_0])
	await process_frame
	_assert(int(lobby.get_displayed_match_settings()["time_control"]) == GameTypes.TimeControlPreset.BLITZ_5_0, "Lobby 'Blitz (5+0)' button updates via mouse click")

	_click_control_via_input(lobby._timer_preset_buttons[GameTypes.QuestionTimerPreset.RELAXED])
	await process_frame
	_assert(int(lobby.get_displayed_match_settings()["question_timer"]) == GameTypes.QuestionTimerPreset.RELAXED, "Lobby 'Rahat' timer preset button updates via mouse click")

	_click_control_via_input(lobby._copy_invite_link_button)
	await process_frame
	_assert(lobby._status_key == "LOBBY_STATUS_INVITE_COPIED", "Lobby 'Davet Linki' button copies invite via mouse click")

	_click_control_via_input(lobby._settings_drawer_button)
	await process_frame
	_assert(scene._settings_drawer != null and scene._settings_drawer.is_open(), "Lobby 'Ayarlar' button opens shared SettingsDrawer via mouse click")
	if scene._settings_drawer != null:
		scene._settings_drawer.close_drawer()

	lobby.open_server_settings()
	await process_frame
	_assert(lobby.is_server_settings_open(), "Lobby open_server_settings() opens server settings modal")
	_click_control_via_input(lobby._server_settings_close_button)
	await process_frame
	_assert(not lobby.is_server_settings_open(), "Server settings 'Kapat' button closes modal via mouse click")

	# Connected room: role buttons must be enabled and unblocked
	scene._network_manager.configure_server_room_for_test("PLAY", NetworkManager.TransportMode.WEBSOCKET, false)
	lobby.show_connected_room()
	await process_frame
	for role_id: int in lobby._role_buttons.keys():
		var r_btn: Button = lobby._role_buttons[role_id] as Button
		_assert(not r_btn.disabled, "Connected lobby role button '%s' is enabled" % r_btn.text)
	_assert_no_overlay_blocks_buttons(scene, lobby, "OnlineLobbyConnected")

	_click_control_via_input(lobby._back_button)
	await process_frame
	_assert(scene._screen_state == MainScene.ScreenState.MAIN_MENU and menu.visible, "Lobby 'Geri' button returns to MAIN_MENU via mouse click")

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)

	root.remove_child(scene)
	scene.free()
