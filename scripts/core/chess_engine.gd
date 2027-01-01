class_name ChessEngine
extends RefCounted
## Pure, deterministic 32-piece FIDE chess rules engine for LoreConquest v3.0.
## Handles standard setup, attack detection, check/pin legal move filtering,
## castling (with rights preserved on Rook parry), en passant (incl. horizontal pin),
## promotion (quiet and capture), checkmate, stalemate, insufficient material,
## threefold repetition, 50-move rule, material & positional evaluation, and
## Armageddon auction trigger detection.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")

const KNIGHT_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 2), Vector2i(2, 1), Vector2i(2, -1), Vector2i(1, -2),
	Vector2i(-1, -2), Vector2i(-2, -1), Vector2i(-2, 1), Vector2i(-1, 2),
]

const KING_OFFSETS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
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

const FILE_LETTERS: Array[String] = ["a", "b", "c", "d", "e", "f", "g", "h"]


static func setup_standard_position(board: BoardState) -> void:
	board._reset_internal_state()
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var base_color: int = GameTypes.get_base_color_type(coord)
			var tile := BoardTile.new(coord, base_color)
			tile.category = "center" if GameTypes.is_center_auction_square(coord) else ""
			board._tiles[coord] = tile

	# White (Team.ALPHA) back rank (y = 0)
	board.add_piece("w_r_a", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(0, 0))
	board.add_piece("w_n_b", GameTypes.Team.ALPHA, GameTypes.PieceRole.KNIGHT, Vector2i(1, 0))
	board.add_piece("w_b_c", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(2, 0))
	board.add_piece("w_q", GameTypes.Team.ALPHA, GameTypes.PieceRole.QUEEN, Vector2i(3, 0))
	board.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	board.add_piece("w_b_f", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(5, 0))
	board.add_piece("w_n_g", GameTypes.Team.ALPHA, GameTypes.PieceRole.KNIGHT, Vector2i(6, 0))
	board.add_piece("w_r_h", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(7, 0))
	for x: int in range(8):
		board.add_piece("w_p_%s" % FILE_LETTERS[x], GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(x, 1))

	# Black (Team.BRAVO) back rank (y = 7)
	board.add_piece("b_r_a", GameTypes.Team.BRAVO, GameTypes.PieceRole.ROOK, Vector2i(0, 7))
	board.add_piece("b_n_b", GameTypes.Team.BRAVO, GameTypes.PieceRole.KNIGHT, Vector2i(1, 7))
	board.add_piece("b_b_c", GameTypes.Team.BRAVO, GameTypes.PieceRole.BISHOP, Vector2i(2, 7))
	board.add_piece("b_q", GameTypes.Team.BRAVO, GameTypes.PieceRole.QUEEN, Vector2i(3, 7))
	board.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	board.add_piece("b_b_f", GameTypes.Team.BRAVO, GameTypes.PieceRole.BISHOP, Vector2i(5, 7))
	board.add_piece("b_n_g", GameTypes.Team.BRAVO, GameTypes.PieceRole.KNIGHT, Vector2i(6, 7))
	board.add_piece("b_r_h", GameTypes.Team.BRAVO, GameTypes.PieceRole.ROOK, Vector2i(7, 7))
	for x: int in range(8):
		board.add_piece("b_p_%s" % FILE_LETTERS[x], GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(x, 6))

	board._king_coords[GameTypes.Team.ALPHA] = Vector2i(4, 0)
	board._king_coords[GameTypes.Team.BRAVO] = Vector2i(4, 7)
	board.castling_rights = {"K": true, "Q": true, "k": true, "q": true}
	board.en_passant_target = Vector2i(-1, -1)
	board.en_passant_pawn_id = ""
	board.side_to_move = GameTypes.Team.ALPHA
	board.halfmove_clock = 0
	board.fullmove_number = 1
	board.captured_pieces = {
		GameTypes.Team.ALPHA: [],
		GameTypes.Team.BRAVO: [],
	}
	board.last_move = {}
	board.position_history.clear()
	board.position_history[compute_position_key(board)] = 1


static func find_king_coord(board: BoardState, team: int) -> Vector2i:
	var cached: Variant = board._king_coords.get(team, Vector2i(-1, -1))
	if cached is Vector2i and GameTypes.is_valid_coord(cached):
		var kp: BoardState.PieceState = board.get_piece_at(cached)
		if kp != null and kp.team == team and kp.role == GameTypes.PieceRole.KING and kp.alive:
			return cached
	for p: BoardState.PieceState in board.get_team_pieces(team):
		if p.role == GameTypes.PieceRole.KING and p.alive:
			board._king_coords[team] = p.coord
			return p.coord
	return Vector2i(-1, -1)


static func is_square_attacked(board: BoardState, coord: Vector2i, by_team: int) -> bool:
	if not GameTypes.is_valid_coord(coord):
		return false
	# Pawn attacks: White (ALPHA) attacks y+1, Black (BRAVO) attacks y-1.
	# So a square `coord` is attacked by a White pawn at (x±1, y-1).
	var pawn_source_y: int = coord.y - GameTypes.get_forward_direction(by_team)
	for dx: int in [-1, 1]:
		var pc := Vector2i(coord.x + dx, pawn_source_y)
		if GameTypes.is_valid_coord(pc):
			var p: BoardState.PieceState = board.get_piece_at(pc)
			if p != null and p.alive and p.team == by_team and p.role == GameTypes.PieceRole.PAWN:
				return true

	# Knight attacks
	for off: Vector2i in KNIGHT_OFFSETS:
		var nc: Vector2i = coord + off
		if GameTypes.is_valid_coord(nc):
			var np: BoardState.PieceState = board.get_piece_at(nc)
			if np != null and np.alive and np.team == by_team and np.role == GameTypes.PieceRole.KNIGHT:
				return true

	# King attacks
	for off: Vector2i in KING_OFFSETS:
		var kc: Vector2i = coord + off
		if GameTypes.is_valid_coord(kc):
			var kp: BoardState.PieceState = board.get_piece_at(kc)
			if kp != null and kp.alive and kp.team == by_team and kp.role == GameTypes.PieceRole.KING:
				return true

	# Orthogonal sliders (Rook / Queen)
	for dir: Vector2i in ORTHOGONAL_DIRS:
		for step: int in range(1, 8):
			var tc: Vector2i = coord + dir * step
			if not GameTypes.is_valid_coord(tc):
				break
			var tp: BoardState.PieceState = board.get_piece_at(tc)
			if tp != null and tp.alive:
				if tp.team == by_team and (tp.role == GameTypes.PieceRole.ROOK or tp.role == GameTypes.PieceRole.QUEEN):
					return true
				break

	# Diagonal sliders (Bishop / Queen)
	for dir: Vector2i in DIAGONAL_DIRS:
		for step: int in range(1, 8):
			var tc: Vector2i = coord + dir * step
			if not GameTypes.is_valid_coord(tc):
				break
			var tp: BoardState.PieceState = board.get_piece_at(tc)
			if tp != null and tp.alive:
				if tp.team == by_team and (tp.role == GameTypes.PieceRole.BISHOP or tp.role == GameTypes.PieceRole.QUEEN):
					return true
				break

	return false


static func is_in_check(board: BoardState, team: int) -> bool:
	var king_coord: Vector2i = find_king_coord(board, team)
	if not GameTypes.is_valid_coord(king_coord):
		return false
	return is_square_attacked(board, king_coord, GameTypes.get_enemy_team(team))


static func _make_move_dict(
	piece: BoardState.PieceState,
	to_coord: Vector2i,
	is_capture: bool = false,
	captured_piece_id: String = "",
	captured_role: int = -1,
	is_en_passant: bool = false,
	en_passant_capture_coord: Vector2i = Vector2i(-1, -1),
	is_castling: bool = false,
	castling_side: String = "",
	rook_id: String = "",
	rook_from: Vector2i = Vector2i(-1, -1),
	rook_to: Vector2i = Vector2i(-1, -1),
	is_promotion: bool = false
) -> Dictionary:
	return {
		"from": piece.coord,
		"to": to_coord,
		"piece_id": piece.piece_id,
		"role": piece.role,
		"team": piece.team,
		"is_capture": is_capture,
		"captured_piece_id": captured_piece_id,
		"captured_role": captured_role,
		"is_en_passant": is_en_passant,
		"en_passant_capture_coord": en_passant_capture_coord,
		"is_castling": is_castling,
		"castling_side": castling_side,
		"rook_id": rook_id,
		"rook_from": rook_from,
		"rook_to": rook_to,
		"is_promotion": is_promotion,
		"promotion_role": GameTypes.PieceRole.QUEEN if is_promotion else -1,
	}


static func _get_pseudo_legal_moves_for_piece(board: BoardState, piece: BoardState.PieceState) -> Array[Dictionary]:
	var moves: Array[Dictionary] = []
	if piece == null or not piece.alive:
		return moves
	var enemy: int = GameTypes.get_enemy_team(piece.team)

	match piece.role:
		GameTypes.PieceRole.PAWN:
			var dir: int = GameTypes.get_forward_direction(piece.team)
			var start_rank: int = 1 if piece.team == GameTypes.Team.ALPHA else 6
			var promo_rank: int = 7 if piece.team == GameTypes.Team.ALPHA else 0

			# Forward 1: strictly empty target square ONLY (pawns can NEVER capture straight ahead)
			var fwd1 := Vector2i(piece.coord.x, piece.coord.y + dir)
			if GameTypes.is_valid_coord(fwd1) and board.get_piece_at(fwd1) == null:
				moves.append(_make_move_dict(piece, fwd1, false, "", -1, false, Vector2i(-1, -1), false, "", "", Vector2i(-1, -1), Vector2i(-1, -1), fwd1.y == promo_rank))
				# Forward 2: strictly from starting rank AND BOTH fwd1 and fwd2 empty
				if piece.coord.y == start_rank:
					var fwd2 := Vector2i(piece.coord.x, piece.coord.y + dir * 2)
					if GameTypes.is_valid_coord(fwd2) and board.get_piece_at(fwd2) == null:
						moves.append(_make_move_dict(piece, fwd2, false))

			# Diagonal captures & En Passant ONLY (never empty diagonal)
			for dx: int in [-1, 1]:
				var cap := Vector2i(piece.coord.x + dx, piece.coord.y + dir)
				if not GameTypes.is_valid_coord(cap):
					continue
				var occ: BoardState.PieceState = board.get_piece_at(cap)
				if occ != null and occ.alive and occ.team == enemy:
					if occ.role == GameTypes.PieceRole.KING:
						continue
					moves.append(_make_move_dict(piece, cap, true, occ.piece_id, occ.role, false, Vector2i(-1, -1), false, "", "", Vector2i(-1, -1), Vector2i(-1, -1), cap.y == promo_rank))
				elif occ == null and cap == board.en_passant_target and GameTypes.is_valid_coord(board.en_passant_target):
					var ep_pawn_coord := Vector2i(cap.x, piece.coord.y)
					var ep_pawn: BoardState.PieceState = board.get_piece_at(ep_pawn_coord)
					if ep_pawn != null and ep_pawn.alive and ep_pawn.team == enemy and ep_pawn.role == GameTypes.PieceRole.PAWN:
						moves.append(_make_move_dict(piece, cap, true, ep_pawn.piece_id, GameTypes.PieceRole.PAWN, true, ep_pawn_coord))

		GameTypes.PieceRole.KNIGHT:
			for off: Vector2i in KNIGHT_OFFSETS:
				var target: Vector2i = piece.coord + off
				if not GameTypes.is_valid_coord(target):
					continue
				var occ: BoardState.PieceState = board.get_piece_at(target)
				if occ == null:
					moves.append(_make_move_dict(piece, target))
				elif occ.team == enemy and occ.role != GameTypes.PieceRole.KING:
					moves.append(_make_move_dict(piece, target, true, occ.piece_id, occ.role))

		GameTypes.PieceRole.BISHOP:
			_append_ray_moves(board, piece, DIAGONAL_DIRS, moves)

		GameTypes.PieceRole.ROOK:
			_append_ray_moves(board, piece, ORTHOGONAL_DIRS, moves)

		GameTypes.PieceRole.QUEEN:
			_append_ray_moves(board, piece, ALL_DIRS, moves)

		GameTypes.PieceRole.KING:
			for off: Vector2i in KING_OFFSETS:
				var target: Vector2i = piece.coord + off
				if not GameTypes.is_valid_coord(target):
					continue
				var occ: BoardState.PieceState = board.get_piece_at(target)
				if occ == null:
					moves.append(_make_move_dict(piece, target))
				elif occ.team == enemy and occ.role != GameTypes.PieceRole.KING:
					moves.append(_make_move_dict(piece, target, true, occ.piece_id, occ.role))
			_append_castling_moves(board, piece, moves)

	return moves


static func _append_ray_moves(board: BoardState, piece: BoardState.PieceState, dirs: Array[Vector2i], out_moves: Array[Dictionary]) -> void:
	var enemy: int = GameTypes.get_enemy_team(piece.team)
	for dir: Vector2i in dirs:
		for step: int in range(1, 8):
			var target: Vector2i = piece.coord + dir * step
			if not GameTypes.is_valid_coord(target):
				break
			var occ: BoardState.PieceState = board.get_piece_at(target)
			if occ == null:
				out_moves.append(_make_move_dict(piece, target))
			else:
				if occ.team == enemy and occ.role != GameTypes.PieceRole.KING:
					out_moves.append(_make_move_dict(piece, target, true, occ.piece_id, occ.role))
				break


static func _append_castling_moves(board: BoardState, king: BoardState.PieceState, out_moves: Array[Dictionary]) -> void:
	if king.has_moved:
		return
	var rank_y: int = 0 if king.team == GameTypes.Team.ALPHA else 7
	if king.coord != Vector2i(4, rank_y):
		return
	var enemy: int = GameTypes.get_enemy_team(king.team)
	if is_square_attacked(board, king.coord, enemy):
		return

	var ks_key: String = "K" if king.team == GameTypes.Team.ALPHA else "k"
	var qs_key: String = "Q" if king.team == GameTypes.Team.ALPHA else "q"

	# Short castling (O-O)
	if bool(board.castling_rights.get(ks_key, false)):
		var rook_ks: BoardState.PieceState = board.get_piece_at(Vector2i(7, rank_y))
		if rook_ks != null and rook_ks.alive and rook_ks.team == king.team and rook_ks.role == GameTypes.PieceRole.ROOK and not rook_ks.has_moved:
			if board.get_piece_at(Vector2i(5, rank_y)) == null and board.get_piece_at(Vector2i(6, rank_y)) == null:
				if not is_square_attacked(board, Vector2i(5, rank_y), enemy) and not is_square_attacked(board, Vector2i(6, rank_y), enemy):
					out_moves.append(_make_move_dict(king, Vector2i(6, rank_y), false, "", -1, false, Vector2i(-1, -1), true, "O-O", rook_ks.piece_id, Vector2i(7, rank_y), Vector2i(5, rank_y)))

	# Long castling (O-O-O)
	if bool(board.castling_rights.get(qs_key, false)):
		var rook_qs: BoardState.PieceState = board.get_piece_at(Vector2i(0, rank_y))
		if rook_qs != null and rook_qs.alive and rook_qs.team == king.team and rook_qs.role == GameTypes.PieceRole.ROOK and not rook_qs.has_moved:
			if board.get_piece_at(Vector2i(1, rank_y)) == null and board.get_piece_at(Vector2i(2, rank_y)) == null and board.get_piece_at(Vector2i(3, rank_y)) == null:
				if not is_square_attacked(board, Vector2i(3, rank_y), enemy) and not is_square_attacked(board, Vector2i(2, rank_y), enemy):
					out_moves.append(_make_move_dict(king, Vector2i(2, rank_y), false, "", -1, false, Vector2i(-1, -1), true, "O-O-O", rook_qs.piece_id, Vector2i(0, rank_y), Vector2i(3, rank_y)))


static func is_move_strictly_legal(board: BoardState, move: Dictionary) -> bool:
	if move.is_empty():
		return false
	var piece_id: String = str(move.get("piece_id", ""))
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null or not piece.alive:
		return false
	var from_coord: Vector2i = move.get("from", Vector2i(-1, -1))
	var to_coord: Vector2i = move.get("to", Vector2i(-1, -1))
	if not GameTypes.is_valid_coord(from_coord) or not GameTypes.is_valid_coord(to_coord):
		return false
	if piece.coord != from_coord or from_coord == to_coord:
		return false

	var dx: int = to_coord.x - from_coord.x
	var dy: int = to_coord.y - from_coord.y
	var enemy: int = GameTypes.get_enemy_team(piece.team)
	var is_capture: bool = bool(move.get("is_capture", false))
	var is_en_passant: bool = bool(move.get("is_en_passant", false))
	var is_castling: bool = bool(move.get("is_castling", false))
	var target_occ: BoardState.PieceState = board.get_piece_at(to_coord)

	match piece.role:
		GameTypes.PieceRole.PAWN:
			var dir: int = GameTypes.get_forward_direction(piece.team)
			var start_rank: int = 1 if piece.team == GameTypes.Team.ALPHA else 6
			if dx == 0:
				if is_capture or is_en_passant or target_occ != null:
					return false
				if dy == dir:
					return true
				if dy == dir * 2 and from_coord.y == start_rank:
					var mid := Vector2i(from_coord.x, from_coord.y + dir)
					return board.get_piece_at(mid) == null
				return false
			if absi(dx) == 1 and dy == dir:
				if not is_capture:
					return false
				if is_en_passant:
					if target_occ != null or to_coord != board.en_passant_target:
						return false
					var ep_pawn: BoardState.PieceState = board.get_piece_at(Vector2i(to_coord.x, from_coord.y))
					return ep_pawn != null and ep_pawn.alive and ep_pawn.team == enemy and ep_pawn.role == GameTypes.PieceRole.PAWN
				return target_occ != null and target_occ.alive and target_occ.team == enemy and target_occ.role != GameTypes.PieceRole.KING
			return false

		GameTypes.PieceRole.KNIGHT:
			var adx: int = absi(dx)
			var ady: int = absi(dy)
			if not ((adx == 1 and ady == 2) or (adx == 2 and ady == 1)):
				return false
			if is_capture:
				return target_occ != null and target_occ.alive and target_occ.team == enemy and target_occ.role != GameTypes.PieceRole.KING
			return target_occ == null

		GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN:
			var adx: int = absi(dx)
			var ady: int = absi(dy)
			var is_orth: bool = (dx == 0 or dy == 0)
			var is_diag: bool = (adx == ady)
			if piece.role == GameTypes.PieceRole.ROOK and not is_orth:
				return false
			if piece.role == GameTypes.PieceRole.BISHOP and not is_diag:
				return false
			if piece.role == GameTypes.PieceRole.QUEEN and not (is_orth or is_diag):
				return false
			var step_x: int = clampi(dx, -1, 1)
			var step_y: int = clampi(dy, -1, 1)
			var cur := Vector2i(from_coord.x + step_x, from_coord.y + step_y)
			while cur != to_coord:
				if board.get_piece_at(cur) != null:
					return false
				cur += Vector2i(step_x, step_y)
			if is_capture:
				return target_occ != null and target_occ.alive and target_occ.team == enemy and target_occ.role != GameTypes.PieceRole.KING
			return target_occ == null

		GameTypes.PieceRole.KING:
			if is_castling:
				if piece.has_moved or dy != 0 or absi(dx) != 2:
					return false
				if is_square_attacked(board, from_coord, enemy):
					return false
				var rank_y: int = 0 if piece.team == GameTypes.Team.ALPHA else 7
				if from_coord != Vector2i(4, rank_y):
					return false
				if dx == 2:
					var rk: BoardState.PieceState = board.get_piece_at(Vector2i(7, rank_y))
					if rk == null or not rk.alive or rk.team != piece.team or rk.role != GameTypes.PieceRole.ROOK or rk.has_moved:
						return false
					if board.get_piece_at(Vector2i(5, rank_y)) != null or board.get_piece_at(Vector2i(6, rank_y)) != null:
						return false
					if is_square_attacked(board, Vector2i(5, rank_y), enemy) or is_square_attacked(board, Vector2i(6, rank_y), enemy):
						return false
					return true
				elif dx == -2:
					var rq: BoardState.PieceState = board.get_piece_at(Vector2i(0, rank_y))
					if rq == null or not rq.alive or rq.team != piece.team or rq.role != GameTypes.PieceRole.ROOK or rq.has_moved:
						return false
					if board.get_piece_at(Vector2i(1, rank_y)) != null or board.get_piece_at(Vector2i(2, rank_y)) != null or board.get_piece_at(Vector2i(3, rank_y)) != null:
						return false
					if is_square_attacked(board, Vector2i(3, rank_y), enemy) or is_square_attacked(board, Vector2i(2, rank_y), enemy):
						return false
					return true
				return false
			if maxi(absi(dx), absi(dy)) != 1:
				return false
			if is_capture:
				if target_occ == null or not target_occ.alive or target_occ.team != enemy or target_occ.role == GameTypes.PieceRole.KING:
					return false
			elif target_occ != null:
				return false
			return true

	return false


static func get_legal_moves_for_piece(board: BoardState, piece_id: String) -> Array[Dictionary]:
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null or not piece.alive:
		return []
	var pseudo: Array[Dictionary] = _get_pseudo_legal_moves_for_piece(board, piece)
	var legal: Array[Dictionary] = []
	for mv: Dictionary in pseudo:
		if not is_move_strictly_legal(board, mv):
			continue
		var sim: BoardState = board.clone()
		_apply_move_raw(sim, mv, GameTypes.PieceRole.QUEEN)
		if not is_in_check(sim, piece.team):
			legal.append(mv)
	return legal


static func get_legal_moves(board: BoardState, team: int) -> Array[Dictionary]:
	return get_all_legal_moves(board, team)


static func get_all_legal_moves(board: BoardState, team: int) -> Array[Dictionary]:
	var legal: Array[Dictionary] = []
	for piece: BoardState.PieceState in board.get_team_pieces(team):
		if not piece.alive:
			continue
		var p_moves: Array[Dictionary] = get_legal_moves_for_piece(board, piece.piece_id)
		for mv: Dictionary in p_moves:
			legal.append(mv)
	return legal


static func find_legal_move(board: BoardState, from_coord: Vector2i, to_coord: Vector2i, team: int) -> Dictionary:
	var piece: BoardState.PieceState = board.get_piece_at(from_coord)
	if piece == null or not piece.alive or piece.team != team:
		return {}
	for mv: Dictionary in get_legal_moves_for_piece(board, piece.piece_id):
		if mv["to"] == to_coord and is_move_strictly_legal(board, mv):
			return mv
	return {}


static func _apply_move_raw(board: BoardState, move: Dictionary, promotion_role: int) -> void:
	var piece_id: String = str(move.get("piece_id", ""))
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return
	var from_coord: Vector2i = move["from"]
	var to_coord: Vector2i = move["to"]
	var is_capture: bool = bool(move.get("is_capture", false))
	var is_en_passant: bool = bool(move.get("is_en_passant", false))
	var is_castling: bool = bool(move.get("is_castling", false))
	var is_promotion: bool = bool(move.get("is_promotion", false))

	if not is_capture and board.get_piece_at(to_coord) != null:
		return

	if is_capture:
		var cap_id: String = str(move.get("captured_piece_id", ""))
		var cap_piece: BoardState.PieceState = board.get_piece(cap_id)
		if cap_piece == null:
			var cap_coord: Vector2i = move.get("en_passant_capture_coord", to_coord) if is_en_passant else to_coord
			cap_piece = board.get_piece_at(cap_coord)
		if cap_piece != null:
			cap_piece.alive = false
			cap_piece.coord = Vector2i(-1, -1)
			board._pieces.erase(cap_piece.piece_id)
			# Revoke castling rights ONLY when a rook on its home square is actually captured
			if cap_piece.role == GameTypes.PieceRole.ROOK:
				_revoke_castling_for_rook_coord(board, cap_piece.home_coord)

	piece.coord = to_coord
	piece.has_moved = true
	if piece.role == GameTypes.PieceRole.KING:
		board._king_coords[piece.team] = to_coord
		if piece.team == GameTypes.Team.ALPHA:
			board.castling_rights["K"] = false
			board.castling_rights["Q"] = false
		else:
			board.castling_rights["k"] = false
			board.castling_rights["q"] = false
	elif piece.role == GameTypes.PieceRole.ROOK:
		_revoke_castling_for_rook_coord(board, from_coord)

	if is_castling:
		var rook_id: String = str(move.get("rook_id", ""))
		var rook: BoardState.PieceState = board.get_piece(rook_id)
		if rook != null:
			rook.coord = move["rook_to"]
			rook.has_moved = true

	if is_promotion and promotion_role in GameTypes.PROMOTION_ROLES:
		piece.role = promotion_role
		piece.has_promoted = true


static func _revoke_castling_for_rook_coord(board: BoardState, coord: Vector2i) -> void:
	if coord == Vector2i(7, 0):
		board.castling_rights["K"] = false
	elif coord == Vector2i(0, 0):
		board.castling_rights["Q"] = false
	elif coord == Vector2i(7, 7):
		board.castling_rights["k"] = false
	elif coord == Vector2i(0, 7):
		board.castling_rights["q"] = false


static func apply_move(board: BoardState, move: Dictionary, promotion_role: int = GameTypes.PieceRole.QUEEN) -> Dictionary:
	var piece_id: String = str(move.get("piece_id", ""))
	var piece: BoardState.PieceState = board.get_piece(piece_id)
	if piece == null:
		return {}
	var team: int = piece.team
	var from_coord: Vector2i = move["from"]
	var to_coord: Vector2i = move["to"]
	var is_capture: bool = bool(move.get("is_capture", false))
	var was_pawn: bool = (piece.role == GameTypes.PieceRole.PAWN)
	var captured_role: int = int(move.get("captured_role", -1))
	var captured_piece_id: String = str(move.get("captured_piece_id", ""))

	_apply_move_raw(board, move, promotion_role)

	if is_capture and captured_role >= 0:
		if not board.captured_pieces.has(team):
			board.captured_pieces[team] = []
		(board.captured_pieces[team] as Array).append({
			"role": captured_role,
			"piece_id": captured_piece_id,
			"team": GameTypes.get_enemy_team(team),
		})

	# Update en passant target
	board.en_passant_target = Vector2i(-1, -1)
	board.en_passant_pawn_id = ""
	if was_pawn and absi(to_coord.y - from_coord.y) == 2:
		var ep_y: int = int((from_coord.y + to_coord.y) / 2)
		board.en_passant_target = Vector2i(from_coord.x, ep_y)
		board.en_passant_pawn_id = piece_id

	# Halfmove & fullmove clocks
	if was_pawn or is_capture:
		board.halfmove_clock = 0
		board.position_history.clear()
	else:
		board.halfmove_clock += 1

	if team == GameTypes.Team.BRAVO:
		board.fullmove_number += 1

	board.side_to_move = GameTypes.get_enemy_team(team)
	board.current_turn += 1

	var result: Dictionary = move.duplicate(true)
	result["promotion_role"] = promotion_role if bool(move.get("is_promotion", false)) else -1
	result["parried"] = false
	result["notation"] = format_move_notation(move, promotion_role)
	board.last_move = result

	var key: String = compute_position_key(board)
	board.position_history[key] = int(board.position_history.get(key, 0)) + 1
	return result


static func apply_parry(board: BoardState, move: Dictionary) -> Dictionary:
	# Defender won/blocked the duel: target survives, attacker stays at origin,
	# castling rights remain untouched, turn switches to the defending team.
	# IMPORTANT (v3.0.2): Do NOT bump position_history or halfmove_clock on Parry so
	# repeated duel blocks never trigger a false early threefold-repetition draw!
	var attacker_team: int = int(move.get("team", board.side_to_move))
	board.en_passant_target = Vector2i(-1, -1)
	board.en_passant_pawn_id = ""
	if attacker_team == GameTypes.Team.BRAVO:
		board.fullmove_number += 1
	board.side_to_move = GameTypes.get_enemy_team(attacker_team)
	board.current_turn += 1

	var result: Dictionary = move.duplicate(true)
	result["parried"] = true
	result["notation"] = format_move_notation(move)
	board.last_move = result
	return result


static func apply_counter_strike(board: BoardState, move: Dictionary) -> Dictionary:
	# Opportunist [W] Counter-Strike: if attacker is wrong and defender is right,
	# the attacking piece is removed from the board. KING is strictly immune (FIDE-safe).
	var attacker_id: String = str(move.get("piece_id", ""))
	var attacker: BoardState.PieceState = board.get_piece(attacker_id)
	if attacker == null or attacker.role == GameTypes.PieceRole.KING:
		return apply_parry(board, move)

	var attacker_team: int = int(move.get("team", board.side_to_move))
	var defender_team: int = GameTypes.get_enemy_team(attacker_team)
	var atk_coord: Vector2i = attacker.coord

	# Remove attacking piece from the board
	attacker.alive = false
	attacker.coord = Vector2i(-1, -1)
	var src_tile := board.get_tile(atk_coord)
	if src_tile != null and src_tile.occupant_id == attacker_id:
		src_tile.occupant_id = ""
	if board.captured_pieces.has(defender_team):
		var cap_list: Array = board.captured_pieces[defender_team]
		cap_list.append({
			"piece_id": attacker.piece_id,
			"role": attacker.role,
			"team": attacker.team,
			"counter_struck": true,
		})
		board.captured_pieces[defender_team] = cap_list

	board.en_passant_target = Vector2i(-1, -1)
	board.en_passant_pawn_id = ""
	board.halfmove_clock = 0
	if attacker_team == GameTypes.Team.BRAVO:
		board.fullmove_number += 1
	board.side_to_move = defender_team
	board.current_turn += 1
	board.position_history.clear()
	var cs_key: String = compute_position_key(board)
	board.position_history[cs_key] = 1

	var result: Dictionary = move.duplicate(true)
	result["parried"] = true
	result["counter_struck"] = true
	result["removed_attacker_id"] = attacker_id
	result["notation"] = format_move_notation(move)
	board.last_move = result
	return result


static func does_capture_deliver_checkmate(board: BoardState, move: Dictionary) -> bool:
	if not bool(move.get("is_capture", false)):
		return false
	var attacker_team: int = int(move.get("team", GameTypes.Team.ALPHA))
	var defender_team: int = GameTypes.get_enemy_team(attacker_team)
	if bool(move.get("is_promotion", false)):
		for promo_role: int in [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.KNIGHT]:
			var sim_p: BoardState = board.clone()
			apply_move(sim_p, move, promo_role)
			if is_checkmate(sim_p, defender_team):
				return true
		return false
	var sim: BoardState = board.clone()
	apply_move(sim, move, GameTypes.PieceRole.QUEEN)
	return is_checkmate(sim, defender_team)


static func is_checkmate(board: BoardState, team: int) -> bool:
	if not is_in_check(board, team):
		return false
	return get_all_legal_moves(board, team).is_empty()


static func is_stalemate(board: BoardState, team: int) -> bool:
	if is_in_check(board, team):
		return false
	return get_all_legal_moves(board, team).is_empty()


static func is_insufficient_material(board: BoardState) -> bool:
	var non_king_alpha: Array[BoardState.PieceState] = []
	var non_king_bravo: Array[BoardState.PieceState] = []
	for p: BoardState.PieceState in board.get_all_pieces():
		if not p.alive or p.role == GameTypes.PieceRole.KING:
			continue
		if p.team == GameTypes.Team.ALPHA:
			non_king_alpha.append(p)
		elif p.team == GameTypes.Team.BRAVO:
			non_king_bravo.append(p)

	if non_king_alpha.is_empty() and non_king_bravo.is_empty():
		return true
	if non_king_alpha.size() == 1 and non_king_bravo.is_empty():
		return non_king_alpha[0].role in [GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.KNIGHT]
	if non_king_bravo.size() == 1 and non_king_alpha.is_empty():
		return non_king_bravo[0].role in [GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.KNIGHT]
	if non_king_alpha.size() == 1 and non_king_bravo.size() == 1:
		if non_king_alpha[0].role == GameTypes.PieceRole.BISHOP and non_king_bravo[0].role == GameTypes.PieceRole.BISHOP:
			var a_color: int = (non_king_alpha[0].coord.x + non_king_alpha[0].coord.y) % 2
			var b_color: int = (non_king_bravo[0].coord.x + non_king_bravo[0].coord.y) % 2
			return a_color == b_color
	return false


static func is_threefold_repetition(board: BoardState) -> bool:
	var key: String = compute_position_key(board)
	return int(board.position_history.get(key, 0)) >= 3


static func is_fifty_move_rule(board: BoardState) -> bool:
	return board.halfmove_clock >= 100


static func check_game_end_state(board: BoardState) -> Dictionary:
	var stm: int = board.side_to_move
	if is_checkmate(board, stm):
		return {
			"ended": true,
			"winner": GameTypes.get_enemy_team(stm),
			"reason": "checkmate",
		}
	if is_stalemate(board, stm):
		return {
			"ended": true,
			"winner": GameTypes.Team.NONE,
			"reason": "stalemate",
		}
	if is_insufficient_material(board):
		return {
			"ended": true,
			"winner": GameTypes.Team.NONE,
			"reason": "insufficient_material",
		}
	if is_threefold_repetition(board):
		return {
			"ended": true,
			"winner": GameTypes.Team.NONE,
			"reason": "threefold_repetition",
		}
	if is_fifty_move_rule(board):
		return {
			"ended": true,
			"winner": GameTypes.Team.NONE,
			"reason": "fifty_move_rule",
		}
	return {"ended": false, "winner": GameTypes.Team.NONE, "reason": ""}


static func _has_legal_en_passant(board: BoardState) -> bool:
	if not GameTypes.is_valid_coord(board.en_passant_target):
		return false
	var stm: int = board.side_to_move
	var dir: int = GameTypes.get_forward_direction(stm)
	var pawn_y: int = board.en_passant_target.y - dir
	for dx: int in [-1, 1]:
		var pc := Vector2i(board.en_passant_target.x + dx, pawn_y)
		if not GameTypes.is_valid_coord(pc):
			continue
		var p: BoardState.PieceState = board.get_piece_at(pc)
		if p != null and p.alive and p.team == stm and p.role == GameTypes.PieceRole.PAWN:
			for mv: Dictionary in get_legal_moves_for_piece(board, p.piece_id):
				if bool(mv.get("is_en_passant", false)):
					return true
	return false


static func compute_position_key(board: BoardState) -> String:
	var tokens: PackedStringArray = []
	for y: int in range(7, -1, -1):
		var empty: int = 0
		var row: String = ""
		for x: int in range(8):
			var p: BoardState.PieceState = board.get_piece_at(Vector2i(x, y))
			if p == null or not p.alive:
				empty += 1
			else:
				if empty > 0:
					row += str(empty)
					empty = 0
				var code: String = GameTypes.get_role_short_code(p.role)
				row += code if p.team == GameTypes.Team.ALPHA else code.to_lower()
		if empty > 0:
			row += str(empty)
		tokens.append(row)

	var stm_char: String = "w" if board.side_to_move == GameTypes.Team.ALPHA else "b"
	var cr: String = ""
	for k: String in ["K", "Q", "k", "q"]:
		if bool(board.castling_rights.get(k, false)):
			cr += k
	if cr.is_empty():
		cr = "-"
	var ep: String = GameTypes.coord_to_algebraic(board.en_passant_target) if _has_legal_en_passant(board) else "-"
	return "%s %s %s %s" % ["/".join(tokens), stm_char, cr, ep]


static func get_material_totals(board: BoardState) -> Dictionary:
	var alpha_pts: int = 0
	var bravo_pts: int = 0
	for p: BoardState.PieceState in board.get_all_pieces():
		if not p.alive:
			continue
		var v: int = GameTypes.get_piece_material_points(p.role)
		if p.team == GameTypes.Team.ALPHA:
			alpha_pts += v
		elif p.team == GameTypes.Team.BRAVO:
			bravo_pts += v
	return {
		"alpha": alpha_pts,
		"bravo": bravo_pts,
		"diff": alpha_pts - bravo_pts,
	}


static func evaluate_position_cp(board: BoardState) -> int:
	# Positive = White (ALPHA) advantage, Negative = Black (BRAVO) advantage.
	var score: int = 0
	for p: BoardState.PieceState in board.get_all_pieces():
		if not p.alive:
			continue
		var base_val: int = GameTypes.get_piece_centipawn_value(p.role)
		var pos_bonus: int = 0
		if p.role == GameTypes.PieceRole.PAWN:
			var adv: int = p.coord.y if p.team == GameTypes.Team.ALPHA else (7 - p.coord.y)
			pos_bonus += adv * 8
			if GameTypes.is_center_auction_square(p.coord):
				pos_bonus += 32
		elif p.role == GameTypes.PieceRole.KNIGHT or p.role == GameTypes.PieceRole.BISHOP:
			if GameTypes.is_center_auction_square(p.coord):
				pos_bonus += 28
			var dist_center: int = absi(p.coord.x - 3) + absi(p.coord.y - 3)
			pos_bonus += maxi(0, 16 - dist_center * 3)
			if p.has_moved:
				pos_bonus += 10
		elif p.role == GameTypes.PieceRole.QUEEN:
			if GameTypes.is_center_auction_square(p.coord):
				pos_bonus += 12
		elif p.role == GameTypes.PieceRole.KING:
			# Reward castled/tucked king safety in early/midgame
			if p.team == GameTypes.Team.ALPHA and p.coord in [Vector2i(6, 0), Vector2i(2, 0)]:
				pos_bonus += 28
			elif p.team == GameTypes.Team.BRAVO and p.coord in [Vector2i(6, 7), Vector2i(2, 7)]:
				pos_bonus += 28

		if p.team == GameTypes.Team.ALPHA:
			score += base_val + pos_bonus
		elif p.team == GameTypes.Team.BRAVO:
			score -= base_val + pos_bonus

	# Center 4 control bonus
	for c: Vector2i in GameTypes.CENTER_CONTROL_COORDS:
		if is_square_attacked(board, c, GameTypes.Team.ALPHA):
			score += 10
		if is_square_attacked(board, c, GameTypes.Team.BRAVO):
			score -= 10

	return score


static func should_trigger_auction(move: Dictionary, is_last_breath: bool) -> bool:
	if not bool(move.get("is_capture", false)):
		return false
	if is_last_breath:
		return true
	var captured_role: int = int(move.get("captured_role", -1))
	if captured_role == GameTypes.PieceRole.ROOK or captured_role == GameTypes.PieceRole.QUEEN:
		return true
	var to_coord: Vector2i = move.get("to", Vector2i(-1, -1))
	if GameTypes.is_center_auction_square(to_coord):
		return true
	return false


static func format_move_notation(move: Dictionary, promotion_role: int = -1) -> String:
	if bool(move.get("is_castling", false)):
		return str(move.get("castling_side", "O-O"))
	var role: int = int(move.get("role", GameTypes.PieceRole.PAWN))
	var piece_prefix: String = "" if role == GameTypes.PieceRole.PAWN else GameTypes.get_role_short_code(role)
	var from_sq: String = GameTypes.coord_to_algebraic(move.get("from", Vector2i(-1, -1)))
	var to_sq: String = GameTypes.coord_to_algebraic(move.get("to", Vector2i(-1, -1)))
	var sep: String = "x" if bool(move.get("is_capture", false)) else ""
	if role == GameTypes.PieceRole.PAWN and bool(move.get("is_capture", false)) and from_sq.length() > 0:
		piece_prefix = from_sq[0]
	var promo: String = ""
	if bool(move.get("is_promotion", false)) and promotion_role in GameTypes.PROMOTION_ROLES:
		promo = "=%s" % GameTypes.get_role_short_code(promotion_role)
	return "%s%s%s%s" % [piece_prefix, sep, to_sq, promo]
