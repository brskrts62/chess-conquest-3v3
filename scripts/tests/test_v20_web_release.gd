extends SceneTree

const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.0 Web Release Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	_test_web_assets_and_shell()
	await _test_invite_links_and_tabs()
	await _test_prewarm_and_cancel_connect()
	await _test_version_and_localization()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V20_TESTS_PASSED")
	quit(0)


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")
	_assert(str(exp_cfg.get_value("preset.0.options", "html/custom_html_shell", "")) == "res://web/custom_shell.html", "export_presets.cfg points to res://web/custom_shell.html")


func _test_web_assets_and_shell() -> void:
	_assert(FileAccess.file_exists("res://web/favicon.svg"), "web/favicon.svg exists")
	_assert(FileAccess.file_exists("res://web/og-card.png"), "web/og-card.png exists")
	_assert(FileAccess.file_exists("res://web/custom_shell.html"), "web/custom_shell.html exists")

	var fav_bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://web/favicon.svg")
	_assert(fav_bytes.size() > 100, "web/favicon.svg is non-empty")
	var og_bytes: PackedByteArray = FileAccess.get_file_as_bytes("res://web/og-card.png")
	_assert(og_bytes.size() > 1000, "web/og-card.png is non-empty")

	var shell: String = FileAccess.get_file_as_string("res://web/custom_shell.html")
	for token: String in [
		"$GODOT_PROJECT_NAME",
		"$GODOT_HEAD_INCLUDE",
		"$GODOT_URL",
		"$GODOT_CONFIG",
		"$GODOT_THREADS_ENABLED",
		"og:title",
		"og:image",
		"twitter:card",
		"favicon.svg",
		"#11100F",
		"#C8A252",
		"webgl2",
	]:
		_assert(shell.contains(token), "custom_shell.html contains '%s'" % token)


func _test_invite_links_and_tabs() -> void:
	_assert(OnlineLobbyView.DEFAULT_WEB_INVITE_BASE_URL == "https://loreconquest.com/", "DEFAULT_WEB_INVITE_BASE_URL targets loreconquest.com")

	var clean_invite: String = OnlineLobbyView.build_invite_url("https://loreconquest.com/?old=1#hash", "WXYZ")
	_assert(clean_invite == "https://loreconquest.com/?room=WXYZ", "build_invite_url strips existing query/hash and produces clean ?room=WXYZ")

	var parsed_tab: Dictionary = NetworkManager.parse_invite_query("?room=PLAY&tab=private", "https:")
	_assert(bool(parsed_tab.get("has_invite", false)) and str(parsed_tab.get("tab", "")) == "private", "parse_invite_query extracts tab=private")

	var scene := MainScene.new()
	root.add_child(scene)
	await process_frame

	var routed_priv: bool = scene.apply_startup_invite_query("?tab=private", "https:")
	_assert(
		routed_priv
		and scene._screen_state == MainScene.ScreenState.ONLINE_LOBBY
		and scene._online_lobby_view.get_room_entry_mode() == OnlineLobbyView.LobbyEntryMode.PRIVATE,
		"MainScene.apply_startup_invite_query('?tab=private') opens ONLINE_LOBBY in PRIVATE tab"
	)

	var routed_room_priv: bool = scene.apply_startup_invite_query("?room=PLAY&tab=private", "https:")
	_assert(
		routed_room_priv
		and scene._online_lobby_view._room_code_input.text == "PLAY"
		and scene._online_lobby_view.get_room_entry_mode() == OnlineLobbyView.LobbyEntryMode.PRIVATE,
		"MainScene.apply_startup_invite_query('?room=PLAY&tab=private') prefills PLAY and honors tab=private"
	)

	root.remove_child(scene)
	scene.free()


func _test_prewarm_and_cancel_connect() -> void:
	_assert(NetworkManager.ws_url_to_http_root("wss://chess-conquest-3v3-server.onrender.com") == "https://chess-conquest-3v3-server.onrender.com/", "ws_url_to_http_root converts wss:// to https:// root")
	_assert(NetworkManager.ws_url_to_http_root("ws://127.0.0.1:8765/ws") == "http://127.0.0.1:8765/", "ws_url_to_http_root converts ws:// to http:// root")
	_assert(NetworkManager.ws_url_to_http_root("") == "", "ws_url_to_http_root rejects empty URL")

	var scene := MainScene.new()
	root.add_child(scene)
	await process_frame
	_assert(scene._network_manager.has_sent_prewarm(), "MainScene triggers background server prewarm on startup")
	_assert(scene._network_manager.get_last_prewarm_url() == "https://chess-conquest-3v3-server.onrender.com/", "MainScene prewarms production HTTPS root")
	_assert(not scene._network_manager.prewarm_server(), "Subsequent prewarm_server call is a no-op (single-shot)")

	var lobby: OnlineLobbyView = scene._online_lobby_view
	lobby.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
	scene._network_manager.begin_ws_connect_tracking_for_test(NetworkManager.DEFAULT_PRODUCTION_WSS_URL)
	lobby._is_connecting = true
	lobby._update_view_mode()
	_assert(lobby._cancel_connect_button.visible and lobby._join_button.disabled, "Cancel button is visible and Join button disabled while connecting")

	lobby._on_cancel_connect_pressed()
	_assert(
		not lobby._cancel_connect_button.visible
		and not lobby._join_button.disabled
		and not scene._network_manager.is_ws_connecting()
		and lobby._status_key == "LOBBY_STATUS_CONNECT_CANCELLED",
		"Clicking Cancel stops connecting, hides Cancel button, and sets LOBBY_STATUS_CONNECT_CANCELLED"
	)

	root.remove_child(scene)
	scene.free()


func _test_version_and_localization() -> void:
	var menu := MainMenuView.new()
	root.add_child(menu)
	await process_frame
	_assert(menu.get_version_text() == "v3.0.1", "MainMenuView version label is v3.0.1 (got '%s')" % menu.get_version_text())
	root.remove_child(menu)
	menu.free()

	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	var prev_locale: String = TranslationServer.get_locale()
	var expected_copied := {
		"tr": "Davet linki kopyalandı!",
		"en": "Invite link copied!",
		"ru": "Ссылка-приглашение скопирована!",
	}
	var expected_prep := {
		"tr": "Sunucu hazırlanıyor...",
		"en": "Preparing server...",
		"ru": "Подготовка сервера...",
	}
	for loc: String in ["tr", "en", "ru"]:
		if locale_mgr != null:
			locale_mgr.call("set_locale", loc, false)
		else:
			TranslationServer.set_locale(loc)
		_assert(TranslationServer.translate("LOBBY_STATUS_INVITE_COPIED") == expected_copied[loc], "LOBBY_STATUS_INVITE_COPIED matches %s" % loc)
		_assert(TranslationServer.translate("LOBBY_STATUS_COLD_START").begins_with(expected_prep[loc]), "LOBBY_STATUS_COLD_START matches %s" % loc)
		_assert(not TranslationServer.translate("LOBBY_STATUS_CONNECT_CANCELLED").is_empty(), "LOBBY_STATUS_CONNECT_CANCELLED exists for %s" % loc)

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)
