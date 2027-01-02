class_name BoardView3D
extends Control

signal move_selected(piece_id: String, target_coord: Vector2i)
signal chess_move_selected(from_coord: Vector2i, to_coord: Vector2i)
signal piece_selection_changed(selected: bool)
signal team_vote_selected(target_piece_id: String, target_coord: Vector2i)
signal ally_piece_selected(piece_id: String)
signal piece_clicked(piece_id: String)
signal invalid_piece_tapped(clicked_piece_id: String, coord: Vector2i)
signal tile_category_hovered(coord: Vector2i, category: String)
signal king_clicked(team: int)
signal king_escape_selected(target_coord: Vector2i)

const TILE_SIZE: float = 1.0
const PIECE_BASE_Y: float = 0.0
const CONTACT_SHADOW_Y: float = 0.004
const CAMERA_FOV_DEG: float = 35.0
const DEFAULT_CAMERA_PITCH_DEG: float = 40.5
const MIN_ORBIT_PITCH_DEG: float = 34.0
const MAX_ORBIT_PITCH_DEG: float = 62.0
const MAX_ORBIT_YAW_DEG: float = 22.0
const MOVE_ANIM_DURATION: float = 0.28
const KNIGHT_JUMP_HEIGHT: float = 1.25
const DRAG_THRESHOLD_PX: float = 8.0
const DRAG_LIFT_HEIGHT: float = 0.40
const KING_HIT_SHAKE_DURATION: float = 0.25
const PROMOTION_PILLAR_DURATION: float = 0.60
const SHIELD_BREAK_DURATION: float = 0.45
const SELECTED_HOVER_LIFT: float = 0.04
const ENV_EXPOSURE_DEFAULT: float = 0.86
const ENV_TONEMAP_WHITE: float = 1.60
const AMBIENT_ENERGY_WEB: float = 0.42
const AMBIENT_ENERGY_HDRI: float = 0.45
const KEY_LIGHT_ENERGY: float = 0.92
const RIM_LIGHT_ENERGY: float = 0.44
const FILL_LIGHT_ENERGY: float = 0.24

const HDRI_PATH: String = "res://assets/3d/env/studio_small_09_1k.hdr"
const ARENA_GLB_PATH: String = "res://assets/3d/themes/royal_gold_board.glb"
const ARENA_GLB_SCENE: PackedScene = preload("res://assets/3d/themes/royal_gold_board.glb")
const ARENA_METRICS_PATH: String = "res://assets/3d/arena/arena_metrics.json"
const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")

var _current_theme_id: String = ThemeManagerScript.DEFAULT_THEME

var _board: BoardState = null
var _human_piece_id: String = "alpha_0"
var _controlled_team: int = GameTypes.Team.ALPHA
var _selected_from_coord: Vector2i = Vector2i(-1, -1)
var _capture_move_coords: Dictionary = {}
var _selected_origin_marker: Node3D = null
var _flipped_perspective: bool = false
var _manual_flip_override: bool = false
var _show_coordinates: bool = true
var _camera_transition_tween: Tween = null
var _tournament_table_node: Node3D = null
var _active_stage_piece_id: String = ""
var _selectable_team: int = GameTypes.Team.NONE
var _selected_piece_id: String = ""
var _valid_moves: Array[Vector2i] = []
var _show_valid_moves: bool = true
var _king_escape_moves: Array[Vector2i] = []
var _king_escape_mode: bool = false
var _locked_target: Vector2i = Vector2i(-1, -1)
var _interactive: bool = true
var _hovered_coord: Vector2i = Vector2i(-1, -1)
var _player_streaks: Dictionary = {}
var _team_vote_pins: Dictionary = {}
var _resolution_highlights: Array[Dictionary] = []
var _match_act: int = 1
var _menu_backdrop_mode: bool = false

var _orbit_yaw_deg: float = 0.0
var _orbit_pitch_deg: float = DEFAULT_CAMERA_PITCH_DEG
var _is_orbit_dragging: bool = false
var _last_orbit_mouse: Vector2 = Vector2.ZERO
var _drag_candidate_piece_id: String = ""
var _drag_start_mouse: Vector2 = Vector2.ZERO
var _drag_origin_coord: Vector2i = Vector2i(-1, -1)
var _is_piece_dragging: bool = false
var _drag_piece_id: String = ""
var _drag_hover_coord: Vector2i = Vector2i(-1, -1)

var _viewport_container: SubViewportContainer = null
var _viewport: SubViewport = null
var _world_root: Node3D = null
var _camera: Camera3D = null
var _env_node: WorldEnvironment = null
var _key_light: DirectionalLight3D = null
var _rim_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _act3_spot_light: SpotLight3D = null
var _board_root: Node3D = null
var _arena_scene_node: Node3D = null
var _pieces_root: Node3D = null
var _markers_root: Node3D = null
var _fx_root: Node3D = null
var _overlay_2d: Control = null

var _arena_metrics: Dictionary = {}
var _arena_metrics_loaded: bool = false
var _arena_glb_loaded: bool = false
var _tile_size: float = TILE_SIZE
var _board_top_y: float = 0.0
var _piece_base_y: float = PIECE_BASE_Y
var _board_min_x: float = -4.0
var _board_max_x: float = 4.0
var _board_min_z: float = -4.0
var _board_max_z: float = 4.0
var _frame_outer_half_x: float = 4.625
var _frame_outer_half_z: float = 4.625
var _tile_centers: Dictionary = {}

var _piece_nodes: Dictionary = {}
var _piece_coords: Dictionary = {}
var _guard_pawn_nodes: Dictionary = {}
var _board_instance_id: int = 0
var _king_nodes: Dictionary = {}
var _king_visual_coords: Dictionary = {}
var _valid_move_nodes: Dictionary = {}
var _king_escape_nodes: Dictionary = {}
var _king_shield_nodes: Dictionary = {}
var _locked_marker: Node3D = null
var _hover_marker: Node3D = null
var _hover_frame_mat: StandardMaterial3D = null
var _hover_target_pos: Vector3 = Vector3.ZERO
var _shield_nodes: Dictionary = {}
var _streak_nodes: Dictionary = {}
var _active_move_tweens: Array[Tween] = []
var _piece_tweens: Dictionary = {}
var _active_shield_breaks: int = 0
var _camera_base_pos: Vector3 = Vector3.ZERO
var _camera_shake_offset: Vector3 = Vector3.ZERO
var _camera_shake_tween: Tween = null
var _act_camera_zoom: float = 0.0
var _act_zoom_tween: Tween = null
var _menu_breath_zoom: float = 0.0
var _hover_card_alpha: float = 0.0
var _last_hover_card_text: String = ""
var _pulse_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null:
		if theme_mgr.has_method("get_theme"):
			_current_theme_id = str(theme_mgr.call("get_theme"))
		if theme_mgr.has_signal("theme_changed") and not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_manager_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_manager_changed"))
	_build_3d_scene()
	resized.connect(_on_resized)
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	_update_camera_transform()


func _on_theme_manager_changed(new_theme_id: String) -> void:
	set_board_theme(new_theme_id)


func get_board_theme() -> String:
	return _current_theme_id


func set_board_theme(theme_id: String) -> void:
	var target: String = theme_id.strip_edges().to_lower()
	if not (target in ThemeManagerScript.SUPPORTED_THEMES):
		target = ThemeManagerScript.DEFAULT_THEME
	_current_theme_id = target
	if _board_root != null:
		_load_arena_theme_scene(target)
	_apply_theme_lighting(target, false)
	_refresh_all_piece_theme_materials()
	ensure_center_gold_ticks()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func _on_locale_changed(_new_locale: String) -> void:
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func set_render_active(active: bool) -> void:
	if _viewport != null:
		_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if active else SubViewport.UPDATE_DISABLED
	set_process(active)


func set_menu_backdrop_mode(enabled: bool) -> void:
	_menu_backdrop_mode = enabled
	_interactive = not enabled
	mouse_filter = Control.MOUSE_FILTER_IGNORE if enabled else Control.MOUSE_FILTER_STOP
	if _overlay_2d != null:
		_overlay_2d.visible = not enabled
	if enabled:
		if _board == null:
			var default_board := BoardState.new()
			default_board.setup_standard_fide_board()
			set_board_state(default_board, "alpha_0")
		_orbit_yaw_deg = 22.0
		_orbit_pitch_deg = 32.0
		_update_camera_transform()
	else:
		_orbit_yaw_deg = 0.0
		_orbit_pitch_deg = DEFAULT_CAMERA_PITCH_DEG
		_update_camera_transform()


func transition_to_match_camera(duration: float = 0.65) -> void:
	if _camera_transition_tween != null and _camera_transition_tween.is_valid():
		_camera_transition_tween.kill()
	_menu_backdrop_mode = false
	_interactive = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _overlay_2d != null:
		_overlay_2d.visible = true
	if not is_inside_tree() or duration <= 0.0:
		_orbit_yaw_deg = 0.0
		_orbit_pitch_deg = DEFAULT_CAMERA_PITCH_DEG
		_menu_breath_zoom = 0.0
		_update_camera_transform()
		return
	_camera_transition_tween = create_tween()
	_camera_transition_tween.set_parallel(true)
	_camera_transition_tween.set_trans(Tween.TRANS_CUBIC)
	_camera_transition_tween.set_ease(Tween.EASE_OUT)
	_camera_transition_tween.tween_method(func(v: float) -> void:
		_orbit_yaw_deg = v
		_update_camera_transform()
	, _orbit_yaw_deg, 0.0, duration)
	_camera_transition_tween.tween_method(func(v: float) -> void:
		_orbit_pitch_deg = v
		_update_camera_transform()
	, _orbit_pitch_deg, DEFAULT_CAMERA_PITCH_DEG, duration)
	_camera_transition_tween.tween_method(func(v: float) -> void:
		_menu_breath_zoom = v
		_update_camera_transform()
	, _menu_breath_zoom, 0.0, duration)


func _process(delta: float) -> void:
	_pulse_time += delta
	if _menu_backdrop_mode:
		_orbit_yaw_deg = 22.0 + 14.0 * sin(_pulse_time * 0.14)
		_orbit_pitch_deg = 32.0 + 2.5 * sin(_pulse_time * 0.11)
		_menu_breath_zoom = 0.30 * sin(_pulse_time * 0.16)
		_update_camera_transform()
		return
	var target_hover_alpha: float = 1.0 if (GameTypes.is_valid_coord(_hovered_coord) and _interactive) else 0.0
	_hover_card_alpha = lerpf(_hover_card_alpha, target_hover_alpha, clampf(delta * 10.0, 0.0, 1.0))
	if not _valid_move_nodes.is_empty():
		var pulse_alpha: float = 0.72 + 0.24 * sin(_pulse_time * 4.5)
		for coord in _valid_move_nodes.keys():
			var marker: Node3D = _valid_move_nodes[coord]
			if is_instance_valid(marker):
				for child in marker.get_children():
					if child is MeshInstance3D:
						var mat := (child as MeshInstance3D).material_override as StandardMaterial3D
						if mat != null:
							var base_a: float = 0.34 if child.name == "Fill" else pulse_alpha
							mat.albedo_color.a = base_a
	if _hover_marker != null and is_instance_valid(_hover_marker) and _hover_marker.visible:
		var lerp_w: float = clampf(delta * 20.0, 0.0, 1.0)
		_hover_marker.position = _hover_marker.position.lerp(_hover_target_pos, lerp_w)
	for pid: String in _streak_nodes.keys():
		var aura_node: Node3D = _streak_nodes[pid]
		if is_instance_valid(aura_node):
			aura_node.rotation.y += delta * 1.6
	var moving_now: bool = has_active_move_animations()
	var can_lift: bool = _interactive and _show_valid_moves and not moving_now and not _selected_piece_id.is_empty()
	for pid: String in _piece_nodes.keys():
		var p_node: Node3D = _piece_nodes[pid]
		if not is_instance_valid(p_node):
			continue
		var ring_node := p_node.get_node_or_null("SelectionRing") as MeshInstance3D
		if ring_node != null:
			var ring_pulse: float = 1.0 + 0.08 * sin(_pulse_time * 4.5)
			ring_node.scale = Vector3(ring_pulse, 1.0, ring_pulse)
			var ring_mat := ring_node.material_override as StandardMaterial3D
			if ring_mat != null:
				ring_mat.albedo_color.a = 0.72 + 0.26 * sin(_pulse_time * 4.5)
		if _is_piece_dragging and pid == _drag_piece_id:
			continue
		var body := p_node.get_node_or_null("PieceBody") as Node3D
		if body == null:
			continue
		var target_y: float = (SELECTED_HOVER_LIFT + 0.014 * sin(_pulse_time * 4.2)) if (can_lift and pid == _selected_piece_id) else 0.0
		body.position.y = lerpf(body.position.y, target_y, clampf(delta * 14.0, 0.0, 1.0))
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return ResourceLoader.load(path) as Texture2D
	return null


func _build_3d_scene() -> void:
	_viewport_container = SubViewportContainer.new()
	_viewport_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport_container.stretch = true
	_viewport_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_viewport_container)

	_viewport = SubViewport.new()
	_viewport.transparent_bg = false
	_viewport.own_world_3d = true
	_viewport.msaa_3d = Viewport.MSAA_DISABLED if OS.has_feature("web") else Viewport.MSAA_4X
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_viewport_container.add_child(_viewport)

	_world_root = Node3D.new()
	_world_root.name = "ArenaWorld3D"
	_viewport.add_child(_world_root)

	_env_node = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#11100F")
	var hdri_tex: Texture2D = null if OS.has_feature("web") else _load_tex(HDRI_PATH)
	var sky := Sky.new()
	if hdri_tex != null:
		var sky_mat := PanoramaSkyMaterial.new()
		sky_mat.panorama = hdri_tex
		sky.sky_material = sky_mat
	else:
		# WebGL2-native studio softbox reflection dome
		var proc_sky := ProceduralSkyMaterial.new()
		proc_sky.sky_top_color = Color("#2A2622")
		proc_sky.sky_horizon_color = Color("#42382D")
		proc_sky.ground_bottom_color = Color("#141210")
		proc_sky.ground_horizon_color = Color("#24201C")
		proc_sky.sun_angle_max = 18.0
		sky.sky_material = proc_sky
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.45
	env.ambient_light_color = Color("#8D95A5")
	env.ambient_light_energy = AMBIENT_ENERGY_HDRI if hdri_tex != null else AMBIENT_ENERGY_WEB
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = ENV_EXPOSURE_DEFAULT
	env.tonemap_white = ENV_TONEMAP_WHITE
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_strength = 0.50
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.18
	_env_node.environment = env
	_world_root.add_child(_env_node)

	_key_light = DirectionalLight3D.new()
	_key_light.light_color = Color("#FFF0D6")
	_key_light.light_energy = KEY_LIGHT_ENERGY
	_key_light.light_cull_mask = 0xFFFFF
	_key_light.shadow_enabled = true
	_key_light.shadow_blur = 3.2
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	_world_root.add_child(_key_light)

	_rim_light = DirectionalLight3D.new()
	_rim_light.light_color = Color("#B8D0F0")
	_rim_light.light_energy = RIM_LIGHT_ENERGY * 1.12
	_rim_light.light_cull_mask = 0xFFFFF
	_rim_light.shadow_enabled = false
	_rim_light.rotation_degrees = Vector3(-22.0, -148.0, 0.0)
	_world_root.add_child(_rim_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.light_color = Color("#DDE7F5")
	_fill_light.light_energy = FILL_LIGHT_ENERGY
	_fill_light.light_cull_mask = 0xFFFFF
	_fill_light.shadow_enabled = false
	_fill_light.rotation_degrees = Vector3(-34.0, -42.0, 0.0)
	_world_root.add_child(_fill_light)

	_act3_spot_light = SpotLight3D.new()
	_act3_spot_light.name = "GoldenFinalSpotLight"
	_act3_spot_light.position = Vector3(0.0, 9.5, 0.0)
	_act3_spot_light.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_act3_spot_light.spot_range = 18.0
	_act3_spot_light.spot_angle = 46.0
	_act3_spot_light.light_color = Color("#FFD98A")
	_act3_spot_light.light_energy = 0.0
	_act3_spot_light.shadow_enabled = false
	_world_root.add_child(_act3_spot_light)

	_camera = Camera3D.new()
	_camera.fov = CAMERA_FOV_DEG
	_camera.near = 0.2
	_camera.far = 140.0
	_camera.cull_mask = 0xFFFFF
	_camera.current = true
	_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_world_root.add_child(_camera)

	_board_root = Node3D.new()
	_board_root.name = "BoardRoot"
	_world_root.add_child(_board_root)

	_markers_root = Node3D.new()
	_markers_root.name = "MarkersRoot"
	_board_root.add_child(_markers_root)

	_pieces_root = Node3D.new()
	_pieces_root.name = "PiecesRoot"
	_board_root.add_child(_pieces_root)

	_fx_root = Node3D.new()
	_fx_root.name = "FxRoot"
	_board_root.add_child(_fx_root)

	_load_arena_metrics()
	_build_board_geometry()
	_apply_theme_lighting(_current_theme_id, false)
	_build_hover_marker()

	_overlay_2d = Control.new()
	_overlay_2d.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_2d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_2d.draw.connect(_on_overlay_draw)
	add_child(_overlay_2d)


func _load_arena_metrics() -> void:
	_arena_metrics.clear()
	_tile_centers.clear()
	_arena_metrics_loaded = false

	if not FileAccess.file_exists(ARENA_METRICS_PATH):
		return
	var text: String = FileAccess.get_file_as_string(ARENA_METRICS_PATH)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return

	_arena_metrics = parsed as Dictionary
	_tile_size = float(_arena_metrics.get("tile_size", TILE_SIZE))
	_board_top_y = float(_arena_metrics.get("board_top_y", 0.0))
	_piece_base_y = float(_arena_metrics.get("piece_base_y", PIECE_BASE_Y))
	_board_min_x = float(_arena_metrics.get("board_min_x", -4.0))
	_board_max_x = float(_arena_metrics.get("board_max_x", 4.0))
	_board_min_z = float(_arena_metrics.get("board_min_z", -4.0))
	_board_max_z = float(_arena_metrics.get("board_max_z", 4.0))
	_frame_outer_half_x = float(_arena_metrics.get("frame_outer_half_x", 4.625))
	_frame_outer_half_z = float(_arena_metrics.get("frame_outer_half_z", 4.625))

	var centers_raw: Variant = _arena_metrics.get("tile_centers", {})
	if centers_raw is Dictionary:
		for key_str in (centers_raw as Dictionary).keys():
			var parts: PackedStringArray = str(key_str).split(",")
			if parts.size() == 2:
				var coord := Vector2i(int(parts[0]), int(parts[1]))
				var arr: Variant = (centers_raw as Dictionary)[key_str]
				if arr is Array and (arr as Array).size() >= 3:
					_tile_centers[coord] = Vector3(float(arr[0]), float(arr[1]), float(arr[2]))

	_arena_metrics_loaded = _tile_centers.size() == GameTypes.TOTAL_TILES
	if not _arena_metrics_loaded:
		_populate_fallback_tile_centers()


func _populate_fallback_tile_centers() -> void:
	_tile_centers.clear()
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var wx: float = (float(x) - float(GameTypes.BOARD_WIDTH - 1) * 0.5) * _tile_size
			var wz: float = (float(GameTypes.BOARD_HEIGHT - 1) * 0.5 - float(y)) * _tile_size
			_tile_centers[coord] = Vector3(wx, _board_top_y, wz)


func is_arena_glb_loaded() -> bool:
	return _arena_glb_loaded


func is_arena_metrics_loaded() -> bool:
	return _arena_metrics_loaded


func get_board_top_y() -> float:
	return _board_top_y


func get_arena_metrics() -> Dictionary:
	return _arena_metrics.duplicate(true)


func get_arena_mesh_count() -> int:
	if _arena_scene_node == null:
		return 0
	var count: int = 0
	var stack: Array[Node] = [_arena_scene_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.visible and mi.mesh != null and mi.mesh.get_surface_count() > 0:
				count += 1
		for c: Node in n.get_children():
			stack.append(c)
	return count


func has_arena_part(node_name: String) -> bool:
	if _arena_scene_node == null:
		return false
	var found: Node = _arena_scene_node.find_child(node_name, true, false)
	if found is MeshInstance3D:
		var mi := found as MeshInstance3D
		return mi.visible and mi.mesh != null and mi.mesh.get_surface_count() > 0
	return false


func _get_theme_board_scene(theme_id: String) -> PackedScene:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("get_board_scene"):
		var s := theme_mgr.call("get_board_scene", theme_id) as PackedScene
		if s != null:
			return s
	if ThemeManagerScript.THEME_BOARD_SCENES.has(theme_id):
		return ThemeManagerScript.THEME_BOARD_SCENES[theme_id] as PackedScene
	return ARENA_GLB_SCENE


func _load_arena_theme_scene(theme_id: String) -> void:
	_arena_glb_loaded = false
	if _arena_scene_node != null and is_instance_valid(_arena_scene_node):
		if _arena_scene_node.get_parent() == _board_root:
			_board_root.remove_child(_arena_scene_node)
		_arena_scene_node.queue_free()
		_arena_scene_node = null

	var packed: PackedScene = _get_theme_board_scene(theme_id)
	if packed == null and ResourceLoader.exists(ARENA_GLB_PATH):
		packed = ResourceLoader.load(ARENA_GLB_PATH) as PackedScene
	if packed != null:
		var inst := packed.instantiate()
		if inst is Node3D:
			_arena_scene_node = inst as Node3D
			_arena_scene_node.name = "RoyalArenaGLB"
			_arena_scene_node.visible = true
			_arena_scene_node.scale = Vector3.ONE
			_arena_scene_node.position = Vector3.ZERO
			_arena_scene_node.rotation = Vector3.ZERO
			_board_root.add_child(_arena_scene_node)
			_sanitize_arena_materials(_arena_scene_node, theme_id)
			_arena_glb_loaded = true


func _build_board_geometry() -> void:
	_load_arena_theme_scene(_current_theme_id)
	_build_tournament_table()
	_spawn_king_node("king_alpha", GameTypes.ALPHA_KING_START, GameTypes.Team.ALPHA)
	_spawn_king_node("king_bravo", GameTypes.BRAVO_KING_START, GameTypes.Team.BRAVO)
	ensure_center_gold_ticks()


func _build_tournament_table() -> void:
	if _tournament_table_node != null and is_instance_valid(_tournament_table_node):
		return
	_tournament_table_node = Node3D.new()
	_tournament_table_node.name = "TournamentTable"
	_board_root.add_child(_tournament_table_node)

	# Wide dark matte slate/walnut tabletop slab so the board rests with physical weight
	var slab := MeshInstance3D.new()
	slab.name = "TableSlateSlab"
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(44.0, 0.45, 44.0)
	slab.mesh = slab_mesh
	var slab_mat := StandardMaterial3D.new()
	slab_mat.albedo_color = Color("#12151B")
	slab_mat.roughness = 0.88
	slab_mat.metallic = 0.04
	slab_mat.metallic_specular = 0.20
	slab.material_override = slab_mat
	slab.position = Vector3(0.0, _board_top_y - 0.56, 0.0)
	slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tournament_table_node.add_child(slab)

	# Slender matte aged-brass perimeter bezel framing the chessboard
	var brass_mat := StandardMaterial3D.new()
	brass_mat.albedo_color = Color("#C5A467")
	brass_mat.metallic = 0.62
	brass_mat.roughness = 0.40
	var hw: float = maxf(_frame_outer_half_x, 4.62) + 0.08
	var hz: float = maxf(_frame_outer_half_z, 4.62) + 0.08
	var trim_t: float = 0.07
	var trim_h: float = 0.08
	var trim_y: float = _board_top_y - 0.31
	var bars: Array[Dictionary] = [
		{"size": Vector3(hw * 2.0 + trim_t, trim_h, trim_t), "pos": Vector3(0.0, trim_y, -hz)},
		{"size": Vector3(hw * 2.0 + trim_t, trim_h, trim_t), "pos": Vector3(0.0, trim_y, hz)},
		{"size": Vector3(trim_t, trim_h, hz * 2.0), "pos": Vector3(-hw, trim_y, 0.0)},
		{"size": Vector3(trim_t, trim_h, hz * 2.0), "pos": Vector3(hw, trim_y, 0.0)},
	]
	for b_info: Dictionary in bars:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = b_info["size"]
		bar.mesh = bm
		bar.material_override = brass_mat
		bar.position = b_info["pos"]
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tournament_table_node.add_child(bar)


func _sanitize_arena_materials(root_node: Node3D, theme_id: String = ThemeManagerScript.DEFAULT_THEME) -> void:
	if root_node == null:
		return
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			# v3.0.1: Hide legacy 3-star yellow inlays on d4 and e5; center 4 squares use antique gold corner ticks.
			mi.visible = not mi.name.contains("3Star")
			mi.layers = 1
			if mi.mesh != null:
				var surface_count: int = mi.mesh.get_surface_count()
				for i: int in range(surface_count):
					var src_mat: Material = mi.get_active_material(i)
					if src_mat == null:
						src_mat = mi.mesh.surface_get_material(i)
					if src_mat != null:
						var dup_mat: Material = src_mat.duplicate()
						if dup_mat is BaseMaterial3D:
							var bmat := dup_mat as BaseMaterial3D
							bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
							bmat.clearcoat_enabled = false
							bmat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
							bmat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
							var n_name: String = mi.name
							var is_brass_inlay: bool = (
								n_name.contains("Star") or n_name.contains("Inlay")
								or n_name.contains("Brass") or n_name.contains("Trim")
								or bmat.metallic > 0.50
							)
							if n_name.contains("Tiles_Light"):
								if theme_id == ThemeManagerScript.THEME_ROYAL_GOLD:
									bmat.albedo_color = Color("#CEC2AE")
									bmat.metallic = 0.0
									bmat.roughness = clampf(bmat.roughness, 0.54, 0.72)
									bmat.metallic_specular = 0.26
								elif theme_id == ThemeManagerScript.THEME_CRYSTAL_GLASS:
									bmat.albedo_color = Color("#C8DBEE")
									bmat.metallic = 0.05
									bmat.roughness = clampf(bmat.roughness, 0.22, 0.34)
									bmat.metallic_specular = 0.62
								else:
									bmat.albedo_color = Color("#ECE8E2")
									bmat.metallic = 0.0
									bmat.roughness = clampf(bmat.roughness, 0.34, 0.62)
									bmat.metallic_specular = 0.36
							elif n_name.contains("Tiles_Dark"):
								if theme_id == ThemeManagerScript.THEME_ROYAL_GOLD:
									bmat.albedo_color = Color("#CBD4E0")
									bmat.metallic = 0.0
									bmat.roughness = clampf(bmat.roughness, 0.44, 0.64)
									bmat.metallic_specular = 0.32
								elif theme_id == ThemeManagerScript.THEME_CRYSTAL_GLASS:
									bmat.albedo_color = Color("#B8CCE4")
									bmat.metallic = 0.08
									bmat.roughness = clampf(bmat.roughness, 0.18, 0.30)
									bmat.metallic_specular = 0.68
								else:
									bmat.albedo_color = Color("#E4E4E8")
									bmat.metallic = 0.0
									bmat.roughness = clampf(bmat.roughness, 0.30, 0.56)
									bmat.metallic_specular = 0.38
							elif is_brass_inlay:
								bmat.metallic = 0.58
								bmat.roughness = clampf(bmat.roughness, 0.26, 0.42)
								bmat.metallic_specular = 0.46
							else:
								bmat.metallic = minf(bmat.metallic, 0.58)
								bmat.roughness = clampf(bmat.roughness, 0.34, 0.86)
								if bmat.albedo_texture != null and bmat.albedo_color.get_luminance() < 0.05:
									bmat.albedo_color = Color.WHITE
						mi.set_surface_override_material(i, dup_mat)
		for c: Node in n.get_children():
			stack.append(c)


func _build_hover_marker() -> void:
	_hover_marker = Node3D.new()
	_hover_marker.name = "HoverMarker"
	_hover_marker.visible = false
	_markers_root.add_child(_hover_marker)

	_hover_frame_mat = StandardMaterial3D.new()
	_hover_frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hover_frame_mat.albedo_color = Color(0.96, 0.88, 0.62, 0.84)
	_hover_frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hover_frame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_tile_border_frame(_hover_marker, Vector3.ZERO, 0.44, 0.042, 0.012, _hover_frame_mat)


func _add_piece_contact_shadow(parent: Node3D, base_radius: float) -> void:
	var shadow_y: float = (_board_top_y + CONTACT_SHADOW_Y) - _piece_base_y

	var outer_mesh := CylinderMesh.new()
	outer_mesh.top_radius = base_radius * 1.22
	outer_mesh.bottom_radius = base_radius * 1.22
	outer_mesh.height = 0.004
	var outer_mat := StandardMaterial3D.new()
	outer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	outer_mat.albedo_color = Color(0.02, 0.02, 0.03, 0.20)
	outer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var outer_inst := MeshInstance3D.new()
	outer_inst.mesh = outer_mesh
	outer_inst.material_override = outer_mat
	outer_inst.position = Vector3(0.0, shadow_y - 0.001, 0.0)
	parent.add_child(outer_inst)

	var inner_mesh := CylinderMesh.new()
	inner_mesh.top_radius = base_radius * 0.92
	inner_mesh.bottom_radius = base_radius * 0.92
	inner_mesh.height = 0.005
	var inner_mat := StandardMaterial3D.new()
	inner_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inner_mat.albedo_color = Color(0.02, 0.02, 0.03, 0.48)
	inner_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var inner_inst := MeshInstance3D.new()
	inner_inst.mesh = inner_mesh
	inner_inst.material_override = inner_mat
	inner_inst.position = Vector3(0.0, shadow_y, 0.0)
	parent.add_child(inner_inst)


func _spawn_king_node(king_key: String, coord: Vector2i, team: int) -> void:
	var king_root := Node3D.new()
	king_root.name = "King_%s" % king_key
	king_root.position = grid_to_world(coord, _piece_base_y)
	king_root.set_meta("piece_team", team)
	king_root.set_meta("piece_kind", ChessMeshFactory.PieceKind.KING)
	king_root.set_meta("is_king", true)
	_board_root.add_child(king_root)

	_add_piece_contact_shadow(king_root, 0.38)

	var main_inst := MeshInstance3D.new()
	main_inst.name = "MainMesh"
	main_inst.mesh = ChessMeshFactory.get_piece_mesh(ChessMeshFactory.PieceKind.KING, _current_theme_id)
	main_inst.material_override = ChessMeshFactory.create_team_material(team, true, _current_theme_id)
	king_root.add_child(main_inst)

	var accent_inst := MeshInstance3D.new()
	accent_inst.name = "AccentMesh"
	accent_inst.mesh = ChessMeshFactory.get_piece_accent_mesh(ChessMeshFactory.PieceKind.KING)
	accent_inst.material_override = ChessMeshFactory.create_accent_material(team, _current_theme_id)
	king_root.add_child(accent_inst)

	var crown_inst := MeshInstance3D.new()
	crown_inst.name = "CrownRingMesh"
	crown_inst.mesh = ChessMeshFactory.get_piece_crown_ring_mesh(ChessMeshFactory.PieceKind.KING)
	crown_inst.material_override = ChessMeshFactory.create_crown_ring_material(team, _current_theme_id)
	crown_inst.visible = (_current_theme_id == ThemeManagerScript.THEME_ROYAL_GOLD or _current_theme_id == ThemeManagerScript.THEME_SCULPTED_BAROQUE)
	king_root.add_child(crown_inst)

	_king_nodes[king_key] = king_root
	var k_team_key: int = team
	_king_visual_coords[k_team_key] = coord


func _add_tile_border_frame(parent: Node3D, center: Vector3, half_span: float, bar_thickness: float, bar_height: float, mat: Material) -> void:
	var side_len: float = half_span * 2.0 + bar_thickness
	var h_mesh := BoxMesh.new()
	h_mesh.size = Vector3(side_len, bar_height, bar_thickness)
	var v_mesh := BoxMesh.new()
	v_mesh.size = Vector3(bar_thickness, bar_height, side_len)

	var offsets := [
		[h_mesh, Vector3(0.0, 0.0, -half_span)],
		[h_mesh, Vector3(0.0, 0.0, half_span)],
		[v_mesh, Vector3(-half_span, 0.0, 0.0)],
		[v_mesh, Vector3(half_span, 0.0, 0.0)],
	]
	for item in offsets:
		var inst := MeshInstance3D.new()
		inst.mesh = item[0]
		inst.material_override = mat
		inst.position = center + item[1]
		parent.add_child(inst)


func _on_resized() -> void:
	_update_camera_transform()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func _control_to_viewport_pos(control_pos: Vector2) -> Vector2:
	if _viewport != null and size.x > 1.0 and size.y > 1.0 and _viewport.size.x > 0 and _viewport.size.y > 0:
		return Vector2(
			control_pos.x * (float(_viewport.size.x) / size.x),
			control_pos.y * (float(_viewport.size.y) / size.y)
		)
	return control_pos


func _viewport_to_control_pos(vp_pos: Vector2) -> Vector2:
	if _viewport != null and size.x > 1.0 and size.y > 1.0 and _viewport.size.x > 0 and _viewport.size.y > 0:
		return Vector2(
			vp_pos.x * (size.x / float(_viewport.size.x)),
			vp_pos.y * (size.y / float(_viewport.size.y))
		)
	return vp_pos


func set_camera_orbit(yaw_deg: float, pitch_deg: float) -> void:
	_orbit_yaw_deg = clampf(yaw_deg, -MAX_ORBIT_YAW_DEG, MAX_ORBIT_YAW_DEG)
	_orbit_pitch_deg = clampf(pitch_deg, MIN_ORBIT_PITCH_DEG, MAX_ORBIT_PITCH_DEG)
	_update_camera_transform()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func reset_camera_orbit() -> void:
	_orbit_yaw_deg = 0.0
	_orbit_pitch_deg = DEFAULT_CAMERA_PITCH_DEG
	_update_camera_transform()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func _update_camera_transform() -> void:
	if _camera == null:
		return
	var vp_size: Vector2 = size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(880.0, 640.0)
	var aspect: float = vp_size.x / maxf(1.0, vp_size.y)

	var half_fov_v: float = deg_to_rad(CAMERA_FOV_DEG * 0.5)
	var tan_v: float = tan(half_fov_v)
	var tan_h: float = tan_v * aspect
	var effective_pitch_deg: float = clampf(_orbit_pitch_deg + (7.0 if aspect >= 1.0 else 0.0), MIN_ORBIT_PITCH_DEG, MAX_ORBIT_PITCH_DEG)
	if _menu_backdrop_mode:
		effective_pitch_deg = clampf(_orbit_pitch_deg, MIN_ORBIT_PITCH_DEG, MAX_ORBIT_PITCH_DEG)
	var pitch_rad: float = deg_to_rad(effective_pitch_deg)
	var yaw_rad: float = deg_to_rad(_orbit_yaw_deg)

	var half_board_w: float = _frame_outer_half_x + 0.12
	var half_board_d: float = _frame_outer_half_z + 0.12
	var effective_half_w: float = half_board_w * cos(yaw_rad) + half_board_d * absf(sin(yaw_rad))
	var near_offset_z: float = half_board_d * cos(pitch_rad)

	var dist_for_width: float = (effective_half_w / maxf(0.08, tan_h * 0.90)) + near_offset_z
	var dist_near_v: float = half_board_d * (sin(pitch_rad) / maxf(0.08, tan_v * 0.90) + cos(pitch_rad))
	var dist_far_v: float = (half_board_d * sin(pitch_rad) + 1.05 * cos(pitch_rad)) / maxf(0.08, tan_v * 0.90) - near_offset_z
	var dist: float = maxf(dist_for_width, maxf(dist_near_v, dist_far_v))
	if _menu_backdrop_mode and aspect >= 1.0:
		dist *= 1.18
	dist = maxf(7.5, dist - _act_camera_zoom - (_menu_breath_zoom if _menu_backdrop_mode else 0.0))

	var y_pos: float = _board_top_y + dist * sin(pitch_rad)
	var horiz_dist: float = dist * cos(pitch_rad)
	var z_sign: float = -1.0 if _flipped_perspective else 1.0

	var x_pos: float = horiz_dist * sin(yaw_rad) * z_sign
	var z_pos: float = horiz_dist * cos(yaw_rad) * z_sign

	_camera_base_pos = Vector3(x_pos, y_pos, z_pos)
	_camera.position = _camera_base_pos + _camera_shake_offset
	var look_target := Vector3(0.0, _board_top_y + 0.08, 0.12 * z_sign)
	if _menu_backdrop_mode and aspect >= 1.0:
		look_target = Vector3(-1.85, _board_top_y + 0.10, 0.10)
	elif _menu_backdrop_mode:
		look_target = Vector3(0.0, _board_top_y + 0.12, 0.0)
	_camera.look_at(look_target, Vector3.UP)
	_camera.force_update_transform()


func set_board_state(board: BoardState, human_piece_id: String = "alpha_0") -> void:
	var new_bid: int = board.get_instance_id() if board != null else 0
	if new_bid != _board_instance_id:
		_board_instance_id = new_bid
		for tw in _active_move_tweens:
			if is_instance_valid(tw):
				tw.kill()
		_active_move_tweens.clear()
		for pid_tw in _piece_tweens.keys():
			var old_tw: Tween = _piece_tweens[pid_tw] as Tween
			if is_instance_valid(old_tw):
				old_tw.kill()
		_piece_tweens.clear()
		if _pieces_root != null:
			for child in _pieces_root.get_children():
				child.queue_free()
		_piece_nodes.clear()
		_piece_coords.clear()
		for gp_c in _guard_pawn_nodes.keys():
			var gp_n: Node3D = _guard_pawn_nodes[gp_c]
			if is_instance_valid(gp_n):
				if gp_n.get_parent() != null:
					gp_n.get_parent().remove_child(gp_n)
				gp_n.queue_free()
		_guard_pawn_nodes.clear()
		_king_visual_coords.clear()
	_board = board
	_human_piece_id = human_piece_id
	_flipped_perspective = (human_piece_id.begins_with("bravo")) != _manual_flip_override
	_selected_piece_id = human_piece_id
	_update_camera_transform()
	_sync_pieces_animated()
	_sync_guard_pawns()
	_sync_king_positions()
	_rebuild_shields_and_auras()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func set_perspective_flipped(flipped: bool) -> void:
	if _flipped_perspective == flipped:
		return
	_flipped_perspective = flipped
	_update_camera_transform()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func is_perspective_flipped() -> bool:
	return _flipped_perspective


func set_perspective_for_team(team: int) -> void:
	set_perspective_flipped((team == GameTypes.Team.BRAVO) != _manual_flip_override)


func set_manual_flip(flipped: bool) -> void:
	_manual_flip_override = flipped
	set_perspective_flipped((_human_piece_id.begins_with("bravo")) != _manual_flip_override)


func is_manual_flip() -> bool:
	return _manual_flip_override


func set_show_coordinates(enabled: bool) -> void:
	if _show_coordinates == enabled:
		return
	_show_coordinates = enabled
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func are_coordinates_visible() -> bool:
	return _show_coordinates


func grid_to_display(coord: Vector2i) -> Vector2i:
	return BoardView.map_grid_to_display(coord, _flipped_perspective)


func display_to_grid(display_coord: Vector2i) -> Vector2i:
	return BoardView.map_display_to_grid(display_coord, _flipped_perspective)


func grid_to_world(coord: Vector2i, y_offset: float = 0.0) -> Vector3:
	if _tile_centers.has(coord):
		var c: Vector3 = _tile_centers[coord]
		return Vector3(c.x, c.y + y_offset, c.z)
	var wx: float = (float(coord.x) - float(GameTypes.BOARD_WIDTH - 1) * 0.5) * _tile_size
	var wz: float = (float(GameTypes.BOARD_HEIGHT - 1) * 0.5 - float(coord.y)) * _tile_size
	return Vector3(wx, _board_top_y + y_offset, wz)


func world_to_grid(world_pos: Vector3) -> Vector2i:
	var gx: int = int(floor((world_pos.x - _board_min_x) / _tile_size))
	var gy: int = int(floor((_board_max_z - world_pos.z) / _tile_size))
	var coord := Vector2i(gx, gy)
	if GameTypes.is_valid_coord(coord):
		return coord
	return Vector2i(-1, -1)


func screen_to_grid(screen_pos: Vector2) -> Vector2i:
	return screen_point_to_grid(screen_pos)


func grid_to_screen(coord: Vector2i) -> Vector2:
	if _camera == null:
		return Vector2(-1.0, -1.0)
	var vp_pt: Vector2 = _camera.unproject_position(grid_to_world(coord, 0.0))
	return _viewport_to_control_pos(vp_pt)


func screen_point_to_grid(screen_pos: Vector2) -> Vector2i:
	if _camera == null:
		return Vector2i(-1, -1)
	var vp_pos: Vector2 = _control_to_viewport_pos(screen_pos)
	var ray_origin: Vector3 = _camera.project_ray_origin(vp_pos)
	var ray_dir: Vector3 = _camera.project_ray_normal(vp_pos)
	var board_plane := Plane(Vector3.UP, _board_top_y)
	var hit = board_plane.intersects_ray(ray_origin, ray_dir)
	if hit == null:
		return Vector2i(-1, -1)
	return world_to_grid(hit)


func is_coord_in_view(coord: Vector2i) -> bool:
	if _camera == null or not GameTypes.is_valid_coord(coord):
		return false
	var vp_size: Vector2 = size
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		return false
	var world_base := grid_to_world(coord, _piece_base_y - _board_top_y)
	var world_top := grid_to_world(coord, (_piece_base_y - _board_top_y) + 0.95)
	for pt in [world_base, world_top]:
		if _camera.is_position_behind(pt):
			return false
		var screen_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(pt))
		if screen_pt.x < 0.0 or screen_pt.x > vp_size.x or screen_pt.y < 0.0 or screen_pt.y > vp_size.y:
			return false
	return true


func set_active_stage_piece(piece_id: String) -> void:
	_active_stage_piece_id = piece_id
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func set_player_streaks(streaks: Dictionary) -> void:
	_player_streaks = streaks.duplicate()
	_rebuild_shields_and_auras()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func has_hot_streak(piece_id: String) -> bool:
	return int(_player_streaks.get(piece_id, 0)) >= GameTypes.HOT_STREAK_THRESHOLD


func set_act2_team_selection(team: int, selected_piece_id: String = "") -> void:
	_selectable_team = team
	if not selected_piece_id.is_empty():
		_selected_piece_id = selected_piece_id
	elif _selectable_team == GameTypes.Team.NONE:
		_selected_piece_id = _human_piece_id
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func set_team_vote_pins(votes: Dictionary, _locked_action: Dictionary = {}) -> void:
	_team_vote_pins = votes.duplicate()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func clear_team_vote_pins() -> void:
	_team_vote_pins.clear()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func get_grouped_vote_pins() -> Array[Dictionary]:
	var grouped: Dictionary = {}
	for voter_id in _team_vote_pins.keys():
		var vote_data = _team_vote_pins[voter_id]
		var coord := Vector2i(-1, -1)
		if vote_data is Vector2i:
			coord = vote_data
		elif vote_data is Dictionary:
			coord = vote_data.get("target_coord", Vector2i(-1, -1))
		if GameTypes.is_valid_coord(coord):
			grouped[coord] = int(grouped.get(coord, 0)) + 1
	var out: Array[Dictionary] = []
	for coord in grouped.keys():
		out.append({"coord": coord, "count": int(grouped[coord])})
	return out


func set_controlled_team(team: int) -> void:
	_controlled_team = team


func clear_piece_selection() -> void:
	var had_sel: bool = GameTypes.is_valid_coord(_selected_from_coord)
	_selected_from_coord = Vector2i(-1, -1)
	_capture_move_coords.clear()
	if _selected_origin_marker != null and is_instance_valid(_selected_origin_marker):
		_selected_origin_marker.queue_free()
		_selected_origin_marker = null
	clear_valid_moves()
	if had_sel:
		piece_selection_changed.emit(false)


func select_piece_at(coord: Vector2i) -> bool:
	if _board == null or not _board.is_fide_mode() or not _interactive:
		return false
	if not GameTypes.is_valid_coord(coord):
		clear_piece_selection()
		return false
	var piece: BoardState.PieceState = _board.get_piece_at(coord)
	if piece == null or not piece.alive or piece.team != _controlled_team:
		clear_piece_selection()
		return false
	_selected_piece_id = piece.piece_id
	_selected_from_coord = coord
	_capture_move_coords.clear()
	var legal_moves: Array[Dictionary] = ChessEngine.get_legal_moves_for_piece(_board, piece.piece_id)
	var coords: Array[Vector2i] = []
	for mv: Dictionary in legal_moves:
		var tc: Vector2i = mv["to"]
		coords.append(tc)
		if bool(mv.get("is_capture", false)):
			_capture_move_coords[tc] = true
	if _selected_origin_marker != null and is_instance_valid(_selected_origin_marker):
		_selected_origin_marker.queue_free()
		_selected_origin_marker = null
	if _markers_root != null:
		_selected_origin_marker = Node3D.new()
		_selected_origin_marker.name = "SelectedOriginMarker"
		_selected_origin_marker.position = grid_to_world(coord, 0.024)
		_markers_root.add_child(_selected_origin_marker)
		var o_mat := StandardMaterial3D.new()
		o_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o_mat.albedo_color = Color(0.96, 0.80, 0.30, 0.96)
		o_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		o_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_tile_border_frame(_selected_origin_marker, Vector3.ZERO, 0.44, 0.052, 0.018, o_mat)
	set_valid_moves(coords)
	piece_selection_changed.emit(true)
	return true


func set_valid_moves(moves: Array[Vector2i]) -> void:
	clear_valid_moves()
	_valid_moves = moves.duplicate()
	_show_valid_moves = true
	if not _valid_moves.is_empty():
		_rebuild_valid_move_markers()


func _rebuild_valid_move_markers() -> void:
	for coord in _valid_moves:
		if not GameTypes.is_valid_coord(coord):
			continue
		var marker_root := Node3D.new()
		marker_root.name = "ValidMove_%d_%d" % [coord.x, coord.y]
		marker_root.position = grid_to_world(coord, 0.022)
		marker_root.visible = true
		_markers_root.add_child(marker_root)

		var is_capture: bool = bool(_capture_move_coords.get(coord, false)) or (_board != null and _board.get_piece_at(coord) != null)
		var frame_mat := StandardMaterial3D.new()
		frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		frame_mat.albedo_color = Color(0.96, 0.32, 0.30, 0.96) if is_capture else Color(0.14, 1.0, 0.56, 0.96)
		frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		frame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_tile_border_frame(marker_root, Vector3.ZERO, 0.42, 0.065 if is_capture else 0.055, 0.018, frame_mat)

		var center_mat := StandardMaterial3D.new()
		center_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		center_mat.albedo_color = Color(0.92, 0.24, 0.24, 0.36) if is_capture else Color(0.12, 0.96, 0.52, 0.30)
		center_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		center_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var center_mesh := BoxMesh.new()
		center_mesh.size = Vector3(0.74, 0.008, 0.74)
		var center_inst := MeshInstance3D.new()
		center_inst.name = "Fill"
		center_inst.mesh = center_mesh
		center_inst.material_override = center_mat
		marker_root.add_child(center_inst)

		_valid_move_nodes[coord] = marker_root


func clear_valid_moves() -> void:
	_valid_moves.clear()
	_show_valid_moves = false
	for coord in _valid_move_nodes.keys():
		var marker: Node3D = _valid_move_nodes[coord]
		if is_instance_valid(marker):
			marker.visible = false
			if marker.get_parent() != null:
				marker.get_parent().remove_child(marker)
			marker.queue_free()
	_valid_move_nodes.clear()


func set_king_escape_moves(moves: Array[Vector2i]) -> void:
	clear_king_escape_moves()
	_king_escape_moves = moves.duplicate()
	_king_escape_mode = not _king_escape_moves.is_empty()
	for coord: Vector2i in _king_escape_moves:
		if not GameTypes.is_valid_coord(coord):
			continue
		var marker_root := Node3D.new()
		marker_root.name = "KingEscape_%d_%d" % [coord.x, coord.y]
		marker_root.position = grid_to_world(coord, 0.025)
		marker_root.visible = true
		_markers_root.add_child(marker_root)

		var frame_mat := StandardMaterial3D.new()
		frame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		frame_mat.albedo_color = Color(0.28, 0.88, 1.0, 0.96)
		frame_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		frame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_add_tile_border_frame(marker_root, Vector3.ZERO, 0.42, 0.055, 0.018, frame_mat)

		var center_mat := StandardMaterial3D.new()
		center_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		center_mat.albedo_color = Color(0.20, 0.78, 1.0, 0.34)
		center_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		center_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var center_mesh := BoxMesh.new()
		center_mesh.size = Vector3(0.74, 0.008, 0.74)
		var center_inst := MeshInstance3D.new()
		center_inst.name = "Fill"
		center_inst.mesh = center_mesh
		center_inst.material_override = center_mat
		marker_root.add_child(center_inst)

		_king_escape_nodes[coord] = marker_root


func clear_king_escape_moves() -> void:
	_king_escape_moves.clear()
	_king_escape_mode = false
	for coord in _king_escape_nodes.keys():
		var marker: Node3D = _king_escape_nodes[coord]
		if is_instance_valid(marker):
			marker.visible = false
			if marker.get_parent() != null:
				marker.get_parent().remove_child(marker)
			marker.queue_free()
	_king_escape_nodes.clear()


func clear_move_highlights() -> void:
	clear_valid_moves()
	clear_king_escape_moves()
	if _markers_root != null:
		for child: Node in _markers_root.get_children():
			if child.name.begins_with("ValidMove_") or child.name.begins_with("KingEscape_"):
				_markers_root.remove_child(child)
				child.queue_free()
	set_locked_target(Vector2i(-1, -1))
	set_hovered_coord(Vector2i(-1, -1))
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func trigger_parry_recoil_animation(piece_id: String, from_coord: Vector2i, to_coord: Vector2i) -> void:
	if not _piece_nodes.has(piece_id):
		return
	var node: Node3D = _piece_nodes[piece_id]
	if not is_instance_valid(node):
		return
	var origin: Vector3 = grid_to_world(from_coord, 0.0)
	var impact: Vector3 = origin.lerp(grid_to_world(to_coord, 0.0), 0.58)
	var tw: Tween = create_tween()
	tw.tween_property(node, "position", impact, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(node, "position", origin, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func get_valid_moves() -> Array[Vector2i]:
	return _valid_moves.duplicate()


func has_visible_valid_moves() -> bool:
	return get_active_valid_move_marker_count() > 0


func get_active_valid_move_marker_count() -> int:
	var count: int = 0
	for coord in _valid_move_nodes.keys():
		var marker: Node3D = _valid_move_nodes[coord]
		if is_instance_valid(marker) and marker.visible:
			count += 1
	return count


func get_active_shield_count() -> int:
	var count: int = 0
	for coord in _shield_nodes.keys():
		var s: Node3D = _shield_nodes[coord]
		if is_instance_valid(s) and s.visible:
			count += 1
	return count


func set_locked_target(coord: Vector2i) -> void:
	_locked_target = coord
	if _locked_marker != null and is_instance_valid(_locked_marker):
		_locked_marker.queue_free()
		_locked_marker = null
	if GameTypes.is_valid_coord(coord):
		_locked_marker = Node3D.new()
		_locked_marker.position = grid_to_world(coord, 0.026)
		_markers_root.add_child(_locked_marker)
		var sel_mat := StandardMaterial3D.new()
		sel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sel_mat.albedo_color = Color(1.0, 0.85, 0.24, 0.96)
		sel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_add_tile_border_frame(_locked_marker, Vector3.ZERO, 0.45, 0.045, 0.018, sel_mat)


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	if not enabled:
		cancel_active_drag()
		clear_move_highlights()
		if not has_active_move_animations():
			enforce_all_pieces_visible_and_aligned()
	elif _valid_move_nodes.is_empty() and not _valid_moves.is_empty():
		_rebuild_valid_move_markers()


func cancel_active_drag() -> void:
	var was_dragging: bool = _is_piece_dragging or not _drag_piece_id.is_empty() or not _drag_candidate_piece_id.is_empty()
	_is_piece_dragging = false
	_drag_piece_id = ""
	_drag_candidate_piece_id = ""
	_drag_hover_coord = Vector2i(-1, -1)
	_is_orbit_dragging = false
	if was_dragging:
		enforce_all_pieces_visible_and_aligned()


func enforce_all_pieces_visible_and_aligned() -> void:
	if _board == null:
		return
	for piece: BoardState.PieceState in _board._pieces.values():
		var p_node: Node3D = _piece_nodes.get(piece.piece_id, null)
		if p_node == null or not is_instance_valid(p_node):
			continue
		p_node.visible = true
		p_node.scale = Vector3.ONE
		if _piece_tweens.has(piece.piece_id):
			var old_tw: Tween = _piece_tweens[piece.piece_id] as Tween
			if is_instance_valid(old_tw):
				old_tw.kill()
			_piece_tweens.erase(piece.piece_id)
		p_node.position = grid_to_world(piece.coord, _piece_base_y)
		_piece_coords[piece.piece_id] = piece.coord
		var body := p_node.get_node_or_null("PieceBody") as Node3D
		if body != null:
			body.visible = true
			body.position.y = 0.0
			body.rotation = Vector3(0.0, PI if piece.team == GameTypes.Team.BRAVO else 0.0, 0.0)


func set_hovered_coord(coord: Vector2i) -> void:
	var prev_coord: Vector2i = _hovered_coord
	_hovered_coord = coord if GameTypes.is_valid_coord(coord) else Vector2i(-1, -1)
	if _hover_marker != null and is_instance_valid(_hover_marker):
		if GameTypes.is_valid_coord(_hovered_coord) and _interactive:
			var was_hidden: bool = not _hover_marker.visible
			_hover_target_pos = grid_to_world(_hovered_coord, 0.016)
			if was_hidden or not is_inside_tree():
				_hover_marker.position = _hover_target_pos
			_hover_marker.visible = true
			if _hover_frame_mat != null:
				if _show_valid_moves and _hovered_coord in _valid_moves:
					_hover_frame_mat.albedo_color = Color(0.32, 1.0, 0.68, 0.96)
				else:
					_hover_frame_mat.albedo_color = Color(0.96, 0.88, 0.62, 0.84)
		else:
			_hover_marker.visible = false
	if _hovered_coord != prev_coord:
		var cat_id: String = ""
		if _board != null and GameTypes.is_valid_coord(_hovered_coord):
			var tile: BoardTile = _board.get_tile(_hovered_coord)
			if tile != null:
				cat_id = tile.category
		tile_category_hovered.emit(_hovered_coord, cat_id)
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func get_hovered_coord() -> Vector2i:
	return _hovered_coord


func is_hover_marker_visible() -> bool:
	return _hover_marker != null and is_instance_valid(_hover_marker) and _hover_marker.visible


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		set_hovered_coord(Vector2i(-1, -1))


func set_resolution_highlights(highlights: Array[Dictionary]) -> void:
	_resolution_highlights = highlights.duplicate(true)
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func clear_resolution_highlights() -> void:
	_resolution_highlights.clear()
	if _overlay_2d != null:
		_overlay_2d.queue_redraw()


func trigger_local_piece_attention(_duration: float = 0.6) -> void:
	pass


func _get_theme_lighting_profile(theme_id: String) -> Dictionary:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("get_lighting_profile"):
		return theme_mgr.call("get_lighting_profile", theme_id) as Dictionary
	var prof: Dictionary = ThemeManagerScript.LIGHTING_PROFILES.get(theme_id, ThemeManagerScript.LIGHTING_PROFILES[ThemeManagerScript.DEFAULT_THEME])
	return prof.duplicate()


func _apply_theme_lighting(theme_id: String, animate: bool = false) -> void:
	if _env_node == null or _env_node.environment == null:
		return
	var env: Environment = _env_node.environment
	var prof: Dictionary = _get_theme_lighting_profile(theme_id)
	var is_act2: bool = (_match_act == 2)
	var is_act3: bool = _match_act >= 3

	var bg_col: Color = prof.get("bg_color", Color("#12151C"))
	var base_amb_energy: float = float(prof.get("ambient_energy_web", AMBIENT_ENERGY_WEB)) if env.ambient_light_source == Environment.AMBIENT_SOURCE_COLOR else float(prof.get("ambient_energy_hdri", AMBIENT_ENERGY_HDRI))
	var target_amb_color: Color = prof.get("act3_ambient_color", Color("#9B917E")) if is_act3 else prof.get("ambient_color", Color("#8D95A5"))
	var target_amb_energy: float = (base_amb_energy * 0.72) if is_act3 else ((base_amb_energy * 0.94) if is_act2 else base_amb_energy)
	var target_key_color: Color = prof.get("act3_key_color", Color("#FFE2A8")) if is_act3 else prof.get("key_color", Color("#FFF2DF"))
	var base_key_energy: float = float(prof.get("key_energy", KEY_LIGHT_ENERGY))
	var target_key_energy: float = float(prof.get("act3_key_energy", 0.98)) if is_act3 else ((base_key_energy * 1.06) if is_act2 else base_key_energy)
	var target_rim_color: Color = prof.get("act3_rim_color", Color("#FFBD5C")) if is_act3 else prof.get("rim_color", Color("#BFD8FF"))
	var base_rim_energy: float = float(prof.get("rim_energy", RIM_LIGHT_ENERGY))
	var target_rim_energy: float = float(prof.get("act3_rim_energy", 0.52)) if is_act3 else ((base_rim_energy * 1.18) if is_act2 else base_rim_energy)
	var target_fill_color: Color = prof.get("act3_fill_color", Color("#F2DFC0")) if is_act3 else prof.get("fill_color", Color("#DDE7F5"))
	var target_fill_energy: float = float(prof.get("act3_fill_energy", 0.26)) if is_act3 else float(prof.get("fill_energy", FILL_LIGHT_ENERGY))
	var target_spot_energy: float = 2.4 if is_act3 else 0.0

	env.background_color = bg_col
	env.tonemap_exposure = float(prof.get("exposure", ENV_EXPOSURE_DEFAULT))
	env.tonemap_white = float(prof.get("tonemap_white", ENV_TONEMAP_WHITE))
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var proc_sky := env.sky.sky_material as ProceduralSkyMaterial
		proc_sky.sky_top_color = prof.get("sky_top", Color("#2A2622"))
		proc_sky.sky_horizon_color = prof.get("sky_horizon", Color("#42382D"))
		proc_sky.ground_bottom_color = prof.get("sky_ground", Color("#141210"))
		proc_sky.ground_horizon_color = prof.get("sky_ground", Color("#141210")).lightened(0.08)

	if not animate or not is_inside_tree():
		env.ambient_light_color = target_amb_color
		env.ambient_light_energy = target_amb_energy
		if _key_light != null:
			_key_light.light_color = target_key_color
			_key_light.light_energy = target_key_energy
		if _rim_light != null:
			_rim_light.light_color = target_rim_color
			_rim_light.light_energy = target_rim_energy
		if _fill_light != null:
			_fill_light.light_color = target_fill_color
			_fill_light.light_energy = target_fill_energy
		if _act3_spot_light != null:
			_act3_spot_light.light_energy = target_spot_energy
		return

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(env, "ambient_light_color", target_amb_color, 0.75)
	tw.tween_property(env, "ambient_light_energy", target_amb_energy, 0.75)
	if _key_light != null:
		tw.tween_property(_key_light, "light_color", target_key_color, 0.75)
		tw.tween_property(_key_light, "light_energy", target_key_energy, 0.75)
	if _rim_light != null:
		tw.tween_property(_rim_light, "light_color", target_rim_color, 0.75)
		tw.tween_property(_rim_light, "light_energy", target_rim_energy, 0.75)
	if _fill_light != null:
		tw.tween_property(_fill_light, "light_color", target_fill_color, 0.75)
		tw.tween_property(_fill_light, "light_energy", target_fill_energy, 0.75)
	if _act3_spot_light != null:
		tw.tween_property(_act3_spot_light, "light_energy", target_spot_energy, 0.75)


func set_match_act(act: int) -> void:
	_match_act = act
	var target_zoom: float = 0.0
	if act == 2:
		target_zoom = 0.35
	elif act >= 3:
		target_zoom = 1.15
	if _act_zoom_tween != null and is_instance_valid(_act_zoom_tween):
		_act_zoom_tween.kill()
		_act_zoom_tween = null
	if is_inside_tree():
		_act_zoom_tween = create_tween()
		_act_zoom_tween.set_trans(Tween.TRANS_CUBIC)
		_act_zoom_tween.set_ease(Tween.EASE_OUT)
		_act_zoom_tween.tween_method(func(val: float) -> void:
			_act_camera_zoom = val
			_update_camera_transform()
		, _act_camera_zoom, target_zoom, 0.6)
	else:
		_act_camera_zoom = target_zoom
		_update_camera_transform()
	_apply_theme_lighting(_current_theme_id, true)


func is_golden_final_atmosphere_active() -> bool:
	return _match_act >= 3


func get_act3_spot_energy() -> float:
	return _act3_spot_light.light_energy if _act3_spot_light != null else 0.0


func get_act_camera_zoom() -> float:
	return _act_camera_zoom


func has_raw_category_text_labels() -> bool:
	return false


func get_hover_card_text() -> String:
	if _board == null or not GameTypes.is_valid_coord(_hovered_coord):
		return ""
	return _build_hover_card_text(_hovered_coord)


func trigger_tile_capture_sparkle(coord: Vector2i, team: int = GameTypes.Team.NONE) -> void:
	if _fx_root == null or not GameTypes.is_valid_coord(coord) or not is_inside_tree():
		return
	var particles := CPUParticles3D.new()
	particles.position = grid_to_world(coord, 0.14)
	particles.amount = 18
	particles.lifetime = 0.65
	particles.one_shot = true
	particles.explosiveness = 0.85
	particles.direction = Vector3.UP
	particles.spread = 52.0
	particles.initial_velocity_min = 1.6
	particles.initial_velocity_max = 3.2
	particles.gravity = Vector3(0.0, -5.2, 0.0)
	particles.scale_amount_min = 0.04
	particles.scale_amount_max = 0.09
	var p_mesh := BoxMesh.new()
	p_mesh.size = Vector3.ONE
	var p_mat := StandardMaterial3D.new()
	p_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tint: Color = Color("#F2CF78")
	if team == GameTypes.Team.ALPHA:
		tint = Color("#88C4FF").lerp(Color("#F2CF78"), 0.45)
	elif team == GameTypes.Team.BRAVO:
		tint = Color("#FF8C92").lerp(Color("#F2CF78"), 0.45)
	p_mat.albedo_color = tint
	p_mesh.material = p_mat
	particles.mesh = p_mesh
	_fx_root.add_child(particles)
	particles.emitting = true
	var tree := get_tree()
	if tree != null:
		tree.create_timer(0.85).timeout.connect(func() -> void:
			if is_instance_valid(particles):
				particles.queue_free()
		)


func _sync_pieces_animated() -> void:
	if _pieces_root == null:
		return
	if _board == null:
		for tw in _active_move_tweens:
			if is_instance_valid(tw):
				tw.kill()
		_active_move_tweens.clear()
		_piece_tweens.clear()
		for child in _pieces_root.get_children():
			child.queue_free()
		_piece_nodes.clear()
		_piece_coords.clear()
		for gp_c in _guard_pawn_nodes.keys():
			var gp_n: Node3D = _guard_pawn_nodes[gp_c]
			if is_instance_valid(gp_n):
				if gp_n.get_parent() != null:
					gp_n.get_parent().remove_child(gp_n)
				gp_n.queue_free()
		_guard_pawn_nodes.clear()
		_king_visual_coords.clear()
		return

	if not _interactive and _is_piece_dragging:
		cancel_active_drag()

	var alive_ids: Dictionary = {}
	for piece in _board._pieces.values():
		alive_ids[piece.piece_id] = true

	var to_remove: Array[String] = []
	for pid in _piece_nodes.keys():
		if not alive_ids.has(pid):
			to_remove.append(pid)
	for pid in to_remove:
		if _piece_tweens.has(pid):
			var dead_tw: Tween = _piece_tweens[pid] as Tween
			if is_instance_valid(dead_tw):
				dead_tw.kill()
			_piece_tweens.erase(pid)
		var old_node: Node3D = _piece_nodes[pid]
		if is_instance_valid(old_node):
			old_node.queue_free()
		_piece_nodes.erase(pid)
		_piece_coords.erase(pid)

	for piece in _board._pieces.values():
		var expected_kind: int = _role_to_mesh_kind(piece.role)
		if not _piece_nodes.has(piece.piece_id):
			_spawn_piece_node(piece)
			continue
		var node: Node3D = _piece_nodes[piece.piece_id]
		if not is_instance_valid(node) or int(node.get_meta("piece_kind", -1)) != expected_kind or int(node.get_meta("piece_team", -1)) != piece.team:
			if is_instance_valid(node):
				node.queue_free()
			_piece_nodes.erase(piece.piece_id)
			_piece_coords.erase(piece.piece_id)
			_spawn_piece_node(piece)
			continue
		node.visible = true
		var prev_coord: Vector2i = _piece_coords.get(piece.piece_id, piece.coord)
		if prev_coord != piece.coord:
			_animate_piece_move(node, piece.piece_id, prev_coord, piece.coord, piece.role == GameTypes.PieceRole.KNIGHT, piece.team == GameTypes.Team.BRAVO)
			_piece_coords[piece.piece_id] = piece.coord
		elif not (_is_piece_dragging and _drag_piece_id == piece.piece_id):
			var has_running_tw: bool = _piece_tweens.has(piece.piece_id) and is_instance_valid(_piece_tweens[piece.piece_id]) and (_piece_tweens[piece.piece_id] as Tween).is_running()
			if not has_running_tw:
				node.position = grid_to_world(piece.coord, _piece_base_y)
				node.scale = Vector3.ONE
		var body := node.get_node_or_null("PieceBody") as Node3D
		if body != null:
			body.visible = true
			if not _piece_tweens.has(piece.piece_id):
				body.rotation = Vector3(0.0, PI if piece.team == GameTypes.Team.BRAVO else 0.0, 0.0)


func _sync_guard_pawns() -> void:
	if _pieces_root == null or _board == null:
		return
	var desired: Dictionary = _board._guard_pawns
	var to_remove: Array[Vector2i] = []
	for coord_var: Variant in _guard_pawn_nodes.keys():
		var c: Vector2i = coord_var as Vector2i
		if not desired.has(c):
			to_remove.append(c)
	for c: Vector2i in to_remove:
		var old_gp: Node3D = _guard_pawn_nodes[c]
		if is_instance_valid(old_gp):
			if old_gp.get_parent() != null:
				old_gp.get_parent().remove_child(old_gp)
			old_gp.queue_free()
		_guard_pawn_nodes.erase(c)

	for coord_var: Variant in desired.keys():
		var c: Vector2i = coord_var as Vector2i
		var g_team: int = int(desired[c])
		if _guard_pawn_nodes.has(c):
			var existing: Node3D = _guard_pawn_nodes[c]
			if is_instance_valid(existing) and int(existing.get_meta("piece_team", -1)) == g_team:
				existing.position = grid_to_world(c, _piece_base_y)
				existing.visible = true
				continue
			if is_instance_valid(existing):
				existing.queue_free()
			_guard_pawn_nodes.erase(c)
		_spawn_guard_pawn_node(c, g_team)


func _spawn_guard_pawn_node(coord: Vector2i, team: int) -> void:
	var gp_root := Node3D.new()
	gp_root.name = "GuardPawn_%d_%d" % [coord.x, coord.y]
	gp_root.position = grid_to_world(coord, _piece_base_y)
	gp_root.set_meta("piece_team", team)
	gp_root.set_meta("piece_kind", ChessMeshFactory.PieceKind.PAWN)
	gp_root.set_meta("is_king", false)
	gp_root.set_meta("is_guard_pawn", true)
	_pieces_root.add_child(gp_root)

	_add_piece_contact_shadow(gp_root, 0.28)

	var body := Node3D.new()
	body.name = "PieceBody"
	body.scale = Vector3(0.78, 0.76, 0.78)
	body.rotation.y = PI if team == GameTypes.Team.BRAVO else 0.0
	gp_root.add_child(body)

	var main_inst := MeshInstance3D.new()
	main_inst.name = "MainMesh"
	main_inst.mesh = ChessMeshFactory.get_piece_mesh(ChessMeshFactory.PieceKind.PAWN, _current_theme_id)
	main_inst.material_override = ChessMeshFactory.create_team_material(team, false, _current_theme_id)
	body.add_child(main_inst)

	var accent_inst := MeshInstance3D.new()
	accent_inst.name = "AccentMesh"
	accent_inst.mesh = ChessMeshFactory.get_piece_accent_mesh(ChessMeshFactory.PieceKind.PAWN)
	accent_inst.material_override = ChessMeshFactory.create_accent_material(team, _current_theme_id)
	body.add_child(accent_inst)

	# Compact front buckler shield plate distinguishing Guard Pawns from player Pawns.
	var shield_plate := MeshInstance3D.new()
	shield_plate.name = "GuardShieldPlate"
	var sp_mesh := BoxMesh.new()
	sp_mesh.size = Vector3(0.26, 0.30, 0.06)
	shield_plate.mesh = sp_mesh
	var sp_mat := StandardMaterial3D.new()
	sp_mat.albedo_color = Color("#D8B86A") if team == GameTypes.Team.ALPHA else Color("#C97B6A")
	sp_mat.metallic = 0.78
	sp_mat.roughness = 0.28
	shield_plate.material_override = sp_mat
	shield_plate.position = Vector3(0.0, 0.28, -0.22)
	body.add_child(shield_plate)

	var guard_ring := MeshInstance3D.new()
	guard_ring.name = "GuardRing"
	var gr_mesh := TorusMesh.new()
	gr_mesh.inner_radius = 0.25
	gr_mesh.outer_radius = 0.30
	guard_ring.mesh = gr_mesh
	var gr_mat := StandardMaterial3D.new()
	gr_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gr_mat.albedo_color = Color(0.55, 0.78, 1.0, 0.58) if team == GameTypes.Team.ALPHA else Color(1.0, 0.52, 0.48, 0.58)
	gr_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	guard_ring.material_override = gr_mat
	guard_ring.position = Vector3(0.0, 0.012, 0.0)
	gp_root.add_child(guard_ring)

	_guard_pawn_nodes[coord] = gp_root


func get_guard_pawn_node_count() -> int:
	return _guard_pawn_nodes.size()


func _sync_king_positions() -> void:
	if _board == null:
		return
	var has_piece_kings: bool = false
	for p: BoardState.PieceState in _board.get_all_pieces():
		if p.alive and p.role == GameTypes.PieceRole.KING:
			has_piece_kings = true
			break
	if has_piece_kings:
		for k_key in _king_nodes.keys():
			var kn: Node3D = _king_nodes[k_key]
			if kn != null and is_instance_valid(kn):
				kn.visible = false
		return
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var k_key: String = "king_alpha" if team == GameTypes.Team.ALPHA else "king_bravo"
		var k_node: Node3D = _king_nodes.get(k_key, null)
		if k_node == null or not is_instance_valid(k_node):
			continue
		k_node.visible = true
		var new_coord: Vector2i = _board.get_king_coord(team)
		var prev_coord: Vector2i = _king_visual_coords.get(team, new_coord)
		if not GameTypes.is_valid_coord(new_coord):
			continue
		var target_pos: Vector3 = grid_to_world(new_coord, _piece_base_y)
		if prev_coord != new_coord and is_inside_tree():
			var tw := create_tween()
			tw.tween_property(k_node, "position", target_pos, MOVE_ANIM_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			k_node.position = target_pos
		_king_visual_coords[team] = new_coord


func _spawn_piece_node(piece: BoardState.PieceState) -> void:
	var piece_root := Node3D.new()
	piece_root.name = "Piece_%s" % piece.piece_id
	piece_root.position = grid_to_world(piece.coord, _piece_base_y)
	_pieces_root.add_child(piece_root)

	_add_piece_contact_shadow(piece_root, 0.36)

	var body_pivot := Node3D.new()
	body_pivot.name = "PieceBody"
	body_pivot.rotation.y = PI if piece.team == GameTypes.Team.BRAVO else 0.0
	piece_root.add_child(body_pivot)

	var kind: int = _role_to_mesh_kind(piece.role)
	var is_king_piece: bool = (piece.role == GameTypes.PieceRole.KING)
	piece_root.set_meta("piece_team", piece.team)
	piece_root.set_meta("piece_kind", kind)
	piece_root.set_meta("is_king", is_king_piece)

	var main_inst := MeshInstance3D.new()
	main_inst.name = "MainMesh"
	main_inst.mesh = ChessMeshFactory.get_piece_mesh(kind, _current_theme_id)
	main_inst.material_override = ChessMeshFactory.create_team_material(piece.team, is_king_piece, _current_theme_id)
	body_pivot.add_child(main_inst)

	var accent_inst := MeshInstance3D.new()
	accent_inst.name = "AccentMesh"
	accent_inst.mesh = ChessMeshFactory.get_piece_accent_mesh(kind)
	accent_inst.material_override = ChessMeshFactory.create_accent_material(piece.team, _current_theme_id)
	body_pivot.add_child(accent_inst)

	var crown_inst := MeshInstance3D.new()
	crown_inst.name = "CrownRingMesh"
	crown_inst.mesh = ChessMeshFactory.get_piece_crown_ring_mesh(kind)
	crown_inst.material_override = ChessMeshFactory.create_crown_ring_material(piece.team, _current_theme_id)
	crown_inst.visible = (_current_theme_id == ThemeManagerScript.THEME_ROYAL_GOLD or _current_theme_id == ThemeManagerScript.THEME_SCULPTED_BAROQUE)
	body_pivot.add_child(crown_inst)

	if piece.piece_id == _human_piece_id and not _human_piece_id.is_empty():
		var ring_mesh := TorusMesh.new()
		ring_mesh.inner_radius = 0.35
		ring_mesh.outer_radius = 0.42
		var ring_mat := StandardMaterial3D.new()
		ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring_mat.albedo_color = Color(0.32, 0.94, 0.98, 1.0)
		var ring_inst := MeshInstance3D.new()
		ring_inst.name = "SelectionRing"
		ring_inst.mesh = ring_mesh
		ring_inst.material_override = ring_mat
		ring_inst.position = Vector3(0.0, 0.015, 0.0)
		piece_root.add_child(ring_inst)

	_piece_nodes[piece.piece_id] = piece_root
	_piece_coords[piece.piece_id] = piece.coord


func _refresh_all_piece_theme_materials() -> void:
	for k_key in _king_nodes.keys():
		var k_node: Node3D = _king_nodes[k_key]
		if is_instance_valid(k_node):
			_apply_theme_to_piece_root(k_node, k_node)
	for pid in _piece_nodes.keys():
		var p_node: Node3D = _piece_nodes[pid]
		if is_instance_valid(p_node):
			var body: Node3D = p_node.get_node_or_null("PieceBody") as Node3D
			if body != null:
				_apply_theme_to_piece_root(p_node, body)
	for gp_c in _guard_pawn_nodes.keys():
		var gp_node: Node3D = _guard_pawn_nodes[gp_c]
		if is_instance_valid(gp_node):
			var gp_body: Node3D = gp_node.get_node_or_null("PieceBody") as Node3D
			if gp_body != null:
				_apply_theme_to_piece_root(gp_node, gp_body)


func _apply_theme_to_piece_root(meta_node: Node3D, mesh_parent: Node3D) -> void:
	var team: int = int(meta_node.get_meta("piece_team", GameTypes.Team.ALPHA))
	var kind: int = int(meta_node.get_meta("piece_kind", ChessMeshFactory.PieceKind.PAWN))
	var is_king: bool = bool(meta_node.get_meta("is_king", false))
	var main_inst := mesh_parent.get_node_or_null("MainMesh") as MeshInstance3D
	if main_inst != null:
		main_inst.mesh = ChessMeshFactory.get_piece_mesh(kind, _current_theme_id)
		main_inst.material_override = ChessMeshFactory.create_team_material(team, is_king, _current_theme_id)
	var accent_inst := mesh_parent.get_node_or_null("AccentMesh") as MeshInstance3D
	if accent_inst != null:
		accent_inst.material_override = ChessMeshFactory.create_accent_material(team, _current_theme_id)
	var crown_inst := mesh_parent.get_node_or_null("CrownRingMesh") as MeshInstance3D
	if crown_inst != null:
		crown_inst.material_override = ChessMeshFactory.create_crown_ring_material(team, _current_theme_id)
		crown_inst.visible = (_current_theme_id == ThemeManagerScript.THEME_ROYAL_GOLD or _current_theme_id == ThemeManagerScript.THEME_SCULPTED_BAROQUE)


func _animate_piece_move(node: Node3D, piece_id: String, from_coord: Vector2i, to_coord: Vector2i, is_knight: bool, is_bravo: bool = false) -> void:
	if _piece_tweens.has(piece_id):
		var old_tw: Tween = _piece_tweens[piece_id] as Tween
		if is_instance_valid(old_tw):
			old_tw.kill()
		_piece_tweens.erase(piece_id)
	var start_pos: Vector3 = grid_to_world(from_coord, _piece_base_y)
	var end_pos: Vector3 = grid_to_world(to_coord, _piece_base_y)
	node.visible = true
	node.scale = Vector3.ONE
	node.position = start_pos
	var body := node.get_node_or_null("PieceBody") as Node3D
	var base_yaw: float = PI if (is_bravo or node.name.contains("bravo")) else 0.0
	var move_dir: Vector3 = end_pos - start_pos
	move_dir.y = 0.0
	var lean_axis: Vector3 = Vector3.RIGHT
	if move_dir.length_squared() > 0.001:
		lean_axis = Vector3.UP.cross(move_dir.normalized()).normalized()

	var tw := create_tween()
	_active_move_tweens.append(tw)
	_piece_tweens[piece_id] = tw
	tw.tween_method(
		func(t: float) -> void:
			if not is_instance_valid(node):
				return
			node.visible = true
			var pos: Vector3 = start_pos.lerp(end_pos, t)
			var arc_sin: float = sin(t * PI)
			if is_knight:
				pos.y += 4.0 * t * (1.0 - t) * KNIGHT_JUMP_HEIGHT
			else:
				pos.y += arc_sin * 0.10
			node.position = pos
			if is_instance_valid(body):
				var tilt_angle: float = deg_to_rad(10.0 if is_knight else 6.0) * arc_sin
				body.transform.basis = Basis(lean_axis, tilt_angle) * Basis(Vector3.UP, base_yaw),
		0.0,
		1.0,
		MOVE_ANIM_DURATION
	).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN_OUT)

	tw.tween_callback(func() -> void:
		if is_instance_valid(node):
			node.visible = true
			node.position = end_pos
		if is_instance_valid(body):
			body.rotation = Vector3(0.0, base_yaw, 0.0)
		var sfx: Node = get_node_or_null("/root/SfxManager")
		if sfx != null and sfx.has_method("play_piece_place"):
			sfx.call("play_piece_place")
	)
	tw.tween_property(node, "scale", Vector3(1.06, 0.93, 1.06), 0.06)
	tw.tween_property(node, "scale", Vector3.ONE, 0.08)
	tw.finished.connect(func() -> void:
		_active_move_tweens.erase(tw)
		if _piece_tweens.get(piece_id, null) == tw:
			_piece_tweens.erase(piece_id)
		if is_instance_valid(node):
			node.visible = true
			node.position = end_pos
			node.scale = Vector3.ONE
	)


func has_active_move_animations() -> bool:
	for tw in _active_move_tweens:
		if is_instance_valid(tw) and tw.is_running():
			return true
	return false


func _role_to_mesh_kind(role: int) -> int:
	match role:
		GameTypes.PieceRole.KING:
			return ChessMeshFactory.PieceKind.KING
		GameTypes.PieceRole.KNIGHT:
			return ChessMeshFactory.PieceKind.KNIGHT
		GameTypes.PieceRole.ROOK:
			return ChessMeshFactory.PieceKind.ROOK
		GameTypes.PieceRole.BISHOP:
			return ChessMeshFactory.PieceKind.BISHOP
		GameTypes.PieceRole.QUEEN:
			return ChessMeshFactory.PieceKind.QUEEN
		_:
			return ChessMeshFactory.PieceKind.PAWN


func ensure_center_gold_ticks() -> void:
	if _markers_root == null:
		return
	var existing: Node = _markers_root.get_node_or_null("CenterGoldTicks")
	if existing != null:
		return
	var root := Node3D.new()
	root.name = "CenterGoldTicks"
	_markers_root.add_child(root)
	var gold_mat := StandardMaterial3D.new()
	gold_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gold_mat.albedo_color = Color(0.84, 0.68, 0.34, 0.72)
	gold_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for c: Vector2i in GameTypes.CENTER_CONTROL_COORDS:
		var tick_root := Node3D.new()
		tick_root.position = grid_to_world(c, 0.015)
		root.add_child(tick_root)
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var seg_a := MeshInstance3D.new()
				var ba := BoxMesh.new()
				ba.size = Vector3(0.14, 0.004, 0.018)
				seg_a.mesh = ba
				seg_a.material_override = gold_mat
				seg_a.position = Vector3(sx * 0.37, 0.0, sz * 0.43)
				tick_root.add_child(seg_a)
				var seg_b := MeshInstance3D.new()
				var bb := BoxMesh.new()
				bb.size = Vector3(0.018, 0.004, 0.14)
				seg_b.mesh = bb
				seg_b.material_override = gold_mat
				seg_b.position = Vector3(sx * 0.43, 0.0, sz * 0.37)
				tick_root.add_child(seg_b)


func set_checked_king_coord(coord: Vector2i) -> void:
	if _markers_root == null:
		return
	var old: Node = _markers_root.get_node_or_null("CheckedKingGlow")
	if old != null:
		old.queue_free()
	if not GameTypes.is_valid_coord(coord):
		return
	var glow := Node3D.new()
	glow.name = "CheckedKingGlow"
	glow.position = grid_to_world(coord, 0.020)
	_markers_root.add_child(glow)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.95, 0.18, 0.22, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_tile_border_frame(glow, Vector3.ZERO, 0.44, 0.075, 0.02, mat)


func _rebuild_shields_and_auras() -> void:
	for coord in _shield_nodes.keys():
		var old_s: Node3D = _shield_nodes[coord]
		if is_instance_valid(old_s):
			old_s.queue_free()
	_shield_nodes.clear()

	for pid in _streak_nodes.keys():
		var old_a: Node3D = _streak_nodes[pid]
		if is_instance_valid(old_a):
			old_a.queue_free()
	_streak_nodes.clear()

	for k_team in _king_shield_nodes.keys():
		var old_ks: Node3D = _king_shield_nodes[k_team]
		if is_instance_valid(old_ks):
			old_ks.queue_free()
	_king_shield_nodes.clear()

	if _board == null:
		return

	# King Recovery Shield domes (1-turn anti-spam)
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		if _board.is_king_shielded(team):
			var k_coord: Vector2i = _board.get_king_coord(team)
			if GameTypes.is_valid_coord(k_coord):
				var ks_root := Node3D.new()
				ks_root.name = "KingShield_%d" % team
				ks_root.position = grid_to_world(k_coord, 0.01)
				_markers_root.add_child(ks_root)
				var ks_dome := SphereMesh.new()
				ks_dome.is_hemisphere = true
				ks_dome.radius = 0.50
				ks_dome.height = 0.85
				var ks_mat := StandardMaterial3D.new()
				ks_mat.albedo_color = Color(0.95, 0.80, 0.28, 0.28)
				ks_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				ks_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				ks_mat.emission_enabled = true
				ks_mat.emission = Color(1.0, 0.82, 0.30, 1.0)
				ks_mat.emission_energy_multiplier = 0.85
				var ks_inst := MeshInstance3D.new()
				ks_inst.mesh = ks_dome
				ks_inst.material_override = ks_mat
				ks_root.add_child(ks_inst)
				_king_shield_nodes[team] = ks_root

	for y in range(GameTypes.BOARD_HEIGHT):
		for x in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = _board.get_tile(coord)
			if tile != null and tile.shield_turns > 0:
				var shield_root := Node3D.new()
				shield_root.name = "Shield_%d_%d" % [coord.x, coord.y]
				shield_root.position = grid_to_world(coord, 0.008)
				_markers_root.add_child(shield_root)

				var dome_mesh := SphereMesh.new()
				dome_mesh.is_hemisphere = true
				dome_mesh.radius = 0.46
				dome_mesh.height = 0.46
				var dome_mat := StandardMaterial3D.new()
				dome_mat.albedo_color = Color(0.18, 0.88, 1.0, 0.34)
				dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				dome_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
				dome_mat.emission_enabled = true
				dome_mat.emission = Color(0.15, 0.84, 1.0, 1.0)
				dome_mat.emission_energy_multiplier = 0.95
				var dome_inst := MeshInstance3D.new()
				dome_inst.mesh = dome_mesh
				dome_inst.material_override = dome_mat
				shield_root.add_child(dome_inst)

				var ring_mesh := TorusMesh.new()
				ring_mesh.inner_radius = 0.41
				ring_mesh.outer_radius = 0.47
				var ring_mat := StandardMaterial3D.new()
				ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
				ring_mat.albedo_color = Color(0.28, 0.96, 1.0, 0.95)
				ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				var ring_inst := MeshInstance3D.new()
				ring_inst.mesh = ring_mesh
				ring_inst.material_override = ring_mat
				ring_inst.position = Vector3(0.0, 0.01, 0.0)
				shield_root.add_child(ring_inst)

				_shield_nodes[coord] = shield_root

	for piece in _board._pieces.values():
		var streak: int = int(_player_streaks.get(piece.piece_id, 0))
		if streak >= GameTypes.HOT_STREAK_THRESHOLD:
			var aura_root := Node3D.new()
			aura_root.name = "StreakAura_%s" % piece.piece_id
			aura_root.position = grid_to_world(piece.coord, 0.014)
			_markers_root.add_child(aura_root)

			var aura_mesh := TorusMesh.new()
			aura_mesh.inner_radius = 0.38
			aura_mesh.outer_radius = 0.45
			var aura_mat := StandardMaterial3D.new()
			aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			aura_mat.albedo_color = Color(1.0, 0.78, 0.18, 1.0)
			var aura_inst := MeshInstance3D.new()
			aura_inst.mesh = aura_mesh
			aura_inst.material_override = aura_mat
			aura_root.add_child(aura_inst)

			var spark_mesh := BoxMesh.new()
			spark_mesh.size = Vector3(0.055, 0.055, 0.055)
			var spark_mat := StandardMaterial3D.new()
			spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			spark_mat.albedo_color = Color(1.0, 0.92, 0.42, 1.0)
			for si: int in range(3):
				var ang: float = float(si) * TAU / 3.0
				var spark_inst := MeshInstance3D.new()
				spark_inst.mesh = spark_mesh
				spark_inst.material_override = spark_mat
				spark_inst.position = Vector3(cos(ang) * 0.42, 0.04, sin(ang) * 0.42)
				spark_inst.rotation = Vector3(0.5, ang, 0.5)
				aura_root.add_child(spark_inst)

			_streak_nodes[piece.piece_id] = aura_root


func trigger_king_hit_effect(king_coord: Vector2i, duration: float = KING_HIT_SHAKE_DURATION) -> void:
	if not GameTypes.is_valid_coord(king_coord) or _fx_root == null:
		return
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 0.30
	ring_mesh.outer_radius = 0.42
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(1.0, 0.24, 0.16, 0.95)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(1.0, 0.22, 0.12, 1.0)
	ring_mat.emission_energy_multiplier = 1.4

	var ring_inst := MeshInstance3D.new()
	ring_inst.mesh = ring_mesh
	ring_inst.material_override = ring_mat
	ring_inst.position = grid_to_world(king_coord, 0.12)
	_fx_root.add_child(ring_inst)

	var gold_mesh := TorusMesh.new()
	gold_mesh.inner_radius = 0.22
	gold_mesh.outer_radius = 0.30
	var gold_mat := StandardMaterial3D.new()
	gold_mat.albedo_color = Color(1.0, 0.80, 0.24, 0.90)
	gold_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gold_mat.emission_enabled = true
	gold_mat.emission = Color(1.0, 0.78, 0.22, 1.0)
	gold_mat.emission_energy_multiplier = 1.2
	var gold_inst := MeshInstance3D.new()
	gold_inst.mesh = gold_mesh
	gold_inst.material_override = gold_mat
	gold_inst.position = grid_to_world(king_coord, 0.16)
	_fx_root.add_child(gold_inst)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring_inst, "scale", Vector3(2.8, 1.0, 2.8), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring_mat, "albedo_color:a", 0.0, duration)
	tw.tween_property(gold_inst, "scale", Vector3(2.2, 1.0, 2.2), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(gold_mat, "albedo_color:a", 0.0, duration)
	tw.finished.connect(func() -> void:
		if is_instance_valid(ring_inst):
			ring_inst.queue_free()
		if is_instance_valid(gold_inst):
			gold_inst.queue_free()
	)

	_trigger_camera_shake(duration, 0.24)


func trigger_hit_and_retreat_animation(piece_id: String, target_coord: Vector2i) -> void:
	if not is_inside_tree() or _board == null:
		return
	var p_node: Node3D = _piece_nodes.get(piece_id, null)
	var piece: BoardState.PieceState = _board.get_piece(piece_id)
	if p_node == null or not is_instance_valid(p_node) or piece == null or not GameTypes.is_valid_coord(target_coord):
		return
	if _piece_tweens.has(piece_id):
		var old_tw: Tween = _piece_tweens[piece_id] as Tween
		if is_instance_valid(old_tw):
			old_tw.kill()
		_piece_tweens.erase(piece_id)
	var home_pos: Vector3 = grid_to_world(piece.coord, _piece_base_y)
	var target_pos: Vector3 = grid_to_world(target_coord, _piece_base_y)
	var lunge_pos: Vector3 = home_pos.lerp(target_pos, 0.68)
	var is_knight: bool = piece.role == GameTypes.PieceRole.KNIGHT
	var tw := create_tween()
	_active_move_tweens.append(tw)
	_piece_tweens[piece_id] = tw
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(p_node):
			return
		var pos: Vector3 = home_pos.lerp(lunge_pos, t)
		if is_knight:
			pos.y += 4.0 * t * (1.0 - t) * (KNIGHT_JUMP_HEIGHT * 0.7)
		else:
			pos.y += sin(t * PI) * 0.14
		p_node.position = pos
	, 0.0, 1.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(p_node):
			return
		var pos: Vector3 = lunge_pos.lerp(home_pos, t)
		if is_knight:
			pos.y += 4.0 * t * (1.0 - t) * (KNIGHT_JUMP_HEIGHT * 0.5)
		else:
			pos.y += sin(t * PI) * 0.10
		p_node.position = pos
	, 0.0, 1.0, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.finished.connect(func() -> void:
		_active_move_tweens.erase(tw)
		if _piece_tweens.get(piece_id, null) == tw:
			_piece_tweens.erase(piece_id)
		if is_instance_valid(p_node):
			p_node.position = home_pos
	)


func _trigger_camera_shake(duration: float, intensity: float) -> void:
	if _camera == null:
		return
	if _camera_shake_tween != null and is_instance_valid(_camera_shake_tween):
		_camera_shake_tween.kill()
	_camera_shake_tween = create_tween()
	_camera_shake_tween.tween_method(
		func(t: float) -> void:
			var decay: float = 1.0 - t
			var sx: float = sin(t * 44.0) * intensity * decay
			var sy: float = cos(t * 38.0) * intensity * 0.65 * decay
			_camera_shake_offset = Vector3(sx, sy, 0.0)
			if _camera != null:
				_camera.position = _camera_base_pos + _camera_shake_offset,
		0.0,
		1.0,
		duration
	)
	_camera_shake_tween.finished.connect(func() -> void:
		_camera_shake_offset = Vector3.ZERO
		if _camera != null:
			_camera.position = _camera_base_pos
	)


func trigger_promotion_glow(coord: Vector2i, duration: float = PROMOTION_PILLAR_DURATION) -> void:
	if not GameTypes.is_valid_coord(coord) or _fx_root == null:
		return
	var pillar_mesh := CylinderMesh.new()
	pillar_mesh.top_radius = 0.26
	pillar_mesh.bottom_radius = 0.42
	pillar_mesh.height = 2.4
	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(1.0, 0.86, 0.30, 0.52)
	pillar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pillar_mat.emission_enabled = true
	pillar_mat.emission = Color(1.0, 0.82, 0.24, 1.0)
	pillar_mat.emission_energy_multiplier = 1.3

	var pillar_inst := MeshInstance3D.new()
	pillar_inst.mesh = pillar_mesh
	pillar_inst.material_override = pillar_mat
	pillar_inst.position = grid_to_world(coord, 0.6)
	_fx_root.add_child(pillar_inst)

	var base_ring_mesh := TorusMesh.new()
	base_ring_mesh.inner_radius = 0.34
	base_ring_mesh.outer_radius = 0.44
	var base_ring_mat := StandardMaterial3D.new()
	base_ring_mat.albedo_color = Color(1.0, 0.88, 0.32, 0.92)
	base_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	base_ring_mat.emission_enabled = true
	base_ring_mat.emission = Color(1.0, 0.84, 0.28, 1.0)
	base_ring_mat.emission_energy_multiplier = 1.2
	var base_ring_inst := MeshInstance3D.new()
	base_ring_inst.mesh = base_ring_mesh
	base_ring_inst.material_override = base_ring_mat
	base_ring_inst.position = grid_to_world(coord, 0.04)
	_fx_root.add_child(base_ring_inst)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(pillar_inst, "position:y", 1.8, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pillar_mat, "albedo_color:a", 0.0, duration)
	tw.tween_property(base_ring_inst, "scale", Vector3(1.9, 1.0, 1.9), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(base_ring_mat, "albedo_color:a", 0.0, duration)
	tw.finished.connect(func() -> void:
		if is_instance_valid(pillar_inst):
			pillar_inst.queue_free()
		if is_instance_valid(base_ring_inst):
			base_ring_inst.queue_free()
	)


func trigger_shield_pulse(coord: Vector2i, duration: float = 0.45) -> void:
	if not GameTypes.is_valid_coord(coord) or _fx_root == null:
		return
	var dome_mesh := SphereMesh.new()
	dome_mesh.is_hemisphere = true
	dome_mesh.radius = 0.48
	dome_mesh.height = 0.48
	var dome_mat := StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.24, 0.90, 1.0, 0.55)
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.emission_enabled = true
	dome_mat.emission = Color(0.20, 0.86, 1.0, 1.0)
	dome_mat.emission_energy_multiplier = 1.2
	var dome_inst := MeshInstance3D.new()
	dome_inst.mesh = dome_mesh
	dome_inst.material_override = dome_mat
	dome_inst.position = grid_to_world(coord, 0.008)
	_fx_root.add_child(dome_inst)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(dome_inst, "scale", Vector3(1.5, 1.5, 1.5), duration)
	tw.tween_property(dome_mat, "albedo_color:a", 0.0, duration)
	tw.finished.connect(func() -> void:
		if is_instance_valid(dome_inst):
			dome_inst.queue_free()
	)


func trigger_shield_break_effect(coord: Vector2i, duration: float = SHIELD_BREAK_DURATION) -> void:
	if not GameTypes.is_valid_coord(coord) or _fx_root == null:
		return
	_active_shield_breaks += 1
	var center_pos: Vector3 = grid_to_world(coord, 0.008)
	var dome_mesh := SphereMesh.new()
	dome_mesh.is_hemisphere = true
	dome_mesh.radius = 0.46
	dome_mesh.height = 0.46
	var dome_mat := StandardMaterial3D.new()
	dome_mat.albedo_color = Color(0.32, 0.92, 1.0, 0.70)
	dome_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dome_mat.emission_enabled = true
	dome_mat.emission = Color(0.65, 0.96, 1.0, 1.0)
	dome_mat.emission_energy_multiplier = 1.4

	var dome_inst := MeshInstance3D.new()
	dome_inst.mesh = dome_mesh
	dome_inst.material_override = dome_mat
	dome_inst.position = center_pos
	_fx_root.add_child(dome_inst)

	var shard_mesh := BoxMesh.new()
	shard_mesh.size = Vector3(0.09, 0.12, 0.03)
	var shard_nodes: Array[MeshInstance3D] = []
	var shard_mats: Array[StandardMaterial3D] = []
	for si: int in range(8):
		var ang: float = float(si) * TAU / 8.0
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(0.45, 0.96, 1.0, 0.92)
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.emission_enabled = true
		smat.emission = Color(0.35, 0.94, 1.0, 1.0)
		smat.emission_energy_multiplier = 1.3
		var sinst := MeshInstance3D.new()
		sinst.mesh = shard_mesh
		sinst.material_override = smat
		sinst.position = center_pos + Vector3(cos(ang) * 0.25, 0.22, sin(ang) * 0.25)
		sinst.rotation = Vector3(0.3, -ang, 0.4)
		_fx_root.add_child(sinst)
		shard_nodes.append(sinst)
		shard_mats.append(smat)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(dome_inst, "scale", Vector3(2.1, 1.8, 2.1), duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_property(dome_mat, "albedo_color:a", 0.0, duration)
	for si: int in range(shard_nodes.size()):
		var ang: float = float(si) * TAU / 8.0
		var sinst: MeshInstance3D = shard_nodes[si]
		var smat: StandardMaterial3D = shard_mats[si]
		var target_pos: Vector3 = center_pos + Vector3(cos(ang) * 0.95, 0.04, sin(ang) * 0.95)
		tw.tween_property(sinst, "position", target_pos, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(sinst, "rotation", Vector3(ang * 2.0, ang + 1.5, ang), duration)
		tw.tween_property(smat, "albedo_color:a", 0.0, duration)
	tw.finished.connect(func() -> void:
		_active_shield_breaks = maxi(0, _active_shield_breaks - 1)
		if is_instance_valid(dome_inst):
			dome_inst.queue_free()
		for sinst: MeshInstance3D in shard_nodes:
			if is_instance_valid(sinst):
				sinst.queue_free()
	)


func is_shield_break_active() -> bool:
	return _active_shield_breaks > 0


func screen_point_to_board_world(screen_pos: Vector2) -> Vector3:
	if _camera == null or _viewport == null:
		return Vector3.ZERO
	var vp_pos: Vector2 = _control_to_viewport_pos(screen_pos)
	var ray_origin: Vector3 = _camera.project_ray_origin(vp_pos)
	var ray_dir: Vector3 = _camera.project_ray_normal(vp_pos)
	if absf(ray_dir.y) < 0.0001:
		return Vector3.ZERO
	var t: float = (_piece_base_y - ray_origin.y) / ray_dir.y
	if t <= 0.0:
		return Vector3.ZERO
	return ray_origin + ray_dir * t


func is_piece_dragging() -> bool:
	return _is_piece_dragging


func begin_piece_drag(piece_id: String) -> bool:
	if not _interactive or _board == null or piece_id.is_empty():
		return false
	var piece: BoardState.PieceState = _board.get_piece(piece_id)
	if piece == null or not piece.alive:
		return false
	if _board.is_fide_mode():
		if piece.team != _controlled_team:
			return false
		if _selected_from_coord != piece.coord:
			select_piece_at(piece.coord)
	elif piece_id != _human_piece_id:
		return false
	_is_piece_dragging = true
	_drag_piece_id = piece_id
	_drag_origin_coord = piece.coord
	_drag_hover_coord = piece.coord
	_selected_piece_id = piece_id
	_show_valid_moves = true
	return true


func update_piece_drag_world(world_pos: Vector3, hover_coord: Vector2i) -> void:
	if not _is_piece_dragging or _drag_piece_id.is_empty():
		return
	var p_node: Node3D = _piece_nodes.get(_drag_piece_id, null)
	if p_node != null and is_instance_valid(p_node):
		p_node.position = Vector3(world_pos.x, _piece_base_y + DRAG_LIFT_HEIGHT, world_pos.z)
	if GameTypes.is_valid_coord(hover_coord) and hover_coord in _valid_moves:
		_drag_hover_coord = hover_coord
		set_hovered_coord(hover_coord)
	else:
		_drag_hover_coord = Vector2i(-1, -1)


func end_piece_drag(drop_coord: Vector2i) -> Dictionary:
	var piece_id: String = _drag_piece_id
	var origin: Vector2i = _drag_origin_coord
	_is_piece_dragging = false
	_drag_piece_id = ""
	_drag_candidate_piece_id = ""
	_drag_hover_coord = Vector2i(-1, -1)

	var p_node: Node3D = _piece_nodes.get(piece_id, null)
	if _piece_tweens.has(piece_id):
		var old_tw: Tween = _piece_tweens[piece_id] as Tween
		if is_instance_valid(old_tw):
			old_tw.kill()
		_piece_tweens.erase(piece_id)
	if GameTypes.is_valid_coord(drop_coord) and drop_coord in _valid_moves:
		if p_node != null and is_instance_valid(p_node) and GameTypes.is_valid_coord(origin):
			p_node.visible = true
			var origin_pos: Vector3 = grid_to_world(origin, _piece_base_y)
			var tw: Tween = create_tween()
			_piece_tweens[piece_id] = tw
			tw.tween_property(p_node, "position", origin_pos, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.finished.connect(func() -> void:
				if _piece_tweens.get(piece_id, null) == tw:
					_piece_tweens.erase(piece_id)
				if is_instance_valid(p_node):
					p_node.visible = true
					p_node.position = origin_pos
			)
		if _board != null and _board.is_fide_mode():
			clear_piece_selection()
			chess_move_selected.emit(origin, drop_coord)
		elif _selectable_team != GameTypes.Team.NONE:
			team_vote_selected.emit(piece_id, drop_coord)
		else:
			move_selected.emit(piece_id, drop_coord)
		return {"accepted": true, "coord": drop_coord}

	if p_node != null and is_instance_valid(p_node) and GameTypes.is_valid_coord(origin):
		p_node.visible = true
		var home_pos: Vector3 = grid_to_world(origin, _piece_base_y)
		var tw_back: Tween = create_tween()
		_piece_tweens[piece_id] = tw_back
		tw_back.tween_property(p_node, "position", home_pos, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw_back.finished.connect(func() -> void:
			if _piece_tweens.get(piece_id, null) == tw_back:
				_piece_tweens.erase(piece_id)
			if is_instance_valid(p_node):
				p_node.visible = true
				p_node.position = home_pos
		)
	return {"accepted": false, "returned_to": origin}


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _is_orbit_dragging:
			var delta_m: Vector2 = mm.position - _last_orbit_mouse
			_last_orbit_mouse = mm.position
			set_camera_orbit(_orbit_yaw_deg - delta_m.x * 0.18, _orbit_pitch_deg + delta_m.y * 0.16)
			return
		if not _drag_candidate_piece_id.is_empty() and not _is_piece_dragging:
			if (mm.position - _drag_start_mouse).length() > DRAG_THRESHOLD_PX:
				begin_piece_drag(_drag_candidate_piece_id)
		if _is_piece_dragging:
			var world_pt: Vector3 = screen_point_to_board_world(mm.position)
			var hover_c: Vector2i = screen_point_to_grid(mm.position)
			update_piece_drag_world(world_pt, hover_c)
			return
		var hover_coord: Vector2i = screen_point_to_grid(mm.position)
		if hover_coord != _hovered_coord:
			set_hovered_coord(hover_coord)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			if mb.double_click and mb.pressed:
				reset_camera_orbit()
				return
			_is_orbit_dragging = mb.pressed
			_last_orbit_mouse = mb.position
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var clicked: Vector2i = screen_point_to_grid(mb.position)
				if _interactive and _board != null and GameTypes.is_valid_coord(clicked):
					var p_at: BoardState.PieceState = _board.get_piece_at(clicked)
					if _board.is_fide_mode():
						if GameTypes.is_valid_coord(_selected_from_coord) and clicked in _valid_moves:
							var from_c: Vector2i = _selected_from_coord
							clear_piece_selection()
							chess_move_selected.emit(from_c, clicked)
							return
						if p_at != null and p_at.alive and p_at.team == _controlled_team:
							select_piece_at(clicked)
							_drag_candidate_piece_id = p_at.piece_id
							_drag_start_mouse = mb.position
							_drag_origin_coord = clicked
							var sfx: Node = get_node_or_null("/root/SfxManager")
							if sfx != null and sfx.has_method("play_tile_select"):
								sfx.call("play_tile_select")
							return
						clear_piece_selection()
						return
					if p_at != null and p_at.piece_id == _human_piece_id:
						_drag_candidate_piece_id = p_at.piece_id
						_drag_start_mouse = mb.position
						_drag_origin_coord = clicked
						return
					_drag_candidate_piece_id = ""
					_handle_coord_pressed(clicked)
			else:
				if _is_piece_dragging:
					var drop_c: Vector2i = screen_point_to_grid(mb.position)
					end_piece_drag(drop_c)
					return
				if not _drag_candidate_piece_id.is_empty():
					var orig_c: Vector2i = _drag_origin_coord
					_drag_candidate_piece_id = ""
					if _board != null and _board.is_fide_mode():
						return
					if GameTypes.is_valid_coord(orig_c):
						_handle_coord_pressed(orig_c)


func _handle_coord_pressed(coord: Vector2i) -> void:
	if not _interactive or _board == null:
		return
	if _board.is_fide_mode():
		if GameTypes.is_valid_coord(_selected_from_coord) and coord in _valid_moves:
			var from_c: Vector2i = _selected_from_coord
			clear_piece_selection()
			chess_move_selected.emit(from_c, coord)
			return
		select_piece_at(coord)
		return
	_selected_piece_id = _human_piece_id

	if _king_escape_mode and coord in _king_escape_moves:
		king_escape_selected.emit(coord)
		return

	var human_piece: BoardState.PieceState = _board.get_piece(_human_piece_id)
	if human_piece != null and coord == _board.get_king_coord(human_piece.team):
		king_clicked.emit(human_piece.team)
		return

	if human_piece != null and coord == human_piece.coord:
		clear_king_escape_moves()
		_show_valid_moves = not _show_valid_moves
		piece_clicked.emit(_human_piece_id)
		return

	if _show_valid_moves and coord in _valid_moves:
		move_selected.emit(_human_piece_id, coord)
		return

	var clicked_piece: BoardState.PieceState = _board.get_piece_at(coord)
	if clicked_piece != null and clicked_piece.piece_id != _human_piece_id:
		invalid_piece_tapped.emit(clicked_piece.piece_id, coord)
		return

	var clicked_tile: BoardTile = _board.get_tile(coord)
	if clicked_tile != null and clicked_tile.is_king_base():
		var king_id: String = "king_alpha" if clicked_tile.owner_team == GameTypes.Team.ALPHA else "king_bravo"
		invalid_piece_tapped.emit(king_id, coord)


func _on_overlay_draw() -> void:
	if _overlay_2d == null or _camera == null or _board == null:
		return
	var font: Font = ThemeDB.fallback_font
	if font == null:
		return

	# Whisper-subtle engraved corner marks (no raw TAR/COG/BIL/KUL/SPR uppercase text)
	var corner_sign: float = -1.0 if _flipped_perspective else 1.0
	for y in range(GameTypes.BOARD_HEIGHT):
		for x in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			if _board.get_piece_at(coord) != null or _board.has_guard_pawn(coord):
				continue
			if coord in _valid_moves or coord in _king_escape_moves:
				continue
			var tile: BoardTile = _board.get_tile(coord)
			if tile == null or tile.is_king_base() or tile.is_power_star():
				continue
			if GameTypes.get_base_color_type(coord) != GameTypes.TileType.WHITE:
				continue
			if tile.category.is_empty():
				continue
			var world_pt := grid_to_world(coord, 0.005) + Vector3(0.28 * corner_sign, 0.0, 0.30 * corner_sign)
			if _camera.is_position_behind(world_pt):
				continue
			var screen_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(world_pt))
			_draw_engraved_category_mark(_overlay_2d, screen_pt, tile.category)

	# 8x8 Coordinate Labels (a-h files, 1-8 ranks) along the matte brass rim
	if _show_coordinates:
		var label_col := Color(0.88, 0.78, 0.56, 0.76)
		var coord_font: Font = UiStyle.get_body_semibold_font() if UiStyle.get_body_semibold_font() != null else font
		var rank_z_edge: float = (_board_min_z - 0.34) if _flipped_perspective else (_board_max_z + 0.34)
		var file_x_edge: float = (_board_max_x + 0.34) if _flipped_perspective else (_board_min_x - 0.34)
		for x in range(GameTypes.BOARD_WIDTH):
			var fc := Vector2i(x, (GameTypes.BOARD_HEIGHT - 1) if _flipped_perspective else 0)
			var f_world: Vector3 = grid_to_world(fc, 0.025)
			f_world.z = rank_z_edge
			if not _camera.is_position_behind(f_world):
				var f_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(f_world))
				_overlay_2d.draw_string(coord_font, f_pt + Vector2(-4.0, 4.0), char(97 + x), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, label_col)
		for y in range(GameTypes.BOARD_HEIGHT):
			var rc := Vector2i((GameTypes.BOARD_WIDTH - 1) if _flipped_perspective else 0, y)
			var r_world: Vector3 = grid_to_world(rc, 0.025)
			r_world.x = file_x_edge
			if not _camera.is_position_behind(r_world):
				var r_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(r_world))
				_overlay_2d.draw_string(coord_font, r_pt + Vector2(-4.0, 4.0), str(y + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, label_col)

	# King HP badges (4/4) + Recovery Shield badge (legacy non-FIDE mode only)
	if not _board.is_fide_mode():
		for k_team in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			var k_coord: Vector2i = _board.get_king_coord(k_team)
			var k_tile: BoardTile = _board.get_tile(k_coord)
			var k_hp: int = k_tile.king_hp if k_tile != null else GameTypes.KING_INITIAL_HP
			var world_top := grid_to_world(k_coord, 1.28)
			if not _camera.is_position_behind(world_top):
				var screen_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(world_top))
				var hp_text: String = "%d/%d" % [k_hp, GameTypes.KING_MAX_HP]
				var k_sh: int = _board.get_king_shield_turns(k_team)
				if k_sh > 0:
					hp_text += " • K%d" % k_sh
				var hp_bg: Color = Color(0.10, 0.24, 0.52, 0.90) if k_team == GameTypes.Team.ALPHA else Color(0.52, 0.12, 0.18, 0.90)
				_draw_badge(_overlay_2d, font, screen_pt + Vector2(0.0, -8.0), hp_text, 13, Color.WHITE, hp_bg)

	# Piece badges: SEN/YOU/ВЫ (legacy non-FIDE), x3+ streak
	for piece in _board._pieces.values():
		var world_top: Vector3 = grid_to_world(piece.coord, (_piece_base_y - _board_top_y) + 0.98)
		if _is_piece_dragging and piece.piece_id == _drag_piece_id and _piece_nodes.has(piece.piece_id):
			var drag_node: Node3D = _piece_nodes[piece.piece_id]
			if is_instance_valid(drag_node):
				world_top = drag_node.position + Vector3(0.0, 0.98, 0.0)
		if _camera.is_position_behind(world_top):
			continue
		var screen_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(world_top))
		if not _board.is_fide_mode() and piece.piece_id == _human_piece_id and not _human_piece_id.is_empty():
			_draw_badge(_overlay_2d, font, screen_pt + Vector2(0.0, -8.0), TranslationServer.translate("BOARD_BADGE_YOU"), 11, Color(0.15, 0.96, 1.0, 1.0), Color(0.06, 0.12, 0.18, 0.88))
		var streak: int = int(_player_streaks.get(piece.piece_id, 0))
		if streak >= GameTypes.HOT_STREAK_THRESHOLD:
			_draw_badge(_overlay_2d, font, screen_pt + Vector2(0.0, -26.0), "x%d" % streak, 11, Color(1.0, 0.86, 0.24, 1.0), Color(0.18, 0.12, 0.04, 0.90))

	# S1 shield labels
	for y in range(GameTypes.BOARD_HEIGHT):
		for x in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = _board.get_tile(coord)
			if tile != null and tile.shield_turns > 0:
				var world_pt := grid_to_world(coord, 0.78)
				if not _camera.is_position_behind(world_pt):
					var screen_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(world_pt))
					_draw_badge(_overlay_2d, font, screen_pt, "S%d" % tile.shield_turns, 11, Color(0.75, 0.98, 1.0, 1.0), Color(0.05, 0.22, 0.30, 0.90))

	# Team vote pins (+1, +2)
	var grouped := get_grouped_vote_pins()
	for entry in grouped:
		var coord: Vector2i = entry["coord"]
		var cnt: int = int(entry["count"])
		var world_pt := grid_to_world(coord, 0.20)
		if not _camera.is_position_behind(world_pt):
			var screen_pt: Vector2 = _viewport_to_control_pos(_camera.unproject_position(world_pt))
			_draw_badge(_overlay_2d, font, screen_pt + Vector2(14.0, -14.0), "+%d" % cnt, 12, Color(0.20, 1.0, 0.62, 1.0), Color(0.05, 0.20, 0.12, 0.90))

	# Obsidian-Gold Hover Tile Card
	if GameTypes.is_valid_coord(_hovered_coord) and _hover_card_alpha > 0.02:
		var h_tile: BoardTile = _board.get_tile(_hovered_coord)
		if h_tile != null:
			var info_text: String = _build_hover_card_text(_hovered_coord)
			_last_hover_card_text = info_text
			var cat_for_icon: String = "chess" if (h_tile.is_king_base() or GameTypes.get_base_color_type(_hovered_coord) == GameTypes.TileType.BLACK) else h_tile.category
			var card_icon: Texture2D = UiStyle.get_category_icon(cat_for_icon)
			_draw_obsidian_tile_card(_overlay_2d, UiStyle.get_body_semibold_font(), Vector2(size.x * 0.5, 56.0), info_text, card_icon, _hover_card_alpha)


func _build_hover_card_text(coord: Vector2i) -> String:
	var h_tile: BoardTile = _board.get_tile(coord) if _board != null else null
	if h_tile == null:
		return ""
	var coord_lbl: String = "%s%d" % [char(97 + coord.x), coord.y + 1]
	if _board.is_fide_mode():
		var info_fide: String = coord_lbl
		var p_here: BoardState.PieceState = _board.get_piece_at(coord)
		if p_here != null and p_here.alive:
			var t_lbl: String = TranslationServer.translate("TEAM_ALPHA" if p_here.team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
			var r_lbl: String = GameTypes.translate_piece_role(p_here.role)
			info_fide = "%s • %s %s" % [coord_lbl, t_lbl, r_lbl]
		if GameTypes.is_center_auction_square(coord):
			info_fide += " • %s" % TranslationServer.translate("TILE_CENTER_AUCTION_ZONE")
		return info_fide
	var info_text: String = coord_lbl
	if h_tile.is_king_base():
		var team_str: String = TranslationServer.translate("TEAM_ALPHA" if h_tile.owner_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		var king_fmt: String = TranslationServer.translate("TILE_CARD_KING_FMT")
		if king_fmt == "TILE_CARD_KING_FMT":
			info_text = "%s • %s (%d/%d)" % [coord_lbl, team_str, h_tile.king_hp, GameTypes.KING_MAX_HP]
		else:
			info_text = "%s • %s" % [coord_lbl, king_fmt % [team_str, h_tile.king_hp, GameTypes.KING_MAX_HP]]
		var k_sh_h: int = _board.get_king_shield_turns(h_tile.owner_team)
		if k_sh_h > 0:
			info_text += " • %s" % (TranslationServer.translate("KING_SHIELD_STATUS_FMT") % k_sh_h)
	elif _board.has_guard_pawn(coord):
		var g_team: int = _board.get_guard_pawn_team(coord)
		var g_team_str: String = TranslationServer.translate("TEAM_ALPHA" if g_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		var gp_fmt: String = TranslationServer.translate("TILE_CARD_GUARD_PAWN_FMT")
		info_text = "%s • %s" % [coord_lbl, (gp_fmt % g_team_str) if gp_fmt != "TILE_CARD_GUARD_PAWN_FMT" else ("%s Muhafız Piyon" % g_team_str)]
	elif h_tile.is_power_star():
		var cat_lbl: String = _category_full_name(h_tile.category)
		var star_lbl: String = TranslationServer.translate("TILE_CARD_POWER_STAR")
		if star_lbl == "TILE_CARD_POWER_STAR":
			star_lbl = "[3*] 3 Yıldız"
		info_text = "%s • %s • %s" % [coord_lbl, cat_lbl, star_lbl] if not cat_lbl.is_empty() else "%s • %s" % [coord_lbl, star_lbl]
	elif GameTypes.is_center_2_star_coord(coord):
		var c2_lbl: String = TranslationServer.translate("TILE_CARD_CENTER_2STAR")
		if c2_lbl == "TILE_CARD_CENTER_2STAR":
			c2_lbl = "[2*] Merkez"
		var cat_lbl_c: String = _category_full_name(h_tile.category)
		info_text = "%s • %s • %s" % [coord_lbl, cat_lbl_c, c2_lbl] if not cat_lbl_c.is_empty() else "%s • %s" % [coord_lbl, c2_lbl]
	elif GameTypes.get_base_color_type(coord) == GameTypes.TileType.BLACK:
		var chess_lbl: String = TranslationServer.translate("TILE_CARD_CHESS_TACTIC")
		if chess_lbl == "TILE_CARD_CHESS_TACTIC":
			chess_lbl = "Satranç Taktiği"
		info_text = "%s • %s" % [coord_lbl, chess_lbl]
	else:
		var cat_lbl2: String = _category_full_name(h_tile.category)
		info_text = coord_lbl if cat_lbl2.is_empty() else "%s • %s" % [coord_lbl, cat_lbl2]
	if h_tile.shield_turns > 0:
		info_text += " • S%d" % h_tile.shield_turns
	return info_text


func _draw_obsidian_tile_card(canvas: Control, font: Font, center: Vector2, text: String, icon_tex: Texture2D, alpha: float) -> void:
	var f_sz: int = 12
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz)
	var icon_w: float = 18.0 if icon_tex != null else 0.0
	var pad := Vector2(11.0, 5.0)
	var rect_size := Vector2(text_size.x + icon_w + pad.x * 2.0, text_size.y + pad.y * 2.0)
	var rect := Rect2(center - rect_size * 0.5, rect_size)
	var bg := Color(0.082, 0.072, 0.058, 0.92 * alpha)
	var gold := Color(0.82, 0.67, 0.35, 0.78 * alpha)
	canvas.draw_rect(rect, bg, true)
	canvas.draw_line(rect.position + Vector2(3, 1), Vector2(rect.end.x - 3, rect.position.y + 1), Color(0.95, 0.87, 0.69, 0.25 * alpha), 1.0, false)
	canvas.draw_rect(rect, gold, false, 1.0)
	var cursor_x: float = rect.position.x + pad.x
	if icon_tex != null:
		var icon_pos := Vector2(cursor_x, rect.position.y + (rect_size.y - 14.0) * 0.5)
		canvas.draw_texture_rect(icon_tex, Rect2(icon_pos, Vector2(14.0, 14.0)), false, Color(1.0, 1.0, 1.0, alpha))
		cursor_x += icon_w
	canvas.draw_string(font, Vector2(cursor_x, rect.position.y + rect_size.y - pad.y - 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, f_sz, Color(0.95, 0.93, 0.88, alpha))


func _draw_engraved_category_mark(canvas: Control, center: Vector2, cat_id: String) -> void:
	var c := Color(0.18, 0.16, 0.13, 0.25)
	var r: float = 4.2
	match cat_id.strip_edges().to_lower():
		"history":
			canvas.draw_line(center + Vector2(-r, r * 0.6), center + Vector2(r, r * 0.6), c, 1.2, true)
			canvas.draw_line(center + Vector2(-r, -r * 0.4), center + Vector2(0, -r), c, 1.1, true)
			canvas.draw_line(center + Vector2(0, -r), center + Vector2(r, -r * 0.4), c, 1.1, true)
		"geography":
			canvas.draw_arc(center, r * 0.85, 0.0, TAU, 12, c, 1.0, true)
			canvas.draw_line(center + Vector2(0, -r * 0.85), center + Vector2(0, r * 0.85), c, 0.9, true)
		"science":
			canvas.draw_circle(center, 1.3, c)
			canvas.draw_arc(center, r * 0.85, 0.2, PI - 0.2, 10, c, 0.9, true)
		"culture":
			canvas.draw_arc(center + Vector2(0, -1.0), r * 0.72, 0.0, PI, 10, c, 1.1, true)
			canvas.draw_line(center + Vector2(-r * 0.5, r * 0.7), center + Vector2(r * 0.5, r * 0.7), c, 1.0, true)
		"sports":
			var pts := PackedVector2Array([
				center + Vector2(0, -r * 0.8),
				center + Vector2(r * 0.75, 0),
				center + Vector2(0, r * 0.8),
				center + Vector2(-r * 0.75, 0),
			])
			canvas.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), c, 1.0, true)
		_:
			canvas.draw_circle(center, 1.6, c)


func _draw_badge(canvas: Control, font: Font, center: Vector2, text: String, font_size: int, text_color: Color, bg_color: Color) -> void:
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var pad := Vector2(6.0, 3.0)
	var rect_size := text_size + pad * 2.0
	var rect := Rect2(center - rect_size * 0.5, rect_size)
	canvas.draw_rect(rect, bg_color, true)
	canvas.draw_string(font, Vector2(rect.position.x + pad.x, rect.position.y + rect_size.y - pad.y - 2.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)


func _category_short_code(cat_id: String) -> String:
	var key := "CAT_SHORT_%s" % cat_id.to_upper()
	var tr: String = TranslationServer.translate(key)
	if not tr.is_empty() and tr != key:
		return tr
	match cat_id:
		"history":
			return "TAR"
		"geography":
			return "COG"
		"science":
			return "BIL"
		"culture":
			return "KUL"
		"sports":
			return "SPR"
		_:
			return ""


func _category_full_name(cat_id: String) -> String:
	if cat_id.is_empty():
		return ""
	var key := "CAT_%s" % cat_id.to_upper()
	var tr: String = TranslationServer.translate(key)
	if not tr.is_empty() and tr != key:
		return tr
	return cat_id.capitalize()
