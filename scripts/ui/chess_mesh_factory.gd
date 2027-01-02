class_name ChessMeshFactory
extends RefCounted

enum PieceKind {
	KNIGHT = 0,
	ROOK = 1,
	BISHOP = 2,
	QUEEN = 3,
	PAWN = 4,
	KING = 5,
}

const PIECE_GLB_PATHS: Dictionary = {
	PieceKind.PAWN: "res://assets/3d/pieces/pawn.glb",
	PieceKind.ROOK: "res://assets/3d/pieces/rook.glb",
	PieceKind.KNIGHT: "res://assets/3d/pieces/knight.glb",
	PieceKind.BISHOP: "res://assets/3d/pieces/bishop.glb",
	PieceKind.QUEEN: "res://assets/3d/pieces/queen.glb",
	PieceKind.KING: "res://assets/3d/pieces/king.glb",
}

const PRELOADED_PIECE_SCENES: Dictionary = {
	PieceKind.PAWN: preload("res://assets/3d/pieces/pawn.glb"),
	PieceKind.ROOK: preload("res://assets/3d/pieces/rook.glb"),
	PieceKind.KNIGHT: preload("res://assets/3d/pieces/knight.glb"),
	PieceKind.BISHOP: preload("res://assets/3d/pieces/bishop.glb"),
	PieceKind.QUEEN: preload("res://assets/3d/pieces/queen.glb"),
	PieceKind.KING: preload("res://assets/3d/pieces/king.glb"),
}

const BAROQUE_PIECE_PATHS: Dictionary = {
	PieceKind.PAWN: "res://assets/3d/themes/sculpted_baroque/pawn.glb",
	PieceKind.ROOK: "res://assets/3d/themes/sculpted_baroque/rook.glb",
	PieceKind.KNIGHT: "res://assets/3d/themes/sculpted_baroque/knight.glb",
	PieceKind.BISHOP: "res://assets/3d/themes/sculpted_baroque/bishop.glb",
	PieceKind.QUEEN: "res://assets/3d/themes/sculpted_baroque/queen.glb",
	PieceKind.KING: "res://assets/3d/themes/sculpted_baroque/king.glb",
}

const BAROQUE_PIECE_SCENES: Dictionary = {
	PieceKind.PAWN: preload("res://assets/3d/themes/sculpted_baroque/pawn.glb"),
	PieceKind.ROOK: preload("res://assets/3d/themes/sculpted_baroque/rook.glb"),
	PieceKind.KNIGHT: preload("res://assets/3d/themes/sculpted_baroque/knight.glb"),
	PieceKind.BISHOP: preload("res://assets/3d/themes/sculpted_baroque/bishop.glb"),
	PieceKind.QUEEN: preload("res://assets/3d/themes/sculpted_baroque/queen.glb"),
	PieceKind.KING: preload("res://assets/3d/themes/sculpted_baroque/king.glb"),
}

static var _mesh_cache: Dictionary = {}
static var _imported_flags: Dictionary = {}
static var _baroque_mesh_cache: Dictionary = {}
static var _baroque_imported_flags: Dictionary = {}
static var _accent_mesh_cache: Dictionary = {}
static var _crown_ring_mesh_cache: Dictionary = {}
static var _star_mesh: ArrayMesh = null


static func clear_cache() -> void:
	_mesh_cache.clear()
	_imported_flags.clear()
	_baroque_mesh_cache.clear()
	_baroque_imported_flags.clear()
	_accent_mesh_cache.clear()
	_crown_ring_mesh_cache.clear()
	_star_mesh = null


static func get_all_piece_kinds() -> Array[int]:
	return [
		PieceKind.PAWN,
		PieceKind.ROOK,
		PieceKind.KNIGHT,
		PieceKind.BISHOP,
		PieceKind.QUEEN,
		PieceKind.KING,
	]


static func get_piece_mesh(kind: int, theme_id: String = "royal_gold") -> ArrayMesh:
	if theme_id == "sculpted_baroque":
		if _baroque_mesh_cache.has(kind):
			return _baroque_mesh_cache[kind]
		var baroque_mesh: ArrayMesh = _load_glb_piece_mesh(kind, BAROQUE_PIECE_SCENES, BAROQUE_PIECE_PATHS)
		if baroque_mesh != null and baroque_mesh.get_surface_count() > 0:
			_baroque_mesh_cache[kind] = baroque_mesh
			_baroque_imported_flags[kind] = true
			return baroque_mesh

	if _mesh_cache.has(kind):
		return _mesh_cache[kind]

	var glb_mesh: ArrayMesh = _load_glb_piece_mesh(kind, PRELOADED_PIECE_SCENES, PIECE_GLB_PATHS)
	if glb_mesh != null and glb_mesh.get_surface_count() > 0:
		_mesh_cache[kind] = glb_mesh
		_imported_flags[kind] = true
		return glb_mesh

	var fallback_mesh: ArrayMesh = _build_fallback_mesh(kind)
	_mesh_cache[kind] = fallback_mesh
	_imported_flags[kind] = false
	return fallback_mesh


static func is_using_imported_glb(kind: int) -> bool:
	if not _mesh_cache.has(kind):
		get_piece_mesh(kind)
	return bool(_imported_flags.get(kind, false))


static func is_using_baroque_glb(kind: int) -> bool:
	if not _baroque_mesh_cache.has(kind):
		get_piece_mesh(kind, "sculpted_baroque")
	return bool(_baroque_imported_flags.get(kind, false))


static func get_piece_vertex_count(kind: int, theme_id: String = "royal_gold") -> int:
	var mesh: ArrayMesh = get_piece_mesh(kind, theme_id)
	if mesh == null or mesh.get_surface_count() <= 0:
		return 0
	return mesh.surface_get_array_len(0)


static func _load_glb_piece_mesh(kind: int, scenes: Dictionary, paths: Dictionary) -> ArrayMesh:
	var packed: PackedScene = scenes.get(kind, null) as PackedScene
	if packed == null:
		var path: String = str(paths.get(kind, ""))
		if path.is_empty() or not ResourceLoader.exists(path):
			return null
		packed = ResourceLoader.load(path) as PackedScene
	if packed == null:
		return null
	var root_node: Node = packed.instantiate()
	if root_node == null:
		return null
	var found_mesh: Mesh = _find_first_mesh_recursive(root_node)
	root_node.free()
	if found_mesh == null:
		return null
	if found_mesh is ArrayMesh:
		return found_mesh as ArrayMesh
	var st := SurfaceTool.new()
	for s_idx in range(found_mesh.get_surface_count()):
		st.append_from(found_mesh, s_idx, Transform3D.IDENTITY)
	return st.commit()


static func _find_first_mesh_recursive(node: Node) -> Mesh:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			return mi.mesh
	for child in node.get_children():
		var m := _find_first_mesh_recursive(child)
		if m != null:
			return m
	return null


static func get_piece_accent_mesh(kind: int) -> ArrayMesh:
	if _accent_mesh_cache.has(kind):
		return _accent_mesh_cache[kind]

	# Sleek metallic base collar ring that hugs the Staunton base cleanly without clipping
	var radius: float = 0.295
	match kind:
		PieceKind.PAWN:
			radius = 0.255
		PieceKind.ROOK, PieceKind.KNIGHT, PieceKind.BISHOP:
			radius = 0.295
		PieceKind.QUEEN, PieceKind.KING:
			radius = 0.335

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe_profile(st, [
		Vector2(0.0, 0.005),
		Vector2(radius, 0.005),
		Vector2(radius + 0.007, 0.015),
		Vector2(radius, 0.025),
		Vector2(0.0, 0.025),
	], 28)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_accent_mesh_cache[kind] = mesh
	return mesh


static func get_piece_crown_ring_mesh(kind: int) -> ArrayMesh:
	if _crown_ring_mesh_cache.has(kind):
		return _crown_ring_mesh_cache[kind]

	# Upper neck/collar gold ring for the Royal Gold theme
	var r: float = 0.145
	var y_mid: float = 0.48
	match kind:
		PieceKind.PAWN:
			r = 0.120
			y_mid = 0.36
		PieceKind.ROOK:
			r = 0.150
			y_mid = 0.46
		PieceKind.KNIGHT:
			r = 0.145
			y_mid = 0.44
		PieceKind.BISHOP:
			r = 0.135
			y_mid = 0.50
		PieceKind.QUEEN:
			r = 0.160
			y_mid = 0.58
		PieceKind.KING:
			r = 0.170
			y_mid = 0.64

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_lathe_profile(st, [
		Vector2(0.0, y_mid - 0.016),
		Vector2(r, y_mid - 0.016),
		Vector2(r + 0.014, y_mid),
		Vector2(r, y_mid + 0.016),
		Vector2(0.0, y_mid + 0.016),
	], 24)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_crown_ring_mesh_cache[kind] = mesh
	return mesh


static func get_star_mesh(outer_radius: float = 0.24, inner_radius: float = 0.105, thickness: float = 0.028) -> ArrayMesh:
	if _star_mesh != null:
		return _star_mesh

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pts: Array[Vector2] = []
	for i in range(10):
		var angle: float = -PI * 0.5 + float(i) * (PI / 5.0)
		var r: float = outer_radius if (i % 2 == 0) else inner_radius
		pts.append(Vector2(cos(angle) * r, sin(angle) * r))

	var top_center := Vector3(0.0, thickness, 0.0)
	var bot_center := Vector3(0.0, 0.0, 0.0)

	for i in range(10):
		var next_i: int = (i + 1) % 10
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[next_i]

		var t0 := Vector3(p0.x, thickness * 0.68, p0.y)
		var t1 := Vector3(p1.x, thickness * 0.68, p1.y)
		var b0 := Vector3(p0.x, 0.0, p0.y)
		var b1 := Vector3(p1.x, 0.0, p1.y)

		st.add_vertex(top_center)
		st.add_vertex(t1)
		st.add_vertex(t0)

		st.add_vertex(t0)
		st.add_vertex(t1)
		st.add_vertex(b1)

		st.add_vertex(t0)
		st.add_vertex(b1)
		st.add_vertex(b0)

		st.add_vertex(bot_center)
		st.add_vertex(b0)
		st.add_vertex(b1)

	st.generate_normals()
	_star_mesh = st.commit()
	return _star_mesh


static func create_team_material(team: int, is_king: bool = false, theme_id: String = "royal_gold") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	var is_alpha: bool = (team == GameTypes.Team.ALPHA)

	match theme_id:
		"veined_marble":
			if is_alpha:
				mat.albedo_color = Color("#DDE6F2") if is_king else Color("#CED9E8")
			else:
				mat.albedo_color = Color("#4B3640") if is_king else Color("#3E2C34")
			mat.metallic = 0.06
			mat.roughness = 0.30
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.35
			mat.clearcoat_roughness = 0.22
			mat.rim_enabled = true
			mat.rim = 0.38
			mat.rim_tint = 0.35
		"classic_walnut":
			if is_alpha:
				mat.albedo_color = Color("#E8C892") if is_king else Color("#DFBA82")
			else:
				mat.albedo_color = Color("#44271D") if is_king else Color("#382017")
			mat.metallic = 0.04
			mat.roughness = 0.24
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.58
			mat.clearcoat_roughness = 0.14
			mat.rim_enabled = true
			mat.rim = 0.34
			mat.rim_tint = 0.30
		"crystal_glass":
			if is_alpha:
				mat.albedo_color = Color(0.48, 0.78, 1.0, 0.78) if is_king else Color(0.42, 0.74, 0.98, 0.76)
				mat.emission_enabled = true
				mat.emission = Color("#3A88E8")
				mat.emission_energy_multiplier = 0.24
			else:
				mat.albedo_color = Color(0.72, 0.22, 0.34, 0.84) if is_king else Color(0.62, 0.18, 0.30, 0.82)
				mat.emission_enabled = true
				mat.emission = Color("#A8223C")
				mat.emission_energy_multiplier = 0.22
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
			mat.metallic = 0.12
			mat.roughness = 0.10
			mat.metallic_specular = 0.85
			mat.rim_enabled = true
			mat.rim = 0.88
			mat.rim_tint = 0.75
		"sculpted_baroque":
			# Warm matte ivory (Alpha) & satin ebony (Bravo) with crisp rim silhouette
			if is_alpha:
				mat.albedo_color = Color("#EFE6D4") if is_king else Color("#EAE2D2")
				mat.metallic = 0.02
				mat.roughness = 0.52
				mat.metallic_specular = 0.26
				mat.clearcoat_enabled = false
			else:
				mat.albedo_color = Color("#252831") if is_king else Color("#1F2229")
				mat.metallic = 0.08
				mat.roughness = 0.42
				mat.metallic_specular = 0.38
				mat.clearcoat_enabled = false
				mat.rim_enabled = true
				mat.rim = 0.58
				mat.rim_tint = 0.36
		_:
			# royal_gold (default): Museum Matte Ivory (Alpha) & Satin Ebony (Bravo)
			if is_alpha:
				mat.albedo_color = Color("#EFE6D4") if is_king else Color("#EAE2D2")
				mat.metallic = 0.02
				mat.roughness = 0.52
				mat.metallic_specular = 0.26
				mat.clearcoat_enabled = false
			else:
				mat.albedo_color = Color("#252831") if is_king else Color("#1F2229")
				mat.metallic = 0.08
				mat.roughness = 0.42
				mat.metallic_specular = 0.38
				mat.clearcoat_enabled = false
				mat.rim_enabled = true
				mat.rim = 0.58
				mat.rim_tint = 0.36
	return mat


static func create_accent_material(team: int, theme_id: String = "royal_gold") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var is_alpha: bool = (team == GameTypes.Team.ALPHA)
	match theme_id:
		"crystal_glass":
			mat.albedo_color = Color("#A8D4FF") if is_alpha else Color("#E8AE5A")
			mat.metallic = 0.90
			mat.roughness = 0.14
		_:
			# Slim brushed metallic Sapphire-Gold (Alpha) & Ruby-Gold (Bravo) collar
			mat.albedo_color = Color("#3574C8") if is_alpha else Color("#B83248")
			mat.metallic = 0.86
			mat.roughness = 0.18
			mat.emission_enabled = true
			mat.emission = Color("#2A62B4") if is_alpha else Color("#9C2438")
			mat.emission_energy_multiplier = 0.14
	return mat


static func create_crown_ring_material(_team: int, _theme_id: String = "royal_gold") -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#C6A15B")
	mat.metallic = 0.78
	mat.roughness = 0.36
	return mat


static func _build_fallback_mesh(kind: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h: float = 0.58 if kind == PieceKind.PAWN else 0.78
	_add_lathe_profile(st, [
		Vector2(0.0, 0.0),
		Vector2(0.28, 0.0),
		Vector2(0.26, 0.08),
		Vector2(0.14, h * 0.75),
		Vector2(0.18, h * 0.85),
		Vector2(0.0, h),
	], 20)
	st.generate_normals()
	return st.commit()


static func _add_lathe_profile(st: SurfaceTool, profile: Array[Vector2], segments: int) -> void:
	for p_idx in range(profile.size() - 1):
		var p0: Vector2 = profile[p_idx]
		var p1: Vector2 = profile[p_idx + 1]
		if is_zero_approx(p0.x) and is_zero_approx(p1.x):
			continue
		for s in range(segments):
			var a0: float = float(s) * TAU / float(segments)
			var a1: float = float(s + 1) * TAU / float(segments)
			var c0 := cos(a0)
			var s0 := sin(a0)
			var c1 := cos(a1)
			var s1 := sin(a1)

			var v00 := Vector3(p0.x * c0, p0.y, p0.x * s0)
			var v01 := Vector3(p0.x * c1, p0.y, p0.x * s1)
			var v10 := Vector3(p1.x * c0, p1.y, p1.x * s0)
			var v11 := Vector3(p1.x * c1, p1.y, p1.x * s1)

			if not is_zero_approx(p0.x):
				st.add_vertex(v00)
				st.add_vertex(v10)
				st.add_vertex(v01)
			if not is_zero_approx(p1.x):
				st.add_vertex(v01)
				st.add_vertex(v10)
				st.add_vertex(v11)
