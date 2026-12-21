class_name ChessMeshFactory
extends RefCounted
## Procedural Staunton-style 3D chess piece mesh generator and PBR material factory.
## Uses SurfaceTool + cached ArrayMesh pools so pieces render sharply on WebGL Compatibility
## and Mobile renderers without external .glb/.obj dependencies.

const GameTypes = preload("res://scripts/core/game_types.gd")

enum PieceKind {
	KNIGHT = 0,
	ROOK = 1,
	BISHOP = 2,
	QUEEN = 3,
	PAWN = 4,
	KING = 5,
}

static var _mesh_cache: Dictionary = {}


static func role_to_kind(role: int) -> int:
	match role:
		GameTypes.PieceRole.KNIGHT:
			return PieceKind.KNIGHT
		GameTypes.PieceRole.ROOK:
			return PieceKind.ROOK
		GameTypes.PieceRole.BISHOP:
			return PieceKind.BISHOP
		GameTypes.PieceRole.QUEEN:
			return PieceKind.QUEEN
		GameTypes.PieceRole.PAWN:
			return PieceKind.PAWN
	return PieceKind.PAWN


static func get_all_piece_kinds() -> Array[int]:
	return [
		PieceKind.PAWN,
		PieceKind.ROOK,
		PieceKind.KNIGHT,
		PieceKind.BISHOP,
		PieceKind.QUEEN,
		PieceKind.KING,
	]


static func clear_cache() -> void:
	_mesh_cache.clear()


static func get_piece_mesh(kind: int) -> ArrayMesh:
	if _mesh_cache.has(kind):
		return _mesh_cache[kind] as ArrayMesh
	var mesh: ArrayMesh = _build_piece_mesh(kind)
	_mesh_cache[kind] = mesh
	return mesh


static func create_team_material(team: int, is_king: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if team == GameTypes.Team.ALPHA:
		mat.albedo_color = Color(0.14, 0.36, 0.78, 1.0) if not is_king else Color(0.18, 0.48, 0.92, 1.0)
	elif team == GameTypes.Team.BRAVO:
		mat.albedo_color = Color(0.62, 0.12, 0.16, 1.0) if not is_king else Color(0.76, 0.16, 0.20, 1.0)
	else:
		mat.albedo_color = Color(0.75, 0.78, 0.82, 1.0)
	mat.metallic = 0.35
	mat.roughness = 0.22
	return mat


static func create_accent_material(team: int) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	if team == GameTypes.Team.ALPHA:
		mat.albedo_color = Color(0.84, 0.90, 0.98, 1.0)
	else:
		mat.albedo_color = Color(0.95, 0.80, 0.42, 1.0)
	mat.metallic = 0.72
	mat.roughness = 0.20
	return mat


static func _build_piece_mesh(kind: int) -> ArrayMesh:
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
	return st.commit()


static func _build_pawn(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.32, 0.00),
		Vector2(0.33, 0.05),
		Vector2(0.28, 0.10),
		Vector2(0.22, 0.16),
		Vector2(0.18, 0.24),
		Vector2(0.13, 0.44),
		Vector2(0.11, 0.54),
		Vector2(0.19, 0.57),
		Vector2(0.19, 0.61),
		Vector2(0.11, 0.64),
	]
	_add_lathe_profile(st, profile, 20)
	_add_sphere(st, Vector3(0.0, 0.76, 0.0), 0.15, 10, 18)


static func _build_rook(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.35, 0.00),
		Vector2(0.36, 0.06),
		Vector2(0.31, 0.12),
		Vector2(0.25, 0.18),
		Vector2(0.22, 0.24),
		Vector2(0.18, 0.60),
		Vector2(0.21, 0.66),
		Vector2(0.27, 0.72),
		Vector2(0.27, 0.80),
	]
	_add_lathe_profile(st, profile, 20)
	# 4 battlements around the parapet rim
	var rim_r: float = 0.215
	for i: int in range(4):
		var angle: float = float(i) * (PI * 0.5) + PI * 0.25
		var bx: float = cos(angle) * rim_r
		var bz: float = sin(angle) * rim_r
		_add_box(st, Vector3(bx, 0.87, bz), Vector3(0.075, 0.07, 0.075))


static func _build_knight(st: SurfaceTool) -> void:
	# Turned Staunton base + collar
	var base_profile: Array[Vector2] = [
		Vector2(0.35, 0.00),
		Vector2(0.36, 0.06),
		Vector2(0.30, 0.12),
		Vector2(0.24, 0.18),
		Vector2(0.21, 0.24),
		Vector2(0.18, 0.30),
	]
	_add_lathe_profile(st, base_profile, 20)
	# Sculpted horse neck, head, muzzle, mane ridge & ears (facing -Z by default)
	_add_box(st, Vector3(0.0, 0.42, 0.02), Vector3(0.13, 0.15, 0.14))
	_add_box(st, Vector3(0.0, 0.62, -0.02), Vector3(0.115, 0.14, 0.13))
	_add_box(st, Vector3(0.0, 0.79, -0.06), Vector3(0.10, 0.11, 0.14))
	# Snout / muzzle extending forward
	_add_box(st, Vector3(0.0, 0.73, -0.20), Vector3(0.075, 0.07, 0.11))
	# Mane ridge along back of neck
	_add_box(st, Vector3(0.0, 0.64, 0.12), Vector3(0.045, 0.22, 0.05))
	# Two upright ears
	_add_box(st, Vector3(-0.06, 0.93, -0.01), Vector3(0.03, 0.06, 0.035))
	_add_box(st, Vector3(0.06, 0.93, -0.01), Vector3(0.03, 0.06, 0.035))


static func _build_bishop(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.34, 0.00),
		Vector2(0.35, 0.06),
		Vector2(0.29, 0.12),
		Vector2(0.23, 0.18),
		Vector2(0.18, 0.28),
		Vector2(0.14, 0.54),
		Vector2(0.20, 0.58),
		Vector2(0.20, 0.62),
		Vector2(0.13, 0.66),
		Vector2(0.19, 0.78),
		Vector2(0.16, 0.90),
		Vector2(0.07, 0.99),
	]
	_add_lathe_profile(st, profile, 20)
	_add_sphere(st, Vector3(0.0, 1.04, 0.0), 0.055, 8, 14)


static func _build_queen(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.37, 0.00),
		Vector2(0.38, 0.06),
		Vector2(0.32, 0.13),
		Vector2(0.25, 0.20),
		Vector2(0.20, 0.30),
		Vector2(0.15, 0.66),
		Vector2(0.23, 0.71),
		Vector2(0.23, 0.75),
		Vector2(0.16, 0.80),
		Vector2(0.26, 0.94),
		Vector2(0.22, 0.98),
	]
	_add_lathe_profile(st, profile, 22)
	# 6 crown tines around coronet
	for i: int in range(6):
		var a: float = float(i) * (TAU / 6.0)
		var cx: float = cos(a) * 0.21
		var cz: float = sin(a) * 0.21
		_add_sphere(st, Vector3(cx, 1.02, cz), 0.04, 6, 10)
	_add_sphere(st, Vector3(0.0, 1.06, 0.0), 0.075, 10, 16)


static func _build_king(st: SurfaceTool) -> void:
	var profile: Array[Vector2] = [
		Vector2(0.39, 0.00),
		Vector2(0.40, 0.07),
		Vector2(0.34, 0.14),
		Vector2(0.27, 0.22),
		Vector2(0.22, 0.34),
		Vector2(0.17, 0.72),
		Vector2(0.25, 0.77),
		Vector2(0.25, 0.81),
		Vector2(0.18, 0.86),
		Vector2(0.26, 0.99),
		Vector2(0.18, 1.04),
	]
	_add_lathe_profile(st, profile, 22)
	# Prominent royal cross on top
	_add_box(st, Vector3(0.0, 1.15, 0.0), Vector3(0.04, 0.12, 0.04))
	_add_box(st, Vector3(0.0, 1.18, 0.0), Vector3(0.10, 0.035, 0.04))


static func _add_lathe_profile(st: SurfaceTool, profile: Array[Vector2], segments: int) -> void:
	if profile.size() < 2 or segments < 3:
		return

	# Bottom cap
	var r0: float = profile[0].x
	var y0: float = profile[0].y
	var bottom_center := Vector3(0.0, y0, 0.0)
	for s: int in range(segments):
		var a0: float = float(s) * TAU / float(segments)
		var a1: float = float(s + 1) * TAU / float(segments)
		var p0 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
		_add_tri(st, bottom_center, p0, p1)

	# Side rings
	for i: int in range(profile.size() - 1):
		var ra: float = profile[i].x
		var ya: float = profile[i].y
		var rb: float = profile[i + 1].x
		var yb: float = profile[i + 1].y
		for s: int in range(segments):
			var a0: float = float(s) * TAU / float(segments)
			var a1: float = float(s + 1) * TAU / float(segments)
			var ca0: float = cos(a0)
			var sa0: float = sin(a0)
			var ca1: float = cos(a1)
			var sa1: float = sin(a1)

			var v00 := Vector3(ca0 * ra, ya, sa0 * ra)
			var v10 := Vector3(ca1 * ra, ya, sa1 * ra)
			var v01 := Vector3(ca0 * rb, yb, sa0 * rb)
			var v11 := Vector3(ca1 * rb, yb, sa1 * rb)

			_add_tri(st, v00, v01, v11)
			_add_tri(st, v00, v11, v10)

	# Top cap
	var r_top: float = profile[profile.size() - 1].x
	var y_top: float = profile[profile.size() - 1].y
	var top_center := Vector3(0.0, y_top, 0.0)
	for s: int in range(segments):
		var a0: float = float(s) * TAU / float(segments)
		var a1: float = float(s + 1) * TAU / float(segments)
		var p0 := Vector3(cos(a0) * r_top, y_top, sin(a0) * r_top)
		var p1 := Vector3(cos(a1) * r_top, y_top, sin(a1) * r_top)
		_add_tri(st, top_center, p1, p0)


static func _add_box(st: SurfaceTool, center: Vector3, half_extents: Vector3) -> void:
	var hx: float = half_extents.x
	var hy: float = half_extents.y
	var hz: float = half_extents.z
	var p000 := center + Vector3(-hx, -hy, -hz)
	var p100 := center + Vector3(hx, -hy, -hz)
	var p110 := center + Vector3(hx, hy, -hz)
	var p010 := center + Vector3(-hx, hy, -hz)
	var p001 := center + Vector3(-hx, -hy, hz)
	var p101 := center + Vector3(hx, -hy, hz)
	var p111 := center + Vector3(hx, hy, hz)
	var p011 := center + Vector3(-hx, hy, hz)

	# +Z front
	_add_tri(st, p001, p011, p111)
	_add_tri(st, p001, p111, p101)
	# -Z back
	_add_tri(st, p100, p110, p010)
	_add_tri(st, p100, p010, p000)
	# +X right
	_add_tri(st, p101, p111, p110)
	_add_tri(st, p101, p110, p100)
	# -X left
	_add_tri(st, p000, p010, p011)
	_add_tri(st, p000, p011, p001)
	# +Y top
	_add_tri(st, p011, p010, p110)
	_add_tri(st, p011, p110, p111)
	# -Y bottom
	_add_tri(st, p000, p001, p101)
	_add_tri(st, p000, p101, p100)


static func _add_sphere(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	rings: int,
	segments: int
) -> void:
	for r: int in range(rings):
		var phi0: float = PI * float(r) / float(rings)
		var phi1: float = PI * float(r + 1) / float(rings)
		var y0: float = cos(phi0) * radius
		var y1: float = cos(phi1) * radius
		var rad0: float = sin(phi0) * radius
		var rad1: float = sin(phi1) * radius
		for s: int in range(segments):
			var th0: float = TAU * float(s) / float(segments)
			var th1: float = TAU * float(s + 1) / float(segments)
			var v00 := center + Vector3(cos(th0) * rad0, y0, sin(th0) * rad0)
			var v10 := center + Vector3(cos(th1) * rad0, y0, sin(th1) * rad0)
			var v01 := center + Vector3(cos(th0) * rad1, y1, sin(th0) * rad1)
			var v11 := center + Vector3(cos(th1) * rad1, y1, sin(th1) * rad1)
			_add_tri(st, v00, v10, v11)
			_add_tri(st, v00, v11, v01)


static func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
