extends SceneTree

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run() -> void:
	_test_imported_glb_staunton_meshes()
	_test_board_badge_you_localization()
	await _test_3d_valid_moves_shields_and_orbit_raycast()

	if _failures.is_empty():
		print("PASS: test_phase12_c_3d_studio_overhaul (all assertions)")
		quit(0)
	else:
		print("FAIL: test_phase12_c_3d_studio_overhaul (%d failures)" % _failures.size())
		quit(1)


func _test_imported_glb_staunton_meshes() -> void:
	ChessMeshFactory.clear_cache()
	var kinds: Array[int] = ChessMeshFactory.get_all_piece_kinds()
	_assert(kinds.size() == 6, "Expected 6 Staunton piece kinds")
	for k in kinds:
		var mesh: ArrayMesh = ChessMeshFactory.get_piece_mesh(k)
		var v_count: int = ChessMeshFactory.get_piece_vertex_count(k)
		_assert(mesh != null and mesh.get_surface_count() > 0, "Missing mesh for kind %d" % k)
		_assert(ChessMeshFactory.is_using_imported_glb(k), "Expected imported CC0 .glb mesh for kind %d" % k)
		_assert(v_count >= 200, "Expected high-detail >= 200 verts for kind %d, got %d" % [k, v_count])


func _test_board_badge_you_localization() -> void:
	var expected := {
		"tr": "SEN",
		"en": "YOU",
		"ru": "ВЫ",
	}
	for loc in expected.keys():
		TranslationServer.set_locale(loc)
		var val: String = TranslationServer.translate("BOARD_BADGE_YOU")
		_assert(val == expected[loc], "BOARD_BADGE_YOU in '%s' expected '%s', got '%s'" % [loc, expected[loc], val])
	TranslationServer.set_locale("tr")


func _test_3d_valid_moves_shields_and_orbit_raycast() -> void:
	var bv3d := BoardView3D.new()
	bv3d.size = Vector2(800, 960)
	root.add_child(bv3d)
	bv3d._on_resized()
	await process_frame

	_assert(bv3d.is_arena_glb_loaded(), "Expected royal_arena_board.glb to be loaded in BoardView3D")
	_assert(bv3d.get_arena_mesh_count() >= 10, "Expected >= 10 visible arena meshes in BoardView3D, got %d" % bv3d.get_arena_mesh_count())
	for part_name: String in ["Tabletop_Anthracite", "Board_Walnut_Frame", "Board_Tiles_Light", "Board_Tiles_Dark"]:
		_assert(bv3d.has_arena_part(part_name), "Expected visible arena part '%s' in BoardView3D" % part_name)
	var mat_sanitized_ok: bool = true
	var mat_stack: Array[Node] = [bv3d._arena_scene_node]
	while not mat_stack.is_empty():
		var mn: Node = mat_stack.pop_back()
		if mn is MeshInstance3D:
			var mmi := mn as MeshInstance3D
			if mmi.mesh != null:
				for si: int in range(mmi.mesh.get_surface_count()):
					var smat: Material = mmi.get_active_material(si)
					if smat is BaseMaterial3D:
						var bm := smat as BaseMaterial3D
						if bm.cull_mode != BaseMaterial3D.CULL_DISABLED or bm.clearcoat_enabled or bm.metallic > 0.65:
							mat_sanitized_ok = false
		for mc: Node in mn.get_children():
			mat_stack.append(mc)
	_assert(mat_sanitized_ok, "Expected WebGL Compatibility material sanitization on all arena meshes (CULL_DISABLED, no clearcoat, metallic <= 0.65)")
	_assert(bv3d.is_arena_metrics_loaded(), "Expected arena_metrics.json to be loaded in BoardView3D")
	var metrics: Dictionary = bv3d.get_arena_metrics()
	_assert(metrics.get("tile_centers", {}).size() == 80, "Expected 80 tile_centers in arena_metrics.json")

	var board := BoardState.new()
	board.setup_default_board()
	var shielded_coord := Vector2i(3, 4)
	var tile: BoardTile = board.get_tile(shielded_coord)
	if tile != null:
		tile.shield_turns = 1

	bv3d.set_board_state(board, "alpha_0")
	await process_frame

	# Hover marker visibility check
	bv3d.set_interactive(true)
	bv3d.set_hovered_coord(Vector2i(3, 4))
	_assert(bv3d.is_hover_marker_visible() and bv3d.get_hovered_coord() == Vector2i(3, 4), "Expected 3D hover frame visible at (3, 4)")
	bv3d.set_hovered_coord(Vector2i(-1, -1))
	_assert(not bv3d.is_hover_marker_visible(), "Expected 3D hover frame hidden when coord is (-1, -1)")

	# Bug C: 3D S1 shield dome + ring must be active when shield_turns > 0
	_assert(bv3d.get_active_shield_count() == 1, "Expected 1 active 3D shield dome, got %d" % bv3d.get_active_shield_count())

	# Bug A: set_valid_moves must render markers even if called before set_interactive(true)
	bv3d.set_interactive(false)
	var moves: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)]
	bv3d.set_valid_moves(moves)
	await process_frame
	_assert(bv3d.get_active_valid_move_marker_count() == 3, "Expected 3 visible 3D valid-move markers, got %d" % bv3d.get_active_valid_move_marker_count())
	bv3d.set_interactive(true)
	_assert(bv3d.get_active_valid_move_marker_count() == 3, "Expected 3 visible 3D valid-move markers after set_interactive(true)")
	bv3d.clear_valid_moves()
	await process_frame
	_assert(bv3d.get_active_valid_move_marker_count() == 0, "Expected 0 markers after clear_valid_moves()")

	# Raycast accuracy across Alpha, Bravo, and clamped orbit angles
	var sample_coords: Array[Vector2i] = [
		Vector2i(0, 0),
		Vector2i(7, 0),
		Vector2i(3, 4),
		Vector2i(4, 5),
		Vector2i(0, 9),
		Vector2i(7, 9),
	]
	for team in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		bv3d.set_perspective_for_team(team)
		for orbit_pair in [[0.0, 40.5], [-20.0, 35.0], [20.0, 60.0]]:
			bv3d.set_camera_orbit(orbit_pair[0], orbit_pair[1])
			await process_frame
			for c in sample_coords:
				var sp: Vector2 = bv3d.grid_to_screen(c)
				var hit: Vector2i = bv3d.screen_to_grid(sp)
				_assert(hit == c, "Raycast mismatch team=%d orbit=%s coord=%s -> hit=%s" % [team, str(orbit_pair), str(c), str(hit)])

	# SubViewport scaling mismatch check
	bv3d.reset_camera_orbit()
	bv3d.set_perspective_for_team(GameTypes.Team.ALPHA)
	bv3d._viewport_container.stretch = false
	bv3d._viewport.size = Vector2i(400, 480)
	await process_frame
	for c in sample_coords:
		var sp_scaled: Vector2 = bv3d.grid_to_screen(c)
		var hit_scaled: Vector2i = bv3d.screen_to_grid(sp_scaled)
		_assert(hit_scaled == c, "Scaled SubViewport raycast mismatch coord=%s -> hit=%s" % [str(c), str(hit_scaled)])
	bv3d._viewport_container.stretch = true

	bv3d.reset_camera_orbit()
	bv3d.queue_free()
	await process_frame
