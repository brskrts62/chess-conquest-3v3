extends SceneTree
## Headless verification for LoreConquest v3.0-B (v3.0.3):
##   1) Attacker-wins capture rule + +5s defense bonus + auction/Iron Defense exceptions
##   2) Piece role & promotion localization leak fixes (TR / EN / RU)
##   3) 1,000+ topic-locked GK bank (5 consecutive matches, 0 dup id/topic_key, 0 chess puzzles)
##      + RemoteQuestionProvider local fallback & Supabase row parser
##   4) All 5 Commander Doctrines (15 seals, 3/3 charges, 1 use per slot, Counter-Strike King immunity)

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const RemoteQuestionProvider = preload("res://scripts/core/remote_question_provider.gd")
const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const EmbeddedLocalization = preload("res://scripts/core/localization_embedded.gd")

var _failed: int = 0


func _assert_true(cond: bool, msg: String) -> void:
	if not cond:
		printerr("FAIL: %s" % msg)
		_failed += 1


func _install_embedded_translations() -> void:
	for loc: String in EmbeddedLocalization.TRANSLATIONS.keys():
		var t := Translation.new()
		t.locale = loc
		var entries: Dictionary = EmbeddedLocalization.TRANSLATIONS[loc]
		for k: String in entries.keys():
			t.add_message(k, str(entries[k]))
		TranslationServer.add_translation(t)


func _init() -> void:
	_install_embedded_translations()
	_test_piece_role_and_promotion_localization()
	_test_question_bank_five_matches_zero_repeats()
	_test_remote_question_provider()
	_test_new_capture_rule_and_defense_bonus()
	_test_all_five_doctrines_and_fifteen_seals()
	if _failed > 0:
		printerr("test_v30_b_capture_bank_doctrines FAILED (%d assertions)" % _failed)
		quit(1)
	else:
		print("PASS: test_v30_b_capture_bank_doctrines (capture rule, +5s bonus, 1000+ bank, Supabase parser, 5x3 doctrines, text leak fixes)")
		quit(0)


func _test_piece_role_and_promotion_localization() -> void:
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		for role: int in [
			GameTypes.PieceRole.PAWN,
			GameTypes.PieceRole.KNIGHT,
			GameTypes.PieceRole.BISHOP,
			GameTypes.PieceRole.ROOK,
			GameTypes.PieceRole.QUEEN,
			GameTypes.PieceRole.KING,
		]:
			var name_txt: String = GameTypes.translate_piece_role(role)
			_assert_true(not name_txt.is_empty(), "Role name empty for %d (%s)" % [role, loc])
			_assert_true(not name_txt.begins_with("ROLE_"), "Raw ROLE_ leak: %s (%s)" % [name_txt, loc])
			_assert_true(not name_txt.begins_with("PIECE_"), "Raw PIECE_ leak: %s (%s)" % [name_txt, loc])
		var promo_q: String = TranslationServer.translate("PROMOTION_TOAST_QUEEN")
		_assert_true(promo_q != "PROMOTION_TOAST_QUEEN" and not promo_q.contains("Q terfi"), "Bad promo key for %s: %s" % [loc, promo_q])
	TranslationServer.set_locale("tr")


func _test_question_bank_five_matches_zero_repeats() -> void:
	var bank := QuestionBank.new()
	bank.configure_history_persistence("user://test_v30b_seen_tmp.json", false)
	var err: Error = bank.load_from_file()
	_assert_true(err == OK, "QuestionBank failed to load local JSON")

	var seen_ids: Dictionary = {}
	var seen_topics: Dictionary = {}
	for match_idx: int in range(5):
		bank.reset_match_used_questions()
		for q_i: int in range(20):
			var q: Dictionary = bank.draw_general_knowledge_question((q_i % 3) + 1, "tr", seen_ids, "", "", seen_topics)
			_assert_true(not q.is_empty(), "Match %d Q%d returned empty" % [match_idx, q_i])
			var q_id: String = str(q.get("id", ""))
			var t_key: String = str(q.get("topic_key", ""))
			var cat: String = str(q.get("category", ""))
			_assert_true(cat != "chess", "Chess puzzle leaked into live GK duel: %s" % q_id)
			_assert_true(not seen_ids.has(q_id), "Duplicate ID across 5 matches: %s" % q_id)
			_assert_true(not t_key.is_empty() and not seen_topics.has(t_key), "Duplicate/empty topic_key across 5 matches: %s" % t_key)
			seen_ids[q_id] = true
			seen_topics[t_key] = true
	_assert_true(seen_ids.size() == 100, "Expected 100 unique GK questions across 5 matches, got %d" % seen_ids.size())


func _test_remote_question_provider() -> void:
	# When env vars are unset, must report unconfigured and load local fallback cleanly
	var mock_rows: Array = [
		{
			"id": "supa_test_01",
			"topic_key": "supa_topic_01",
			"category": "science",
			"difficulty": 2,
			"q_type": "multiple_choice",
			"text_jsonb": {"tr": "Soru TR", "en": "Question EN", "ru": "Вопрос RU"},
			"options_jsonb": {"tr": ["A", "B", "C", "D"], "en": ["A", "B", "C", "D"], "ru": ["A", "B", "C", "D"]},
			"correct_index": 2,
			"hint_jsonb": {"tr": "İpucu", "en": "Hint", "ru": "Подсказка"},
			"fact_jsonb": {"tr": "Bilgi", "en": "Fact", "ru": "Факт"},
			"is_active": true,
		}
	]
	var parsed: Dictionary = RemoteQuestionProvider.parse_supabase_rows_to_bank_dict(mock_rows)
	var arr: Array = parsed.get("questions", [])
	_assert_true(arr.size() == 1, "Supabase parser should yield 1 row")
	if arr.size() == 1:
		var q: Dictionary = arr[0]
		_assert_true(str(q.get("topic_key", "")) == "supa_topic_01", "topic_key mismatch in parser")
		_assert_true(int(q.get("correct_index", -1)) == 2, "correct_index mismatch in parser")
	var fallback: Dictionary = RemoteQuestionProvider.load_local_fallback_dict()
	_assert_true((fallback.get("questions", []) as Array).size() >= 1000, "Local fallback JSON should have >= 1000 entries")


func _setup_capture_duel(mm: MatchManager, alpha_role: int, bravo_role: int) -> Dictionary:
	var a_roles: Array[int] = [alpha_role]
	var b_roles: Array[int] = [bravo_role]
	var a_ids: Array[String] = ["a0"]
	var b_ids: Array[String] = ["b0"]
	mm.question_bank.configure_history_persistence("user://test_v30b_mm_seen.json", false)
	mm.start_match(a_roles, b_roles, QuestionBank.DEFAULT_QUESTIONS_PATH, "tr", a_ids, b_ids)
	# Place simple capture: White pawn e4 vs Black pawn d5 (non-center auction square? Let's use a4 vs b5 for no auction!)
	var b := BoardState.new()
	b.side_to_move = GameTypes.Team.ALPHA
	b.current_turn = 1
	b.fullmove_number = 1
	b.castling_rights = {"K": false, "Q": false, "k": false, "q": false}
	b.add_piece("wk", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("bk", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b.add_piece("wp", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(0, 3)) # a4
	b.add_piece("bp", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(1, 4)) # b5
	mm.board = b
	return mm.submit_chess_move("a0", Vector2i(0, 3), Vector2i(1, 4))


func _get_correct_ans(mm: MatchManager) -> Variant:
	var q: Dictionary = mm._pending_duel.get("question", {})
	var q_id: String = str(q.get("id", ""))
	var raw: Dictionary = mm.question_bank.get_question_raw(q_id)
	if str(raw.get("type", "")) == "numeric_estimation":
		return float(raw.get("correct_value", 0.0))
	return int(raw.get("correct_index", 0))


func _get_wrong_ans(mm: MatchManager) -> Variant:
	var q: Dictionary = mm._pending_duel.get("question", {})
	var q_id: String = str(q.get("id", ""))
	var raw: Dictionary = mm.question_bank.get_question_raw(q_id)
	if str(raw.get("type", "")) == "numeric_estimation":
		return float(raw.get("correct_value", 0.0)) + 999999.0
	return (int(raw.get("correct_index", 0)) + 1) % 4


func _test_new_capture_rule_and_defense_bonus() -> void:
	# 1) Both correct (no auction, no Iron Defense) -> Attacker DEFINITELY captures even if defender is faster!
	var mm1 := MatchManager.new()
	var r1: Dictionary = _setup_capture_duel(mm1, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP)
	_assert_true(bool(r1.get("ok", false)) and str(r1.get("type", "")) == "duel_started", "Duel 1 should start")
	var ans_ok1: Variant = _get_correct_ans(mm1)
	mm1.submit_answer("b0", ans_ok1, 500) # defender faster!
	var res1: Dictionary = mm1.submit_answer("a0", ans_ok1, 2500) # attacker slower but still right!
	_assert_true(bool(res1.get("attacker_wins", false)), "New rule: attacker must capture when both answer right!")
	_assert_true(str(res1.get("tiebreak_reason", "")) == "attacker_priority", "Expected attacker_priority tiebreak")
	_assert_true(not str(res1.get("capture_summary", "")).contains("ROLE_"), "capture_summary leaked raw ROLE_ key!")

	# 2) Attacker wrong + Defender right -> Parry + Defender gets +5s clock bonus!
	var mm2 := MatchManager.new()
	_setup_capture_duel(mm2, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP)
	var before_clk: float = mm2.get_team_clock(GameTypes.Team.BRAVO)
	mm2.submit_answer("a0", _get_wrong_ans(mm2), 1000)
	var res2: Dictionary = mm2.submit_answer("b0", _get_correct_ans(mm2), 1200)
	_assert_true(bool(res2.get("parried", false)), "Attacker wrong should parry")
	_assert_true(int(res2.get("defender_clock_bonus", 0)) == 5, "Defender should receive +5s bonus")
	_assert_true(absf(mm2.get_team_clock(GameTypes.Team.BRAVO) - (before_clk + 5.0)) < 0.01, "Bravo clock should gain +5.0s")

	# 3) Defender wins Time Auction on center square (d4/e5) + both right -> Defender saves piece!
	var mm3 := MatchManager.new()
	var a_r: Array[int] = [GameTypes.PieceRole.KNIGHT]
	var b_r: Array[int] = [GameTypes.PieceRole.BISHOP]
	var a_s: Array[String] = ["a0"]
	var b_s: Array[String] = ["b0"]
	mm3.question_bank.configure_history_persistence("user://test_v30b_mm3_seen.json", false)
	mm3.start_match(a_r, b_r, QuestionBank.DEFAULT_QUESTIONS_PATH, "tr", a_s, b_s)
	var b3 := BoardState.new()
	b3.side_to_move = GameTypes.Team.ALPHA
	b3.castling_rights = {"K": false, "Q": false, "k": false, "q": false}
	b3.add_piece("wk", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b3.add_piece("bk", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b3.add_piece("wp", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(4, 3)) # e4
	b3.add_piece("bp", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(3, 4)) # d5 (Center 4!)
	mm3.board = b3
	var start3: Dictionary = mm3.submit_chess_move("a0", Vector2i(4, 3), Vector2i(3, 4))
	_assert_true(str(start3.get("type", "")) == "auction_started", "Center 4 capture must trigger auction")
	mm3.submit_auction_bid(GameTypes.Team.ALPHA, 5)
	mm3.submit_auction_bid(GameTypes.Team.BRAVO, 15) # Defender wins auction!
	var ans3: Variant = _get_correct_ans(mm3)
	mm3.submit_answer("a0", ans3, 900)
	var res3: Dictionary = mm3.submit_answer("b0", ans3, 1800)
	_assert_true(bool(res3.get("parried", false)), "Defender winning auction + both right must save piece")
	_assert_true(str(res3.get("tiebreak_reason", "")) == "auction_defense", "Expected auction_defense tiebreak")


func _test_all_five_doctrines_and_fifteen_seals() -> void:
	# Verify DoctrineManager exposes 5 doctrines × 3 seals = 15 seals
	var docs: Array[Dictionary] = DoctrineManager.get_all_doctrines()
	_assert_true(docs.size() == 5, "Expected exactly 5 Commander Doctrines")
	var total_seals: int = 0
	for d: Dictionary in docs:
		total_seals += (d.get("seals", []) as Array).size()
	_assert_true(total_seals == 15, "Expected 15 doctrine seals total, got %d" % total_seals)

	# 1) Strategist [W] Iron Defense saves defender on both-correct!
	var mm_str := MatchManager.new()
	_setup_capture_duel(mm_str, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK)
	var iron_res: Dictionary = mm_str.use_tactical_tool("b0", 1) # Iron Defense
	_assert_true(bool(iron_res.get("ok", false)), "Strategist [W] Iron Defense should activate on defense")
	# Attacker cannot reuse Iron Defense when not defender; confirm charge limit 1/1
	var iron_dup: Dictionary = mm_str.use_tactical_tool("b0", 1)
	_assert_true(not bool(iron_dup.get("ok", false)), "Each seal must only be usable once per match")
	var ok_s: Variant = _get_correct_ans(mm_str)
	mm_str.submit_answer("a0", ok_s, 500)
	var res_str: Dictionary = mm_str.submit_answer("b0", ok_s, 1500)
	_assert_true(bool(res_str.get("parried", false)) and bool(res_str.get("iron_defense_triggered", false)), "Iron Defense must save piece when both right")

	# 2) Strategist [E] Shield Seal cancels opponent Iron Defense!
	var mm_sh := MatchManager.new()
	_setup_capture_duel(mm_sh, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.ROOK)
	mm_sh.use_tactical_tool("b0", 1) # Iron Defense
	var sh_res: Dictionary = mm_sh.use_tactical_tool("a0", 2) # Shield Seal
	_assert_true(bool(sh_res.get("ok", false)), "Shield Seal should activate")
	var ok_sh: Variant = _get_correct_ans(mm_sh)
	mm_sh.submit_answer("a0", ok_sh, 1000)
	var res_sh: Dictionary = mm_sh.submit_answer("b0", ok_sh, 1000)
	_assert_true(bool(res_sh.get("attacker_wins", false)), "Shield Seal must cancel enemy Iron Defense")

	# 3) Opportunist [W] Counter-Strike removes attacker when attacker wrong & defender right
	var mm_opp := MatchManager.new()
	_setup_capture_duel(mm_opp, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.PAWN)
	var cs_act: Dictionary = mm_opp.use_tactical_tool("b0", 1) # Counter-Strike
	_assert_true(bool(cs_act.get("ok", false)), "Counter-Strike should activate on defense")
	mm_opp.submit_answer("a0", _get_wrong_ans(mm_opp), 1000)
	var res_opp: Dictionary = mm_opp.submit_answer("b0", _get_correct_ans(mm_opp), 1200)
	_assert_true(bool(res_opp.get("counter_strike_triggered", false)), "Counter-Strike should trigger")
	_assert_true(mm_opp.board.get_piece("wp") == null or not mm_opp.board.get_piece("wp").alive, "Attacking pawn must be removed by Counter-Strike")

	# 4) Opportunist [W] Counter-Strike: King is STRICTLY IMMUNE!
	var mm_king := MatchManager.new()
	mm_king.question_bank.configure_history_persistence("user://test_v30b_king_seen.json", false)
	var ar_k: Array[int] = [GameTypes.PieceRole.KNIGHT]
	var br_k: Array[int] = [GameTypes.PieceRole.PAWN]
	var ai_k: Array[String] = ["a0"]
	var bi_k: Array[String] = ["b0"]
	mm_king.start_match(ar_k, br_k, QuestionBank.DEFAULT_QUESTIONS_PATH, "tr", ai_k, bi_k)
	var bk := BoardState.new()
	bk.side_to_move = GameTypes.Team.ALPHA
	bk.castling_rights = {"K": false, "Q": false, "k": false, "q": false}
	bk.add_piece("wk", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(0, 3))
	bk.add_piece("bk", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(7, 7))
	bk.add_piece("bp", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(1, 4))
	mm_king.board = bk
	mm_king.submit_chess_move("a0", Vector2i(0, 3), Vector2i(1, 4)) # King captures undefended pawn
	mm_king.use_tactical_tool("b0", 1) # Counter-Strike
	mm_king.submit_answer("a0", _get_wrong_ans(mm_king), 1000)
	var res_k: Dictionary = mm_king.submit_answer("b0", _get_correct_ans(mm_king), 1200)
	_assert_true(not bool(res_k.get("counter_strike_triggered", false)), "Counter-Strike must NOT remove a King!")
	_assert_true(mm_king.board.get_piece("wk").alive, "White King MUST remain alive!")

	# 5) Tactician [Q] Swap, [W] Tempo Cut, [E] Clock Plunder
	var mm_tac := MatchManager.new()
	_setup_capture_duel(mm_tac, GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.BISHOP)
	var old_qid: String = str((mm_tac._pending_duel.get("question", {}) as Dictionary).get("id", ""))
	var swap_r: Dictionary = mm_tac.use_tactical_tool("a0", 0)
	_assert_true(bool(swap_r.get("ok", false)) and bool(swap_r.get("replace_question", false)), "Tactician [Q] Swap should replace question")
	var new_qid: String = str((mm_tac._pending_duel.get("question", {}) as Dictionary).get("id", ""))
	_assert_true(new_qid != old_qid, "Swap must yield a different question id")
	var tempo_r: Dictionary = mm_tac.use_tactical_tool("a0", 1)
	_assert_true(bool(tempo_r.get("ok", false)) and float(tempo_r.get("new_deadline", 0.0)) >= GameTypes.DOCTRINE_MIN_DUEL_SECONDS, "Tempo Cut must obey min 6s floor")
	var plunder_r: Dictionary = mm_tac.use_tactical_tool("a0", 2)
	_assert_true(bool(plunder_r.get("ok", false)), "Clock Plunder should activate")
	var b_clk_before: float = mm_tac.get_team_clock(GameTypes.Team.BRAVO)
	mm_tac.submit_answer("a0", _get_correct_ans(mm_tac), 900)
	mm_tac.submit_answer("b0", _get_wrong_ans(mm_tac), 1200)
	_assert_true(absf(mm_tac.get_team_clock(GameTypes.Team.BRAVO) - (b_clk_before - 12.0)) < 0.01, "Clock Plunder should steal 12s from loser")

	# 6) Opportunist [E] Silence blocks enemy seals
	var mm_sil := MatchManager.new()
	_setup_capture_duel(mm_sil, GameTypes.PieceRole.PAWN, GameTypes.PieceRole.ROOK)
	var sil_r: Dictionary = mm_sil.use_tactical_tool("a0", 2) # Silence
	_assert_true(bool(sil_r.get("ok", false)), "Silence should activate")
	var blocked_r: Dictionary = mm_sil.use_tactical_tool("b0", 0)
	_assert_true(not bool(blocked_r.get("ok", false)) and str(blocked_r.get("error", "")) == "silenced", "Silenced opponent must be blocked")

	# 7) Champion [Q] Gambit, [W] Escalate T3, [E] Domain Will
	var mm_cha := MatchManager.new()
	_setup_capture_duel(mm_cha, GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP)
	mm_cha.use_tactical_tool("a0", 0) # Gambit
	mm_cha.use_tactical_tool("a0", 2, "science") # Domain Will -> science
	var chosen_q: Dictionary = mm_cha._pending_duel.get("question", {})
	_assert_true(str(chosen_q.get("category", "")) == "science", "Domain Will should pick requested science category")
	var a_clk_pre: float = mm_cha.get_team_clock(GameTypes.Team.ALPHA)
	mm_cha.submit_answer("a0", _get_wrong_ans(mm_cha), 900)
	mm_cha.submit_answer("b0", _get_wrong_ans(mm_cha), 1200)
	_assert_true(absf(mm_cha.get_team_clock(GameTypes.Team.ALPHA) - (a_clk_pre - 30.0)) < 0.01, "Queen's Gambit wrong answer must deduct 30s")
