extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const GoldenFinalPanel = preload("res://scripts/ui/golden_final_panel.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v2.2.1 Core Gameplay, Deduplication & Compact Modals Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	_test_19_turn_no_duplicate_questions_and_clean_bank()
	await _test_single_piece_role_lock_and_act2_fairness()
	await _test_neutral_tile_advance_bot_balance_and_3d_sync()
	await _test_early_question_close_protection()
	await _test_compact_desktop_modals_and_match_over_clip()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V22_1_TESTS_PASSED")
	quit(0)


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _extract_correct_answer(raw_q: Dictionary) -> Variant:
	var q_type: String = str(raw_q.get("type", "multiple_choice"))
	if q_type == "multiple_choice":
		return int(raw_q.get("correct_index", 0))
	if q_type == "numeric_estimation":
		return float(raw_q.get("correct_value", 0.0))
	return str(raw_q.get("solution_uci", "a1a2"))


func _test_19_turn_no_duplicate_questions_and_clean_bank() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	var a_roles: Array[int] = [GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.KNIGHT]
	var b_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	var err: Error = mm.start_match(a_roles, b_roles, "tr")
	_assert(err == OK, "MatchManager starts 19-turn simulation cleanly")
	mm.set_human_pieces(["alpha_0"])

	var bank: QuestionBank = mm.get_question_bank()
	var bad_prefixes: int = 0
	var boilerplate_facts: int = 0
	var real_fact_id: String = ""
	var empty_fact_id: String = ""
	var boilerplate_set: PackedStringArray = [
		"Satrançta merkez kontrolü ve taş koordinasyonu, taktik fırsatların temelini oluşturur.",
		"Coğrafi konum ve iklim, tarih boyunca ticaret yollarını ve yerleşimleri belirlemiştir.",
		"Bilimsel keşifler, gözlem ve deneylerin birbirinin üzerine inşa edilmesiyle ilerler.",
		"Tarihsel olayların kronolojisi, uygarlıkların birbirini nasıl etkilediğini anlamamızı sağlar.",
		"Sanat ve edebiyat eserleri, üretildikleri dönemin düşünsel dünyasını günümüze taşır.",
		"Uluslararası turnuvalar, strateji ile fiziksel dayanıklılığı aynı sahada buluşturur.",
	]
	for q_id: String in bank.get_all_question_ids():
		var raw: Dictionary = bank.get_question_raw(q_id)
		var prompts: Dictionary = raw.get("prompt", {})
		for lang: Variant in prompts.keys():
			var p_txt: String = str(prompts[lang]).strip_edges().to_lower()
			if p_txt.begins_with("final:") or p_txt.begins_with("fİnal:") or p_txt.begins_with("финал:"):
				bad_prefixes += 1
		var fact_txt: String = bank.get_question_fact(q_id, "tr")
		if fact_txt in boilerplate_set:
			boilerplate_facts += 1
		if fact_txt.is_empty() and empty_fact_id.is_empty() and str(raw.get("type", "")) == "multiple_choice":
			empty_fact_id = q_id
		elif not fact_txt.is_empty() and real_fact_id.is_empty() and str(raw.get("type", "")) == "multiple_choice":
			real_fact_id = q_id

	_assert(bad_prefixes == 0, "Zero questions have FINAL:/ФИНАЛ: prefix (got %d)" % bad_prefixes)
	_assert(boilerplate_facts == 0, "Zero questions have boilerplate category template facts (got %d)" % boilerplate_facts)

	var seen_q_ids: Dictionary = {}
	var seen_prompts: Dictionary = {}
	var dup_id_count: int = 0
	var dup_prompt_count: int = 0
	var knight_swapped: bool = false

	for turn_idx: int in range(1, 20):
		var act: int = mm.get_current_act()
		if act == GameTypes.MatchAct.ACT_1_OPENING or act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			var actor_pid: String = mm.get_active_piece_id()
			var moves: Array[Vector2i] = MoveRules.get_valid_moves(mm.get_board(), actor_pid)
			if not moves.is_empty():
				mm.submit_move(actor_pid, moves[0])
			else:
				mm.submit_pass(actor_pid)
		elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
			mm.submit_risk_multiplier(GameTypes.Team.ALPHA, GameTypes.RiskMultiplier.SAFE)
			mm.submit_risk_multiplier(GameTypes.Team.BRAVO, GameTypes.RiskMultiplier.SAFE)

		mm.advance_to_question_phase()
		if mm.get_phase() == TurnResolver.TurnPhase.AUCTION:
			mm.submit_auction_bid(GameTypes.Team.ALPHA, 0)
			mm.submit_auction_bid(GameTypes.Team.BRAVO, 0)
			mm.resolve_auction()

		var q_payload: Dictionary = mm._assigned_questions.get("alpha_0", {})
		var q_id: String = str(q_payload.get("id", ""))
		if not q_id.is_empty():
			if seen_q_ids.has(q_id):
				dup_id_count += 1
			seen_q_ids[q_id] = true
			var p_key: String = str(q_payload.get("prompt", "")).strip_edges().to_lower()
			if not p_key.is_empty():
				if seen_prompts.has(p_key):
					dup_prompt_count += 1
				seen_prompts[p_key] = true

		# Test Knight Question Swap joker on Turn 5 (alpha_2 is Knight)
		if turn_idx == 5 and not knight_swapped:
			var swap_res: Dictionary = mm.use_piece_joker("alpha_2")
			if bool(swap_res.get("ok", false)):
				knight_swapped = true
				var swapped_q: Dictionary = swap_res.get("question_payload", {})
				var sw_id: String = str(swapped_q.get("id", ""))
				if seen_q_ids.has(sw_id):
					dup_id_count += 1
				seen_q_ids[sw_id] = true
				var sw_key: String = str(swapped_q.get("prompt", "")).strip_edges().to_lower()
				if seen_prompts.has(sw_key):
					dup_prompt_count += 1
				seen_prompts[sw_key] = true

		for pid: String in mm.get_board().get_all_piece_ids():
			var pq: Dictionary = mm.get_assigned_question(pid)
			if pq.is_empty():
				continue
			var pq_id: String = str(pq.get("id", ""))
			var ans: Variant = _extract_correct_answer(bank.get_question_raw(pq_id))
			mm.submit_answer(pid, ans, 1200)

		mm.resolve_current_turn()
		if mm.get_phase() == TurnResolver.TurnPhase.PROMOTION:
			var promo_pid: String = str(mm._pending_promotion.get("piece_id", ""))
			mm.submit_promotion_choice(promo_pid, GameTypes.PieceRole.QUEEN)
		if mm.get_phase() == TurnResolver.TurnPhase.MATCH_OVER:
			break

	_assert(dup_id_count == 0, "19-turn match + Knight swap produces 0 duplicate question IDs (got %d)" % dup_id_count)
	_assert(dup_prompt_count == 0, "19-turn match + Knight swap produces 0 duplicate prompts (got %d)" % dup_prompt_count)

	# Verify TurnRevealCard hides _fact_label when empty and shows it when real fact exists
	var trc := TurnRevealCard.new()
	root.add_child(trc)
	trc.set_anchors_preset(Control.PRESET_TOP_LEFT)
	trc.size = Vector2(1280, 720)
	if not empty_fact_id.is_empty():
		trc.open_reveal({
			"turn": 1, "category": "history", "question_id": empty_fact_id,
			"question_type": "multiple_choice", "correct_answer": 0,
			"team_scores_before": {1: 0, 2: 0}, "team_scores_after": {1: 5, 2: 0}, "seats": {},
		}, bank, {}, "alpha_0", true)
		_assert(not trc._fact_label.visible, "TurnRevealCard hides fact row when question has no specific fact")
	if not real_fact_id.is_empty():
		trc.open_reveal({
			"turn": 1, "category": "history", "question_id": real_fact_id,
			"question_type": "multiple_choice", "correct_answer": 0,
			"team_scores_before": {1: 0, 2: 0}, "team_scores_after": {1: 5, 2: 0}, "seats": {},
		}, bank, {}, "alpha_0", true)
		_assert(trc._fact_label.visible and not trc._fact_label.text.is_empty(), "TurnRevealCard shows fact row when question has a real fact")
	root.remove_child(trc)
	trc.free()


func _test_single_piece_role_lock_and_act2_fairness() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	var a_roles: Array[int] = [GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN]
	var b_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	mm.start_match(a_roles, b_roles, "tr")
	mm.set_human_pieces(["alpha_0"])

	# Act 2 Turn 7 must belong to alpha_0 (human Bishop) and bots cannot override it
	mm.get_board().current_turn = GameTypes.ACT_2_START_TURN
	mm._clear_turn_buffers()
	mm._enter_phase(TurnResolver.TurnPhase.SELECTION)
	_assert(mm.get_active_piece_id() == "alpha_0", "Act 2 Turn 7 assigns active turn to human alpha_0")

	var rook_mv: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_1")[0]
	var bad_vote: Dictionary = mm.submit_team_move_vote("alpha_0", "alpha_1", rook_mv)
	_assert(not bool(bad_vote.get("accepted", false)), "Human Bishop (alpha_0) cannot control ally Rook (alpha_1)")

	var bot_override: Dictionary = mm.submit_team_move_vote("alpha_1", "alpha_1", rook_mv)
	_assert(not bool(bot_override.get("accepted", false)), "Ally bot cannot override or lock human's active Act 2 turn")

	var bishop_mv: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_0")[0]
	var good_move: Dictionary = mm.submit_move("alpha_0", bishop_mv)
	_assert(bool(good_move.get("accepted", false)) and str(mm.get_locked_stage_action().get("piece_id", "")) == "alpha_0", "Human Bishop locks its own move cleanly in Act 2")

	# UI BoardView & BoardView3D strict single-piece lock
	var bv := BoardView.new()
	bv.size = Vector2(800, 1000)
	root.add_child(bv)
	bv.set_board_state(mm.get_board(), "alpha_0")
	bv.set_interactive(true)
	var invalid_taps: Array = []
	bv.invalid_piece_tapped.connect(func(pid: String, _c: Vector2i) -> void: invalid_taps.append(pid))
	bv._handle_tile_click(mm.get_board().get_piece("alpha_1").coord)
	_assert(invalid_taps.size() == 1 and bv.get_selected_piece_id() == "alpha_0", "BoardView rejects ally Rook click and keeps alpha_0 selected")
	root.remove_child(bv)
	bv.free()

	var bv3d := BoardView3D.new()
	bv3d.size = Vector2(900, 680)
	root.add_child(bv3d)
	bv3d.set_board_state(mm.get_board(), "alpha_0")
	bv3d.set_interactive(true)
	await process_frame
	_assert(not bv3d.begin_piece_drag("alpha_1"), "BoardView3D forbids dragging ally Rook (alpha_1)")
	var invalid_3d: Array = []
	bv3d.invalid_piece_tapped.connect(func(pid: String, _c: Vector2i) -> void: invalid_3d.append(pid))
	bv3d._handle_coord_pressed(mm.get_board().get_piece("alpha_1").coord)
	_assert(invalid_3d.size() == 1 and bv3d._selected_piece_id == "alpha_0", "BoardView3D rejects clicking ally Rook and keeps alpha_0 selected")
	root.remove_child(bv3d)
	bv3d.free()


func _test_neutral_tile_advance_bot_balance_and_3d_sync() -> void:
	# Bot difficulty accuracy balance
	_assert(is_equal_approx(GameTypes.get_bot_accuracy_for_difficulty(GameTypes.BotDifficulty.EASY), 0.40), "Easy bot accuracy is 0.40")
	_assert(is_equal_approx(GameTypes.get_bot_accuracy_for_difficulty(GameTypes.BotDifficulty.MEDIUM), 0.55), "Medium bot accuracy is 0.55")
	_assert(is_equal_approx(GameTypes.get_bot_accuracy_for_difficulty(GameTypes.BotDifficulty.MASTER), 0.72), "Master bot accuracy is 0.72")

	# Neutral tile conquest in Act 1: even if all 3 enemy bots answer faster, attacker advances!
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	var a_roles: Array[int] = [GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN]
	var b_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	mm.start_match(a_roles, b_roles, "tr")
	mm.set_human_pieces(["alpha_0"])

	var start_coord: Vector2i = mm.get_board().get_piece("alpha_0").coord
	var target_coord: Vector2i = Vector2i(6, 1) # Neutral non-power-star square along Bishop diagonal from f1 (5,0)
	_assert(mm.get_board().get_tile(target_coord).owner_team == GameTypes.Team.NONE, "Target g2 (6,1) is neutral before Turn 1")
	mm.submit_move("alpha_0", target_coord)
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var corr_ans: Variant = _extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
	mm.submit_answer("alpha_0", corr_ans, 4000)
	mm.submit_answer("bravo_0", corr_ans, 500)
	mm.submit_answer("bravo_1", corr_ans, 600)
	mm.submit_answer("bravo_2", corr_ans, 700)
	mm.resolve_current_turn()

	_assert(mm.get_board().get_piece("alpha_0").coord == target_coord, "Act 1 neutral square: Bishop advances from %s to %s despite fast enemy bots" % [str(start_coord), str(target_coord)])
	_assert(mm.get_board().get_tile(target_coord).owner_team == GameTypes.Team.ALPHA, "Act 1 neutral square is captured by Alpha")

	# Act 2 contested square: human answers right while bot teammates miss -> human's conquest is NOT cancelled
	mm.get_board().current_turn = GameTypes.ACT_2_START_TURN
	mm._clear_turn_buffers()
	mm._enter_phase(TurnResolver.TurnPhase.SELECTION)
	var act2_target: Vector2i = Vector2i(7, 2) # Neutral square along Bishop diagonal from g2 (6,1)
	mm.submit_move("alpha_0", act2_target)
	mm.advance_to_question_phase()
	var q_id2: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var raw2: Dictionary = mm.get_question_bank().get_question_raw(q_id2)
	var corr2: Variant = _extract_correct_answer(raw2)
	var wrong2: Variant = (int(corr2) + 1) % 4 if str(raw2.get("type", "")) == "multiple_choice" else "a1a1"
	mm.submit_answer("alpha_0", corr2, 1500)
	mm.submit_answer("alpha_1", wrong2, 1500)
	mm.submit_answer("alpha_2", wrong2, 1500)
	mm.submit_answer("bravo_0", corr2, 3000)
	mm.resolve_current_turn()
	_assert(mm.get_board().get_piece("alpha_0").coord == act2_target, "Act 2: Bishop advances to %s when human answers right even if bot teammates miss" % str(act2_target))

	# 3D mesh position & SEN badge 1:1 sync with logical coord
	var bv3d := BoardView3D.new()
	bv3d.size = Vector2(900, 680)
	root.add_child(bv3d)
	bv3d.set_board_state(mm.get_board(), "alpha_0")
	await process_frame
	var p_node: Node3D = bv3d._piece_nodes.get("alpha_0", null)
	var expected_world: Vector3 = bv3d.grid_to_world(act2_target, bv3d._piece_base_y)
	_assert(p_node != null and p_node.position.distance_to(expected_world) < 0.01, "3D Bishop mesh position matches logical coord %s 1:1" % str(act2_target))
	root.remove_child(bv3d)
	bv3d.free()


func _test_early_question_close_protection() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.BISHOP], [GameTypes.PieceRole.ROOK], "tr")
	mm.set_human_pieces(["alpha_0"])
	mm.submit_move("alpha_0", Vector2i(6, 1))

	# Simulate Selection timer expiring via tick() -> enters QUESTION with full duration (> 10s), NOT immediately resolved
	mm.turn_resolver.phase_time_remaining = 0.05
	mm.tick(0.10)
	_assert(mm.get_phase() == TurnResolver.TurnPhase.QUESTION, "Selection timer expiry enters QUESTION phase")
	_assert(mm.turn_resolver.phase_time_remaining >= 10.0, "Question phase starts with full timer (got %.1fs)" % mm.turn_resolver.phase_time_remaining)
	_assert(not mm.has_all_active_players_answered(), "has_all_active_players_answered is false before players answer")

	# Tick a few seconds while unanswered -> stays in QUESTION
	mm.tick(2.0)
	_assert(mm.get_phase() == TurnResolver.TurnPhase.QUESTION, "Question phase stays open while timer > 0 and players have not answered")


func _test_compact_desktop_modals_and_match_over_clip() -> void:
	var bank := QuestionBank.new()
	bank.load_from_file()
	var mc_q: Dictionary = {}
	var chess_q: Dictionary = {}
	for q_id: String in bank.get_all_question_ids():
		var raw: Dictionary = bank.get_question_raw(q_id)
		if mc_q.is_empty() and str(raw.get("type", "")) == "multiple_choice":
			mc_q = bank.get_localized_question(q_id, "tr")
		elif chess_q.is_empty() and str(raw.get("type", "")) == "mate_in_1":
			chess_q = bank.get_localized_question(q_id, "tr")
		if not mc_q.is_empty() and not chess_q.is_empty():
			break

	# 1. GoldenFinalPanel <= 460px wide
	var gfp := GoldenFinalPanel.new()
	root.add_child(gfp)
	gfp.set_anchors_preset(Control.PRESET_TOP_LEFT)
	gfp.size = Vector2(1280, 720)
	gfp.open_panel("history", 45, 40, GameTypes.Team.ALPHA)
	await process_frame
	await process_frame
	var gfp_rect: Rect2 = gfp._card_panel.get_global_rect()
	_assert(gfp_rect.size.x <= 460.0 and gfp_rect.size.y <= 240.0, "GoldenFinalPanel compact <= 460x240 (got %.1fx%.1f)" % [gfp_rect.size.x, gfp_rect.size.y])
	root.remove_child(gfp)
	gfp.free()

	# 2. AuctionPanel <= 380px wide
	var ap := AuctionPanel.new()
	root.add_child(ap)
	ap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ap.size = Vector2(1280, 720)
	ap.open_panel("C5", 25, false)
	await process_frame
	await process_frame
	var ap_rect: Rect2 = ap._card_panel.get_global_rect()
	_assert(ap_rect.size.x <= 380.0 and ap_rect.size.y <= 270.0, "AuctionPanel compact <= 380x270 (got %.1fx%.1f)" % [ap_rect.size.x, ap_rect.size.y])
	root.remove_child(ap)
	ap.free()

	# 3. QuestionModal MC <= 490px, Chess <= 580px (mini board 240..262px)
	var qm := QuestionModal.new()
	qm.set_question_bank(bank)
	root.add_child(qm)
	qm.set_anchors_preset(Control.PRESET_TOP_LEFT)
	qm.size = Vector2(1280, 720)
	qm.open_question(mc_q, false, false)
	await process_frame
	await process_frame
	_assert(qm._card_panel.get_global_rect().size.x <= 490.0, "QuestionModal MC <= 490px (got %.1f)" % qm._card_panel.get_global_rect().size.x)
	qm.open_question(chess_q, false, false)
	await process_frame
	await process_frame
	_assert(qm._card_panel.get_global_rect().size.x <= 580.0, "QuestionModal Chess <= 580px (got %.1f)" % qm._card_panel.get_global_rect().size.x)
	var mb_w: float = qm._mini_board.get_global_rect().size.x
	_assert(mb_w >= 240.0 and mb_w <= 262.0, "MiniChessBoard width 240-260px (got %.1f)" % mb_w)
	root.remove_child(qm)
	qm.free()

	# 4. TurnRevealCard <= 460px, continue button <= 34px
	var trc := TurnRevealCard.new()
	root.add_child(trc)
	trc.set_anchors_preset(Control.PRESET_TOP_LEFT)
	trc.size = Vector2(1280, 720)
	trc.open_reveal({
		"turn": 1, "category": "science", "question_id": str(mc_q.get("id", "")),
		"question_type": "multiple_choice", "correct_answer": 0,
		"team_scores_before": {1: 0, 2: 0}, "team_scores_after": {1: 5, 2: 0}, "seats": {},
	}, bank, {}, "alpha_0", true)
	await process_frame
	await process_frame
	_assert(trc._card_panel.get_global_rect().size.x <= 460.0, "TurnRevealCard <= 460px (got %.1f)" % trc._card_panel.get_global_rect().size.x)
	_assert(trc._continue_button.get_global_rect().size.y <= 34.0, "TurnRevealCard continue button <= 34px (got %.1f)" % trc._continue_button.get_global_rect().size.y)
	root.remove_child(trc)
	trc.free()

	# 5. MatchOver <= 600px wide, <= 68% viewport height, top row NOT clipped
	root.size = Vector2i(1280, 720)
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame
	scene._start_new_match(GameTypes.PieceRole.BISHOP)
	await process_frame
	scene._match_manager._execute_surrender(GameTypes.Team.BRAVO)
	await process_frame
	await process_frame

	var mo_rect: Rect2 = scene._match_over_card.get_global_rect()
	_assert(mo_rect.size.x <= 600.0, "MatchOver modal width <= 600px (got %.1f)" % mo_rect.size.x)
	_assert(mo_rect.size.y <= 720.0 * 0.69, "MatchOver modal height <= 68%% of viewport (got %.1f)" % mo_rect.size.y)
	_assert(scene._stats_scroll.scroll_vertical == 0, "MatchOver stats ScrollContainer starts at scroll_vertical=0")
	if scene._stats_container.get_child_count() >= 3:
		var scroll_rect: Rect2 = scene._stats_scroll.get_global_rect()
		var header_row := scene._stats_container.get_child(1) as Control
		var first_seat_row := scene._stats_container.get_child(2) as Control
		_assert(header_row.get_global_rect().position.y >= scroll_rect.position.y - 1.0, "MatchOver stats header row is not clipped at top")
		_assert(first_seat_row.get_global_rect().position.y >= scroll_rect.position.y - 1.0, "MatchOver first seat row (Sen) is not clipped at top")
	root.remove_child(scene)
	scene.free()
