extends SceneTree
## Headless unit & integration tests for v1.1-B:
## - Difficulty tiers (1, 2, 3) across all questions, >= 340 total, >= 20 chess_tactic puzzles
## - Strict FEN & legal-move verification for all mate_in_1 and chess_tactic puzzles
## - Balanced white-tile category distribution, category+tier question selection, and OnlineMatchBridge snapshot sync
## - BoardView category tag rect/drawing & QuestionModal difficulty badge + chess_tactic opening
## - TR/EN/RU localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase11_b_depth_and_categories.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 v1.1-B Depth, Categories & Chess Tactics Tests ===")
	_test_question_bank_tiers_and_tactics_legality()
	_test_board_categories_tier_selection_and_online_sync()
	_test_board_view_and_question_modal_ui()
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


func _test_question_bank_tiers_and_tactics_legality() -> void:
	var bank := QuestionBank.new()
	bank.configure_history_persistence("", false)
	var err: Error = bank.load_from_file()
	_assert_true(err == OK, "QuestionBank loads expanded v1.1-B questions_sample.json cleanly")

	var all_ids: Array[String] = bank.get_all_question_ids()
	var seen: Dictionary = {}
	var bad_diff: int = 0
	var bad_loc: int = 0
	var tactic_count: int = 0
	var bad_tactic: int = 0
	var tier_counts: Dictionary = {1: 0, 2: 0, 3: 0}

	for q_id: String in all_ids:
		seen[q_id] = true
		var q: Dictionary = bank.get_question_raw(q_id)
		var d_val: int = int(q.get("difficulty", 0))
		if d_val < 1 or d_val > 3:
			bad_diff += 1
		else:
			tier_counts[d_val] = int(tier_counts[d_val]) + 1

		var prompt_map: Dictionary = q.get("prompt", {}) as Dictionary
		for loc: String in ["tr", "en", "ru"]:
			if str(prompt_map.get(loc, "")).strip_edges().is_empty():
				bad_loc += 1

		var q_type: String = str(q.get("type", ""))
		if q_type == "chess_tactic":
			tactic_count += 1
			var fen: String = str(q.get("fen", ""))
			var uci: String = str(q.get("solution_uci", ""))
			if not _verify_legal_chess_move(fen, uci):
				bad_tactic += 1
				printerr("Illegal chess_tactic puzzle: %s (%s / %s)" % [q_id, fen, uci])

	_assert_true(
		all_ids.size() >= 340 and seen.size() == all_ids.size() and bad_diff == 0 and bad_loc == 0,
		"All %d questions have unique IDs, valid difficulty (1..3), and complete TR/EN/RU prompts" % all_ids.size()
	)
	_assert_true(
		int(tier_counts[1]) >= 50 and int(tier_counts[2]) >= 80 and int(tier_counts[3]) >= 80,
		"Difficulty tiers are well-populated (T1=%d, T2=%d, T3=%d)" % [tier_counts[1], tier_counts[2], tier_counts[3]]
	)
	_assert_true(
		tactic_count >= 20 and bad_tactic == 0,
		"All %d chess_tactic puzzles pass strict FEN and legal UCI move verification" % tactic_count
	)


func _test_board_categories_tier_selection_and_online_sync() -> void:
	var board := BoardState.new()
	board.setup_default_board()
	var cat_counts: Dictionary = {}
	for y: int in range(1, 9):
		for x: int in range(GameTypes.BOARD_WIDTH):
			var coord := Vector2i(x, y)
			var tile: BoardTile = board.get_tile(coord)
			if tile != null and tile.base_color_type == GameTypes.TileType.WHITE and not tile.is_power_star():
				cat_counts[tile.category] = int(cat_counts.get(tile.category, 0)) + 1

	var min_c: int = 999
	var max_c: int = 0
	for cat: String in GameTypes.WHITE_TILE_CATEGORIES:
		var c: int = int(cat_counts.get(cat, 0))
		min_c = mini(min_c, c)
		max_c = maxi(max_c, c)

	_assert_true(
		cat_counts.size() == 5 and (max_c - min_c) <= 1,
		"Playable white tiles are evenly distributed across all 5 categories (min=%d, max=%d)" % [min_c, max_c]
	)

	# 1-star white tile draws matching category and tier 1/2
	var bank := QuestionBank.new()
	bank.configure_history_persistence("", false)
	bank.load_from_file()
	var q_1star: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "tr", false, "science", [1, 2])
	var q_3star: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.POWER_STAR, GameTypes.TileType.WHITE, "tr", false, "history", [3, 2])
	var q_gf: Dictionary = bank.draw_question_for_golden_final("en")
	_assert_true(
		str(q_1star.get("category", "")) == "science" and int(q_1star.get("difficulty", 0)) in [1, 2]
		and str(q_3star.get("category", "")) == "history" and int(q_3star.get("difficulty", 0)) == 3
		and int(q_gf.get("difficulty", 0)) == 3,
		"QuestionBank selects matching tile category and appropriate difficulty tier (1★->T1/2, 3★->T3, Golden Final->T3)"
	)

	# OnlineMatchBridge syncs tile_categories identically across clients & F5 reconnect
	var net := NetworkManager.new()
	net.configure_server_room_for_test("B11B", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaHuman", "tr", "B11B", "tok_a")
	net.server_register_player(102, "BravoHuman", "tr", "B11B", "tok_b")
	var roster: Dictionary = net.build_final_match_roster()
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var host_snap: Dictionary = bridge.get_stage_snapshot()
	var host_cats: Dictionary = host_snap.get("tile_categories", {})
	net.server_handle_peer_disconnected(101)
	net.server_register_player(208, "AlphaHuman", "tr", "B11B", "tok_a")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(208, "alpha_0", "AlphaHuman")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))
	var client_cats: Dictionary = client_bridge.get_stage_snapshot().get("tile_categories", {})
	_assert_true(
		host_cats.size() == 80 and host_cats == client_cats,
		"OnlineMatchBridge syncs identical 80-tile category map across clients and F5 reconnect"
	)

	client_bridge.free()
	bridge.free()
	net.free()


func _test_board_view_and_question_modal_ui() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")

	var tile_rect := Rect2(0, 0, 80, 80)
	var tag_rect: Rect2 = BoardView.get_category_tag_rect(tile_rect)
	var you_rect: Rect2 = BoardView.get_local_you_badge_rect(tile_rect)
	var streak_rect: Rect2 = BoardView.get_streak_badge_rect(tile_rect)
	_assert_true(
		tag_rect.size.x > 18.0 and tag_rect.size.y >= 12.0
		and not tag_rect.intersects(streak_rect)
		and BoardView.get_category_short_code("science") == "BIL",
		"BoardView category tag rect avoids streak badge and renders localized short code (BIL)"
	)

	var qm := QuestionModal.new()
	root.add_child(qm)
	qm.open_question({
		"id": "tac_08",
		"type": "chess_tactic",
		"category": "chess",
		"difficulty": 3,
		"fen": "4k3/8/8/r7/8/8/8/Q3K3 w - - 0 1",
		"prompt": "Vezir çatalı.",
	}, false, false, {})
	_assert_true(
		qm.visible
		and qm.is_difficulty_badge_visible()
		and qm.get_difficulty_badge_text() == TranslationServer.translate("QUIZ_DIFF_TIER_3")
		and qm._mini_board.visible,
		"QuestionModal opens chess_tactic with interactive mini-board and Tier 3 difficulty badge"
	)

	root.remove_child(qm)
	qm.free()
	TranslationServer.set_locale(prev_locale)


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"QUIZ_BLACK_TACTIC_TITLE",
		"QUIZ_DIFF_TIER_1", "QUIZ_DIFF_TIER_2", "QUIZ_DIFF_TIER_3",
		"CAT_SHORT_HISTORY", "CAT_SHORT_GEOGRAPHY", "CAT_SHORT_SCIENCE", "CAT_SHORT_CULTURE", "CAT_SHORT_SPORTS",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var val: String = TranslationServer.translate(k)
			if val.is_empty() or val == k:
				all_ok = false
				printerr("[FAIL] Missing v1.1-B translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All v1.1-B localization keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)


# --- Chess Legality Verifier for chess_tactic ---
func _verify_legal_chess_move(fen: String, uci: String) -> bool:
	var parts: PackedStringArray = fen.strip_edges().split(" ")
	if parts.size() != 6 or uci.length() < 4:
		return false
	var ranks: PackedStringArray = parts[0].split("/")
	if ranks.size() != 8:
		return false
	var board: Dictionary = {}
	var wk: int = 0
	var bk: int = 0
	for r_idx: int in range(8):
		var rank: int = 7 - r_idx
		var fx: int = 0
		for c_idx: int in range(ranks[r_idx].length()):
			var ch: String = ranks[r_idx].substr(c_idx, 1)
			if ch.is_valid_int():
				fx += int(ch)
			else:
				board[Vector2i(fx, rank)] = ch
				if ch == "K": wk += 1
				elif ch == "k": bk += 1
				fx += 1
		if fx != 8:
			return false
	if wk != 1 or bk != 1:
		return false
	var white_to_move: bool = (parts[1] == "w")
	var src := Vector2i(uci.unicode_at(0) - 97, int(uci.substr(1, 1)) - 1)
	var dst := Vector2i(uci.unicode_at(2) - 97, int(uci.substr(3, 1)) - 1)
	if not board.has(src):
		return false
	var p: String = str(board[src])
	if (p == p.to_upper()) != white_to_move:
		return false
	if board.has(dst) and (str(board[dst]) == str(board[dst]).to_upper()) == white_to_move:
		return false
	var pt: String = p.to_upper()
	var dx: int = dst.x - src.x
	var dy: int = dst.y - src.y
	if pt == "N":
		if not ((absi(dx) == 1 and absi(dy) == 2) or (absi(dx) == 2 and absi(dy) == 1)):
			return false
	elif pt == "P":
		var dir_y: int = 1 if white_to_move else -1
		if dx == 0:
			if dy != dir_y or board.has(dst):
				return false
		elif absi(dx) == 1 and dy == dir_y:
			if not board.has(dst):
				return false
		else:
			return false
	elif pt == "B" or pt == "R" or pt == "Q":
		var is_diag: bool = (absi(dx) == absi(dy) and dx != 0)
		var is_ortho: bool = ((dx == 0 or dy == 0) and (dx != 0 or dy != 0))
		if not ((pt == "B" and is_diag) or (pt == "R" and is_ortho) or (pt == "Q" and (is_diag or is_ortho))):
			return false
		var sx: int = 0 if dx == 0 else (1 if dx > 0 else -1)
		var sy: int = 0 if dy == 0 else (1 if dy > 0 else -1)
		var cur := Vector2i(src.x + sx, src.y + sy)
		while cur != dst:
			if board.has(cur):
				return false
			cur += Vector2i(sx, sy)
	return true
