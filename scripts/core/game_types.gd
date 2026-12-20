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

enum MatchAct {
	ACT_1_OPENING = 1,
	ACT_2_TEAM_WAR = 2,
	ACT_3_GOLDEN_FINAL = 3,
	OVERTIME = 4,
}

enum RiskMultiplier {
	SAFE = 1,
	BOLD = 2,
	ALL_IN = 3,
}

enum TeamSignal {
	GOT_THIS = 1,
	PUSH_KING = 2,
	HOLD_CENTER = 3,
	PLAY_SAFE = 4,
}

const BOARD_WIDTH: int = 8
const BOARD_HEIGHT: int = 10
const TOTAL_TILES: int = 80
const TEAM_SIZE: int = 3

const ACT_1_END_TURN: int = 6
const ACT_2_START_TURN: int = 7
const ACT_2_END_TURN: int = 18
const GOLDEN_FINAL_TURN: int = 19
const OVERTIME_START_TURN: int = 20
const SURRENDER_MIN_TURN: int = 12
const CENTER_CONTROL_MIN_TILES: int = 3
const CENTER_CONTROL_BONUS_POINTS: int = 5
const GOLDEN_FINAL_BASE_POINTS: int = 25
const GOLDEN_FINAL_KING_DAMAGE: int = 2
const OVERTIME_WIN_POINTS: int = 10
const TEAM_SIGNAL_MAX_PER_TURN: int = 2
const ACT_2_SELECTION_SECONDS: int = 18
const ACT_3_SELECTION_SECONDS: int = 15
const AUCTION_PHASE_SECONDS: int = 10
const AUCTION_MAX_BID: int = 10
const AUCTION_BID_OPTIONS: Array[int] = [0, 10, 20, 30]
const POWER_STAR_SHIELD_TURNS: int = 1
const PROMOTION_PHASE_SECONDS: int = 10
const TILE_CAPTURE_POINTS_1_STAR: int = 5
const TILE_CAPTURE_POINTS_2_STAR: int = 10
const TILE_CAPTURE_POINTS_3_STAR: int = 15
const ENEMY_TILE_STEAL_BONUS: int = 5
const DEFENSE_POINTS_STANDARD: int = 5
const DEFENSE_POINTS_3_STAR: int = 8
const KING_DAMAGE_BONUS_POINTS: int = 15
const HOT_STREAK_THRESHOLD: int = 3
const PROMOTION_ROLES: Array[int] = [
	PieceRole.QUEEN,
	PieceRole.ROOK,
	PieceRole.BISHOP,
	PieceRole.KNIGHT,
]
const REVEAL_CARD_DURATION_SECONDS: float = 5.0
const SURRENDER_VOTE_SECONDS: float = 10.0

const CENTER_CONTROL_COORDS: Array[Vector2i] = [
	Vector2i(3, 4),
	Vector2i(4, 4),
	Vector2i(3, 5),
	Vector2i(4, 5),
]

const ACT_1_TURN_ORDER: Array[String] = [
	"alpha_0",
	"bravo_0",
	"alpha_1",
	"bravo_1",
	"alpha_2",
	"bravo_2",
]

const WHITE_TILE_CATEGORIES: PackedStringArray = [
	"history",
	"geography",
	"science",
	"culture",
	"sports",
]
const BLACK_TILE_CATEGORY: String = "chess"

const KING_INITIAL_HP: int = 4
const KING_MAX_HP: int = KING_INITIAL_HP
const KING_FINAL_QUESTION_HP: int = 1
const DEFAULT_TILE_HP: int = 1

const ROOK_FORTIFICATION_BONUS: int = 1
const CASTLING_TEMP_FORTIFICATION_BONUS: int = 1
const BISHOP_ELIMINATION_COOLDOWN: int = 2

const QUESTION_SECONDS_MULTIPLE_CHOICE: int = 15
const QUESTION_SECONDS_NUMERIC: int = 20
const QUESTION_SECONDS_CHESS: int = 30
const SELECTION_PHASE_SECONDS: int = 12
const QUESTION_PHASE_SECONDS: int = QUESTION_SECONDS_MULTIPLE_CHOICE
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


static func get_match_act(turn: int) -> int:
	if turn <= ACT_1_END_TURN:
		return MatchAct.ACT_1_OPENING
	if turn <= ACT_2_END_TURN:
		return MatchAct.ACT_2_TEAM_WAR
	if turn == GOLDEN_FINAL_TURN:
		return MatchAct.ACT_3_GOLDEN_FINAL
	return MatchAct.OVERTIME


static func get_act1_active_piece_id(turn: int) -> String:
	if turn >= 1 and turn <= ACT_1_END_TURN:
		return ACT_1_TURN_ORDER[turn - 1]
	return ""


static func get_act2_attacking_team(turn: int) -> int:
	if turn < ACT_2_START_TURN or turn > ACT_2_END_TURN:
		return Team.NONE
	return Team.ALPHA if (turn % 2 == 1) else Team.BRAVO


static func get_team_signal_key(signal_id: int) -> String:
	match signal_id:
		TeamSignal.GOT_THIS:
			return "SIGNAL_GOT_THIS"
		TeamSignal.PUSH_KING:
			return "SIGNAL_PUSH_KING"
		TeamSignal.HOLD_CENTER:
			return "SIGNAL_HOLD_CENTER"
		TeamSignal.PLAY_SAFE:
			return "SIGNAL_PLAY_SAFE"
	return "SIGNAL_PLAY_SAFE"


static func get_tile_capture_points(tile_type: int, base_color_type: int) -> int:
	if tile_type == TileType.POWER_STAR:
		return TILE_CAPTURE_POINTS_3_STAR
	if base_color_type == TileType.BLACK:
		return TILE_CAPTURE_POINTS_2_STAR
	return TILE_CAPTURE_POINTS_1_STAR


static func get_defense_points(is_power_star: bool) -> int:
	return DEFENSE_POINTS_3_STAR if is_power_star else DEFENSE_POINTS_STANDARD


static func get_question_duration_seconds(question_type: String) -> float:
	match question_type:
		"multiple_choice":
			return float(QUESTION_SECONDS_MULTIPLE_CHOICE)
		"numeric_estimation":
			return float(QUESTION_SECONDS_NUMERIC)
		"mate_in_1", "chess_tactic", "chess":
			return float(QUESTION_SECONDS_CHESS)
	return float(QUESTION_SECONDS_MULTIPLE_CHOICE)
