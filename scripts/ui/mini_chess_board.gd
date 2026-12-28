class_name MiniChessBoard
extends Control
## Interactive 8x8 mini chessboard for Mate-in-1 Black Tile puzzles.
## Parses FEN strings, draws coordinates (a-h / 1-8) and vector pieces via ChessPieceIcons,
## and supports two-tap move selection (origin -> target) that emits UCI strings like "f2f7".

signal move_selected(uci: String)
signal selection_changed(from_sq: String, to_sq: String)

const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")

const COLOR_LIGHT_SQ := Color("#DFD6C5")
const COLOR_DARK_SQ := Color("#6E6053")
const COLOR_FROM_FILL := Color(0.784, 0.635, 0.322, 0.45)
const COLOR_FROM_BORDER := Color("#C8A252")
const COLOR_TO_FILL := Color(0.298, 0.604, 0.416, 0.42)
const COLOR_TO_BORDER := Color("#4C9A6A")
const COLOR_HINT_EMPTY := Color(0.298, 0.604, 0.416, 0.55)
const COLOR_HINT_CAPTURE := Color(0.784, 0.294, 0.294, 0.72)
const COLOR_ARROW := Color("#C8A252")
const COLOR_COORD_TEXT := Color("#A8A095")

var _fen: String = ""
var _pieces: Dictionary = {}
var _side_to_move: String = "w"
var _from_coord: Vector2i = Vector2i(-1, -1)
var _to_coord: Vector2i = Vector2i(-1, -1)
var _hint_from_coord: Vector2i = Vector2i(-1, -1)
var _valid_targets: Array[Vector2i] = []
var _interactive: bool = true

var _board_origin: Vector2 = Vector2.ZERO
var _tile_size: float = 44.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	custom_minimum_size = Vector2(240, 240)
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	resized.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED or what == NOTIFICATION_RESIZED:
		if is_visible_in_tree():
			queue_redraw()


static func is_valid_square(coord: Vector2i) -> bool:
	return coord.x >= 0 and coord.x < 8 and coord.y >= 0 and coord.y < 8


static func coord_to_algebraic(coord: Vector2i) -> String:
	if not is_valid_square(coord):
		return ""
	var files := "abcdefgh"
	return "%s%d" % [files.substr(coord.x, 1), coord.y + 1]


static func algebraic_to_coord(sq: String) -> Vector2i:
	var cleaned: String = sq.strip_edges().to_lower()
	if cleaned.length() != 2:
		return Vector2i(-1, -1)
	var files := "abcdefgh"
	var file_idx: int = files.find(cleaned.substr(0, 1))
	var rank_str: String = cleaned.substr(1, 1)
	if file_idx < 0 or not rank_str.is_valid_int():
		return Vector2i(-1, -1)
	var rank_idx: int = rank_str.to_int() - 1
	var coord := Vector2i(file_idx, rank_idx)
	return coord if is_valid_square(coord) else Vector2i(-1, -1)


static func parse_fen(fen: String) -> Dictionary:
	var pieces: Dictionary = {}
	var side_to_move: String = "w"
	var trimmed: String = fen.strip_edges()
	if trimmed.is_empty():
		return {
			"pieces": pieces,
			"side_to_move": side_to_move,
		}

	var parts: PackedStringArray = trimmed.split(" ")
	if parts.size() >= 2:
		var s: String = parts[1].strip_edges().to_lower()
		if s == "w" or s == "b":
			side_to_move = s

	var ranks: PackedStringArray = parts[0].split("/")
	for rank_idx_top: int in range(mini(8, ranks.size())):
		var board_y: int = 7 - rank_idx_top
		var rank_str: String = ranks[rank_idx_top]
		var file_x: int = 0
		for ch_idx: int in range(rank_str.length()):
			if file_x >= 8:
				break
			var ch: String = rank_str.substr(ch_idx, 1)
			if ch.is_valid_int():
				file_x += ch.to_int()
			else:
				var kind: int = ChessPieceIcons.fen_char_to_kind(ch)
				if kind >= 0:
					pieces[Vector2i(file_x, board_y)] = {
						"code": ch,
						"is_white": (ch == ch.to_upper()),
						"kind": kind,
					}
				file_x += 1

	return {
		"pieces": pieces,
		"side_to_move": side_to_move,
	}


func set_fen(fen: String) -> void:
	_fen = fen
	var parsed: Dictionary = parse_fen(fen)
	_pieces = parsed.get("pieces", {})
	_side_to_move = str(parsed.get("side_to_move", "w"))
	_from_coord = Vector2i(-1, -1)
	_to_coord = Vector2i(-1, -1)
	_hint_from_coord = Vector2i(-1, -1)
	_valid_targets.clear()
	queue_redraw()


func set_hint_square(sq: String) -> void:
	_hint_from_coord = algebraic_to_coord(sq)
	queue_redraw()


func get_side_to_move() -> String:
	return _side_to_move


func get_piece_count() -> int:
	return _pieces.size()


func get_valid_targets() -> Array[Vector2i]:
	return _valid_targets.duplicate()


func get_basic_legal_targets(from_coord: Vector2i) -> Array[Vector2i]:
	return compute_basic_targets(_pieces, from_coord)


static func compute_basic_targets(pieces: Dictionary, from_coord: Vector2i) -> Array[Vector2i]:
	var targets: Array[Vector2i] = []
	if not is_valid_square(from_coord) or not pieces.has(from_coord):
		return targets

	var p_info: Dictionary = pieces[from_coord] as Dictionary
	var kind: int = int(p_info.get("kind", ChessPieceIcons.PieceKind.PAWN))
	var is_white: bool = bool(p_info.get("is_white", true))

	match kind:
		ChessPieceIcons.PieceKind.KING:
			for dx: int in range(-1, 2):
				for dy: int in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var dst := from_coord + Vector2i(dx, dy)
					if _can_land_basic(pieces, dst, is_white):
						targets.append(dst)
		ChessPieceIcons.PieceKind.KNIGHT:
			var offsets: Array[Vector2i] = [
				Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2),
				Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2),
			]
			for off: Vector2i in offsets:
				var dst := from_coord + off
				if _can_land_basic(pieces, dst, is_white):
					targets.append(dst)
		ChessPieceIcons.PieceKind.ROOK:
			_collect_ray_targets(pieces, from_coord, is_white, [
				Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			], targets)
		ChessPieceIcons.PieceKind.BISHOP:
			_collect_ray_targets(pieces, from_coord, is_white, [
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
			], targets)
		ChessPieceIcons.PieceKind.QUEEN:
			_collect_ray_targets(pieces, from_coord, is_white, [
				Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
			], targets)
		ChessPieceIcons.PieceKind.PAWN:
			var dir_y: int = 1 if is_white else -1
			var start_rank: int = 1 if is_white else 6
			var one_step := from_coord + Vector2i(0, dir_y)
			if is_valid_square(one_step) and not pieces.has(one_step):
				targets.append(one_step)
				var two_step := from_coord + Vector2i(0, dir_y * 2)
				if from_coord.y == start_rank and is_valid_square(two_step) and not pieces.has(two_step):
					targets.append(two_step)
			for cap_dx: int in [-1, 1]:
				var cap_sq := from_coord + Vector2i(cap_dx, dir_y)
				if is_valid_square(cap_sq) and pieces.has(cap_sq):
					var cap_info: Dictionary = pieces[cap_sq] as Dictionary
					if bool(cap_info.get("is_white", true)) != is_white:
						targets.append(cap_sq)

	return targets


static func _can_land_basic(pieces: Dictionary, dst: Vector2i, is_white: bool) -> bool:
	if not is_valid_square(dst):
		return false
	if not pieces.has(dst):
		return true
	var dst_info: Dictionary = pieces[dst] as Dictionary
	return bool(dst_info.get("is_white", true)) != is_white


static func _collect_ray_targets(
	pieces: Dictionary,
	from_coord: Vector2i,
	is_white: bool,
	dirs: Array[Vector2i],
	out_targets: Array[Vector2i]
) -> void:
	for dir: Vector2i in dirs:
		var cur := from_coord + dir
		while is_valid_square(cur):
			if not pieces.has(cur):
				out_targets.append(cur)
				cur += dir
			else:
				var dst_info: Dictionary = pieces[cur] as Dictionary
				if bool(dst_info.get("is_white", true)) != is_white:
					out_targets.append(cur)
				break


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	queue_redraw()


func clear_selection() -> void:
	_from_coord = Vector2i(-1, -1)
	_to_coord = Vector2i(-1, -1)
	_valid_targets.clear()
	selection_changed.emit("", "")
	queue_redraw()


func get_selected_uci() -> String:
	if not is_valid_square(_from_coord) or not is_valid_square(_to_coord):
		return ""
	return coord_to_algebraic(_from_coord) + coord_to_algebraic(_to_coord)


func set_move_from_uci(uci: String) -> void:
	var cleaned: String = uci.strip_edges().to_lower()
	if cleaned.length() < 4:
		if cleaned.length() == 2:
			var sq: Vector2i = algebraic_to_coord(cleaned)
			if is_valid_square(sq):
				_from_coord = sq
				_to_coord = Vector2i(-1, -1)
				queue_redraw()
				return
		_from_coord = Vector2i(-1, -1)
		_to_coord = Vector2i(-1, -1)
		queue_redraw()
		return

	var from_sq: Vector2i = algebraic_to_coord(cleaned.substr(0, 2))
	var to_sq: Vector2i = algebraic_to_coord(cleaned.substr(2, 2))
	if is_valid_square(from_sq) and is_valid_square(to_sq) and from_sq != to_sq:
		_from_coord = from_sq
		_to_coord = to_sq
	else:
		_from_coord = Vector2i(-1, -1)
		_to_coord = Vector2i(-1, -1)
	queue_redraw()


func select_coord(coord: Vector2i) -> String:
	if not is_valid_square(coord):
		return ""

	var is_friendly: bool = _is_side_to_move_piece(coord)

	if not is_valid_square(_from_coord):
		if is_friendly:
			_from_coord = coord
			_to_coord = Vector2i(-1, -1)
			_valid_targets = get_basic_legal_targets(_from_coord)
			selection_changed.emit(coord_to_algebraic(_from_coord), "")
			queue_redraw()
		return ""

	if coord == _from_coord:
		_from_coord = Vector2i(-1, -1)
		_to_coord = Vector2i(-1, -1)
		_valid_targets.clear()
		selection_changed.emit("", "")
		queue_redraw()
		return ""

	if is_friendly:
		_from_coord = coord
		_to_coord = Vector2i(-1, -1)
		_valid_targets = get_basic_legal_targets(_from_coord)
		selection_changed.emit(coord_to_algebraic(_from_coord), "")
		queue_redraw()
		return ""

	if not (coord in _valid_targets):
		return ""

	_to_coord = coord
	var uci: String = coord_to_algebraic(_from_coord) + coord_to_algebraic(_to_coord)
	selection_changed.emit(coord_to_algebraic(_from_coord), coord_to_algebraic(_to_coord))
	move_selected.emit(uci)
	queue_redraw()
	return uci


func _is_side_to_move_piece(coord: Vector2i) -> bool:
	if not _pieces.has(coord):
		return false
	var p_info: Dictionary = _pieces[coord] as Dictionary
	var is_white_piece: bool = bool(p_info.get("is_white", true))
	return (is_white_piece and _side_to_move == "w") or (not is_white_piece and _side_to_move == "b")


func _gui_input(event: InputEvent) -> void:
	if not _interactive:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var coord: Vector2i = _pixel_to_coord(mb.position)
			if is_valid_square(coord):
				select_coord(coord)
				accept_event()


func _compute_board_metrics() -> void:
	var pad_left: float = 28.0
	var pad_bottom: float = 28.0
	var pad_right: float = 10.0
	var pad_top: float = 10.0
	var draw_w: float = maxf(size.x, custom_minimum_size.x)
	var draw_h: float = maxf(size.y, custom_minimum_size.y)
	var avail_w: float = maxf(120.0, draw_w - pad_left - pad_right)
	var avail_h: float = maxf(120.0, draw_h - pad_top - pad_bottom)
	_tile_size = floorf(minf(avail_w, avail_h) / 8.0)
	_tile_size = maxf(18.0, _tile_size)

	var board_side: float = _tile_size * 8.0
	var total_w: float = pad_left + board_side + pad_right
	var total_h: float = pad_top + board_side + pad_bottom
	_board_origin = Vector2(
		floorf((draw_w - total_w) * 0.5) + pad_left,
		floorf((draw_h - total_h) * 0.5) + pad_top
	)


func _coord_to_rect(coord: Vector2i) -> Rect2:
	var visual_row: int = 7 - coord.y
	return Rect2(
		_board_origin.x + float(coord.x) * _tile_size,
		_board_origin.y + float(visual_row) * _tile_size,
		_tile_size,
		_tile_size
	)


func _pixel_to_coord(pixel: Vector2) -> Vector2i:
	_compute_board_metrics()
	var local: Vector2 = pixel - _board_origin
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var file_x: int = int(floorf(local.x / _tile_size))
	var visual_row: int = int(floorf(local.y / _tile_size))
	var rank_y: int = 7 - visual_row
	var coord := Vector2i(file_x, rank_y)
	return coord if is_valid_square(coord) else Vector2i(-1, -1)


func _draw() -> void:
	_compute_board_metrics()
	var board_side: float = _tile_size * 8.0
	var board_rect := Rect2(_board_origin, Vector2(board_side, board_side))
	draw_rect(board_rect.grow(3.0), Color("#181614"), true)

	var font: Font = ThemeDB.fallback_font
	var coord_font_size: int = maxi(14, int(_tile_size * 0.34))

	# Draw 64 squares
	for y: int in range(8):
		for x: int in range(8):
			var coord := Vector2i(x, y)
			var rect: Rect2 = _coord_to_rect(coord)
			var is_light: bool = ((x + y) % 2 == 1)
			draw_rect(rect, COLOR_LIGHT_SQ if is_light else COLOR_DARK_SQ, true)

	# Draw origin, legal target hints, & chosen target highlights
	if is_valid_square(_from_coord):
		var from_rect: Rect2 = _coord_to_rect(_from_coord)
		draw_rect(from_rect, COLOR_FROM_FILL, true)
		draw_rect(from_rect.grow(-2.0), COLOR_FROM_BORDER, false, 3.0)

		for hint_coord: Vector2i in _valid_targets:
			var h_rect: Rect2 = _coord_to_rect(hint_coord)
			if _pieces.has(hint_coord):
				draw_rect(h_rect, Color(COLOR_HINT_CAPTURE.r, COLOR_HINT_CAPTURE.g, COLOR_HINT_CAPTURE.b, 0.24), true)
				draw_arc(h_rect.get_center(), _tile_size * 0.42, 0.0, TAU, 24, COLOR_HINT_CAPTURE, 2.5, true)
			else:
				draw_rect(h_rect, Color(COLOR_HINT_EMPTY.r, COLOR_HINT_EMPTY.g, COLOR_HINT_EMPTY.b, 0.16), true)
				draw_circle(h_rect.get_center(), maxf(5.0, _tile_size * 0.15), COLOR_HINT_EMPTY)

	if is_valid_square(_hint_from_coord):
		var hint_rect: Rect2 = _coord_to_rect(_hint_from_coord)
		draw_rect(hint_rect, Color(0.24, 0.92, 1.0, 0.36), true)
		draw_rect(hint_rect.grow(-2.0), Color(0.32, 0.96, 1.0, 0.95), false, 3.5)

	if is_valid_square(_to_coord):
		var to_rect: Rect2 = _coord_to_rect(_to_coord)
		draw_rect(to_rect, COLOR_TO_FILL, true)
		draw_rect(to_rect.grow(-2.0), COLOR_TO_BORDER, false, 3.0)

	# Draw directional arrow if both squares are chosen
	if is_valid_square(_from_coord) and is_valid_square(_to_coord) and _from_coord != _to_coord:
		var p_from: Vector2 = _coord_to_rect(_from_coord).get_center()
		var p_to: Vector2 = _coord_to_rect(_to_coord).get_center()
		draw_line(p_from, p_to, COLOR_ARROW, maxf(3.0, _tile_size * 0.08), true)
		var dir: Vector2 = (p_to - p_from).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var arrow_len: float = maxf(8.0, _tile_size * 0.24)
		var tip: Vector2 = p_to - dir * (_tile_size * 0.14)
		var pts := PackedVector2Array([
			tip,
			tip - dir * arrow_len + perp * (arrow_len * 0.55),
			tip - dir * arrow_len - perp * (arrow_len * 0.55),
		])
		draw_colored_polygon(pts, COLOR_ARROW)

	# Draw pieces on top
	for coord_key: Vector2i in _pieces.keys():
		var p_info: Dictionary = _pieces[coord_key]
		var kind: int = int(p_info.get("kind", ChessPieceIcons.PieceKind.PAWN))
		var is_white_piece: bool = bool(p_info.get("is_white", true))
		var rect: Rect2 = _coord_to_rect(coord_key)
		var fill_col: Color = Color(0.98, 0.98, 0.95, 1.0) if is_white_piece else Color(0.13, 0.15, 0.20, 1.0)
		var out_col: Color = Color(0.10, 0.12, 0.16, 1.0) if is_white_piece else Color(0.92, 0.95, 1.0, 0.95)
		ChessPieceIcons.draw_piece(self, kind, rect.get_center(), _tile_size * 0.78, fill_col, out_col, 1.8)

	# Draw rank labels (1-8) on left and file labels (a-h) on bottom
	for rank_y: int in range(8):
		var rect: Rect2 = _coord_to_rect(Vector2i(0, rank_y))
		var rank_str: String = str(rank_y + 1)
		var pos := Vector2(_board_origin.x - 20.0, rect.get_center().y + float(coord_font_size) * 0.35)
		draw_string(font, pos, rank_str, HORIZONTAL_ALIGNMENT_LEFT, -1, coord_font_size, COLOR_COORD_TEXT)

	var files := "abcdefgh"
	for file_x: int in range(8):
		var rect: Rect2 = _coord_to_rect(Vector2i(file_x, 0))
		var file_str: String = files.substr(file_x, 1)
		var text_w: float = font.get_string_size(file_str, HORIZONTAL_ALIGNMENT_LEFT, -1, coord_font_size).x
		var pos := Vector2(rect.get_center().x - text_w * 0.5, _board_origin.y + board_side + float(coord_font_size) + 4.0)
		draw_string(font, pos, file_str, HORIZONTAL_ALIGNMENT_LEFT, -1, coord_font_size, COLOR_COORD_TEXT)
