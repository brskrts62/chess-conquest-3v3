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

static var _mesh_cache: Dictionary = {}
static var _accent_mesh_cache: Dictionary = {}
static var _star_mesh: ArrayMesh = null


static func clear_cache() -> void:
	_mesh_cache.clear()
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

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match kind:
		PieceKind.PAWN:
			_build_pawn(st)
		PieceKind.ROOK:
			_build_rook(st)
		PieceKind.KNIGHT:
			_build_knight(st)
		PieceKind.BISHOP:
			_build_bishop(st)
		PieceKind.QUEEN:
			_build_queen(st)
		PieceKind.KING:
			_build_king(st)
		_:
			_build_pawn(st)

	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	_mesh_cache[kind] = mesh
	return mesh


static func get_piece_accent_mesh(kind: int) -> ArrayMesh:
	if _accent_mesh_cache.has(kind):
		return _accent_mesh_cache[kind]

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	match kind:
		PieceKind.PAWN:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.34),
				Vector2(0.185, 0.34),
				Vector2(0.195, 0.365),
				Vector2(0.185, 0.39),
				Vector2(0.0, 0.39),
			], 20)
		PieceKind.ROOK:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.56),
				Vector2(0.245, 0.56),
				Vector2(0.255, 0.59),
				Vector2(0.245, 0.62),
				Vector2(0.0, 0.62),
			], 20)
		PieceKind.KNIGHT:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.24),
				Vector2(0.245, 0.24),
				Vector2(0.255, 0.27),
				Vector2(0.245, 0.30),
				Vector2(0.0, 0.30),
			], 20)
		PieceKind.BISHOP:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.50),
				Vector2(0.195, 0.50),
				Vector2(0.205, 0.53),
				Vector2(0.195, 0.56),
				Vector2(0.0, 0.56),
			], 20)
			_add_sphere(st, Vector3(0.0, 0.89, 0.0), 0.052, 8, 12)
		PieceKind.QUEEN:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.68),
				Vector2(0.235, 0.68),
				Vector2(0.245, 0.715),
				Vector2(0.235, 0.75),
				Vector2(0.0, 0.75),
			], 24)
			_add_sphere(st, Vector3(0.0, 0.99, 0.0), 0.055, 8, 12)
		PieceKind.KING:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.74),
				Vector2(0.245, 0.74),
				Vector2(0.255, 0.78),
				Vector2(0.245, 0.82),
				Vector2(0.0, 0.82),
			], 24)
			_add_box(st, Vector3(0.0, 1.07, 0.0), Vector3(0.032, 0.115, 0.032))
			_add_box(st, Vector3(0.0, 1.11, 0.0), Vector3(0.088, 0.030, 0.030))
		_:
			_add_lathe_profile(st, [
				Vector2(0.0, 0.34),
				Vector2(0.185, 0.34),
				Vector2(0.195, 0.37),
				Vector2(0.0, 0.37),
			], 16)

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

		# Raised faceted top face
		st.add_vertex(top_center)
		st.add_vertex(t1)
		st.add_vertex(t0)

		# Side bevel wall
		st.add_vertex(t0)
		st.add_vertex(t1)
		st.add_vertex(b1)

		st.add_vertex(t0)
		st.add_vertex(b1)
		st.add_vertex(b0)

		# Bottom cap
		st.add_vertex(bot_center)
		st.add_vertex(b0)
		st.add_vertex(b1)

	st.generate_normals()
	_star_mesh = st.commit()
	return _star_mesh


static func create_team_material(team: int, is_king: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if team == GameTypes.Team.ALPHA:
		mat.albedo_color = Color("#2459B0") if is_king else Color("#1E4E9C")
		mat.metallic = 0.28
		mat.roughness = 0.28
	else:
		mat.albedo_color = Color("#A32234") if is_king else Color("#8F1D2C")
		mat.metallic = 0.28
		mat.roughness = 0.28
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	return mat


static func create_accent_material(team: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if team == GameTypes.Team.ALPHA:
		mat.albedo_color = Color(0.84, 0.88, 0.94, 1.0)
		mat.metallic = 0.85
		mat.roughness = 0.22
	else:
		mat.albedo_color = Color(0.92, 0.78, 0.44, 1.0)
		mat.metallic = 0.85
		mat.roughness = 0.22
	return mat


static func _build_pawn(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.28, 0.0),
		Vector2(0.28, 0.055),
		Vector2(0.235, 0.095),
		Vector2(0.21, 0.14),
		Vector2(0.145, 0.19),
		Vector2(0.115, 0.34),
		Vector2(0.175, 0.365),
		Vector2(0.11, 0.39),
		Vector2(0.09, 0.43),
		Vector2(0.0, 0.44),
	]
	_add_lathe_profile(st, profile, 20)
	_add_sphere(st, Vector3(0.0, 0.54, 0.0), 0.13, 12, 20)


static func _build_rook(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.31, 0.0),
		Vector2(0.31, 0.065),
		Vector2(0.26, 0.11),
		Vector2(0.235, 0.16),
		Vector2(0.18, 0.22),
		Vector2(0.165, 0.52),
		Vector2(0.235, 0.57),
		Vector2(0.235, 0.65),
		Vector2(0.0, 0.65),
	]
	_add_lathe_profile(st, profile, 20)
	var battlement_r: float = 0.185
	for i in range(4):
		var angle: float = float(i) * PI * 0.5 + PI * 0.25
		var cx: float = cos(angle) * battlement_r
		var cz: float = sin(angle) * battlement_r
		_add_box(st, Vector3(cx, 0.70, cz), Vector3(0.065, 0.06, 0.065))


static func _build_knight(st: SurfaceTool) -> void:
	var base_profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.31, 0.0),
		Vector2(0.31, 0.065),
		Vector2(0.26, 0.115),
		Vector2(0.235, 0.18),
		Vector2(0.215, 0.24),
		Vector2(0.0, 0.24),
	]
	_add_lathe_profile(st, base_profile, 20)
	# Sculpted neck & head silhouette facing -Z (forward)
	_add_box(st, Vector3(0.0, 0.34, 0.03), Vector3(0.12, 0.12, 0.14))
	_add_box(st, Vector3(0.0, 0.50, 0.01), Vector3(0.105, 0.13, 0.13))
	_add_box(st, Vector3(0.0, 0.64, -0.04), Vector3(0.095, 0.10, 0.16))
	_add_box(st, Vector3(0.0, 0.60, -0.18), Vector3(0.072, 0.068, 0.11))
	_add_box(st, Vector3(0.0, 0.56, 0.11), Vector3(0.055, 0.15, 0.06))
	_add_box(st, Vector3(-0.052, 0.76, -0.01), Vector3(0.025, 0.055, 0.03))
	_add_box(st, Vector3(0.052, 0.76, -0.01), Vector3(0.025, 0.055, 0.03))


static func _build_bishop(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.30, 0.0),
		Vector2(0.30, 0.06),
		Vector2(0.25, 0.11),
		Vector2(0.22, 0.16),
		Vector2(0.155, 0.22),
		Vector2(0.13, 0.50),
		Vector2(0.19, 0.53),
		Vector2(0.13, 0.56),
		Vector2(0.165, 0.67),
		Vector2(0.13, 0.78),
		Vector2(0.065, 0.85),
		Vector2(0.0, 0.87),
	]
	_add_lathe_profile(st, profile, 20)


static func _build_queen(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.34, 0.0),
		Vector2(0.34, 0.07),
		Vector2(0.29, 0.12),
		Vector2(0.25, 0.18),
		Vector2(0.17, 0.26),
		Vector2(0.145, 0.66),
		Vector2(0.225, 0.715),
		Vector2(0.16, 0.75),
		Vector2(0.23, 0.88),
		Vector2(0.15, 0.88),
		Vector2(0.0, 0.91),
	]
	_add_lathe_profile(st, profile, 24)
	for i in range(6):
		var angle: float = float(i) * TAU / 6.0
		_add_sphere(st, Vector3(cos(angle) * 0.185, 0.91, sin(angle) * 0.185), 0.042, 6, 10)


static func _build_king(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0),
		Vector2(0.35, 0.0),
		Vector2(0.35, 0.075),
		Vector2(0.30, 0.13),
		Vector2(0.26, 0.19),
		Vector2(0.18, 0.28),
		Vector2(0.155, 0.72),
		Vector2(0.235, 0.78),
		Vector2(0.165, 0.82),
		Vector2(0.225, 0.94),
		Vector2(0.0, 0.96),
	]
	_add_lathe_profile(st, profile, 24)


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


static func _add_box(st: SurfaceTool, center: Vector3, half_extents: Vector3) -> void:
	var hx := half_extents.x
	var hy := half_extents.y
	var hz := half_extents.z
	var p := [
		center + Vector3(-hx, -hy, -hz),
		center + Vector3(hx, -hy, -hz),
		center + Vector3(hx, hy, -hz),
		center + Vector3(-hx, hy, -hz),
		center + Vector3(-hx, -hy, hz),
		center + Vector3(hx, -hy, hz),
		center + Vector3(hx, hy, hz),
		center + Vector3(-hx, hy, hz),
	]
	var faces := [
		[0, 1, 2, 3],
		[5, 4, 7, 6],
		[4, 0, 3, 7],
		[1, 5, 6, 2],
		[3, 2, 6, 7],
		[4, 5, 1, 0],
	]
	for f in faces:
		st.add_vertex(p[f[0]])
		st.add_vertex(p[f[2]])
		st.add_vertex(p[f[1]])
		st.add_vertex(p[f[0]])
		st.add_vertex(p[f[3]])
		st.add_vertex(p[f[2]])


static func _add_sphere(st: SurfaceTool, center: Vector3, radius: float, rings: int, segments: int) -> void:
	var profile: Array[Vector2] = []
	for r in range(rings + 1):
		var theta: float = -PI * 0.5 + PI * float(r) / float(rings)
		profile.append(Vector2(cos(theta) * radius, center.y + sin(theta) * radius))
	for p_idx in range(profile.size() - 1):
		var p0: Vector2 = profile[p_idx]
		var p1: Vector2 = profile[p_idx + 1]
		for s in range(segments):
			var a0: float = float(s) * TAU / float(segments)
			var a1: float = float(s + 1) * TAU / float(segments)
			var v00 := Vector3(center.x + p0.x * cos(a0), p0.y, center.z + p0.x * sin(a0))
			var v01 := Vector3(center.x + p0.x * cos(a1), p0.y, center.z + p0.x * sin(a1))
			var v10 := Vector3(center.x + p1.x * cos(a0), p1.y, center.z + p1.x * sin(a0))
			var v11 := Vector3(center.x + p1.x * cos(a1), p1.y, center.z + p1.x * sin(a1))
			st.add_vertex(v00)
			st.add_vertex(v10)
			st.add_vertex(v01)
			st.add_vertex(v01)
			st.add_vertex(v10)
			st.add_vertex(v11)
