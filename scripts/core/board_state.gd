class_name BoardState
extends RefCounted
## Deterministic 8x8 board state, team ownership, piece registry,
## guard pawns, king recovery shields, castling rights, and BFS supply-line calculation.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")


class PieceState extends RefCounted:
	var piece_id: String = ""
	var team: int = GameTypes.Team.NONE
	var role: int = GameTypes.PieceRole.PAWN
	var coord: Vector2i = Vector2i.ZERO
	var home_coord: Vector2i = Vector2i.ZERO
	var has_promoted: bool = false
	var has_moved: bool = false
	var alive: bool = true
	var ability_cooldown: int = 0
	var joker_cooldown: int = 0
	var shield_pierce_active: bool = false
	var critical_pressure_active: bool = false

	func _init(
		p_id: String = "",
		p_team: int = GameTypes.Team.NONE,
		p_role: int = GameTypes.PieceRole.PAWN,
		p_coord: Vector2i = Vector2i.ZERO
	) -> void:
		piece_id = p_id
		team = p_team
		role = p_role
		coord = p_coord
		home_coord = p_coord

	func to_dict() -> Dictionary:
		return {
			"piece_id": piece_id,
			"team": team,
			"role": role,
			"coord": [coord.x, coord.y],
			"home_coord": [home_coord.x, home_coord.y],
			"has_promoted": has_promoted,
			"has_moved": has_moved,
			"alive": alive,
			"ability_cooldown": ability_cooldown,
			"joker_cooldown": joker_cooldown,
			"shield_pierce_active": shield_pierce_active,
			"critical_pressure_active": critical_pressure_active,
		}


var _tiles: Dictionary = {}
var _pieces: Dictionary = {}
var _guard_pawns: Dictionary = {}
var _king_coords: Dictionary = {}
var _king_shield_turns: Dictionary = {}
var _king_escape_cooldown: Dictionary = {}
var _castling_used: Dictionary = {}
var castling_rights: Dictionary = {"K": true, "Q": true, "k": true, "q": true}
var en_passant_target: Vector2i = Vector2i(-1, -1)
var en_passant_pawn_id: String = ""
var side_to_move: int = GameTypes.Team.ALPHA
var halfmove_clock: int = 0
var fullmove_number: int = 1
var position_history: Dictionary = {}
var captured_pieces: Dictionary = {
	GameTypes.Team.ALPHA: [],
	GameTypes.Team.BRAVO: [],
}
var last_move: Dictionary = {}
var current_turn: int = 1


func _init() -> void:
	_reset_internal_state()


func _reset_internal_state() -> void:
	_tiles.clear()
	_pieces.clear()
	_guard_pawns.clear()
	_king_coords = {
		GameTypes.Team.ALPHA: GameTypes.ALPHA_KING_START,
		GameTypes.Team.BRAVO: GameTypes.BRAVO_KING_START,
	}
	_king_shield_turns = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_king_escape_cooldown = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_castling_used = {
		GameTypes.Team.ALPHA: false,
		GameTypes.Team.BRAVO: false,
	}
	castling_rights = {"K": true, "Q": true, "k": true, "q": true}
	en_passant_target = Vector2i(-1, -1)
	en_passant_pawn_id = ""
	side_to_move = GameTypes.Team.ALPHA
	halfmove_clock = 0
	fullmove_number = 1
	position_history.clear()
	captured_pieces = {
		GameTypes.Team.ALPHA: [],
		GameTypes.Team.BRAVO: [],
	}
	last_move = {}
	current_turn = 1


func setup_standard_fide_board() -> void:
	var ChessEngineScript = load("res://scripts/core/chess_engine.gd")
	ChessEngineScript.setup_standard_position(self)


func is_fide_mode() -> bool:
	for p: PieceState in _pieces.values():
		if p != null and p.role == GameTypes.PieceRole.KING:
			return true
	return false


func get_all_pieces() -> Array[PieceState]:
	var result: Array[PieceState] = []
	for p: PieceState in _pieces.values():
		result.append(p)
	return result


func clone() -> BoardState:
	var copy := BoardState.new()
	copy.current_turn = current_turn
	copy.side_to_move = side_to_move
	copy.halfmove_clock = halfmove_clock
	copy.fullmove_number = fullmove_number
	copy.en_passant_target = en_passant_target
	copy.en_passant_pawn_id = en_passant_pawn_id
	copy.castling_rights = castling_rights.duplicate(true)
	copy.position_history = position_history.duplicate(true)
	copy.captured_pieces = captured_pieces.duplicate(true)
	copy.last_move = last_move.duplicate(true)
	copy._king_coords = _king_coords.duplicate(true)
	copy._king_shield_turns = _king_shield_turns.duplicate(true)
	copy._king_escape_cooldown = _king_escape_cooldown.duplicate(true)
	copy._castling_used = _castling_used.duplicate(true)
	for coord: Vector2i in _tiles.keys():
		var t: BoardTile = _tiles[coord]
		var tc := BoardTile.new(t.coord, t.base_color_type)
		tc.tile_type = t.tile_type
		tc.owner_team = t.owner_team
		tc.category = t.category
		copy._tiles[coord] = tc
	for pid: String in _pieces.keys():
		var p: PieceState = _pieces[pid]
		var pc := PieceState.new(p.piece_id, p.team, p.role, p.coord)
		pc.home_coord = p.home_coord
		pc.has_promoted = p.has_promoted
		pc.has_moved = p.has_moved
		pc.alive = p.alive
		pc.ability_cooldown = p.ability_cooldown
		pc.joker_cooldown = p.joker_cooldown
		pc.shield_pierce_active = p.shield_pierce_active
		pc.critical_pressure_active = p.critical_pressure_active
		copy._pieces[pid] = pc
	return copy


func _shuffle_strings(arr: Array[String], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _build_balanced_category_pool(count: int, rng: RandomNumberGenerator) -> Array[String]:
	var pool: Array[String] = []
	var base: Array[String] = []
	for cat: String in GameTypes.WHITE_TILE_CATEGORIES:
		base.append(cat)
	while pool.size() < count:
		var chunk: Array[String] = base.duplicate()
		_shuffle_strings(chunk, rng)
		for cat: String in chunk:
			if pool.size() >= count:
				break
			pool.append(cat)
	_shuffle_strings(pool, rng)
	return pool


func setup_default_board(
	alpha_roles: Array[int] = [],
	bravo_roles: Array[int] = [],
	alpha_piece_ids: Array[String] = [],
	bravo_piece_ids: Array[String] = [],
	question_mix: int = GameTypes.QuestionMixProfile.BALANCED,
	board_seed: int = 0
) -> void:
	_reset_internal_state()

	var rng := RandomNumberGenerator.new()
	if board_seed != 0:
		rng.seed = board_seed
	else:
		randomize()
		rng.randomize()

	var black_chess_targets: Array[Vector2i] = []
	if question_mix == GameTypes.QuestionMixProfile.PURE_TRIVIA:
		black_chess_targets = [
			Vector2i(2, 2), Vector2i(6, 2),
			Vector2i(1, 5), Vector2i(5, 5),
		]
	else:
		black_chess_targets = [
			Vector2i(1, 1), Vector2i(7, 1),
			Vector2i(0, 2), Vector2i(2, 2), Vector2i(6, 2),
			Vector2i(1, 3), Vector2i(5, 3),
			Vector2i(2, 4), Vector2i(6, 4),
			Vector2i(1, 5), Vector2i(5, 5), Vector2i(7, 5),
			Vector2i(0, 6), Vector2i(6, 6),
		]

	var playable_white_coords: Array[Vector2i] = []
	var back_row_white_coords: Array[Vector2i] = []
	var black_trivia_coords: Array[Vector2i] = []
	var star_trivia_coords: Array[Vector2i] = []

	for y in range(GameTypes.BOARD_HEIGHT):
		for x in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var base_color: int = GameTypes.get_base_color_type(coord)
			var tile := BoardTile.new(coord, base_color)
			if coord in GameTypes.POWER_STAR_COORDS:
				if base_color == GameTypes.TileType.BLACK and question_mix == GameTypes.QuestionMixProfile.CHESS_PRO:
					tile.category = GameTypes.BLACK_TILE_CATEGORY
				else:
					star_trivia_coords.append(coord)
			elif base_color == GameTypes.TileType.BLACK:
				if question_mix == GameTypes.QuestionMixProfile.CHESS_PRO or (coord in black_chess_targets):
					tile.category = GameTypes.BLACK_TILE_CATEGORY
				else:
					black_trivia_coords.append(coord)
			elif y >= 1 and y <= 6:
				playable_white_coords.append(coord)
			else:
				back_row_white_coords.append(coord)
			_tiles[coord] = tile

	# Assign balanced & shuffled categories to each trivia tile group so every match is fresh.
	var playable_white_pool: Array[String] = _build_balanced_category_pool(playable_white_coords.size(), rng)
	for i in range(playable_white_coords.size()):
		(_tiles[playable_white_coords[i]] as BoardTile).category = playable_white_pool[i]

	var black_trivia_pool: Array[String] = _build_balanced_category_pool(black_trivia_coords.size(), rng)
	for i in range(black_trivia_coords.size()):
		(_tiles[black_trivia_coords[i]] as BoardTile).category = black_trivia_pool[i]

	var back_row_pool: Array[String] = _build_balanced_category_pool(back_row_white_coords.size(), rng)
	for i in range(back_row_white_coords.size()):
		(_tiles[back_row_white_coords[i]] as BoardTile).category = back_row_pool[i]

	var star_cat_pool: Array[String] = _build_balanced_category_pool(star_trivia_coords.size(), rng)
	for i in range(star_trivia_coords.size()):
		(_tiles[star_trivia_coords[i]] as BoardTile).category = star_cat_pool[i]

	# Place the 2 symmetric central 3-star Auction power star tiles (d4, e5).
	for i in range(GameTypes.POWER_STAR_COORDS.size()):
		var star_coord: Vector2i = GameTypes.POWER_STAR_COORDS[i]
		var star_tile: BoardTile = get_tile(star_coord)
		if star_tile != null:
			star_tile.tile_type = GameTypes.TileType.POWER_STAR
			star_tile.power_star_type = GameTypes.POWER_STAR_TYPES[i % GameTypes.POWER_STAR_TYPES.size()]

	# Initialize Alpha back row (y = 0) and Bravo back row (y = 7).
	for x in range(GameTypes.BOARD_WIDTH):
		var alpha_tile: BoardTile = get_tile(Vector2i(x, GameTypes.ALPHA_BACK_ROW))
		alpha_tile.owner_team = GameTypes.Team.ALPHA
		alpha_tile.base_hp = GameTypes.DEFAULT_TILE_HP

		var bravo_tile: BoardTile = get_tile(Vector2i(x, GameTypes.BRAVO_BACK_ROW))
		bravo_tile.owner_team = GameTypes.Team.BRAVO
		bravo_tile.base_hp = GameTypes.DEFAULT_TILE_HP

	# Setup 4 HP King base tiles on authentic e1 (4,0) and e8 (4,7).
	_configure_king_tile(GameTypes.Team.ALPHA, GameTypes.ALPHA_KING_START)
	_configure_king_tile(GameTypes.Team.BRAVO, GameTypes.BRAVO_KING_START)

	# Place 3 fixed Guard Pawns shielding each King (d2/e2/f2 and d7/e7/f7).
	for g_coord: Vector2i in GameTypes.ALPHA_GUARD_PAWN_COORDS:
		add_guard_pawn(g_coord, GameTypes.Team.ALPHA)
		var g_tile_a: BoardTile = get_tile(g_coord)
		if g_tile_a != null:
			g_tile_a.owner_team = GameTypes.Team.ALPHA
			g_tile_a.base_hp = GameTypes.DEFAULT_TILE_HP
	for g_coord_b: Vector2i in GameTypes.BRAVO_GUARD_PAWN_COORDS:
		add_guard_pawn(g_coord_b, GameTypes.Team.BRAVO)
		var g_tile_b: BoardTile = get_tile(g_coord_b)
		if g_tile_b != null:
			g_tile_b.owner_team = GameTypes.Team.BRAVO
			g_tile_b.base_hp = GameTypes.DEFAULT_TILE_HP

	# Spawn starting pieces per team on authentic chess squares (conflict-free 1v1..5v5).
	var default_roles: Array[int] = [
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.QUEEN,
	]
	var resolved_alpha: Array[int] = default_roles if alpha_roles.is_empty() else alpha_roles
	var resolved_bravo: Array[int] = default_roles if bravo_roles.is_empty() else bravo_roles

	var alpha_count: int = mini(resolved_alpha.size(), GameTypes.MAX_TEAM_SIZE)
	var used_alpha_coords: Dictionary = {}
	for i in range(alpha_count):
		var a_pid: String = alpha_piece_ids[i] if alpha_piece_ids.size() == alpha_count else ("alpha_%d" % i)
		var a_role: int = resolved_alpha[i]
		var a_coord: Vector2i = _pick_starting_coord(GameTypes.Team.ALPHA, a_role, used_alpha_coords)
		used_alpha_coords[a_coord] = true
		var a_tile: BoardTile = get_tile(a_coord)
		if a_tile != null and not a_tile.is_king_base():
			a_tile.owner_team = GameTypes.Team.ALPHA
			a_tile.base_hp = GameTypes.DEFAULT_TILE_HP
		add_piece(a_pid, GameTypes.Team.ALPHA, a_role, a_coord)

	var bravo_count: int = mini(resolved_bravo.size(), GameTypes.MAX_TEAM_SIZE)
	var used_bravo_coords: Dictionary = {}
	for i in range(bravo_count):
		var b_pid: String = bravo_piece_ids[i] if bravo_piece_ids.size() == bravo_count else ("bravo_%d" % i)
		var b_role: int = resolved_bravo[i]
		var b_coord: Vector2i = _pick_starting_coord(GameTypes.Team.BRAVO, b_role, used_bravo_coords)
		used_bravo_coords[b_coord] = true
		var b_tile: BoardTile = get_tile(b_coord)
		if b_tile != null and not b_tile.is_king_base():
			b_tile.owner_team = GameTypes.Team.BRAVO
			b_tile.base_hp = GameTypes.DEFAULT_TILE_HP
		add_piece(b_pid, GameTypes.Team.BRAVO, b_role, b_coord)

	recalculate_supply_lines()


static func _get_primary_role_coord(team: int, role: int) -> Vector2i:
	if team == GameTypes.Team.ALPHA:
		match role:
			GameTypes.PieceRole.QUEEN:
				return Vector2i(3, 0) # d1
			GameTypes.PieceRole.BISHOP:
				return Vector2i(5, 0) # f1
			GameTypes.PieceRole.ROOK:
				return Vector2i(0, 0) # a1
			GameTypes.PieceRole.KNIGHT:
				return Vector2i(1, 0) # b1
			GameTypes.PieceRole.PAWN:
				return Vector2i(2, 1) # c2
	else:
		match role:
			GameTypes.PieceRole.QUEEN:
				return Vector2i(3, 7) # d8
			GameTypes.PieceRole.BISHOP:
				return Vector2i(5, 7) # f8
			GameTypes.PieceRole.ROOK:
				return Vector2i(7, 7) # h8
			GameTypes.PieceRole.KNIGHT:
				return Vector2i(6, 7) # g8
			GameTypes.PieceRole.PAWN:
				return Vector2i(2, 6) # c7
	return Vector2i(0, 0)


static func _pick_starting_coord(team: int, role: int, used_coords: Dictionary) -> Vector2i:
	var primary: Vector2i = _get_primary_role_coord(team, role)
	if not used_coords.has(primary):
		return primary
	var fallbacks: Array[Vector2i] = []
	if team == GameTypes.Team.ALPHA:
		if role == GameTypes.PieceRole.PAWN:
			fallbacks = [Vector2i(6, 1), Vector2i(1, 1), Vector2i(0, 1), Vector2i(7, 1), Vector2i(2, 0), Vector2i(7, 0), Vector2i(6, 0)]
		else:
			fallbacks = [Vector2i(2, 0), Vector2i(7, 0), Vector2i(6, 0), Vector2i(6, 1), Vector2i(1, 1), Vector2i(0, 1), Vector2i(7, 1)]
	else:
		if role == GameTypes.PieceRole.PAWN:
			fallbacks = [Vector2i(6, 6), Vector2i(1, 6), Vector2i(7, 6), Vector2i(0, 6), Vector2i(2, 7), Vector2i(0, 7), Vector2i(1, 7)]
		else:
			fallbacks = [Vector2i(2, 7), Vector2i(0, 7), Vector2i(1, 7), Vector2i(6, 6), Vector2i(1, 6), Vector2i(7, 6), Vector2i(0, 6)]
	for cand: Vector2i in fallbacks:
		if not used_coords.has(cand):
			return cand
	return primary


static func _extract_slot_index(piece_id: String, fallback: int) -> int:
	var parts: PackedStringArray = piece_id.split("_")
	if parts.size() >= 2 and parts[parts.size() - 1].is_valid_int():
		return clampi(parts[parts.size() - 1].to_int(), 0, GameTypes.MAX_TEAM_SIZE - 1)
	return fallback


func _configure_king_tile(team: int, coord: Vector2i) -> void:
	var king_tile: BoardTile = get_tile(coord)
	if king_tile == null:
		return
	king_tile.tile_type = GameTypes.TileType.KING_BASE
	king_tile.owner_team = team
	king_tile.king_hp = GameTypes.KING_INITIAL_HP
	king_tile.base_hp = 0
	king_tile.fortification_hp = 0
	_king_coords[team] = coord


func get_tile(coord: Vector2i) -> BoardTile:
	return _tiles.get(coord, null)


func get_tile_category(coord: Vector2i) -> String:
	var tile: BoardTile = get_tile(coord)
	return tile.category if tile != null else ""


func get_tile_categories_map() -> Dictionary:
	var out: Dictionary = {}
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = get_tile(coord)
			if tile != null:
				out["%d,%d" % [x, y]] = tile.category
	return out


func get_center_control_coords() -> Array[Vector2i]:
	return GameTypes.CENTER_CONTROL_COORDS.duplicate()


func get_center_control_counts() -> Dictionary:
	var alpha_count: int = 0
	var bravo_count: int = 0
	for coord: Vector2i in GameTypes.CENTER_CONTROL_COORDS:
		var tile: BoardTile = get_tile(coord)
		if tile == null:
			continue
		if tile.owner_team == GameTypes.Team.ALPHA:
			alpha_count += 1
		elif tile.owner_team == GameTypes.Team.BRAVO:
			bravo_count += 1
	return {
		GameTypes.Team.ALPHA: alpha_count,
		GameTypes.Team.BRAVO: bravo_count,
	}


func get_center_control_owner() -> int:
	var counts: Dictionary = get_center_control_counts()
	var alpha_count: int = int(counts.get(GameTypes.Team.ALPHA, 0))
	var bravo_count: int = int(counts.get(GameTypes.Team.BRAVO, 0))
	if alpha_count >= GameTypes.CENTER_CONTROL_MIN_TILES:
		return GameTypes.Team.ALPHA
	if bravo_count >= GameTypes.CENTER_CONTROL_MIN_TILES:
		return GameTypes.Team.BRAVO
	return GameTypes.Team.NONE


func get_tile_count() -> int:
	return _tiles.size()


func get_all_tiles() -> Array[BoardTile]:
	var result: Array[BoardTile] = []
	for tile in _tiles.values():
		result.append(tile)
	return result


func get_king_coord(team: int) -> Vector2i:
	return _king_coords.get(team, Vector2i(-1, -1))


func get_king_tile(team: int) -> BoardTile:
	var coord: Vector2i = get_king_coord(team)
	if not GameTypes.is_valid_coord(coord):
		return null
	return get_tile(coord)


func get_power_star_tiles() -> Array[BoardTile]:
	var result: Array[BoardTile] = []
	for star_coord in GameTypes.POWER_STAR_COORDS:
		var tile: BoardTile = get_tile(star_coord)
		if tile != null:
			result.append(tile)
	return result


func add_piece(piece_id: String, team: int, role: int, coord: Vector2i) -> PieceState:
	var piece := PieceState.new(piece_id, team, role, coord)
	_pieces[piece_id] = piece
	return piece


func remove_piece(piece_id: String) -> bool:
	return _pieces.erase(piece_id)


func get_piece(piece_id: String) -> PieceState:
	return _pieces.get(piece_id, null)


func get_piece_at(coord: Vector2i) -> PieceState:
	for piece: PieceState in _pieces.values():
		if piece != null and piece.alive and piece.coord == coord:
			return piece
	return null


func get_team_pieces(team: int) -> Array[PieceState]:
	var result: Array[PieceState] = []
	for piece: PieceState in _pieces.values():
		if piece.team == team:
			result.append(piece)
	return result


func get_team_piece_ids(team: int) -> Array[String]:
	var ids: Array[String] = []
	for piece: PieceState in _pieces.values():
		if piece.team == team:
			ids.append(piece.piece_id)
	ids.sort()
	return ids


func get_all_piece_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.append_array(get_team_piece_ids(GameTypes.Team.ALPHA))
	ids.append_array(get_team_piece_ids(GameTypes.Team.BRAVO))
	return ids


func has_used_castling(team: int) -> bool:
	return _castling_used.get(team, true)


func mark_castling_used(team: int) -> void:
	_castling_used[team] = true


func add_guard_pawn(coord: Vector2i, team: int) -> void:
	if not GameTypes.is_valid_coord(coord) or (team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO):
		return
	_guard_pawns[coord] = team


func remove_guard_pawn(coord: Vector2i) -> bool:
	return _guard_pawns.erase(coord)


func has_guard_pawn(coord: Vector2i) -> bool:
	return _guard_pawns.has(coord)


func get_guard_pawn_team(coord: Vector2i) -> int:
	return int(_guard_pawns.get(coord, GameTypes.Team.NONE))


func get_guard_pawns(team: int = GameTypes.Team.NONE) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for coord_var: Variant in _guard_pawns.keys():
		var c: Vector2i = coord_var as Vector2i
		var g_team: int = int(_guard_pawns[c])
		if team == GameTypes.Team.NONE or g_team == team:
			result.append({"coord": c, "team": g_team})
	return result


func get_team_guard_pawn_coords(team: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for coord_var: Variant in _guard_pawns.keys():
		var c: Vector2i = coord_var as Vector2i
		if int(_guard_pawns[c]) == team:
			result.append(c)
	return result


func clear_guard_pawns() -> void:
	_guard_pawns.clear()


func get_king_shield_turns(team: int) -> int:
	return int(_king_shield_turns.get(team, 0))


func is_king_shielded(team: int) -> bool:
	return get_king_shield_turns(team) > 0


func set_king_shield_turns(team: int, turns: int) -> void:
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return
	_king_shield_turns[team] = maxi(0, turns)


func tick_king_shields(acting_team: int = GameTypes.Team.NONE, exclude_teams: Array[int] = []) -> void:
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		if team in exclude_teams:
			continue
		if acting_team != GameTypes.Team.NONE and acting_team != GameTypes.get_enemy_team(team):
			continue
		var cur: int = int(_king_shield_turns.get(team, 0))
		if cur > 0:
			_king_shield_turns[team] = maxi(0, cur - 1)


func get_king_escape_cooldown(team: int) -> int:
	return int(_king_escape_cooldown.get(team, 0))


func set_king_escape_cooldown(team: int, turns: int) -> void:
	if team != GameTypes.Team.ALPHA and team != GameTypes.Team.BRAVO:
		return
	_king_escape_cooldown[team] = maxi(0, turns)


func can_use_king_escape(team: int) -> bool:
	var king_tile: BoardTile = get_king_tile(team)
	return king_tile != null and king_tile.king_hp > 0 and get_king_escape_cooldown(team) <= 0


func tick_king_escape_cooldowns(exclude_teams: Array[int] = []) -> void:
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		if team in exclude_teams:
			continue
		var cur: int = int(_king_escape_cooldown.get(team, 0))
		if cur > 0:
			_king_escape_cooldown[team] = maxi(0, cur - 1)


func is_square_occupied_by_unit(coord: Vector2i) -> bool:
	if not GameTypes.is_valid_coord(coord):
		return true
	if get_piece_at(coord) != null:
		return true
	if has_guard_pawn(coord):
		return true
	var tile: BoardTile = get_tile(coord)
	if tile != null and tile.is_king_base():
		return true
	return false


func find_safe_retreat_coord(piece: PieceState, exclude_coord: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	if piece == null:
		return Vector2i(-1, -1)
	if GameTypes.is_valid_coord(piece.home_coord) and piece.home_coord != exclude_coord and not is_square_occupied_by_unit(piece.home_coord):
		return piece.home_coord
	var back_y: int = GameTypes.ALPHA_BACK_ROW if piece.team == GameTypes.Team.ALPHA else GameTypes.BRAVO_BACK_ROW
	var pawn_y: int = back_y + GameTypes.get_forward_direction(piece.team)
	for row_y: int in [back_y, pawn_y]:
		for x: int in range(GameTypes.BOARD_WIDTH):
			var cand := Vector2i(x, row_y)
			if cand != exclude_coord and not is_square_occupied_by_unit(cand):
				return cand
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var cand2 := Vector2i(x, y)
			if cand2 != exclude_coord and not is_square_occupied_by_unit(cand2):
				return cand2
	return piece.coord


func set_king_coord(team: int, new_coord: Vector2i) -> bool:
	var old_coord: Vector2i = get_king_coord(team)
	var old_tile: BoardTile = get_tile(old_coord)
	var new_tile: BoardTile = get_tile(new_coord)
	if old_tile == null or new_tile == null:
		return false

	var saved_king_hp: int = old_tile.king_hp
	old_tile.tile_type = old_tile.base_color_type
	old_tile.king_hp = 0
	old_tile.base_hp = GameTypes.DEFAULT_TILE_HP

	new_tile.tile_type = GameTypes.TileType.KING_BASE
	new_tile.owner_team = team
	new_tile.king_hp = saved_king_hp
	new_tile.base_hp = 0
	_king_coords[team] = new_coord
	return true


func set_tile_owner(coord: Vector2i, team: int, fortification_bonus: int = 0) -> void:
	var tile: BoardTile = get_tile(coord)
	if tile == null:
		return
	tile.owner_team = team
	if not tile.is_king_base():
		tile.base_hp = GameTypes.DEFAULT_TILE_HP if team != GameTypes.Team.NONE else 0
		tile.fortification_hp = maxi(0, fortification_bonus)


func has_active_power_star(team: int, star_type: int) -> bool:
	for star_tile in get_power_star_tiles():
		if star_tile.owner_team == team and star_tile.power_star_type == star_type and star_tile.is_supplied:
			return true
	return false


func recalculate_supply_lines() -> void:
	for tile: BoardTile in _tiles.values():
		tile.is_supplied = false
		tile.power_star_active = false

	_compute_team_supply(GameTypes.Team.ALPHA)
	_compute_team_supply(GameTypes.Team.BRAVO)

	for star_tile in get_power_star_tiles():
		star_tile.power_star_active = (star_tile.owner_team != GameTypes.Team.NONE and star_tile.is_supplied)


func tick_tile_shields(exclude_coords: Array[Vector2i] = []) -> void:
	for tile: BoardTile in _tiles.values():
		if tile.shield_turns > 0 and not (tile.coord in exclude_coords):
			tile.shield_turns = maxi(0, tile.shield_turns - 1)


func _compute_team_supply(team: int) -> void:
	var king_coord: Vector2i = get_king_coord(team)
	var king_tile: BoardTile = get_tile(king_coord)
	if king_tile == null or king_tile.owner_team != team or king_tile.king_hp <= 0:
		return

	var visited: Dictionary = {}
	var queue: Array[Vector2i] = [king_coord]
	visited[king_coord] = true
	king_tile.is_supplied = true

	var directions: Array[Vector2i] = [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
	]

	var beacon_owned: bool = false
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		var current_tile: BoardTile = get_tile(current)
		if current_tile != null and current_tile.power_star_type == GameTypes.PowerStarType.SUPPLY_BEACON:
			beacon_owned = true

		for dir in directions:
			var next_coord: Vector2i = current + dir
			if visited.has(next_coord) or not GameTypes.is_valid_coord(next_coord):
				continue
			var next_tile: BoardTile = get_tile(next_coord)
			if next_tile != null and next_tile.owner_team == team:
				visited[next_coord] = true
				next_tile.is_supplied = true
				queue.append(next_coord)

	# Supply Beacon star grants global supply to all team-owned tiles while connected.
	if beacon_owned:
		for tile: BoardTile in _tiles.values():
			if tile.owner_team == team:
				tile.is_supplied = true


func is_tile_supplied(coord: Vector2i) -> bool:
	var tile: BoardTile = get_tile(coord)
	return tile != null and tile.is_supplied


func is_piece_supplied(piece_id: String) -> bool:
	var piece: PieceState = get_piece(piece_id)
	if piece == null:
		return false
	return is_tile_supplied(piece.coord)


func get_isolated_tiles(team: int) -> Array[BoardTile]:
	var result: Array[BoardTile] = []
	for tile: BoardTile in _tiles.values():
		if tile.owner_team == team and not tile.is_supplied:
			result.append(tile)
	return result


func to_dict() -> Dictionary:
	var tiles_data: Array[Dictionary] = []
	for y in range(GameTypes.BOARD_HEIGHT):
		for x in range(GameTypes.BOARD_WIDTH):
			var tile: BoardTile = get_tile(Vector2i(x, y))
			tiles_data.append(tile.to_dict())

	var pieces_data: Array[Dictionary] = []
	for piece: PieceState in _pieces.values():
		if piece != null and piece.alive:
			pieces_data.append(piece.to_dict())

	var alpha_king: Vector2i = get_king_coord(GameTypes.Team.ALPHA)
	var bravo_king: Vector2i = get_king_coord(GameTypes.Team.BRAVO)

	var guard_data: Array[Dictionary] = []
	for g_coord_var: Variant in _guard_pawns.keys():
		var gc: Vector2i = g_coord_var as Vector2i
		guard_data.append({"coord": [gc.x, gc.y], "team": int(_guard_pawns[gc])})

	return {
		"current_turn": current_turn,
		"side_to_move": side_to_move,
		"halfmove_clock": halfmove_clock,
		"fullmove_number": fullmove_number,
		"castling_rights": castling_rights.duplicate(true),
		"en_passant_target": [en_passant_target.x, en_passant_target.y],
		"en_passant_pawn_id": en_passant_pawn_id,
		"position_history": position_history.duplicate(true),
		"captured_pieces": {
			str(GameTypes.Team.ALPHA): (captured_pieces.get(GameTypes.Team.ALPHA, []) as Array).duplicate(true),
			str(GameTypes.Team.BRAVO): (captured_pieces.get(GameTypes.Team.BRAVO, []) as Array).duplicate(true),
		},
		"last_move": _serialize_move_dict(last_move),
		"castling_used": _castling_used.duplicate(),
		"king_coords": {
			GameTypes.Team.ALPHA: [alpha_king.x, alpha_king.y],
			GameTypes.Team.BRAVO: [bravo_king.x, bravo_king.y],
		},
		"king_shield_turns": _king_shield_turns.duplicate(),
		"king_escape_cooldown": _king_escape_cooldown.duplicate(),
		"guard_pawns": guard_data,
		"tiles": tiles_data,
		"pieces": pieces_data,
	}


static func _serialize_move_dict(mv: Dictionary) -> Dictionary:
	if mv.is_empty():
		return {}
	var out: Dictionary = {}
	for k: Variant in mv.keys():
		var v: Variant = mv[k]
		if v is Vector2i:
			out[k] = [v.x, v.y]
		else:
			out[k] = v
	return out


static func _deserialize_move_dict(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	var out: Dictionary = raw.duplicate(true)
	for coord_key: String in ["from", "to", "en_passant_capture_coord", "rook_from", "rook_to"]:
		if out.has(coord_key) and out[coord_key] is Array:
			var arr: Array = out[coord_key]
			if arr.size() >= 2:
				out[coord_key] = Vector2i(int(arr[0]), int(arr[1]))
	return out


func apply_dict(data: Dictionary) -> void:
	_reset_internal_state()
	current_turn = int(data.get("current_turn", 1))
	side_to_move = int(data.get("side_to_move", GameTypes.Team.ALPHA))
	halfmove_clock = int(data.get("halfmove_clock", 0))
	fullmove_number = maxi(1, int(data.get("fullmove_number", 1)))
	var raw_cr: Dictionary = data.get("castling_rights", {})
	if not raw_cr.is_empty():
		for ck: String in ["K", "Q", "k", "q"]:
			castling_rights[ck] = bool(raw_cr.get(ck, false))
	var raw_ep: Variant = data.get("en_passant_target", [-1, -1])
	if raw_ep is Array and (raw_ep as Array).size() >= 2:
		en_passant_target = Vector2i(int((raw_ep as Array)[0]), int((raw_ep as Array)[1]))
	elif raw_ep is Vector2i:
		en_passant_target = raw_ep
	en_passant_pawn_id = str(data.get("en_passant_pawn_id", ""))
	var raw_hist: Dictionary = data.get("position_history", {})
	if not raw_hist.is_empty():
		position_history = raw_hist.duplicate(true)
	var raw_caps: Dictionary = data.get("captured_pieces", {})
	captured_pieces = {
		GameTypes.Team.ALPHA: [],
		GameTypes.Team.BRAVO: [],
	}
	for team_key: Variant in raw_caps.keys():
		var tid: int = int(team_key)
		if raw_caps[team_key] is Array:
			captured_pieces[tid] = (raw_caps[team_key] as Array).duplicate(true)
	var raw_last: Variant = data.get("last_move", {})
	if raw_last is Dictionary:
		last_move = _deserialize_move_dict(raw_last as Dictionary)

	var raw_castling: Dictionary = data.get("castling_used", {})
	for key: Variant in raw_castling.keys():
		var team_id: int = int(key)
		_castling_used[team_id] = bool(raw_castling[key])

	var raw_kshield: Dictionary = data.get("king_shield_turns", {})
	for key: Variant in raw_kshield.keys():
		_king_shield_turns[int(key)] = maxi(0, int(raw_kshield[key]))

	var raw_kescape: Dictionary = data.get("king_escape_cooldown", {})
	for key: Variant in raw_kescape.keys():
		_king_escape_cooldown[int(key)] = maxi(0, int(raw_kescape[key]))

	var raw_guards: Array = data.get("guard_pawns", [])
	for g_entry: Variant in raw_guards:
		if not (g_entry is Dictionary):
			continue
		var gd: Dictionary = g_entry as Dictionary
		var gc_arr: Array = gd.get("coord", [])
		if gc_arr.size() >= 2:
			add_guard_pawn(Vector2i(int(gc_arr[0]), int(gc_arr[1])), int(gd.get("team", GameTypes.Team.NONE)))

	var raw_tiles: Array = data.get("tiles", [])
	for tile_entry: Variant in raw_tiles:
		if not (tile_entry is Dictionary):
			continue
		var tile: BoardTile = BoardTile.from_dict(tile_entry as Dictionary)
		_tiles[tile.coord] = tile
		if tile.is_king_base() and tile.owner_team != GameTypes.Team.NONE:
			_king_coords[tile.owner_team] = tile.coord

	var raw_kings: Dictionary = data.get("king_coords", {})
	for key: Variant in raw_kings.keys():
		var team_id: int = int(key)
		var arr: Variant = raw_kings[key]
		if arr is Array and (arr as Array).size() >= 2:
			_king_coords[team_id] = Vector2i(int((arr as Array)[0]), int((arr as Array)[1]))

	var raw_pieces: Array = data.get("pieces", [])
	for piece_entry: Variant in raw_pieces:
		if not (piece_entry is Dictionary):
			continue
		var p_dict: Dictionary = piece_entry as Dictionary
		var p_coord_arr: Array = p_dict.get("coord", [0, 0])
		var px: int = int(p_coord_arr[0]) if p_coord_arr.size() >= 1 else 0
		var py: int = int(p_coord_arr[1]) if p_coord_arr.size() >= 2 else 0
		var piece := PieceState.new(
			str(p_dict.get("piece_id", "")),
			int(p_dict.get("team", GameTypes.Team.NONE)),
			int(p_dict.get("role", GameTypes.PieceRole.PAWN)),
			Vector2i(px, py)
		)
		var h_coord_arr: Array = p_dict.get("home_coord", [px, py])
		if h_coord_arr.size() >= 2:
			piece.home_coord = Vector2i(int(h_coord_arr[0]), int(h_coord_arr[1]))
		piece.has_promoted = bool(p_dict.get("has_promoted", false))
		piece.has_moved = bool(p_dict.get("has_moved", false))
		piece.alive = bool(p_dict.get("alive", true))
		if not piece.alive:
			continue
		piece.ability_cooldown = int(p_dict.get("ability_cooldown", 0))
		piece.joker_cooldown = int(p_dict.get("joker_cooldown", 0))
		piece.shield_pierce_active = bool(p_dict.get("shield_pierce_active", false))
		piece.critical_pressure_active = bool(p_dict.get("critical_pressure_active", false))
		_pieces[piece.piece_id] = piece
		if piece.role == GameTypes.PieceRole.KING and piece.alive:
			_king_coords[piece.team] = piece.coord
