extends SceneTree
## Headless unit & integration tests for Phase 9-A:
## - 3-Star Tile secret auction (validation, insufficient points lock, deduction, tie-goes-to-attacker, 0 vs 0)
## - 1-Turn Shield on captured 3-Star tile (blocks enemy targeting, decays after next turn)
## - Pawn Promotion choice (Queen/Rook/Bishop/Knight, new moves, timeout auto-Queen, bot smart promotion)
## - Online Server + 2 Clients sync & F5 reconnect restoration of shield/promotion/auction
## - TR/EN/RU localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase9_mechanics.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const PromotionPanel = preload("res://scripts/ui/promotion_panel.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 9-A Mechanics Tests ===")
	_test_auction_bidding_and_tie_rules()
	_test_zero_score_auction_autoskip_and_bot_flexible_bid()
	_test_power_star_shield_protection_and_decay()
	_test_pawn_promotion_choices_timeout_and_bot()
	_test_online_sync_reconnect_and_match_over_dismissal()
	_test_question_modal_auction_summary_and_reconnect()
	_test_phase_overlay_cleanup_on_question_and_resolution()
	_test_localization_keys_tr_en_ru()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)
	return true


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_auction_bidding_and_tie_rules() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	mm.team_scores[GameTypes.Team.ALPHA] = 15
	mm.team_scores[GameTypes.Team.BRAVO] = 25

	# Place Alpha Knight within L-jump of 3-star tile d4 (3, 3)
	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(2, 1)
	mm.submit_move("alpha_0", Vector2i(3, 3))
	mm.advance_to_question_phase()

	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.AUCTION,
		"Targeting a 3-Star Power Tile triggers AUCTION phase before QUESTION"
	)

	# UI slider & fine-adjust clamp check (0..AUCTION_MAX_BID=10 when score=15)
	var auc_ui := AuctionPanel.new()
	root.add_child(auc_ui)
	auc_ui.open_panel("c5", 15, false)
	auc_ui.adjust_bid(5)
	var after_plus5: int = auc_ui.get_selected_bid()
	auc_ui.adjust_bid(-1)
	var after_minus1: int = auc_ui.get_selected_bid()
	auc_ui.adjust_bid(-5)
	var after_minus5_clamp: int = auc_ui.get_selected_bid()
	auc_ui.set_bid_value(99)
	var after_max_clamp: int = auc_ui.get_selected_bid()
	_assert_true(
		auc_ui.get_slider_max() == GameTypes.AUCTION_MAX_BID
		and after_plus5 == 5
		and after_minus1 == 4
		and after_minus5_clamp == 0
		and after_max_clamp == GameTypes.AUCTION_MAX_BID
		and not auc_ui.is_adjust_button_enabled(5)
		and not auc_ui.get_rule_note_text().is_empty()
		and auc_ui.is_submit_enabled()
		and auc_ui.is_pass_enabled(),
		"AuctionPanel slider (0..10 cap), rule note, and -5/-1/+1/+5 buttons clamp cleanly"
	)
	root.remove_child(auc_ui)
	auc_ui.free()

	# Reject negative bid, bid > AUCTION_MAX_BID, and bid > team score
	var neg_bid: Dictionary = mm.submit_auction_bid(GameTypes.Team.ALPHA, -1)
	var over_cap_bid: Dictionary = mm.submit_auction_bid(GameTypes.Team.ALPHA, 11)
	mm.team_scores[GameTypes.Team.ALPHA] = 5
	var low_score_bid: Dictionary = mm.submit_auction_bid(GameTypes.Team.ALPHA, 7)
	mm.team_scores[GameTypes.Team.ALPHA] = 15
	_assert_true(
		not bool(neg_bid.get("accepted", true))
		and str(neg_bid.get("reason", "")) == "invalid_bid"
		and not bool(over_cap_bid.get("accepted", true))
		and str(over_cap_bid.get("reason", "")) == "bid_exceeds_max"
		and not bool(low_score_bid.get("accepted", true))
		and str(low_score_bid.get("reason", "")) == "insufficient_points",
		"Server rejects negative bids, bids > 10 cap, and bids exceeding team's available score"
	)

	# Custom tie bid (3 vs 3) goes to attacking team as pending stake (no immediate transfer)
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 3)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 3)
	var res: Dictionary = mm.resolve_auction()
	_assert_true(
		int(res.get("winner_team", GameTypes.Team.NONE)) == GameTypes.Team.ALPHA
		and int(res.get("winning_bid", 0)) == 3
		and int(res.get("pending_stake", 0)) == 3
		and int(res.get("transferred_to_team", GameTypes.Team.ALPHA)) == GameTypes.Team.NONE
		and mm.get_team_score(GameTypes.Team.ALPHA) == 15
		and mm.get_team_score(GameTypes.Team.BRAVO) == 25
		and mm.get_phase() == TurnResolver.TurnPhase.QUESTION,
		"Custom integer tie bid (3 vs 3) grants priority to attacking team with pending stake 3 and no immediate transfer"
	)

	# Alpha wins question (both answer correctly, Alpha wins via auction priority) -> 0 transfer, Alpha keeps stake
	var q_id_win: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans_win: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id_win))
	mm.submit_answer("alpha_0", ans_win, 900)
	mm.submit_answer("bravo_0", ans_win, 200)
	var turn_win_sum: Dictionary = mm.resolve_current_turn()
	_assert_true(
		int(turn_win_sum.get("bid_seized", -1)) == 0
		and mm.get_team_score(GameTypes.Team.ALPHA) == 30
		and mm.get_team_score(GameTypes.Team.BRAVO) == 25,
		"v1.0.5: Auction winner winning the question keeps its bid (0 transfer, +15 3-star capture reward)"
	)

	# Non-tie winner (Bravo bids 8 vs Alpha bids 4) -> Bravo loses question -> Alpha seizes 8 pts from Bravo
	mm.get_board().current_turn = 2
	var b0_non_tie: BoardState.PieceState = mm.get_board().get_piece("bravo_0")
	b0_non_tie.coord = Vector2i(5, 6)
	mm.submit_move("bravo_0", Vector2i(4, 4))
	mm.advance_to_question_phase()
	var alpha_before_nt: int = mm.get_team_score(GameTypes.Team.ALPHA)
	var bravo_before_nt: int = mm.get_team_score(GameTypes.Team.BRAVO)
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 4)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 8)
	var res_nt: Dictionary = mm.resolve_auction()
	var pending_ok: bool = (
		int(res_nt.get("winner_team", GameTypes.Team.NONE)) == GameTypes.Team.BRAVO
		and int(res_nt.get("winning_bid", 0)) == 8
		and mm.get_team_score(GameTypes.Team.BRAVO) == bravo_before_nt
		and mm.get_team_score(GameTypes.Team.ALPHA) == alpha_before_nt
	)
	# Bravo fails to answer -> loses round -> Alpha seizes 8 pts
	var turn_lose_sum: Dictionary = mm.resolve_current_turn()
	_assert_true(
		pending_ok
		and int(turn_lose_sum.get("bid_seized", 0)) == 8
		and int(turn_lose_sum.get("bid_seized_by_team", GameTypes.Team.NONE)) == GameTypes.Team.ALPHA
		and mm.get_team_score(GameTypes.Team.BRAVO) == bravo_before_nt - 8
		and mm.get_team_score(GameTypes.Team.ALPHA) == alpha_before_nt + 8,
		"v1.0.5: Auction winner losing the question transfers winning_bid (8 pts) to opponent"
	)

	# Surrender during pending auction stake clears stake without transferring points
	var mm_surr := MatchManager.new()
	mm_surr.get_question_bank().configure_history_persistence("", false)
	mm_surr.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "tr")
	mm_surr.set_human_pieces(["alpha_0", "bravo_0"])
	mm_surr.team_scores[GameTypes.Team.ALPHA] = 20
	mm_surr.team_scores[GameTypes.Team.BRAVO] = 20
	mm_surr.get_board().get_piece("alpha_0").coord = Vector2i(2, 1)
	mm_surr.submit_move("alpha_0", Vector2i(3, 3))
	mm_surr.advance_to_question_phase()
	mm_surr.submit_auction_bid(GameTypes.Team.ALPHA, 7)
	mm_surr.submit_auction_bid(GameTypes.Team.BRAVO, 2)
	mm_surr.resolve_auction()
	mm_surr._execute_surrender(GameTypes.Team.ALPHA)
	_assert_true(
		mm_surr.get_team_score(GameTypes.Team.ALPHA) == 20
		and mm_surr.get_team_score(GameTypes.Team.BRAVO) == 20
		and mm_surr.get_last_auction_summary().is_empty(),
		"v1.0.5: Surrender clears pending auction stake without transferring points"
	)

	# 0 vs 0 passes -> Team.NONE (standard question)
	mm.get_board().current_turn = 2
	var b0: BoardState.PieceState = mm.get_board().get_piece("bravo_0")
	b0.coord = Vector2i(5, 6)
	mm.submit_move("bravo_0", Vector2i(4, 4))
	mm.advance_to_question_phase()
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 0)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 0)
	var res_zero: Dictionary = mm.resolve_auction()
	_assert_true(
		int(res_zero.get("winner_team", GameTypes.Team.ALPHA)) == GameTypes.Team.NONE
		and int(res_zero.get("winning_bid", 1)) == 0
		and mm.get_phase() == TurnResolver.TurnPhase.QUESTION,
		"Both teams bidding 0 (Pass) yields Team.NONE and proceeds to standard QUESTION"
	)


func _test_zero_score_auction_autoskip_and_bot_flexible_bid() -> void:
	# 1) 0-0 team scores skip AUCTION directly to QUESTION
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "en")
	mm.set_human_pieces(["alpha_0", "bravo_0"])
	mm.team_scores[GameTypes.Team.ALPHA] = 0
	mm.team_scores[GameTypes.Team.BRAVO] = 0

	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(2, 1)
	mm.submit_move("alpha_0", Vector2i(3, 3))
	mm.advance_to_question_phase()
	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.QUESTION,
		"Targeting a 3-Star tile when both teams have 0 pts skips AUCTION directly to QUESTION"
	)

	# 2) LocalBotAI produces flexible non-10-multiple bids when score = 5
	var bot := LocalBotAI.new()
	mm.team_scores[GameTypes.Team.BRAVO] = 5
	var saw_non_zero_under_5: bool = false
	var all_in_range: bool = true
	for _i: int in range(30):
		var b: int = bot._pick_smart_auction_bid(mm, GameTypes.Team.BRAVO)
		if b < 0 or b > 5:
			all_in_range = false
		if b >= 1 and b <= 5:
			saw_non_zero_under_5 = true
	_assert_true(
		all_in_range and saw_non_zero_under_5,
		"LocalBotAI places flexible integer bids in 0..5 when team score is 5"
	)

	mm.team_scores[GameTypes.Team.BRAVO] = 40
	var all_capped_10: bool = true
	for _j: int in range(30):
		var b_cap: int = bot._pick_smart_auction_bid(mm, GameTypes.Team.BRAVO)
		if b_cap < 0 or b_cap > GameTypes.AUCTION_MAX_BID:
			all_capped_10 = false
	_assert_true(
		all_capped_10,
		"LocalBotAI caps auction bids at AUCTION_MAX_BID (10) even when team score is 40"
	)


func _test_power_star_shield_protection_and_decay() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], "en")
	mm.set_human_pieces(["alpha_0", "bravo_0"])

	# In _test_power_star_shield_protection_and_decay, give Alpha/Bravo >0 pts so auction still runs when tested
	mm.team_scores[GameTypes.Team.ALPHA] = 10
	mm.team_scores[GameTypes.Team.BRAVO] = 10
	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(2, 1)
	mm.submit_move("alpha_0", Vector2i(3, 3))
	mm.advance_to_question_phase()
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 0)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 0)
	mm.resolve_auction()

	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var ans: Variant = MatchManager.MatchStats._extract_correct_answer(raw_q)
	mm.submit_answer("alpha_0", ans, 500)
	mm.resolve_current_turn()

	var star_tile: BoardTile = mm.get_board().get_tile(Vector2i(3, 3))
	_assert_true(
		star_tile.owner_team == GameTypes.Team.ALPHA and star_tile.shield_turns == 1 and star_tile.is_shielded(),
		"Capturing a 3-Star Power Tile grants a 1-turn shield (shield_turns == 1)"
	)

	# Bravo Knight adjacent to (3, 3) cannot target shielded tile
	var b0: BoardState.PieceState = mm.get_board().get_piece("bravo_0")
	b0.coord = Vector2i(4, 5)
	var bravo_moves: Array[Vector2i] = MoveRules.get_valid_moves(mm.get_board(), "bravo_0")
	_assert_true(
		not (Vector2i(3, 3) in bravo_moves),
		"Enemy piece cannot target a shielded 3-Star Power Tile"
	)

	# Next turn resolves -> shield decays to 0 and becomes targetable again
	mm.submit_pass("bravo_0")
	mm.advance_to_question_phase()
	mm.resolve_current_turn()
	_assert_true(
		star_tile.shield_turns == 0 and not star_tile.is_shielded()
		and (Vector2i(3, 3) in MoveRules.get_valid_moves(mm.get_board(), "bravo_0")),
		"1-Turn Shield expires cleanly after next turn and tile becomes targetable again"
	)


func _test_pawn_promotion_choices_timeout_and_bot() -> void:
	# 1) Human Pawn reaches enemy back row -> PROMOTION phase -> Knight promotion updates moves
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.PAWN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "tr")
	mm.set_human_pieces(["alpha_0"])

	var pawn: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	pawn.coord = Vector2i(1, 6)
	mm.get_board().set_tile_owner(Vector2i(1, 7), GameTypes.Team.NONE, 0)
	mm.submit_move("alpha_0", Vector2i(1, 7))
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
	mm.submit_answer("alpha_0", ans, 400)
	var sum: Dictionary = mm.resolve_current_turn()

	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.PROMOTION
		and int(sum.get("next_phase", -1)) == TurnResolver.TurnPhase.PROMOTION
		and str(mm.get_stage_snapshot().get("pending_promotion", {}).get("piece_id", "")) == "alpha_0",
		"Human Pawn reaching enemy back row enters PROMOTION phase"
	)

	var promo_res: Dictionary = mm.submit_promotion_choice("alpha_0", GameTypes.PieceRole.KNIGHT)
	var knight_moves: Array[Vector2i] = MoveRules.get_valid_moves(mm.get_board(), "alpha_0")
	_assert_true(
		bool(promo_res.get("accepted", false))
		and pawn.role == GameTypes.PieceRole.KNIGHT
		and pawn.has_promoted
		and (Vector2i(2, 5) in knight_moves or Vector2i(0, 5) in knight_moves)
		and mm.get_phase() == TurnResolver.TurnPhase.SELECTION,
		"Choosing Knight promotion updates piece role, grants Knight moves, and advances to SELECTION"
	)

	# 2) Promotion timeout auto-selects Queen
	var mm_to := MatchManager.new()
	mm_to.get_question_bank().configure_history_persistence("", false)
	mm_to.start_match([GameTypes.PieceRole.PAWN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "en")
	mm_to.set_human_pieces(["alpha_0"])
	var p_to: BoardState.PieceState = mm_to.get_board().get_piece("alpha_0")
	p_to.coord = Vector2i(1, 6)
	mm_to.get_board().set_tile_owner(Vector2i(1, 7), GameTypes.Team.NONE, 0)
	mm_to.submit_move("alpha_0", Vector2i(1, 7))
	mm_to.advance_to_question_phase()
	var q_id2: String = str(mm_to.get_assigned_question("alpha_0").get("id", ""))
	var ans2: Variant = MatchManager.MatchStats._extract_correct_answer(mm_to.get_question_bank().get_question_raw(q_id2))
	mm_to.submit_answer("alpha_0", ans2, 400)
	mm_to.resolve_current_turn()
	var promo_phase_ok: bool = (mm_to.get_phase() == TurnResolver.TurnPhase.PROMOTION)
	mm_to.tick(float(GameTypes.PROMOTION_PHASE_SECONDS) + 0.5)
	_assert_true(
		promo_phase_ok and p_to.role == GameTypes.PieceRole.QUEEN and p_to.has_promoted and mm_to.get_phase() == TurnResolver.TurnPhase.SELECTION,
		"Promotion timeout automatically promotes Pawn to Queen"
	)

	# 3) Bot Pawn auto-promotes smartly without entering PROMOTION wait
	var mm_bot := MatchManager.new()
	mm_bot.get_question_bank().configure_history_persistence("", false)
	mm_bot.start_match([GameTypes.PieceRole.PAWN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "en")
	mm_bot.set_human_pieces(["bravo_0"])
	var p_bot: BoardState.PieceState = mm_bot.get_board().get_piece("alpha_0")
	p_bot.coord = Vector2i(2, 6)
	mm_bot.get_board().set_tile_owner(Vector2i(2, 7), GameTypes.Team.NONE, 0)
	mm_bot.submit_move("alpha_0", Vector2i(2, 7))
	mm_bot.advance_to_question_phase()
	var q_id3: String = str(mm_bot.get_assigned_question("alpha_0").get("id", ""))
	var ans3: Variant = MatchManager.MatchStats._extract_correct_answer(mm_bot.get_question_bank().get_question_raw(q_id3))
	mm_bot.submit_answer("alpha_0", ans3, 400)
	mm_bot.resolve_current_turn()
	_assert_true(
		(p_bot.role == GameTypes.PieceRole.QUEEN or p_bot.role == GameTypes.PieceRole.KNIGHT)
		and p_bot.has_promoted
		and mm_bot.get_phase() == TurnResolver.TurnPhase.SELECTION,
		"Bot Pawn reaching enemy back row auto-promotes to Queen or Knight immediately"
	)


func _test_online_sync_reconnect_and_match_over_dismissal() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("PH9A", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaHuman", "tr", "PH9A", "tok_a")
	net.server_register_player(102, "BravoHuman", "tr", "PH9A", "tok_b")
	net.server_set_player_role(101, GameTypes.PieceRole.PAWN)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	# In _test_power_star_shield_protection_and_decay, give Alpha/Bravo >0 pts so auction still runs when tested
	mm.team_scores[GameTypes.Team.ALPHA] = 10
	mm.team_scores[GameTypes.Team.BRAVO] = 10
	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(1, 6)
	mm.get_board().set_tile_owner(Vector2i(1, 7), GameTypes.Team.NONE, 0)

	bridge.server_handle_move(101, Vector2i(1, 7))
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
	bridge.server_handle_answer(101, ans, 400)
	mm.resolve_current_turn()
	bridge.process_host_tick(6.0) # finish resolution pause -> PROMOTION

	var promo_res: Dictionary = bridge.server_handle_promotion_choice(101, GameTypes.PieceRole.ROOK)
	_assert_true(
		bool(promo_res.get("accepted", false))
		and a0.role == GameTypes.PieceRole.ROOK,
		"OnlineMatchBridge server_handle_promotion_choice promotes human Pawn to Rook"
	)

	# Set active 1-turn shield on 3-Star tile d4 (3, 3) and test reconnect snapshot
	mm.get_board().get_tile(Vector2i(3, 3)).owner_team = GameTypes.Team.ALPHA
	mm.get_board().get_tile(Vector2i(3, 3)).shield_turns = 1

	# Reconnect mid-match -> shield_turns and promoted role preserved in snapshot
	net.server_handle_peer_disconnected(101)
	net.server_register_player(205, "AlphaHuman", "tr", "PH9A", "tok_a")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(205, "alpha_0", "AlphaHuman")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))
	var client_board: BoardState = client_bridge.get_display_board()
	_assert_true(
		client_board.get_piece("alpha_0").role == GameTypes.PieceRole.ROOK
		and client_board.get_tile(Vector2i(3, 3)).shield_turns == 1,
		"F5 reconnect snapshot preserves both promoted piece role and active 1-turn tile shield"
	)

	# MATCH_OVER forcibly closes AuctionPanel & PromotionPanel
	var scene := MainScene.new()
	root.add_child(scene)
	scene._is_online_match = true
	scene._auction_panel.open_panel("c5", 30, false)
	scene._promotion_panel.open_panel(true)
	scene._force_close_all_match_popups()
	_assert_true(
		not scene._auction_panel.visible and not scene._promotion_panel.visible,
		"_force_close_all_match_popups closes both AuctionPanel and PromotionPanel on MATCH_OVER / surrender"
	)

	root.remove_child(scene)
	scene.free()
	client_bridge.free()
	bridge.free()
	net.free()


func _test_question_modal_auction_summary_and_reconnect() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")

	var qm := QuestionModal.new()
	root.add_child(qm)
	var sample_q: Dictionary = {
		"id": "q_auc_test",
		"type": "multiple_choice",
		"category": "history",
		"prompt": "Sample prompt?",
		"options": ["A", "B", "C", "D"],
	}

	# 1) Winner auction summary (Alpha 4 vs Bravo 10 -> Priority: Bravo, Risk: 10)
	qm.open_question(sample_q, false, false, {
		"alpha_bid": 4,
		"bravo_bid": 10,
		"winner_team": GameTypes.Team.BRAVO,
		"winning_bid": 10,
	})
	var tr_txt: String = qm.get_auction_banner_text()
	_assert_true(
		qm.is_auction_banner_visible()
		and tr_txt.find("Alfa 4") != -1
		and tr_txt.find("Bravo 10") != -1
		and tr_txt.find("Öncelik: Bravo") != -1
		and tr_txt.find("Risk: 10 Puan") != -1,
		"v1.0.5: QuestionModal shows TR risk-based auction summary strip"
	)

	TranslationServer.set_locale("en")
	qm.open_question(sample_q, false, false, {
		"alpha_bid": 4,
		"bravo_bid": 10,
		"winner_team": GameTypes.Team.BRAVO,
		"winning_bid": 10,
	})
	var en_txt: String = qm.get_auction_banner_text()
	_assert_true(
		qm.is_auction_banner_visible()
		and en_txt.find("Alpha 4") != -1
		and en_txt.find("Bravo 10") != -1
		and en_txt.find("Priority: Bravo") != -1
		and en_txt.find("Risk: 10 Pts") != -1,
		"v1.0.5: QuestionModal shows EN risk-based auction summary strip"
	)

	TranslationServer.set_locale("ru")
	qm.open_question(sample_q, false, false, {
		"alpha_bid": 4,
		"bravo_bid": 10,
		"winner_team": GameTypes.Team.BRAVO,
		"winning_bid": 10,
	})
	var ru_txt: String = qm.get_auction_banner_text()
	_assert_true(
		qm.is_auction_banner_visible()
		and ru_txt.find("Альфа 4") != -1
		and ru_txt.find("Браво 10") != -1
		and ru_txt.find("Приоритет: Браво") != -1
		and ru_txt.find("Риск: 10 очк.") != -1,
		"v1.0.5: QuestionModal shows RU risk-based auction summary strip"
	)

	# 2) 0 vs 0 Pass summary
	TranslationServer.set_locale("tr")
	qm.open_question(sample_q, false, false, {
		"alpha_bid": 0,
		"bravo_bid": 0,
		"winner_team": GameTypes.Team.NONE,
		"winning_bid": 0,
	})
	_assert_true(
		qm.is_auction_banner_visible()
		and qm.get_auction_banner_text() == TranslationServer.translate("QUIZ_AUCTION_SUMMARY_PASS"),
		"v1.0.4: QuestionModal shows 0 vs 0 Pass strip when both teams pass"
	)

	# 3) Normal (non-auction) question and FINAL_QUESTION hide the strip
	qm.open_question(sample_q, false, false, {})
	var hidden_on_normal: bool = not qm.is_auction_banner_visible()
	qm.open_question(sample_q, true, false, {
		"alpha_bid": 4,
		"bravo_bid": 10,
		"winner_team": GameTypes.Team.BRAVO,
		"winning_bid": 10,
	})
	var hidden_on_final: bool = not qm.is_auction_banner_visible()
	_assert_true(
		hidden_on_normal and hidden_on_final,
		"v1.0.4: QuestionModal hides auction strip on normal questions and FINAL_QUESTION"
	)

	root.remove_child(qm)
	qm.free()

	# 4) OnlineMatchBridge syncs auction_summary into question payload & reconnect snapshot
	var net := NetworkManager.new()
	net.configure_server_room_for_test("PH9V", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaHuman", "tr", "PH9V", "tok_a")
	net.server_register_player(102, "BravoHuman", "tr", "PH9V", "tok_b")
	net.server_set_player_role(101, GameTypes.PieceRole.KNIGHT)
	net.server_set_player_role(102, GameTypes.PieceRole.KNIGHT)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.team_scores[GameTypes.Team.ALPHA] = 15
	mm.team_scores[GameTypes.Team.BRAVO] = 15
	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(2, 1)
	bridge.server_handle_move(101, Vector2i(3, 3))
	mm.advance_to_question_phase()
	bridge.server_handle_auction_bid(101, 4)
	bridge.server_handle_auction_bid(102, 10)
	mm.resolve_auction()

	net.server_handle_peer_disconnected(101)
	net.server_register_player(209, "AlphaHuman", "tr", "PH9V", "tok_a")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(209, "alpha_0", "AlphaHuman")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))
	var reconnected_q: Dictionary = client_bridge.get_active_question()
	var reconnected_auc: Dictionary = reconnected_q.get("auction_summary", {})
	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.QUESTION
		and int(reconnected_auc.get("alpha_bid", -1)) == 4
		and int(reconnected_auc.get("bravo_bid", -1)) == 10
		and int(reconnected_auc.get("winner_team", GameTypes.Team.NONE)) == GameTypes.Team.BRAVO
		and int(reconnected_auc.get("winning_bid", 0)) == 10,
		"v1.0.4: OnlineMatchBridge preserves auction_summary in active_question across F5 reconnect"
	)

	client_bridge.free()
	bridge.free()
	net.free()
	TranslationServer.set_locale(prev_locale)


func _test_phase_overlay_cleanup_on_question_and_resolution() -> void:
	var scene := MainScene.new()
	root.add_child(scene)
	scene._is_online_match = true
	scene._local_team = GameTypes.Team.ALPHA
	scene._local_piece_id = "alpha_0"
	scene._status_key = "BOARD_ACT2_ALLY_PIN"
	scene._board_view.set_act2_team_selection(GameTypes.Team.ALPHA)
	scene._board_view.set_team_vote_pins({"alpha_0": {"type": "move", "piece_id": "alpha_1", "target_coord": Vector2i(3, 4)}}, {})
	scene._enter_online_visual_phase(TurnResolver.TurnPhase.QUESTION)
	_assert_true(
		scene._board_view.get_grouped_vote_pins().is_empty()
		and scene._status_key != "BOARD_ACT2_ALLY_PIN",
		"Entering QUESTION clears Act 2 ally vote pins and BOARD_ACT2_ALLY_PIN status"
	)
	root.remove_child(scene)
	scene.free()


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"PHASE_AUCTION", "PHASE_PROMOTION", "AUCTION_TITLE", "AUCTION_SUBTITLE_FMT",
		"AUCTION_YOUR_POINTS_FMT", "AUCTION_BID_PASS", "AUCTION_BTN_SUBMIT", "AUCTION_BID_PTS",
		"AUCTION_BID_LOCKED_FMT", "AUCTION_RESULT_WINNER", "AUCTION_RESULT_NONE", "AUCTION_RULE_NOTE",
		"PROMOTION_TITLE", "PROMOTION_SUBTITLE", "PROMOTION_WAITING",
		"PROMOTION_DONE_FMT", "TILE_SHIELD_TOOLTIP",
		"TEAM_ALPHA_SHORT", "TEAM_BRAVO_SHORT",
		"QUIZ_AUCTION_SUMMARY_WINNER", "QUIZ_AUCTION_SUMMARY_PASS",
		"AUCTION_BID_SEIZED_FMT",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var translated: String = TranslationServer.translate(k)
			if translated.is_empty() or translated == k:
				all_ok = false
				printerr("[FAIL] Missing Phase 9-A translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All Phase 9-A localization keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)
