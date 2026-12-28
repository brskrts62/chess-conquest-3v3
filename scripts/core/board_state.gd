class_name BoardState
extends RefCounted
## Deterministic 8x10 board state, team ownership, piece registry,
## castling rights, and BFS supply-line calculation.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")


class PieceState extends RefCounted:
	var piece_id: String = ""
	var team: int = GameTypes.Team.NONE
	var role: int = GameTypes.PieceRole.PAWN
	var coord: Vector2i = Vector2i.ZERO
	var has_promoted: bool = false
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

	func to_dict() -> Dictionary:
		return {
			"piece_id": piece_id,
			"team": team,
			"role": role,
			"coord": [coord.x, coord.y],
			"has_promoted": has_promoted,
			"ability_cooldown": ability_cooldown,
			"joker_cooldown": joker_cooldown,
			"shield_pierce_active": shield_pierce_active,
			"critical_pressure_active": critical_pressure_active,
		}


var _tiles: Dictionary = {}
var _pieces: Dictionary = {}
var _king_coords: Dictionary = {}
var _castling_used: Dictionary = {}
var current_turn: int = 1


func _init() -> void:
	_reset_internal_state()


func _reset_internal_state() -> void:
	_tiles.clear()
	_pieces.clear()
	_king_coords = {
		GameTypes.Team.ALPHA: GameTypes.ALPHA_KING_START,
		GameTypes.Team.BRAVO: GameTypes.BRAVO_KING_START,
	}
	_castling_used = {
		GameTypes.Team.ALPHA: false,
		GameTypes.Team.BRAVO: false,
	}
	current_turn = 1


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
			Vector2i(2, 2), Vector2i(5, 3),
			Vector2i(2, 6), Vector2i(5, 7),
		]
	else:
		black_chess_targets = [
			Vector2i(1, 1), Vector2i(5, 1),
			Vector2i(2, 2), Vector2i(6, 2),
			Vector2i(1, 3), Vector2i(3, 3), Vector2i(7, 3),
			Vector2i(0, 4), Vector2i(4, 4),
			Vector2i(1, 5), Vector2i(5, 5),
			Vector2i(0, 6), Vector2i(4, 6), Vector2i(6, 6),
			Vector2i(1, 7), Vector2i(5, 7),
			Vector2i(2, 8), Vector2i(6, 8),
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
			elif y >= 1 and y <= 8:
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

	# Place the 3 central special power star tiles.
	for i in range(GameTypes.POWER_STAR_COORDS.size()):
		var star_coord: Vector2i = GameTypes.POWER_STAR_COORDS[i]
		var star_tile: BoardTile = get_tile(star_coord)
		if star_tile != null:
			star_tile.tile_type = GameTypes.TileType.POWER_STAR
			star_tile.power_star_type = GameTypes.POWER_STAR_TYPES[i]

	# Initialize Alpha back row (y = 0) and Bravo back row (y = 9).
	for x in range(GameTypes.BOARD_WIDTH):
		var alpha_tile: BoardTile = get_tile(Vector2i(x, GameTypes.ALPHA_BACK_ROW))
		alpha_tile.owner_team = GameTypes.Team.ALPHA
		alpha_tile.base_hp = GameTypes.DEFAULT_TILE_HP

		var bravo_tile: BoardTile = get_tile(Vector2i(x, GameTypes.BRAVO_BACK_ROW))
		bravo_tile.owner_team = GameTypes.Team.BRAVO
		bravo_tile.base_hp = GameTypes.DEFAULT_TILE_HP

	# Setup 5 HP King base tiles.
	_configure_king_tile(GameTypes.Team.ALPHA, GameTypes.ALPHA_KING_START)
	_configure_king_tile(GameTypes.Team.BRAVO, GameTypes.BRAVO_KING_START)

	# Spawn starting pieces per team on their back row (1..5 pieces per team, symmetric around King at x=4).
	var default_roles: Array[int] = [
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.QUEEN,
	]
	var resolved_alpha: Array[int] = default_roles if alpha_roles.is_empty() else alpha_roles
	var resolved_bravo: Array[int] = default_roles if bravo_roles.is_empty() else bravo_roles
	var spawn_columns: Array[int] = [0, 2, 7, 6, 1]

	var alpha_count: int = mini(resolved_alpha.size(), GameTypes.MAX_TEAM_SIZE)
	var used_alpha_cols: Dictionary = {}
	for i in range(alpha_count):
		var a_pid: String = alpha_piece_ids[i] if alpha_piece_ids.size() == alpha_count else ("alpha_%d" % i)
		var slot_a: int = _extract_slot_index(a_pid, i)
		var col_a: int = spawn_columns[clampi(slot_a, 0, spawn_columns.size() - 1)]
		if used_alpha_cols.has(col_a):
			for fallback_col: int in spawn_columns:
				if not used_alpha_cols.has(fallback_col):
					col_a = fallback_col
					break
		used_alpha_cols[col_a] = true
		add_piece(
			a_pid,
			GameTypes.Team.ALPHA,
			resolved_alpha[i],
			Vector2i(col_a, GameTypes.ALPHA_BACK_ROW)
		)

	var bravo_count: int = mini(resolved_bravo.size(), GameTypes.MAX_TEAM_SIZE)
	var used_bravo_cols: Dictionary = {}
	for i in range(bravo_count):
		var b_pid: String = bravo_piece_ids[i] if bravo_piece_ids.size() == bravo_count else ("bravo_%d" % i)
		var slot_b: int = _extract_slot_index(b_pid, i)
		var col_b: int = spawn_columns[clampi(slot_b, 0, spawn_columns.size() - 1)]
		if used_bravo_cols.has(col_b):
			for fallback_col_b: int in spawn_columns:
				if not used_bravo_cols.has(fallback_col_b):
					col_b = fallback_col_b
					break
		used_bravo_cols[col_b] = true
		add_piece(
			b_pid,
			GameTypes.Team.BRAVO,
			resolved_bravo[i],
			Vector2i(col_b, GameTypes.BRAVO_BACK_ROW)
		)

	recalculate_supply_lines()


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
		if piece.coord == coord:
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
		pieces_data.append(piece.to_dict())

	var alpha_king: Vector2i = get_king_coord(GameTypes.Team.ALPHA)
	var bravo_king: Vector2i = get_king_coord(GameTypes.Team.BRAVO)

	return {
		"current_turn": current_turn,
		"castling_used": _castling_used.duplicate(),
		"king_coords": {
			GameTypes.Team.ALPHA: [alpha_king.x, alpha_king.y],
			GameTypes.Team.BRAVO: [bravo_king.x, bravo_king.y],
		},
		"tiles": tiles_data,
		"pieces": pieces_data,
	}


func apply_dict(data: Dictionary) -> void:
	_reset_internal_state()
	current_turn = int(data.get("current_turn", 1))

	var raw_castling: Dictionary = data.get("castling_used", {})
	for key: Variant in raw_castling.keys():
		var team_id: int = int(key)
		_castling_used[team_id] = bool(raw_castling[key])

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
		piece.has_promoted = bool(p_dict.get("has_promoted", false))
		piece.ability_cooldown = int(p_dict.get("ability_cooldown", 0))
		piece.joker_cooldown = int(p_dict.get("joker_cooldown", 0))
		piece.shield_pierce_active = bool(p_dict.get("shield_pierce_active", false))
		piece.critical_pressure_active = bool(p_dict.get("critical_pressure_active", false))
		_pieces[piece.piece_id] = piece
