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

static var _mesh_cache: Dictionary = {}
static var _imported_flags: Dictionary = {}
static var _accent_mesh_cache: Dictionary = {}
static var _star_mesh: ArrayMesh = null


static func clear_cache() -> void:
	_mesh_cache.clear()
	_imported_flags.clear()
	_accent_mesh_cache.clear()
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


static func get_piece_mesh(kind: int) -> ArrayMesh:
	if _mesh_cache.has(kind):
		return _mesh_cache[kind]

	var glb_mesh: ArrayMesh = _load_glb_piece_mesh(kind)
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


static func get_piece_vertex_count(kind: int) -> int:
	var mesh: ArrayMesh = get_piece_mesh(kind)
	if mesh == null or mesh.get_surface_count() <= 0:
		return 0
	return mesh.surface_get_array_len(0)


static func _load_glb_piece_mesh(kind: int) -> ArrayMesh:
	var path: String = str(PIECE_GLB_PATHS.get(kind, ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var packed: PackedScene = ResourceLoader.load(path) as PackedScene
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
		Vector2(0.0, 0.008),
		Vector2(radius, 0.008),
		Vector2(radius + 0.012, 0.026),
		Vector2(radius, 0.044),
		Vector2(0.0, 0.044),
	], 28)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_accent_mesh_cache[kind] = mesh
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


static func create_team_material(team: int, is_king: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if team == GameTypes.Team.ALPHA:
		mat.albedo_color = Color("#3476D4") if is_king else Color("#2A64BD")
	else:
		mat.albedo_color = Color("#C0344C") if is_king else Color("#A6293E")
	mat.metallic = 0.14
	mat.roughness = 0.28
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.45
	mat.clearcoat_roughness = 0.18
	mat.rim_enabled = true
	mat.rim = 0.40
	mat.rim_tint = 0.35
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return mat


static func create_accent_material(team: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if team == GameTypes.Team.ALPHA:
		mat.albedo_color = Color("#DCE4F0")
		mat.metallic = 0.92
		mat.roughness = 0.20
	else:
		mat.albedo_color = Color("#E6C472")
		mat.metallic = 0.90
		mat.roughness = 0.22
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
