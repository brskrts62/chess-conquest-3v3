class_name BoardTile
extends RefCounted
## Represents the deterministic state of a single tile on the 8x10 board.
## Named BoardTile to avoid colliding with Godot's built-in TileData class.

const GameTypes = preload("res://scripts/core/game_types.gd")

var coord: Vector2i = Vector2i.ZERO
var tile_type: int = GameTypes.TileType.WHITE
var base_color_type: int = GameTypes.TileType.WHITE
var owner_team: int = GameTypes.Team.NONE
var base_hp: int = 0
var fortification_hp: int = 0
var king_hp: int = 0
var power_star_type: int = GameTypes.PowerStarType.NONE
var power_star_active: bool = false
var is_supplied: bool = false


func _init(p_coord: Vector2i = Vector2i.ZERO, p_base_color_type: int = GameTypes.TileType.WHITE) -> void:
	coord = p_coord
	base_color_type = p_base_color_type
	tile_type = p_base_color_type


func is_king_base() -> bool:
	return tile_type == GameTypes.TileType.KING_BASE


func is_power_star() -> bool:
	return tile_type == GameTypes.TileType.POWER_STAR


func is_fortified() -> bool:
	return fortification_hp > 0


func get_total_hp() -> int:
	if is_king_base():
		return king_hp + fortification_hp
	return base_hp + fortification_hp


func is_final_question_triggered() -> bool:
	return is_king_base() and king_hp <= GameTypes.KING_FINAL_QUESTION_HP


func apply_damage(amount: int) -> Dictionary:
	var remaining_damage: int = maxi(0, amount)
	var damage_dealt: int = 0

	if fortification_hp > 0 and remaining_damage > 0:
		var fort_absorbed: int = mini(fortification_hp, remaining_damage)
		fortification_hp -= fort_absorbed
		remaining_damage -= fort_absorbed
		damage_dealt += fort_absorbed

	var captured: bool = false
	if remaining_damage > 0:
		if is_king_base():
			var king_absorbed: int = mini(king_hp, remaining_damage)
			king_hp -= king_absorbed
			damage_dealt += king_absorbed
			captured = king_hp <= 0
		elif base_hp > 0:
			var base_absorbed: int = mini(base_hp, remaining_damage)
			base_hp -= base_absorbed
			damage_dealt += base_absorbed
			captured = base_hp <= 0

	return {
		"damage_dealt": damage_dealt,
		"captured": captured,
		"remaining_hp": get_total_hp(),
		"king_at_final_hp": is_final_question_triggered(),
	}


func to_dict() -> Dictionary:
	return {
		"coord": [coord.x, coord.y],
		"tile_type": tile_type,
		"base_color_type": base_color_type,
		"owner_team": owner_team,
		"base_hp": base_hp,
		"fortification_hp": fortification_hp,
		"king_hp": king_hp,
		"power_star_type": power_star_type,
		"power_star_active": power_star_active,
		"is_supplied": is_supplied,
	}
