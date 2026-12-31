extends SceneTree
## Headless deterministic unit tests for Chess Conquest 3v3 core board & move rules.
## Run: godot --headless --path . --script res://scripts/tests/test_core_board.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")

var _failed_count: int = 0
var _passed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Core Board Tests ===")
	_test_board_dimensions_and_kings()
	_test_knight_jump_and_supply_cut()
	_test_rook_fortification_and_castling()
	_test_queen_double_fortification_damage()
	_test_pawn_promotion_to_queen()
	_test_bishop_diagonal_and_king_final_hp()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_board_dimensions_and_kings() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	_assert_true(board.get_tile_count() == 64, "Board has 8x8 = 64 tiles")
	_assert_true(board.get_power_star_tiles().size() == 2, "Board has 2 central power star tiles")

	var alpha_king: BoardTile = board.get_king_tile(GameTypes.Team.ALPHA)
	var bravo_king: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
	_assert_true(alpha_king != null and alpha_king.king_hp == GameTypes.KING_INITIAL_HP, "Alpha King starts with 4 HP")
	_assert_true(bravo_king != null and bravo_king.king_hp == GameTypes.KING_INITIAL_HP, "Bravo King starts with 4 HP")
	_assert_true(board.get_team_pieces(GameTypes.Team.ALPHA).size() == 3, "Alpha starts with 3 pieces")
	_assert_true(board.get_team_pieces(GameTypes.Team.BRAVO).size() == 3, "Bravo starts with 3 pieces")


func _test_knight_jump_and_supply_cut() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	# Build a Bravo supply chain from King (4,7) -> (4,6) -> (4,5) -> (4,4) (clear flanking Guard Pawns at d7/e7/f7).
	board.remove_guard_pawn(Vector2i(3, 6))
	board.remove_guard_pawn(Vector2i(4, 6))
	board.remove_guard_pawn(Vector2i(5, 6))
	board.set_tile_owner(Vector2i(3, 6), GameTypes.Team.NONE)
	board.set_tile_owner(Vector2i(5, 6), GameTypes.Team.NONE)
	board.set_tile_owner(Vector2i(4, 6), GameTypes.Team.BRAVO)
	board.set_tile_owner(Vector2i(4, 5), GameTypes.Team.BRAVO)
	board.set_tile_owner(Vector2i(4, 4), GameTypes.Team.BRAVO)
	board.recalculate_supply_lines()
	_assert_true(board.is_tile_supplied(Vector2i(4, 4)), "Bravo chain tip (4,4) is initially supplied")

	# Place blocking enemy tile at (2,5) around an Alpha Knight at (3,4) to verify L-jump ignores blockers.
	board.set_tile_owner(Vector2i(2, 5), GameTypes.Team.BRAVO, 1)
	board.set_tile_owner(Vector2i(4, 4), GameTypes.Team.BRAVO)
	var knight := board.add_piece("test_knight", GameTypes.Team.ALPHA, GameTypes.PieceRole.KNIGHT, Vector2i(3, 4))
	board.set_tile_owner(Vector2i(3, 4), GameTypes.Team.ALPHA)
	board.recalculate_supply_lines()

	# Knight jumps from (3,4) -> (4,6) in an L-shape, cutting the Bravo chain at (4,6).
	var valid_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, knight.piece_id)
	_assert_true(Vector2i(4, 6) in valid_moves, "Knight can L-jump over obstacles to (4,6)")

	var move_res: Dictionary = MoveRules.execute_move(board, knight.piece_id, Vector2i(4, 6))
	_assert_true(move_res.get("success", false) and move_res.get("captured_tile", false), "Knight captures (4,6)")
	_assert_true(not board.is_tile_supplied(Vector2i(4, 5)), "Bravo tile (4,5) becomes isolated after supply cut")
	_assert_true(not board.is_tile_supplied(Vector2i(4, 4)), "Bravo tile (4,4) becomes isolated after supply cut")


func _test_rook_fortification_and_castling() -> void:
	var board := BoardState.new()
	board.setup_default_board(
		[GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.ROOK],
		[GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN]
	)

	# Alpha Rook spawns at a1 (0,0). Capture adjacent neutral (0,1) -> stays supplied and gains +1 fortification (total 2 HP).
	var rook := board.get_piece_at(Vector2i(0, 0))
	_assert_true(rook != null and rook.role == GameTypes.PieceRole.ROOK, "Alpha Rook spawns at (0,0)")

	var capture_res: Dictionary = MoveRules.execute_move(board, rook.piece_id, Vector2i(0, 1))
	var captured_tile: BoardTile = board.get_tile(Vector2i(0, 1))
	_assert_true(capture_res.get("success", false), "Rook moves to (0,1)")
	_assert_true(captured_tile.fortification_hp == 1 and captured_tile.get_total_hp() == 2, "Rook adds +1 fortification HP (total 2 HP)")

	# Position Rook at h1 (7,0) with clear kingside path to test once-per-match King-Rook castling.
	rook.coord = Vector2i(7, 0)
	_assert_true(MoveRules.can_castle(board, GameTypes.Team.ALPHA, rook.piece_id), "Alpha can castle when path is clear")

	var castle_res: Dictionary = MoveRules.execute_castle(board, GameTypes.Team.ALPHA, rook.piece_id)
	_assert_true(castle_res.get("success", false), "Alpha castling succeeds")
	_assert_true(board.get_king_coord(GameTypes.Team.ALPHA) == Vector2i(6, 0), "Alpha King shifts 2 squares to (6,0)")
	_assert_true(rook.coord == Vector2i(5, 0), "Alpha Rook jumps to (5,0)")
	_assert_true(board.get_king_tile(GameTypes.Team.ALPHA).fortification_hp >= 1, "King gains temporary fortification on castling")
	_assert_true(not MoveRules.can_castle(board, GameTypes.Team.ALPHA, rook.piece_id), "Second castling attempt is rejected")


func _test_queen_double_fortification_damage() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	# Place fortified Bravo tile at (3,4) with 1 base HP + 1 fort HP = 2 total HP.
	board.set_tile_owner(Vector2i(3, 4), GameTypes.Team.BRAVO, 1)
	board.set_tile_owner(Vector2i(3, 3), GameTypes.Team.ALPHA)
	var queen := board.add_piece("test_queen", GameTypes.Team.ALPHA, GameTypes.PieceRole.QUEEN, Vector2i(3, 3))

	# Compare against a normal piece (Knight) on a separate fortified tile (5,4).
	board.set_tile_owner(Vector2i(5, 4), GameTypes.Team.BRAVO, 1)
	board.set_tile_owner(Vector2i(4, 2), GameTypes.Team.ALPHA)
	var knight := board.add_piece("test_knight_dmg", GameTypes.Team.ALPHA, GameTypes.PieceRole.KNIGHT, Vector2i(4, 2))
	board.recalculate_supply_lines()

	var queen_dmg: int = MoveRules.calculate_attack_damage(board, queen.piece_id, Vector2i(3, 4))
	var knight_dmg: int = MoveRules.calculate_attack_damage(board, knight.piece_id, Vector2i(5, 4))
	_assert_true(queen_dmg == 2, "Queen deals 2x damage to fortified tile")
	_assert_true(knight_dmg == 1, "Knight deals 1 damage to fortified tile")

	var res: Dictionary = MoveRules.execute_move(board, queen.piece_id, Vector2i(3, 4))
	_assert_true(res.get("captured_tile", false) and res.get("damage_dealt", 0) == 2, "Queen destroys 2-HP fortified tile in one hit")


func _test_pawn_promotion_to_queen() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	board.set_tile_owner(Vector2i(1, 6), GameTypes.Team.ALPHA)
	board.set_tile_owner(Vector2i(1, 7), GameTypes.Team.NONE)
	var pawn := board.add_piece("test_pawn", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(1, 6))
	board.recalculate_supply_lines()

	var res: Dictionary = MoveRules.execute_move(board, pawn.piece_id, Vector2i(1, 7))
	_assert_true(res.get("success", false), "Pawn advances to enemy back row (1,7)")
	_assert_true(res.get("promoted", false) and pawn.role == GameTypes.PieceRole.QUEEN, "Pawn promotes to Queen on enemy back row")
	_assert_true(GameTypes.get_siege_damage(pawn.role) == 2, "Promoted Pawn gains Queen 2x siege damage")


func _test_bishop_diagonal_and_king_final_hp() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	board.set_tile_owner(Vector2i(1, 1), GameTypes.Team.ALPHA)
	board.set_tile_owner(Vector2i(2, 2), GameTypes.Team.BRAVO, 1)
	board.add_guard_pawn(Vector2i(2, 2), GameTypes.Team.BRAVO)
	var bishop := board.add_piece("test_bishop", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(1, 1))
	board.recalculate_supply_lines()

	var bishop_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, bishop.piece_id)
	_assert_true(Vector2i(2, 2) in bishop_moves, "Bishop can attack enemy tile diagonally at (2,2)")
	_assert_true(not (Vector2i(3, 3) in bishop_moves), "Bishop ray stops at enemy Guard Pawn (2,2)")
	_assert_true(not (Vector2i(1, 2) in bishop_moves), "Bishop cannot move orthogonally up (real chess rule)")
	_assert_true(not (Vector2i(2, 1) in bishop_moves), "Bishop cannot move orthogonally right (real chess rule)")
	_assert_true(not (Vector2i(0, 1) in bishop_moves), "Bishop cannot move orthogonally left (real chess rule)")
	_assert_true(not (Vector2i(1, 0) in bishop_moves), "Bishop cannot move orthogonally down (real chess rule)")
	_assert_true(not (Vector2i(1, 3) in bishop_moves), "Bishop cannot move 2 tiles orthogonally")
	_assert_true(not (Vector2i(3, 1) in bishop_moves), "Bishop cannot move 2 tiles orthogonally horizontally")

	var bravo_king: BoardTile = board.get_king_tile(GameTypes.Team.BRAVO)
	bravo_king.apply_damage(GameTypes.KING_INITIAL_HP - 1)
	_assert_true(bravo_king.king_hp == 1 and bravo_king.is_final_question_triggered(), "King at 1 HP triggers 3v3 final question state")
