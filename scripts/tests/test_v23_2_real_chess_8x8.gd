extends SceneTree
## LoreConquest v2.3.2 verification suite:
## - Standard 8x8 (64-square) board, e1/e8 Kings (4 HP), 3+3 Guard Pawns (d2-e2-f2 / d7-e7-f7)
## - Symmetric 3-Star Auction squares (d4/e5) & 2-Star center squares (e4/d5)
## - Conflict-free authentic starting positions (1v1..5v5), zero Turn-1 checks on enemy King
## - 100% real chess movement: Rook/Bishop/Queen sliding & blocking, Knight L-jump over guards, Pawn 1/2-step & promotion
## - Guard Pawn breaking, enemy piece repel to safe home square
## - Hit-and-retreat King siege (Tier-3/chess question, returns to origin on win & loss, -1/-2 HP, MAT at 0 HP)
## - 1-turn King Recovery Shield (anti-spam) & 1-square King Escape (2-turn cooldown, local & OnlineMatchBridge)
## - Bot-safe FairPlayGuard (local & bot-only online never penalize; human-vs-human online stays strict)
## - BoardView3D clear_move_highlights() leaves 0 green markers & arena_metrics.json has 64 tiles

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const FairPlayGuard = preload("res://scripts/core/fair_play_guard.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")

var _passed: int = 0
var _failed: int = 0


func _initialize() -> void:
	print("=== LoreConquest v2.3.2 Real Chess 8x8 & King Siege Tests ===")
	_test_8x8_board_and_starting_setup()
	_test_no_turn_1_check_all_rosters()
	_test_real_chess_movement_and_blocking()
	_test_guard_pawn_break_and_enemy_repel()
	_test_king_siege_hit_and_retreat_and_shield()
	_test_king_escape_and_online_bridge()
	_test_bot_safe_fair_play_guard()
	await _test_board_view_3d_highlights_and_metrics()

	print("=== Summary: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] %s" % label)
	else:
		_failed += 1
		printerr("[FAIL] %s" % label)


func _test_8x8_board_and_starting_setup() -> void:
	var board := BoardState.new()
	board.setup_default_board(
		[GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.PAWN],
		[GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.PAWN]
	)

	_assert(GameTypes.BOARD_WIDTH == 8 and GameTypes.BOARD_HEIGHT == 8 and GameTypes.TOTAL_TILES == 64, "GameTypes constants are 8x8 = 64")
	_assert(board.get_tile_count() == 64, "BoardState creates exactly 64 tiles")
	_assert(board.get_king_coord(GameTypes.Team.ALPHA) == Vector2i(4, 0), "Alpha King starts at e1 (4,0)")
	_assert(board.get_king_coord(GameTypes.Team.BRAVO) == Vector2i(4, 7), "Bravo King starts at e8 (4,7)")
	_assert(board.get_king_tile(GameTypes.Team.ALPHA).king_hp == 4, "Alpha King starts with 4 HP")
	_assert(board.get_king_tile(GameTypes.Team.BRAVO).king_hp == 4, "Bravo King starts with 4 HP")

	# Symmetric 3-Star (d4/e5) & 2-Star (e4/d5)
	_assert(Vector2i(3, 3) in GameTypes.POWER_STAR_COORDS and Vector2i(4, 4) in GameTypes.POWER_STAR_COORDS, "d4 and e5 are 3-Star Auction squares")
	_assert(GameTypes.is_center_2_star_coord(Vector2i(4, 3)) and GameTypes.is_center_2_star_coord(Vector2i(3, 4)), "e4 and d5 are 2-Star strategic center squares")
	_assert(GameTypes.get_tile_capture_points(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, Vector2i(4, 3)) == GameTypes.TILE_CAPTURE_POINTS_2_STAR, "e4 awards 2-Star points")

	# Guard Pawns
	_assert(board.get_team_guard_pawn_coords(GameTypes.Team.ALPHA).size() == 3, "Alpha has 3 Guard Pawns")
	_assert(board.get_team_guard_pawn_coords(GameTypes.Team.BRAVO).size() == 3, "Bravo has 3 Guard Pawns")
	for c_a: Vector2i in [Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1)]:
		_assert(board.get_guard_pawn_team(c_a) == GameTypes.Team.ALPHA, "Alpha Guard Pawn present at %s" % str(c_a))
	for c_b: Vector2i in [Vector2i(3, 6), Vector2i(4, 6), Vector2i(5, 6)]:
		_assert(board.get_guard_pawn_team(c_b) == GameTypes.Team.BRAVO, "Bravo Guard Pawn present at %s" % str(c_b))

	# Authentic piece starting squares
	_assert(board.get_piece_at(Vector2i(3, 0)).role == GameTypes.PieceRole.QUEEN, "Alpha Queen at d1 (3,0)")
	_assert(board.get_piece_at(Vector2i(5, 0)).role == GameTypes.PieceRole.BISHOP, "Alpha Bishop at f1 (5,0)")
	_assert(board.get_piece_at(Vector2i(0, 0)).role == GameTypes.PieceRole.ROOK, "Alpha Rook at a1 (0,0)")
	_assert(board.get_piece_at(Vector2i(1, 0)).role == GameTypes.PieceRole.KNIGHT, "Alpha Knight at b1 (1,0)")
	_assert(board.get_piece_at(Vector2i(2, 1)).role == GameTypes.PieceRole.PAWN, "Alpha Pawn at c2 (2,1)")
	_assert(board.get_piece_at(Vector2i(3, 7)).role == GameTypes.PieceRole.QUEEN, "Bravo Queen at d8 (3,7)")
	_assert(board.get_piece_at(Vector2i(5, 7)).role == GameTypes.PieceRole.BISHOP, "Bravo Bishop at f8 (5,7)")
	_assert(board.get_piece_at(Vector2i(7, 7)).role == GameTypes.PieceRole.ROOK, "Bravo Rook at h8 (7,7)")
	_assert(board.get_piece_at(Vector2i(6, 7)).role == GameTypes.PieceRole.KNIGHT, "Bravo Knight at g8 (6,7)")
	_assert(board.get_piece_at(Vector2i(2, 6)).role == GameTypes.PieceRole.PAWN, "Bravo Pawn at c7 (2,6)")


func _test_no_turn_1_check_all_rosters() -> void:
	var roster_sets: Array = [
		[GameTypes.PieceRole.QUEEN],
		[GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK],
		[GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.PAWN],
		[GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK],
	]
	for roles_v: Variant in roster_sets:
		var roles: Array[int] = []
		for r: int in roles_v:
			roles.append(r)
		var board := BoardState.new()
		board.setup_default_board(roles, roles)
		var alpha_king_coord: Vector2i = board.get_king_coord(GameTypes.Team.ALPHA)
		var bravo_king_coord: Vector2i = board.get_king_coord(GameTypes.Team.BRAVO)
		var any_check: bool = false
		for p: BoardState.PieceState in board.get_team_pieces(GameTypes.Team.ALPHA):
			if bravo_king_coord in MoveRules.get_valid_moves(board, p.piece_id):
				any_check = true
		for p2: BoardState.PieceState in board.get_team_pieces(GameTypes.Team.BRAVO):
			if alpha_king_coord in MoveRules.get_valid_moves(board, p2.piece_id):
				any_check = true
		_assert(not any_check, "No Turn-1 direct check on enemy King for roster size %d" % roles.size())


func _test_real_chess_movement_and_blocking() -> void:
	var board := BoardState.new()
	board.setup_default_board([GameTypes.PieceRole.PAWN], [GameTypes.PieceRole.PAWN])
	board.clear_guard_pawns()

	# Rook full slide & Guard Pawn block
	var rook := board.add_piece("r_test", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(0, 0))
	board.add_guard_pawn(Vector2i(0, 4), GameTypes.Team.BRAVO)
	var r_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, rook.piece_id)
	_assert(Vector2i(0, 3) in r_moves, "Rook slides openly to a4 (0,3)")
	_assert(Vector2i(0, 4) in r_moves, "Rook can target blocking enemy Guard Pawn at a5 (0,4)")
	_assert(not (Vector2i(0, 5) in r_moves), "Rook ray is blocked behind Guard Pawn at a5 (0,4)")

	# Bishop pure diagonal (no orthogonal 1-step)
	var bishop := board.add_piece("b_test", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(5, 2))
	var b_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, bishop.piece_id)
	_assert(Vector2i(7, 4) in b_moves and Vector2i(2, 5) in b_moves, "Bishop slides diagonally across board")
	_assert(not (Vector2i(5, 3) in b_moves) and not (Vector2i(6, 2) in b_moves), "Bishop has NO orthogonal 1-step move")

	# Queen slides full orthogonal & diagonal
	var queen := board.add_piece("q_test", GameTypes.Team.ALPHA, GameTypes.PieceRole.QUEEN, Vector2i(3, 3))
	board.add_guard_pawn(Vector2i(3, 6), GameTypes.Team.BRAVO)
	var q_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, queen.piece_id)
	_assert(Vector2i(7, 3) in q_moves, "Queen slides full rank horizontally")
	_assert(Vector2i(3, 6) in q_moves and not (Vector2i(3, 7) in q_moves), "Queen ray stops at Guard Pawn at d7 (3,6)")

	# Knight leaps over Guard Pawns
	var board_n := BoardState.new()
	board_n.setup_default_board([GameTypes.PieceRole.KNIGHT], [GameTypes.PieceRole.ROOK])
	var knight := board_n.get_piece_at(Vector2i(1, 0))
	var n_moves: Array[Vector2i] = MoveRules.get_valid_moves(board_n, knight.piece_id)
	_assert(Vector2i(2, 2) in n_moves and Vector2i(0, 2) in n_moves, "Knight jumps over front rank via L-move")

	# Pawn 1-step, 2-step from start, diagonal capture, and promotion
	var p_alpha := board.get_piece_at(Vector2i(2, 1))
	var p_moves: Array[Vector2i] = MoveRules.get_valid_moves(board, p_alpha.piece_id)
	_assert(Vector2i(2, 2) in p_moves and Vector2i(2, 3) in p_moves, "Pawn can move 1 or 2 squares forward from rank 2")
	board.add_guard_pawn(Vector2i(1, 2), GameTypes.Team.BRAVO)
	p_moves = MoveRules.get_valid_moves(board, p_alpha.piece_id)
	_assert(Vector2i(1, 2) in p_moves, "Pawn captures enemy Guard Pawn diagonally forward")

	p_alpha.coord = Vector2i(1, 6)
	var promo_res: Dictionary = MoveRules.execute_move(board, p_alpha.piece_id, Vector2i(1, 7), true)
	_assert(bool(promo_res.get("promoted", false)) and p_alpha.role == GameTypes.PieceRole.QUEEN, "Pawn promotes permanently to Queen on rank 8")


func _test_guard_pawn_break_and_enemy_repel() -> void:
	var board := BoardState.new()
	board.setup_default_board([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.ROOK])
	# Queen at d1 (3,0) blocked from Bravo King e8 (4,7) initially; line on d-file blocked by Alpha d2 and Bravo d7.
	board.remove_guard_pawn(Vector2i(3, 1))
	var queen := board.get_piece_at(Vector2i(3, 0))
	var q_res: Dictionary = MoveRules.execute_move(board, queen.piece_id, Vector2i(3, 6))
	_assert(bool(q_res.get("guard_pawn_broken", false)), "Queen breaks Bravo Guard Pawn at d7 (3,6)")
	_assert(not board.has_guard_pawn(Vector2i(3, 6)), "Broken Guard Pawn is removed from board")
	_assert(queen.coord == Vector2i(3, 6), "Attacker occupies broken Guard Pawn square")

	# Repel enemy player piece to safe home square
	var bravo_rook := board.get_piece_at(Vector2i(7, 7))
	bravo_rook.coord = Vector2i(3, 3)
	var repel_res: Dictionary = MoveRules.execute_move(board, queen.piece_id, Vector2i(3, 3))
	_assert(str(repel_res.get("repelled_piece_id", "")) == bravo_rook.piece_id, "Capturing enemy piece repels it instead of deleting")
	_assert(bravo_rook.coord == bravo_rook.home_coord, "Repelled enemy piece returns to its safe home square")
	_assert(queen.coord == Vector2i(3, 3), "Attacker takes the vacated square")


func _test_king_siege_hit_and_retreat_and_shield() -> void:
	var mm := MatchManager.new()
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.ROOK], "tr")
	var board := mm.get_board()
	board.clear_guard_pawns()
	var queen := board.get_piece("alpha_0")
	queen.coord = Vector2i(4, 3) # Clear e-file shot to Bravo King at e8 (4,7)
	var bravo_king_coord: Vector2i = board.get_king_coord(GameTypes.Team.BRAVO)
	_assert(bravo_king_coord in MoveRules.get_valid_moves(board, "alpha_0"), "Queen has direct open line to Bravo King")

	# 1) Correct King siege attack -> -1 HP, attacker returns to origin (4,3), 1-turn King Shield activates!
	var sub: Dictionary = mm.submit_move("alpha_0", bravo_king_coord)
	_assert(bool(sub.get("accepted", false)), "King siege move accepted")
	mm.advance_to_question_phase()
	var q_payload: Dictionary = mm.get_assigned_question("alpha_0")
	var q_id: String = str(q_payload.get("id", ""))
	var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var q_tier: int = int(raw_q.get("difficulty", 1))
	var q_cat: String = str(raw_q.get("category", ""))
	_assert(q_tier >= 3 or q_cat == "chess", "King siege draws Tier-3 or Chess Tactic question (tier=%d, cat=%s)" % [q_tier, q_cat])

	var ok_ans: Variant = _extract_correct_answer(raw_q)
	mm.submit_answer("alpha_0", ok_ans, 1500)
	mm.resolve_current_turn()

	_assert(board.get_king_tile(GameTypes.Team.BRAVO).king_hp == 3, "Successful King attack deals -1 HP (4 -> 3)")
	_assert(queen.coord == Vector2i(4, 3), "Hit-and-retreat: Queen stays at origin (4,3) after correct King hit")
	_assert(board.is_king_shielded(GameTypes.Team.BRAVO), "1-turn King Recovery Shield activates after King hit")
	_assert(not (bravo_king_coord in MoveRules.get_valid_moves(board, "alpha_0")), "Shielded King cannot be targeted immediately")

	# Pass Bravo turn -> shield ticks down cleanly
	mm.submit_pass("bravo_0")
	mm.advance_to_question_phase()
	mm.resolve_current_turn()
	_assert(not board.is_king_shielded(GameTypes.Team.BRAVO), "King Recovery Shield expires after 1 opposing turn")

	# 2) Wrong King siege attack -> Queen still returns to origin (4,3)
	mm.submit_move("alpha_0", bravo_king_coord)
	mm.advance_to_question_phase()
	mm.submit_answer("alpha_0", null, 5000)
	mm.resolve_current_turn()
	_assert(queen.coord == Vector2i(4, 3), "Hit-and-retreat: Queen stays at origin (4,3) after missed King hit")
	_assert(board.get_king_tile(GameTypes.Team.BRAVO).king_hp == 3, "Missed King attack deals 0 damage")

	# 3) MAT (0 HP) ends match instantly
	board.set_king_shield_turns(GameTypes.Team.BRAVO, 0)
	board.get_king_tile(GameTypes.Team.BRAVO).king_hp = 1
	var ko_res: Dictionary = MoveRules.execute_move(board, "alpha_0", bravo_king_coord)
	_assert(bool(ko_res.get("king_knockout", false)) and queen.coord == Vector2i(4, 3), "Reducing King to 0 HP triggers MAT while attacker stays on origin")


func _test_king_escape_and_online_bridge() -> void:
	var mm := MatchManager.new()
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.ROOK], "tr")
	var board := mm.get_board()
	board.clear_guard_pawns()
	var esc_moves: Array[Vector2i] = MoveRules.get_king_escape_moves(board, GameTypes.Team.ALPHA)
	_assert(Vector2i(4, 1) in esc_moves, "Alpha King can escape forward 1 square to e2 (4,1)")
	var esc_res: Dictionary = mm.execute_king_escape("alpha_0", Vector2i(4, 1))
	_assert(bool(esc_res.get("accepted", false)), "MatchManager King Escape succeeds")
	_assert(board.get_king_coord(GameTypes.Team.ALPHA) == Vector2i(4, 1), "Alpha King moved to e2 (4,1)")
	_assert(board.get_king_escape_cooldown(GameTypes.Team.ALPHA) == GameTypes.KING_ESCAPE_COOLDOWN_TURNS, "King Escape starts 2-turn cooldown")
	_assert(not board.can_use_king_escape(GameTypes.Team.ALPHA), "King Escape blocked while on cooldown")

	# OnlineMatchBridge server-authoritative King Escape
	var bridge := OnlineMatchBridge.new()
	root.add_child(bridge)
	var roster := {
		"alpha_roles": [GameTypes.PieceRole.QUEEN],
		"bravo_roles": [GameTypes.PieceRole.ROOK],
		"alpha_piece_ids": ["alpha_0"],
		"bravo_piece_ids": ["bravo_0"],
		"human_piece_ids": ["alpha_0"],
		"peer_to_piece": {1: "alpha_0"},
		"piece_to_peer": {"alpha_0": 1},
		"seats": {
			"alpha_0": {"role": GameTypes.PieceRole.QUEEN, "is_bot": false, "name": "Host"},
			"bravo_0": {"role": GameTypes.PieceRole.ROOK, "is_bot": true, "name": "Bot"},
		},
	}
	bridge.host_start_match(roster, "tr")
	bridge.get_host_match_manager().get_board().clear_guard_pawns()
	var srv_esc: Dictionary = bridge.server_handle_king_escape(1, Vector2i(4, 1))
	_assert(bool(srv_esc.get("accepted", false)), "OnlineMatchBridge server_handle_king_escape accepts valid escape")
	_assert(not bridge.has_human_opponent(), "OnlineMatchBridge detects bot-only opponent as non-human")
	bridge.stop_match()
	root.remove_child(bridge)
	bridge.free()


func _test_bot_safe_fair_play_guard() -> void:
	var guard := FairPlayGuard.new()
	guard.reset_match()

	# Local / bot-only match: NEVER penalizes
	guard.configure_match_mode(false, false)
	guard.begin_question()
	var r_local1: Dictionary = guard.on_focus_lost()
	var r_local2: Dictionary = guard.on_focus_lost()
	_assert(not bool(r_local1.get("triggered", false)) and not bool(r_local2.get("triggered", false)), "FairPlayGuard disabled in local bot match")
	_assert(not bool(guard.get_fair_play_flags().get("answer_invalidated", false)), "Bot-match FairPlay flags never invalidate answer")

	# Online bot-only match: NEVER penalizes
	guard.configure_match_mode(true, false)
	guard.begin_question()
	var r_bot_online: Dictionary = guard.on_focus_lost()
	_assert(not bool(r_bot_online.get("triggered", false)), "FairPlayGuard disabled in online bot-only match")

	# Online human-vs-human: STRICT enforcement remains active
	guard.configure_match_mode(true, true)
	guard.begin_question()
	var s1: Dictionary = guard.on_focus_lost()
	var s2: Dictionary = guard.on_focus_lost()
	_assert(bool(s1.get("triggered", false)) and bool(s2.get("answer_invalidated", false)), "FairPlayGuard stays strict in online human-vs-human match")


func _test_board_view_3d_highlights_and_metrics() -> void:
	var metrics_text: String = FileAccess.get_file_as_string("res://assets/3d/arena/arena_metrics.json")
	var metrics: Variant = JSON.parse_string(metrics_text)
	_assert(metrics is Dictionary and int((metrics as Dictionary).get("board_height", 0)) == 8, "arena_metrics.json board_height == 8")
	var tc: Dictionary = (metrics as Dictionary).get("tile_centers", {}) if metrics is Dictionary else {}
	_assert(tc.size() == 64, "arena_metrics.json has exactly 64 tile centers")

	var bv3d := BoardView3D.new()
	root.add_child(bv3d)
	await process_frame
	bv3d.size = Vector2(900, 680)
	var board := BoardState.new()
	board.setup_default_board([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.ROOK])
	bv3d.set_board_state(board, "alpha_0")
	await process_frame
	_assert(bv3d.get_guard_pawn_node_count() == 6, "BoardView3D renders 6 Guard Pawn nodes")
	bv3d.set_valid_moves([Vector2i(2, 1), Vector2i(1, 2)])
	_assert(bv3d.get_active_valid_move_marker_count() == 2, "BoardView3D displays valid move markers in SELECTION")
	bv3d.clear_move_highlights()
	_assert(bv3d.get_active_valid_move_marker_count() == 0, "BoardView3D clear_move_highlights() leaves 0 green markers")
	root.remove_child(bv3d)
	bv3d.free()


func _extract_correct_answer(raw_q: Dictionary) -> Variant:
	var q_type: String = str(raw_q.get("type", "multiple_choice"))
	if q_type == "multiple_choice":
		return int(raw_q.get("correct_index", 0))
	if q_type == "numeric_estimation":
		return float(raw_q.get("correct_value", 0.0))
	return str(raw_q.get("solution_uci", "a1a2"))
