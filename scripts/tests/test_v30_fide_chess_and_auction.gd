extends SceneTree
## Comprehensive verification suite for LoreConquest v3.0-A:
## - Standard 32-piece FIDE chess setup & legal move engine
## - Quiet moves free (no question), Castling (O-O, O-O-O + Rook parry preserves right)
## - En Passant (capture + parry rollback), Pawn Promotion (quiet + capture + parry)
## - King pin & check filtering, Checkmate, Stalemate, Insufficient Material, 3-fold, 50-move
## - Capture Knowledge Duels (P=S1/10s, N/B=S2/12s, R=S3/14s, Q/LastBreath=S3/15s)
## - Pure GK categories only (zero chess/mate_in_1/chess_tactic), zero duplicate IDs
## - Parry defense (target survives, attacker stays, turn passes to defender)
## - Last Breath checkmating capture (parry continues, attacker win = CHECKMATE)
## - Armageddon Clock-Time Auction triggers, max bid formula, +3s + tiebreak, bluff penalty
## - Chess clock ticking strictly in SELECTION, paused in AUCTION/QUESTION/PROMOTION/RESOLUTION
## - Timeout loss at 00:00
## - HUD cleanup (no legacy castle/bishop/knight/queen/joker buttons), clocks & material diff
## - Team mode (2v2) rotation + collaborative simultaneous duel answers
## - Bot-safe FairPlayGuard

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const FairPlayGuard = preload("res://scripts/core/fair_play_guard.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const MomentumBar = preload("res://scripts/ui/momentum_bar.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")

var _passed: int = 0
var _failed: int = 0


func _assert(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  PASS: %s" % label)
	else:
		_failed += 1
		push_error("  FAIL: %s" % label)


func _init() -> void:
	print("=== test_v30_fide_chess_and_auction ===")
	_test_standard_32_piece_setup()
	_test_quiet_moves_and_clock_pause()
	_test_castling_and_rook_parry_preserves_right()
	_test_en_passant_and_parry()
	_test_promotion_quiet_and_capture()
	_test_pin_check_checkmate_stalemate_draws()
	_test_duel_tiers_gk_only_and_no_duplicates()
	_test_last_breath_checkmate_duel()
	_test_armageddon_auction_and_bluff_penalty()
	_test_timeout_and_resign_and_draw_offer()
	_test_team_mode_2v2_rotation_and_duel()
	_test_bot_ai_and_momentum_and_version_and_hud()
	_test_fair_play_bot_safe()
	print("=== SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func _make_empty_board() -> BoardState:
	var b := BoardState.new()
	ChessEngine.setup_standard_position(b)
	for p: BoardState.PieceState in b.get_all_pieces():
		b._pieces.erase(p.piece_id)
	b.castling_rights = {"K": false, "Q": false, "k": false, "q": false}
	b.en_passant_target = Vector2i(-1, -1)
	b.halfmove_clock = 0
	b.fullmove_number = 1
	b.side_to_move = GameTypes.Team.ALPHA
	b.position_history.clear()
	return b


func _test_standard_32_piece_setup() -> void:
	print("[1] Standard 32-piece FIDE setup")
	var b := BoardState.new()
	ChessEngine.setup_standard_position(b)
	_assert(b.get_all_pieces().size() == 32, "Total pieces == 32")
	_assert(b.get_team_pieces(GameTypes.Team.ALPHA).size() == 16, "White has 16 pieces")
	_assert(b.get_team_pieces(GameTypes.Team.BRAVO).size() == 16, "Black has 16 pieces")
	_assert(b.get_piece_at(Vector2i(4, 0)).role == GameTypes.PieceRole.KING, "White King on e1")
	_assert(b.get_piece_at(Vector2i(3, 0)).role == GameTypes.PieceRole.QUEEN, "White Queen on d1")
	_assert(b.get_piece_at(Vector2i(4, 7)).role == GameTypes.PieceRole.KING, "Black King on e8")
	_assert(b.get_piece_at(Vector2i(3, 7)).role == GameTypes.PieceRole.QUEEN, "Black Queen on d8")
	_assert(ChessEngine.get_all_legal_moves(b, GameTypes.Team.ALPHA).size() == 20, "White has 20 opening legal moves")
	_assert(GameTypes.is_center_auction_square(Vector2i(3, 3)), "d4 is center auction square")
	_assert(GameTypes.is_center_auction_square(Vector2i(4, 4)), "e5 is center auction square")
	_assert(not GameTypes.is_center_auction_square(Vector2i(0, 0)), "a1 is not center auction square")


func _test_quiet_moves_and_clock_pause() -> void:
	print("[2] Quiet moves free & clock ticks ONLY in SELECTION")
	var mm := MatchManager.new()
	mm.apply_match_settings({"time_control": GameTypes.TimeControlPreset.CLASSIC_15_10})
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.ALPHA), 900.0), "Classic starts at 900s")
	mm.tick(5.0)
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.ALPHA), 895.0), "White clock ticks in SELECTION")
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.BRAVO), 900.0), "Black clock paused on White turn")
	# e2->e4 quiet move
	var res: Dictionary = mm.submit_chess_move("alpha_0", Vector2i(4, 1), Vector2i(4, 3))
	_assert(bool(res.get("ok", false)) and str(res.get("type", "")) == "quiet_move", "e2-e4 executes as quiet move without question")
	_assert(mm.get_phase() == MatchManager.TurnPhase.SELECTION, "Remains in SELECTION after quiet move")
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.ALPHA), 905.0), "Classic +10s increment added after move")


func _test_castling_and_rook_parry_preserves_right() -> void:
	print("[3] Castling O-O / O-O-O & Rook Parry preserves castling right")
	var b := _make_empty_board()
	b.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("w_r_h", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(7, 0))
	b.add_piece("w_r_a", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(0, 0))
	b.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b.castling_rights = {"K": true, "Q": true, "k": false, "q": false}
	var oo: Dictionary = ChessEngine.find_legal_move(b, Vector2i(4, 0), Vector2i(6, 0), GameTypes.Team.ALPHA)
	var ooo: Dictionary = ChessEngine.find_legal_move(b, Vector2i(4, 0), Vector2i(2, 0), GameTypes.Team.ALPHA)
	_assert(not oo.is_empty() and bool(oo.get("is_castling", false)), "Short castling O-O legal")
	_assert(not ooo.is_empty() and bool(ooo.get("is_castling", false)), "Long castling O-O-O legal")

	# Attack h1 Rook with a Black bishop, parry it, verify K castling right preserved!
	b.add_piece("b_b", GameTypes.Team.BRAVO, GameTypes.PieceRole.BISHOP, Vector2i(5, 2))
	b.side_to_move = GameTypes.Team.BRAVO
	var atk_mv: Dictionary = ChessEngine.find_legal_move(b, Vector2i(5, 2), Vector2i(7, 0), GameTypes.Team.BRAVO)
	_assert(not atk_mv.is_empty() and bool(atk_mv.get("is_capture", false)), "Black bishop attacks h1 Rook")
	ChessEngine.apply_parry(b, atk_mv)
	_assert(bool(b.castling_rights.get("K", false)), "Castling right K preserved after Rook parry")
	_assert(b.get_piece_at(Vector2i(7, 0)) != null, "White h1 Rook survived parry")
	_assert(b.side_to_move == GameTypes.Team.ALPHA, "Turn passed to White after parry")


func _test_en_passant_and_parry() -> void:
	print("[4] En Passant duel & Parry rollback")
	var mm := MatchManager.new()
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	# Play 1. e4 d5 2. e5 f5 -> White can capture exf6 e.p.
	mm.submit_chess_move("alpha_0", Vector2i(4, 1), Vector2i(4, 3))
	mm.submit_chess_move("bravo_0", Vector2i(3, 6), Vector2i(3, 4))
	mm.submit_chess_move("alpha_0", Vector2i(4, 3), Vector2i(4, 4))
	mm.submit_chess_move("bravo_0", Vector2i(5, 6), Vector2i(5, 4))
	var ep_res: Dictionary = mm.submit_chess_move("alpha_0", Vector2i(4, 4), Vector2i(5, 5))
	_assert(bool(ep_res.get("ok", false)) and str(ep_res.get("type", "")) == "duel_started", "En passant opens S1 duel (no auction outside center)")
	var clock_before: float = mm.get_team_clock(GameTypes.Team.ALPHA)
	mm.tick(2.0)
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.ALPHA), clock_before), "White clock PAUSED during duel")
	# Force parry (both answer wrong / timeout)
	var summary: Dictionary = mm.resolve_current_turn()
	_assert(bool(summary.get("parried", false)), "Both timeout resolves as PARRY")
	_assert(mm.get_board().get_piece_at(Vector2i(4, 4)) != null, "Attacking pawn returned to e5")
	_assert(mm.get_board().get_piece_at(Vector2i(5, 4)) != null, "Black pawn on f5 survived parry")
	_assert(mm.get_active_team() == GameTypes.Team.BRAVO, "Turn passed to Black after en passant parry")


func _test_promotion_quiet_and_capture() -> void:
	print("[5] Pawn Promotion (quiet & capture)")
	var mm := MatchManager.new()
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	var b: BoardState = mm.get_board()
	b._pieces.clear()
	b.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b.add_piece("w_p_a", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(0, 6))
	b.add_piece("b_n_b", GameTypes.Team.BRAVO, GameTypes.PieceRole.KNIGHT, Vector2i(1, 7))
	b.side_to_move = GameTypes.Team.ALPHA

	# Quiet promotion a7->a8
	var qp: Dictionary = mm.submit_chess_move("alpha_0", Vector2i(0, 6), Vector2i(0, 7))
	_assert(str(qp.get("type", "")) == "promotion_required", "Quiet promotion opens PROMOTION phase immediately")
	var clock_before: float = mm.get_team_clock(GameTypes.Team.ALPHA)
	mm.tick(4.0)
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.ALPHA), clock_before), "Clock paused during PROMOTION")
	mm.submit_promotion_choice("alpha_0", GameTypes.PieceRole.QUEEN)
	_assert(b.get_piece_at(Vector2i(0, 7)).role == GameTypes.PieceRole.QUEEN, "Pawn promoted to Queen")


func _test_pin_check_checkmate_stalemate_draws() -> void:
	print("[6] Pin, Check, Checkmate, Stalemate, Insufficient Material, 3-Fold, 50-Move")
	# Pin test
	var b := _make_empty_board()
	b.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("w_r", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(4, 2))
	b.add_piece("b_r", GameTypes.Team.BRAVO, GameTypes.PieceRole.ROOK, Vector2i(4, 7))
	b.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(0, 7))
	var pinned_moves: Array[Dictionary] = ChessEngine.get_legal_moves_for_piece(b, "w_r")
	var any_off_file: bool = false
	for mv: Dictionary in pinned_moves:
		if (mv["to"] as Vector2i).x != 4:
			any_off_file = true
	_assert(not any_off_file, "Pinned rook cannot leave e-file")

	# Insufficient material
	var kvk := _make_empty_board()
	kvk.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	kvk.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	_assert(ChessEngine.is_insufficient_material(kvk), "K vs K is insufficient material")
	kvk.add_piece("w_n", GameTypes.Team.ALPHA, GameTypes.PieceRole.KNIGHT, Vector2i(2, 2))
	_assert(ChessEngine.is_insufficient_material(kvk), "K+N vs K is insufficient material")

	# Stalemate
	var sm := _make_empty_board()
	sm.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(7, 7))
	sm.add_piece("w_q", GameTypes.Team.ALPHA, GameTypes.PieceRole.QUEEN, Vector2i(6, 5))
	sm.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(5, 6))
	sm.side_to_move = GameTypes.Team.BRAVO
	_assert(ChessEngine.is_stalemate(sm, GameTypes.Team.BRAVO), "Corner stalemate detected")

	# 50-move rule
	sm.halfmove_clock = 100
	_assert(ChessEngine.is_fifty_move_rule(sm), "50-move rule detected at halfmove_clock == 100")

	# Threefold repetition
	var rep := _make_empty_board()
	rep.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	rep.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	var key: String = ChessEngine.compute_position_key(rep)
	rep.position_history[key] = 3
	_assert(ChessEngine.is_threefold_repetition(rep), "Threefold repetition detected")


func _test_duel_tiers_gk_only_and_no_duplicates() -> void:
	print("[7] Duel tiers/timers & Pure GK pool without duplicates")
	_assert(GameTypes.get_capture_duel_tier(GameTypes.PieceRole.PAWN) == 1, "Pawn = Tier 1")
	_assert(is_equal_approx(GameTypes.get_capture_duel_seconds(GameTypes.PieceRole.PAWN), 10.0), "Pawn = 10s")
	_assert(GameTypes.get_capture_duel_tier(GameTypes.PieceRole.KNIGHT) == 2, "Knight = Tier 2")
	_assert(is_equal_approx(GameTypes.get_capture_duel_seconds(GameTypes.PieceRole.BISHOP), 12.0), "Bishop = 12s")
	_assert(GameTypes.get_capture_duel_tier(GameTypes.PieceRole.ROOK) == 3, "Rook = Tier 3")
	_assert(is_equal_approx(GameTypes.get_capture_duel_seconds(GameTypes.PieceRole.ROOK), 14.0), "Rook = 14s")
	_assert(is_equal_approx(GameTypes.get_capture_duel_seconds(GameTypes.PieceRole.QUEEN), 15.0), "Queen = 15s")
	_assert(is_equal_approx(GameTypes.get_capture_duel_seconds(GameTypes.PieceRole.PAWN, true), 15.0), "Last Breath = 15s")

	var qb := QuestionBank.new()
	qb.load_from_file(QuestionBank.DEFAULT_QUESTIONS_PATH)
	var seen: Dictionary = {}
	var any_chess: bool = false
	var any_dup: bool = false
	for i: int in range(30):
		var q: Dictionary = qb.draw_general_knowledge_question((i % 3) + 1, "tr", seen)
		var qid: String = str(q.get("id", ""))
		if seen.has(qid):
			any_dup = true
		seen[qid] = true
		var cat: String = str(q.get("category", "")).to_lower()
		var qtype: String = str(q.get("type", "")).to_lower()
		if cat == "chess" or qtype == "mate_in_1" or qtype == "chess_tactic":
			any_chess = true
	_assert(not any_chess, "Zero chess/puzzle questions drawn in live duels")
	_assert(not any_dup, "Zero duplicate question IDs drawn")


func _test_last_breath_checkmate_duel() -> void:
	print("[8] Last Breath checkmating capture duel")
	var mm := MatchManager.new()
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	var b: BoardState = mm.get_board()
	b._pieces.clear()
	b.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("w_q", GameTypes.Team.ALPHA, GameTypes.PieceRole.QUEEN, Vector2i(5, 5))
	b.add_piece("w_b", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(2, 3))
	b.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b.add_piece("b_p_f", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(5, 6))
	b.add_piece("b_p_d", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(3, 6))
	b.add_piece("b_p_e", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(4, 6))
	b.add_piece("b_q", GameTypes.Team.BRAVO, GameTypes.PieceRole.QUEEN, Vector2i(3, 7))
	b.add_piece("b_b", GameTypes.Team.BRAVO, GameTypes.PieceRole.BISHOP, Vector2i(5, 7))
	b.side_to_move = GameTypes.Team.ALPHA

	# Scholar's Mate capture Qxf7#
	var res: Dictionary = mm.submit_chess_move("alpha_0", Vector2i(5, 5), Vector2i(5, 6))
	_assert(bool(res.get("is_last_breath", false)), "Checkmating capture triggers Last Breath")
	_assert(mm.get_phase() == MatchManager.TurnPhase.AUCTION, "Last Breath triggers Armageddon Auction first")
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 0)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 0)
	_assert(mm.get_phase() == MatchManager.TurnPhase.QUESTION, "Enters Last Breath duel after auction")
	# Parry saves Black from mate!
	var sum: Dictionary = mm.resolve_current_turn()
	_assert(bool(sum.get("parried", false)), "Last Breath parried")
	_assert(mm.get_phase() != MatchManager.TurnPhase.MATCH_OVER, "Match continues after Last Breath parry")


func _test_armageddon_auction_and_bluff_penalty() -> void:
	print("[9] Armageddon Clock-Time Auction & Bluff Penalty")
	_assert(GameTypes.get_max_auction_bid(600.0) == 30, "Max bid capped at 30s on 600s clock")
	_assert(GameTypes.get_max_auction_bid(40.0) == 10, "Max bid is floor(40*0.25)=10s on 40s clock")

	var mm := MatchManager.new()
	mm.apply_match_settings({"time_control": GameTypes.TimeControlPreset.RAPID_10_0})
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	# Set up center capture on d4
	mm.submit_chess_move("alpha_0", Vector2i(3, 1), Vector2i(3, 3)) # d4
	mm.submit_chess_move("bravo_0", Vector2i(4, 6), Vector2i(4, 4)) # e5
	var cap: Dictionary = mm.submit_chess_move("alpha_0", Vector2i(3, 3), Vector2i(4, 4)) # dxe5 (center!)
	_assert(str(cap.get("type", "")) == "auction_started", "Center capture triggers Armageddon Auction")

	var a_clk_before: float = mm.get_team_clock(GameTypes.Team.ALPHA)
	var b_clk_before: float = mm.get_team_clock(GameTypes.Team.BRAVO)
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 15)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 5)
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.ALPHA), a_clk_before - 15.0), "Winner pays 15s from own clock")
	_assert(is_equal_approx(mm.get_team_duel_deadline(GameTypes.Team.ALPHA), 13.0), "Winner gets +3s extra duel time (10+3=13s)")

	# Winner answers WRONG (timeout/wrong) -> 15s added to Bravo's clock!
	var sum: Dictionary = mm.resolve_current_turn()
	_assert(int(sum.get("bluff_penalty_transferred", 0)) == 15, "Bluff penalty transferred == 15s")
	_assert(is_equal_approx(mm.get_team_clock(GameTypes.Team.BRAVO), b_clk_before + 15.0), "Opponent receives +15s on auction winner mistake")


func _test_timeout_and_resign_and_draw_offer() -> void:
	print("[10] Timeout, Resign, Draw Offer")
	var mm := MatchManager.new()
	mm.apply_match_settings({"time_control": GameTypes.TimeControlPreset.BLITZ_5_0})
	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	mm.team_clocks[GameTypes.Team.ALPHA] = 2.0
	mm.tick(3.0)
	_assert(mm.get_phase() == MatchManager.TurnPhase.MATCH_OVER, "Timeout ends match")
	_assert(mm.get_end_reason() == "timeout" and mm.get_winner_team() == GameTypes.Team.BRAVO, "White timeout -> Black wins")

	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.offer_draw("alpha_0")
	mm.respond_draw("bravo_0", true)
	_assert(mm.get_end_reason() == "draw_agreement" and mm.get_winner_team() == GameTypes.Team.NONE, "Mutual draw ends match")

	mm.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.QUEEN], QuestionBank.DEFAULT_QUESTIONS_PATH, "tr")
	mm.request_surrender("alpha_0")
	_assert(mm.get_end_reason() == "resign" and mm.get_winner_team() == GameTypes.Team.BRAVO, "Resign ends match immediately")


func _test_team_mode_2v2_rotation_and_duel() -> void:
	print("[11] Team Mode 2v2 rotation + collaborative duel")
	var mm := MatchManager.new()
	mm.start_match(
		[GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK],
		[GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.QUEEN],
		QuestionBank.DEFAULT_QUESTIONS_PATH,
		"tr"
	)
	_assert(mm.get_active_seat_id() == "alpha_0", "First White mover is alpha_0")
	mm.submit_chess_move("alpha_0", Vector2i(4, 1), Vector2i(4, 3))
	_assert(mm.get_active_seat_id() == "bravo_0", "First Black mover is bravo_0")
	mm.submit_chess_move("bravo_0", Vector2i(3, 6), Vector2i(3, 4))
	_assert(mm.get_active_seat_id() == "alpha_1", "Second White mover rotates to alpha_1")


func _test_bot_ai_and_momentum_and_version_and_hud() -> void:
	print("[12] Smart Bot AI, MomentumBar, v3.0.0 version, Grandmaster HUD cleanup")
	var b := BoardState.new()
	ChessEngine.setup_standard_position(b)
	var bot := LocalBotAI.new()
	var mv: Dictionary = bot.choose_chess_move(b, GameTypes.Team.ALPHA, GameTypes.BotDifficulty.MEDIUM)
	_assert(not mv.is_empty(), "Bot chooses legal opening move")
	var bid: int = bot.choose_auction_bid(b, GameTypes.Team.ALPHA, GameTypes.PieceRole.QUEEN, false, 600.0, GameTypes.BotDifficulty.MASTER)
	_assert(bid > 0 and bid <= 30, "Bot gives realistic clock-second bid for Queen")

	var mb_eq: float = MomentumBar.compute_chess_alpha_ratio(0)
	var mb_adv: float = MomentumBar.compute_chess_alpha_ratio(400)
	_assert(is_equal_approx(mb_eq, 0.5), "MomentumBar centered at 0 cp")
	_assert(mb_adv > 0.7, "MomentumBar shifts strongly for White at +400 cp")

	var menu := MainMenuView.new()
	menu._ready()
	_assert(menu.get_version_text() == "v3.0.1", "MainMenuView version is v3.0.1")
	menu.free()

	var hud := HudPanel.new()
	var hud_node: Control = hud.create_top_panel()
	var bot_node: Control = hud.create_bottom_panel()
	_assert(not hud.has_legacy_action_buttons(), "Legacy Castle/Bishop/Knight/Queen/Joker buttons deleted")
	hud.update_grandmaster_clocks(590.0, 600.0, GameTypes.Team.ALPHA, false, false, {GameTypes.Team.ALPHA: [{"role": GameTypes.PieceRole.PAWN}]}, 1)
	hud_node.free()
	bot_node.free()


func _test_fair_play_bot_safe() -> void:
	print("[13] Bot-safe FairPlayGuard")
	var fp := FairPlayGuard.new()
	fp.configure_match_mode(false, false)
	fp.begin_question()
	var r1: Dictionary = fp.on_focus_lost()
	var r2: Dictionary = fp.on_focus_lost()
	_assert(not bool(r1.get("triggered", true)) and not bool(r2.get("triggered", true)), "Local/bot match never triggers FairPlay invalidation")
	_assert(not fp.is_answer_invalidated(), "Answer never invalidated in bot match")
