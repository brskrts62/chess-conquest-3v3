extends SceneTree

const LocalizationEmbedded = preload("res://scripts/core/localization_embedded.gd")
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run() -> void:
	_test_new_localization_keys_tr_en_ru()
	_test_theme_manager_persistence_and_profiles()
	await _test_board_view_3d_all_four_themes()
	_test_main_menu_free_theme_selector_and_version()

	if _failures.is_empty():
		print("PASS: test_v16_theme_variants (all assertions)")
		quit(0)
	else:
		print("FAIL: test_v16_theme_variants (%d failures)" % _failures.size())
		quit(1)


func _test_new_localization_keys_tr_en_ru() -> void:
	var required_keys: Array[String] = [
		"MENU_THEME_LABEL",
		"THEME_NAME_ROYAL_GOLD",
		"THEME_NAME_VEINED_MARBLE",
		"THEME_NAME_CLASSIC_WALNUT",
		"THEME_NAME_CRYSTAL_GLASS",
		"THEME_NAME_SCULPTED_BAROQUE",
		"HUD_BTN_THEME_SHORT",
		"HUD_BTN_THEME_FMT",
	]
	for loc: String in ["tr", "en", "ru"]:
		var table: Dictionary = LocalizationEmbedded.TRANSLATIONS.get(loc, {})
		for k: String in required_keys:
			var val: String = str(table.get(k, "")).strip_edges()
			_assert(not val.is_empty() and val != k, "Missing embedded '%s' for locale '%s'" % [k, loc])
		TranslationServer.set_locale(loc)
		for k: String in required_keys:
			var tr_val: String = TranslationServer.translate(k)
			_assert(not tr_val.is_empty() and tr_val != k, "TranslationServer failed '%s' for locale '%s'" % [k, loc])
	TranslationServer.set_locale("tr")


func _test_theme_manager_persistence_and_profiles() -> void:
	var tm: Node = ThemeManagerScript.new()
	root.add_child(tm)
	_assert(str(tm.call("get_theme")) == "royal_gold", "Expected default theme royal_gold")
	var supported: PackedStringArray = tm.call("get_supported_themes")
	_assert(supported.size() == 5, "Expected 5 supported themes, got %d" % supported.size())

	for t_id: String in supported:
		var prof: Dictionary = tm.call("get_lighting_profile", t_id)
		_assert(prof.has("bg_color") and prof.has("key_energy") and prof.has("exposure"), "Missing lighting profile fields for '%s'" % t_id)
		var scene: PackedScene = tm.call("get_board_scene", t_id)
		_assert(scene != null, "Expected preloaded board scene for '%s'" % t_id)

	_assert(bool(tm.call("set_theme", "crystal_glass", true)), "set_theme('crystal_glass') should succeed")
	_assert(str(tm.call("load_saved_theme")) == "crystal_glass", "Saved theme should persist as crystal_glass")

	# Restore clean default
	tm.call("set_theme", "royal_gold", true)
	tm.call("clear_saved_theme")
	root.remove_child(tm)
	tm.free()


func _test_board_view_3d_all_four_themes() -> void:
	var bv3d := BoardView3D.new()
	bv3d.size = Vector2(800, 960)
	root.add_child(bv3d)
	bv3d._on_resized()

	var board := BoardState.new()
	board.setup_default_board()
	bv3d.set_board_state(board, "alpha_0")
	await process_frame

	for t_id: String in ["royal_gold", "veined_marble", "classic_walnut", "crystal_glass", "sculpted_baroque"]:
		bv3d.set_board_theme(t_id)
		await process_frame
		_assert(bv3d.get_board_theme() == t_id, "BoardView3D theme mismatch: expected '%s', got '%s'" % [t_id, bv3d.get_board_theme()])
		_assert(bv3d.is_arena_glb_loaded(), "Arena GLB not loaded for theme '%s'" % t_id)
		_assert(bv3d.get_arena_mesh_count() >= 10, "Expected >= 10 visible meshes for '%s', got %d" % [t_id, bv3d.get_arena_mesh_count()])
		for part_name: String in ["Tabletop_Anthracite", "Board_Walnut_Frame", "Board_Tiles_Light", "Board_Tiles_Dark"]:
			_assert(bv3d.has_arena_part(part_name), "Missing arena part '%s' in theme '%s'" % [part_name, t_id])

		# Verify piece & king materials update cleanly
		var alpha_mat: StandardMaterial3D = ChessMeshFactory.create_team_material(GameTypes.Team.ALPHA, false, t_id)
		var bravo_mat: StandardMaterial3D = ChessMeshFactory.create_team_material(GameTypes.Team.BRAVO, false, t_id)
		_assert(alpha_mat != null and bravo_mat != null, "Expected piece materials for '%s'" % t_id)
		if t_id == "crystal_glass":
			_assert(alpha_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and alpha_mat.rim_enabled, "Expected alpha + rim on crystal_glass Alpha pieces")
			_assert(bravo_mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and bravo_mat.rim_enabled, "Expected alpha + rim on crystal_glass Bravo pieces")
		elif t_id == "sculpted_baroque":
			_assert(bv3d.has_arena_part("Board_Baroque_Corners"), "Expected Board_Baroque_Corners on sculpted_baroque board")
			for kind: int in ChessMeshFactory.get_all_piece_kinds():
				var b_mesh: ArrayMesh = ChessMeshFactory.get_piece_mesh(kind, "sculpted_baroque")
				var b_verts: int = ChessMeshFactory.get_piece_vertex_count(kind, "sculpted_baroque")
				_assert(b_mesh != null and ChessMeshFactory.is_using_baroque_glb(kind), "Expected imported baroque GLB for kind %d" % kind)
				_assert(b_verts >= 200, "Expected >= 200 verts on baroque piece kind %d, got %d" % [kind, b_verts])

		# Verify 3D FX still work on every theme
		bv3d.trigger_king_hit_effect(GameTypes.BRAVO_KING_START, 0.05)
		bv3d.trigger_shield_break_effect(Vector2i(3, 4), 0.05)
		bv3d.trigger_promotion_glow(Vector2i(2, 1), 0.05)
		bv3d.set_match_act(3)
		_assert(bv3d.is_golden_final_atmosphere_active(), "Expected Act 3 golden atmosphere active for '%s'" % t_id)
		bv3d.set_match_act(1)

	bv3d.queue_free()
	await process_frame


func _test_main_menu_free_theme_selector_and_version() -> void:
	var menu := MainMenuView.new()
	menu.size = Vector2(1080, 1920)
	root.add_child(menu)
	_assert(menu.get_version_text() == "v1.6", "Expected MainMenuView version 'v1.6', got '%s'" % menu.get_version_text())
	var btns: Dictionary = menu.get_theme_buttons()
	_assert(btns.size() == 5, "Expected 5 free theme buttons in MainMenuView, got %d" % btns.size())
	for t_id in btns.keys():
		var b: Button = btns[t_id] as Button
		_assert(b != null and not b.disabled, "Theme button '%s' must be enabled and free" % str(t_id))
		var upper_txt: String = b.text.to_upper()
		_assert(not upper_txt.contains("PRO") and not upper_txt.contains("$") and not upper_txt.contains("LOCK"), "Theme button '%s' must not contain paywall text: '%s'" % [str(t_id), b.text])
	root.remove_child(menu)
	menu.free()
