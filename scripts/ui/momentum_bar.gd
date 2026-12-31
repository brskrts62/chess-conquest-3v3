class_name MomentumBar
extends Control
## Lichess-style slim vertical dominance bar (8-10px wide) mounted along the left edge
## of the 3D board stage. Alpha (Sapphire) fills from bottom; Bravo (Ruby) fills from top.
## Smoothly animates on every turn via Tween.

var _target_alpha_ratio: float = 0.5
var _display_alpha_ratio: float = 0.5
var _tween: Tween = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(9, 0)
	clip_contents = true


static func compute_alpha_ratio(
	alpha_score: int,
	bravo_score: int,
	alpha_hp: int,
	bravo_hp: int,
	alpha_tiles: int,
	bravo_tiles: int,
	alpha_streak: int = 0,
	bravo_streak: int = 0
) -> float:
	var adv: float = (
		float(alpha_score - bravo_score) * 1.15
		+ float(alpha_hp - bravo_hp) * 18.0
		+ float(alpha_tiles - bravo_tiles) * 3.5
		+ float(alpha_streak - bravo_streak) * 4.0
	)
	var ratio: float = 0.5 + 0.44 * tanh(adv / 45.0)
	return clampf(ratio, 0.06, 0.94)


static func compute_chess_alpha_ratio(eval_cp: int) -> float:
	var ratio: float = 0.5 + 0.45 * tanh(float(eval_cp) / 600.0)
	return clampf(ratio, 0.05, 0.95)


func update_from_chess_eval(eval_cp: int, animate: bool = true) -> void:
	set_momentum(compute_chess_alpha_ratio(eval_cp), animate)


func set_momentum(alpha_ratio: float, animate: bool = true) -> void:
	var clamped: float = clampf(alpha_ratio, 0.06, 0.94)
	_target_alpha_ratio = clamped
	if _tween != null and is_instance_valid(_tween):
		_tween.kill()
		_tween = null
	if not animate or not is_inside_tree():
		_display_alpha_ratio = clamped
		queue_redraw()
		return
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_CUBIC)
	_tween.set_ease(Tween.EASE_OUT)
	_tween.tween_method(_apply_display_ratio, _display_alpha_ratio, clamped, 0.38)


func _apply_display_ratio(val: float) -> void:
	_display_alpha_ratio = val
	queue_redraw()


func get_alpha_ratio() -> float:
	return _target_alpha_ratio


func get_displayed_ratio() -> float:
	return _display_alpha_ratio


func _draw() -> void:
	var w: float = maxf(6.0, size.x)
	var h: float = maxf(24.0, size.y)
	var full_rect := Rect2(Vector2.ZERO, Vector2(w, h))

	# Dark obsidian backing
	draw_rect(full_rect, Color("#12100E"), true)

	var alpha_h: float = roundf(h * clampf(_display_alpha_ratio, 0.04, 0.96))
	var split_y: float = h - alpha_h

	# Bravo (Ruby) fills from top
	if split_y > 0.0:
		draw_rect(Rect2(1.0, 1.0, w - 2.0, maxf(0.0, split_y - 1.0)), Color("#A93640"), true)
		draw_rect(Rect2(1.0, 1.0, 2.0, maxf(0.0, split_y - 1.0)), Color("#D95C66", 0.55), true)

	# Alpha (Sapphire) fills from bottom
	if alpha_h > 0.0:
		draw_rect(Rect2(1.0, split_y, w - 2.0, maxf(0.0, alpha_h - 1.0)), Color("#3475BF"), true)
		draw_rect(Rect2(1.0, split_y, 2.0, maxf(0.0, alpha_h - 1.0)), Color("#6EB3FF", 0.55), true)

	# Glowing antique gold split marker
	draw_line(Vector2(0.0, split_y), Vector2(w, split_y), Color("#E8C97E"), 2.0, false)

	# Subtle 50% equilibrium tick mark
	var mid_y: float = roundf(h * 0.5)
	draw_line(Vector2(0.0, mid_y), Vector2(w, mid_y), Color(0.95, 0.90, 0.78, 0.35), 1.0, false)

	# Hairline antique gold outer border
	draw_rect(full_rect, Color(0.784, 0.635, 0.322, 0.48), false, 1.0)
