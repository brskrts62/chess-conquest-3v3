class_name MatchStats
extends RefCounted
## Tracks per-seat 3v3 match statistics (captures, quiz accuracy, King/fort damage,
## duel wins, MVP score) and provides serialization for online end-of-match sync.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")

const SEAT_IDS: Array[String] = [
	"alpha_0", "alpha_1", "alpha_2",
	"bravo_0", "bravo_1", "bravo_2",
]

var _seats: Dictionary = {}


func _init() -> void:
	reset()


func reset(board: BoardState = null, roster_seats: Dictionary = {}) -> void:
	_seats.clear()
	for seat_id: String in SEAT_IDS:
		var team: int = GameTypes.Team.BRAVO if seat_id.begins_with("bravo") else GameTypes.Team.ALPHA
		_seats[seat_id] = {
			"piece_id": seat_id,
			"team": team,
			"role": GameTypes.PieceRole.KNIGHT,
			"display_name": "",
			"is_bot": true,
			"is_human": false,
			"tiles_captured": 0,
			"questions_answered": 0,
			"questions_correct": 0,
			"king_fort_damage": 0,
			"duels_won": 0,
			"mvp_score": 0,
			"accuracy_pct": 0,
			"answer_history": [],
		}
	if board != null:
		sync_roles_from_board(board)
	if not roster_seats.is_empty():
		apply_roster_metadata(roster_seats)


func apply_roster_metadata(roster_seats: Dictionary) -> void:
	for seat_id: String in SEAT_IDS:
		if not roster_seats.has(seat_id):
			continue
		var r_seat: Dictionary = roster_seats[seat_id] as Dictionary
		var entry: Dictionary = _seats.get(seat_id, {})
		if entry.is_empty():
			continue
		entry["role"] = int(r_seat.get("role", entry.get("role", GameTypes.PieceRole.KNIGHT)))
		var disp_name: String = str(r_seat.get("name", r_seat.get("display_name", r_seat.get("player_name", "")))).strip_edges()
		var is_bot_val: bool = bool(r_seat.get("is_bot", not bool(r_seat.get("is_human", false))))
		entry["display_name"] = disp_name
		entry["is_bot"] = is_bot_val
		entry["is_human"] = not is_bot_val
		_seats[seat_id] = entry


func sync_roles_from_board(board: BoardState) -> void:
	if board == null:
		return
	for seat_id: String in SEAT_IDS:
		var piece: BoardState.PieceState = board.get_piece(seat_id)
		if piece == null:
			continue
		var entry: Dictionary = _seats.get(seat_id, {})
		if entry.is_empty():
			continue
		entry["role"] = piece.role
		entry["team"] = piece.team
		_seats[seat_id] = entry


func record_question_result(piece_id: String, is_correct: bool) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["questions_answered"] = int(entry.get("questions_answered", 0)) + 1
	if is_correct:
		entry["questions_correct"] = int(entry.get("questions_correct", 0)) + 1
	_recompute_entry(entry)
	_seats[piece_id] = entry


func record_answer_entry(
	piece_id: String,
	turn: int,
	question_id: String,
	question_type: String,
	player_answer: Variant,
	correct_answer: Variant,
	is_correct: bool,
	is_final: bool = false
) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	var history: Array = entry.get("answer_history", [])
	history.append({
		"turn": turn,
		"question_id": question_id,
		"question_type": question_type,
		"player_answer": player_answer,
		"correct_answer": correct_answer,
		"is_correct": is_correct,
		"is_final": is_final,
	})
	entry["answer_history"] = history
	_seats[piece_id] = entry


func get_seat_answer_history(piece_id: String) -> Array:
	if not _seats.has(piece_id):
		return []
	var entry: Dictionary = _seats[piece_id]
	var history: Array = entry.get("answer_history", [])
	return history.duplicate(true)


static func _extract_correct_answer(raw_q: Dictionary) -> Variant:
	var q_type: String = str(raw_q.get("type", ""))
	if q_type == "multiple_choice":
		return int(raw_q.get("correct_index", -1))
	if q_type == "numeric_estimation":
		return float(raw_q.get("correct_value", 0.0))
	if q_type == "mate_in_1":
		return str(raw_q.get("solution_uci", ""))
	return null


func record_tile_capture(piece_id: String) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["tiles_captured"] = int(entry.get("tiles_captured", 0)) + 1
	_recompute_entry(entry)
	_seats[piece_id] = entry


func record_damage(piece_id: String, damage: int) -> void:
	if damage <= 0 or not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["king_fort_damage"] = int(entry.get("king_fort_damage", 0)) + damage
	_recompute_entry(entry)
	_seats[piece_id] = entry


func record_duel_win(piece_id: String) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["duels_won"] = int(entry.get("duels_won", 0)) + 1
	_recompute_entry(entry)
	_seats[piece_id] = entry


func record_turn_summary(
	summary: Dictionary,
	board: BoardState,
	question_bank: QuestionBank,
	assignments_ids: Dictionary,
	submitted_answers: Dictionary
) -> void:
	sync_roles_from_board(board)

	# 1) Record question results and answer history for every piece assigned a question this turn.
	var turn_num: int = int(summary.get("resolved_turn", maxi(1, board.current_turn - 1) if board != null else 1))
	if question_bank != null:
		for raw_pid: Variant in assignments_ids.keys():
			var pid: String = str(raw_pid)
			var q_id: String = str(assignments_ids[raw_pid])
			if q_id.is_empty():
				continue
			var raw_q: Dictionary = question_bank.get_question_raw(q_id)
			var q_type: String = str(raw_q.get("type", ""))
			var correct_ans: Variant = _extract_correct_answer(raw_q)
			var sub: Dictionary = submitted_answers.get(pid, {})
			if sub.is_empty():
				record_question_result(pid, false)
				record_answer_entry(pid, turn_num, q_id, q_type, null, correct_ans, false, false)
			else:
				var player_ans: Variant = sub.get("answer", null)
				var eval_res: Dictionary = question_bank.validate_answer(q_id, player_ans)
				var ok: bool = bool(eval_res.get("is_correct", false))
				record_question_result(pid, ok)
				record_answer_entry(pid, turn_num, q_id, q_type, player_ans, correct_ans, ok, false)

	# 2) Record captures, King/fortification damage, and duel wins from turn events.
	var events: Array = summary.get("events", [])
	for ev_var: Variant in events:
		if typeof(ev_var) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_var as Dictionary
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "move_succeeded":
			var pid: String = str(ev.get("piece_id", ""))
			var move_res: Dictionary = ev.get("move_result", {})
			if bool(move_res.get("captured_tile", false)):
				record_tile_capture(pid)
			var dmg: int = int(move_res.get("damage_dealt", 0))
			if dmg > 0:
				record_damage(pid, dmg)
		elif ev_type == "duel_resolved":
			var winner_pid: String = str(ev.get("winner_piece_id", ""))
			record_duel_win(winner_pid)
			var move_res: Dictionary = ev.get("move_result", {})
			if bool(move_res.get("captured_tile", false)):
				record_tile_capture(winner_pid)
			var dmg: int = int(move_res.get("damage_dealt", 0))
			if dmg > 0:
				record_damage(winner_pid, dmg)


func record_final_question_answers(
	board: BoardState,
	question_bank: QuestionBank,
	final_q_id: String,
	submitted_answers: Dictionary
) -> void:
	sync_roles_from_board(board)
	if question_bank == null or final_q_id.is_empty():
		return
	var turn_num: int = board.current_turn if board != null else 1
	var raw_q: Dictionary = question_bank.get_question_raw(final_q_id)
	var q_type: String = str(raw_q.get("type", ""))
	var correct_ans: Variant = _extract_correct_answer(raw_q)
	for seat_id: String in SEAT_IDS:
		var sub: Dictionary = submitted_answers.get(seat_id, {})
		if sub.is_empty():
			record_question_result(seat_id, false)
			record_answer_entry(seat_id, turn_num, final_q_id, q_type, null, correct_ans, false, true)
		else:
			var player_ans: Variant = sub.get("answer", null)
			var eval_res: Dictionary = question_bank.validate_answer(final_q_id, player_ans)
			var ok: bool = bool(eval_res.get("is_correct", false))
			record_question_result(seat_id, ok)
			record_answer_entry(seat_id, turn_num, final_q_id, q_type, player_ans, correct_ans, ok, true)


static func compute_mvp_score(entry: Dictionary) -> int:
	var tiles: int = int(entry.get("tiles_captured", 0))
	var correct: int = int(entry.get("questions_correct", 0))
	var dmg: int = int(entry.get("king_fort_damage", 0))
	var duels: int = int(entry.get("duels_won", 0))
	return tiles * 20 + correct * 15 + dmg * 25 + duels * 10


static func compute_accuracy_percent(correct: int, answered: int) -> int:
	if answered <= 0:
		return 0
	return int(roundf((float(correct) / float(answered)) * 100.0))


func get_mvp_piece_id() -> String:
	var best_id: String = ""
	var best_score: int = -1
	var best_dmg: int = -1
	var best_correct: int = -1
	var best_tiles: int = -1

	for seat_id: String in SEAT_IDS:
		var entry: Dictionary = _seats.get(seat_id, {})
		if entry.is_empty():
			continue
		var score: int = int(entry.get("mvp_score", 0))
		var dmg: int = int(entry.get("king_fort_damage", 0))
		var correct: int = int(entry.get("questions_correct", 0))
		var tiles: int = int(entry.get("tiles_captured", 0))

		var better: bool = false
		if best_id.is_empty():
			better = true
		elif score != best_score:
			better = score > best_score
		elif dmg != best_dmg:
			better = dmg > best_dmg
		elif correct != best_correct:
			better = correct > best_correct
		elif tiles != best_tiles:
			better = tiles > best_tiles

		if better:
			best_id = seat_id
			best_score = score
			best_dmg = dmg
			best_correct = correct
			best_tiles = tiles

	return best_id


func get_mvp_entry() -> Dictionary:
	var mvp_id: String = get_mvp_piece_id()
	if mvp_id.is_empty():
		return {}
	return get_seat_stats(mvp_id)


func get_seat_stats(piece_id: String) -> Dictionary:
	if not _seats.has(piece_id):
		return {}
	return (_seats[piece_id] as Dictionary).duplicate(true)


func to_dict() -> Dictionary:
	var seats_copy: Dictionary = {}
	for seat_id: String in SEAT_IDS:
		if _seats.has(seat_id):
			seats_copy[seat_id] = (_seats[seat_id] as Dictionary).duplicate(true)
	return {
		"mvp_piece_id": get_mvp_piece_id(),
		"seats": seats_copy,
	}


func from_dict(data: Dictionary) -> void:
	reset()
	var raw_seats: Variant = data.get("seats", {})
	if typeof(raw_seats) != TYPE_DICTIONARY:
		return
	var seats_dict: Dictionary = raw_seats as Dictionary
	for seat_id: String in SEAT_IDS:
		if not seats_dict.has(seat_id):
			continue
		var src: Dictionary = seats_dict[seat_id] as Dictionary
		var entry: Dictionary = _seats[seat_id]
		entry["team"] = int(src.get("team", entry["team"]))
		entry["role"] = int(src.get("role", entry["role"]))
		entry["display_name"] = str(src.get("display_name", ""))
		entry["is_bot"] = bool(src.get("is_bot", true))
		entry["is_human"] = not entry["is_bot"]
		entry["tiles_captured"] = int(src.get("tiles_captured", 0))
		entry["questions_answered"] = int(src.get("questions_answered", 0))
		entry["questions_correct"] = int(src.get("questions_correct", 0))
		entry["king_fort_damage"] = int(src.get("king_fort_damage", 0))
		entry["duels_won"] = int(src.get("duels_won", 0))
		var hist_out: Array = []
		var raw_hist: Variant = src.get("answer_history", [])
		if typeof(raw_hist) == TYPE_ARRAY:
			for h_var: Variant in raw_hist as Array:
				if typeof(h_var) != TYPE_DICTIONARY:
					continue
				var h: Dictionary = h_var as Dictionary
				hist_out.append({
					"turn": int(h.get("turn", 1)),
					"question_id": str(h.get("question_id", "")),
					"question_type": str(h.get("question_type", "")),
					"player_answer": h.get("player_answer", null),
					"correct_answer": h.get("correct_answer", null),
					"is_correct": bool(h.get("is_correct", false)),
					"is_final": bool(h.get("is_final", false)),
				})
		entry["answer_history"] = hist_out
		_recompute_entry(entry)
		_seats[seat_id] = entry


static func create_from_dict(data: Dictionary):
	var stats = new()
	stats.from_dict(data)
	return stats


func _recompute_entry(entry: Dictionary) -> void:
	entry["mvp_score"] = compute_mvp_score(entry)
	entry["accuracy_pct"] = compute_accuracy_percent(
		int(entry.get("questions_correct", 0)),
		int(entry.get("questions_answered", 0))
	)


static func format_seat_display_name(
	piece_id: String,
	entry: Dictionary,
	role_name: String,
	local_piece_id: String = "",
	is_local_match: bool = false
) -> String:
	var disp: String = str(entry.get("display_name", entry.get("name", entry.get("player_name", "")))).strip_edges()
	var is_bot: bool = bool(entry.get("is_bot", not bool(entry.get("is_human", false))))
	if not disp.is_empty():
		return "%s (%s)" % [disp, role_name]
	if (not is_bot or is_local_match) and piece_id == local_piece_id:
		return "%s (%s)" % [TranslationServer.translate("STATS_YOU_LABEL"), role_name]
	if is_bot:
		return "%s (%s)" % [TranslationServer.translate("STATS_BOT_LABEL"), role_name]
	return "%s (%s)" % [TranslationServer.translate("LOBBY_PLAYER_DEFAULT"), role_name]
