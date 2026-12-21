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

	var supplied: bool = board.is_piece_supplied(piece_id)
	match piece.role:
		GameTypes.PieceRole.KNIGHT:
			return _get_knight_moves(board, piece)
		GameTypes.PieceRole.ROOK:
			var rook_range: int = GameTypes.get_move_range(GameTypes.PieceRole.ROOK) if supplied else 1
			return _get_ray_moves(board, piece, ORTHOGONAL_DIRS, rook_range)
		GameTypes.PieceRole.BISHOP:
			var bishop_range: int = GameTypes.get_move_range(GameTypes.PieceRole.BISHOP) if supplied else 1
			var bishop_moves: Array[Vector2i] = _get_ray_moves(board, piece, DIAGONAL_DIRS, bishop_range)
			var ortho_steps: Array[Vector2i] = _get_ray_moves(board, piece, ORTHOGONAL_DIRS, 1)
			bishop_moves.append_array(ortho_steps)
			return bishop_moves
		GameTypes.PieceRole.QUEEN:
			var queen_range: int = GameTypes.get_move_range(GameTypes.PieceRole.QUEEN) if supplied else 1
			return _get_ray_moves(board, piece, ALL_DIRS, queen_range)
		GameTypes.PieceRole.PAWN:
			return _get_pawn_moves(board, piece)
	return []


static func _get_knight_moves(board: BoardState, piece: BoardState.PieceState) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	for offset in KNIGHT_OFFSETS:
		var target: Vector2i = piece.coord + offset
		if not GameTypes.is_valid_coord(target):
			continue
		var occupying_piece: BoardState.PieceState = board.get_piece_at(target)
		if occupying_piece != null and occupying_piece.team == piece.team:
			continue
		var target_tile: BoardTile = board.get_tile(target)
		if target_tile != null and target_tile.is_king_base() and target_tile.owner_team == piece.team:
			continue
		if target_tile != null and target_tile.owner_team == GameTypes.get_enemy_team(piece.team) and target_tile.is_shielded():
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

			var occupying_piece: BoardState.PieceState = board.get_piece_at(target)
			var target_tile: BoardTile = board.get_tile(target)
			if target_tile == null:
				break

			if occupying_piece != null:
				if occupying_piece.team == piece.team:
					break
				if target_tile.owner_team == enemy_team and target_tile.is_shielded():
					break
				# Enemy piece blocks further ray movement, but its tile can be attacked.
				moves.append(target)
				break

			if target_tile.is_king_base() and target_tile.owner_team == piece.team:
				# Friendly King base cannot be stepped on and blocks ray.
				break

			if target_tile.owner_team == enemy_team and target_tile.is_shielded():
				break

			moves.append(target)

			if target_tile.owner_team == enemy_team or target_tile.is_fortified():
				# Enemy territory or fortified tile stops sliding further.
				break

	return moves


static func _get_pawn_moves(board: BoardState, piece: BoardState.PieceState) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	var forward_y: int = GameTypes.get_forward_direction(piece.team)
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)

	# 1 step forward onto neutral/friendly unoccupied non-enemy-king tile.
	var forward_coord: Vector2i = piece.coord + Vector2i(0, forward_y)
	if GameTypes.is_valid_coord(forward_coord):
		var forward_piece: BoardState.PieceState = board.get_piece_at(forward_coord)
		var forward_tile: BoardTile = board.get_tile(forward_coord)
		if forward_piece == null and forward_tile != null:
			if forward_tile.owner_team != enemy_team:
				if not (forward_tile.is_king_base() and forward_tile.owner_team == piece.team):
					moves.append(forward_coord)

	# 1 step forward-diagonal to attack enemy tile or enemy piece.
	for dx in [-1, 1]:
		var diag_coord: Vector2i = piece.coord + Vector2i(dx, forward_y)
		if not GameTypes.is_valid_coord(diag_coord):
			continue
		var diag_piece: BoardState.PieceState = board.get_piece_at(diag_coord)
		var diag_tile: BoardTile = board.get_tile(diag_coord)
		if diag_tile == null:
			continue
		var has_enemy_piece: bool = diag_piece != null and diag_piece.team == enemy_team
		var is_enemy_tile: bool = diag_tile.owner_team == enemy_team
		if (has_enemy_piece or is_enemy_tile) and not (is_enemy_tile and diag_tile.is_shielded()):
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

	var is_siege_target: bool = target_tile.is_fortified() or target_tile.is_king_base()
	var damage: int = GameTypes.get_siege_damage(piece.role) if is_siege_target else GameTypes.get_normal_damage(piece.role)

	if board.has_active_power_star(piece.team, GameTypes.PowerStarType.WAR_BANNER):
		damage += 1

	if board.current_turn > GameTypes.SUDDEN_DEATH_TURN:
		damage += 1

	var defender_team: int = target_tile.owner_team
	if target_tile.is_king_base() and board.has_active_power_star(defender_team, GameTypes.PowerStarType.TACTICAL_SHIELD):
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

	var target_tile: BoardTile = board.get_tile(target_coord)
	var enemy_team: int = GameTypes.get_enemy_team(piece.team)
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

	if target_tile.owner_team == enemy_team:
		var damage: int = calculate_attack_damage(board, piece_id, target_coord)
		var dmg_result: Dictionary = target_tile.apply_damage(damage)
		damage_dealt = dmg_result["damage_dealt"]
		final_question_triggered = dmg_result["king_at_final_hp"]

		if dmg_result["captured"]:
			captured_tile = true
			if not target_tile.is_king_base():
				if pierced_shield:
					target_tile.shield_turns = 0
				var fort_bonus: int = GameTypes.get_fortification_bonus(piece.role)
				board.set_tile_owner(target_coord, piece.team, fort_bonus)
				piece.coord = target_coord
		else:
			# Tile survived the hit (e.g., fortified tile or King base); attacker stays on its square.
			board.recalculate_supply_lines()
			return {
				"success": true,
				"moved": false,
				"captured_tile": false,
				"damage_dealt": damage_dealt,
				"remaining_hp": dmg_result["remaining_hp"],
				"final_question_triggered": final_question_triggered,
				"promoted": false,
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
		"captured_tile": captured_tile,
		"damage_dealt": damage_dealt,
		"remaining_hp": target_tile.get_total_hp(),
		"final_question_triggered": final_question_triggered,
		"promoted": promoted,
		"needs_promotion": needs_promotion,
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
		if board.get_piece_at(between_coord) != null:
			return false
		x += step_dir

	return true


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
