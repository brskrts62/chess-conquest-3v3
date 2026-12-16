class_name ChessPieceIcons
extends RefCounted
## Procedural high-contrast vector chess piece and speaker icon renderer using CanvasItem primitives.
## Shared by BoardView (8x10 board), MiniChessBoard (8x8 Mate-in-1 board), RoleSelectView, and HUD/Menu.

const GameTypes = preload("res://scripts/core/game_types.gd")

enum PieceKind {
	PAWN = 0,
	KNIGHT = 1,
	BISHOP = 2,
	ROOK = 3,
	QUEEN = 4,
	KING = 5,
}


static func role_to_kind(role: int) -> int:
	match role:
		GameTypes.PieceRole.PAWN:
			return PieceKind.PAWN
		GameTypes.PieceRole.KNIGHT:
			return PieceKind.KNIGHT
		GameTypes.PieceRole.BISHOP:
			return PieceKind.BISHOP
		GameTypes.PieceRole.ROOK:
			return PieceKind.ROOK
		GameTypes.PieceRole.QUEEN:
			return PieceKind.QUEEN
	return PieceKind.PAWN


static func fen_char_to_kind(ch: String) -> int:
	if ch.is_empty():
		return -1
	match ch.to_lower():
		"p":
			return PieceKind.PAWN
		"n":
			return PieceKind.KNIGHT
		"b":
			return PieceKind.BISHOP
		"r":
			return PieceKind.ROOK
		"q":
			return PieceKind.QUEEN
		"k":
			return PieceKind.KING
	return -1


static func draw_role(
	canvas: CanvasItem,
	role: int,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float = 2.0
) -> void:
	draw_piece(canvas, role_to_kind(role), center, size, fill_color, outline_color, outline_width)


static func draw_piece(
	canvas: CanvasItem,
	kind: int,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float = 2.0
) -> void:
	if canvas == null or size <= 1.0:
		return

	match kind:
		PieceKind.PAWN:
			_draw_pawn(canvas, center, size, fill_color, outline_color, outline_width)
		PieceKind.KNIGHT:
			_draw_knight(canvas, center, size, fill_color, outline_color, outline_width)
		PieceKind.BISHOP:
			_draw_bishop(canvas, center, size, fill_color, outline_color, outline_width)
		PieceKind.ROOK:
			_draw_rook(canvas, center, size, fill_color, outline_color, outline_width)
		PieceKind.QUEEN:
			_draw_queen(canvas, center, size, fill_color, outline_color, outline_width)
		PieceKind.KING:
			_draw_king(canvas, center, size, fill_color, outline_color, outline_width)


static func draw_speaker_icon(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	is_muted: bool,
	color: Color
) -> void:
	if canvas == null or size <= 1.0:
		return

	var body_norm := PackedVector2Array([
		Vector2(-0.36, -0.15),
		Vector2(-0.14, -0.15),
		Vector2(0.10, -0.36),
		Vector2(0.10, 0.36),
		Vector2(-0.14, 0.15),
		Vector2(-0.36, 0.15),
	])
	canvas.draw_colored_polygon(_transform_pts(body_norm, center, size), color)

	var stroke: float = maxf(2.0, size * 0.08)
	if is_muted:
		var p1: Vector2 = center + Vector2(0.20, -0.20) * size
		var p2: Vector2 = center + Vector2(0.42, 0.20) * size
		var p3: Vector2 = center + Vector2(0.42, -0.20) * size
		var p4: Vector2 = center + Vector2(0.20, 0.20) * size
		var slash_col := Color(0.95, 0.32, 0.32, 1.0)
		canvas.draw_line(p1, p2, slash_col, stroke, true)
		canvas.draw_line(p3, p4, slash_col, stroke, true)
	else:
		var wave_origin: Vector2 = center + Vector2(0.14, 0.0) * size
		canvas.draw_arc(wave_origin, size * 0.17, -0.75, 0.75, 12, color, stroke, true)
		canvas.draw_arc(wave_origin, size * 0.30, -0.75, 0.75, 14, color, stroke, true)


static func _draw_pawn(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var head_center: Vector2 = center + Vector2(0.0, -0.24) * size
	var head_r: float = 0.15 * size

	var body_norm := PackedVector2Array([
		Vector2(-0.16, -0.10),
		Vector2(0.16, -0.10),
		Vector2(0.11, -0.02),
		Vector2(0.20, 0.24),
		Vector2(0.30, 0.30),
		Vector2(0.30, 0.42),
		Vector2(-0.30, 0.42),
		Vector2(-0.30, 0.30),
		Vector2(-0.20, 0.24),
		Vector2(-0.11, -0.02),
	])
	_draw_poly_with_outline(canvas, body_norm, center, size, fill_color, outline_color, outline_width)
	canvas.draw_circle(head_center, head_r, fill_color)
	canvas.draw_arc(head_center, head_r, 0.0, TAU, 24, outline_color, outline_width, true)


static func _draw_rook(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var rook_norm := PackedVector2Array([
		Vector2(-0.28, -0.42),
		Vector2(-0.16, -0.42),
		Vector2(-0.16, -0.28),
		Vector2(-0.07, -0.28),
		Vector2(-0.07, -0.42),
		Vector2(0.07, -0.42),
		Vector2(0.07, -0.28),
		Vector2(0.16, -0.28),
		Vector2(0.16, -0.42),
		Vector2(0.28, -0.42),
		Vector2(0.28, -0.16),
		Vector2(0.20, -0.08),
		Vector2(0.22, 0.24),
		Vector2(0.32, 0.30),
		Vector2(0.32, 0.42),
		Vector2(-0.32, 0.42),
		Vector2(-0.32, 0.30),
		Vector2(-0.22, 0.24),
		Vector2(-0.20, -0.08),
		Vector2(-0.28, -0.16),
	])
	_draw_poly_with_outline(canvas, rook_norm, center, size, fill_color, outline_color, outline_width)

	# Subtle battlement & base accents
	var line_w: float = maxf(1.2, outline_width * 0.75)
	canvas.draw_line(
		center + Vector2(-0.20, -0.10) * size,
		center + Vector2(0.20, -0.10) * size,
		outline_color,
		line_w,
		true
	)
	canvas.draw_line(
		center + Vector2(-0.24, 0.26) * size,
		center + Vector2(0.24, 0.26) * size,
		outline_color,
		line_w,
		true
	)


static func _draw_knight(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var knight_norm := PackedVector2Array([
		Vector2(-0.30, 0.42),
		Vector2(-0.30, 0.28),
		Vector2(-0.18, 0.22),
		Vector2(-0.20, 0.02),
		Vector2(-0.16, -0.22),
		Vector2(-0.04, -0.36),
		Vector2(-0.08, -0.46),
		Vector2(0.06, -0.36),
		Vector2(0.20, -0.26),
		Vector2(0.32, -0.06),
		Vector2(0.28, 0.06),
		Vector2(0.14, 0.04),
		Vector2(0.04, -0.04),
		Vector2(0.08, 0.12),
		Vector2(0.22, 0.24),
		Vector2(0.32, 0.30),
		Vector2(0.32, 0.42),
	])
	_draw_poly_with_outline(canvas, knight_norm, center, size, fill_color, outline_color, outline_width)

	# Contrasting eye dot
	var eye_pos: Vector2 = center + Vector2(0.08, -0.20) * size
	canvas.draw_circle(eye_pos, maxf(1.8, 0.04 * size), outline_color)


static func _draw_bishop(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var finial_pos: Vector2 = center + Vector2(0.0, -0.40) * size
	var finial_r: float = maxf(2.0, 0.065 * size)

	var bishop_norm := PackedVector2Array([
		Vector2(0.0, -0.34),
		Vector2(0.15, -0.20),
		Vector2(0.20, -0.04),
		Vector2(0.12, 0.08),
		Vector2(0.20, 0.14),
		Vector2(0.14, 0.24),
		Vector2(0.30, 0.32),
		Vector2(0.30, 0.42),
		Vector2(-0.30, 0.42),
		Vector2(-0.30, 0.32),
		Vector2(-0.14, 0.24),
		Vector2(-0.20, 0.14),
		Vector2(-0.12, 0.08),
		Vector2(-0.20, -0.04),
		Vector2(-0.15, -0.20),
	])
	_draw_poly_with_outline(canvas, bishop_norm, center, size, fill_color, outline_color, outline_width)

	# Mitre slit
	canvas.draw_line(
		center + Vector2(-0.07, -0.17) * size,
		center + Vector2(0.08, -0.03) * size,
		outline_color,
		maxf(1.5, outline_width * 0.85),
		true
	)

	# Top finial orb
	canvas.draw_circle(finial_pos, finial_r, fill_color)
	canvas.draw_arc(finial_pos, finial_r, 0.0, TAU, 16, outline_color, outline_width, true)


static func _draw_queen(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var queen_norm := PackedVector2Array([
		Vector2(-0.34, -0.24),
		Vector2(-0.18, -0.02),
		Vector2(-0.16, -0.34),
		Vector2(-0.06, -0.04),
		Vector2(0.0, -0.38),
		Vector2(0.06, -0.04),
		Vector2(0.16, -0.34),
		Vector2(0.18, -0.02),
		Vector2(0.34, -0.24),
		Vector2(0.24, 0.18),
		Vector2(0.18, 0.25),
		Vector2(0.32, 0.32),
		Vector2(0.32, 0.42),
		Vector2(-0.32, 0.42),
		Vector2(-0.32, 0.32),
		Vector2(-0.18, 0.25),
		Vector2(-0.24, 0.18),
	])
	_draw_poly_with_outline(canvas, queen_norm, center, size, fill_color, outline_color, outline_width)

	# 5 crown pearls
	var pearl_r: float = maxf(1.8, 0.045 * size)
	var tips: Array[Vector2] = [
		Vector2(-0.34, -0.27),
		Vector2(-0.16, -0.37),
		Vector2(0.0, -0.41),
		Vector2(0.16, -0.37),
		Vector2(0.34, -0.27),
	]
	for tip: Vector2 in tips:
		var p: Vector2 = center + tip * size
		canvas.draw_circle(p, pearl_r, fill_color)
		canvas.draw_arc(p, pearl_r, 0.0, TAU, 12, outline_color, maxf(1.0, outline_width * 0.75), true)


static func _draw_king(
	canvas: CanvasItem,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var king_norm := PackedVector2Array([
		Vector2(-0.28, -0.14),
		Vector2(-0.12, -0.20),
		Vector2(0.0, -0.14),
		Vector2(0.12, -0.20),
		Vector2(0.28, -0.14),
		Vector2(0.34, -0.02),
		Vector2(0.24, 0.20),
		Vector2(0.32, 0.30),
		Vector2(0.32, 0.42),
		Vector2(-0.32, 0.42),
		Vector2(-0.32, 0.30),
		Vector2(-0.24, 0.20),
		Vector2(-0.34, -0.02),
	])
	_draw_poly_with_outline(canvas, king_norm, center, size, fill_color, outline_color, outline_width)

	# Imperial cross at top
	var cross_w: float = maxf(2.0, outline_width * 1.15)
	canvas.draw_line(
		center + Vector2(0.0, -0.44) * size,
		center + Vector2(0.0, -0.16) * size,
		outline_color,
		cross_w,
		true
	)
	canvas.draw_line(
		center + Vector2(-0.10, -0.34) * size,
		center + Vector2(0.10, -0.34) * size,
		outline_color,
		cross_w,
		true
	)
	canvas.draw_line(
		center + Vector2(0.0, -0.42) * size,
		center + Vector2(0.0, -0.18) * size,
		fill_color,
		maxf(1.2, cross_w * 0.55),
		true
	)
	canvas.draw_line(
		center + Vector2(-0.08, -0.34) * size,
		center + Vector2(0.08, -0.34) * size,
		fill_color,
		maxf(1.2, cross_w * 0.55),
		true
	)


static func _transform_pts(norm_pts: PackedVector2Array, center: Vector2, size: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(norm_pts.size())
	for i: int in range(norm_pts.size()):
		out[i] = center + norm_pts[i] * size
	return out


static func _draw_poly_with_outline(
	canvas: CanvasItem,
	norm_pts: PackedVector2Array,
	center: Vector2,
	size: float,
	fill_color: Color,
	outline_color: Color,
	outline_width: float
) -> void:
	var pts: PackedVector2Array = _transform_pts(norm_pts, center, size)
	canvas.draw_colored_polygon(pts, fill_color)
	if outline_width > 0.0 and pts.size() >= 2:
		var closed := PackedVector2Array(pts)
		closed.append(pts[0])
		canvas.draw_polyline(closed, outline_color, outline_width, true)


class PieceIconControl extends Control:
	var piece_kind: int = PieceKind.PAWN
	var fill_color: Color = Color(0.98, 0.99, 1.0, 1.0)
	var outline_color: Color = Color(0.08, 0.10, 0.16, 0.96)
	var icon_scale: float = 0.78

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func configure(p_kind: int, p_fill: Color = Color(0.98, 0.99, 1.0, 1.0), p_outline: Color = Color(0.08, 0.10, 0.16, 0.96)) -> void:
		piece_kind = p_kind
		fill_color = p_fill
		outline_color = p_outline
		queue_redraw()

	func _draw() -> void:
		var icon_size: float = minf(size.x, size.y) * icon_scale
		if icon_size <= 1.0:
			return
		ChessPieceIcons.draw_piece(self, piece_kind, size * 0.5, icon_size, fill_color, outline_color, 2.0)


class SpeakerIconControl extends Control:
	var is_muted: bool = false
	var icon_color: Color = Color(0.95, 0.97, 1.0, 1.0)
	var icon_scale: float = 0.62

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_muted(muted: bool) -> void:
		is_muted = muted
		queue_redraw()

	func _draw() -> void:
		var icon_size: float = minf(size.x, size.y) * icon_scale
		if icon_size <= 1.0:
			return
		ChessPieceIcons.draw_speaker_icon(self, size * 0.5, icon_size, is_muted, icon_color)
