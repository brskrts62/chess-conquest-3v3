extends SceneTree
## Headless unit & integration tests for v1.2-A:
## - ChessMeshFactory generates valid non-empty ArrayMesh for all 6 Staunton piece types
## - BoardView3D implements BoardView API cleanly (state, valid moves, shields, streaks, vote pins, highlights)
## - Raycast / projection round-trip (screen_to_grid(grid_to_screen(c)) == c) in Alpha (0°) & Bravo (180°)
## - MainScene 3D/2D toggle preserves match state mid-match + HUD_VIEW_3D / HUD_VIEW_2D TR/EN/RU localization
## Run: godot --headless --path . --script res://scripts/tests/test_phase12_a_3d_arena.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const ChessMeshFactory = preload("res://scripts/ui/chess_mesh_factory.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 v1.2-A 3D Arena & Staunton Mesh Tests ===")
	_test_chess_mesh_factory_all_six_pieces()
	_test_board_view_3d_api_and_raycast_alpha_bravo()
	_test_main_scene_3d_2d_toggle_and_localization()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)
	return true


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_chess_mesh_factory_all_six_pieces() -> void:
	ChessMeshFactory.clear_cache()
	var kinds: Array[int] = ChessMeshFactory.get_all_piece_kinds()
	_assert_true(kinds.size() == 6, "ChessMeshFactory exposes all 6 piece kinds (Pawn, Rook, Knight, Bishop, Queen, King)")

	var all_valid: bool = true
	for k: int in kinds:
		var mesh: ArrayMesh = ChessMeshFactory.get_piece_mesh(k)
		if mesh == null or mesh.get_surface_count() <= 0 or mesh.surface_get_array_len(0) <= 0:
			all_valid = false
			printerr("[FAIL] Invalid mesh for kind=%d" % k)
	_assert_true(all_valid, "ChessMeshFactory produces valid non-empty ArrayMesh for all 6 Staunton piece types")

	var mat_a: StandardMaterial3D = ChessMeshFactory.create_team_material(GameTypes.Team.ALPHA, false)
	var mat_b: StandardMaterial3D = ChessMeshFactory.create_team_material(GameTypes.Team.BRAVO, true)
	_assert_true(
		mat_a != null and mat_b != null and mat_a.albedo_color != mat_b.albedo_color,
		"ChessMeshFactory produces distinct PBR StandardMaterial3D for Alpha and Bravo"
	)


func _test_board_view_3d_api_and_raycast_alpha_bravo() -> void:
	var bv3 := BoardView3D.new()
	bv3.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bv3.size = Vector2(800.0, 960.0)
	root.add_child(bv3)
	bv3._on_resized()

	var board := BoardState.new()
	board.setup_default_board()
	var star_tile: BoardTile = board.get_tile(Vector2i(2, 4))
	if star_tile != null:
		star_tile.shield_turns = 1

	bv3.set_board_state(board, "alpha_0")
	bv3.set_valid_moves([Vector2i(1, 2), Vector2i(2, 1)])
	bv3.set_interactive(true)
	bv3.set_player_streaks({"alpha_0": 3})
	bv3.set_locked_target(Vector2i(1, 2))
	bv3.set_team_vote_pins({"alpha_0": {"type": "move", "piece_id": "alpha_0", "target_coord": Vector2i(1, 2)}}, {})
	bv3.set_resolution_highlights([{"kind": "capture", "team": GameTypes.Team.ALPHA, "from_coord": Vector2i(0, 0), "target_coord": Vector2i(1, 2), "badge": "OK"}])

	_assert_true(
		bv3.has_visible_valid_moves()
		and bv3.has_hot_streak("alpha_0")
		and bv3.get_grouped_vote_pins().size() == 1
		and not bv3.is_perspective_flipped(),
		"BoardView3D mirrors BoardView state, valid moves, streaks, and vote pins cleanly"
	)

	var sample_coords: Array[Vector2i] = [
		Vector2i(0, 0), # a1
		Vector2i(7, 0), # h1
		Vector2i(3, 3), # d4
		Vector2i(4, 4), # e5
		Vector2i(0, 7), # a8
		Vector2i(7, 7), # h8
		Vector2i(0, 9), # a10
		Vector2i(7, 9), # h10
	]

	var alpha_raycast_ok: bool = true
	bv3.set_perspective_for_team(GameTypes.Team.ALPHA)
	for c: Vector2i in sample_coords:
		var sp: Vector2 = bv3.grid_to_screen(c)
		var hit: Vector2i = bv3.screen_to_grid(sp)
		if hit != c:
			alpha_raycast_ok = false
			printerr("[FAIL] Alpha raycast mismatch for %s -> screen=%s -> hit=%s" % [c, sp, hit])
	_assert_true(alpha_raycast_ok, "Alpha (0°) Camera3D raycast/projection round-trips corner & center squares accurately")

	var bravo_raycast_ok: bool = true
	bv3.set_perspective_for_team(GameTypes.Team.BRAVO)
	for c: Vector2i in sample_coords:
		var sp_b: Vector2 = bv3.grid_to_screen(c)
		var hit_b: Vector2i = bv3.screen_to_grid(sp_b)
		if hit_b != c:
			bravo_raycast_ok = false
			printerr("[FAIL] Bravo raycast mismatch for %s -> screen=%s -> hit=%s" % [c, sp_b, hit_b])
	var bravo_king_screen: Vector2 = bv3.grid_to_screen(GameTypes.BRAVO_KING_START)
	var alpha_king_screen: Vector2 = bv3.grid_to_screen(GameTypes.ALPHA_KING_START)
	_assert_true(
		bravo_raycast_ok and bv3.is_perspective_flipped() and bravo_king_screen.y > alpha_king_screen.y,
		"Bravo (180°) Camera3D raycast round-trips accurately and places Bravo King at bottom of screen"
	)

	root.remove_child(bv3)
	bv3.free()


func _test_main_scene_3d_2d_toggle_and_localization() -> void:
	var scene := MainScene.new()
	root.add_child(scene)
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)

	_assert_true(
		not scene.is_board_3d_mode()
		and scene._board_view.visible
		and not scene._board_view_3d.visible
		and scene._hud.get_view_mode_button_text() == TranslationServer.translate("HUD_VIEW_2D"),
		"MainScene defaults to 2D mode pending Blender 3D with HUD_VIEW_2D toggle label"
	)

	var moves_before: Array[Vector2i] = scene._board_view.get_valid_moves()
	scene.set_board_3d_mode(true)
	var is_3d_ok: bool = scene.is_board_3d_mode() and scene._board_view_3d.visible and (not scene._board_view.visible)
	var moves_3d: Array[Vector2i] = scene._board_view_3d.get_valid_moves()
	scene.set_board_3d_mode(false)
	var moves_after: Array[Vector2i] = scene._board_view.get_valid_moves()
	_assert_true(
		is_3d_ok
		and not scene.is_board_3d_mode()
		and scene._board_view.visible
		and moves_3d == moves_before
		and moves_after == moves_before,
		"MainScene toggles 2D -> 3D -> 2D mid-match while preserving board state and valid moves"
	)

	root.remove_child(scene)
	scene.free()

	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var v3d: String = TranslationServer.translate("HUD_VIEW_3D")
		var v2d: String = TranslationServer.translate("HUD_VIEW_2D")
		_assert_true(
			not v3d.is_empty() and v3d != "HUD_VIEW_3D" and not v2d.is_empty() and v2d != "HUD_VIEW_2D",
			"HUD_VIEW_3D and HUD_VIEW_2D translate cleanly in '%s'" % loc
		)
	TranslationServer.set_locale(prev_locale)
