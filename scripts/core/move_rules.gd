class_name MoveRules
extends RefCounted
## Stateless deterministic rule evaluator for piece movement, combat damage,
## Rook fortification, Pawn promotion, and once-per-match King-Rook castling.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")

const KNIGHT_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2),
	Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2),
]

const ORTHOGONAL_DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]

const DIAGONAL_DIRS: Array[Vector2i] = [
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

const ALL_DIRS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


static func get_valid_moves(board: BoardState, piece_id: String) -> Array[Vector2i]:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return []

	if not board.castling_rights.is_empty():
		var ChessEngineScript = load("res://scripts/core/chess_engine.gd")
		var legal_dicts: Array[Dictionary] = ChessEngineScript.get_legal_moves_for_piece(board, piece_id)
		var coords: Array[Vector2i] = []
		for mv: Dictionary in legal_dicts:
			coords.append(mv["to"])
		return coords

	match piece.role:
		GameTypes.PieceRole.KNIGHT:
			return _get_knight_moves(board, piece)
		GameTypes.PieceRole.ROOK:
			return _get_ray_moves(board, piece, ORTHOGONAL_DIRS, GameTypes.get_move_range(GameTypes.PieceRole.ROOK))
		GameTypes.PieceRole.BISHOP:
			return _get_ray_moves(board, piece, DIAGONAL_DIRS, GameTypes.get_move_range(GameTypes.PieceRole.BISHOP))
		GameTypes.PieceRole.QUEEN:
			return _get_ray_moves(board, piece, ALL_DIRS, GameTypes.get_move_range(GameTypes.PieceRole.QUEEN))
		GameTypes.PieceRole.PAWN:
			return _get_pawn_moves(board, piece)
	return []


static func _get_knight_moves(board: BoardState, piece: BoardState.PieceState) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)
	for offset in KNIGHT_OFFSETS:
		var target: Vector2i = piece.coord + offset
		if not GameTypes.is_valid_coord(target):
			continue
		var occupying_piece: BoardState.PieceState = board.get_piece_at(target)
		if occupying_piece != null and occupying_piece.team == piece.team:
			continue
		if board.get_guard_pawn_team(target) == piece.team:
			continue
		var target_tile: BoardTile = board.get_tile(target)
		if target_tile != null and target_tile.is_king_base():
			if target_tile.owner_team == piece.team:
				continue
			if target_tile.owner_team == enemy_team and board.is_king_shielded(enemy_team):
				continue
		elif target_tile != null and target_tile.owner_team == enemy_team and target_tile.is_shielded():
			if not piece.shield_pierce_active:
				continue
		moves.append(target)
	return moves


static func _get_ray_moves(
	board: BoardState,
	piece: BoardState.PieceState,
	directions: Array[Vector2i],
	max_range: int
) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)

	for dir in directions:
		for step in range(1, max_range + 1):
			var target: Vector2i = piece.coord + dir * step
			if not GameTypes.is_valid_coord(target):
				break

			var target_tile: BoardTile = board.get_tile(target)
			if target_tile == null:
				break

			# Friendly Guard Pawn or enemy Guard Pawn blocks sliding ray.
			var guard_team: int = board.get_guard_pawn_team(target)
			if guard_team == piece.team:
				break
			if guard_team == enemy_team:
				if not (target_tile.owner_team == enemy_team and target_tile.is_shielded()):
					moves.append(target)
				break

			var occupying_piece: BoardState.PieceState = board.get_piece_at(target)
			if occupying_piece != null:
				if occupying_piece.team == piece.team:
					break
				if not (target_tile.owner_team == enemy_team and target_tile.is_shielded()):
					moves.append(target)
				break

			if target_tile.is_king_base():
				if target_tile.owner_team == piece.team:
					break
				if target_tile.owner_team == enemy_team:
					if not board.is_king_shielded(enemy_team):
						moves.append(target)
					break

			if target_tile.owner_team == enemy_team and target_tile.is_shielded():
				break

			moves.append(target)

	return moves


static func _get_pawn_moves(board: BoardState, piece: BoardState.PieceState) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var forward_y: int = GameTypes.get_forward_direction(piece.team)
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)
	var start_y: int = 1 if piece.team == GameTypes.Team.ALPHA else 6

	# 1 step forward onto unoccupied non-king, non-guard, non-shielded square.
	var forward_coord: Vector2i = piece.coord + Vector2i(0, forward_y)
	var step1_clear: bool = false
	if GameTypes.is_valid_coord(forward_coord):
		var forward_tile: BoardTile = board.get_tile(forward_coord)
		if forward_tile != null and not board.is_square_occupied_by_unit(forward_coord):
			if not (forward_tile.owner_team == enemy_team and forward_tile.is_shielded()):
				moves.append(forward_coord)
				step1_clear = true

	# 2 steps forward from starting rank if both squares are empty.
	if step1_clear and piece.coord.y == start_y:
		var double_coord: Vector2i = piece.coord + Vector2i(0, forward_y * 2)
		if GameTypes.is_valid_coord(double_coord):
			var double_tile: BoardTile = board.get_tile(double_coord)
			if double_tile != null and not board.is_square_occupied_by_unit(double_coord):
				if not (double_tile.owner_team == enemy_team and double_tile.is_shielded()):
					moves.append(double_coord)

	# 1 step forward-diagonal to attack enemy piece, enemy Guard Pawn, or unshielded enemy King.
	for dx in [-1, 1]:
		var diag_coord: Vector2i = piece.coord + Vector2i(dx, forward_y)
		if not GameTypes.is_valid_coord(diag_coord):
			continue
		var diag_tile: BoardTile = board.get_tile(diag_coord)
		if diag_tile == null:
			continue
		var diag_piece: BoardState.PieceState = board.get_piece_at(diag_coord)
		var has_enemy_piece: bool = diag_piece != null and diag_piece.team == enemy_team
		var has_enemy_guard: bool = board.get_guard_pawn_team(diag_coord) == enemy_team
		var is_enemy_king: bool = diag_tile.is_king_base() and diag_tile.owner_team == enemy_team
		if is_enemy_king:
			if not board.is_king_shielded(enemy_team):
				moves.append(diag_coord)
		elif (has_enemy_piece or has_enemy_guard) and not (diag_tile.owner_team == enemy_team and diag_tile.is_shielded()):
			moves.append(diag_coord)

	return moves


static func is_valid_move(board: BoardState, piece_id: String, target_coord: Vector2i) -> bool:
	return target_coord in get_valid_moves(board, piece_id)


static func calculate_attack_damage(
	board: BoardState,
	attacker_id: String,
	target_coord: Vector2i
) -> int:
	var piece: BoardState.PieceState = board.get_piece(attacker_id)
	var target_tile: BoardTile = board.get_tile(target_coord)
	if piece == null or target_tile == null:
		return 0

	var is_king_target: bool = target_tile.is_king_base()
	var is_siege_target: bool = target_tile.is_fortified() and not is_king_target
	var damage: int = GameTypes.get_siege_damage(piece.role) if is_siege_target else GameTypes.get_normal_damage(piece.role)

	if board.has_active_power_star(piece.team, GameTypes.PowerStarType.WAR_BANNER):
		damage += 1

	if board.current_turn > GameTypes.SUDDEN_DEATH_TURN:
		damage += 1

	var defender_team: int = target_tile.owner_team
	if is_king_target and board.has_active_power_star(defender_team, GameTypes.PowerStarType.TACTICAL_SHIELD):
		damage = maxi(1, damage - 1)

	return damage


static func execute_move(
	board: BoardState,
	piece_id: String,
	target_coord: Vector2i,
	auto_promote: bool = true
) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null or not is_valid_move(board, piece_id, target_coord):
		return {
			"success": false,
			"reason": "invalid_move",
		}

	var origin_coord: Vector2i = piece.coord
	var target_tile: BoardTile = board.get_tile(target_coord)
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)
	var is_enemy_king: bool = target_tile != null and target_tile.is_king_base() and target_tile.owner_team == enemy_team

	if is_enemy_king:
		if board.is_king_shielded(enemy_team):
			return {
				"success": false,
				"reason": "king_shielded",
			}
		var king_dmg: int = calculate_attack_damage(board, piece_id, target_coord)
		var king_dmg_res: Dictionary = target_tile.apply_damage(king_dmg)
		# HIT-AND-RETREAT: Attacker ALWAYS remains at its origin square (never lands on King).
		piece.coord = origin_coord
		board.recalculate_supply_lines()
		return {
			"success": true,
			"moved": false,
			"hit_and_retreat": true,
			"origin_coord": origin_coord,
			"target_coord": target_coord,
			"captured_tile": bool(king_dmg_res["captured"]),
			"damage_dealt": int(king_dmg_res["damage_dealt"]),
			"remaining_hp": int(king_dmg_res["remaining_hp"]),
			"final_question_triggered": bool(king_dmg_res["king_at_final_hp"]),
			"king_knockout": target_tile.king_hp <= 0,
			"winner_team": piece.team if target_tile.king_hp <= 0 else GameTypes.Team.NONE,
			"promoted": false,
			"needs_promotion": false,
			"guard_pawn_broken": false,
			"repelled_piece_id": "",
			"repelled_to": Vector2i(-1, -1),
			"shield_pierced": false,
		}

	var pierced_shield: bool = false
	if target_tile != null and target_tile.owner_team == enemy_team and target_tile.is_shielded():
		if piece.role == GameTypes.PieceRole.KNIGHT and piece.shield_pierce_active:
			pierced_shield = true
		else:
			return {
				"success": false,
				"reason": "tile_shielded",
			}

	var captured_tile: bool = false
	var damage_dealt: int = 0
	var final_question_triggered: bool = false
	var guard_pawn_broken: bool = false
	var repelled_piece_id: String = ""
	var repelled_to: Vector2i = Vector2i(-1, -1)

	var had_enemy_guard: bool = board.get_guard_pawn_team(target_coord) == enemy_team
	var occupying_enemy: BoardState.PieceState = board.get_piece_at(target_coord)
	var has_enemy_piece: bool = occupying_enemy != null and occupying_enemy.team == enemy_team

	if target_tile.owner_team == enemy_team or had_enemy_guard or has_enemy_piece:
		var damage: int = calculate_attack_damage(board, piece_id, target_coord)
		var dmg_result: Dictionary = target_tile.apply_damage(damage) if target_tile.owner_team == enemy_team else {"damage_dealt": damage, "captured": true, "remaining_hp": 0, "king_at_final_hp": false}
		damage_dealt = int(dmg_result["damage_dealt"])
		final_question_triggered = bool(dmg_result["king_at_final_hp"])

		if bool(dmg_result["captured"]) or had_enemy_guard or has_enemy_piece:
			if had_enemy_guard:
				board.remove_guard_pawn(target_coord)
				guard_pawn_broken = true
			if has_enemy_piece:
				repelled_to = board.find_safe_retreat_coord(occupying_enemy, target_coord)
				occupying_enemy.coord = repelled_to
				repelled_piece_id = occupying_enemy.piece_id
			if pierced_shield:
				target_tile.shield_turns = 0
			var fort_bonus: int = GameTypes.get_fortification_bonus(piece.role)
			board.set_tile_owner(target_coord, piece.team, fort_bonus)
			piece.coord = target_coord
			captured_tile = true
		else:
			board.recalculate_supply_lines()
			return {
				"success": true,
				"moved": false,
				"captured_tile": false,
				"damage_dealt": damage_dealt,
				"remaining_hp": int(dmg_result["remaining_hp"]),
				"final_question_triggered": final_question_triggered,
				"promoted": false,
				"needs_promotion": false,
				"guard_pawn_broken": false,
				"repelled_piece_id": "",
				"repelled_to": Vector2i(-1, -1),
			}
	else:
		# Neutral or friendly tile: claim/reinforce and move piece.
		if target_tile.owner_team == GameTypes.Team.NONE:
			var fort_bonus: int = GameTypes.get_fortification_bonus(piece.role)
			board.set_tile_owner(target_coord, piece.team, fort_bonus)
			captured_tile = true
		piece.coord = target_coord

	var promoted: bool = false
	var needs_promotion: bool = false
	if auto_promote:
		promoted = check_and_apply_promotion(piece)
	else:
		needs_promotion = can_promote(piece)
	board.recalculate_supply_lines()

	return {
		"success": true,
		"moved": true,
		"hit_and_retreat": false,
		"origin_coord": origin_coord,
		"target_coord": target_coord,
		"captured_tile": captured_tile,
		"damage_dealt": damage_dealt,
		"remaining_hp": target_tile.get_total_hp(),
		"final_question_triggered": final_question_triggered,
		"promoted": promoted,
		"needs_promotion": needs_promotion,
		"guard_pawn_broken": guard_pawn_broken,
		"repelled_piece_id": repelled_piece_id,
		"repelled_to": repelled_to,
		"shield_pierced": pierced_shield and captured_tile,
	}


static func can_promote(piece: BoardState.PieceState) -> bool:
	if piece == null or piece.role != GameTypes.PieceRole.PAWN or piece.has_promoted:
		return false
	return piece.coord.y == GameTypes.get_promotion_row(piece.team)


static func check_and_apply_promotion(piece: BoardState.PieceState) -> bool:
	return apply_promotion_choice(piece, GameTypes.PieceRole.QUEEN)


static func apply_promotion_choice(piece: BoardState.PieceState, chosen_role: int) -> bool:
	if not can_promote(piece):
		return false
	if not (chosen_role in GameTypes.PROMOTION_ROLES):
		return false
	piece.role = chosen_role
	piece.has_promoted = true
	return true


static func can_castle(board: BoardState, team: int, rook_id: String) -> bool:
	if board.has_used_castling(team):
		return false

	var rook: BoardState.PieceState = board.get_piece(rook_id)
	if rook == null or rook.team != team or rook.role != GameTypes.PieceRole.ROOK:
		return false

	var king_coord: Vector2i = board.get_king_coord(team)
	var king_tile: BoardTile = board.get_king_tile(team)
	if king_tile == null or king_tile.king_hp <= 0:
		return false

	# King and Rook must be on the team's back row with at least 2 tiles between/around for a 2-step shift.
	if rook.coord.y != king_coord.y or absi(rook.coord.x - king_coord.x) < 3:
		return false

	var step_dir: int = 1 if rook.coord.x > king_coord.x else -1
	var x: int = king_coord.x + step_dir
	while x != rook.coord.x:
		var between_coord := Vector2i(x, king_coord.y)
		var between_tile: BoardTile = board.get_tile(between_coord)
		if between_tile == null or between_tile.owner_team != team:
			return false
		if board.get_piece_at(between_coord) != null or board.has_guard_pawn(between_coord):
			return false
		x += step_dir

	return true


static func is_square_attacked_by_team(
	board: BoardState,
	target: Vector2i,
	attacking_team: int,
	ignore_coord: Vector2i = Vector2i(-1, -1)
) -> bool:
	if not GameTypes.is_valid_coord(target):
		return false

	# Check enemy player pieces
	for attacker: BoardState.PieceState in board.get_team_pieces(attacking_team):
		match attacker.role:
			GameTypes.PieceRole.KNIGHT:
				for offset: Vector2i in KNIGHT_OFFSETS:
					if attacker.coord + offset == target:
						return true
			GameTypes.PieceRole.ROOK:
				if _ray_attacks_target(board, attacker.coord, target, ORTHOGONAL_DIRS, ignore_coord):
					return true
			GameTypes.PieceRole.BISHOP:
				if _ray_attacks_target(board, attacker.coord, target, DIAGONAL_DIRS, ignore_coord):
					return true
			GameTypes.PieceRole.QUEEN:
				if _ray_attacks_target(board, attacker.coord, target, ALL_DIRS, ignore_coord):
					return true
			GameTypes.PieceRole.PAWN:
				var fwd_y: int = GameTypes.get_forward_direction(attacking_team)
				if attacker.coord + Vector2i(-1, fwd_y) == target or attacker.coord + Vector2i(1, fwd_y) == target:
					return true

	# Check enemy Guard Pawns (attack forward-diagonal)
	var guard_fwd: int = GameTypes.get_forward_direction(attacking_team)
	for g_coord: Vector2i in board.get_team_guard_pawn_coords(attacking_team):
		if g_coord + Vector2i(-1, guard_fwd) == target or g_coord + Vector2i(1, guard_fwd) == target:
			return true

	# Check enemy King (1 step any direction)
	var enemy_king_coord: Vector2i = board.get_king_coord(attacking_team)
	if GameTypes.is_valid_coord(enemy_king_coord):
		if maxi(absi(target.x - enemy_king_coord.x), absi(target.y - enemy_king_coord.y)) == 1:
			return true

	return false


static func _ray_attacks_target(
	board: BoardState,
	from_coord: Vector2i,
	target: Vector2i,
	directions: Array[Vector2i],
	ignore_coord: Vector2i
) -> bool:
	for dir: Vector2i in directions:
		for step: int in range(1, 8):
			var c: Vector2i = from_coord + dir * step
			if not GameTypes.is_valid_coord(c):
				break
			if c == target:
				return true
			if c == ignore_coord:
				continue
			if board.is_square_occupied_by_unit(c):
				break
	return false


static func get_king_escape_moves(board: BoardState, team: int) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	if not board.can_use_king_escape(team):
		return moves
	var king_coord: Vector2i = board.get_king_coord(team)
	if not GameTypes.is_valid_coord(king_coord):
		return moves
	var enemy_team: int = GameTypes.get_enemy_team(team)
	for dir: Vector2i in ALL_DIRS:
		var cand: Vector2i = king_coord + dir
		if not GameTypes.is_valid_coord(cand):
			continue
		if board.is_square_occupied_by_unit(cand):
			continue
		var tile: BoardTile = board.get_tile(cand)
		if tile == null or tile.is_king_base() or tile.is_power_star():
			continue
		if is_square_attacked_by_team(board, cand, enemy_team, king_coord):
			continue
		moves.append(cand)
	return moves


static func execute_king_escape(board: BoardState, team: int, target_coord: Vector2i) -> Dictionary:
	if not (target_coord in get_king_escape_moves(board, team)):
		return {
			"success": false,
			"reason": "king_escape_not_allowed",
		}
	var old_coord: Vector2i = board.get_king_coord(team)
	if not board.set_king_coord(team, target_coord):
		return {
			"success": false,
			"reason": "failed_to_move_king",
		}
	board.set_king_escape_cooldown(team, GameTypes.KING_ESCAPE_COOLDOWN_TURNS)
	board.recalculate_supply_lines()
	return {
		"success": true,
		"team": team,
		"old_coord": old_coord,
		"new_coord": target_coord,
		"cooldown": GameTypes.KING_ESCAPE_COOLDOWN_TURNS,
	}


static func execute_castle(board: BoardState, team: int, rook_id: String) -> Dictionary:
	if not can_castle(board, team, rook_id):
		return {
			"success": false,
			"reason": "castling_not_allowed",
		}

	var rook: BoardState.PieceState = board.get_piece(rook_id)
	var king_coord: Vector2i = board.get_king_coord(team)
	var step_dir: int = 1 if rook.coord.x > king_coord.x else -1

	var new_king_coord := Vector2i(king_coord.x + step_dir * 2, king_coord.y)
	var new_rook_coord := Vector2i(king_coord.x + step_dir, king_coord.y)

	if not board.set_king_coord(team, new_king_coord):
		return {
			"success": false,
			"reason": "failed_to_move_king",
		}

	rook.coord = new_rook_coord

	var new_king_tile: BoardTile = board.get_king_tile(team)
	if new_king_tile != null:
		new_king_tile.fortification_hp += GameTypes.CASTLING_TEMP_FORTIFICATION_BONUS

	var new_rook_tile: BoardTile = board.get_tile(new_rook_coord)
	if new_rook_tile != null:
		new_rook_tile.fortification_hp += GameTypes.ROOK_FORTIFICATION_BONUS

	board.mark_castling_used(team)
	board.recalculate_supply_lines()

	return {
		"success": true,
		"new_king_coord": new_king_coord,
		"new_rook_coord": new_rook_coord,
	}
