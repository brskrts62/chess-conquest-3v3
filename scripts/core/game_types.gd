class_name GameTypes
extends RefCounted
## Core enums, GDD balance constants, and stateless helper functions
## for Chess Conquest 3v3.

enum Team {
	NONE = 0,
	ALPHA = 1,
	BRAVO = 2,
}

enum PieceRole {
	KNIGHT = 0,
	ROOK = 1,
	BISHOP = 2,
	QUEEN = 3,
	PAWN = 4,
}

enum TileType {
	WHITE = 0,
	BLACK = 1,
	POWER_STAR = 2,
	KING_BASE = 3,
}

enum PowerStarType {
	NONE = 0,
	SUPPLY_BEACON = 1,
	WAR_BANNER = 2,
	TACTICAL_SHIELD = 3,
}

const BOARD_WIDTH: int = 8
const BOARD_HEIGHT: int = 10
const TOTAL_TILES: int = 80
const TEAM_SIZE: int = 3

const KING_INITIAL_HP: int = 5
const KING_FINAL_QUESTION_HP: int = 1
const DEFAULT_TILE_HP: int = 1

const ROOK_FORTIFICATION_BONUS: int = 1
const CASTLING_TEMP_FORTIFICATION_BONUS: int = 1
const BISHOP_ELIMINATION_COOLDOWN: int = 2

const SELECTION_PHASE_SECONDS: int = 7
const QUESTION_PHASE_SECONDS: int = 15
const RESOLUTION_PHASE_SECONDS: int = 3
const SUDDEN_DEATH_TURN: int = 40

const ALPHA_BACK_ROW: int = 0
const BRAVO_BACK_ROW: int = 9
const ALPHA_KING_START: Vector2i = Vector2i(4, 0)
const BRAVO_KING_START: Vector2i = Vector2i(4, 9)

const POWER_STAR_COORDS: Array[Vector2i] = [
	Vector2i(2, 4),
	Vector2i(4, 5),
	Vector2i(6, 5),
]

const POWER_STAR_TYPES: Array[int] = [
	PowerStarType.SUPPLY_BEACON,
	PowerStarType.WAR_BANNER,
	PowerStarType.TACTICAL_SHIELD,
]


static func get_enemy_team(team: int) -> int:
	if team == Team.ALPHA:
		return Team.BRAVO
	if team == Team.BRAVO:
		return Team.ALPHA
	return Team.NONE


static func get_forward_direction(team: int) -> int:
	if team == Team.ALPHA:
		return 1
	if team == Team.BRAVO:
		return -1
	return 0


static func get_promotion_row(team: int) -> int:
	if team == Team.ALPHA:
		return BRAVO_BACK_ROW
	if team == Team.BRAVO:
		return ALPHA_BACK_ROW
	return -1


static func get_normal_damage(_role: int) -> int:
	return 1


static func get_siege_damage(role: int) -> int:
	if role == PieceRole.QUEEN:
		return 2
	return 1


static func get_move_range(role: int) -> int:
	match role:
		PieceRole.ROOK:
			return 4
		PieceRole.BISHOP:
			return 4
		PieceRole.QUEEN:
			return 3
		PieceRole.PAWN:
			return 1
		PieceRole.KNIGHT:
			return 0
	return 1


static func get_fortification_bonus(role: int) -> int:
	if role == PieceRole.ROOK:
		return ROOK_FORTIFICATION_BONUS
	return 0


static func is_valid_coord(coord: Vector2i) -> bool:
	return coord.x >= 0 and coord.x < BOARD_WIDTH and coord.y >= 0 and coord.y < BOARD_HEIGHT


static func get_base_color_type(coord: Vector2i) -> int:
	if (coord.x + coord.y) % 2 == 1:
		return TileType.WHITE
	return TileType.BLACK
