extends SceneTree
## Comprehensive v3.0.2 verification suite:
## - Strict FIDE pawn legality (NO straight capture, double push blocked when mid occupied, diagonal only on enemy/EP)
## - Strict FIDE piece legality (slider blocking, pin, castling check, bot strictly legal)
## - No false early threefold repetition draw after 3 consecutive Parries
## - Duel Reveal card (TurnRevealCard) opens after every capture duel with clash header, verdict,
##   correct answer text, both sides' answer texts/times/badges, and Devam Et [Space]
## - Rich Cevaplarım tab (no raw mc_/num_ IDs, no [OK]/[X], full prompt & answers, wrong-only filter)
## - Captured tray uses SVG TextureRect icons (no Unicode U+2654..U+265F glyphs anywhere in HUD)
## - Top-left bar has zero duplicate phase names and no left-edge clipping
## - Tactical tool charges are strictly 3/3 (never 9/9) and synced between HUD and QuestionModal

const MainSceneRes: PackedScene = preload("res://scenes/main.tscn")
const GameTypes := preload("res://scripts/core/game_types.gd")
const BoardState := preload("res://scripts/core/board_state.gd")
const ChessEngine := preload("res://scripts/core/chess_engine.gd")
const LocalBotAI := preload("res://scripts/core/local_bot_ai.gd")
const MatchManager := preload("res://scripts/core/match_manager.gd")
const QuestionBank := preload("res://scripts/core/question_bank.gd")
const MainMenuView := preload("res://scripts/ui/main_menu_view.gd")

var _failures: Array[String] = []


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: " + msg)


func _init() -> void:
	call_deferred("_run")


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


func _run() -> void:
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", "tr")
	root.size = Vector2i(1280, 720)

	_test_pawn_straight_capture_forbidden()
	_test_fide_legality_pins_sliders_and_no_early_parry_draw()
	_test_bot_only_returns_strictly_legal_moves()
	_test_version_is_v30_2()
	await _test_duel_reveal_rich_answers_and_hud_cleanliness()

	if _failures.is_empty():
		print("PASS: test_v30_2_fide_rules_and_reveal")
		quit(0)
	else:
		print("FAIL: test_v30_2_fide_rules_and_reveal (%d failures)" % _failures.size())
		quit(1)


func _test_pawn_straight_capture_forbidden() -> void:
	# 1) e4 White pawn directly facing e5 Black pawn -> e4->e5 MUST be illegal!
	var b := _make_empty_board()
	b.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b.add_piece("w_p_e", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(4, 3)) # e4
	b.add_piece("b_p_e", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(4, 4)) # e5
	b.side_to_move = GameTypes.Team.ALPHA

	var w_moves: Array[Dictionary] = ChessEngine.get_legal_moves_for_piece(b, "w_p_e")
	_assert(w_moves.is_empty(), "White pawn on e4 blocked by Black pawn on e5 must have 0 legal moves (got %d)" % w_moves.size())
	_assert(ChessEngine.find_legal_move(b, Vector2i(4, 3), Vector2i(4, 4), GameTypes.Team.ALPHA).is_empty(), "e4->e5 straight pawn capture must be rejected")

	# Black pawn on e5 also blocked by White pawn on e4
	b.side_to_move = GameTypes.Team.BRAVO
	_assert(ChessEngine.get_legal_moves_for_piece(b, "b_p_e").is_empty(), "Black pawn on e5 blocked by White pawn on e4 must have 0 legal moves")

	# Add Black pawns on d5 and f5 -> ONLY diagonal captures d5 & f5 allowed
	b.add_piece("b_p_d", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(3, 4)) # d5
	b.add_piece("b_p_f", GameTypes.Team.BRAVO, GameTypes.PieceRole.PAWN, Vector2i(5, 4)) # f5
	b.side_to_move = GameTypes.Team.ALPHA
	var cap_moves: Array[Dictionary] = ChessEngine.get_legal_moves_for_piece(b, "w_p_e")
	_assert(cap_moves.size() == 2, "White pawn on e4 facing e5 with enemies on d5/f5 must have exactly 2 diagonal captures (got %d)" % cap_moves.size())
	for mv: Dictionary in cap_moves:
		_assert(bool(mv.get("is_capture", false)), "Pawn diagonal move must be marked is_capture=true")
		_assert(mv["to"] in [Vector2i(3, 4), Vector2i(5, 4)], "Pawn capture target must be d5 or f5")

	# Empty diagonal square must NEVER be allowed
	b._pieces.erase("b_p_f")
	var one_cap: Array[Dictionary] = ChessEngine.get_legal_moves_for_piece(b, "w_p_e")
	_assert(one_cap.size() == 1 and one_cap[0]["to"] == Vector2i(3, 4), "Empty diagonal f5 must NOT be a legal pawn move")

	# 2) Double push e2->e4 forbidden when e3 occupied
	var b2 := _make_empty_board()
	b2.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b2.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b2.add_piece("w_p_e", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(4, 1)) # e2
	b2.add_piece("b_n_e", GameTypes.Team.BRAVO, GameTypes.PieceRole.KNIGHT, Vector2i(4, 2)) # e3 blocker
	_assert(ChessEngine.get_legal_moves_for_piece(b2, "w_p_e").is_empty(), "e2 pawn must NOT jump over blocker on e3 to e4")
	_assert(ChessEngine.find_legal_move(b2, Vector2i(4, 1), Vector2i(4, 3), GameTypes.Team.ALPHA).is_empty(), "e2->e4 double push must be illegal when e3 occupied")

	# Also strictly reject forged straight-capture move dict
	var forged := {
		"from": Vector2i(4, 3),
		"to": Vector2i(4, 4),
		"piece_id": "w_p_e",
		"role": GameTypes.PieceRole.PAWN,
		"team": GameTypes.Team.ALPHA,
		"is_capture": true,
	}
	_assert(not ChessEngine.is_move_strictly_legal(b, forged), "is_move_strictly_legal must reject forged straight pawn capture")


func _test_fide_legality_pins_sliders_and_no_early_parry_draw() -> void:
	# Slider blocking: Rook on a1 blocked by friendly pawn on a3 cannot reach a4..a8
	var b := _make_empty_board()
	b.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	b.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	b.add_piece("w_r", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(0, 0))
	b.add_piece("w_p", GameTypes.Team.ALPHA, GameTypes.PieceRole.PAWN, Vector2i(0, 2))
	var rook_moves: Array[Dictionary] = ChessEngine.get_legal_moves_for_piece(b, "w_r")
	for mv: Dictionary in rook_moves:
		if (mv["to"] as Vector2i).x == 0:
			_assert((mv["to"] as Vector2i).y < 2, "Rook on a1 must stop before friendly pawn on a3")

	# Absolute pin: Bishop on d2 pinned by Black Queen on a5 against White King on e1 cannot move
	var bp := _make_empty_board()
	bp.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	bp.add_piece("w_b", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(3, 1))
	bp.add_piece("b_q", GameTypes.Team.BRAVO, GameTypes.PieceRole.QUEEN, Vector2i(0, 4))
	bp.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(7, 7))
	for mv: Dictionary in ChessEngine.get_legal_moves_for_piece(bp, "w_b"):
		var t: Vector2i = mv["to"]
		_assert(t.x + t.y == 4, "Pinned bishop on d2 must remain on a5-e1 diagonal")

	# Castling blocked when transit square f1 is attacked
	var bc := _make_empty_board()
	bc.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	bc.add_piece("w_r_h", GameTypes.Team.ALPHA, GameTypes.PieceRole.ROOK, Vector2i(7, 0))
	bc.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	bc.add_piece("b_r", GameTypes.Team.BRAVO, GameTypes.PieceRole.ROOK, Vector2i(5, 6)) # attacks f1
	bc.castling_rights = {"K": true, "Q": false, "k": false, "q": false}
	_assert(ChessEngine.find_legal_move(bc, Vector2i(4, 0), Vector2i(6, 0), GameTypes.Team.ALPHA).is_empty(), "Castling O-O must be illegal when f1 is attacked")

	# 3 consecutive Parries MUST NOT trigger a false threefold-repetition draw!
	var bpar := _make_empty_board()
	bpar.add_piece("w_k", GameTypes.Team.ALPHA, GameTypes.PieceRole.KING, Vector2i(4, 0))
	bpar.add_piece("b_k", GameTypes.Team.BRAVO, GameTypes.PieceRole.KING, Vector2i(4, 7))
	bpar.add_piece("w_b", GameTypes.Team.ALPHA, GameTypes.PieceRole.BISHOP, Vector2i(2, 0))
	bpar.add_piece("b_n", GameTypes.Team.BRAVO, GameTypes.PieceRole.KNIGHT, Vector2i(4, 2))
	bpar.side_to_move = GameTypes.Team.ALPHA
	bpar.position_history[ChessEngine.compute_position_key(bpar)] = 1

	var cap_w: Dictionary = ChessEngine.find_legal_move(bpar, Vector2i(2, 0), Vector2i(4, 2), GameTypes.Team.ALPHA)
	_assert(not cap_w.is_empty(), "Setup bishop capture move exists")
	ChessEngine.apply_parry(bpar, cap_w)
	var cap_b: Dictionary = ChessEngine.find_legal_move(bpar, Vector2i(4, 2), Vector2i(2, 0), GameTypes.Team.BRAVO)
	ChessEngine.apply_parry(bpar, cap_b)
	var cap_w2: Dictionary = ChessEngine.find_legal_move(bpar, Vector2i(2, 0), Vector2i(4, 2), GameTypes.Team.ALPHA)
	var parry_res: Dictionary = ChessEngine.apply_parry(bpar, cap_w2)
	_assert(not str(parry_res.get("notation", "")).contains("(BLOK)"), "apply_parry notation must NOT append duplicate '(BLOK)' suffix")
	var end_check: Dictionary = ChessEngine.check_game_end_state(bpar)
	_assert(not bool(end_check.get("ended", false)), "3 Parries must NOT trigger false early threefold-repetition draw (got reason='%s')" % str(end_check.get("reason", "")))
	_assert(bpar.halfmove_clock == 0, "Parry must NOT increment halfmove_clock")


func _test_bot_only_returns_strictly_legal_moves() -> void:
	var b := BoardState.new()
	ChessEngine.setup_standard_position(b)
	var bot := LocalBotAI.new()
	for diff: int in [GameTypes.BotDifficulty.EASY, GameTypes.BotDifficulty.MEDIUM, GameTypes.BotDifficulty.MASTER]:
		var mv: Dictionary = bot.choose_chess_move(b, GameTypes.Team.ALPHA, diff)
		_assert(not mv.is_empty(), "Bot (diff=%d) must return a move" % diff)
		_assert(ChessEngine.is_move_strictly_legal(b, mv), "Bot (diff=%d) move must be strictly FIDE legal" % diff)


func _test_version_is_v30_2() -> void:
	var menu := MainMenuView.new()
	menu._ready()
	_assert(menu.get_version_text() == "v3.0.2", "MainMenuView version must be v3.0.2 (got '%s')" % menu.get_version_text())
	menu.free()


func _test_duel_reveal_rich_answers_and_hud_cleanliness() -> void:
	var scene: Node = MainSceneRes.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	scene.call("_on_role_confirmed", GameTypes.PieceRole.BISHOP)
	await process_frame
	await process_frame

	var mm = scene.get("_match_manager")
	var hud = scene.get("_hud")
	var qm = scene.get("_question_modal")
	var trc = scene.get("_turn_reveal_card")

	# 1) Tactical tools strictly 3/3 (NOT 9/9)
	var tt_state: Dictionary = mm.get_piece_tactical_tools_state("alpha_0")
	_assert(int(tt_state.get("remaining_charges", -1)) == 3, "Initial tactical tools remaining must be 3 (got %d)" % int(tt_state.get("remaining_charges", -1)))
	_assert(int(tt_state.get("max_charges", -1)) == 3, "Initial tactical tools max must be 3 (got %d)" % int(tt_state.get("max_charges", -1)))
	var charges_lbl: Label = hud.get("_tactical_charges_label")
	_assert(charges_lbl != null and charges_lbl.text == "3/3", "HUD tactical charges label must be '3/3' (got '%s')" % (charges_lbl.text if charges_lbl else ""))

	# 2) Captured tray uses SVG TextureRect icons (NO Unicode chess symbols)
	hud.call("update_grandmaster_clocks", 590.0, 600.0, GameTypes.Team.ALPHA, false, false, {
		GameTypes.Team.ALPHA: [{"role": GameTypes.PieceRole.PAWN}, {"role": GameTypes.PieceRole.KNIGHT}],
		GameTypes.Team.BRAVO: [{"role": GameTypes.PieceRole.PAWN}],
	}, 3)
	_assert(int(hud.call("get_captured_tray_icon_count", GameTypes.Team.ALPHA)) == 2, "Alpha captured tray must render 2 SVG TextureRect icons")
	_assert(int(hud.call("get_captured_tray_icon_count", GameTypes.Team.BRAVO)) == 1, "Bravo captured tray must render 1 SVG TextureRect icon")
	_assert_no_unicode_chess_glyphs(hud.get("_top_panel"))
	_assert_no_unicode_chess_glyphs(hud.get("_side_panel"))

	# 3) Top-left bar has zero clipping and zero duplicate phase text
	var turn_lbl: Label = hud.get("_turn_label")
	_assert(turn_lbl != null and turn_lbl.get_global_rect().position.x >= 10.0, "Top-left turn label must have >=10px left padding (got %.1f)" % (turn_lbl.get_global_rect().position.x if turn_lbl else -1.0))

	# 4) Play e4 d5 dxe5 -> Auction -> Duel -> verify QuestionModal, 3/3->2/3 sync, and Duel Reveal Card
	var r1: Dictionary = mm.submit_chess_move(mm.get_active_seat_id(), Vector2i(4, 1), Vector2i(4, 3))
	var r2: Dictionary = mm.submit_chess_move(mm.get_active_seat_id(), Vector2i(3, 6), Vector2i(3, 4))
	var r3: Dictionary = mm.submit_chess_move(mm.get_active_seat_id(), Vector2i(4, 3), Vector2i(3, 4))
	await process_frame
	_assert(int(mm.get_phase()) == MatchManager.TurnPhase.AUCTION, "dxe5 center capture must enter AUCTION (r1=%s, r2=%s, r3=%s, phase=%d)" % [str(r1), str(r2), str(r3), int(mm.get_phase())])
	var phase_lbl: Label = hud.get("_phase_label")
	_assert(phase_lbl != null and not phase_lbl.visible, "HUD _phase_label must be hidden in v3 mode to prevent duplicate phase text")
	var auc_turn_txt: String = str(hud.call("get_turn_label_text"))
	_assert(auc_turn_txt.count("Açık Artırma") == 1, "Top bar must show 'Açık Artırma' exactly once (got '%s')" % auc_turn_txt)

	# Submit auction bids -> enters QUESTION
	mm.submit_auction_bid(GameTypes.Team.ALPHA, 10)
	mm.submit_auction_bid(GameTypes.Team.BRAVO, 5)
	await process_frame
	_assert(int(mm.get_phase()) == MatchManager.TurnPhase.QUESTION, "After auction bids, phase must enter QUESTION")
	var duel_title: String = (qm.get("_title_label") as Label).text
	_assert(duel_title.contains("Taş Yeme Düellosu"), "QuestionModal title must say 'Taş Yeme Düellosu' (got '%s')" % duel_title)
	_assert(not duel_title.contains("Beyaz Kare"), "QuestionModal must NOT say legacy 'Beyaz Kare' (got '%s')" % duel_title)
	_assert(not (qm.get("_joker_row") as Control).visible, "Legacy Joker row must be hidden during v3 duel")
	_assert((qm.get("_tactical_tools_row") as Control).visible, "Unified tactical tools row must be visible during v3 duel")

	# Use +5s time tool (slot 1) -> syncs BOTH HUD and QuestionModal to 2/3!
	scene.call("_on_tactical_tool_requested", 1)
	await process_frame
	_assert((hud.get("_tactical_charges_label") as Label).text == "2/3", "After using 1 tool, HUD must show '2/3'")
	_assert((qm.get("_tactical_tools_count_lbl") as Label).text == "2/3", "After using 1 tool, QuestionModal must show '2/3'")

	# Submit answers for ALL seats (Alpha correct, Bravo wrong) -> opens TurnRevealCard!
	var pending: Dictionary = mm.get_pending_duel()
	var q_id: String = str((pending.get("question", {}) as Dictionary).get("id", ""))
	var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var is_mc: bool = (str(raw_q.get("type", "multiple_choice")) == "multiple_choice")
	var alpha_ans: Variant = int(raw_q.get("correct_index", 0)) if is_mc else float(raw_q.get("correct_value", 0.0))
	var bravo_ans: Variant = ((int(raw_q.get("correct_index", 0)) + 1) % 4) if is_mc else (float(raw_q.get("correct_value", 0.0)) + 999.0)
	for sid: String in mm.get_team_seat_ids(GameTypes.Team.ALPHA):
		mm.submit_answer(sid, alpha_ans, 2300)
	for sid: String in mm.get_team_seat_ids(GameTypes.Team.BRAVO):
		mm.submit_answer(sid, bravo_ans, 4100)
	await process_frame

	_assert(trc != null and trc.visible, "TurnRevealCard must open immediately after duel resolution")
	if trc != null:
		var verdict_lbl: Label = trc.get("_outcome_label")
		_assert(verdict_lbl != null and verdict_lbl.text.contains("TAŞ YENDİ"), "TurnRevealCard verdict should be 'TAŞ YENDİ!' when attacker wins (got '%s')" % (verdict_lbl.text if verdict_lbl else ""))
		var cor_lbl: Label = trc.get("_correct_answer_label")
		_assert(cor_lbl != null and cor_lbl.text.length() > 12, "TurnRevealCard must display full formatted correct answer text")
		var cont_btn: Button = trc.get("_continue_button")
		_assert(cont_btn != null and cont_btn.text.contains("Space"), "TurnRevealCard button should indicate [Space] shortcut (got '%s')" % (cont_btn.text if cont_btn else ""))
		scene.call("_on_reveal_continue_requested")
		await process_frame
		_assert(not trc.visible, "TurnRevealCard must close after Continue")

	# 5) End match and verify rich Cevaplarım tab has NO raw question IDs
	mm.request_surrender("alpha_0")
	await process_frame
	scene.call("_select_match_over_tab", 1)
	await process_frame
	var ans_texts: Array[String] = []
	_collect_label_texts(scene.get("_answers_list"), ans_texts)
	var joined: String = " | ".join(ans_texts)
	_assert(not joined.is_empty(), "Cevaplarım tab must render rich duel card(s)")
	_assert(not joined.contains("[OK]") and not joined.contains("[X]"), "Cevaplarım must NOT contain raw [OK]/[X] tags")
	_assert(not joined.contains(q_id), "Cevaplarım must NOT leak raw question_id '%s'" % q_id)
	_assert(joined.contains("Hamle"), "Cevaplarım card must show move number ('Hamle ...')")
	_assert(joined.contains("Rakip:"), "Cevaplarım card must show opponent answer ('Rakip: ...')")

	scene.queue_free()
	await process_frame


func _assert_no_unicode_chess_glyphs(node: Node) -> void:
	if node == null:
		return
	if node is Label:
		var t: String = (node as Label).text
		for i: int in range(t.length()):
			var code: int = t.unicode_at(i)
			_assert(not (code >= 0x2654 and code <= 0x265F), "HUD label must NOT contain Unicode chess glyph U+%04X (text='%s')" % [code, t])
	for ch in node.get_children():
		_assert_no_unicode_chess_glyphs(ch)


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node == null:
		return
	if node is Label:
		out.append((node as Label).text)
	for ch in node.get_children():
		_collect_label_texts(ch, out)
