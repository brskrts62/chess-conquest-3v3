class_name BoardView
extends Control
## Visual 8x10 board renderer and click/tap input handler for Chess Conquest 3v3.
## Draws checkerboard squares, team territory overlays, King bases, fortifications,
## 3 Power Star tiles, supply-cut warnings, pieces, and valid move highlights.

signal move_selected(piece_id: String, target_coord: Vector2i)
signal piece_clicked(piece_id: String)
signal invalid_piece_tapped(clicked_piece_id: String, coord: Vector2i)

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")

const COLOR_WHITE_TILE := Color(0.88, 0.87, 0.82, 1.0)
const COLOR_BLACK_TILE := Color(0.32, 0.35, 0.42, 1.0)
const COLOR_ALPHA_OVERLAY := Color(0.16, 0.48, 0.92, 0.44)
const COLOR_BRAVO_OVERLAY := Color(0.88, 0.24, 0.24, 0.44)
const COLOR_VALID_MOVE := Color(0.18, 0.86, 0.38, 0.52)
const COLOR_VALID_BORDER := Color(0.10, 0.95, 0.35, 0.98)
const COLOR_LOCKED_TARGET := Color(0.15, 0.90, 0.95, 0.98)
const COLOR_SUPPLY_WARN := Color(1.0, 0.62, 0.12, 0.98)
const COLOR_STAR_ACTIVE := Color(1.0, 0.84, 0.15, 1.0)
const COLOR_STAR_IDLE := Color(0.82, 0.70, 0.30, 0.78)
const COLOR_KING_GOLD := Color(1.0, 0.82, 0.20, 1.0)
const ATTENTION_FLASH_DURATION: float = 0.6

var _board: BoardState = null
var _human_piece_id: String = "alpha_0"
var _valid_moves: Array[Vector2i] = []
var _show_valid_moves: bool = true
var _locked_target: Vector2i = Vector2i(-1, -1)
var _interactive: bool = true
var _resolution_highlights: Array[Dictionary] = []

var _board_origin: Vector2 = Vector2.ZERO
var _tile_size: float = 96.0
var _pulse_time: float = 0.0
var _attention_flash_remaining: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	resized.connect(queue_redraw)
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	set_process(_interactive or _attention_flash_remaining > 0.0)


func _process(delta: float) -> void:
	if _interactive:
		_pulse_time += delta
	if _attention_flash_remaining > 0.0:
		_attention_flash_remaining = maxf(0.0, _attention_flash_remaining - delta)
	if _interactive or _attention_flash_remaining > 0.0:
		queue_redraw()
	else:
		set_process(false)
		queue_redraw()


func set_board_state(board: BoardState, human_piece_id: String = "alpha_0") -> void:
	_board = board
	_human_piece_id = human_piece_id
	queue_redraw()


func set_valid_moves(moves: Array[Vector2i]) -> void:
	_valid_moves = moves.duplicate()
	_show_valid_moves = true
	queue_redraw()


func set_locked_target(coord: Vector2i) -> void:
	_locked_target = coord
	queue_redraw()


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	if not enabled:
		_attention_flash_remaining = 0.0
	set_process(_interactive or _attention_flash_remaining > 0.0)
	queue_redraw()


func trigger_local_piece_attention(duration: float = ATTENTION_FLASH_DURATION) -> void:
	_attention_flash_remaining = maxf(_attention_flash_remaining, duration)
	set_process(true)
	queue_redraw()


func is_attention_flash_active() -> bool:
	return _attention_flash_remaining > 0.0


func _on_locale_changed(_new_locale: String) -> void:
	queue_redraw()


func set_resolution_highlights(highlights: Array[Dictionary]) -> void:
	_resolution_highlights = highlights.duplicate(true)
	queue_redraw()


func clear_resolution_highlights() -> void:
	if _resolution_highlights.is_empty():
		return
	_resolution_highlights.clear()
	queue_redraw()


func refresh_view() -> void:
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not _interactive or _board == null:
		return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var coord: Vector2i = _pixel_to_coord(mb.position)
			if not GameTypes.is_valid_coord(coord):
				return
			_handle_tile_click(coord)
			accept_event()


func _handle_tile_click(coord: Vector2i) -> void:
	var human_piece: BoardState.PieceState = _board.get_piece(_human_piece_id)
	if human_piece != null and coord == human_piece.coord:
		_show_valid_moves = not _show_valid_moves
		piece_clicked.emit(_human_piece_id)
		var sfx: Node = get_node_or_null("/root/SfxManager")
		if sfx != null and sfx.has_method("play_tile_select"):
			sfx.call("play_tile_select")
		queue_redraw()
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


func _compute_board_metrics() -> void:
	var avail_w: float = maxf(64.0, size.x - 8.0)
	var avail_h: float = maxf(80.0, size.y - 8.0)
	_tile_size = floorf(minf(avail_w / float(GameTypes.BOARD_WIDTH), avail_h / float(GameTypes.BOARD_HEIGHT)))
	_tile_size = maxf(24.0, _tile_size)

	var total_w: float = _tile_size * float(GameTypes.BOARD_WIDTH)
	var total_h: float = _tile_size * float(GameTypes.BOARD_HEIGHT)
	_board_origin = Vector2(
		floorf((size.x - total_w) * 0.5),
		floorf((size.y - total_h) * 0.5)
	)


func _coord_to_rect(coord: Vector2i) -> Rect2:
	# y=9 (Bravo back row) is at the top; y=0 (Alpha back row) is at the bottom.
	var visual_row: int = (GameTypes.BOARD_HEIGHT - 1) - coord.y
	var pos := Vector2(
		_board_origin.x + float(coord.x) * _tile_size,
		_board_origin.y + float(visual_row) * _tile_size
	)
	return Rect2(pos, Vector2(_tile_size, _tile_size))


func _pixel_to_coord(pixel: Vector2) -> Vector2i:
	_compute_board_metrics()
	var local: Vector2 = pixel - _board_origin
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var x: int = int(floorf(local.x / _tile_size))
	var visual_row: int = int(floorf(local.y / _tile_size))
	var y: int = (GameTypes.BOARD_HEIGHT - 1) - visual_row
	var coord := Vector2i(x, y)
	return coord if GameTypes.is_valid_coord(coord) else Vector2i(-1, -1)


func _draw() -> void:
	_compute_board_metrics()
	var total_w: float = _tile_size * float(GameTypes.BOARD_WIDTH)
	var total_h: float = _tile_size * float(GameTypes.BOARD_HEIGHT)
	var board_rect := Rect2(_board_origin, Vector2(total_w, total_h))

	# Outer board frame.
	draw_rect(board_rect.grow(4.0), Color(0.10, 0.11, 0.14, 1.0), true)

	if _board == null:
		return

	var font: Font = ThemeDB.fallback_font
	var badge_font_size: int = maxi(14, int(_tile_size * 0.24))

	# 1) Draw all 80 tiles.
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = _board.get_tile(coord)
			if tile == null:
				continue
			var rect: Rect2 = _coord_to_rect(coord)

			# Base checkerboard color.
			var base_col: Color = COLOR_WHITE_TILE if tile.base_color_type == GameTypes.TileType.WHITE else COLOR_BLACK_TILE
			draw_rect(rect, base_col, true)

			# Team territory tint.
			if tile.owner_team == GameTypes.Team.ALPHA:
				draw_rect(rect, COLOR_ALPHA_OVERLAY, true)
			elif tile.owner_team == GameTypes.Team.BRAVO:
				draw_rect(rect, COLOR_BRAVO_OVERLAY, true)

			# Subtle grid line.
			draw_rect(rect, Color(0.08, 0.09, 0.12, 0.45), false, 1.0)

			# Special Power Star marker.
			if tile.is_power_star():
				var star_col: Color = COLOR_STAR_ACTIVE if tile.power_star_active else COLOR_STAR_IDLE
				_draw_star(rect.get_center(), _tile_size * 0.30, _tile_size * 0.13, star_col)

			# King Base crown + HP bar.
			if tile.is_king_base():
				draw_rect(rect.grow(-2.0), COLOR_KING_GOLD, false, 3.0)
				ChessPieceIcons.draw_piece(
					self,
					ChessPieceIcons.PieceKind.KING,
					rect.get_center() + Vector2(0.0, -_tile_size * 0.04),
					_tile_size * 0.56,
					COLOR_KING_GOLD,
					Color(0.16, 0.11, 0.03, 0.96),
					2.0
				)
				_draw_king_hp_bar(rect, tile.king_hp, font, badge_font_size)

			# Fortification shield badge (+HP).
			if tile.fortification_hp > 0:
				_draw_fortification_badge(rect, tile.fortification_hp, font, badge_font_size)

			# Supply-cut (isolated) warning.
			if tile.owner_team != GameTypes.Team.NONE and not tile.is_supplied:
				_draw_supply_cut_warning(rect, font, badge_font_size)

	# 2) Highlight valid moves for the human piece.
	if _interactive and _show_valid_moves:
		for move_coord: Vector2i in _valid_moves:
			var m_rect: Rect2 = _coord_to_rect(move_coord)
			draw_rect(m_rect, COLOR_VALID_MOVE, true)
			draw_rect(m_rect.grow(-3.0), COLOR_VALID_BORDER, false, 3.5)

	# 3) Highlight locked target square.
	if GameTypes.is_valid_coord(_locked_target):
		var l_rect: Rect2 = _coord_to_rect(_locked_target)
		draw_rect(l_rect.grow(-4.0), COLOR_LOCKED_TARGET, false, 4.5)

	# 3.5) Draw resolution phase attack lines and target highlights.
	_draw_resolution_highlights(font, badge_font_size)

	# 4) Draw all pieces on top.
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in _board.get_team_pieces(team):
			_draw_piece(piece, font)

	# 5) Draw resolution target badges on top of pieces.
	_draw_resolution_badges(font, badge_font_size)


func _draw_piece(piece: BoardState.PieceState, font: Font) -> void:
	var rect: Rect2 = _coord_to_rect(piece.coord)
	var center: Vector2 = rect.get_center()
	var radius: float = _tile_size * 0.38
	var is_human: bool = piece.piece_id == _human_piece_id

	# Human highlight halo, subtle selection pulse, and attention flash.
	if is_human:
		var pulse: float = (0.5 + 0.5 * sin(_pulse_time * 3.2)) if _interactive else 0.0
		var flash_t: float = clampf(_attention_flash_remaining / ATTENTION_FLASH_DURATION, 0.0, 1.0)
		if flash_t > 0.0:
			draw_rect(rect.grow(-2.0), Color(1.0, 0.90, 0.25, 0.95 * flash_t), false, maxf(3.0, _tile_size * 0.05))
		if _interactive or flash_t > 0.0:
			var pulse_r: float = radius + maxf(7.0, _tile_size * 0.09) + pulse * (_tile_size * 0.04) + flash_t * (_tile_size * 0.05)
			var pulse_col := Color(1.0, 0.88, 0.24, maxf(0.28 + 0.34 * pulse, 0.92 * flash_t))
			draw_arc(center, pulse_r, 0.0, TAU, 36, pulse_col, 2.5 + 2.5 * flash_t, true)
		draw_circle(center, radius + maxf(5.0, _tile_size * 0.06), COLOR_KING_GOLD)

	var fill_col: Color = Color(0.14, 0.44, 0.90, 1.0) if piece.team == GameTypes.Team.ALPHA else Color(0.84, 0.20, 0.22, 1.0)
	var border_col: Color = Color(0.95, 0.97, 1.0, 0.95)
	draw_circle(center, radius, fill_col)
	draw_arc(center, radius, 0.0, TAU, 36, border_col, 2.5, true)

	ChessPieceIcons.draw_role(
		self,
		piece.role,
		center,
		_tile_size * 0.56,
		Color(0.98, 0.99, 1.0, 1.0),
		Color(0.08, 0.10, 0.16, 0.96),
		2.0
	)

	if is_human:
		_draw_local_you_badge(rect, font)


func _get_role_code(role: int) -> String:
	match role:
		GameTypes.PieceRole.KNIGHT:
			return "N"
		GameTypes.PieceRole.ROOK:
			return "R"
		GameTypes.PieceRole.BISHOP:
			return "B"
		GameTypes.PieceRole.QUEEN:
			return "Q"
		GameTypes.PieceRole.PAWN:
			return "P"
	return "?"


func _draw_star(center: Vector2, outer_r: float, inner_r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i: int in range(10):
		var angle: float = -PI * 0.5 + float(i) * (PI / 5.0)
		var r: float = outer_r if i % 2 == 0 else inner_r
		pts.append(center + Vector2(cos(angle), sin(angle)) * r)
	draw_colored_polygon(pts, color)


func _draw_crown(center: Vector2, width: float, color: Color) -> void:
	var hw: float = width * 0.5
	var hh: float = width * 0.35
	var pts := PackedVector2Array([
		center + Vector2(-hw, hh),
		center + Vector2(-hw, -hh * 0.5),
		center + Vector2(-hw * 0.45, hh * 0.1),
		center + Vector2(0.0, -hh),
		center + Vector2(hw * 0.45, hh * 0.1),
		center + Vector2(hw, -hh * 0.5),
		center + Vector2(hw, hh),
	])
	draw_colored_polygon(pts, color)


func _draw_king_hp_bar(rect: Rect2, king_hp: int, font: Font, font_size: int) -> void:
	var bar_h: float = maxf(10.0, _tile_size * 0.14)
	var bar_rect := Rect2(
		rect.position.x + 5.0,
		rect.end.y - bar_h - 4.0,
		rect.size.x - 10.0,
		bar_h
	)
	draw_rect(bar_rect, Color(0.08, 0.08, 0.10, 0.92), true)
	var ratio: float = clampf(float(king_hp) / float(GameTypes.KING_INITIAL_HP), 0.0, 1.0)
	var fill_rect := Rect2(bar_rect.position, Vector2(bar_rect.size.x * ratio, bar_rect.size.y))
	var hp_col: Color = Color(0.22, 0.85, 0.35, 1.0) if king_hp > 1 else Color(0.95, 0.25, 0.20, 1.0)
	draw_rect(fill_rect, hp_col, true)

	var label_str: String = "%d/%d" % [king_hp, GameTypes.KING_INITIAL_HP]
	draw_string(
		font,
		Vector2(rect.position.x + 5.0, rect.position.y + float(font_size) + 3.0),
		label_str,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		font_size,
		Color.WHITE
	)


static func get_resolution_badge_rect(tile_rect: Rect2) -> Rect2:
	var pill_w: float = clampf(tile_rect.size.x * 0.42, 24.0, tile_rect.size.x * 0.46)
	var pill_h: float = clampf(tile_rect.size.y * 0.24, 16.0, tile_rect.size.y * 0.28)
	return Rect2(tile_rect.position.x + 3.0, tile_rect.position.y + 3.0, pill_w, pill_h)


static func get_fortification_badge_rect(tile_rect: Rect2) -> Rect2:
	var side: float = clampf(tile_rect.size.x * 0.34, 18.0, tile_rect.size.x * 0.38)
	return Rect2(tile_rect.end.x - side - 3.0, tile_rect.position.y + 3.0, side, side)


static func get_local_you_badge_rect(tile_rect: Rect2) -> Rect2:
	var badge_w: float = minf(maxf(tile_rect.size.x * 0.56, 26.0), tile_rect.size.x - 4.0)
	var badge_h: float = minf(maxf(tile_rect.size.y * 0.23, 13.0), tile_rect.size.y * 0.28)
	var x: float = tile_rect.position.x + (tile_rect.size.x - badge_w) * 0.5
	var y: float = tile_rect.end.y - badge_h - 2.0
	return Rect2(x, y, badge_w, badge_h)


func _draw_local_you_badge(tile_rect: Rect2, font: Font) -> void:
	var badge_rect: Rect2 = get_local_you_badge_rect(tile_rect)
	draw_rect(badge_rect, Color(0.08, 0.10, 0.15, 0.92), true)
	draw_rect(badge_rect, COLOR_KING_GOLD, false, 1.5)
	var label_text: String = TranslationServer.translate("LOBBY_BADGE_YOU")
	var f_size: int = maxi(10, int(badge_rect.size.y * 0.68))
	draw_string(
		font,
		Vector2(badge_rect.position.x, badge_rect.get_center().y + float(f_size) * 0.36),
		label_text,
		HORIZONTAL_ALIGNMENT_CENTER,
		badge_rect.size.x,
		f_size,
		COLOR_KING_GOLD
	)


func _draw_fortification_badge(rect: Rect2, fort_hp: int, font: Font, font_size: int) -> void:
	var badge_rect: Rect2 = get_fortification_badge_rect(rect)
	var s_center: Vector2 = badge_rect.get_center()
	var r: float = badge_rect.size.x * 0.48
	var pts := PackedVector2Array([
		s_center + Vector2(-r, -r * 0.8),
		s_center + Vector2(r, -r * 0.8),
		s_center + Vector2(r, r * 0.2),
		s_center + Vector2(0.0, r * 1.1),
		s_center + Vector2(-r, r * 0.2),
	])
	draw_colored_polygon(pts, Color(0.22, 0.72, 0.95, 0.96))
	var f_size: int = maxi(11, font_size - 3)
	draw_string(
		font,
		Vector2(badge_rect.position.x, s_center.y + float(f_size) * 0.35),
		"+%d" % fort_hp,
		HORIZONTAL_ALIGNMENT_CENTER,
		badge_rect.size.x,
		f_size,
		Color.WHITE
	)


func _draw_supply_cut_warning(rect: Rect2, font: Font, font_size: int) -> void:
	draw_rect(rect.grow(-3.0), COLOR_SUPPLY_WARN, false, 3.5)
	var corner := Vector2(rect.position.x + 6.0, rect.position.y + float(font_size) + 4.0)
	draw_string(font, corner, "!", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size + 4, COLOR_SUPPLY_WARN)


func _get_resolution_color(kind: String, team: int) -> Color:
	match kind:
		"capture":
			return Color(0.22, 0.92, 0.45, 0.96) if team == GameTypes.Team.ALPHA else Color(1.0, 0.42, 0.35, 0.96)
		"damage":
			return Color(1.0, 0.56, 0.16, 0.98)
		"duel_win":
			return Color(1.0, 0.84, 0.22, 0.98)
		"duel_draw":
			return Color(0.95, 0.85, 0.35, 0.92)
		"castle":
			return Color(0.35, 0.85, 1.0, 0.98)
		"fail":
			return Color(0.62, 0.65, 0.72, 0.85)
	return Color.WHITE


func _draw_resolution_highlights(font: Font, _font_size: int) -> void:
	if _resolution_highlights.is_empty():
		return

	for item: Dictionary in _resolution_highlights:
		var kind: String = str(item.get("kind", ""))
		var team: int = int(item.get("team", GameTypes.Team.NONE))
		var from_coord: Vector2i = item.get("from_coord", Vector2i(-1, -1))
		var target_coord: Vector2i = item.get("target_coord", Vector2i(-1, -1))
		var col: Color = _get_resolution_color(kind, team)

		if GameTypes.is_valid_coord(target_coord):
			var t_rect: Rect2 = _coord_to_rect(target_coord)
			var fill_col := Color(col.r, col.g, col.b, 0.26)
			draw_rect(t_rect, fill_col, true)
			draw_rect(t_rect.grow(-3.0), col, false, 4.5)

		if GameTypes.is_valid_coord(from_coord) and GameTypes.is_valid_coord(target_coord) and from_coord != target_coord:
			var p_from: Vector2 = _coord_to_rect(from_coord).get_center()
			var p_to: Vector2 = _coord_to_rect(target_coord).get_center()
			draw_line(p_from, p_to, col, 4.5, true)
			var dir: Vector2 = (p_to - p_from).normalized()
			var perp := Vector2(-dir.y, dir.x)
			var arrow_len: float = maxf(10.0, _tile_size * 0.18)
			var tip: Vector2 = p_to - dir * (_tile_size * 0.14)
			var pts := PackedVector2Array([
				tip,
				tip - dir * arrow_len + perp * (arrow_len * 0.55),
				tip - dir * arrow_len - perp * (arrow_len * 0.55),
			])
			draw_colored_polygon(pts, col)

	var _unused_font: Font = font


func _draw_resolution_badges(font: Font, font_size: int) -> void:
	if _resolution_highlights.is_empty():
		return

	for item: Dictionary in _resolution_highlights:
		var target_coord: Vector2i = item.get("target_coord", Vector2i(-1, -1))
		if not GameTypes.is_valid_coord(target_coord):
			continue
		var kind: String = str(item.get("kind", ""))
		var team: int = int(item.get("team", GameTypes.Team.NONE))
		var badge: String = str(item.get("badge", ""))
		if badge.is_empty():
			continue

		var rect: Rect2 = _coord_to_rect(target_coord)
		var col: Color = _get_resolution_color(kind, team)
		var pill_rect: Rect2 = get_resolution_badge_rect(rect)
		draw_rect(pill_rect, Color(0.06, 0.08, 0.12, 0.90), true)
		draw_rect(pill_rect, col, false, 2.0)
		var f_size: int = maxi(11, font_size - 3)
		draw_string(
			font,
			Vector2(pill_rect.position.x, pill_rect.get_center().y + float(f_size) * 0.36),
			badge,
			HORIZONTAL_ALIGNMENT_CENTER,
			pill_rect.size.x,
			f_size,
			col
		)
