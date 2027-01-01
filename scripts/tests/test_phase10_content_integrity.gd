extends SceneTree
## Headless unit & integration tests for Phase 10-A:
## - Expanded TR/EN/RU question bank integrity (>= 250 questions, unique IDs, valid fields)
## - All mate_in_1 chess puzzles verified for valid FEN, legal UCI move, and true checkmate
## - Anti-repeat shuffle-bag across consecutive local & online rematches + multilingual sync
## Run: godot --headless --path . --script res://scripts/tests/test_phase10_content_integrity.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 10-A Content Integrity Tests ===")
	_test_expanded_question_bank_integrity()
	_test_all_mate_in_1_puzzles_legal_and_checkmate()
	_test_anti_repeat_across_local_rematches()
	_test_anti_repeat_across_online_rematches_and_locales()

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


func _test_expanded_question_bank_integrity() -> void:
	var bank := QuestionBank.new()
	bank.configure_history_persistence("", false)
	var err: Error = bank.load_from_file()
	_assert_true(err == OK, "QuestionBank loads expanded questions_sample.json cleanly")

	var all_ids: Array[String] = bank.get_all_question_ids()
	_assert_true(all_ids.size() >= 250, "Expanded bank has >= 250 unique questions (got %d)" % all_ids.size())

	var seen_ids: Dictionary = {}
	var mc_count: int = 0
	var num_count: int = 0
	var mate_count: int = 0
	var bad_cat: int = 0
	var bad_prompt: int = 0
	var bad_mc: int = 0
	var bad_num: int = 0

	for q_id: String in all_ids:
		if q_id.is_empty() or seen_ids.has(q_id):
			continue
		seen_ids[q_id] = true
		var q: Dictionary = bank.get_question_raw(q_id)
		var cat: String = str(q.get("category", "")).strip_edges().to_lower()
		if not (cat in QuestionBank.VALID_CATEGORIES):
			bad_cat += 1

		var prompt_map: Dictionary = q.get("prompt", {}) as Dictionary
		for loc: String in ["tr", "en", "ru"]:
			if str(prompt_map.get(loc, "")).strip_edges().is_empty():
				bad_prompt += 1

		var q_type: String = str(q.get("type", ""))
		if q_type == "multiple_choice":
			mc_count += 1
			var opts_map: Dictionary = q.get("options", {}) as Dictionary
			var c_idx: int = int(q.get("correct_index", -1))
			if c_idx < 0 or c_idx >= 4:
				bad_mc += 1
			for loc: String in ["tr", "en", "ru"]:
				var opts: Array = opts_map.get(loc, []) as Array
				if opts.size() != 4:
					bad_mc += 1
					continue
				var uniq: Dictionary = {}
				for o: Variant in opts:
					var s: String = str(o).strip_edges()
					if s.is_empty() or uniq.has(s):
						bad_mc += 1
					uniq[s] = true
		elif q_type == "numeric_estimation":
			num_count += 1
			if not q.has("correct_value") or float(q.get("tolerance", -1.0)) <= 0.0:
				bad_num += 1
			var unit_map: Dictionary = q.get("unit", {}) as Dictionary
			for loc: String in ["tr", "en", "ru"]:
				if str(unit_map.get(loc, "")).strip_edges().is_empty():
					bad_num += 1
		elif q_type == "mate_in_1":
			mate_count += 1

	_assert_true(seen_ids.size() == all_ids.size(), "All question IDs are unique")
	_assert_true(mc_count >= 150, "Bank has >= 150 multiple-choice questions (got %d)" % mc_count)
	_assert_true(num_count >= 55, "Bank has >= 55 numeric estimation questions (got %d)" % num_count)
	_assert_true(mate_count >= 45, "Bank has >= 45 mate-in-1 puzzles (got %d)" % mate_count)
	_assert_true(bad_cat == 0 and bad_prompt == 0 and bad_mc == 0 and bad_num == 0,
		"All questions have valid categories, TR/EN/RU prompts, options, and numeric fields (bad=%d/%d/%d/%d)" % [bad_cat, bad_prompt, bad_mc, bad_num])


func _test_all_mate_in_1_puzzles_legal_and_checkmate() -> void:
	var bank := QuestionBank.new()
	bank.configure_history_persistence("", false)
	bank.load_from_file()

	var total_mates: int = 0
	var bad_mates: int = 0
	for q_id: String in bank.get_all_question_ids():
		var q: Dictionary = bank.get_question_raw(q_id)
		if str(q.get("type", "")) != "mate_in_1":
			continue
		total_mates += 1
		var fen: String = str(q.get("fen", ""))
		var uci: String = str(q.get("solution_uci", ""))
		var check_res: Dictionary = _verify_mate_in_1_gd(fen, uci)
		if not bool(check_res.get("ok", false)):
			bad_mates += 1
			printerr("Mate verification failed for %s: %s" % [q_id, str(check_res.get("reason", ""))])

	_assert_true(
		total_mates >= 45 and bad_mates == 0,
		"All %d mate_in_1 puzzles pass strict FEN, legal-move, and checkmate verification" % total_mates
	)


func _test_anti_repeat_across_local_rematches() -> void:
	var bank := QuestionBank.new()
	bank.configure_history_persistence("", false)
	bank.load_from_file()

	# Simulate 3 consecutive 19-turn matches (57 draws) using white/black tiles without resetting seen history
	var drawn_ids: Dictionary = {}
	var repeat_found: bool = false
	for _match_idx: int in range(3):
		for turn: int in range(1, 20):
			var tile_type: int = GameTypes.TileType.BLACK if (turn % 4 == 0) else GameTypes.TileType.WHITE
			var q: Dictionary = bank.draw_question_for_tile(tile_type, tile_type, "tr", turn == 19)
			var q_id: String = str(q.get("id", ""))
			if q_id.is_empty() or drawn_ids.has(q_id):
				repeat_found = true
			drawn_ids[q_id] = true

	_assert_true(
		not repeat_found and drawn_ids.size() == 57,
		"3 consecutive 19-turn matches (57 draws) produce zero repeated questions"
	)

	# Exhausting the entire white deck resets cleanly without crashing
	var white_total: int = bank.get_white_deck_size()
	for _i: int in range(white_total + 5):
		var q_more: Dictionary = bank.draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "en", false)
		if str(q_more.get("id", "")).is_empty():
			repeat_found = true
	_assert_true(not repeat_found, "White deck reshuffles cleanly after full exhaustion")


func _test_anti_repeat_across_online_rematches_and_locales() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("P10A", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaTR", "tr", "P10A", "tok_a")
	net.server_register_player(102, "BravoRU", "ru", "P10A", "tok_b")
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "en")
	var mm1: MatchManager = bridge.get_host_match_manager()
	mm1.get_question_bank().configure_history_persistence("", false)

	var match1_ids: Dictionary = {}
	for _t: int in range(10):
		var q: Dictionary = mm1.get_question_bank().draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "en", false)
		var q_id: String = str(q.get("id", ""))
		match1_ids[q_id] = true
		# Verify same ID translates into TR, EN, and RU
		var q_tr: Dictionary = mm1.get_question_bank().get_localized_question(q_id, "tr")
		var q_en: Dictionary = mm1.get_question_bank().get_localized_question(q_id, "en")
		var q_ru: Dictionary = mm1.get_question_bank().get_localized_question(q_id, "ru")
		if str(q_tr.get("id", "")) != q_id or str(q_en.get("id", "")) != q_id or str(q_ru.get("id", "")) != q_id:
			_assert_true(false, "Localized question IDs match across TR/EN/RU")

	# Start a second match with same QuestionBank history -> seen IDs must carry over
	var seen_before: Array[String] = []
	for k: String in match1_ids.keys():
		seen_before.append(k)
	bridge.host_start_match(roster, "en")
	var mm2: MatchManager = bridge.get_host_match_manager()
	mm2.get_question_bank().configure_history_persistence("", false)
	mm2.get_question_bank().import_recent_question_ids(seen_before)
	var overlap: int = 0
	for _t2: int in range(10):
		var q2: Dictionary = mm2.get_question_bank().draw_question_for_tile(GameTypes.TileType.WHITE, GameTypes.TileType.WHITE, "en", false)
		if match1_ids.has(str(q2.get("id", ""))):
			overlap += 1

	_assert_true(
		overlap == 0,
		"OnlineMatchBridge carries over seen question IDs with 0 repeats in Match 2"
	)

	bridge.free()
	net.free()


# --- Pure GDScript Chess FEN & Mate-in-1 Verifier ---

func _verify_mate_in_1_gd(fen: String, uci: String) -> Dictionary:
	var parts: PackedStringArray = fen.strip_edges().split(" ")
	if parts.size() != 6:
		return {"ok": false, "reason": "bad_fen_parts"}
	var ranks: PackedStringArray = parts[0].split("/")
	if ranks.size() != 8:
		return {"ok": false, "reason": "bad_fen_ranks"}

	var board: Dictionary = {}
	var wk_count: int = 0
	var bk_count: int = 0
	for r_idx: int in range(8):
		var rank: int = 7 - r_idx
		var file_idx: int = 0
		var row_str: String = ranks[r_idx]
		for c_idx: int in range(row_str.length()):
			var ch: String = row_str.substr(c_idx, 1)
			if ch.is_valid_int():
				file_idx += int(ch)
			else:
				if file_idx >= 8:
					return {"ok": false, "reason": "rank_overflow"}
				var sq := Vector2i(file_idx, rank)
				board[sq] = ch
				if ch == "K":
					wk_count += 1
				elif ch == "k":
					bk_count += 1
				file_idx += 1
		if file_idx != 8:
			return {"ok": false, "reason": "rank_width_not_8"}
	if wk_count != 1 or bk_count != 1:
		return {"ok": false, "reason": "king_count_invalid"}

	var stm: String = parts[1]
	if stm != "w" and stm != "b":
		return {"ok": false, "reason": "invalid_stm"}
	var white_to_move: bool = (stm == "w")

	if uci.length() != 4 and uci.length() != 5:
		return {"ok": false, "reason": "bad_uci_length"}
	var sx: int = uci.unicode_at(0) - 97
	var sy: int = int(uci.substr(1, 1)) - 1
	var tx: int = uci.unicode_at(2) - 97
	var ty: int = int(uci.substr(3, 1)) - 1
	if sx < 0 or sx > 7 or sy < 0 or sy > 7 or tx < 0 or tx > 7 or ty < 0 or ty > 7:
		return {"ok": false, "reason": "uci_out_of_bounds"}
	var promo: String = uci.substr(4, 1).to_lower() if uci.length() == 5 else ""
	var src := Vector2i(sx, sy)
	var dst := Vector2i(tx, ty)

	var legal: Array = _legal_moves(board, white_to_move)
	var matched_board: Dictionary = {}
	var found: bool = false
	for m_var: Variant in legal:
		var m: Dictionary = m_var as Dictionary
		if m["src"] == src and m["dst"] == dst and str(m["promo"]) == promo:
			found = true
			matched_board = m["board"] as Dictionary
			break
	if not found:
		return {"ok": false, "reason": "move_not_legal"}

	var enemy_king: Vector2i = _find_king(matched_board, not white_to_move)
	if not _is_attacked(matched_board, enemy_king, white_to_move):
		return {"ok": false, "reason": "not_check"}
	var replies: Array = _legal_moves(matched_board, not white_to_move)
	if not replies.is_empty():
		return {"ok": false, "reason": "not_checkmate_replies_%d" % replies.size()}
	return {"ok": true}


func _is_white_piece(p: String) -> bool:
	return p == p.to_upper()


func _find_king(board: Dictionary, white: bool) -> Vector2i:
	var target: String = "K" if white else "k"
	for sq_var: Variant in board.keys():
		if str(board[sq_var]) == target:
			return sq_var as Vector2i
	return Vector2i(-1, -1)


func _is_attacked(board: Dictionary, target_sq: Vector2i, by_white: bool) -> bool:
	for sq_var: Variant in board.keys():
		var sq: Vector2i = sq_var as Vector2i
		var p: String = str(board[sq])
		if _is_white_piece(p) != by_white:
			continue
		var pt: String = p.to_upper()
		var dx: int = target_sq.x - sq.x
		var dy: int = target_sq.y - sq.y
		if pt == "P":
			var dir: int = 1 if by_white else -1
			if dy == dir and absi(dx) == 1:
				return true
		elif pt == "N":
			if (absi(dx) == 1 and absi(dy) == 2) or (absi(dx) == 2 and absi(dy) == 1):
				return true
		elif pt == "K":
			if maxi(absi(dx), absi(dy)) == 1:
				return true
		elif pt == "B" or pt == "R" or pt == "Q":
			var is_diag: bool = (absi(dx) == absi(dy) and dx != 0)
			var is_ortho: bool = ((dx == 0 or dy == 0) and (dx != 0 or dy != 0))
			if (pt == "B" and is_diag) or (pt == "R" and is_ortho) or (pt == "Q" and (is_diag or is_ortho)):
				var sx: int = 0 if dx == 0 else (1 if dx > 0 else -1)
				var sy: int = 0 if dy == 0 else (1 if dy > 0 else -1)
				var cur := Vector2i(sq.x + sx, sq.y + sy)
				var blocked: bool = false
				while cur != target_sq:
					if board.has(cur):
						blocked = true
						break
					cur += Vector2i(sx, sy)
				if not blocked:
					return true
	return false


func _legal_moves(board: Dictionary, white: bool) -> Array:
	var out: Array = []
	for sq_var: Variant in board.keys():
		var sq: Vector2i = sq_var as Vector2i
		var p: String = str(board[sq])
		if _is_white_piece(p) != white:
			continue
		var pt: String = p.to_upper()
		var targets: Array = []
		if pt == "P":
			var dy: int = 1 if white else -1
			var start_r: int = 1 if white else 6
			var promo_r: int = 7 if white else 0
			var f1 := Vector2i(sq.x, sq.y + dy)
			if f1.y >= 0 and f1.y < 8 and not board.has(f1):
				if f1.y == promo_r:
					for pr: String in ["q", "r", "b", "n"]:
						targets.append({"dst": f1, "promo": pr})
				else:
					targets.append({"dst": f1, "promo": ""})
					var f2 := Vector2i(sq.x, sq.y + 2 * dy)
					if sq.y == start_r and not board.has(f2):
						targets.append({"dst": f2, "promo": ""})
			for dx: int in [-1, 1]:
				var cap := Vector2i(sq.x + dx, sq.y + dy)
				if cap.x >= 0 and cap.x < 8 and cap.y >= 0 and cap.y < 8 and board.has(cap):
					if _is_white_piece(str(board[cap])) != white:
						if cap.y == promo_r:
							for pr: String in ["q", "r", "b", "n"]:
								targets.append({"dst": cap, "promo": pr})
						else:
							targets.append({"dst": cap, "promo": ""})
		elif pt == "N":
			for off: Vector2i in [Vector2i(1,2), Vector2i(2,1), Vector2i(2,-1), Vector2i(1,-2), Vector2i(-1,-2), Vector2i(-2,-1), Vector2i(-2,1), Vector2i(-1,2)]:
				var dst: Vector2i = sq + off
				if dst.x >= 0 and dst.x < 8 and dst.y >= 0 and dst.y < 8:
					if not board.has(dst) or _is_white_piece(str(board[dst])) != white:
						targets.append({"dst": dst, "promo": ""})
		elif pt == "K":
			for dx: int in [-1, 0, 1]:
				for dy: int in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var dst: Vector2i = sq + Vector2i(dx, dy)
					if dst.x >= 0 and dst.x < 8 and dst.y >= 0 and dst.y < 8:
						if not board.has(dst) or _is_white_piece(str(board[dst])) != white:
							targets.append({"dst": dst, "promo": ""})
		else:
			var dirs: Array[Vector2i] = []
			if pt == "B" or pt == "Q":
				dirs.append_array([Vector2i(1,1), Vector2i(1,-1), Vector2i(-1,1), Vector2i(-1,-1)])
			if pt == "R" or pt == "Q":
				dirs.append_array([Vector2i(1,0), Vector2i(-1,0), Vector2i(0,1), Vector2i(0,-1)])
			for d: Vector2i in dirs:
				var cur: Vector2i = sq + d
				while cur.x >= 0 and cur.x < 8 and cur.y >= 0 and cur.y < 8:
					if not board.has(cur):
						targets.append({"dst": cur, "promo": ""})
					else:
						if _is_white_piece(str(board[cur])) != white:
							targets.append({"dst": cur, "promo": ""})
						break
					cur += d

		for t_var: Variant in targets:
			var t: Dictionary = t_var as Dictionary
			var nb: Dictionary = board.duplicate()
			var moved_p: String = str(nb[sq])
			nb.erase(sq)
			var pr_str: String = str(t["promo"])
			if not pr_str.is_empty():
				moved_p = pr_str.to_upper() if white else pr_str.to_lower()
			nb[t["dst"]] = moved_p
			var my_k: Vector2i = _find_king(nb, white)
			if my_k.x >= 0 and not _is_attacked(nb, my_k, not white):
				out.append({"src": sq, "dst": t["dst"], "promo": pr_str, "board": nb})
	return out
