extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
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
	print("=== LoreConquest v2.2 Turn Sync, Compact Modals & Jokers Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	await _test_act1_to_act2_turn_lock_and_valid_moves()
	await _test_3d_drag_cancel_and_piece_visibility()
	await _test_hud_left_margin_and_compact_modals()
	_test_five_signature_jokers()
	_test_question_mix_profiles()
	await _test_hot_streak_speed_bonus_and_teammate_hints()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V22_TESTS_PASSED")
	quit(0)


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")

	var menu := MainMenuView.new()
	root.add_child(menu)
	await process_frame
	_assert(menu.get_version_text() == "v2.3.2", "MainMenuView version label is v2.3.2")
	root.remove_child(menu)
	menu.free()


func _test_act1_to_act2_turn_lock_and_valid_moves() -> void:
	root.size = Vector2i(1280, 720)
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame

	# Start local 1v1 match
	scene._selected_match_settings = GameTypes.sanitize_match_settings({
		"team_size": 1,
		"match_length": GameTypes.MatchLengthPreset.STANDARD_19,
	})
	scene._start_new_match(GameTypes.PieceRole.BISHOP)
	await process_frame

	# Simulate human locking a move in Turn 1, then transitioning to Turn 7 (Act 2 Alpha turn)
	scene._human_acted_this_phase = true
	scene._status_key = "BOARD_MOVE_LOCKED"
	scene._match_manager.get_board().current_turn = GameTypes.ACT_2_START_TURN # Turn 7 (Alpha in Act 2)
	scene._match_manager._clear_turn_buffers()
	scene._match_manager._enter_phase(TurnResolver.TurnPhase.SELECTION)
	await process_frame

	_assert(not scene._human_acted_this_phase, "1v1 Act 2 Alpha turn resets _human_acted_this_phase (not stuck locked)")
	_assert(scene._status_key != "BOARD_MOVE_LOCKED", "1v1 Act 2 Alpha turn clears BOARD_MOVE_LOCKED status (got '%s')" % scene._status_key)
	_assert(not scene._board_view.get_valid_moves().is_empty(), "1v1 Act 2 Alpha turn shows green valid moves on 2D board")
	_assert(scene._board_view_3d.has_visible_valid_moves(), "1v1 Act 2 Alpha turn shows green valid moves on 3D board")

	# Now transition to Turn 8 (Bravo opponent turn in Act 2)
	scene._match_manager.get_board().current_turn = GameTypes.ACT_2_START_TURN + 1
	scene._match_manager._clear_turn_buffers()
	scene._match_manager._enter_phase(TurnResolver.TurnPhase.SELECTION)
	await process_frame

	_assert(scene._board_view.get_valid_moves().is_empty(), "Opponent turn clears valid moves on 2D board")
	_assert(not scene._board_view_3d.has_visible_valid_moves(), "Opponent turn clears valid moves on 3D board")
	_assert(scene._status_key == "STAGE_WAIT_OPPONENT_TEAM", "Opponent turn sets wait status")

	# Resolution overlay also clears valid moves
	scene._clear_selection_board_overlays("PHASE_RESOLUTION")
	_assert(not scene._board_view_3d.has_visible_valid_moves(), "Resolution clears valid moves on 3D board")

	root.remove_child(scene)
	scene.free()


func _test_3d_drag_cancel_and_piece_visibility() -> void:
	var bv3d := BoardView3D.new()
	root.add_child(bv3d)
	bv3d.size = Vector2(900, 680)
	var board := BoardState.new()
	var a_roles: Array[int] = [GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.QUEEN]
	var b_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	board.setup_default_board(a_roles, b_roles)
	bv3d.set_board_state(board, "alpha_0")
	var valid: Array[Vector2i] = [Vector2i(1, 1), Vector2i(2, 2)]
	bv3d.set_valid_moves(valid)
	bv3d.set_interactive(true)
	await process_frame

	var started: bool = bv3d.begin_piece_drag("alpha_0")
	_assert(started and bv3d.is_piece_dragging(), "3D drag starts for Bishop piece")
	bv3d.update_piece_drag_world(bv3d.grid_to_world(Vector2i(2, 2), 0.0), Vector2i(2, 2))

	# Simulate phase change disabling interaction mid-drag
	bv3d.set_interactive(false)
	await process_frame

	_assert(not bv3d.is_piece_dragging(), "set_interactive(false) cancels active 3D drag cleanly")
	var p_node: Node3D = bv3d._piece_nodes.get("alpha_0", null)
	var piece_obj: BoardState.PieceState = board.get_piece("alpha_0")
	var expected_pos: Vector3 = bv3d.grid_to_world(piece_obj.coord, bv3d._piece_base_y)
	_assert(p_node != null and p_node.visible, "3D Bishop piece remains visible after drag cancellation")
	_assert(p_node != null and p_node.position.distance_to(expected_pos) < 0.01, "3D Bishop piece snaps back to exact board square (pos=%s, expected=%s)" % [str(p_node.position), str(expected_pos)])

	root.remove_child(bv3d)
	bv3d.free()


func _test_hud_left_margin_and_compact_modals() -> void:
	root.size = Vector2i(1280, 720)
	var scene := MainScene.new()
	root.add_child(scene)
	scene.set_anchors_preset(Control.PRESET_TOP_LEFT)
	scene.size = Vector2(1280, 720)
	await process_frame
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	await process_frame
	await process_frame

	var turn_rect: Rect2 = scene._hud._turn_label.get_global_rect()
	_assert(turn_rect.position.x >= 8.0, "Top-left Act/Turn label is not clipped on left edge (x=%.1f)" % turn_rect.position.x)

	# Compact Match Over modal: <= 680px wide, <= 70% of 720 (504px) tall, 4 buttons single row <= 36px
	scene._cached_match_over_stats = {
		"seats": {
			"alpha_0": {
				"team": GameTypes.Team.ALPHA,
				"role": GameTypes.PieceRole.KNIGHT,
				"name": "Player",
				"score": 50,
				"correct": 4,
				"answered": 5,
				"answer_history": [],
			}
		}
	}
	scene._match_over_overlay.visible = true
	scene._return_lobby_button.visible = true
	scene._update_match_over_card_width()
	await process_frame
	await process_frame

	var mo_rect: Rect2 = scene._match_over_card.get_global_rect()
	_assert(mo_rect.size.x <= 682.0, "MatchOver modal width <= 680px (got %.1f)" % mo_rect.size.x)
	_assert(mo_rect.size.y <= 720.0 * 0.71, "MatchOver modal height <= 70%% of viewport (got %.1f)" % mo_rect.size.y)
	var btn_h: float = scene._play_again_button.get_global_rect().size.y
	_assert(btn_h <= 36.5, "MatchOver action buttons are slim <= 36px (got %.1f)" % btn_h)

	root.remove_child(scene)
	scene.free()

	# AuctionPanel: <= 420px wide, <= 300px tall
	var ap := AuctionPanel.new()
	root.add_child(ap)
	ap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ap.size = Vector2(1280, 720)
	ap.open_panel("C5", 30, false)
	await process_frame
	await process_frame
	var ap_rect: Rect2 = ap._card_panel.get_global_rect()
	_assert(ap_rect.size.x <= 422.0 and ap_rect.size.y <= 305.0, "AuctionPanel compact <= 420x300 (got %.1fx%.1f)" % [ap_rect.size.x, ap_rect.size.y])
	root.remove_child(ap)
	ap.free()

	# TurnRevealCard: <= 540px wide, continue button <= 38px, fact visible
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

	var trc := TurnRevealCard.new()
	root.add_child(trc)
	trc.set_anchors_preset(Control.PRESET_TOP_LEFT)
	trc.size = Vector2(1280, 720)
	var fact_q_id: String = str(mc_q.get("id", ""))
	for cand_id: String in bank.get_all_question_ids():
		if not bank.get_question_fact(cand_id, "tr").is_empty():
			fact_q_id = cand_id
			break
	trc.open_reveal({
		"turn": 1,
		"category": str(mc_q.get("category", "science")),
		"question_id": fact_q_id,
		"question_type": "multiple_choice",
		"correct_answer": 0,
		"captured_by_team": GameTypes.Team.ALPHA,
		"target_coord": [3, 4],
		"team_scores_before": {GameTypes.Team.ALPHA: 0, GameTypes.Team.BRAVO: 0},
		"team_scores_after": {GameTypes.Team.ALPHA: 10, GameTypes.Team.BRAVO: 0},
		"seats": {},
	}, bank, {}, "alpha_0", true)
	await process_frame
	await process_frame
	var trc_rect: Rect2 = trc._card_panel.get_global_rect()
	_assert(trc_rect.size.x <= 542.0, "TurnRevealCard width <= 540px (got %.1f)" % trc_rect.size.x)
	_assert(trc._continue_button.get_global_rect().size.y <= 38.0, "TurnRevealCard continue button <= 38px")
	_assert(trc._fact_label.visible, "TurnRevealCard fact label is visible")
	root.remove_child(trc)
	trc.free()

	# QuestionModal MC <= 580px, Chess <= 660px with 280-300px board
	var qm := QuestionModal.new()
	qm.set_question_bank(bank)
	root.add_child(qm)
	qm.set_anchors_preset(Control.PRESET_TOP_LEFT)
	qm.size = Vector2(1280, 720)
	qm.open_question(mc_q, false, false)
	await process_frame
	await process_frame
	_assert(qm._card_panel.get_global_rect().size.x <= 582.0, "MC QuestionModal width <= 580px (got %.1f)" % qm._card_panel.get_global_rect().size.x)

	qm.open_question(chess_q, false, false)
	await process_frame
	await process_frame
	var ch_rect: Rect2 = qm._card_panel.get_global_rect()
	var mb_rect: Rect2 = qm._mini_board.get_global_rect()
	_assert(ch_rect.size.x <= 662.0, "Chess QuestionModal width <= 660px (got %.1f)" % ch_rect.size.x)
	_assert(mb_rect.size.x >= 240.0 and mb_rect.size.x <= 262.0, "MiniChessBoard width in 240-260px (got %.1f)" % mb_rect.size.x)
	root.remove_child(qm)
	qm.free()


func _test_five_signature_jokers() -> void:
	var bank := QuestionBank.new()
	_assert(bank.load_from_file() == OK, "QuestionBank loads for joker tests")

	# Find sample MC, Chess, Numeric questions
	var mc_id: String = ""
	var chess_id: String = ""
	var num_id: String = ""
	for q_id: String in bank.get_all_question_ids():
		var q: Dictionary = bank.get_question_raw(q_id)
		var qt: String = str(q.get("type", ""))
		if mc_id.is_empty() and qt == "multiple_choice":
			mc_id = q_id
		elif chess_id.is_empty() and qt == "mate_in_1":
			chess_id = q_id
		elif num_id.is_empty() and qt == "numeric_estimation":
			num_id = q_id
		if not mc_id.is_empty() and not chess_id.is_empty() and not num_id.is_empty():
			break

	# 1. Bishop: 50:50 + Chess Hint + Numeric Range
	var b_mc: Dictionary = bank.apply_bishop_insight(mc_id)
	var b_ch: Dictionary = bank.apply_bishop_insight(chess_id)
	var b_num: Dictionary = bank.apply_bishop_insight(num_id)
	_assert(bool(b_mc.get("ok", false)) and (b_mc.get("eliminated_indices", []) as Array).size() == 2, "Bishop 50:50 eliminates 2 wrong options on MC")
	_assert(bool(b_ch.get("ok", false)) and str(b_ch.get("hint_from_square", "")).length() == 2, "Bishop Sharp Eye highlights start square on chess puzzle")
	_assert(bool(b_num.get("ok", false)) and (b_num.get("hint_range", []) as Array).size() == 2, "Bishop Sharp Eye gives narrow numeric range")

	# 2. Knight: Question Swap
	var mm := MatchManager.new()
	var a_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.PAWN, GameTypes.PieceRole.ROOK]
	var b_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK]
	mm.start_match(a_roles, b_roles, "tr")
	mm.submit_move("alpha_0", Vector2i(2, 2))
	mm.advance_to_question_phase()
	var orig_q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var k_res: Dictionary = mm.use_piece_joker("alpha_0")
	var new_q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	_assert(bool(k_res.get("ok", false)) and not new_q_id.is_empty() and new_q_id != orig_q_id, "Knight L-Leap swaps question to a new ID (%s -> %s)" % [orig_q_id, new_q_id])
	_assert(mm.get_board().get_piece("alpha_0").joker_cooldown == GameTypes.PIECE_JOKER_COOLDOWN, "Knight joker sets 3-turn cooldown")

	# 3. Pawn: Double Answer (Fork)
	var raw_mc: Dictionary = bank.get_question_raw(mc_id)
	var corr_idx: int = int(raw_mc.get("correct_index", 0))
	var wrong_idx: int = (corr_idx + 1) % 4
	var fork_eval: Dictionary = bank.validate_answer(mc_id, [wrong_idx, corr_idx])
	_assert(bool(fork_eval.get("is_correct", false)), "Pawn Double Answer [wrong, right] validates as correct")

	# 4. Rook: Time Shield (+8s & 0 auction loss)
	var mm_rook := MatchManager.new()
	mm_rook.start_match([GameTypes.PieceRole.ROOK], [GameTypes.PieceRole.QUEEN], "tr")
	mm_rook.add_team_score(GameTypes.Team.ALPHA, 20)
	mm_rook.submit_move("alpha_0", Vector2i(0, 1))
	mm_rook.advance_to_question_phase()
	var rem_before: float = mm_rook.turn_resolver.phase_time_remaining
	var r_res: Dictionary = mm_rook.use_piece_joker("alpha_0")
	_assert(bool(r_res.get("ok", false)) and mm_rook.turn_resolver.phase_time_remaining >= rem_before + 7.9, "Rook Time Shield adds +8s to remaining question time")
	mm_rook._auction_advantage_team = GameTypes.Team.ALPHA
	mm_rook._last_auction_winning_bid = 10
	var shield_events: Array[Dictionary] = []
	mm_rook._settle_pending_auction_stake(GameTypes.Team.BRAVO, shield_events)
	_assert(mm_rook.get_team_score(GameTypes.Team.ALPHA) == 20, "Rook Time Shield prevents auction point loss")

	# 5. Queen: Queen's Gambit (2x on win, +5 to enemy on miss, enemy time cap)
	var mm_queen := MatchManager.new()
	mm_queen.start_match([GameTypes.PieceRole.QUEEN], [GameTypes.PieceRole.ROOK], "tr")
	mm_queen.submit_move("alpha_0", Vector2i(2, 1))
	mm_queen.advance_to_question_phase()
	var q_res: Dictionary = mm_queen.use_piece_joker("alpha_0")
	_assert(bool(q_res.get("ok", false)) and mm_queen.get_enemy_time_cap(GameTypes.Team.BRAVO) >= GameTypes.QUEEN_GAMBIT_MIN_OPPONENT_SEC, "Queen's Gambit sets enemy time cap >= 6s")
	var q_assigned_id: String = str(mm_queen.get_assigned_question("alpha_0").get("id", ""))
	var q_raw: Dictionary = mm_queen.get_question_bank().get_question_raw(q_assigned_id)
	var q_wrong_ans: Variant = (int(q_raw.get("correct_index", 0)) + 1) % 4 if str(q_raw.get("type", "")) == "multiple_choice" else "a1a1"
	mm_queen.submit_answer("alpha_0", q_wrong_ans, 2000)
	mm_queen.resolve_current_turn()
	_assert(mm_queen.get_team_score(GameTypes.Team.BRAVO) >= GameTypes.QUEEN_GAMBIT_FAIL_PENALTY_POINTS, "Queen's Gambit awards +5 bonus to enemy on miss")


func _test_question_mix_profiles() -> void:
	for mix_cfg: Array in [
		[GameTypes.QuestionMixProfile.BALANCED, 14, 50],
		[GameTypes.QuestionMixProfile.PURE_TRIVIA, 4, 60],
		[GameTypes.QuestionMixProfile.CHESS_PRO, 32, 32],
	]:
		var mix_id: int = int(mix_cfg[0])
		var exp_chess: int = int(mix_cfg[1])
		var exp_trivia: int = int(mix_cfg[2])
		var b := BoardState.new()
		b.setup_default_board([], [], [], [], mix_id)
		var chess_cnt: int = 0
		var trivia_cnt: int = 0
		for y: int in range(GameTypes.BOARD_HEIGHT):
			for x: int in range(GameTypes.BOARD_WIDTH):
				var t: BoardTile = b.get_tile(Vector2i(x, y))
				if t.category == GameTypes.BLACK_TILE_CATEGORY:
					chess_cnt += 1
				else:
					trivia_cnt += 1
		_assert(chess_cnt == exp_chess and trivia_cnt == exp_trivia, "QuestionMix %d produces %d chess / %d trivia tiles" % [mix_id, chess_cnt, trivia_cnt])


func _test_hot_streak_speed_bonus_and_teammate_hints() -> void:
	var mm := MatchManager.new()
	mm.start_match([GameTypes.PieceRole.KNIGHT], [GameTypes.PieceRole.ROOK], "tr")
	mm.submit_move("alpha_0", Vector2i(2, 2))
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var raw: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var qt: String = str(raw.get("type", ""))
	var corr_ans: Variant = int(raw.get("correct_index", 0)) if qt == "multiple_choice" else (str(raw.get("solution_uci", "")) if (qt == "mate_in_1" or qt == "chess_tactic") else float(raw.get("correct_value", 0.0)))

	# Simulate 2 prior streaks so this 3rd correct answer triggers Hot Streak x1.5 + Speed Bonus +2 within 2000ms
	mm.player_streaks["alpha_0"] = 2
	mm.get_board().get_piece("alpha_0").joker_cooldown = 2
	mm.submit_answer("alpha_0", corr_ans, 2000)
	var summary: Dictionary = mm.resolve_current_turn()
	var rev_seats: Dictionary = (summary.get("reveal_data", {}) as Dictionary).get("seats", {})
	var a0_rev: Dictionary = rev_seats.get("alpha_0", {})
	_assert(int(a0_rev.get("streak", 0)) == 3 and bool(a0_rev.get("streak_mult_active", false)), "3rd consecutive correct answer activates Hot Streak x1.5")
	_assert(bool(a0_rev.get("speed_bonus", false)), "Answering in 2000ms grants +2 Speed Bonus")
	_assert(mm.get_individual_score("alpha_0") >= 17, "Hot Streak x1.5 + Speed Bonus +2 increases individual score (got %d)" % mm.get_individual_score("alpha_0"))
	_assert(mm.get_board().get_piece("alpha_0").joker_cooldown == 0, "Hot Streak reduces joker cooldown by extra 1 turn")

	# Teammate MC Hint badge in QuestionModal
	var bank := mm.get_question_bank()
	var mc_q: Dictionary = {}
	for cand_id: String in bank.get_all_question_ids():
		if str(bank.get_question_raw(cand_id).get("type", "")) == "multiple_choice":
			mc_q = bank.get_localized_question(cand_id, "tr")
			break
	var qm := QuestionModal.new()
	qm.set_question_bank(bank)
	root.add_child(qm)
	qm.open_question(mc_q, false, false)
	qm.set_teammate_mc_hint("alpha_1", "Kale", 1)
	await process_frame
	_assert(qm._mc_hint_rows[1].get_child_count() == 1, "Teammate MC hint badge appears on option B")
	root.remove_child(qm)
	qm.free()
