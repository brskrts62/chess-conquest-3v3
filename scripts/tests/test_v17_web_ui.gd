extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const LocalizationEmbedded = preload("res://scripts/core/localization_embedded.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v1.7 Web UI & Branding Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_project_and_export_config()
	_test_loreconquest_branding_and_localization()
	await _test_main_menu_studio_and_themes()
	await _test_responsive_hud_landscape_and_portrait()
	await _test_3d_widescreen_camera_framing()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V17_TESTS_PASSED")
	quit(0)


func _test_project_and_export_config() -> void:
	var proj_cfg := ConfigFile.new()
	var err: Error = proj_cfg.load("res://project.godot")
	_assert(err == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("application", "config/name", "")) == "LoreConquest", "project.godot config/name is LoreConquest")
	_assert(int(proj_cfg.get_value("display", "window/size/viewport_width", 0)) == 1280, "viewport_width is 1280")
	_assert(int(proj_cfg.get_value("display", "window/size/viewport_height", 0)) == 720, "viewport_height is 720")
	_assert(str(proj_cfg.get_value("display", "window/stretch/mode", "")) == "canvas_items", "stretch mode is canvas_items")
	_assert(str(proj_cfg.get_value("display", "window/stretch/aspect", "")) == "expand", "stretch aspect is expand")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	var exp_err: Error = exp_cfg.load("res://export_presets.cfg")
	_assert(exp_err == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _test_loreconquest_branding_and_localization() -> void:
	var expected_slogans := {
		"tr": "Kareleri Bilginle Fethet",
		"en": "Conquer Every Square with Knowledge",
		"ru": "Покоряй клетки знаниями",
	}
	for loc: String in ["tr", "en", "ru"]:
		var dict: Dictionary = LocalizationEmbedded.TRANSLATIONS.get(loc, {})
		_assert(str(dict.get("GAME_TITLE", "")) == "LoreConquest", "GAME_TITLE is LoreConquest for %s" % loc)
		_assert(str(dict.get("MENU_SLOGAN", "")) == expected_slogans[loc], "MENU_SLOGAN matches for %s" % loc)
		var inv: String = str(dict.get("LOBBY_INVITE_MSG_FMT", ""))
		_assert(inv.contains("LoreConquest") and not inv.contains("Chess Conquest"), "LOBBY_INVITE_MSG_FMT uses LoreConquest for %s" % loc)


func _test_main_menu_studio_and_themes() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var menu := MainMenuView.new()
	root.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu.size = Vector2(1280, 720)
	menu._update_card_widths()
	await process_frame

	_assert(menu.get_version_text() == "v1.7", "MainMenuView version label is v1.7")
	_assert(menu.get_title_text() == "LoreConquest", "MainMenuView title is LoreConquest")
	_assert(menu._body_grid != null and menu._body_grid.columns == 2, "MainMenuView uses 2-column studio grid at 1280x720")

	for pair in [
		["tr", "Kareleri Bilginle Fethet"],
		["en", "Conquer Every Square with Knowledge"],
		["ru", "Покоряй клетки знаниями"],
	]:
		var locale_mgr: Node = root.get_node_or_null("LocaleManager")
		if locale_mgr != null:
			locale_mgr.call("set_locale", pair[0], false)
		else:
			TranslationServer.set_locale(pair[0])
		menu.refresh_texts()
		_assert(menu.get_slogan_text() == pair[1], "MainMenuView slogan updates for %s" % pair[0])

	var t_btns: Dictionary = menu.get_theme_buttons()
	_assert(t_btns.size() == 5, "MainMenuView shows all 5 free 3D themes")
	for tid: Variant in t_btns.keys():
		var b: Button = t_btns[tid] as Button
		_assert(b != null and not b.disabled, "Theme %s is unlocked and enabled" % str(tid))

	menu.size = Vector2(360, 640)
	menu._update_card_widths()
	await process_frame
	_assert(menu._body_grid.columns == 1, "MainMenuView collapses to 1-column at 360x640 portrait")
	_assert(menu._menu_card.custom_minimum_size.x <= 360.0, "MainMenuView fits 360px width without overflow")

	TranslationServer.set_locale(prev_locale)
	root.remove_child(menu)
	menu.free()


func _test_responsive_hud_landscape_and_portrait() -> void:
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	scene.apply_responsive_layout()
	await process_frame

	_assert(scene.is_landscape_layout(), "MainScene detects 1280x720 as landscape")
	_assert(scene._side_panel != null and scene._side_panel.visible, "Right command panel visible in 1280x720 landscape")
	_assert(scene._hud._bottom_panel != null and not scene._hud._bottom_panel.visible, "Bottom panel hidden in 1280x720 landscape")
	_assert(scene._hud.get_action_buttons_parent() == scene._hud._side_actions_slot, "Action buttons placed in right command panel in landscape")

	# Mutual exclusivity in toast slot
	scene._hud.show_onboarding_tip("TIP_TURN_1")
	_assert(scene._hud._tip_panel.visible, "Onboarding tip visible when triggered")
	scene._hud.show_info_toast("Test Toast")
	_assert(scene._hud.is_info_toast_visible() and not scene._hud._tip_panel.visible, "Info toast hides onboarding tip so banners never stack")

	# Switch to portrait 360x640
	scene.size = Vector2(360, 640)
	scene.apply_responsive_layout()
	await process_frame
	_assert(not scene.is_landscape_layout(), "MainScene detects 360x640 as portrait")
	_assert(not scene._side_panel.visible, "Right command panel hidden in 360x640 portrait")
	_assert(scene._hud._bottom_panel.visible, "Bottom panel visible in 360x640 portrait")
	_assert(scene._hud.get_action_buttons_parent() == scene._hud._bottom_vbox, "Action buttons returned to bottom panel in portrait")

	root.remove_child(scene)
	scene.free()


func _test_3d_widescreen_camera_framing() -> void:
	var bv3d := BoardView3D.new()
	root.add_child(bv3d)
	var board := BoardState.new()
	board.setup_default_board()
	bv3d.set_board_state(board, "alpha_0")

	var corners: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(GameTypes.BOARD_WIDTH - 1, 0),
		Vector2i(0, GameTypes.BOARD_HEIGHT - 1),
		Vector2i(GameTypes.BOARD_WIDTH - 1, GameTypes.BOARD_HEIGHT - 1),
	]
	for vp_sz: Vector2 in [Vector2(870, 630), Vector2(1280, 720), Vector2(360, 640)]:
		bv3d.size = vp_sz
		bv3d._on_resized()
		await process_frame
		for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			bv3d.set_perspective_for_team(team)
			await process_frame
			for c: Vector2i in corners:
				_assert(bv3d.is_coord_in_view(c), "3D corner %s in view at %s for team %d" % [str(c), str(vp_sz), team])

	bv3d.queue_free()
	await process_frame
