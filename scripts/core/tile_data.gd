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
var shield_turns: int = 0
var is_supplied: bool = false
var category: String = ""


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


func is_shielded() -> bool:
	return shield_turns > 0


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
		"shield_turns": shield_turns,
		"is_supplied": is_supplied,
		"category": category,
	}


static func from_dict(data: Dictionary) -> BoardTile:
	var raw_coord: Array = data.get("coord", [0, 0])
	var cx: int = int(raw_coord[0]) if raw_coord.size() >= 1 else 0
	var cy: int = int(raw_coord[1]) if raw_coord.size() >= 2 else 0
	var base_color: int = int(data.get("base_color_type", GameTypes.TileType.WHITE))
	var tile := BoardTile.new(Vector2i(cx, cy), base_color)
	tile.tile_type = int(data.get("tile_type", base_color))
	tile.owner_team = int(data.get("owner_team", GameTypes.Team.NONE))
	tile.base_hp = int(data.get("base_hp", 0))
	tile.fortification_hp = int(data.get("fortification_hp", 0))
	tile.king_hp = int(data.get("king_hp", 0))
	tile.power_star_type = int(data.get("power_star_type", GameTypes.PowerStarType.NONE))
	tile.power_star_active = bool(data.get("power_star_active", false))
	tile.shield_turns = maxi(0, int(data.get("shield_turns", 0)))
	tile.is_supplied = bool(data.get("is_supplied", false))
	tile.category = str(data.get("category", ""))
	return tile
