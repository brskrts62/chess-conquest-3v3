class_name BoardView
extends Control
## Visual 8x10 board renderer and click/tap input handler for Chess Conquest 3v3.
## Draws checkerboard squares, team territory overlays, King bases, fortifications,
## 3 Power Star tiles, supply-cut warnings, pieces, and valid move highlights.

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

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")

const COLOR_WHITE_TILE := Color(0.88, 0.87, 0.82, 1.0)
const COLOR_BLACK_TILE := Color(0.32, 0.35, 0.42, 1.0)
const COLOR_ALPHA_OVERLAY := Color(0.16, 0.48, 0.92, 0.44)
const COLOR_BRAVO_OVERLAY := Color(0.88, 0.24, 0.24, 0.44)
const COLOR_VALID_MOVE := Color(0.18, 0.86, 0.38, 0.52)
const COLOR_VALID_BORDER := Color(0.10, 0.95, 0.35, 0.98)
const COLOR_SUGGESTION_TILE := Color(0.28, 0.72, 0.96, 0.30)
const COLOR_SUGGESTION_BORDER := Color(0.45, 0.85, 1.0, 0.88)
const COLOR_LOCKED_TARGET := Color(0.15, 0.90, 0.95, 0.98)
const COLOR_SUPPLY_WARN := Color(1.0, 0.62, 0.12, 0.98)
const COLOR_STAR_ACTIVE := Color(1.0, 0.84, 0.15, 1.0)
const COLOR_STAR_IDLE := Color(0.82, 0.70, 0.30, 0.78)
const COLOR_KING_GOLD := Color(1.0, 0.82, 0.20, 1.0)
const ATTENTION_FLASH_DURATION: float = 0.6

var _board: BoardState = null
var _human_piece_id: String = "alpha_0"
var _controlled_team: int = GameTypes.Team.ALPHA
var _selected_from_coord: Vector2i = Vector2i(-1, -1)
var _capture_move_coords: Dictionary = {}
var _valid_moves: Array[Vector2i] = []
var _show_valid_moves: bool = true
var _king_escape_moves: Array[Vector2i] = []
var _king_escape_mode: bool = false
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
var _manual_flip_override: bool = false
var _show_coordinates: bool = true

var _board_origin: Vector2 = Vector2.ZERO
var _tile_size: float = 96.0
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
	set_process(_interactive or _attention_flash_remaining > 0.0 or has_active_visual_effects())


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
	if _interactive or _attention_flash_remaining > 0.0 or has_active_visual_effects():
		queue_redraw()
	else:
		set_process(false)
		queue_redraw()


func set_board_state(board: BoardState, human_piece_id: String = "alpha_0") -> void:
	_board = board
	_human_piece_id = human_piece_id
	_flipped_perspective = (human_piece_id.begins_with("bravo")) != _manual_flip_override
	if _selected_piece_id.is_empty():
		_selected_piece_id = human_piece_id
	queue_redraw()


func set_perspective_flipped(flipped: bool) -> void:
	if _flipped_perspective == flipped:
		return
	_flipped_perspective = flipped
	queue_redraw()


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
	queue_redraw()


func are_coordinates_visible() -> bool:
	return _show_coordinates


static func map_grid_to_display(coord: Vector2i, flipped: bool) -> Vector2i:
	if flipped:
		return Vector2i((GameTypes.BOARD_WIDTH - 1) - coord.x, coord.y)
	return Vector2i(coord.x, (GameTypes.BOARD_HEIGHT - 1) - coord.y)


static func map_display_to_grid(display_coord: Vector2i, flipped: bool) -> Vector2i:
	if flipped:
		return Vector2i((GameTypes.BOARD_WIDTH - 1) - display_coord.x, display_coord.y)
	return Vector2i(display_coord.x, (GameTypes.BOARD_HEIGHT - 1) - display_coord.y)


func grid_to_display(coord: Vector2i) -> Vector2i:
	return map_grid_to_display(coord, _flipped_perspective)


func display_to_grid(display_coord: Vector2i) -> Vector2i:
	return map_display_to_grid(display_coord, _flipped_perspective)


func set_active_stage_piece(piece_id: String) -> void:
	_active_stage_piece_id = piece_id
	queue_redraw()


func set_player_streaks(streaks: Dictionary) -> void:
	_player_streaks = streaks.duplicate()
	queue_redraw()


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
	queue_redraw()


func get_selected_piece_id() -> String:
	return _selected_piece_id


func is_suggesting_for_ally() -> bool:
	return _selectable_team != GameTypes.Team.NONE and _selected_piece_id != _human_piece_id


func set_team_vote_pins(votes: Dictionary, locked_action: Dictionary = {}) -> void:
	_team_vote_pins.clear()
	if _board == null:
		queue_redraw()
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

	queue_redraw()


func clear_team_vote_pins() -> void:
	if _team_vote_pins.is_empty():
		return
	_team_vote_pins.clear()
	queue_redraw()


func get_grouped_vote_pins() -> Array[Dictionary]:
	return _team_vote_pins.duplicate(true)


func set_valid_moves(moves: Array[Vector2i]) -> void:
	_valid_moves = moves.duplicate()
	_show_valid_moves = not _valid_moves.is_empty()
	queue_redraw()


func clear_valid_moves() -> void:
	_valid_moves.clear()
	_show_valid_moves = false
	queue_redraw()


func set_king_escape_moves(moves: Array[Vector2i]) -> void:
	_king_escape_moves = moves.duplicate()
	_king_escape_mode = not _king_escape_moves.is_empty()
	queue_redraw()


func clear_king_escape_moves() -> void:
	_king_escape_moves.clear()
	_king_escape_mode = false
	queue_redraw()


func clear_move_highlights() -> void:
	_valid_moves.clear()
	_show_valid_moves = false
	_king_escape_moves.clear()
	_king_escape_mode = false
	_locked_target = Vector2i(-1, -1)
	queue_redraw()


func get_valid_moves() -> Array[Vector2i]:
	return _valid_moves.duplicate()


func has_visible_valid_moves() -> bool:
	return _interactive and _show_valid_moves and not _valid_moves.is_empty()


func set_locked_target(coord: Vector2i) -> void:
	_locked_target = coord
	queue_redraw()


func set_interactive(enabled: bool) -> void:
	_interactive = enabled
	if not enabled:
		_attention_flash_remaining = 0.0
		clear_move_highlights()
	set_process(_interactive or _attention_flash_remaining > 0.0 or has_active_visual_effects())
	queue_redraw()


func trigger_local_piece_attention(duration: float = ATTENTION_FLASH_DURATION) -> void:
	_attention_flash_remaining = maxf(_attention_flash_remaining, duration)
	set_process(true)
	queue_redraw()


func is_attention_flash_active() -> bool:
	return _attention_flash_remaining > 0.0


func trigger_king_hit_effect(king_coord: Vector2i, duration: float = 0.35) -> void:
	if not GameTypes.is_valid_coord(king_coord):
		return
	_king_hit_coord = king_coord
	_king_hit_duration = maxf(0.05, duration)
	_king_hit_remaining = _king_hit_duration
	set_process(true)
	queue_redraw()


func trigger_promotion_glow(coord: Vector2i, duration: float = 0.85) -> void:
	if not GameTypes.is_valid_coord(coord):
		return
	_promotion_glow_coord = coord
	_promotion_glow_duration = maxf(0.05, duration)
	_promotion_glow_remaining = _promotion_glow_duration
	set_process(true)
	queue_redraw()


func trigger_shield_pulse(coord: Vector2i, duration: float = 0.70) -> void:
	if not GameTypes.is_valid_coord(coord):
		return
	_shield_pulse_coord = coord
	_shield_pulse_duration = maxf(0.05, duration)
	_shield_pulse_remaining = _shield_pulse_duration
	set_process(true)
	queue_redraw()


func has_active_visual_effects() -> bool:
	return _king_hit_remaining > 0.0 or _promotion_glow_remaining > 0.0 or _shield_pulse_remaining > 0.0


func is_king_hit_effect_active() -> bool:
	return _king_hit_remaining > 0.0


func is_promotion_glow_active() -> bool:
	return _promotion_glow_remaining > 0.0


func is_shield_pulse_active() -> bool:
	return _shield_pulse_remaining > 0.0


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
	if event is InputEventMouseMotion and _board != null:
		var mm_ev: InputEventMouseMotion = event as InputEventMouseMotion
		var hover_coord: Vector2i = _pixel_to_coord(mm_ev.position)
		if hover_coord != _hovered_coord:
			_hovered_coord = hover_coord
			var h_tile: BoardTile = _board.get_tile(hover_coord) if GameTypes.is_valid_coord(hover_coord) else null
			var h_cat: String = h_tile.category if h_tile != null else ""
			tile_category_hovered.emit(hover_coord, h_cat)
			queue_redraw()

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


func set_controlled_team(team: int) -> void:
	_controlled_team = team


func clear_piece_selection() -> void:
	var had_sel: bool = GameTypes.is_valid_coord(_selected_from_coord)
	_selected_from_coord = Vector2i(-1, -1)
	_capture_move_coords.clear()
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
	set_valid_moves(coords)
	piece_selection_changed.emit(true)
	return true


func _handle_tile_click(coord: Vector2i) -> void:
	if _board != null and _board.is_fide_mode():
		if GameTypes.is_valid_coord(_selected_from_coord) and coord in _valid_moves:
			var from_c: Vector2i = _selected_from_coord
			clear_piece_selection()
			chess_move_selected.emit(from_c, coord)
			return
		var p_at: BoardState.PieceState = _board.get_piece_at(coord)
		if p_at != null and p_at.alive and p_at.team == _controlled_team:
			select_piece_at(coord)
			var sfx_f: Node = get_node_or_null("/root/SfxManager")
			if sfx_f != null and sfx_f.has_method("play_tile_select"):
				sfx_f.call("play_tile_select")
			return
		clear_piece_selection()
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
	_compute_board_metrics()
	# Alpha perspective: y=7 (Bravo back row) at top, y=0 (Alpha back row) at bottom.
	# Bravo perspective (180° flip): y=0 at top, y=7 at bottom, and x mirrored.
	var disp: Vector2i = grid_to_display(coord)
	var pos := Vector2(
		_board_origin.x + float(disp.x) * _tile_size,
		_board_origin.y + float(disp.y) * _tile_size
	)
	return Rect2(pos, Vector2(_tile_size, _tile_size))


func _pixel_to_coord(pixel: Vector2) -> Vector2i:
	_compute_board_metrics()
	var local: Vector2 = pixel - _board_origin
	if local.x < 0.0 or local.y < 0.0:
		return Vector2i(-1, -1)
	var disp_x: int = int(floorf(local.x / _tile_size))
	var disp_y: int = int(floorf(local.y / _tile_size))
	var coord: Vector2i = display_to_grid(Vector2i(disp_x, disp_y))
	return coord if GameTypes.is_valid_coord(coord) else Vector2i(-1, -1)


func _draw() -> void:
	_compute_board_metrics()
	if _king_hit_remaining > 0.0:
		var ratio: float = clampf(_king_hit_remaining / maxf(0.01, _king_hit_duration), 0.0, 1.0)
		var elapsed: float = _king_hit_duration - _king_hit_remaining
		var shake_x: float = sin(elapsed * TAU * 4.0) * 6.0 * ratio
		var shake_y: float = cos(elapsed * TAU * 3.0) * 3.0 * ratio
		_board_origin += Vector2(shake_x, shake_y)
	var total_w: float = _tile_size * float(GameTypes.BOARD_WIDTH)
	var total_h: float = _tile_size * float(GameTypes.BOARD_HEIGHT)
	var board_rect := Rect2(_board_origin, Vector2(total_w, total_h))

	# Outer board frame.
	draw_rect(board_rect.grow(4.0), Color(0.10, 0.11, 0.14, 1.0), true)

	if _board == null:
		return

	var font: Font = ThemeDB.fallback_font
	var badge_font_size: int = maxi(14, int(_tile_size * 0.24))

	# 1) Draw all 64 tiles (8x8).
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

			# Subtle Category Icon (non-king, non-star tiles) + short tag on white tiles.
			if not tile.is_king_base() and not tile.is_power_star() and not tile.category.is_empty():
				_draw_tile_category_icon(rect, tile.category, tile.base_color_type)
				if tile.base_color_type == GameTypes.TileType.WHITE and coord.y >= 1 and coord.y <= 6:
					_draw_tile_category_tag(rect, tile.category, font)

			# Center 4-Square (d4, e4, d5, e5) warm amber frame + active control highlight.
			if coord in GameTypes.CENTER_CONTROL_COORDS:
				if _board.is_fide_mode():
					var g_col := Color(0.84, 0.68, 0.34, 0.72)
					var tl: float = _tile_size * 0.18
					var ins: float = 3.0
					var p0 := rect.position + Vector2(ins, ins)
					var p1 := Vector2(rect.end.x - ins, rect.position.y + ins)
					var p2 := Vector2(rect.position.x + ins, rect.end.y - ins)
					var p3 := rect.end - Vector2(ins, ins)
					draw_line(p0, p0 + Vector2(tl, 0), g_col, 2.0)
					draw_line(p0, p0 + Vector2(0, tl), g_col, 2.0)
					draw_line(p1, p1 + Vector2(-tl, 0), g_col, 2.0)
					draw_line(p1, p1 + Vector2(0, tl), g_col, 2.0)
					draw_line(p2, p2 + Vector2(tl, 0), g_col, 2.0)
					draw_line(p2, p2 + Vector2(0, -tl), g_col, 2.0)
					draw_line(p3, p3 + Vector2(-tl, 0), g_col, 2.0)
					draw_line(p3, p3 + Vector2(0, -tl), g_col, 2.0)
				else:
					var center_owner: int = _board.get_center_control_owner()
					var center_col := Color(0.95, 0.76, 0.28, 0.76)
					if center_owner == GameTypes.Team.ALPHA:
						center_col = Color(0.32, 0.68, 1.0, 0.88)
					elif center_owner == GameTypes.Team.BRAVO:
						center_col = Color(1.0, 0.40, 0.36, 0.88)
					draw_rect(rect.grow(-1.5), center_col, false, 2.2)

			# Special Power Star marker (legacy non-FIDE mode only).
			if not _board.is_fide_mode() and tile.is_power_star():
				var star_col: Color = COLOR_STAR_ACTIVE if tile.power_star_active else COLOR_STAR_IDLE
				_draw_star(rect.get_center(), _tile_size * 0.30, _tile_size * 0.13, star_col)

			# King Base crown + HP bar (legacy non-FIDE mode only).
			if not _board.is_fide_mode() and tile.is_king_base():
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

			# 1-Turn Power Star Shield border + high-contrast [S1] pill badge.
			if tile.is_shielded():
				draw_rect(rect.grow(-2.5), Color(0.28, 0.90, 1.0, 0.96), false, 3.2)
				_draw_shield_badge(rect, tile.shield_turns, font, badge_font_size)

			# Supply-cut (isolated) warning.
			if tile.owner_team != GameTypes.Team.NONE and not tile.is_supplied:
				_draw_supply_cut_warning(rect, font, badge_font_size)

	# 2) Highlight valid moves (or ally suggestion targets in Act 2).
	if _interactive and _show_valid_moves:
		if _board.is_fide_mode() and GameTypes.is_valid_coord(_selected_from_coord):
			draw_rect(_coord_to_rect(_selected_from_coord).grow(-2.5), Color(0.96, 0.80, 0.30, 0.96), false, 3.5)
		var is_ally_pin: bool = is_suggesting_for_ally()
		for move_coord: Vector2i in _valid_moves:
			var is_cap: bool = _board.is_fide_mode() and (bool(_capture_move_coords.get(move_coord, false)) or _board.get_piece_at(move_coord) != null)
			var fill_col: Color = Color(0.92, 0.24, 0.24, 0.42) if is_cap else (COLOR_SUGGESTION_TILE if is_ally_pin else COLOR_VALID_MOVE)
			var border_col: Color = Color(0.98, 0.34, 0.30, 0.96) if is_cap else (COLOR_SUGGESTION_BORDER if is_ally_pin else COLOR_VALID_BORDER)
			var m_rect: Rect2 = _coord_to_rect(move_coord)
			draw_rect(m_rect, fill_col, true)
			draw_rect(m_rect.grow(-3.0), border_col, false, 3.5)

	# 2.5) Highlight King Escape moves (cyan).
	if _interactive and _king_escape_mode:
		for esc_coord: Vector2i in _king_escape_moves:
			var e_rect: Rect2 = _coord_to_rect(esc_coord)
			draw_rect(e_rect, Color(0.20, 0.78, 1.0, 0.40), true)
			draw_rect(e_rect.grow(-3.0), Color(0.32, 0.90, 1.0, 0.96), false, 3.5)

	# 3) Highlight locked target square.
	if GameTypes.is_valid_coord(_locked_target):
		var l_rect: Rect2 = _coord_to_rect(_locked_target)
		draw_rect(l_rect.grow(-4.0), COLOR_LOCKED_TARGET, false, 4.5)

	# 3.2) Draw Act 2 ghost vote pins and arrows.
	_draw_team_vote_pins(font, badge_font_size)

	# 3.5) Draw resolution phase attack lines and target highlights.
	_draw_resolution_highlights(font, badge_font_size)

	# 4) Draw Guard Pawns and player pieces on top.
	for g_coord_var: Variant in _board._guard_pawns.keys():
		var gc: Vector2i = g_coord_var as Vector2i
		var g_team: int = int(_board._guard_pawns[gc])
		var g_rect: Rect2 = _coord_to_rect(gc)
		var g_center: Vector2 = g_rect.get_center()
		var g_r: float = _tile_size * 0.29
		var g_fill: Color = Color(0.18, 0.40, 0.76, 0.92) if g_team == GameTypes.Team.ALPHA else Color(0.72, 0.24, 0.26, 0.92)
		draw_circle(g_center, g_r, g_fill)
		draw_arc(g_center, g_r, 0.0, TAU, 24, Color(0.92, 0.80, 0.46, 0.94), 2.2, true)
		ChessPieceIcons.draw_role(self, GameTypes.PieceRole.PAWN, g_center, _tile_size * 0.42, Color(0.98, 0.96, 0.90, 1.0), Color(0.10, 0.10, 0.14, 0.92), 1.6)
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		for piece: BoardState.PieceState in _board.get_team_pieces(team):
			_draw_piece(piece, font)

	# 5) Draw resolution target badges on top of pieces.
	_draw_resolution_badges(font, badge_font_size)

	# 6) Transient combat/promotion/shield visual juice overlays.
	_draw_transient_effects()

	# 7) Hover tile category pill.
	if GameTypes.is_valid_coord(_hovered_coord):
		var h_tile: BoardTile = _board.get_tile(_hovered_coord)
		if h_tile != null and not h_tile.is_king_base() and not h_tile.category.is_empty():
			_draw_hover_category_pill(board_rect, h_tile, font)


func _draw_transient_effects() -> void:
	if _king_hit_remaining > 0.0 and GameTypes.is_valid_coord(_king_hit_coord):
		var ratio: float = clampf(_king_hit_remaining / maxf(0.01, _king_hit_duration), 0.0, 1.0)
		var k_rect: Rect2 = _coord_to_rect(_king_hit_coord)
		draw_rect(k_rect, Color(1.0, 0.20, 0.18, 0.42 * ratio), true)
		draw_rect(k_rect.grow(-2.0), Color(1.0, 0.35, 0.25, 0.95 * ratio), false, maxf(3.0, _tile_size * 0.06))

	if _promotion_glow_remaining > 0.0 and GameTypes.is_valid_coord(_promotion_glow_coord):
		var ratio: float = clampf(_promotion_glow_remaining / maxf(0.01, _promotion_glow_duration), 0.0, 1.0)
		var progress: float = 1.0 - ratio
		var p_rect: Rect2 = _coord_to_rect(_promotion_glow_coord)
		draw_rect(p_rect, Color(1.0, 0.86, 0.24, 0.34 * ratio), true)
		draw_rect(p_rect.grow(-2.0), Color(1.0, 0.90, 0.32, 0.96 * ratio), false, maxf(3.0, _tile_size * 0.05))
		var halo_r: float = _tile_size * (0.38 + 0.24 * progress)
		draw_arc(p_rect.get_center(), halo_r, 0.0, TAU, 36, Color(1.0, 0.92, 0.42, 0.90 * ratio), 3.0, true)

	if _shield_pulse_remaining > 0.0 and GameTypes.is_valid_coord(_shield_pulse_coord):
		var ratio: float = clampf(_shield_pulse_remaining / maxf(0.01, _shield_pulse_duration), 0.0, 1.0)
		var progress: float = 1.0 - ratio
		var s_rect: Rect2 = _coord_to_rect(_shield_pulse_coord)
		draw_rect(s_rect, Color(0.28, 0.90, 1.0, 0.24 * ratio), true)
		var ring_r: float = _tile_size * (0.32 + 0.26 * progress)
		draw_arc(s_rect.get_center(), ring_r, 0.0, TAU, 36, Color(0.35, 0.95, 1.0, 0.92 * ratio), 3.2, true)


func _draw_piece(piece: BoardState.PieceState, font: Font) -> void:
	var rect: Rect2 = _coord_to_rect(piece.coord)
	var center: Vector2 = rect.get_center()
	var radius: float = _tile_size * 0.38
	var is_human: bool = (not _board.is_fide_mode()) and (piece.piece_id == _human_piece_id)
	var is_stage_focus: bool = (
		(not _active_stage_piece_id.is_empty() and piece.piece_id == _active_stage_piece_id)
		or (_selectable_team != GameTypes.Team.NONE and piece.piece_id == _selected_piece_id)
	)
	var streak: int = get_player_streak(piece.piece_id)
	var has_streak: bool = streak >= GameTypes.HOT_STREAK_THRESHOLD

	if has_streak:
		var aura_r: float = radius + maxf(9.0, _tile_size * 0.11)
		draw_circle(center, aura_r, Color(1.0, 0.72, 0.16, 0.20))
		draw_arc(center, aura_r, 0.0, TAU, 36, Color(1.0, 0.80, 0.22, 0.96), 3.0, true)

	if is_stage_focus and not is_human:
		draw_arc(center, radius + maxf(5.0, _tile_size * 0.07), 0.0, TAU, 36, Color(0.32, 0.92, 0.96, 0.90), 2.8, true)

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

	if piece.role == GameTypes.PieceRole.KING:
		ChessPieceIcons.draw_piece(
			self,
			ChessPieceIcons.PieceKind.KING,
			center,
			_tile_size * 0.56,
			Color(0.98, 0.99, 1.0, 1.0),
			Color(0.08, 0.10, 0.16, 0.96),
			2.0
		)
	else:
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

	if has_streak:
		_draw_streak_badge(rect, streak, font)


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


static func get_category_icon_rect(tile_rect: Rect2) -> Rect2:
	var side: float = clampf(tile_rect.size.x * 0.24, 10.0, 22.0)
	return Rect2(tile_rect.position.x + 3.0, tile_rect.end.y - side - 3.0, side, side)


static func get_category_tag_rect(tile_rect: Rect2) -> Rect2:
	var tag_w: float = clampf(tile_rect.size.x * 0.36, 22.0, tile_rect.size.x * 0.42)
	var tag_h: float = clampf(tile_rect.size.y * 0.20, 12.0, tile_rect.size.y * 0.24)
	return Rect2(tile_rect.end.x - tag_w - 3.0, tile_rect.end.y - tag_h - 3.0, tag_w, tag_h)


static func get_category_short_code(category: String) -> String:
	match category.strip_edges().to_lower():
		"history":
			return TranslationServer.translate("CAT_SHORT_HISTORY")
		"geography":
			return TranslationServer.translate("CAT_SHORT_GEOGRAPHY")
		"science":
			return TranslationServer.translate("CAT_SHORT_SCIENCE")
		"culture":
			return TranslationServer.translate("CAT_SHORT_CULTURE")
		"sports":
			return TranslationServer.translate("CAT_SHORT_SPORTS")
	return ""


func _draw_tile_category_tag(tile_rect: Rect2, category: String, font: Font) -> void:
	var code: String = get_category_short_code(category)
	if code.is_empty():
		return
	var tag_rect: Rect2 = get_category_tag_rect(tile_rect)
	draw_rect(tag_rect, Color(0.10, 0.13, 0.18, 0.52), true)
	var f_size: int = maxi(9, int(tag_rect.size.y * 0.68))
	draw_string(
		font,
		Vector2(tag_rect.position.x, tag_rect.get_center().y + float(f_size) * 0.35),
		code,
		HORIZONTAL_ALIGNMENT_CENTER,
		tag_rect.size.x,
		f_size,
		Color(0.92, 0.95, 1.0, 0.78)
	)


func _draw_hover_category_pill(board_rect: Rect2, tile: BoardTile, font: Font) -> void:
	var files := "abcdefgh"
	var coord_str: String = "%s%d" % [files.substr(tile.coord.x, 1), tile.coord.y + 1]
	var cat_key: String = "CAT_%s" % tile.category.to_upper()
	var cat_name: String = TranslationServer.translate(cat_key)
	var txt: String = "%s • %s" % [coord_str, cat_name]
	var f_size: int = 16
	var pill_w: float = minf(board_rect.size.x * 0.68, maxf(170.0, float(txt.length()) * 9.5 + 24.0))
	var pill_h: float = 28.0
	var pill_rect := Rect2(board_rect.position.x + (board_rect.size.x - pill_w) * 0.5, board_rect.position.y + 6.0, pill_w, pill_h)
	draw_rect(pill_rect, Color(0.08, 0.11, 0.16, 0.92), true)
	draw_rect(pill_rect, Color(0.45, 0.76, 1.0, 0.90), false, 1.5)
	draw_string(
		font,
		Vector2(pill_rect.position.x, pill_rect.get_center().y + float(f_size) * 0.36),
		txt,
		HORIZONTAL_ALIGNMENT_CENTER,
		pill_rect.size.x,
		f_size,
		Color(0.95, 0.97, 1.0, 1.0)
	)


static func get_vote_pin_badge_rect(tile_rect: Rect2) -> Rect2:
	var pill_w: float = clampf(tile_rect.size.x * 0.44, 24.0, tile_rect.size.x * 0.48)
	var pill_h: float = clampf(tile_rect.size.y * 0.24, 15.0, tile_rect.size.y * 0.28)
	return Rect2(tile_rect.position.x + 3.0, tile_rect.position.y + 3.0, pill_w, pill_h)


static func get_streak_badge_rect(tile_rect: Rect2) -> Rect2:
	var pill_w: float = clampf(tile_rect.size.x * 0.34, 20.0, tile_rect.size.x * 0.40)
	var pill_h: float = clampf(tile_rect.size.y * 0.22, 14.0, tile_rect.size.y * 0.26)
	return Rect2(tile_rect.position.x + 3.0, tile_rect.position.y + 3.0, pill_w, pill_h)


func _draw_streak_badge(tile_rect: Rect2, streak: int, font: Font) -> void:
	var pill: Rect2 = get_streak_badge_rect(tile_rect)
	draw_rect(pill, Color(0.24, 0.14, 0.04, 0.94), true)
	draw_rect(pill, Color(1.0, 0.80, 0.22, 0.98), false, 1.6)
	var f_size: int = maxi(10, int(pill.size.y * 0.68))
	draw_string(
		font,
		Vector2(pill.position.x, pill.get_center().y + float(f_size) * 0.35),
		"x%d" % streak,
		HORIZONTAL_ALIGNMENT_CENTER,
		pill.size.x,
		f_size,
		Color(1.0, 0.92, 0.48, 1.0)
	)


func _draw_tile_category_icon(tile_rect: Rect2, category: String, base_color: int) -> void:
	var icon_rect: Rect2 = get_category_icon_rect(tile_rect)
	var c: Vector2 = icon_rect.get_center()
	var r: float = icon_rect.size.x * 0.42
	var col := Color(0.14, 0.16, 0.22, 0.24) if base_color == GameTypes.TileType.WHITE else Color(0.92, 0.94, 0.98, 0.20)

	match category:
		"history":
			draw_rect(Rect2(c.x - r * 0.6, c.y - r * 0.7, r * 1.2, r * 0.25), col, true)
			draw_rect(Rect2(c.x - r * 0.4, c.y - r * 0.45, r * 0.24, r * 0.95), col, true)
			draw_rect(Rect2(c.x + r * 0.16, c.y - r * 0.45, r * 0.24, r * 0.95), col, true)
			draw_rect(Rect2(c.x - r * 0.6, c.y + r * 0.5, r * 1.2, r * 0.25), col, true)
		"geography":
			draw_arc(c, r * 0.75, 0.0, TAU, 18, col, 1.4, true)
			draw_line(Vector2(c.x - r * 0.75, c.y), Vector2(c.x + r * 0.75, c.y), col, 1.2, true)
			draw_line(Vector2(c.x, c.y - r * 0.75), Vector2(c.x, c.y + r * 0.75), col, 1.2, true)
		"science":
			draw_circle(c, r * 0.24, col)
			draw_arc(c, r * 0.72, 0.2, PI - 0.2, 12, col, 1.3, true)
			draw_arc(c, r * 0.72, PI + 0.2, TAU - 0.2, 12, col, 1.3, true)
		"culture":
			draw_rect(Rect2(c.x - r * 0.7, c.y - r * 0.55, r * 0.62, r * 1.1), col, false, 1.3)
			draw_rect(Rect2(c.x + r * 0.08, c.y - r * 0.55, r * 0.62, r * 1.1), col, false, 1.3)
		"sports":
			var pts := PackedVector2Array([
				c + Vector2(-r * 0.6, -r * 0.6),
				c + Vector2(r * 0.6, -r * 0.6),
				c + Vector2(r * 0.35, r * 0.2),
				c + Vector2(-r * 0.35, r * 0.2),
			])
			draw_colored_polygon(pts, col)
			draw_line(c + Vector2(0.0, r * 0.2), c + Vector2(0.0, r * 0.7), col, 1.5, true)
		"chess":
			_draw_crown(c, r * 1.3, col)


func _draw_team_vote_pins(font: Font, font_size: int) -> void:
	if _team_vote_pins.is_empty():
		return
	for pin: Dictionary in _team_vote_pins:
		var from_coord: Vector2i = pin.get("from_coord", Vector2i(-1, -1))
		var target_coord: Vector2i = pin.get("target_coord", Vector2i(-1, -1))
		if not GameTypes.is_valid_coord(target_coord):
			continue
		var is_locked: bool = bool(pin.get("is_locked", false))
		var cnt: int = int(pin.get("count", 1))
		var col: Color = Color(0.20, 0.94, 0.54, 0.94) if is_locked else Color(0.45, 0.82, 1.0, 0.76)

		var t_rect: Rect2 = _coord_to_rect(target_coord)
		draw_rect(t_rect.grow(-4.0), Color(col.r, col.g, col.b, 0.20), true)
		draw_rect(t_rect.grow(-4.0), col, false, 3.0 if is_locked else 2.0)

		if GameTypes.is_valid_coord(from_coord) and from_coord != target_coord:
			var p_from: Vector2 = _coord_to_rect(from_coord).get_center()
			var p_to: Vector2 = t_rect.get_center()
			draw_line(p_from, p_to, Color(col.r, col.g, col.b, 0.58), 3.0, true)

		var pill_rect: Rect2 = get_vote_pin_badge_rect(t_rect)
		draw_rect(pill_rect, Color(0.06, 0.08, 0.12, 0.92), true)
		draw_rect(pill_rect, col, false, 1.8)
		var f_size: int = maxi(10, font_size - 3)
		draw_string(
			font,
			Vector2(pill_rect.position.x, pill_rect.get_center().y + float(f_size) * 0.36),
			"%d/3" % cnt,
			HORIZONTAL_ALIGNMENT_CENTER,
			pill_rect.size.x,
			f_size,
			col
		)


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


func _draw_shield_badge(rect: Rect2, shield_turns: int, font: Font, font_size: int) -> void:
	var f_size: int = clampi(int(roundf(_tile_size * 0.20)), 11, maxi(12, font_size))
	var badge_w: float = clampf(_tile_size * 0.34, 26.0, 36.0)
	var badge_h: float = clampf(_tile_size * 0.22, 16.0, 22.0)
	var pill := Rect2(rect.position.x + 4.0, rect.end.y - badge_h - 4.0, badge_w, badge_h)
	draw_rect(pill, Color(0.05, 0.14, 0.22, 0.94), true)
	draw_rect(pill, Color(0.32, 0.92, 1.0, 0.98), false, 1.6)
	var sh_txt: String = "S%d" % shield_turns
	draw_string(
		font,
		Vector2(pill.position.x, pill.get_center().y + float(f_size) * 0.35),
		sh_txt,
		HORIZONTAL_ALIGNMENT_CENTER,
		pill.size.x,
		f_size,
		Color(0.86, 0.98, 1.0, 1.0)
	)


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


func trigger_parry_recoil_animation(_piece_id: String, _from_coord: Vector2i, _to_coord: Vector2i) -> void:
	queue_redraw()
