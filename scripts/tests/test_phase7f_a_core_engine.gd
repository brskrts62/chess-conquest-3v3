extends SceneTree
## Headless unit tests for Phase 7F-A:
## - 19-turn (+ Overtime Turn 20+) 2+1 Act Single-Stage Engine
## - Zero-floor scoring & Center 4-square (+5) passive control
## - Performance-based Dynamic Captaincy, 2/3 majority lock, & 4 anti-troll transfer triggers
## - Turn 12+ Surrender Protocol (local single-approval, online unanimity, spam protection)
## - Tile category assignment & QuestionBank repeat prevention (memory + JSON persistence fallback)
## - TR/EN/RU localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase7f_a_core_engine.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Phase 7F-A Core Engine Tests ===")
	_test_tile_categories_and_center_control()
	_test_question_bank_repeat_prevention_and_fallback()
	_test_full_19_turn_flow_and_zero_floor()
	_test_automatic_overtime_turn_20_plus()
	_test_dynamic_captaincy_majority_and_anti_troll()
	_test_surrender_protocol_and_spam_guard()
	_test_localization_keys_tr_en_ru()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _extract_correct_answer(q_raw: Dictionary) -> Variant:
	var q_type: String = str(q_raw.get("type", ""))
	if q_type == "multiple_choice":
		return int(q_raw.get("correct_index", 0))
	if q_type == "numeric_estimation":
		return float(q_raw.get("correct_value", 0.0))
	if q_type == "mate_in_1" or q_type == "chess_tactic":
		return str(q_raw.get("solution_uci", ""))
	return 0


func _extract_wrong_answer(q_raw: Dictionary) -> Variant:
	var q_type: String = str(q_raw.get("type", ""))
	if q_type == "multiple_choice":
		return (int(q_raw.get("correct_index", 0)) + 1) % 4
	if q_type == "numeric_estimation":
		return float(q_raw.get("correct_value", 0.0)) + 99999.0
	if q_type == "mate_in_1" or q_type == "chess_tactic":
		return "a1a2"
	return 99


func _test_tile_categories_and_center_control() -> void:
	var board := BoardState.new()
	board.setup_default_board()

	var white_cats: Dictionary = {}
	var black_chess_count: int = 0
	var trivia_count: int = 0
	for tile: BoardTile in board.get_all_tiles():
		if tile.category == "chess":
			black_chess_count += 1
		else:
			trivia_count += 1
			if tile.base_color_type == GameTypes.TileType.WHITE:
				white_cats[tile.category] = true

	_assert_true(black_chess_count == 14 and trivia_count == 50, "Tactical black tiles (14) are 'chess' and majority (50) are general knowledge")
	_assert_true(white_cats.size() == 5, "White tiles distribute across all 5 general categories")

	var roundtrip := BoardState.new()
	roundtrip.apply_dict(board.to_dict())
	_assert_true(
		roundtrip.get_tile_category(Vector2i(0, 0)) == board.get_tile_category(Vector2i(0, 0))
		and roundtrip.get_tile_category(Vector2i(1, 0)) == board.get_tile_category(Vector2i(1, 0)),
		"BoardTile category survives to_dict/apply_dict roundtrip"
	)

	var center_coords: Array[Vector2i] = board.get_center_control_coords()
	_assert_true(center_coords.size() == 4, "Center control tracks 4 symmetric center squares (d4,e4,d5,e5)")
	board.set_tile_owner(center_coords[0], GameTypes.Team.ALPHA)
	board.set_tile_owner(center_coords[1], GameTypes.Team.ALPHA)
	_assert_true(board.get_center_control_owner() == GameTypes.Team.NONE, "2/4 center squares does not grant center control")
	board.set_tile_owner(center_coords[2], GameTypes.Team.ALPHA)
	_assert_true(board.get_center_control_owner() == GameTypes.Team.ALPHA, "3/4 center squares grants ALPHA center control")


func _test_question_bank_repeat_prevention_and_fallback() -> void:
	var bank := QuestionBank.new()
	bank.configure_history_persistence("user://seen_questions.json", true)
	_assert_true(bank.load_from_file() == OK, "QuestionBank loads cleanly")
	bank.clear_seen_history(false)

	var total_white: int = bank.get_white_deck_size()
	var seen_first_pass: Dictionary = {}
	for _i: int in range(total_white):
		var q: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "en", false)
		seen_first_pass[str(q.get("id", ""))] = true

	_assert_true(seen_first_pass.size() == total_white, "QuestionBank draws all %d white questions without repeat" % total_white)
	_assert_true(bank.get_unseen_count("white") == 0, "Unseen count reaches 0 after full white deck consumption")

	# Drawing one more should cleanly reset and continue without crashing.
	var next_q: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "en", false)
	_assert_true(not str(next_q.get("id", "")).is_empty(), "QuestionBank resets cleanly after full deck exhaustion")

	# Verify JSON persistence roundtrip using a writable /tmp path.
	var tmp_path: String = "/tmp/test_seen_questions_7fa.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var bank_w := QuestionBank.new()
	bank_w.configure_history_persistence(tmp_path, true)
	bank_w.load_from_file()
	bank_w.clear_seen_history(true)
	var drawn_ids: Array[String] = []
	for _i: int in range(5):
		var q: Dictionary = bank_w.draw_question_for_tile(GameTypes.TileType.BLACK, GameTypes.TileType.BLACK, "tr", false)
		drawn_ids.append(str(q.get("id", "")))

	var bank_r := QuestionBank.new()
	bank_r.configure_history_persistence(tmp_path, true)
	bank_r.load_from_file()
	var loaded_seen: Array[String] = bank_r.get_seen_question_ids()
	var all_persisted: bool = true
	for qid: String in drawn_ids:
		if not (qid in loaded_seen):
			all_persisted = false
	_assert_true(all_persisted and not bank_r.is_disk_fallback_active(), "Cross-match seen_questions JSON persistence round-trips across instances")

	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)


func _test_full_19_turn_flow_and_zero_floor() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	var a_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	var b_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	_assert_true(mm.start_match(a_roles, b_roles, "tr") == OK, "19-turn match starts cleanly")

	# Verify Act 1 order A1 -> B1 -> A2 -> B2 -> A3 -> B3 (Turns 1..6)
	var expected_order: Array[String] = ["alpha_0", "bravo_0", "alpha_1", "bravo_1", "alpha_2", "bravo_2"]
	var order_ok: bool = true
	for turn_idx: int in range(1, 7):
		if mm.get_board().current_turn != turn_idx or mm.get_current_act() != GameTypes.MatchAct.ACT_1_OPENING:
			order_ok = false
			break
		var active_pid: String = mm.get_active_piece_id()
		if active_pid != expected_order[turn_idx - 1]:
			order_ok = false
			break

		var moves: Array[Vector2i] = MoveRules.get_valid_moves(mm.get_board(), active_pid)
		var target: Vector2i = moves[0]
		var res_move: Dictionary = mm.submit_move(active_pid, target)
		if not bool(res_move.get("accepted", false)):
			order_ok = false
			break

		var assigned: Dictionary = mm.advance_to_question_phase()
		if assigned.size() != 6:
			order_ok = false
			break
		var q_id: String = str(assigned[active_pid]["id"])
		var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
		var correct_ans: Variant = _extract_correct_answer(raw_q)

		# On Turn 2 (bravo_0), test secret defense block by alpha_0 answering faster on an enemy-owned tile!
		if turn_idx == 2:
			mm.get_board().set_tile_owner(target, GameTypes.Team.ALPHA)
			mm.submit_answer("bravo_0", correct_ans, 2000)
			mm.submit_answer("alpha_0", correct_ans, 500)
			var sum2: Dictionary = mm.resolve_current_turn()
			var blocked: bool = false
			for ev: Dictionary in sum2.get("events", []):
				if str(ev.get("type", "")) == "move_blocked_by_defense":
					blocked = true
			_assert_true(blocked, "Act 1 secret defense block stops active move when defender is faster")
		else:
			mm.submit_answer(active_pid, correct_ans, 600)
			mm.resolve_current_turn()

	_assert_true(order_ok, "Act 1 (Turns 1-6) executes exact A1->B1->A2->B2->A3->B3 order with shared questions")
	_assert_true(mm.get_board().current_turn == 7 and mm.get_current_act() == GameTypes.MatchAct.ACT_2_TEAM_WAR, "Match transitions to Act 2 on Turn 7")

	# Verify Act 2 alternating team turns (Turns 7..18)
	var act2_ok: bool = true
	for turn_idx: int in range(7, 19):
		var expected_team: int = GameTypes.Team.ALPHA if (turn_idx % 2 == 1) else GameTypes.Team.BRAVO
		if mm.get_active_attacking_team() != expected_team:
			act2_ok = false
			break
		var team_pieces: Array[BoardState.PieceState] = mm.get_board().get_team_pieces(expected_team)
		var actor: BoardState.PieceState = team_pieces[0]
		var moves: Array[Vector2i] = MoveRules.get_valid_moves(mm.get_board(), actor.piece_id)
		if moves.is_empty():
			mm.submit_pass(team_pieces[0].piece_id)
			mm.submit_pass(team_pieces[1].piece_id)
		else:
			mm.submit_team_move_vote(team_pieces[0].piece_id, actor.piece_id, moves[0])
			mm.submit_team_move_vote(team_pieces[1].piece_id, actor.piece_id, moves[0])
		var assigned2: Dictionary = mm.advance_to_question_phase()
		if mm.get_phase() == TurnResolver.TurnPhase.AUCTION:
			mm.resolve_auction()
			assigned2 = mm._assigned_questions.duplicate(true)
		if not assigned2.is_empty():
			var q_id2: String = str(assigned2[actor.piece_id]["id"])
			var raw_q2: Dictionary = mm.get_question_bank().get_question_raw(q_id2)
			var ok_ans2: Variant = _extract_correct_answer(raw_q2)
			for p: BoardState.PieceState in team_pieces:
				mm.submit_answer(p.piece_id, ok_ans2, 900)
		mm.resolve_current_turn()

	_assert_true(act2_ok, "Act 2 (Turns 7-18) alternates Alpha (6) and Bravo (6) turns cleanly")
	_assert_true(
		mm.get_board().current_turn == 19
		and mm.get_current_act() == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL
		and not mm.get_golden_final_category().is_empty(),
		"Turn 19 Golden Final exposes category during SELECTION before question reveal"
	)

	# Force Bravo score to 10 and Alpha score to 50 to test x3 loss zero-floor on Bravo.
	mm.team_scores[GameTypes.Team.ALPHA] = 50
	mm.team_scores[GameTypes.Team.BRAVO] = 10
	# Ensure center control is neutral so only Golden Final determines score.
	for c: Vector2i in GameTypes.CENTER_CONTROL_COORDS:
		mm.get_board().set_tile_owner(c, GameTypes.Team.NONE)

	mm.submit_risk_multiplier(GameTypes.Team.ALPHA, GameTypes.RiskMultiplier.BOLD) # x2 -> +40
	mm.submit_risk_multiplier(GameTypes.Team.BRAVO, GameTypes.RiskMultiplier.ALL_IN) # x3 -> -60, clamped to 0!

	var gf_assigned: Dictionary = mm.advance_to_question_phase()
	var gf_qid: String = str(gf_assigned["alpha_0"]["id"])
	var gf_raw: Dictionary = mm.get_question_bank().get_question_raw(gf_qid)
	var gf_ok: Variant = _extract_correct_answer(gf_raw)
	var gf_bad: Variant = _extract_wrong_answer(gf_raw)

	mm.submit_answer("alpha_0", gf_ok, 1000)
	mm.submit_answer("alpha_1", gf_ok, 1100)
	mm.submit_answer("alpha_2", gf_bad, 1200)
	mm.submit_answer("bravo_0", gf_bad, 1500)
	mm.submit_answer("bravo_1", gf_bad, 1500)
	mm.submit_answer("bravo_2", gf_bad, 1500)

	mm.resolve_current_turn()
	_assert_true(mm.get_team_score(GameTypes.Team.ALPHA) == 100, "Alpha x2 Golden Final win awards +50 (50 -> 100)")
	_assert_true(mm.get_team_score(GameTypes.Team.BRAVO) == 0, "Bravo x3 Golden Final loss clamps at 0 floor (never negative)")
	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.MATCH_OVER and mm.get_winner_team() == GameTypes.Team.ALPHA,
		"Match ends after Turn 19 with higher-scoring ALPHA victorious"
	)


func _test_automatic_overtime_turn_20_plus() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([], [], "en")

	# Jump to Turn 19 with equal scores (both 40) and neutral center.
	mm.get_board().current_turn = 19
	mm.team_scores[GameTypes.Team.ALPHA] = 40
	mm.team_scores[GameTypes.Team.BRAVO] = 40
	mm.submit_risk_multiplier(GameTypes.Team.ALPHA, GameTypes.RiskMultiplier.SAFE)
	mm.submit_risk_multiplier(GameTypes.Team.BRAVO, GameTypes.RiskMultiplier.SAFE)

	var gf_assigned: Dictionary = mm.advance_to_question_phase()
	var gf_raw: Dictionary = mm.get_question_bank().get_question_raw(str(gf_assigned["alpha_0"]["id"]))
	var gf_ok: Variant = _extract_correct_answer(gf_raw)
	# Both teams get 2/3 correct -> both gain +20 -> tied at 60!
	for pid: String in ["alpha_0", "alpha_1", "bravo_0", "bravo_1"]:
		mm.submit_answer(pid, gf_ok, 1000)
	mm.resolve_current_turn()

	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.SELECTION
		and mm.get_board().current_turn == 20
		and mm.get_current_act() == GameTypes.MatchAct.OVERTIME,
		"Tied Turn 19 triggers Automatic Overtime (Turn 20) instead of ending match"
	)

	# Turn 20 Overtime: exact tie (no answers from anyone) -> advances to Turn 21!
	mm.advance_to_question_phase()
	mm.resolve_current_turn()
	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.SELECTION and mm.get_board().current_turn == 21,
		"Tied Overtime Turn 20 automatically advances to Overtime Turn 21"
	)

	# Turn 21 Overtime: Bravo answers 3/3 correctly, Alpha 0/3 -> Bravo wins!
	var ot_assigned: Dictionary = mm.advance_to_question_phase()
	var ot_raw: Dictionary = mm.get_question_bank().get_question_raw(str(ot_assigned["bravo_0"]["id"]))
	var ot_ok: Variant = _extract_correct_answer(ot_raw)
	for pid: String in ["bravo_0", "bravo_1", "bravo_2"]:
		mm.submit_answer(pid, ot_ok, 800)
	mm.resolve_current_turn()

	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.MATCH_OVER and mm.get_winner_team() == GameTypes.Team.BRAVO,
		"Overtime Turn 21 ends match cleanly when tie is broken"
	)


func _test_dynamic_captaincy_majority_and_anti_troll() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([], [], "en")

	# Seed Act 1 individual scores: alpha_1 has 30, alpha_2 has 30 + 1 black tile, alpha_0 has 10.
	mm.individual_scores["alpha_0"] = 10
	mm.individual_scores["alpha_1"] = 30
	mm.individual_scores["alpha_2"] = 30
	mm.black_tile_correct["alpha_1"] = 0
	mm.black_tile_correct["alpha_2"] = 1

	mm.get_board().current_turn = 7
	mm._elect_initial_captains_for_act2()
	_assert_true(
		mm.get_team_captain(GameTypes.Team.ALPHA) == "alpha_2",
		"Turn 7 captain election uses Act 1 score + black/chess tile tiebreaker (alpha_2)"
	)

	# 2/3 majority anti-troll lock: alpha_0 + alpha_1 vote for same move -> locked immediately even without captain alpha_2!
	var m0: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_0")[0]
	var m2: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_2")[0]
	mm.submit_team_move_vote("alpha_0", "alpha_0", m0)
	var maj_res: Dictionary = mm.submit_team_move_vote("alpha_1", "alpha_0", m0)
	_assert_true(
		bool(maj_res.get("locked", false)) and str(maj_res.get("locked_by", "")) == "majority_2_of_3",
		"2/3 majority locks Act 2 move immediately regardless of captain"
	)

	# Captain alpha_2 votes differently -> override #1 (not yet transferred)
	mm.submit_team_move_vote("alpha_2", "alpha_2", m2)
	mm.advance_to_question_phase()
	_assert_true(mm.get_team_captain(GameTypes.Team.ALPHA) == "alpha_2", "1st 2/3 override does not strip captaincy yet")
	mm.resolve_current_turn()

	# Turn 9 (next Alpha Act 2 turn): 2nd consecutive 2/3 override -> captaincy transfers away from alpha_2!
	mm.get_board().current_turn = 9
	var m0_b: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_0")[0]
	var m2_b: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_2")[0]
	mm.submit_team_move_vote("alpha_0", "alpha_0", m0_b)
	mm.submit_team_move_vote("alpha_1", "alpha_0", m0_b)
	mm.submit_team_move_vote("alpha_2", "alpha_2", m2_b)
	mm.advance_to_question_phase()
	_assert_true(
		mm.get_team_captain(GameTypes.Team.ALPHA) != "alpha_2",
		"2 consecutive 2/3 majority overrides automatically transfer captaincy"
	)
	mm.resolve_current_turn()

	# Test Captain AFK transfer on Turn 11
	mm.get_board().current_turn = 11
	var cur_cap: String = mm.get_team_captain(GameTypes.Team.ALPHA)
	var non_cap: String = "alpha_0" if cur_cap != "alpha_0" else "alpha_1"
	var mv_nc: Vector2i = MoveRules.get_valid_moves(mm.get_board(), non_cap)[0]
	mm.submit_team_move_vote(non_cap, non_cap, mv_nc)
	mm.advance_to_question_phase()
	_assert_true(
		mm.get_team_captain(GameTypes.Team.ALPHA) != cur_cap,
		"Captain AFK during Act 2 selection automatically transfers captaincy"
	)
	mm.resolve_current_turn()

	# Test 2-player silent transfer vote
	var cap_before_vote: String = mm.get_team_captain(GameTypes.Team.ALPHA)
	var others: Array[String] = []
	for sid: String in ["alpha_0", "alpha_1", "alpha_2"]:
		if sid != cap_before_vote:
			others.append(sid)
	mm.request_captain_transfer(others[0])
	var tr_res: Dictionary = mm.request_captain_transfer(others[1])
	_assert_true(
		bool(tr_res.get("transferred", false)) and mm.get_team_captain(GameTypes.Team.ALPHA) != cap_before_vote,
		"2 teammates sending silent transfer requests transfers captaincy"
	)

	# Test score overtake transfer
	var cap_now: String = mm.get_team_captain(GameTypes.Team.ALPHA)
	var challenger: String = "alpha_0" if cap_now != "alpha_0" else "alpha_1"
	mm.individual_scores[challenger] = mm.get_individual_score(cap_now) + 50
	mm._check_score_overtake_captaincy(GameTypes.Team.ALPHA)
	_assert_true(
		mm.get_team_captain(GameTypes.Team.ALPHA) == challenger,
		"Teammate overtaking captain in individual score automatically takes captaincy"
	)


func _test_surrender_protocol_and_spam_guard() -> void:
	# 1) Local single-human bot match
	var mm_local := MatchManager.new()
	mm_local.get_question_bank().configure_history_persistence("", false)
	mm_local.start_match([], [], "tr")
	mm_local.set_human_pieces(["alpha_0"])

	var early_res: Dictionary = mm_local.request_surrender("alpha_0")
	_assert_true(
		not bool(early_res.get("ok", true)) and str(early_res.get("reason", "")) == "surrender_too_early",
		"Surrender is locked before Turn 12"
	)

	mm_local.get_board().current_turn = 12
	var local_surrender: Dictionary = mm_local.request_surrender("alpha_0")
	_assert_true(
		bool(local_surrender.get("ok", false))
		and bool(local_surrender.get("surrendered", false))
		and mm_local.get_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and mm_local.get_winner_team() == GameTypes.Team.BRAVO
		and mm_local.get_board().get_king_tile(GameTypes.Team.ALPHA).king_hp == 0,
		"Local single-human surrender on Turn 12+ ends match cleanly with King toppled"
	)

	# 2) Multi-human team majority & spam guard
	var mm_online := MatchManager.new()
	mm_online.get_question_bank().configure_history_persistence("", false)
	mm_online.start_match([], [], "en")
	mm_online.set_human_pieces(["alpha_0", "alpha_1", "alpha_2"])
	mm_online.get_board().current_turn = 12

	var init_vote: Dictionary = mm_online.request_surrender("alpha_0")
	_assert_true(
		bool(init_vote.get("ok", false)) and bool(init_vote.get("pending_majority", false)),
		"Multi-human team surrender waits for team majority"
	)

	var spam_res: Dictionary = mm_online.request_surrender("alpha_0")
	_assert_true(
		not bool(spam_res.get("ok", true)) and str(spam_res.get("reason", "")) == "surrender_already_used",
		"Player cannot initiate surrender vote more than once per match"
	)

	var decline_1: Dictionary = mm_online.vote_surrender("alpha_1", false)
	_assert_true(
		bool(decline_1.get("ok", false))
		and not bool(decline_1.get("resolved", true))
		and not bool(decline_1.get("surrendered", true)),
		"Single decline does not cancel 3-human surrender vote while 2/3 majority is still possible"
	)

	var reject_res: Dictionary = mm_online.vote_surrender("alpha_2", false)
	_assert_true(
		bool(reject_res.get("ok", false))
		and bool(reject_res.get("resolved", false))
		and not bool(reject_res.get("surrendered", true))
		and mm_online.get_phase() != TurnResolver.TurnPhase.MATCH_OVER,
		"Majority declining (2/3) cancels surrender vote"
	)

	mm_online.request_surrender("alpha_1")
	var final_vote: Dictionary = mm_online.vote_surrender("alpha_0", true)
	_assert_true(
		bool(final_vote.get("surrendered", false)) and mm_online.get_winner_team() == GameTypes.Team.BRAVO,
		"Team majority (2/3) completes surrender"
	)


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"ACT_1_OPENING", "ACT_2_TEAM_WAR", "ACT_3_GOLDEN_FINAL", "ACT_OVERTIME",
		"STAGE_WAIT_TURN", "STAGE_DEFENSE_BLOCKED", "STAGE_CENTER_BONUS", "CAPTAIN_ASSIGNED",
		"RISK_SAFE", "RISK_BOLD", "RISK_ALL_IN",
		"SURRENDER_TOO_EARLY", "SURRENDER_ALREADY_USED", "SURRENDER_ACCEPTED",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var translated: String = TranslationServer.translate(k)
			if translated.is_empty() or translated == k:
				all_ok = false
				printerr("[FAIL] Missing translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All Phase 7F-A localization keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)
