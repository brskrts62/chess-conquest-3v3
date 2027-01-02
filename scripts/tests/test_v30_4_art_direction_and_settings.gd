extends SceneTree
## Headless verification for LoreConquest v3.0.4 Art Direction Overhaul:
##   1) Original SVG emblem + 9 UI SVG icons exist & preload cleanly in UiStyle
##   2) Magazine-cover MainMenuView: v3.0.4, 3 Quick-Play cards (5+0, 10+0, 15+10), signal emission
##   3) In-match HUD top-right simplified to ONLY 2 visible buttons (Mute + Settings)
##   4) SettingsDrawer open/close, Flip Board (persists across board sync), Auto-Queen promotion skip,
##      Coordinates toggle (3D & 2D), CinematicOverlay MOUSE_FILTER_IGNORE
##   5) Zero regressions on 32-piece FIDE board and 1,330-question bank

const MainSceneRes: PackedScene = preload("res://scenes/main.tscn")
const MainMenuView := preload("res://scripts/ui/main_menu_view.gd")
const SettingsDrawer := preload("res://scripts/ui/settings_drawer.gd")
const UiStyle := preload("res://scripts/ui/ui_style.gd")
const GameTypes := preload("res://scripts/core/game_types.gd")
const BoardState := preload("res://scripts/core/board_state.gd")
const ChessEngine := preload("res://scripts/core/chess_engine.gd")
const QuestionBank := preload("res://scripts/core/question_bank.gd")
const UserPrefs := preload("res://scripts/core/user_prefs.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: %s" % msg)
		_failed += 1


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_svg_assets_and_design_system()
	await _test_main_menu_quick_play()
	await _test_hud_settings_drawer_flip_autoqueen_coords()
	_test_fide_and_bank_integrity()
	if _failed > 0:
		printerr("test_v30_4_art_direction_and_settings FAILED (%d)" % _failed)
		quit(1)
	else:
		print("PASS: test_v30_4_art_direction_and_settings (SVGs, shader, menu quick-play, clean HUD, SettingsDrawer, Flip/Auto-Queen/Coords)")
		quit(0)


func _test_svg_assets_and_design_system() -> void:
	var icon_files: Array[String] = [
		"res://assets/icons/loreconquest_emblem.svg",
		"res://assets/icons/settings.svg",
		"res://assets/icons/flip_board.svg",
		"res://assets/icons/volume_on.svg",
		"res://assets/icons/volume_off.svg",
		"res://assets/icons/fullscreen.svg",
		"res://assets/icons/close.svg",
		"res://assets/icons/bot.svg",
		"res://assets/icons/globe.svg",
		"res://assets/icons/key.svg",
	]
	for path: String in icon_files:
		_assert(FileAccess.file_exists(path), "Missing SVG asset: %s" % path)

	for icon_key: String in ["emblem", "settings", "flip_board", "volume_on", "volume_off", "fullscreen", "close", "bot", "globe", "key"]:
		_assert(UiStyle.get_icon(icon_key) != null, "UiStyle icon registry missing: %s" % icon_key)

	var overlay := UiStyle.create_cinematic_overlay()
	_assert(overlay.mouse_filter == Control.MOUSE_FILTER_IGNORE, "CinematicOverlay must have MOUSE_FILTER_IGNORE")
	overlay.free()


func _test_main_menu_quick_play() -> void:
	var menu := MainMenuView.new()
	root.add_child(menu)
	menu.size = Vector2(1280, 720)
	await process_frame
	_assert(menu.get_version_text() == "v3.1.1", "MainMenuView version must be v3.1.1 (got '%s')" % menu.get_version_text())
	var qp_btns: Array[Button] = menu.get_quick_play_buttons()
	_assert(qp_btns.size() == 3, "MainMenuView must expose 3 quick-play time control cards")
	if qp_btns.size() == 3:
		_assert(qp_btns[0].text.contains("5+0"), "First quick-play card must be 5+0")
		_assert(qp_btns[1].text.contains("10+0"), "Second quick-play card must be 10+0")
		_assert(qp_btns[2].text.contains("15+10"), "Third quick-play card must be 15+10")
	var got_preset: Array[int] = [-1]
	menu.quick_play_requested.connect(func(p: int) -> void: got_preset[0] = p)
	qp_btns[0].emit_signal("pressed")
	_assert(got_preset[0] == GameTypes.TimeControlPreset.BLITZ_5_0, "5+0 card must emit BLITZ_5_0")
	root.remove_child(menu)
	menu.free()


func _test_hud_settings_drawer_flip_autoqueen_coords() -> void:
	UserPrefs.save_prefs(UserPrefs.DEFAULTS.duplicate(true))
	var scene: Node = MainSceneRes.instantiate()
	root.add_child(scene)
	await process_frame
	scene.call("_on_role_confirmed", GameTypes.PieceRole.KNIGHT)
	await process_frame
	await process_frame

	var hud = scene.get("_hud")
	var util_row: HBoxContainer = hud.get("_util_btn_row")
	var visible_util: int = 0
	for ch: Node in util_row.get_children():
		if ch is Button and (ch as Button).visible:
			visible_util += 1
	_assert(visible_util == 2, "Top-right HUD must show strictly 2 visible buttons (Mute + Settings), got %d" % visible_util)

	var drawer: SettingsDrawer = scene.get("_settings_drawer")
	_assert(drawer != null, "SettingsDrawer must be mounted in MainScene")
	_assert(not drawer.visible and drawer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed SettingsDrawer must not block mouse input")

	drawer.open_drawer(true)
	await process_frame
	_assert(drawer.is_open() and drawer.visible, "SettingsDrawer must open cleanly")

	# Toggle Flip Board and confirm it persists across board sync
	drawer.get_flip_button().emit_signal("pressed")
	await process_frame
	var b3d = scene.get("_board_view_3d")
	var b2d = scene.get("_board_view")
	_assert(b3d.is_manual_flip() and b3d.is_perspective_flipped(), "3D board must flip immediately")
	_assert(b2d.is_manual_flip() and b2d.is_perspective_flipped(), "2D board must flip immediately")
	scene.call("_sync_boards_with_state", scene.get("_match_manager").get_board(), "alpha_0", GameTypes.Team.ALPHA)
	_assert(b3d.is_perspective_flipped(), "Manual flip must persist across board sync")

	# Toggle Coordinates
	drawer.get_coordinates_button().emit_signal("pressed")
	await process_frame
	_assert(not b3d.are_coordinates_visible() and not b2d.are_coordinates_visible(), "Coordinates toggle must hide coords on 3D & 2D")

	# Toggle Auto-Queen and confirm PromotionPanel is skipped
	drawer.get_auto_queen_button().emit_signal("pressed")
	await process_frame
	_assert(bool(scene.get("_auto_queen_enabled")), "Auto-Queen flag must toggle on")
	scene.call("_on_local_promotion_requested", "alpha_0", GameTypes.Team.ALPHA)
	await process_frame
	_assert(not scene.get("_promotion_panel").visible, "Auto-Queen must skip opening PromotionPanel")
	drawer.close_drawer()
	await process_frame
	_assert(not drawer.visible and drawer.mouse_filter == Control.MOUSE_FILTER_IGNORE, "Closed drawer must restore MOUSE_FILTER_IGNORE")

	UserPrefs.save_prefs(UserPrefs.DEFAULTS.duplicate(true))
	root.remove_child(scene)
	scene.free()


func _test_fide_and_bank_integrity() -> void:
	var b := BoardState.new()
	ChessEngine.setup_standard_position(b)
	_assert(b.get_all_pieces().size() == 32, "Standard FIDE position must still have 32 pieces")
	var bank := QuestionBank.new()
	bank.configure_history_persistence("user://test_v304_seen.json", false)
	_assert(bank.load_from_file() == OK and bank.get_question_count() >= 1330, "Question bank must keep all 1,330 entries intact")
