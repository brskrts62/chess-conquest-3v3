class_name DiamondHpControl
extends Control
## Procedural faceted gemstone King Armor display.
## Alpha King: 4 glowing Sapphire diamonds. Bravo King: 4 glowing Ruby diamonds.
## Lost HP slots render as cracked matte obsidian sockets.

const GameTypes = preload("res://scripts/core/game_types.gd")

var _team: int = GameTypes.Team.ALPHA
var _current_hp: int = GameTypes.KING_INITIAL_HP
var _max_hp: int = GameTypes.KING_MAX_HP


func _init(team: int = GameTypes.Team.ALPHA) -> void:
	_team = team
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(76, 16)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func set_team(team: int) -> void:
	if _team != team:
		_team = team
		queue_redraw()


func set_hp(current_hp: int, max_hp: int = GameTypes.KING_MAX_HP) -> void:
	var new_max: int = maxi(1, max_hp)
	var new_cur: int = clampi(current_hp, 0, new_max)
	if new_cur != _current_hp or new_max != _max_hp:
		_current_hp = new_cur
		_max_hp = new_max
		queue_redraw()


func get_hp() -> int:
	return _current_hp


func get_max_hp() -> int:
	return _max_hp


func _draw() -> void:
	if _max_hp <= 0:
		return
	var h: float = maxf(12.0, size.y)
	var r: float = minf(h * 0.44, 7.2)
	var gap: float = maxf(4.0, r * 0.85)
	var step: float = r * 2.0 + gap
	var total_w: float = float(_max_hp) * (r * 2.0) + float(maxi(0, _max_hp - 1)) * gap
	var start_x: float = maxf(r + 1.0, (size.x - total_w) * 0.5 + r)
	var cy: float = size.y * 0.5

	var is_alpha: bool = (_team == GameTypes.Team.ALPHA)
	var bright_col: Color = Color("#63B3FF") if is_alpha else Color("#FF6473")
	var deep_col: Color = Color("#1F4F9E") if is_alpha else Color("#8E1A2A")
	var glow_col: Color = Color(0.32, 0.68, 1.0, 0.24) if is_alpha else Color(1.0, 0.30, 0.38, 0.24)
	var glint_col: Color = Color("#D8EEFF") if is_alpha else Color("#FFD7DC")
	var bezel_live := Color("#D9B668")
	var bezel_dead := Color(0.45, 0.40, 0.34, 0.42)
	var dead_fill := Color("#1B1815")

	for i: int in range(_max_hp):
		var cx: float = start_x + float(i) * step
		var center := Vector2(cx, cy)
		var top := center + Vector2(0.0, -r)
		var right := center + Vector2(r * 0.86, 0.0)
		var bottom := center + Vector2(0.0, r)
		var left := center + Vector2(-r * 0.86, 0.0)
		var outer := PackedVector2Array([top, right, bottom, left])

		if i < _current_hp:
			# Soft outer halo
			var halo := PackedVector2Array([
				center + Vector2(0.0, -r * 1.28),
				center + Vector2(r * 1.12, 0.0),
				center + Vector2(0.0, r * 1.28),
				center + Vector2(-r * 1.12, 0.0),
			])
			draw_colored_polygon(halo, glow_col)
			# Lower deep facet
			draw_colored_polygon(outer, deep_col)
			# Upper bright facet
			draw_colored_polygon(PackedVector2Array([top, right, center, left]), bright_col)
			# Specular top-left glint
			draw_colored_polygon(
				PackedVector2Array([
					top + Vector2(0.0, 1.2),
					center + Vector2(-r * 0.10, -r * 0.12),
					left + Vector2(1.4, -0.8),
				]),
				glint_col
			)
			# Gold bezel outline
			var closed := PackedVector2Array([top, right, bottom, left, top])
			draw_polyline(closed, bezel_live, 1.2, true)
		else:
			draw_colored_polygon(outer, dead_fill)
			# Subtle fracture line inside lost diamond
			draw_line(top + Vector2(-0.5, 1.6), center + Vector2(1.2, 0.4), Color(0.55, 0.48, 0.42, 0.38), 1.0, true)
			draw_line(center + Vector2(1.2, 0.4), bottom + Vector2(-1.0, -1.6), Color(0.55, 0.48, 0.42, 0.32), 1.0, true)
			var closed_dead := PackedVector2Array([top, right, bottom, left, top])
			draw_polyline(closed_dead, bezel_dead, 1.0, true)
