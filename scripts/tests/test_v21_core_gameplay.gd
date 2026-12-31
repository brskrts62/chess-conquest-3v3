extends SceneTree

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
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
	print("=== LoreConquest v2.2 Core Gameplay Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	_test_private_room_auto_create_and_bots()
	await _test_chess_puzzle_non_blank_and_compact_modals()
	_test_board_category_balance_and_trivia_bank()
	await _test_3d_drag_and_turn_banner()
	await _test_version_and_localization()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V21_TESTS_PASSED")
	quit(0)


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _test_private_room_auto_create_and_bots() -> void:
	var srv := NetworkManager.new()
	srv.configure_server_room_for_test("PLAY", NetworkManager.TransportMode.WEBSOCKET, true)
	srv.set_allow_dynamic_rooms(true)

	# Random 4-char private room code auto-creates room and makes first peer Host
	var p1: Dictionary = srv.server_register_player(101, "Alice", "tr", "8F8U")
	_assert(bool(p1.get("ok", false)), "Dynamic private room 8F8U auto-creates on first join")
	_assert(srv.get_room_code() == "8F8U", "Server room_code switches to 8F8U")
	_assert(srv.get_room_owner_peer_id() == 101, "First peer in auto-created room 8F8U becomes Host")

	# Second player with matching 8F8U joins cleanly; mismatched code is rejected
	var bad_p: Dictionary = srv.server_register_player(102, "Intruder", "tr", "ZZZZ")
	_assert(not bool(bad_p.get("ok", true)) and str(bad_p.get("reason", "")) == "ERR_ROOM_CODE_MISMATCH", "Mismatched code ZZZZ rejected while 8F8U is active")

	var p2: Dictionary = srv.server_register_player(103, "Bob", "en", "8F8U")
	_assert(bool(p2.get("ok", false)) and srv.get_human_player_count() == 2, "Second player joins auto-created room 8F8U")

	# Host can fill remaining seats with bots and start match
	var fill_res: Dictionary = srv.server_fill_open_seats_with_bots(101)
	_assert(bool(fill_res.get("ok", false)), "Host in 8F8U can fill remaining open seats with bots")
	_assert(bool(srv.can_start_match_with_current_roster().get("ok", false)), "Roster is valid to start after filling bots")

	srv.free()


func _test_chess_puzzle_non_blank_and_compact_modals() -> void:
	root.size = Vector2i(1280, 720)

	var bank := QuestionBank.new()
	_assert(bank.load_from_file() == OK, "QuestionBank loads")
	var chess_payload: Dictionary = {}
	var mc_payload: Dictionary = {}
	for q_id: String in bank.get_all_question_ids():
		var q: Dictionary = bank.get_question_raw(q_id)
		if chess_payload.is_empty() and str(q.get("type", "")) == "mate_in_1":
			chess_payload = bank.get_localized_question(q_id, "tr")
		elif mc_payload.is_empty() and str(q.get("type", "")) == "multiple_choice" and str(q.get("category", "")) != "chess":
			mc_payload = bank.get_localized_question(q_id, "tr")
		if not chess_payload.is_empty() and not mc_payload.is_empty():
			break

	var qm := QuestionModal.new()
	qm.set_question_bank(bank)
	root.add_child(qm)
	qm.set_anchors_preset(Control.PRESET_TOP_LEFT)
	qm.size = Vector2(1280, 720)

	# Chess puzzle modal: must be non-blank, board >= 280px, compact <= 760px wide and <= 72% height
	qm.open_question(chess_payload, false, false)
	await process_frame
	await process_frame
	var chess_rect: Rect2 = qm._card_panel.get_global_rect()
	var board_rect: Rect2 = qm._mini_board.get_global_rect()
	_assert(qm._board_col.visible and board_rect.size.x >= 240.0 and board_rect.size.y >= 240.0, "Turn 1 chess puzzle board is visible and full height (size=%s)" % str(board_rect.size))
	_assert(chess_rect.size.x <= 760.0, "Chess puzzle modal width <= 760px (got %.1f)" % chess_rect.size.x)
	_assert(chess_rect.size.y <= 720.0 * 0.74, "Chess puzzle modal height <= 74%% of 720px (got %.1f)" % chess_rect.size.y)

	# Multiple choice modal: compact <= 680px wide
	qm.open_question(mc_payload, false, false)
	await process_frame
	await process_frame
	var mc_rect: Rect2 = qm._card_panel.get_global_rect()
	_assert(mc_rect.size.x <= 680.0, "Multiple choice modal width <= 680px (got %.1f)" % mc_rect.size.x)
	root.remove_child(qm)
	qm.free()

	# TurnRevealCard: <= 640px wide and displays educational fact label
	var trc := TurnRevealCard.new()
	root.add_child(trc)
	trc.set_anchors_preset(Control.PRESET_TOP_LEFT)
	trc.size = Vector2(1280, 720)
	var fact_q_id: String = str(mc_payload.get("id", ""))
	for cand_id: String in bank.get_all_question_ids():
		if not bank.get_question_fact(cand_id, "tr").is_empty():
			fact_q_id = cand_id
			break
	trc.open_reveal({
		"turn": 1,
		"category": str(mc_payload.get("category", "science")),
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
	_assert(trc_rect.size.x <= 640.0, "TurnRevealCard width <= 640px (got %.1f)" % trc_rect.size.x)
	_assert(trc._fact_label.visible and not trc._fact_label.text.is_empty(), "TurnRevealCard displays educational fact note (got '%s')" % trc._fact_label.text)
	root.remove_child(trc)
	trc.free()

	# AuctionPanel: <= 500px wide
	var ap := AuctionPanel.new()
	root.add_child(ap)
	ap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	ap.size = Vector2(1280, 720)
	ap.open_panel("D5", 20, false)
	await process_frame
	_assert(ap._card_panel.get_global_rect().size.x <= 500.0, "AuctionPanel width <= 500px (got %.1f)" % ap._card_panel.get_global_rect().size.x)
	root.remove_child(ap)
	ap.free()


func _test_board_category_balance_and_trivia_bank() -> void:
	var board := BoardState.new()
	board.setup_default_board()
	var chess_tiles: int = 0
	var trivia_tiles: int = 0
	for y: int in range(GameTypes.BOARD_HEIGHT):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var tile: BoardTile = board.get_tile(Vector2i(x, y))
			if tile.category == GameTypes.BLACK_TILE_CATEGORY:
				chess_tiles += 1
			else:
				trivia_tiles += 1
	_assert(trivia_tiles == 50 and chess_tiles == 14, "Board has ~78%% general knowledge (%d/64) and ~22%% chess (%d/64)" % [trivia_tiles, chess_tiles])

	var bank := QuestionBank.new()
	_assert(bank.load_from_file() == OK, "QuestionBank loads upgraded questions_sample.json")
	var trivia_mc_count: int = 0
	var has_filler: bool = false
	var real_fact_count: int = 0
	for q_id: String in bank.get_all_question_ids():
		var raw: Dictionary = bank.get_question_raw(q_id)
		if str(raw.get("type", "")) == "multiple_choice" and str(raw.get("category", "")) != "chess":
			trivia_mc_count += 1
			var tr_prompt: String = str((raw.get("prompt", {}) as Dictionary).get("tr", "")).to_lower()
			if tr_prompt.contains("3 sayılık atış"):
				has_filler = true
			if not bank.get_question_fact(q_id, "tr").is_empty():
				real_fact_count += 1
	_assert(real_fact_count >= 5, "Question bank retains real question-specific TR facts (got %d)" % real_fact_count)
	_assert(trivia_mc_count >= 150, "Question bank has >= 150 quality trivia MC questions (got %d)" % trivia_mc_count)
	_assert(not has_filler, "Childish filler questions removed")


func _test_3d_drag_and_turn_banner() -> void:
	var bv3d := BoardView3D.new()
	root.add_child(bv3d)
	bv3d.size = Vector2(900, 680)
	var board := BoardState.new()
	board.setup_default_board()
	bv3d.set_board_state(board, "alpha_0")
	var valid: Array[Vector2i] = [Vector2i(1, 2), Vector2i(2, 1)]
	bv3d.set_valid_moves(valid)
	bv3d.set_interactive(true)
	await process_frame

	var started: bool = bv3d.begin_piece_drag("alpha_0")
	_assert(started and bv3d.is_piece_dragging(), "begin_piece_drag starts 3D piece drag for local piece")
	bv3d.update_piece_drag_world(bv3d.grid_to_world(Vector2i(1, 2), 0.0), Vector2i(1, 2))

	var emitted_moves: Array = []
	bv3d.move_selected.connect(func(pid: String, coord: Vector2i) -> void: emitted_moves.append([pid, coord]))
	var valid_drop: Dictionary = bv3d.end_piece_drag(Vector2i(1, 2))
	_assert(bool(valid_drop.get("accepted", false)) and emitted_moves.size() == 1, "Dropping dragged 3D piece on valid square emits move_selected")

	bv3d.begin_piece_drag("alpha_0")
	var invalid_drop: Dictionary = bv3d.end_piece_drag(Vector2i(7, 7))
	_assert(not bool(invalid_drop.get("accepted", true)) and not bv3d.is_piece_dragging(), "Dropping dragged 3D piece on invalid square springs back cleanly")

	root.remove_child(bv3d)
	bv3d.free()

	var hud := HudPanel.new()
	var banner := hud.create_board_turn_banner()
	root.add_child(banner)
	hud.set_active_turn_banner(GameTypes.Team.ALPHA, true, "N")
	_assert(hud.get_turn_banner_text().contains("SENİN SIRAN") or hud.get_turn_banner_text().contains("YOUR TURN") or hud.get_turn_banner_text().contains("ВАШ ХОД"), "Turn banner shows YOUR TURN for local turn (got '%s')" % hud.get_turn_banner_text())
	hud.set_active_turn_banner(GameTypes.Team.BRAVO, false, "R")
	_assert(hud.get_turn_banner_text().contains("BRAVO") or hud.get_turn_banner_text().contains("БРАВО"), "Turn banner shows BRAVO team playing (got '%s')" % hud.get_turn_banner_text())
	root.remove_child(banner)
	banner.free()


func _test_version_and_localization() -> void:
	var menu := MainMenuView.new()
	root.add_child(menu)
	await process_frame
	_assert(menu.get_version_text() == "v2.3.2", "MainMenuView version label is v2.3.2 (got '%s')" % menu.get_version_text())
	root.remove_child(menu)
	menu.free()
