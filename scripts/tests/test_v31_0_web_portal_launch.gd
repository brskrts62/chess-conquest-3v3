extends SceneTree
## Headless verification for LoreConquest v3.1.3 Grand Archive & Strategy Museum Web Portal:
##   1) MainScene.parse_web_launch_query parses mode, tc, doctrine, lang, theme/salon, and nick cleanly
##   2) MainScene.apply_web_launch_query routes local -> IN_MATCH, public -> PUBLIC lobby, private -> PRIVATE lobby
##   3) build/web/index.html (Museum Portal) and build/web/game.html (Godot WebGL) + assets exist and are non-empty
##   4) Portal HTML/CSS/JS expose animated <canvas id="museum-canvas">, 3 Museum themes (obsidian, alexandria, alabaster),
##      3 time monoliths (5+0, 10+0, 15+10), 5 doctrine medallions, interactive trivia duel & auction exhibits,
##      LC_EXIT_TO_PORTAL, and ZERO legacy clone artifacts.

const MainSceneRes: PackedScene = preload("res://scenes/main.tscn")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const GameTypes = preload("res://scripts/core/game_types.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		printerr("[FAIL] %s" % msg)
		_failed += 1
	else:
		print("[PASS] %s" % msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== LoreConquest v3.1.3 Museum Web Portal & Launch Tests ===")
	_test_parse_web_launch_query()
	await _test_apply_web_launch_routing()
	_test_built_web_portal_and_godot_bundle()
	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
	else:
		print("ALL_V31_2_TESTS_PASSED")
		quit(0)


func _test_parse_web_launch_query() -> void:
	var p1: Dictionary = MainScene.parse_web_launch_query(
		"?launch=1&mode=local&tc=blitz&doctrine=queen&lang=en&theme=obsidian&nick=Grand%20Master"
	)
	_assert(bool(p1.get("has_launch", false)), "parse local query sets has_launch=true")
	_assert(str(p1.get("mode", "")) == "local", "parse local mode")
	_assert(int(p1.get("tc", -1)) == GameTypes.TimeControlPreset.BLITZ_5_0, "parse tc=blitz -> BLITZ_5_0")
	_assert(int(p1.get("doctrine", -1)) == GameTypes.PieceRole.QUEEN, "parse doctrine=queen -> QUEEN")
	_assert(str(p1.get("lang", "")) == "en", "parse lang=en")
	_assert(str(p1.get("salon", "")) == "obsidian", "parse theme=obsidian -> obsidian")
	_assert(str(p1.get("nick", "")) == "Grand Master", "parse URL-encoded nick")

	var p2: Dictionary = MainScene.parse_web_launch_query(
		"?mode=public&tc=rapid&doctrine=analyst&lang=ru&theme=alexandria&nick=Kasparov"
	)
	_assert(bool(p2.get("has_launch", false)), "parse public query sets has_launch=true")
	_assert(str(p2.get("mode", "")) == "public", "parse public mode")
	_assert(int(p2.get("tc", -1)) == GameTypes.TimeControlPreset.RAPID_10_0, "parse tc=rapid -> RAPID_10_0")
	_assert(int(p2.get("doctrine", -1)) == GameTypes.PieceRole.BISHOP, "parse doctrine alias analyst -> BISHOP")
	_assert(str(p2.get("lang", "")) == "ru", "parse lang=ru")
	_assert(str(p2.get("salon", "")) == "alexandria", "parse theme=alexandria -> alexandria")

	var p3: Dictionary = MainScene.parse_web_launch_query(
		"?launch=1&mode=private&tc=classic&doctrine=rook&lang=tr&theme=alabaster&nick=Kaptan"
	)
	_assert(str(p3.get("mode", "")) == "private", "parse private mode")
	_assert(int(p3.get("tc", -1)) == GameTypes.TimeControlPreset.CLASSIC_15_10, "parse tc=classic -> CLASSIC_15_10")
	_assert(int(p3.get("doctrine", -1)) == GameTypes.PieceRole.ROOK, "parse doctrine=rook -> ROOK")
	_assert(str(p3.get("salon", "")) == "alabaster", "parse theme=alabaster -> alabaster")

	var p_compat: Dictionary = MainScene.parse_web_launch_query("?launch=1&mode=local&salon=emerald")
	_assert(str(p_compat.get("salon", "")) == "emerald", "backward-compat salon=emerald still parsed")

	var p_verd: Dictionary = MainScene.parse_web_launch_query("?launch=1&mode=local&theme=verdigris&embedded=1")
	_assert(str(p_verd.get("salon", "")) == "verdigris", "parse theme=verdigris -> verdigris")
	_assert(bool(p_verd.get("embedded", false)), "parse embedded=1 -> true")

	var p_porph: Dictionary = MainScene.parse_web_launch_query("?launch=1&mode=public&salon=porphyry&embedded=1")
	_assert(str(p_porph.get("salon", "")) == "porphyry", "parse salon=porphyry -> porphyry")
	_assert(bool(p_porph.get("embedded", false)), "parse embedded=1 on public mode -> true")

	var empty_p: Dictionary = MainScene.parse_web_launch_query("")
	_assert(not bool(empty_p.get("has_launch", false)), "empty query sets has_launch=false")


func _test_apply_web_launch_routing() -> void:
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	var prev_locale: String = TranslationServer.get_locale()

	var scene: Node = MainSceneRes.instantiate()
	root.add_child(scene)
	await process_frame

	# 1. Local match launch skips menu straight into IN_MATCH
	var ok_local: bool = bool(scene.call(
		"apply_web_launch_query",
		"?launch=1&mode=local&tc=blitz&doctrine=queen&lang=en&theme=alexandria&nick=GrandMaster",
		"https:"
	))
	await process_frame
	_assert(ok_local, "apply_web_launch_query returns true for local mode")
	_assert(int(scene.get("_screen_state")) == MainScene.ScreenState.IN_MATCH, "mode=local routes straight to IN_MATCH")
	_assert(int(scene.get("_selected_human_role")) == GameTypes.PieceRole.QUEEN, "doctrine=queen sets _selected_human_role=QUEEN")
	var st_local: Dictionary = scene.get("_selected_match_settings") as Dictionary
	_assert(int(st_local.get("time_control", -1)) == GameTypes.TimeControlPreset.BLITZ_5_0, "tc=blitz applied to _selected_match_settings")
	_assert(str(scene.call("get_active_salon_theme")) == "alexandria", "theme=alexandria applied")
	_assert(str(scene.call("get_web_player_nick")) == "GrandMaster", "nick=GrandMaster applied")
	_assert(TranslationServer.get_locale().begins_with("en"), "lang=en applied")

	# 2. Public lobby launch
	var ok_pub: bool = bool(scene.call(
		"apply_web_launch_query",
		"?launch=1&mode=public&tc=rapid&doctrine=bishop&lang=ru&theme=obsidian&nick=Kasparov",
		"https:"
	))
	await process_frame
	var lobby: OnlineLobbyView = scene.get("_online_lobby_view") as OnlineLobbyView
	_assert(ok_pub, "apply_web_launch_query returns true for public mode")
	_assert(int(scene.get("_screen_state")) == MainScene.ScreenState.ONLINE_LOBBY, "mode=public routes to ONLINE_LOBBY")
	_assert(lobby.get_room_entry_mode() == OnlineLobbyView.LobbyEntryMode.PUBLIC, "mode=public sets lobby PUBLIC mode")
	_assert(lobby.get_player_name() == "Kasparov", "mode=public preserves nick=Kasparov after reset_to_idle")
	_assert(TranslationServer.get_locale().begins_with("ru"), "lang=ru applied")

	# 3. Private room launch
	var ok_priv: bool = bool(scene.call(
		"apply_web_launch_query",
		"?launch=1&mode=private&tc=classic&doctrine=rook&lang=tr&theme=alabaster&nick=Kaptan",
		"https:"
	))
	await process_frame
	_assert(ok_priv, "apply_web_launch_query returns true for private mode")
	_assert(int(scene.get("_screen_state")) == MainScene.ScreenState.ONLINE_LOBBY, "mode=private routes to ONLINE_LOBBY")
	_assert(lobby.get_room_entry_mode() == OnlineLobbyView.LobbyEntryMode.PRIVATE, "mode=private sets lobby PRIVATE mode")
	_assert(lobby.get_player_name() == "Kaptan", "mode=private preserves nick=Kaptan after reset_to_idle")
	_assert(TranslationServer.get_locale().begins_with("tr"), "lang=tr applied")
	_assert(str(scene.call("get_active_salon_theme")) == "alabaster", "theme=alabaster applied")

	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", prev_locale if not prev_locale.is_empty() else "tr", false)
	else:
		TranslationServer.set_locale("tr")

	root.remove_child(scene)
	scene.free()


func _test_built_web_portal_and_godot_bundle() -> void:
	var required_files: Array[String] = [
		"res://build/web/index.html",
		"res://build/web/portal.css",
		"res://build/web/portal.js",
		"res://build/web/game.html",
		"res://build/web/game.pck",
		"res://build/web/assets/icons/loreconquest_emblem.svg",
		"res://build/web/fonts/STIXTwoText-Bold.otf",
		"res://build/web/fonts/Inter-Regular.ttf",
		"res://build/web/favicon.svg",
		"res://build/web/og-card.png",
	]
	for path: String in required_files:
		_assert(FileAccess.file_exists(path), "Bundle file exists: %s" % path)

	var html: String = FileAccess.get_file_as_string("res://build/web/index.html")
	var css: String = FileAccess.get_file_as_string("res://build/web/portal.css")
	var js: String = FileAccess.get_file_as_string("res://build/web/portal.js")

	for token: String in [
		"v3.1.3",
		"portal.css?v=3.1.3",
		"portal.js?v=3.1.3",
		"<canvas id=\"museum-canvas\"",
		"loreconquest_emblem.svg",
		"data-theme-btn=\"obsidian\"",
		"data-theme-btn=\"alexandria\"",
		"data-theme-btn=\"alabaster\"",
		"data-theme-btn=\"verdigris\"",
		"data-theme-btn=\"porphyry\"",
		"data-lang=\"tr\"",
		"data-lang=\"en\"",
		"data-lang=\"ru\"",
		"data-tc=\"blitz\"",
		"data-tc=\"rapid\"",
		"data-tc=\"classic\"",
		"5 + 0",
		"10 + 0",
		"15 + 10",
		"data-doctrine-select=\"knight\"",
		"data-doctrine-select=\"bishop\"",
		"data-doctrine-select=\"rook\"",
		"data-doctrine-select=\"queen\"",
		"data-doctrine-select=\"pawn\"",
		"duel-demo-widget",
		"auction-bid-slider",
		"arena-frame",
		"og:image",
	]:
		_assert(html.contains(token), "build/web/index.html contains '%s'" % token)

	for theme_id: String in ["obsidian", "alexandria", "alabaster", "verdigris", "porphyry"]:
		_assert(css.contains("[data-theme=\"%s\"]" % theme_id), "portal.css defines Museum atmosphere '%s'" % theme_id)

	for token: String in [
		"game.html",
		"LC_EXIT_TO_PORTAL",
		"LC_ARENA_READY",
		"LC_ARENA_PROGRESS",
		"museum-canvas",
		"EXHIBIT_QUESTIONS",
		"DOCTRINES",
	]:
		_assert(js.contains(token), "portal.js contains '%s'" % token)

	_assert(css.contains("scroll-margin-top"), "portal.css defines scroll-margin-top for sticky header")
	_assert(not js.contains("DOCT" + "INES"), "portal.js MUST NOT contain undefined DOCT" + "INES typo")

	# Forbidden legacy clone artifacts must NEVER appear in built portal HTML/CSS/JS
	var combined: String = html + "\n" + css + "\n" + js
	for forbidden: String in [
		"Kraliyet Laciverti",
		"Zümrüt Salon",
		"Bordo Salon",
		"Sıcak Ceviz",
		"Canlı Tahta Portalı",
		"Canlı Arena Portalı",
		"Sicilya Najdorf",
		"#0B1324",
		"#F59E0B",
		"bg-board-texture",
		"quick-match-card",
		"arena-board-svg",
		"brand-badge",
		"data-salon",
	]:
		_assert(not combined.contains(forbidden), "Portal bundle MUST NOT contain legacy clone token '%s'" % forbidden)
