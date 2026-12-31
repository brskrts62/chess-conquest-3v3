extends SceneTree
## Headless unit & integration tests for v1.1-A:
## - 4 HP King, 1★/2★/3★ capture (+5/+10/+15), enemy tile steal (+5), defense (+5/+8), King damage (+15), Golden Final (+25 / -2 HP)
## - Dynamic question timers (15s MC, 20s numeric, 30s chess) & Act 1/2/Auction durations (12s/18s/10s)
## - Speed tie-breaker on equal correct count, exact-tie attacker fallback, auction priority override, TurnRevealCard display
## - Hot-streak tracking (streak >= 3, reset on wrong/timeout), BoardView aura/badge state, and OnlineMatchBridge F5 reconnect sync
## Run: godot --headless --path . --script res://scripts/tests/test_phase11_a_balance_and_momentum.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 v1.1-A Balance & Momentum Tests ===")
	_test_economy_and_king_hp_balance()
	_test_dynamic_question_and_phase_timers()
	_test_speed_tiebreaker_and_reveal_card()
	_test_hot_streak_aura_and_online_reconnect()
	_test_localization_tr_en_ru()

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


func _test_economy_and_king_hp_balance() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "tr")
	mm.set_human_pieces(["alpha_0", "bravo_0"])

	var ak: BoardTile = mm.get_board().get_king_tile(GameTypes.Team.ALPHA)
	var bk: BoardTile = mm.get_board().get_king_tile(GameTypes.Team.BRAVO)
	_assert_true(
		GameTypes.KING_INITIAL_HP == 4 and GameTypes.KING_MAX_HP == 4 and ak.king_hp == 4 and bk.king_hp == 4,
		"King starts with 4 HP (SSOT KING_INITIAL_HP / KING_MAX_HP == 4)"
	)

	# 1) 1-star neutral capture (+5) vs enemy-owned steal (+5 + 5 = +10)
	var white_neutral := Vector2i(2, 3)
	var t_wn: BoardTile = mm.get_board().get_tile(white_neutral)
	t_wn.base_color_type = GameTypes.TileType.WHITE
	t_wn.tile_type = GameTypes.TileType.WHITE
	t_wn.owner_team = GameTypes.Team.NONE
	mm.get_board().get_piece("alpha_0").coord = Vector2i(1, 1)
	mm.submit_move("alpha_0", white_neutral)
	mm.advance_to_question_phase()
	var q1: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans1: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q1))
	mm.submit_answer("alpha_0", ans1, 500)
	mm.resolve_current_turn()
	var score_after_1star: int = mm.get_team_score(GameTypes.Team.ALPHA)

	var white_enemy := Vector2i(3, 5)
	var t_we: BoardTile = mm.get_board().get_tile(white_enemy)
	t_we.base_color_type = GameTypes.TileType.WHITE
	t_we.tile_type = GameTypes.TileType.WHITE
	mm.get_board().set_tile_owner(white_enemy, GameTypes.Team.BRAVO, 0)
	mm.get_board().get_piece("alpha_0").coord = Vector2i(2, 3)
	mm.get_board().current_turn = 1
	mm.submit_move("alpha_0", white_enemy)
	mm.advance_to_question_phase()
	var q2: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans2: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q2))
	mm.submit_answer("alpha_0", ans2, 500)
	mm.resolve_current_turn()
	var score_after_steal: int = mm.get_team_score(GameTypes.Team.ALPHA)

	# 2) 2-star neutral capture (+10)
	var black_neutral := Vector2i(2, 7)
	var t_bn: BoardTile = mm.get_board().get_tile(black_neutral)
	t_bn.base_color_type = GameTypes.TileType.BLACK
	t_bn.tile_type = GameTypes.TileType.BLACK
	mm.get_board().set_tile_owner(black_neutral, GameTypes.Team.NONE, 0)
	mm.get_board().get_piece("alpha_0").coord = Vector2i(3, 5)
	mm.get_board().current_turn = 1
	mm.submit_move("alpha_0", black_neutral)
	mm.advance_to_question_phase()
	var q3: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans3: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q3))
	mm.submit_answer("alpha_0", ans3, 500)
	mm.resolve_current_turn()
	var score_after_2star: int = mm.get_team_score(GameTypes.Team.ALPHA)

	_assert_true(
		score_after_1star == 5
		and score_after_steal - score_after_1star == 10
		and score_after_2star - score_after_steal == 10,
		"1-star (+5), enemy tile steal (+5 bonus -> +10), and 2-star (+10) awards match SSOT"
	)

	# 3) Standard defense (+5) vs 3-star defense (+8)
	var bravo_before_def: int = mm.get_team_score(GameTypes.Team.BRAVO)
	mm.get_board().get_piece("alpha_0").coord = Vector2i(1, 0)
	var std_target := Vector2i(2, 2)
	mm.get_board().get_tile(std_target).tile_type = GameTypes.TileType.WHITE
	mm.get_board().set_tile_owner(std_target, GameTypes.Team.BRAVO, 0)
	mm.get_board().current_turn = 1
	mm.submit_move("alpha_0", std_target)
	mm.advance_to_question_phase()
	var q4: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans4: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q4))
	mm.submit_answer("alpha_0", ans4, 2000)
	mm.submit_answer("bravo_0", ans4, 500)
	mm.resolve_current_turn()
	var bravo_after_std_def: int = mm.get_team_score(GameTypes.Team.BRAVO)

	mm.get_board().get_piece("alpha_0").coord = Vector2i(2, 1)
	mm.get_board().current_turn = 1
	mm.submit_move("alpha_0", Vector2i(3, 3)) # 3-star tile d4
	mm.advance_to_question_phase()
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 0)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 0)
	mm.resolve_auction()
	var q5: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans5: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q5))
	mm.submit_answer("alpha_0", ans5, 2000)
	mm.submit_answer("bravo_0", ans5, 500)
	mm.resolve_current_turn()
	var bravo_after_star_def: int = mm.get_team_score(GameTypes.Team.BRAVO)

	_assert_true(
		bravo_after_std_def - bravo_before_def == 5
		and bravo_after_star_def - bravo_after_std_def == 8,
		"Defense rewards +5 on standard tiles and +8 on 3-star tiles"
	)

	# 4) King damage (+15 per -1 HP)
	var alpha_before_king: int = mm.get_team_score(GameTypes.Team.ALPHA)
	mm.get_board().get_piece("alpha_0").coord = Vector2i(3, 5)
	mm.get_board().current_turn = 1
	mm.submit_move("alpha_0", GameTypes.BRAVO_KING_START)
	mm.advance_to_question_phase()
	var q6: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans6: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q6))
	mm.submit_answer("alpha_0", ans6, 400)
	mm.resolve_current_turn()
	_assert_true(
		bk.king_hp == 3 and mm.get_team_score(GameTypes.Team.ALPHA) - alpha_before_king == 15,
		"Dealing 1 HP damage to enemy King awards +15 Pts (4 HP -> 3 HP)"
	)

	# 5) Golden Final (+25 base and -2 HP strike on enemy King)
	var mm_gf := MatchManager.new()
	mm_gf.get_question_bank().configure_history_persistence("", false)
	mm_gf.start_match([], [], "en")
	mm_gf.get_board().current_turn = 19
	mm_gf.team_scores[GameTypes.Team.ALPHA] = 30
	mm_gf.team_scores[GameTypes.Team.BRAVO] = 30
	mm_gf.submit_risk_multiplier(GameTypes.Team.ALPHA, GameTypes.RiskMultiplier.SAFE)
	mm_gf.submit_risk_multiplier(GameTypes.Team.BRAVO, GameTypes.RiskMultiplier.SAFE)
	var gf_assigned: Dictionary = mm_gf.advance_to_question_phase()
	var gf_qid: String = str(gf_assigned["alpha_0"]["id"])
	var gf_ok: Variant = MatchManager.MatchStats._extract_correct_answer(mm_gf.get_question_bank().get_question_raw(gf_qid))
	mm_gf.submit_answer("alpha_0", gf_ok, 500)
	mm_gf.submit_answer("alpha_1", gf_ok, 600)
	mm_gf.resolve_current_turn()
	_assert_true(
		mm_gf.get_team_score(GameTypes.Team.ALPHA) == 55
		and mm_gf.get_board().get_king_tile(GameTypes.Team.BRAVO).king_hp == 2,
		"Golden Final awards +25 base points and strikes enemy King for -2 HP (4 HP -> 2 HP)"
	)


func _test_dynamic_question_and_phase_timers() -> void:
	var tr := TurnResolver.new()
	_assert_true(
		is_equal_approx(tr.get_phase_duration(TurnResolver.TurnPhase.SELECTION, GameTypes.MatchAct.ACT_1_OPENING), 12.0)
		and is_equal_approx(tr.get_phase_duration(TurnResolver.TurnPhase.SELECTION, GameTypes.MatchAct.ACT_2_TEAM_WAR), 18.0)
		and is_equal_approx(tr.get_phase_duration(TurnResolver.TurnPhase.AUCTION, GameTypes.MatchAct.ACT_1_OPENING), 10.0)
		and is_equal_approx(tr.get_phase_duration(TurnResolver.TurnPhase.QUESTION, GameTypes.MatchAct.ACT_1_OPENING, "multiple_choice"), 15.0)
		and is_equal_approx(tr.get_phase_duration(TurnResolver.TurnPhase.QUESTION, GameTypes.MatchAct.ACT_1_OPENING, "numeric_estimation"), 20.0)
		and is_equal_approx(tr.get_phase_duration(TurnResolver.TurnPhase.QUESTION, GameTypes.MatchAct.ACT_1_OPENING, "mate_in_1"), 30.0),
		"Dynamic timers: 12s/18s selection, 10s auction, 15s MC / 20s numeric / 30s chess"
	)

	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "tr")
	mm._assigned_questions["alpha_0"] = {"id": "q_num", "type": "numeric_estimation"}
	mm._enter_phase(TurnResolver.TurnPhase.QUESTION)
	var num_dur: float = mm.get_phase_duration(TurnResolver.TurnPhase.QUESTION)
	mm._assigned_questions["alpha_0"] = {"id": "q_mate", "type": "mate_in_1"}
	mm._enter_phase(TurnResolver.TurnPhase.QUESTION)
	var chess_dur: float = mm.get_phase_duration(TurnResolver.TurnPhase.QUESTION)
	_assert_true(
		is_equal_approx(num_dur, 20.0) and is_equal_approx(chess_dur, 30.0),
		"MatchManager.get_phase_duration resolves 20s for numeric and 30s for mate_in_1"
	)


func _test_speed_tiebreaker_and_reveal_card() -> void:
	# 1) Act 2 equal correct count -> faster average correct time wins
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([], [], "tr")
	mm.get_board().current_turn = 7
	mm.get_board().get_piece("alpha_0").coord = Vector2i(2, 2)
	var target := Vector2i(3, 4)
	mm.get_board().set_tile_owner(target, GameTypes.Team.BRAVO, 0)
	mm.submit_team_move_vote("alpha_0", "alpha_0", target)
	mm.submit_team_move_vote("alpha_1", "alpha_0", target)
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ok_ans: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
	mm.submit_answer("alpha_0", ok_ans, 6800)
	mm.submit_answer("bravo_0", ok_ans, 4200)
	var sum: Dictionary = mm.resolve_current_turn()
	var tb: Dictionary = sum.get("speed_tiebreaker", {})
	_assert_true(
		bool(tb.get("used", false))
		and int(tb.get("winner_team", GameTypes.Team.NONE)) == GameTypes.Team.BRAVO
		and mm.get_board().get_tile(target).owner_team == GameTypes.Team.BRAVO,
		"Speed tie-breaker lets faster defending team (Bravo 4.2s vs Alpha 6.8s) win equal-score turn"
	)

	# 2) TurnRevealCard renders speed tie-breaker text
	var prev_loc: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var card := TurnRevealCard.new()
	root.add_child(card)
	card.open_reveal(sum.get("reveal_data", {}), mm.get_question_bank(), {}, "alpha_0", true)
	var outcome_txt: String = card._outcome_label.text
	_assert_true(
		outcome_txt.find("Hız Eşitlik Bozucu") != -1 and outcome_txt.find("6.8") != -1 and outcome_txt.find("4.2") != -1,
		"TurnRevealCard displays Speed Tie-Breaker line with both teams' average times"
	)
	root.remove_child(card)
	card.free()
	TranslationServer.set_locale(prev_loc)

	# 3) Auction priority overrides speed tie-breaker
	var mm_auc := MatchManager.new()
	mm_auc.get_question_bank().configure_history_persistence("", false)
	mm_auc.start_match([GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "tr")
	mm_auc.team_scores[GameTypes.Team.ALPHA] = 15
	mm_auc.team_scores[GameTypes.Team.BRAVO] = 15
	mm_auc.get_board().get_piece("alpha_0").coord = Vector2i(2, 1)
	mm_auc.submit_move("alpha_0", Vector2i(3, 3))
	mm_auc.advance_to_question_phase()
	mm_auc.submit_auction_bid(GameTypes.Team.ALPHA, 5)
	mm_auc.submit_auction_bid(GameTypes.Team.BRAVO, 2)
	mm_auc.resolve_auction()
	var q_a: String = str(mm_auc.get_assigned_question("alpha_0").get("id", ""))
	var ok_a: Variant = MatchManager.MatchStats._extract_correct_answer(mm_auc.get_question_bank().get_question_raw(q_a))
	mm_auc.submit_answer("alpha_0", ok_a, 9000) # slower, but won auction!
	mm_auc.submit_answer("bravo_0", ok_a, 1000)
	var sum_auc: Dictionary = mm_auc.resolve_current_turn()
	_assert_true(
		not bool(sum_auc.get("speed_tiebreaker", {}).get("used", false))
		and mm_auc.get_board().get_tile(Vector2i(3, 3)).owner_team == GameTypes.Team.ALPHA,
		"Auction priority overrides speed tie-breaker when auction was won"
	)


func _test_hot_streak_aura_and_online_reconnect() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("ST11", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaHuman", "tr", "ST11", "tok_a")
	net.server_register_player(102, "BravoHuman", "tr", "ST11", "tok_b")
	net.server_set_player_role(101, GameTypes.PieceRole.KNIGHT)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)
	var mm: MatchManager = bridge.get_host_match_manager()

	# Build a 3-turn streak for alpha_0 in Act 2
	for t: int in range(3):
		mm.get_board().current_turn = 7 + t * 2
		mm.get_board().get_piece("alpha_0").coord = Vector2i(1, 1)
		mm.get_board().set_tile_owner(Vector2i(2, 3), GameTypes.Team.NONE, 0)
		mm.submit_team_move_vote("alpha_0", "alpha_0", Vector2i(2, 3))
		mm.submit_team_move_vote("alpha_1", "alpha_0", Vector2i(2, 3))
		mm.advance_to_question_phase()
		var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
		var ok_ans: Variant = MatchManager.MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
		mm.submit_answer("alpha_0", ok_ans, 1000)
		mm.resolve_current_turn()

	var bv := BoardView.new()
	bv.set_player_streaks(mm.get_player_streaks())
	_assert_true(
		mm.get_player_streak("alpha_0") == 3 and bv.has_hot_streak("alpha_0") and not bv.has_hot_streak("bravo_0"),
		"3 consecutive correct answers activate hot-streak aura on BoardView (x3)"
	)

	# Reconnect preserves player_streaks
	net.server_handle_peer_disconnected(101)
	net.server_register_player(205, "AlphaHuman", "tr", "ST11", "tok_a")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(205, "alpha_0", "AlphaHuman")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))
	_assert_true(
		int(client_bridge.get_player_streaks().get("alpha_0", 0)) == 3,
		"OnlineMatchBridge F5 reconnect snapshot preserves player_streaks"
	)

	# Wrong answer resets streak to 0
	mm.get_board().current_turn = 13
	mm.get_board().get_piece("alpha_0").coord = Vector2i(1, 1)
	mm.get_board().set_tile_owner(Vector2i(2, 3), GameTypes.Team.NONE, 0)
	mm.submit_team_move_vote("alpha_0", "alpha_0", Vector2i(2, 3))
	mm.submit_team_move_vote("alpha_1", "alpha_0", Vector2i(2, 3))
	mm.advance_to_question_phase()
	var q_id_w: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var raw_w: Dictionary = mm.get_question_bank().get_question_raw(q_id_w)
	var bad_ans: Variant = (int(raw_w.get("correct_index", 0)) + 1) % 4 if str(raw_w.get("type", "")) == "multiple_choice" else 999999.0
	mm.submit_answer("alpha_0", bad_ans, 1000)
	mm.resolve_current_turn()
	bv.set_player_streaks(mm.get_player_streaks())
	_assert_true(
		mm.get_player_streak("alpha_0") == 0 and not bv.has_hot_streak("alpha_0"),
		"Wrong answer resets player streak to 0 and clears hot-streak aura"
	)

	bv.free()
	client_bridge.free()
	bridge.free()
	net.free()


func _test_localization_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var val: String = TranslationServer.translate("REVEAL_SPEED_TIEBREAKER_FMT")
		_assert_true(
			not val.is_empty() and val != "REVEAL_SPEED_TIEBREAKER_FMT",
			"REVEAL_SPEED_TIEBREAKER_FMT translates cleanly in '%s'" % loc
		)
	TranslationServer.set_locale(prev_locale)
