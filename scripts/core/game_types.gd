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
	KING = 5,
}

enum TimeControlPreset {
	BLITZ_5_0 = 0,
	RAPID_10_0 = 1,
	CLASSIC_15_10 = 2,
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
const BOARD_HEIGHT: int = 8
const TOTAL_TILES: int = 64
const TEAM_SIZE: int = 3
const MAX_TEAM_SIZE: int = 5

const SEAT_MODE_OPEN: String = "open"
const SEAT_MODE_BOT: String = "bot"
const SEAT_MODE_LOCKED: String = "locked"
const VALID_SEAT_MODES: Array[String] = [SEAT_MODE_OPEN, SEAT_MODE_BOT, SEAT_MODE_LOCKED]

enum LobbyFormatPreset {
	FORMAT_3V3 = 0,
	FORMAT_2V2 = 1,
	FORMAT_1V1 = 2,
	FORMAT_CUSTOM = 3,
	FORMAT_5V5 = 4,
}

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
const AUCTION_PHASE_SECONDS: int = 6
const AUCTION_MAX_BID: int = 30
const AUCTION_MAX_CLOCK_FRACTION: float = 0.25
const AUCTION_BONUS_TIME_SECONDS: float = 3.0
const AUCTION_BID_OPTIONS: Array[int] = [0, 5, 10, 15, 20, 30]
const CLOCK_LOW_TIME_THRESHOLD_SECONDS: float = 30.0
const DUEL_TIME_TOOL_BONUS_SECONDS: float = 5.0
const DEFENDER_PARRY_CLOCK_BONUS_SECONDS: float = 5.0
const DOCTRINE_TEMPO_CUT_SECONDS: float = 4.0
const DOCTRINE_MIN_DUEL_SECONDS: float = 6.0
const DOCTRINE_CLOCK_PLUNDER_SECONDS: float = 12.0
const DOCTRINE_EXTRA_TIME_SECONDS: float = 6.0
const DOCTRINE_GAMBIT_CUT_SECONDS: float = 5.0
const DOCTRINE_GAMBIT_WIN_CLOCK_BONUS: float = 15.0
const DOCTRINE_GAMBIT_LOSS_CLOCK_PENALTY: float = 30.0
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
	Vector2i(3, 3),
	Vector2i(4, 3),
	Vector2i(3, 4),
	Vector2i(4, 4),
]

const CENTER_STRATEGIC_2_STAR_COORDS: Array[Vector2i] = [
	Vector2i(4, 3),
	Vector2i(3, 4),
]

const ACT_1_TURN_ORDER: Array[String] = [
	"alpha_0",
	"bravo_0",
	"alpha_1",
	"bravo_1",
	"alpha_2",
	"bravo_2",
	"alpha_3",
	"bravo_3",
	"alpha_4",
	"bravo_4",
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
const KNIGHT_SHIELD_PIERCE_COOLDOWN: int = 3
const QUEEN_CRITICAL_PRESSURE_COOLDOWN: int = 3
const QUEEN_CRITICAL_PRESSURE_BONUS_POINTS: int = 5
const QUEEN_CRITICAL_PRESSURE_KING_DAMAGE: int = 1

enum BotDifficulty {
	EASY = 0,
	MEDIUM = 1,
	MASTER = 2,
}

enum MatchLengthPreset {
	FAST_11 = 11,
	STANDARD_19 = 19,
	EPIC_27 = 27,
}

enum QuestionTimerPreset {
	FAST = 0,
	STANDARD = 1,
	RELAXED = 2,
}

enum QuestionMixProfile {
	BALANCED = 0,
	PURE_TRIVIA = 1,
	CHESS_PRO = 2,
}

const PIECE_JOKER_COOLDOWN: int = 3
const ROOK_TIME_SHIELD_BONUS_SEC: float = 8.0
const QUEEN_GAMBIT_TIME_PENALTY_SEC: float = 5.0
const QUEEN_GAMBIT_MIN_OPPONENT_SEC: float = 6.0
const QUEEN_GAMBIT_FAIL_PENALTY_POINTS: int = 5
const HOT_STREAK_SCORE_MULTIPLIER: float = 1.5
const SPEED_BONUS_THRESHOLD_MS: int = 4000
const SPEED_BONUS_POINTS: int = 2
const TACTICAL_TOOL_CHARGES_PER_SLOT: int = 1
const TACTICAL_TOOL_MAX_CHARGES: int = 3

const PIECE_TACTICAL_TOOLS: Dictionary = {
	PieceRole.KNIGHT: [
		{"id": "shield_pierce", "slot": 0, "hotkey": "Q", "name_key": "TOOL_KNIGHT_Q_NAME", "desc_key": "TOOL_KNIGHT_Q_DESC", "phase": "selection", "icon": "tool_strike"},
		{"id": "knight_swap", "slot": 1, "hotkey": "W", "name_key": "TOOL_KNIGHT_W_NAME", "desc_key": "TOOL_KNIGHT_W_DESC", "phase": "question", "icon": "tool_shield"},
		{"id": "blitz_focus", "slot": 2, "hotkey": "E", "name_key": "TOOL_KNIGHT_E_NAME", "desc_key": "TOOL_KNIGHT_E_DESC", "phase": "question", "icon": "tool_insight"},
	],
	PieceRole.ROOK: [
		{"id": "royal_castle", "slot": 0, "hotkey": "Q", "name_key": "TOOL_ROOK_Q_NAME", "desc_key": "TOOL_ROOK_Q_DESC", "phase": "selection", "icon": "tool_strike"},
		{"id": "rook_time_shield", "slot": 1, "hotkey": "W", "name_key": "TOOL_ROOK_W_NAME", "desc_key": "TOOL_ROOK_W_DESC", "phase": "question", "icon": "tool_shield"},
		{"id": "stone_wall", "slot": 2, "hotkey": "E", "name_key": "TOOL_ROOK_E_NAME", "desc_key": "TOOL_ROOK_E_DESC", "phase": "question", "icon": "tool_insight"},
	],
	PieceRole.BISHOP: [
		{"id": "bishop_support", "slot": 0, "hotkey": "Q", "name_key": "TOOL_BISHOP_Q_NAME", "desc_key": "TOOL_BISHOP_Q_DESC", "phase": "question", "icon": "tool_strike"},
		{"id": "bishop_insight", "slot": 1, "hotkey": "W", "name_key": "TOOL_BISHOP_W_NAME", "desc_key": "TOOL_BISHOP_W_DESC", "phase": "question", "icon": "tool_shield"},
		{"id": "scholar_grace", "slot": 2, "hotkey": "E", "name_key": "TOOL_BISHOP_E_NAME", "desc_key": "TOOL_BISHOP_E_DESC", "phase": "question", "icon": "tool_insight"},
	],
	PieceRole.QUEEN: [
		{"id": "critical_pressure", "slot": 0, "hotkey": "Q", "name_key": "TOOL_QUEEN_Q_NAME", "desc_key": "TOOL_QUEEN_Q_DESC", "phase": "selection", "icon": "tool_strike"},
		{"id": "queen_gambit", "slot": 1, "hotkey": "W", "name_key": "TOOL_QUEEN_W_NAME", "desc_key": "TOOL_QUEEN_W_DESC", "phase": "question", "icon": "tool_shield"},
		{"id": "royal_surge", "slot": 2, "hotkey": "E", "name_key": "TOOL_QUEEN_E_NAME", "desc_key": "TOOL_QUEEN_E_DESC", "phase": "question", "icon": "tool_insight"},
	],
	PieceRole.PAWN: [
		{"id": "pawn_double_answer", "slot": 0, "hotkey": "Q", "name_key": "TOOL_PAWN_Q_NAME", "desc_key": "TOOL_PAWN_Q_DESC", "phase": "question", "icon": "tool_strike"},
		{"id": "vanguard_hint", "slot": 1, "hotkey": "W", "name_key": "TOOL_PAWN_W_NAME", "desc_key": "TOOL_PAWN_W_DESC", "phase": "question", "icon": "tool_shield"},
		{"id": "grit_seal", "slot": 2, "hotkey": "E", "name_key": "TOOL_PAWN_E_NAME", "desc_key": "TOOL_PAWN_E_DESC", "phase": "question", "icon": "tool_insight"},
	],
}


static func get_piece_tactical_tools(role_id: int) -> Array:
	if PIECE_TACTICAL_TOOLS.has(role_id):
		return PIECE_TACTICAL_TOOLS[role_id] as Array
	return PIECE_TACTICAL_TOOLS[PieceRole.KNIGHT] as Array

const QUESTION_SECONDS_MULTIPLE_CHOICE: int = 15
const QUESTION_SECONDS_NUMERIC: int = 20
const QUESTION_SECONDS_CHESS: int = 30
const SELECTION_PHASE_SECONDS: int = 12
const QUESTION_PHASE_SECONDS: int = QUESTION_SECONDS_MULTIPLE_CHOICE
const RESOLUTION_PHASE_SECONDS: int = 3
const SUDDEN_DEATH_TURN: int = 40

const ALPHA_BACK_ROW: int = 0
const BRAVO_BACK_ROW: int = 7
const ALPHA_KING_START: Vector2i = Vector2i(4, 0)
const BRAVO_KING_START: Vector2i = Vector2i(4, 7)

const ALPHA_GUARD_PAWN_COORDS: Array[Vector2i] = [
	Vector2i(3, 1),
	Vector2i(4, 1),
	Vector2i(5, 1),
]
const BRAVO_GUARD_PAWN_COORDS: Array[Vector2i] = [
	Vector2i(3, 6),
	Vector2i(4, 6),
	Vector2i(5, 6),
]

const KING_RECOVERY_SHIELD_TURNS: int = 1
const KING_ESCAPE_COOLDOWN_TURNS: int = 2

const POWER_STAR_COORDS: Array[Vector2i] = [
	Vector2i(3, 3),
	Vector2i(4, 4),
]

const POWER_STAR_TYPES: Array[int] = [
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
			return 7
		PieceRole.BISHOP:
			return 7
		PieceRole.QUEEN:
			return 7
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


static func get_default_match_settings() -> Dictionary:
	return {
		"bot_difficulty": BotDifficulty.MEDIUM,
		"time_control": TimeControlPreset.RAPID_10_0,
		"match_length": MatchLengthPreset.STANDARD_19,
		"question_timer": QuestionTimerPreset.STANDARD,
		"team_size": TEAM_SIZE,
		"question_mix": QuestionMixProfile.PURE_TRIVIA,
	}


static func sanitize_match_settings(raw: Dictionary) -> Dictionary:
	var defaults: Dictionary = get_default_match_settings()
	var diff: int = int(raw.get("bot_difficulty", defaults["bot_difficulty"]))
	if not (diff in [BotDifficulty.EASY, BotDifficulty.MEDIUM, BotDifficulty.MASTER]):
		diff = int(defaults["bot_difficulty"])
	var tc: int = int(raw.get("time_control", defaults["time_control"]))
	if not (tc in [TimeControlPreset.BLITZ_5_0, TimeControlPreset.RAPID_10_0, TimeControlPreset.CLASSIC_15_10]):
		tc = int(defaults["time_control"])
	var m_len: int = int(raw.get("match_length", defaults["match_length"]))
	if not (m_len in [MatchLengthPreset.FAST_11, MatchLengthPreset.STANDARD_19, MatchLengthPreset.EPIC_27]):
		m_len = int(defaults["match_length"])
	var q_timer: int = int(raw.get("question_timer", defaults["question_timer"]))
	if not (q_timer in [QuestionTimerPreset.FAST, QuestionTimerPreset.STANDARD, QuestionTimerPreset.RELAXED]):
		q_timer = int(defaults["question_timer"])
	var t_size: int = clampi(int(raw.get("team_size", defaults["team_size"])), 1, MAX_TEAM_SIZE)
	var q_mix: int = int(raw.get("question_mix", defaults["question_mix"]))
	if not (q_mix in [QuestionMixProfile.BALANCED, QuestionMixProfile.PURE_TRIVIA, QuestionMixProfile.CHESS_PRO]):
		q_mix = int(defaults["question_mix"])
	return {
		"bot_difficulty": diff,
		"time_control": tc,
		"match_length": m_len,
		"question_timer": q_timer,
		"team_size": t_size,
		"question_mix": q_mix,
	}


static func get_time_control_base_seconds(preset: int) -> float:
	match preset:
		TimeControlPreset.BLITZ_5_0:
			return 300.0
		TimeControlPreset.CLASSIC_15_10:
			return 900.0
	return 600.0


static func get_time_control_increment_seconds(preset: int) -> float:
	if preset == TimeControlPreset.CLASSIC_15_10:
		return 10.0
	return 0.0


static func get_time_control_label_key(preset: int) -> String:
	match preset:
		TimeControlPreset.BLITZ_5_0:
			return "TIME_CONTROL_BLITZ"
		TimeControlPreset.CLASSIC_15_10:
			return "TIME_CONTROL_CLASSIC"
	return "TIME_CONTROL_RAPID"


static func get_piece_material_points(role: int) -> int:
	match role:
		PieceRole.PAWN:
			return 1
		PieceRole.KNIGHT:
			return 3
		PieceRole.BISHOP:
			return 3
		PieceRole.ROOK:
			return 5
		PieceRole.QUEEN:
			return 9
	return 0


static func get_piece_centipawn_value(role: int) -> int:
	match role:
		PieceRole.PAWN:
			return 100
		PieceRole.KNIGHT:
			return 320
		PieceRole.BISHOP:
			return 330
		PieceRole.ROOK:
			return 500
		PieceRole.QUEEN:
			return 900
		PieceRole.KING:
			return 20000
	return 0


static func get_capture_duel_tier(captured_role: int, is_last_breath: bool = false) -> int:
	if is_last_breath:
		return 3
	match captured_role:
		PieceRole.PAWN:
			return 1
		PieceRole.KNIGHT, PieceRole.BISHOP:
			return 2
		PieceRole.ROOK, PieceRole.QUEEN:
			return 3
	return 1


static func get_capture_duel_seconds(captured_role: int, is_last_breath: bool = false) -> float:
	if is_last_breath or captured_role == PieceRole.QUEEN:
		return 15.0
	match captured_role:
		PieceRole.ROOK:
			return 14.0
		PieceRole.KNIGHT, PieceRole.BISHOP:
			return 12.0
		PieceRole.PAWN:
			return 10.0
	return 10.0


static func get_max_auction_bid(remaining_clock_sec: float) -> int:
	return mini(AUCTION_MAX_BID, int(floor(maxf(0.0, remaining_clock_sec) * AUCTION_MAX_CLOCK_FRACTION)))


static func is_center_auction_square(coord: Vector2i) -> bool:
	return coord in CENTER_CONTROL_COORDS


static func coord_to_algebraic(coord: Vector2i) -> String:
	if not is_valid_coord(coord):
		return ""
	var files: String = "abcdefgh"
	return "%s%d" % [files[coord.x], coord.y + 1]


static func algebraic_to_coord(sq: String) -> Vector2i:
	var s: String = sq.strip_edges().to_lower()
	if s.length() != 2:
		return Vector2i(-1, -1)
	var file_idx: int = "abcdefgh".find(s[0])
	var rank_idx: int = s[1].to_int() - 1
	var coord := Vector2i(file_idx, rank_idx)
	return coord if is_valid_coord(coord) else Vector2i(-1, -1)


static func get_role_short_code(role: int) -> String:
	match role:
		PieceRole.KING:
			return "K"
		PieceRole.QUEEN:
			return "Q"
		PieceRole.ROOK:
			return "R"
		PieceRole.BISHOP:
			return "B"
		PieceRole.KNIGHT:
			return "N"
		PieceRole.PAWN:
			return "P"
	return "P"


static func get_role_label_key(role: int) -> String:
	match role:
		PieceRole.KING:
			return "ROLE_KING"
		PieceRole.QUEEN:
			return "PIECE_QUEEN_NAME"
		PieceRole.ROOK:
			return "PIECE_ROOK_NAME"
		PieceRole.BISHOP:
			return "PIECE_BISHOP_NAME"
		PieceRole.KNIGHT:
			return "PIECE_KNIGHT_NAME"
		PieceRole.PAWN:
			return "PIECE_PAWN_NAME"
	return "PIECE_PAWN_NAME"


static func translate_piece_role(role: int) -> String:
	var key: String = get_role_label_key(role)
	var translated: String = TranslationServer.translate(key)
	if not translated.is_empty() and translated != key and not translated.begins_with("ROLE_") and not translated.begins_with("PIECE_"):
		return translated
	var loc: String = TranslationServer.get_locale().strip_edges().to_lower()
	var is_tr: bool = loc.begins_with("tr")
	var is_ru: bool = loc.begins_with("ru")
	match role:
		PieceRole.KING:
			return "Şah" if is_tr else ("Король" if is_ru else "King")
		PieceRole.QUEEN:
			return "Vezir" if is_tr else ("Ферзь" if is_ru else "Queen")
		PieceRole.ROOK:
			return "Kale" if is_tr else ("Ладья" if is_ru else "Rook")
		PieceRole.BISHOP:
			return "Fil" if is_tr else ("Слон" if is_ru else "Bishop")
		PieceRole.KNIGHT:
			return "At" if is_tr else ("Конь" if is_ru else "Knight")
		PieceRole.PAWN:
			return "Piyon" if is_tr else ("Пешка" if is_ru else "Pawn")
	return "Piyon" if is_tr else ("Пешка" if is_ru else "Pawn")


static func format_clock_mmss(seconds: float) -> String:
	var total: int = maxi(0, int(ceil(maxf(0.0, seconds))))
	var mins: int = int(total / 60)
	var secs: int = total % 60
	return "%02d:%02d" % [mins, secs]


static func format_match_roster_label(alpha_count: int, bravo_count: int) -> String:
	return "%dv%d" % [maxi(1, alpha_count), maxi(1, bravo_count)]


static func format_live_roster_label(alpha_count: int, bravo_count: int) -> String:
	return "%dv%d" % [maxi(0, alpha_count), maxi(0, bravo_count)]


static func get_required_team_size_for_preset(preset: int) -> int:
	match preset:
		LobbyFormatPreset.FORMAT_5V5:
			return 5
		LobbyFormatPreset.FORMAT_3V3:
			return 3
		LobbyFormatPreset.FORMAT_2V2:
			return 2
		LobbyFormatPreset.FORMAT_1V1:
			return 1
	return 0


static func get_preset_short_label(preset: int) -> String:
	match preset:
		LobbyFormatPreset.FORMAT_5V5:
			return "5v5"
		LobbyFormatPreset.FORMAT_3V3:
			return "3v3"
		LobbyFormatPreset.FORMAT_2V2:
			return "2v2"
		LobbyFormatPreset.FORMAT_1V1:
			return "1v1"
	return ""


static func get_bot_accuracy_for_difficulty(diff: int) -> float:
	match diff:
		BotDifficulty.EASY:
			return 0.40
		BotDifficulty.MASTER:
			return 0.72
	return 0.55


static func get_match_length_config(match_length: int) -> Dictionary:
	if match_length == MatchLengthPreset.FAST_11:
		return {
			"total_turns": 11,
			"act1_end": 4,
			"act2_start": 5,
			"act2_end": 10,
			"golden_final_turn": 11,
			"overtime_start": 12,
			"surrender_min_turn": 7,
		}
	if match_length == MatchLengthPreset.EPIC_27:
		return {
			"total_turns": 27,
			"act1_end": 10,
			"act2_start": 11,
			"act2_end": 26,
			"golden_final_turn": 27,
			"overtime_start": 28,
			"surrender_min_turn": 14,
		}
	return {
		"total_turns": 19,
		"act1_end": ACT_1_END_TURN,
		"act2_start": ACT_2_START_TURN,
		"act2_end": ACT_2_END_TURN,
		"golden_final_turn": GOLDEN_FINAL_TURN,
		"overtime_start": OVERTIME_START_TURN,
		"surrender_min_turn": SURRENDER_MIN_TURN,
	}


static func get_match_act(turn: int, match_length: int = MatchLengthPreset.STANDARD_19) -> int:
	var cfg: Dictionary = get_match_length_config(match_length)
	if turn <= int(cfg["act1_end"]):
		return MatchAct.ACT_1_OPENING
	if turn <= int(cfg["act2_end"]):
		return MatchAct.ACT_2_TEAM_WAR
	if turn == int(cfg["golden_final_turn"]):
		return MatchAct.ACT_3_GOLDEN_FINAL
	return MatchAct.OVERTIME


static func get_act1_active_piece_id(turn: int, match_length: int = MatchLengthPreset.STANDARD_19) -> String:
	var cfg: Dictionary = get_match_length_config(match_length)
	var act1_end: int = int(cfg["act1_end"])
	if turn >= 1 and turn <= act1_end and turn <= ACT_1_TURN_ORDER.size():
		return ACT_1_TURN_ORDER[turn - 1]
	return ""


static func get_act1_active_piece_id_for_rosters(
	turn: int,
	alpha_piece_ids: Array[String],
	bravo_piece_ids: Array[String],
	match_length: int = MatchLengthPreset.STANDARD_19
) -> String:
	var cfg: Dictionary = get_match_length_config(match_length)
	var act1_end: int = int(cfg["act1_end"])
	if turn < 1 or turn > act1_end:
		return ""
	if turn % 2 == 1:
		if alpha_piece_ids.is_empty():
			return ""
		var idx_a: int = int((turn - 1) / 2)
		return alpha_piece_ids[idx_a % alpha_piece_ids.size()]
	if bravo_piece_ids.is_empty():
		return ""
	var idx_b: int = int((turn - 2) / 2)
	return bravo_piece_ids[idx_b % bravo_piece_ids.size()]


static func get_act2_attacking_team(turn: int, match_length: int = MatchLengthPreset.STANDARD_19) -> int:
	var cfg: Dictionary = get_match_length_config(match_length)
	if turn < int(cfg["act2_start"]) or turn > int(cfg["act2_end"]):
		return Team.NONE
	return Team.ALPHA if (turn % 2 == 1) else Team.BRAVO


static func get_act2_active_piece_id_for_rosters(
	turn: int,
	alpha_piece_ids: Array[String],
	bravo_piece_ids: Array[String],
	match_length: int = MatchLengthPreset.STANDARD_19
) -> String:
	var cfg: Dictionary = get_match_length_config(match_length)
	var act2_start: int = int(cfg["act2_start"])
	var act2_end: int = int(cfg["act2_end"])
	if turn < act2_start or turn > act2_end:
		return ""
	var atk_team: int = get_act2_attacking_team(turn, match_length)
	var team_turn_idx: int = int((turn - act2_start) / 2)
	if atk_team == Team.ALPHA:
		if alpha_piece_ids.is_empty():
			return ""
		return alpha_piece_ids[team_turn_idx % alpha_piece_ids.size()]
	if bravo_piece_ids.is_empty():
		return ""
	return bravo_piece_ids[team_turn_idx % bravo_piece_ids.size()]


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


static func is_center_2_star_coord(coord: Vector2i) -> bool:
	return coord in CENTER_STRATEGIC_2_STAR_COORDS


static func get_tile_capture_points(tile_type: int, base_color_type: int, coord: Vector2i = Vector2i(-1, -1)) -> int:
	if tile_type == TileType.POWER_STAR:
		return TILE_CAPTURE_POINTS_3_STAR
	if is_center_2_star_coord(coord) or base_color_type == TileType.BLACK:
		return TILE_CAPTURE_POINTS_2_STAR
	return TILE_CAPTURE_POINTS_1_STAR


static func get_defense_points(is_power_star: bool) -> int:
	return DEFENSE_POINTS_3_STAR if is_power_star else DEFENSE_POINTS_STANDARD


static func get_question_duration_seconds(
	question_type: String,
	timer_preset: int = QuestionTimerPreset.STANDARD
) -> float:
	var mc_sec: float = float(QUESTION_SECONDS_MULTIPLE_CHOICE)
	var num_sec: float = float(QUESTION_SECONDS_NUMERIC)
	var chess_sec: float = float(QUESTION_SECONDS_CHESS)
	if timer_preset == QuestionTimerPreset.FAST:
		mc_sec = 12.0
		num_sec = 16.0
		chess_sec = 25.0
	elif timer_preset == QuestionTimerPreset.RELAXED:
		mc_sec = 20.0
		num_sec = 25.0
		chess_sec = 35.0

	match question_type:
		"multiple_choice":
			return mc_sec
		"numeric_estimation":
			return num_sec
		"mate_in_1", "chess_tactic", "chess":
			return chess_sec
	return mc_sec
