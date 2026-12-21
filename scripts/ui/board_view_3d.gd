class_name BoardView3D
extends Control
## Modular 3D Arena renderer and raycast input handler for Chess Conquest 3v3.
## Implements the exact same public signal & method interface as BoardView so
## MainScene can switch seamlessly between 3D and 2D without losing state.

signal move_selected(piece_id: String, target_coord: Vector2i)
signal team_vote_selected(target_piece_id: String, target_coord: Vector2i)
signal ally_piece_selected(piece_id: String)
signal piece_clicked(piece_id: String)
signal invalid_piece_tapped(clicked_piece_id: String, coord: Vector2i)
signal tile_category_hovered(coord: Vector2i, category: String)
signal tile_clicked(coord: Vector2i)

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const BoardView2D = preload("res://scripts/ui/board_view.gd")
const ChessMeshFactory = preload("res://scripts/ui/chess_mesh_factory.gd")

const TILE_SIZE: float = 1.0
const TILE_HEIGHT: float = 0.14
const ATTENTION_FLASH_DURATION: float = 0.6

# Mirror core BoardState / interaction state
var _board: BoardState = null
var _human_piece_id: String = "alpha_0"
var _valid_moves: Array[Vector2i] = []
var _show_valid_moves: bool = true
var _locked_target: Vector2i = Vector2i(-1, -1)
var _interactive: bool = true
var _resolution_highlights: Array[Dictionary] = []
var _active_stage_piece_id: String = ""
var _selectable_team: int = GameTypes.Team.NONE
var _selected_piece_id: String = "alpha_0"
var _team_vote_pins: Array[Dictionary] = []
var _player_streaks: Dictionary = {}
var _hovered_coord: Vector2i = Vector2i(-1, -1)
var _flipped_perspective: bool = false
var _tile_categories_override: Dictionary = {}

# Transient visual effect timers
var _pulse_time: float = 0.0
var _attention_flash_remaining: float = 0.0
var _king_hit_coord: Vector2i = Vector2i(-1, -1)
var _king_hit_remaining: float = 0.0
var _king_hit_duration: float = 0.35
var _promotion_glow_coord: Vector2i = Vector2i(-1, -1)
var _promotion_glow_remaining: float = 0.0
var _promotion_glow_duration: float = 0.85
var _shield_pulse_coord: Vector2i = Vector2i(-1, -1)
var _shield_pulse_remaining: float = 0.0
var _shield_pulse_duration: float = 0.70

# 3D Scene Nodes
var _viewport_container: SubViewportContainer
var _viewport: SubViewport
var _world_root: Node3D
var _camera: Camera3D
var _board_root: Node3D
var _pieces_root: Node3D
var _markers_root: Node3D
var _overlay_2d: Control

# Cached tile meshes & materials for fast state updates
var _tile_meshes: Dictionary = {} # Vector2i -> MeshInstance3D
var _tile_base_mats: Dictionary = {} # Vector2i -> StandardMaterial3D
var _piece_nodes: Dictionary = {} # String -> Node3D
var _king_nodes: Dictionary = {} # int (Team) -> Node3D

# Shared marker meshes & materials
var _ring_mesh: TorusMesh
var _disk_mesh: CylinderMesh
var _dome_mesh: SphereMesh
var _mat_valid: StandardMaterial3D
var _mat_suggest: StandardMaterial3D
var _mat_locked: StandardMaterial3D
var _mat_shield: StandardMaterial3D
var _mat_you_ring: StandardMaterial3D
var _mat_streak_ring: StandardMaterial3D
var _mat_king_alpha_frame: StandardMaterial3D
var _mat_king_bravo_frame: StandardMaterial3D


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_3d_scene()
	resized.connect(_on_resized)
	_on_resized()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	set_process(true)


func _process(delta: float) -> void:
	if _interactive:
		_pulse_time += delta
	if _attention_flash_remaining > 0.0:
		_attention_flash_remaining = maxf(0.0, _attention_flash_remaining - delta)
	if _king_hit_remaining > 0.0:
		_king_hit_remaining = maxf(0.0, _king_hit_remaining - delta)
	if _promotion_glow_remaining > 0.0:
		_promotion_glow_remaining = maxf(0.0, _promotion_glow_remaining - delta)
	if _shield_pulse_remaining > 0.0:
		_shield_pulse_remaining = maxf(0.0, _shield_pulse_remaining - delta)
	if _king_hit_remaining > 0.0 and _camera != null:
		_update_camera_transform()
	if _overlay_2d != null and visible:
		_overlay_2d.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_on_resized()


func _on_resized() -> void:
	if _viewport != null and (_viewport_container == null or not _viewport_container.stretch):
		var vp_size := Vector2i(maxi(64, int(roundf(size.x))), maxi(64, int(roundf(size.y))))
		if _viewport.size != vp_size:
			_viewport.size = vp_size
	_update_camera_transform()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


# --- Public API Matching BoardView ---

func set_board_state(board: BoardState, human_piece_id: String = "alpha_0") -> void:
	_board = board
	_human_piece_id = human_piece_id
	_flipped_perspective = human_piece_id.begins_with("bravo")
	if _selected_piece_id.is_empty():
		_selected_piece_id = human_piece_id
	_update_camera_transform()
	_sync_3d_board_and_pieces()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func set_active_stage_piece(piece_id: String) -> void:
	_active_stage_piece_id = piece_id
	_rebuild_markers()


func set_player_streaks(streaks: Dictionary) -> void:
	_player_streaks = streaks.duplicate()
	_rebuild_markers()


func get_player_streak(piece_id: String) -> int:
	return int(_player_streaks.get(piece_id, 0))


func has_hot_streak(piece_id: String) -> bool:
	return get_player_streak(piece_id) >= GameTypes.HOT_STREAK_THRESHOLD


func set_act2_team_selection(team: int, selected_piece_id: String = "") -> void:
	_selectable_team = team
	if not selected_piece_id.is_empty():
		_selected_piece_id = selected_piece_id
	elif not _human_piece_id.is_empty():
		_selected_piece_id = _human_piece_id
	_rebuild_markers()


func get_selected_piece_id() -> String:
	return _selected_piece_id


func is_suggesting_for_ally() -> bool:
	return _selectable_team != GameTypes.Team.NONE and _selected_piece_id != _human_piece_id


func set_team_vote_pins(votes: Dictionary, locked_action: Dictionary = {}) -> void:
	_team_vote_pins.clear()
	if _board == null:
		_rebuild_markers()
		return

	var grouped: Dictionary = {}
	for voter_var: Variant in votes.keys():
		var vote: Dictionary = votes[voter_var] as Dictionary
		if str(vote.get("type", "")) != "move":
			continue
		var target_pid: String = str(vote.get("piece_id", ""))
		var target_coord: Vector2i = vote.get("target_coord", Vector2i(-1, -1))
		if target_pid.is_empty() or not GameTypes.is_valid_coord(target_coord):
			continue
		var key: String = "%s|%d,%d" % [target_pid, target_coord.x, target_coord.y]
		if not grouped.has(key):
			var p: BoardState.PieceState = _board.get_piece(target_pid)
			grouped[key] = {
				"piece_id": target_pid,
				"team": p.team if p != null else GameTypes.Team.ALPHA,
				"from_coord": p.coord if p != null else Vector2i(-1, -1),
				"target_coord": target_coord,
				"count": 0,
				"voters": [],
				"is_locked": false,
			}
		var entry: Dictionary = grouped[key] as Dictionary
		entry["count"] = int(entry["count"]) + 1
		(entry["voters"] as Array).append(str(voter_var))

	var locked_pid: String = str(locked_action.get("piece_id", ""))
	var locked_coord: Vector2i = locked_action.get("target_coord", Vector2i(-1, -1))
	for entry_var: Variant in grouped.values():
		var entry: Dictionary = entry_var as Dictionary
		var cnt: int = int(entry.get("count", 0))
		if cnt >= 2 or (str(entry.get("piece_id", "")) == locked_pid and entry.get("target_coord", Vector2i(-1, -1)) == locked_coord):
			entry["is_locked"] = true
		_team_vote_pins.append(entry)

	_rebuild_markers()


func clear_team_vote_pins() -> void:
	if _team_vote_pins.is_empty():
		return
	_team_vote_pins.clear()
	_rebuild_markers()


func get_grouped_vote_pins() -> Array[Dictionary]:
	return _team_vote_pins.duplicate(true)


func set_valid_moves(moves: Array[Vector2i]) -> void:
	_valid_moves = moves.duplicate()
	_show_valid_moves = not _valid_moves.is_empty()
	_rebuild_markers()


func clear_valid_moves() -> void:
	_valid_moves.clear()
	_show_valid_moves = false
	_rebuild_markers()


func get_valid_moves() -> Array[Vector2i]:
	return _valid_moves.duplicate()


func has_visible_valid_moves() -> bool:
	return _interactive and _show_valid_moves and not _valid_moves.is_empty()


func set_locked_target(coord: Vector2i) -> void:
	_locked_target = coord
	_rebuild_markers()


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	if not enabled:
		_attention_flash_remaining = 0.0
		_valid_moves.clear()
		_show_valid_moves = false
	_rebuild_markers()


func trigger_local_piece_attention(duration: float = ATTENTION_FLASH_DURATION) -> void:
	_attention_flash_remaining = maxf(_attention_flash_remaining, duration)


func is_attention_flash_active() -> bool:
	return _attention_flash_remaining > 0.0


func trigger_king_hit_effect(king_coord: Vector2i, duration: float = 0.35) -> void:
	if not GameTypes.is_valid_coord(king_coord):
		return
	_king_hit_coord = king_coord
	_king_hit_duration = maxf(0.05, duration)
	_king_hit_remaining = _king_hit_duration


func trigger_promotion_glow(coord: Vector2i, duration: float = 0.85) -> void:
	if not GameTypes.is_valid_coord(coord):
		return
	_promotion_glow_coord = coord
	_promotion_glow_duration = maxf(0.05, duration)
	_promotion_glow_remaining = _promotion_glow_duration


func trigger_shield_pulse(coord: Vector2i, duration: float = 0.70) -> void:
	if not GameTypes.is_valid_coord(coord):
		return
	_shield_pulse_coord = coord
	_shield_pulse_duration = maxf(0.05, duration)
	_shield_pulse_remaining = _shield_pulse_duration


func has_active_visual_effects() -> bool:
	return _king_hit_remaining > 0.0 or _promotion_glow_remaining > 0.0 or _shield_pulse_remaining > 0.0


func is_king_hit_effect_active() -> bool:
	return _king_hit_remaining > 0.0


func is_promotion_glow_active() -> bool:
	return _promotion_glow_remaining > 0.0


func is_shield_pulse_active() -> bool:
	return _shield_pulse_remaining > 0.0


func set_resolution_highlights(highlights: Array[Dictionary]) -> void:
	_resolution_highlights = highlights.duplicate(true)
	_rebuild_markers()


func clear_resolution_highlights() -> void:
	if _resolution_highlights.is_empty():
		return
	_resolution_highlights.clear()
	_rebuild_markers()


func refresh_view() -> void:
	_sync_3d_board_and_pieces()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func set_perspective_flipped(flipped: bool) -> void:
	if _flipped_perspective == flipped:
		return
	_flipped_perspective = flipped
	_update_camera_transform()
	_sync_3d_board_and_pieces()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func is_perspective_flipped() -> bool:
	return _flipped_perspective


func set_perspective_for_team(team: int) -> void:
	set_perspective_flipped(team == GameTypes.Team.BRAVO)


func grid_to_display(coord: Vector2i) -> Vector2i:
	return BoardView2D.map_grid_to_display(coord, _flipped_perspective)


func display_to_grid(display_coord: Vector2i) -> Vector2i:
	return BoardView2D.map_display_to_grid(display_coord, _flipped_perspective)


# Convenience aliases requested in v1.2-A spec
func set_ally_suggestions(votes: Dictionary, locked_action: Dictionary = {}) -> void:
	set_team_vote_pins(votes, locked_action)


func set_selected_tile(coord: Vector2i) -> void:
	set_locked_target(coord)


func set_tile_categories(categories: Dictionary) -> void:
	_tile_categories_override = categories.duplicate(true)
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


# --- 3D Coordinate & Raycast Helpers ---

static func grid_to_world(coord: Vector2i) -> Vector3:
	return Vector3((float(coord.x) - 3.5) * TILE_SIZE, 0.0, (4.5 - float(coord.y)) * TILE_SIZE)


static func world_to_grid(world_pos: Vector3) -> Vector2i:
	var gx: int = int(floorf(world_pos.x / TILE_SIZE + 4.0))
	var gy: int = int(floorf(5.0 - world_pos.z / TILE_SIZE))
	var coord := Vector2i(gx, gy)
	return coord if GameTypes.is_valid_coord(coord) else Vector2i(-1, -1)


func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	if _camera == null:
		return Vector2i(-1, -1)
	var ray_origin: Vector3 = _camera.project_ray_origin(screen_pos)
	var ray_dir: Vector3 = _camera.project_ray_normal(screen_pos)
	var board_plane := Plane(Vector3.UP, 0.0)
	var hit: Variant = board_plane.intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return Vector2i(-1, -1)
	return world_to_grid(hit as Vector3)


func grid_to_screen(coord: Vector2i) -> Vector2:
	if _camera == null:
		return Vector2.ZERO
	return _camera.unproject_position(grid_to_world(coord))


# --- Input Handling ---

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and _board != null:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var hover_coord: Vector2i = screen_to_grid(mm.position)
		if hover_coord != _hovered_coord:
			_hovered_coord = hover_coord
			var h_cat: String = _get_tile_category(hover_coord)
			tile_category_hovered.emit(hover_coord, h_cat)
			if _overlay_2d != null:
				_overlay_2d.queue_redraw()

	if not _interactive or _board == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var coord: Vector2i = screen_to_grid(mb.position)
			if not GameTypes.is_valid_coord(coord):
				return
			_handle_tile_click(coord)
			accept_event()


func _handle_tile_click(coord: Vector2i) -> void:
	tile_clicked.emit(coord)
	if _selectable_team != GameTypes.Team.NONE:
		var clicked_ally: BoardState.PieceState = _board.get_piece_at(coord)
		if clicked_ally != null and clicked_ally.team == _selectable_team:
			_selected_piece_id = clicked_ally.piece_id
			_show_valid_moves = true
			ally_piece_selected.emit(_selected_piece_id)
			var sfx_ally: Node = get_node_or_null("/root/SfxManager")
			if sfx_ally != null and sfx_ally.has_method("play_tile_select"):
				sfx_ally.call("play_tile_select")
			_rebuild_markers()
			return
		if _show_valid_moves and coord in _valid_moves:
			team_vote_selected.emit(_selected_piece_id, coord)
			return

	var human_piece: BoardState.PieceState = _board.get_piece(_human_piece_id)
	if human_piece != null and coord == human_piece.coord:
		_show_valid_moves = not _show_valid_moves
		piece_clicked.emit(_human_piece_id)
		var sfx: Node = get_node_or_null("/root/SfxManager")
		if sfx != null and sfx.has_method("play_tile_select"):
			sfx.call("play_tile_select")
		_rebuild_markers()
		return

	if _show_valid_moves and coord in _valid_moves:
		move_selected.emit(_human_piece_id, coord)
		return

	var clicked_piece: BoardState.PieceState = _board.get_piece_at(coord)
	if clicked_piece != null and clicked_piece.piece_id != _human_piece_id:
		trigger_local_piece_attention()
		invalid_piece_tapped.emit(clicked_piece.piece_id, coord)
		return

	var clicked_tile: BoardTile = _board.get_tile(coord)
	if clicked_tile != null and clicked_tile.is_king_base():
		var king_id: String = "king_alpha" if clicked_tile.owner_team == GameTypes.Team.ALPHA else "king_bravo"
		trigger_local_piece_attention()
		invalid_piece_tapped.emit(king_id, coord)


# --- 3D Scene Construction ---

func _build_3d_scene() -> void:
	_viewport_container = SubViewportContainer.new()
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_full_rect(_viewport_container)
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	if DisplayServer.get_name() != "headless":
		_viewport.msaa_3d = Viewport.MSAA_4X
	_viewport.size = Vector2i(800, 960)
	_viewport_container.add_child(_viewport)

	_world_root = Node3D.new()
	_viewport.add_child(_world_root)

	# WorldEnvironment (WebGL Compatibility safe)
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.10, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.80, 0.90, 1.0)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	world_env.environment = env
	_world_root.add_child(world_env)

	# 3-Point Studio Lighting
	var key_light := DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.96, 0.90, 1.0)
	key_light.light_energy = 1.35
	key_light.rotation_degrees = Vector3(-56.0, 28.0, 0.0)
	if DisplayServer.get_name() != "headless":
		key_light.shadow_enabled = true
	_world_root.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.light_color = Color(0.62, 0.78, 1.0, 1.0)
	rim_light.light_energy = 0.55
	rim_light.rotation_degrees = Vector3(-35.0, -145.0, 0.0)
	_world_root.add_child(rim_light)

	var fill_omni := OmniLight3D.new()
	fill_omni.position = Vector3(0.0, 8.0, 0.0)
	fill_omni.light_color = Color(0.95, 0.92, 0.88, 1.0)
	fill_omni.light_energy = 0.65
	fill_omni.omni_range = 24.0
	_world_root.add_child(fill_omni)

	# Camera3D
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.near = 0.1
	_camera.far = 100.0
	_world_root.add_child(_camera)

	_board_root = Node3D.new()
	_world_root.add_child(_board_root)

	_pieces_root = Node3D.new()
	_world_root.add_child(_pieces_root)

	_markers_root = Node3D.new()
	_world_root.add_child(_markers_root)

	_init_shared_marker_assets()
	_build_board_geometry()

	# Crisp 2D Projected Overlay for badges, HP bars & category tags
	_overlay_2d = Control.new()
	_overlay_2d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_full_rect(_overlay_2d)
	_overlay_2d.draw.connect(_draw_2d_overlay)
	add_child(_overlay_2d)

	_update_camera_transform()


func _init_shared_marker_assets() -> void:
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.34
	_ring_mesh.outer_radius = 0.43
	_ring_mesh.rings = 24
	_ring_mesh.ring_segments = 10

	_disk_mesh = CylinderMesh.new()
	_disk_mesh.top_radius = 0.38
	_disk_mesh.bottom_radius = 0.38
	_disk_mesh.height = 0.025
	_disk_mesh.radial_segments = 24

	_dome_mesh = SphereMesh.new()
	_dome_mesh.radius = 0.46
	_dome_mesh.height = 0.92
	_dome_mesh.radial_segments = 20
	_dome_mesh.rings = 10

	_mat_valid = StandardMaterial3D.new()
	_mat_valid.albedo_color = Color(0.18, 0.92, 0.44, 0.72)
	_mat_valid.emission_enabled = true
	_mat_valid.emission = Color(0.12, 0.80, 0.36, 1.0)
	_mat_valid.emission_energy_multiplier = 0.65
	_mat_valid.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_mat_suggest = StandardMaterial3D.new()
	_mat_suggest.albedo_color = Color(0.32, 0.78, 1.0, 0.68)
	_mat_suggest.emission_enabled = true
	_mat_suggest.emission = Color(0.28, 0.72, 1.0, 1.0)
	_mat_suggest.emission_energy_multiplier = 0.55
	_mat_suggest.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	_mat_locked = StandardMaterial3D.new()
	_mat_locked.albedo_color = Color(0.15, 0.94, 0.98, 0.92)
	_mat_locked.emission_enabled = true
	_mat_locked.emission = Color(0.15, 0.90, 0.95, 1.0)
	_mat_locked.emission_energy_multiplier = 0.9

	_mat_shield = StandardMaterial3D.new()
	_mat_shield.albedo_color = Color(0.26, 0.88, 1.0, 0.28)
	_mat_shield.emission_enabled = true
	_mat_shield.emission = Color(0.22, 0.82, 1.0, 1.0)
	_mat_shield.emission_energy_multiplier = 0.55
	_mat_shield.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_shield.cull_mode = BaseMaterial3D.CULL_DISABLED

	_mat_you_ring = StandardMaterial3D.new()
	_mat_you_ring.albedo_color = Color(1.0, 0.86, 0.24, 0.95)
	_mat_you_ring.emission_enabled = true
	_mat_you_ring.emission = Color(1.0, 0.82, 0.18, 1.0)
	_mat_you_ring.emission_energy_multiplier = 0.85

	_mat_streak_ring = StandardMaterial3D.new()
	_mat_streak_ring.albedo_color = Color(1.0, 0.60, 0.12, 0.95)
	_mat_streak_ring.emission_enabled = true
	_mat_streak_ring.emission = Color(1.0, 0.55, 0.10, 1.0)
	_mat_streak_ring.emission_energy_multiplier = 0.95

	_mat_king_alpha_frame = StandardMaterial3D.new()
	_mat_king_alpha_frame.albedo_color = Color(0.22, 0.60, 1.0, 1.0)
	_mat_king_alpha_frame.emission_enabled = true
	_mat_king_alpha_frame.emission = Color(0.18, 0.52, 0.95, 1.0)
	_mat_king_alpha_frame.emission_energy_multiplier = 0.55

	_mat_king_bravo_frame = StandardMaterial3D.new()
	_mat_king_bravo_frame.albedo_color = Color(0.95, 0.24, 0.26, 1.0)
	_mat_king_bravo_frame.emission_enabled = true
	_mat_king_bravo_frame.emission = Color(0.85, 0.18, 0.20, 1.0)
	_mat_king_bravo_frame.emission_energy_multiplier = 0.55


func _build_board_geometry() -> void:
	# Luxury dark walnut/anthracite outer frame
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(float(GameTypes.BOARD_WIDTH) * TILE_SIZE + 0.70, 0.20, float(GameTypes.BOARD_HEIGHT) * TILE_SIZE + 0.70)
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.10, 0.09, 0.11, 1.0)
	frame_mat.metallic = 0.25
	frame_mat.roughness = 0.42
	var frame_inst := MeshInstance3D.new()
	frame_inst.mesh = frame_mesh
	frame_inst.material_override = frame_mat
	frame_inst.position = Vector3(0.0, -0.14, 0.0)
	_board_root.add_child(frame_inst)

	# Thin gold trim inlay around board perimeter
	var trim_mesh := BoxMesh.new()
	trim_mesh.size = Vector3(float(GameTypes.BOARD_WIDTH) * TILE_SIZE + 0.22, 0.04, float(GameTypes.BOARD_HEIGHT) * TILE_SIZE + 0.22)
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.88, 0.72, 0.28, 1.0)
	trim_mat.metallic = 0.85
	trim_mat.roughness = 0.22
	var trim_inst := MeshInstance3D.new()
	trim_inst.mesh = trim_mesh
	trim_inst.material_override = trim_mat
	trim_inst.position = Vector3(0.0, -0.05, 0.0)
	_board_root.add_child(trim_inst)

	# 8x10 Beveled Marble & Obsidian Tiles
	var tile_box := BoxMesh.new()
	tile_box.size = Vector3(TILE_SIZE * 0.96, TILE_HEIGHT, TILE_SIZE * 0.96)

	var star_inlay_mesh := CylinderMesh.new()
	star_inlay_mesh.top_radius = 0.34
	star_inlay_mesh.bottom_radius = 0.36
	star_inlay_mesh.height = 0.025
	star_inlay_mesh.radial_segments = 5
	var star_inlay_mat := StandardMaterial3D.new()
	star_inlay_mat.albedo_color = Color(0.95, 0.78, 0.24, 1.0)
	star_inlay_mat.metallic = 0.82
	star_inlay_mat.roughness = 0.18

	var black_corner_mesh := BoxMesh.new()
	black_corner_mesh.size = Vector3(0.14, 0.015, 0.14)
	var black_corner_mat := StandardMaterial3D.new()
	black_corner_mat.albedo_color = Color(0.76, 0.56, 0.26, 0.85)
	black_corner_mat.metallic = 0.65
	black_corner_mat.roughness = 0.30

	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var wpos: Vector3 = grid_to_world(coord)
			var is_white: bool = (GameTypes.get_base_color_type(coord) == GameTypes.TileType.WHITE)

			var mat := StandardMaterial3D.new()
			mat.albedo_color = Color(0.86, 0.84, 0.78, 1.0) if is_white else Color(0.14, 0.16, 0.20, 1.0)
			mat.metallic = 0.08 if is_white else 0.18
			mat.roughness = 0.24 if is_white else 0.28

			var tile_inst := MeshInstance3D.new()
			tile_inst.mesh = tile_box
			tile_inst.material_override = mat
			tile_inst.position = Vector3(wpos.x, -TILE_HEIGHT * 0.5, wpos.z)
			_board_root.add_child(tile_inst)
			_tile_meshes[coord] = tile_inst
			_tile_base_mats[coord] = mat

			if coord in GameTypes.POWER_STAR_COORDS:
				var star_inst := MeshInstance3D.new()
				star_inst.mesh = star_inlay_mesh
				star_inst.material_override = star_inlay_mat
				star_inst.position = Vector3(wpos.x, 0.012, wpos.z)
				_board_root.add_child(star_inst)
			elif not is_white:
				var corner_inst := MeshInstance3D.new()
				corner_inst.mesh = black_corner_mesh
				corner_inst.material_override = black_corner_mat
				corner_inst.position = Vector3(wpos.x + 0.36, 0.008, wpos.z - 0.36)
				_board_root.add_child(corner_inst)


func _update_camera_transform() -> void:
	if _camera == null:
		return
	var vp_w: float = maxf(64.0, float(_viewport.size.x) if _viewport != null else size.x)
	var vp_h: float = maxf(64.0, float(_viewport.size.y) if _viewport != null else size.y)
	var aspect: float = vp_w / vp_h
	# Ensure full 8-column width + 10-row height + piece crowns fit on narrow portrait (360x640)
	var base_dist: float = 15.2
	if aspect < 0.85:
		base_dist = clampf(15.2 * (0.85 / maxf(0.45, aspect)), 15.2, 23.5)

	var pitch_rad: float = deg_to_rad(56.0)
	var z_sign: float = -1.0 if _flipped_perspective else 1.0
	var cam_pos := Vector3(
		0.0,
		sin(pitch_rad) * base_dist,
		cos(pitch_rad) * base_dist * z_sign
	)
	if _king_hit_remaining > 0.0:
		var ratio: float = clampf(_king_hit_remaining / maxf(0.01, _king_hit_duration), 0.0, 1.0)
		var elapsed: float = _king_hit_duration - _king_hit_remaining
		cam_pos.x += sin(elapsed * TAU * 4.0) * 0.14 * ratio

	_camera.position = cam_pos
	_camera.look_at(Vector3.ZERO, Vector3.UP)
	_camera.force_update_transform()


func _sync_3d_board_and_pieces() -> void:
	if _board == null:
		return

	# 1) Update tile ownership tints
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = _board.get_tile(coord)
			var mat: StandardMaterial3D = _tile_base_mats.get(coord, null) as StandardMaterial3D
			if tile == null or mat == null:
				continue
			var is_white: bool = (tile.base_color_type == GameTypes.TileType.WHITE)
			var base_col: Color = Color(0.86, 0.84, 0.78, 1.0) if is_white else Color(0.14, 0.16, 0.20, 1.0)
			if tile.owner_team == GameTypes.Team.ALPHA:
				base_col = base_col.lerp(Color(0.20, 0.50, 0.94, 1.0), 0.42)
			elif tile.owner_team == GameTypes.Team.BRAVO:
				base_col = base_col.lerp(Color(0.88, 0.22, 0.24, 1.0), 0.42)
			mat.albedo_color = base_col

	# 2) Rebuild Kings & 3D Staunton Pieces
	for child: Node in _pieces_root.get_children():
		child.queue_free()
	_piece_nodes.clear()
	_king_nodes.clear()

	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var king_tile: BoardTile = _board.get_king_tile(team)
		if king_tile != null:
			var k_node := Node3D.new()
			k_node.position = grid_to_world(king_tile.coord)
			var k_mesh := MeshInstance3D.new()
			k_mesh.mesh = ChessMeshFactory.get_piece_mesh(ChessMeshFactory.PieceKind.KING)
			k_mesh.material_override = ChessMeshFactory.create_team_material(team, true)
			k_mesh.scale = Vector3.ONE * 0.95
			k_node.add_child(k_mesh)

			var frame_ring := MeshInstance3D.new()
			frame_ring.mesh = _ring_mesh
			frame_ring.material_override = _mat_king_alpha_frame if team == GameTypes.Team.ALPHA else _mat_king_bravo_frame
			frame_ring.position = Vector3(0.0, 0.02, 0.0)
			k_node.add_child(frame_ring)

			_pieces_root.add_child(k_node)
			_king_nodes[team] = k_node

		for piece: BoardState.PieceState in _board.get_team_pieces(team):
			var p_node := Node3D.new()
			p_node.position = grid_to_world(piece.coord)
			var p_mesh := MeshInstance3D.new()
			p_mesh.mesh = ChessMeshFactory.get_piece_mesh(ChessMeshFactory.role_to_kind(piece.role))
			p_mesh.material_override = ChessMeshFactory.create_team_material(piece.team, false)
			p_mesh.scale = Vector3.ONE * 0.90
			if piece.team == GameTypes.Team.ALPHA:
				p_mesh.rotation_degrees.y = 0.0
			else:
				p_mesh.rotation_degrees.y = 180.0
			p_node.add_child(p_mesh)
			_pieces_root.add_child(p_node)
			_piece_nodes[piece.piece_id] = p_node

	_rebuild_markers()


func _rebuild_markers() -> void:
	if _markers_root == null:
		return
	for child: Node in _markers_root.get_children():
		child.queue_free()

	if _board == null:
		if _overlay_2d != null:
			_overlay_2d.queue_redraw()
		return

	# Valid move highlights
	if _interactive and _show_valid_moves:
		var m_mat: StandardMaterial3D = _mat_suggest if is_suggesting_for_ally() else _mat_valid
		for mv: Vector2i in _valid_moves:
			var wpos: Vector3 = grid_to_world(mv)
			var disk := MeshInstance3D.new()
			disk.mesh = _disk_mesh
			disk.material_override = m_mat
			disk.position = Vector3(wpos.x, 0.02, wpos.z)
			_markers_root.add_child(disk)

	# Locked target highlight
	if GameTypes.is_valid_coord(_locked_target):
		var lpos: Vector3 = grid_to_world(_locked_target)
		var l_ring := MeshInstance3D.new()
		l_ring.mesh = _ring_mesh
		l_ring.material_override = _mat_locked
		l_ring.position = Vector3(lpos.x, 0.03, lpos.z)
		_markers_root.add_child(l_ring)

	# S1 Shielded tiles
	for tile: BoardTile in _board.get_all_tiles():
		if tile.is_shielded():
			var spos: Vector3 = grid_to_world(tile.coord)
			var dome := MeshInstance3D.new()
			dome.mesh = _dome_mesh
			dome.material_override = _mat_shield
			dome.position = Vector3(spos.x, 0.18, spos.z)
			dome.scale = Vector3(1.0, 0.72, 1.0)
			_markers_root.add_child(dome)

	# Local player ring & x3+ streak aura
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in _board.get_team_pieces(team):
			var ppos: Vector3 = grid_to_world(piece.coord)
			if piece.piece_id == _human_piece_id:
				var you_ring := MeshInstance3D.new()
				you_ring.mesh = _ring_mesh
				you_ring.material_override = _mat_you_ring
				you_ring.position = Vector3(ppos.x, 0.035, ppos.z)
				_markers_root.add_child(you_ring)
			if has_hot_streak(piece.piece_id):
				var st_ring := MeshInstance3D.new()
				st_ring.mesh = _ring_mesh
				st_ring.material_override = _mat_streak_ring
				st_ring.scale = Vector3(1.18, 1.0, 1.18)
				st_ring.position = Vector3(ppos.x, 0.025, ppos.z)
				_markers_root.add_child(st_ring)

	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func _get_tile_category(coord: Vector2i) -> String:
	if not GameTypes.is_valid_coord(coord):
		return ""
	var key: String = "%d,%d" % [coord.x, coord.y]
	if _tile_categories_override.has(key):
		return str(_tile_categories_override[key])
	if _board != null:
		var tile: BoardTile = _board.get_tile(coord)
		if tile != null:
			return tile.category
	return ""


func _draw_2d_overlay() -> void:
	if _board == null or _camera == null or _overlay_2d == null:
		return
	var font: Font = ThemeDB.fallback_font

	# 1) White-tile category short tags
	for y: int in range(1, 9):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = _board.get_tile(coord)
			if tile == null or tile.is_king_base() or tile.is_power_star():
				continue
			if tile.base_color_type != GameTypes.TileType.WHITE:
				continue
			var cat: String = _get_tile_category(coord)
			var code: String = BoardView2D.get_category_short_code(cat)
			if code.is_empty():
				continue
			var sp: Vector2 = _camera.unproject_position(grid_to_world(coord) + Vector3(0.28, 0.02, 0.28))
			var pill := Rect2(sp.x - 16.0, sp.y - 8.0, 32.0, 15.0)
			_overlay_2d.draw_rect(pill, Color(0.08, 0.10, 0.15, 0.65), true)
			_overlay_2d.draw_string(font, Vector2(pill.position.x, pill.position.y + 11.5), code, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 10, Color(0.92, 0.95, 1.0, 0.85))

	# 2) King HP badges (4/4)
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var k_tile: BoardTile = _board.get_king_tile(team)
		if k_tile == null:
			continue
		var sp_k: Vector2 = _camera.unproject_position(grid_to_world(k_tile.coord) + Vector3(0.0, 1.35, 0.0))
		var hp_rect := Rect2(sp_k.x - 24.0, sp_k.y - 12.0, 48.0, 20.0)
		_overlay_2d.draw_rect(hp_rect, Color(0.06, 0.08, 0.12, 0.90), true)
		var border_col: Color = Color(0.35, 0.72, 1.0, 0.95) if team == GameTypes.Team.ALPHA else Color(1.0, 0.40, 0.40, 0.95)
		_overlay_2d.draw_rect(hp_rect, border_col, false, 1.5)
		_overlay_2d.draw_string(font, Vector2(hp_rect.position.x, hp_rect.position.y + 14.5), "%d/%d" % [k_tile.king_hp, GameTypes.KING_INITIAL_HP], HORIZONTAL_ALIGNMENT_CENTER, hp_rect.size.x, 13, Color.WHITE)

	# 3) S1 Shields & Fortification (+1) badges
	for tile: BoardTile in _board.get_all_tiles():
		if tile.is_shielded():
			var sp_s: Vector2 = _camera.unproject_position(grid_to_world(tile.coord) + Vector3(-0.25, 0.45, 0.25))
			var s_rect := Rect2(sp_s.x - 16.0, sp_s.y - 9.0, 32.0, 18.0)
			_overlay_2d.draw_rect(s_rect, Color(0.05, 0.14, 0.22, 0.92), true)
			_overlay_2d.draw_rect(s_rect, Color(0.32, 0.92, 1.0, 0.98), false, 1.5)
			_overlay_2d.draw_string(font, Vector2(s_rect.position.x, s_rect.position.y + 13.5), "S%d" % tile.shield_turns, HORIZONTAL_ALIGNMENT_CENTER, s_rect.size.x, 12, Color(0.86, 0.98, 1.0, 1.0))
		if tile.fortification_hp > 0:
			var sp_f: Vector2 = _camera.unproject_position(grid_to_world(tile.coord) + Vector3(0.26, 0.22, -0.26))
			var f_rect := Rect2(sp_f.x - 13.0, sp_f.y - 9.0, 26.0, 18.0)
			_overlay_2d.draw_rect(f_rect, Color(0.16, 0.56, 0.85, 0.94), true)
			_overlay_2d.draw_string(font, Vector2(f_rect.position.x, f_rect.position.y + 13.5), "+%d" % tile.fortification_hp, HORIZONTAL_ALIGNMENT_CENTER, f_rect.size.x, 12, Color.WHITE)

	# 4) Piece SEN & x3+ Streak badges
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in _board.get_team_pieces(team):
			if piece.piece_id == _human_piece_id:
				var sp_y: Vector2 = _camera.unproject_position(grid_to_world(piece.coord) + Vector3(0.0, 0.08, 0.38))
				var y_rect := Rect2(sp_y.x - 18.0, sp_y.y - 8.0, 36.0, 16.0)
				_overlay_2d.draw_rect(y_rect, Color(0.08, 0.10, 0.15, 0.92), true)
				_overlay_2d.draw_rect(y_rect, Color(1.0, 0.84, 0.22, 1.0), false, 1.4)
				_overlay_2d.draw_string(font, Vector2(y_rect.position.x, y_rect.position.y + 12.0), TranslationServer.translate("LOBBY_BADGE_YOU"), HORIZONTAL_ALIGNMENT_CENTER, y_rect.size.x, 11, Color(1.0, 0.86, 0.28, 1.0))
			if has_hot_streak(piece.piece_id):
				var sp_st: Vector2 = _camera.unproject_position(grid_to_world(piece.coord) + Vector3(0.0, 1.15, 0.0))
				var st_rect := Rect2(sp_st.x - 16.0, sp_st.y - 9.0, 32.0, 18.0)
				_overlay_2d.draw_rect(st_rect, Color(0.24, 0.14, 0.04, 0.94), true)
				_overlay_2d.draw_rect(st_rect, Color(1.0, 0.80, 0.22, 0.98), false, 1.4)
				_overlay_2d.draw_string(font, Vector2(st_rect.position.x, st_rect.position.y + 13.0), "x%d" % get_player_streak(piece.piece_id), HORIZONTAL_ALIGNMENT_CENTER, st_rect.size.x, 12, Color(1.0, 0.92, 0.48, 1.0))

	# 5) Act 2 Vote Pins
	for pin: Dictionary in _team_vote_pins:
		var t_coord: Vector2i = pin.get("target_coord", Vector2i(-1, -1))
		if not GameTypes.is_valid_coord(t_coord):
			continue
		var sp_p: Vector2 = _camera.unproject_position(grid_to_world(t_coord) + Vector3(0.0, 0.35, 0.0))
		var p_rect := Rect2(sp_p.x - 18.0, sp_p.y - 10.0, 36.0, 18.0)
		var is_locked: bool = bool(pin.get("is_locked", false))
		var col: Color = Color(0.20, 0.94, 0.54, 0.95) if is_locked else Color(0.45, 0.82, 1.0, 0.90)
		_overlay_2d.draw_rect(p_rect, Color(0.06, 0.08, 0.12, 0.92), true)
		_overlay_2d.draw_rect(p_rect, col, false, 1.5)
		_overlay_2d.draw_string(font, Vector2(p_rect.position.x, p_rect.position.y + 13.0), "%d/3" % int(pin.get("count", 1)), HORIZONTAL_ALIGNMENT_CENTER, p_rect.size.x, 12, col)

	# 6) Hover tile category pill
	if GameTypes.is_valid_coord(_hovered_coord):
		var h_tile: BoardTile = _board.get_tile(_hovered_coord)
		var h_cat: String = _get_tile_category(_hovered_coord)
		if h_tile != null and not h_tile.is_king_base() and not h_cat.is_empty():
			var files := "abcdefgh"
			var coord_str: String = "%s%d" % [files.substr(_hovered_coord.x, 1), _hovered_coord.y + 1]
			var cat_name: String = TranslationServer.translate("CAT_%s" % h_cat.to_upper())
			var txt: String = "%s • %s" % [coord_str, cat_name]
			var pill_w: float = minf(size.x * 0.72, maxf(160.0, float(txt.length()) * 9.0 + 24.0))
			var pill_rect := Rect2((size.x - pill_w) * 0.5, 8.0, pill_w, 26.0)
			_overlay_2d.draw_rect(pill_rect, Color(0.08, 0.11, 0.16, 0.92), true)
			_overlay_2d.draw_rect(pill_rect, Color(0.45, 0.76, 1.0, 0.90), false, 1.5)
			_overlay_2d.draw_string(font, Vector2(pill_rect.position.x, pill_rect.position.y + 18.5), txt, HORIZONTAL_ALIGNMENT_CENTER, pill_rect.size.x, 15, Color(0.95, 0.97, 1.0, 1.0))


func _on_locale_changed(_new_locale: String) -> void:
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func _apply_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0
	ctrl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ctrl.grow_vertical = Control.GROW_DIRECTION_BOTH
