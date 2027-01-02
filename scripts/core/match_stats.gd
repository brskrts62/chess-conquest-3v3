class_name MatchStats
extends RefCounted
## Tracks per-seat 3v3 match statistics (captures, quiz accuracy, King/fort damage,
## duel wins, MVP score) and provides serialization for online end-of-match sync.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")

const SEAT_IDS: Array[String] = [
	"alpha_0", "alpha_1", "alpha_2", "alpha_3", "alpha_4",
	"bravo_0", "bravo_1", "bravo_2", "bravo_3", "bravo_4",
]

var _seats: Dictionary = {}
var _turning_point_events: Array[Dictionary] = []
var _turning_point: Dictionary = {}
var _player_titles: Dictionary = {}


func _init() -> void:
	reset()


func reset(board: BoardState = null, roster_seats: Dictionary = {}) -> void:
	_seats.clear()
	_turning_point_events.clear()
	_turning_point.clear()
	_player_titles.clear()
	var active_ids: Array[String] = []
	if board != null:
		active_ids = board.get_all_piece_ids()
	elif not roster_seats.is_empty():
		for sid: String in SEAT_IDS:
			if roster_seats.has(sid):
				active_ids.append(sid)
		for raw_sid: Variant in roster_seats.keys():
			var s_str: String = str(raw_sid)
			if not (s_str in active_ids):
				active_ids.append(s_str)
	else:
		active_ids = SEAT_IDS
	for seat_id: String in active_ids:
		var team: int = GameTypes.Team.BRAVO if seat_id.begins_with("bravo") else GameTypes.Team.ALPHA
		_seats[seat_id] = {
			"piece_id": seat_id,
			"team": team,
			"role": GameTypes.PieceRole.KNIGHT,
			"display_name": "",
			"is_bot": true,
			"is_human": false,
			"tiles_captured": 0,
			"moves_played": 0,
			"captures": 0,
			"parries_won": 0,
			"questions_answered": 0,
			"questions_correct": 0,
			"king_fort_damage": 0,
			"king_damage": 0,
			"duels_won": 0,
			"defenses_won": 0,
			"promotions_count": 0,
			"auctions_won": 0,
			"total_response_time_ms": 0,
			"timed_answers_count": 0,
			"mvp_score": 0,
			"accuracy_pct": 0,
			"answer_history": [],
			"best_play": {},
			"critical_loss": {},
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


func record_move(seat_id: String, is_capture: bool = false) -> void:
	if not _seats.has(seat_id):
		return
	var entry: Dictionary = _seats[seat_id]
	entry["moves_played"] = int(entry.get("moves_played", 0)) + 1
	if is_capture:
		entry["captures"] = int(entry.get("captures", 0)) + 1
		entry["tiles_captured"] = int(entry.get("tiles_captured", 0)) + 1
	_recompute_entry(entry)
	_seats[seat_id] = entry


func record_parry(seat_id: String) -> void:
	if not _seats.has(seat_id):
		return
	var entry: Dictionary = _seats[seat_id]
	entry["parries_won"] = int(entry.get("parries_won", 0)) + 1
	entry["defenses_won"] = int(entry.get("defenses_won", 0)) + 1
	_recompute_entry(entry)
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
	is_final: bool = false,
	response_time_ms: int = 0,
	event_note: String = "",
	extra: Dictionary = {}
) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	var clamped_ms_entry: int = maxi(0, response_time_ms)
	if clamped_ms_entry > 0 and player_answer != null:
		entry["total_response_time_ms"] = int(entry.get("total_response_time_ms", 0)) + clamped_ms_entry
		entry["timed_answers_count"] = int(entry.get("timed_answers_count", 0)) + 1
	var history: Array = entry.get("answer_history", [])
	history.append({
		"turn": turn,
		"move_number": int(extra.get("move_number", turn)),
		"category": str(extra.get("category", "")),
		"question_id": question_id,
		"question_type": question_type,
		"question_text": str(extra.get("question_text", "")),
		"player_answer": player_answer,
		"player_answer_text": str(extra.get("player_answer_text", "")),
		"opponent_answer_text": str(extra.get("opponent_answer_text", "")),
		"correct_answer": correct_answer,
		"correct_answer_text": str(extra.get("correct_answer_text", "")),
		"is_correct": is_correct,
		"is_final": is_final,
		"response_time": float(extra.get("response_time", float(clamped_ms_entry) / 1000.0)),
		"response_time_ms": response_time_ms,
		"capture_summary": str(extra.get("capture_summary", "")),
		"fact": str(extra.get("fact", "")),
		"event_note": event_note,
	})
	entry["answer_history"] = history
	if is_correct:
		var clamped_ms: int = maxi(0, response_time_ms)
		var speed_score: int = clampi(int((10000 - clamped_ms) / 200), 0, 30) if clamped_ms > 0 else 10
		var impact: int = (92 if is_final else 60) + speed_score
		var cur_best: Dictionary = entry.get("best_play", {}) as Dictionary
		if cur_best.is_empty() or impact > int(cur_best.get("impact", 0)):
			entry["best_play"] = {
				"kind": "fast_correct",
				"turn": maxi(1, turn),
				"coord": "",
				"time_ms": clamped_ms,
				"impact": impact,
			}
	else:
		var loss_kind: String = "wrong"
		var loss_impact: int = 85 if is_final else 45
		if event_note == "fair_play":
			loss_kind = "fair_play"
			loss_impact = 95 if is_final else 75
		elif player_answer == null:
			loss_kind = "timeout"
			loss_impact = 88 if is_final else 55
		var cur_loss: Dictionary = entry.get("critical_loss", {}) as Dictionary
		if cur_loss.is_empty() or loss_impact > int(cur_loss.get("impact", 0)):
			entry["critical_loss"] = {
				"kind": loss_kind,
				"turn": maxi(1, turn),
				"coord": "",
				"impact": loss_impact,
			}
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
	if q_type == "mate_in_1" or q_type == "chess_tactic":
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


func record_king_damage(piece_id: String, damage: int) -> void:
	if damage <= 0 or not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["king_damage"] = int(entry.get("king_damage", 0)) + damage
	_seats[piece_id] = entry


func record_defense_win(piece_id: String) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["defenses_won"] = int(entry.get("defenses_won", 0)) + 1
	_seats[piece_id] = entry


func record_promotion(piece_id: String, promoted_role: int, turn: int = 1) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["promotions_count"] = int(entry.get("promotions_count", 0)) + 1
	_seats[piece_id] = entry
	record_turning_point_event({
		"event_key": "TP_EVENT_PROMOTION",
		"impact_score": 78,
		"turn": maxi(1, turn),
		"team": int(entry.get("team", GameTypes.Team.ALPHA)),
		"piece_id": piece_id,
		"actor_name": str(entry.get("display_name", "")),
		"piece_role": GameTypes.PieceRole.PAWN,
		"promoted_role": promoted_role,
	})


func record_auction_win(piece_id: String) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	entry["auctions_won"] = int(entry.get("auctions_won", 0)) + 1
	_seats[piece_id] = entry


func record_turning_point_event(event: Dictionary) -> void:
	var event_key: String = str(event.get("event_key", ""))
	if event_key.is_empty():
		return
	var pid: String = str(event.get("piece_id", ""))
	var seat_entry: Dictionary = _seats.get(pid, {}) as Dictionary
	var team_val: int = int(event.get("team", seat_entry.get("team", GameTypes.Team.NONE)))
	var role_val: int = int(event.get("piece_role", seat_entry.get("role", -1) if not seat_entry.is_empty() else -1))
	var actor_name: String = str(event.get("actor_name", seat_entry.get("display_name", "")))
	_turning_point_events.append({
		"event_key": event_key,
		"impact_score": int(event.get("impact_score", 0)),
		"turn": maxi(1, int(event.get("turn", 1))),
		"team": team_val,
		"piece_id": pid,
		"actor_name": actor_name,
		"piece_role": role_val,
		"promoted_role": int(event.get("promoted_role", -1)),
		"coord_label": str(event.get("coord_label", "")),
		"value": int(event.get("value", 0)),
		"multiplier": int(event.get("multiplier", 1)),
		"bid_amount": int(event.get("bid_amount", 0)),
	})


static func coord_to_algebraic(coord: Vector2i) -> String:
	if not GameTypes.is_valid_coord(coord):
		return "?"
	return "%s%d" % [char(97 + coord.x), coord.y + 1]


static func get_role_name_key(role_id: int) -> String:
	match role_id:
		GameTypes.PieceRole.KNIGHT:
			return "PIECE_KNIGHT_NAME"
		GameTypes.PieceRole.ROOK:
			return "PIECE_ROOK_NAME"
		GameTypes.PieceRole.BISHOP:
			return "PIECE_BISHOP_NAME"
		GameTypes.PieceRole.QUEEN:
			return "PIECE_QUEEN_NAME"
		GameTypes.PieceRole.PAWN:
			return "PIECE_PAWN_NAME"
	return "PIECE_KNIGHT_NAME"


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
				record_answer_entry(pid, turn_num, q_id, q_type, null, correct_ans, false, false, 0, "")
			else:
				var player_ans: Variant = sub.get("answer", null)
				var resp_ms: int = int(sub.get("response_time_ms", 0))
				var invalidated: bool = bool(sub.get("answer_invalidated", false))
				var ev_note: String = "fair_play" if invalidated else ""
				var eval_res: Dictionary = question_bank.validate_answer(q_id, player_ans)
				var ok: bool = (not invalidated) and bool(eval_res.get("is_correct", false))
				record_question_result(pid, ok)
				record_answer_entry(pid, turn_num, q_id, q_type, player_ans, correct_ans, ok, false, resp_ms, ev_note)

	# 2) Record captures, King/fortification damage, duel wins, defenses, and turning point events.
	var act: int = int(summary.get("act", GameTypes.MatchAct.ACT_1_OPENING))
	var events: Array = summary.get("events", [])
	for ev_var: Variant in events:
		if typeof(ev_var) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_var as Dictionary
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "move_succeeded":
			var pid: String = str(ev.get("piece_id", ""))
			var move_res: Dictionary = ev.get("move_result", {})
			var captured: bool = bool(move_res.get("captured_tile", false))
			if captured:
				record_tile_capture(pid)
			var dmg: int = int(move_res.get("damage_dealt", 0))
			if dmg > 0:
				record_damage(pid, dmg)
			var seat_entry: Dictionary = _seats.get(pid, {}) as Dictionary
			var actor_team: int = int(seat_entry.get("team", GameTypes.Team.NONE))
			if bool(ev.get("was_enemy_king", false)) and dmg > 0:
				record_king_damage(pid, dmg)
				_update_seat_best_play(pid, "king_hit", turn_num, "", 0, 100 + dmg * 5)
				if bool(move_res.get("king_knockout", false)):
					record_turning_point_event({
						"event_key": "TP_EVENT_KING_KO",
						"impact_score": 120 + dmg * 10,
						"turn": turn_num,
						"team": actor_team,
						"piece_id": pid,
						"value": dmg,
					})
				else:
					record_turning_point_event({
						"event_key": "TP_EVENT_KING_DAMAGE",
						"impact_score": 75 + dmg * 15,
						"turn": turn_num,
						"team": actor_team,
						"piece_id": pid,
						"value": dmg,
					})
			if bool(ev.get("was_power_star", false)) and captured:
				var coord_val: Variant = ev.get("target_coord", Vector2i(-1, -1))
				var coord_lbl: String = coord_to_algebraic(coord_val) if typeof(coord_val) == TYPE_VECTOR2I else "?"
				_update_seat_best_play(pid, "power_star", turn_num, coord_lbl, 0, 95)
				var auc_win_team: int = int(ev.get("auction_winner_team", GameTypes.Team.NONE))
				var auc_bid: int = int(ev.get("auction_winning_bid", 0))
				if auc_win_team == actor_team and auc_bid > 0:
					record_turning_point_event({
						"event_key": "TP_EVENT_POWER_STAR_AUCTION",
						"impact_score": 80 + mini(20, auc_bid),
						"turn": turn_num,
						"team": actor_team,
						"piece_id": pid,
						"coord_label": coord_lbl,
						"bid_amount": auc_bid,
						"value": auc_bid,
					})
				else:
					record_turning_point_event({
						"event_key": "TP_EVENT_POWER_STAR",
						"impact_score": 68,
						"turn": turn_num,
						"team": actor_team,
						"piece_id": pid,
						"coord_label": coord_lbl,
					})
		elif ev_type == "duel_resolved":
			var winner_pid: String = str(ev.get("winner_piece_id", ""))
			record_duel_win(winner_pid)
			var move_res: Dictionary = ev.get("move_result", {})
			if bool(move_res.get("captured_tile", false)):
				record_tile_capture(winner_pid)
			var dmg: int = int(move_res.get("damage_dealt", 0))
			if dmg > 0:
				record_damage(winner_pid, dmg)
		elif ev_type == "move_blocked_by_defense":
			var def_pid: String = str(ev.get("defender_piece_id", ""))
			if not def_pid.is_empty():
				record_defense_win(def_pid)
				var def_entry: Dictionary = _seats.get(def_pid, {}) as Dictionary
				record_turning_point_event({
					"event_key": "TP_EVENT_DEFENSE_BLOCK",
					"impact_score": 52,
					"turn": turn_num,
					"team": int(def_entry.get("team", GameTypes.Team.NONE)),
					"piece_id": def_pid,
				})
		elif ev_type == "team_attack_blocked":
			var def_team: int = int(ev.get("defending_team", GameTypes.Team.NONE))
			var correct_def_ids: Array = ev.get("correct_defender_ids", [])
			for raw_def_id: Variant in correct_def_ids:
				record_defense_win(str(raw_def_id))
			if def_team != GameTypes.Team.NONE:
				record_turning_point_event({
					"event_key": "TP_EVENT_DEFENSE_BLOCK",
					"impact_score": 60,
					"turn": turn_num,
					"team": def_team,
					"piece_id": "",
					"piece_role": -1,
				})
		elif ev_type == "golden_final_resolved":
			var score_changes: Dictionary = ev.get("score_changes", {}) as Dictionary
			for team_val: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
				var chg: Dictionary = score_changes.get(team_val, score_changes.get(str(team_val), {})) as Dictionary
				if chg.is_empty():
					continue
				var mult: int = int(chg.get("multiplier", 1))
				var delta_val: int = int(chg.get("delta", 0))
				if mult >= 2:
					if delta_val > 0:
						record_turning_point_event({
							"event_key": "TP_EVENT_GOLDEN_GAIN",
							"impact_score": 95 + mult * 10,
							"turn": turn_num,
							"team": team_val,
							"piece_id": "",
							"piece_role": -1,
							"multiplier": mult,
							"value": delta_val,
						})
					elif delta_val < 0:
						record_turning_point_event({
							"event_key": "TP_EVENT_GOLDEN_LOSS",
							"impact_score": 90 + mult * 10,
							"turn": turn_num,
							"team": team_val,
							"piece_id": "",
							"piece_role": -1,
							"multiplier": mult,
							"value": absi(delta_val),
						})
		elif ev_type == "overtime_resolved":
			if bool(ev.get("decided", false)):
				var ot_winner: int = int(ev.get("winner_team", GameTypes.Team.NONE))
				record_turning_point_event({
					"event_key": "TP_EVENT_OVERTIME_WIN",
					"impact_score": 115,
					"turn": turn_num,
					"team": ot_winner,
					"piece_id": "",
					"piece_role": -1,
					"value": GameTypes.OVERTIME_WIN_POINTS,
				})

	# 3) Record notable single-turn score swings (outside Act 3 Golden Final).
	if act != GameTypes.MatchAct.ACT_3_GOLDEN_FINAL and summary.has("scores_before") and summary.has("team_scores"):
		var before_map: Dictionary = summary.get("scores_before", {}) as Dictionary
		var after_map: Dictionary = summary.get("team_scores", {}) as Dictionary
		for team_val: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
			var b_score: int = int(before_map.get(team_val, before_map.get(str(team_val), 0)))
			var a_score: int = int(after_map.get(team_val, after_map.get(str(team_val), 0)))
			var swing: int = a_score - b_score
			if swing >= 15:
				record_turning_point_event({
					"event_key": "TP_EVENT_SCORE_SWING",
					"impact_score": 45 + swing,
					"turn": turn_num,
					"team": team_val,
					"piece_id": "",
					"piece_role": -1,
					"value": swing,
				})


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
	for seat_id: String in _seats.keys():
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


func compute_turning_point(
	winner_team: int = GameTypes.Team.NONE,
	end_reason: String = "",
	final_turn: int = 1
) -> Dictionary:
	var best: Dictionary = {}
	var best_impact: int = -1
	var best_turn: int = -1
	for ev: Dictionary in _turning_point_events:
		var imp: int = int(ev.get("impact_score", 0))
		var t: int = int(ev.get("turn", 1))
		if best.is_empty() or imp > best_impact or (imp == best_impact and t >= best_turn):
			best = ev.duplicate(true)
			best_impact = imp
			best_turn = t
	if not best.is_empty():
		return best

	var safe_turn: int = maxi(1, final_turn)
	if end_reason == "surrender":
		var surr_team: int = GameTypes.get_enemy_team(winner_team)
		if surr_team == GameTypes.Team.NONE:
			surr_team = GameTypes.Team.ALPHA
		return {
			"event_key": "TP_EVENT_SURRENDER",
			"impact_score": 10,
			"turn": safe_turn,
			"team": surr_team,
			"piece_id": "",
			"actor_name": "",
			"piece_role": -1,
			"promoted_role": -1,
			"coord_label": "",
			"value": 0,
			"multiplier": 1,
			"bid_amount": 0,
		}

	var fallback_team: int = winner_team if winner_team != GameTypes.Team.NONE else GameTypes.Team.ALPHA
	return {
		"event_key": "TP_EVENT_FALLBACK",
		"impact_score": 5,
		"turn": safe_turn,
		"team": fallback_team,
		"piece_id": "",
		"actor_name": "",
		"piece_role": -1,
		"promoted_role": -1,
		"coord_label": "",
		"value": 0,
		"multiplier": 1,
		"bid_amount": 0,
	}


func compute_player_titles() -> Dictionary:
	var titles: Dictionary = {}
	var assigned: Dictionary = {}

	# 1) Kingslayer: most King HP damage (min 1)
	var ks_pid: String = _pick_best_title_candidate(assigned,
		func(e: Dictionary) -> bool: return int(e.get("king_damage", 0)) >= 1,
		func(a: Dictionary, b: Dictionary) -> bool:
			var ka: int = int(a.get("king_damage", 0))
			var kb: int = int(b.get("king_damage", 0))
			if ka != kb:
				return ka > kb
			var fa: int = int(a.get("king_fort_damage", 0))
			var fb: int = int(b.get("king_fort_damage", 0))
			if fa != fb:
				return fa > fb
			return int(a.get("mvp_score", 0)) > int(b.get("mvp_score", 0))
	)
	if not ks_pid.is_empty():
		titles[ks_pid] = "TITLE_KINGSLAYER"
		assigned[ks_pid] = true

	# 2) Ascendant: Pawn promotion or auction win (min 1)
	var asc_pid: String = _pick_best_title_candidate(assigned,
		func(e: Dictionary) -> bool:
			return int(e.get("promotions_count", 0)) + int(e.get("auctions_won", 0)) >= 1,
		func(a: Dictionary, b: Dictionary) -> bool:
			var pa: int = int(a.get("promotions_count", 0))
			var pb: int = int(b.get("promotions_count", 0))
			if pa != pb:
				return pa > pb
			var ta: int = pa + int(a.get("auctions_won", 0))
			var tb: int = pb + int(b.get("auctions_won", 0))
			if ta != tb:
				return ta > tb
			return int(a.get("mvp_score", 0)) > int(b.get("mvp_score", 0))
	)
	if not asc_pid.is_empty():
		titles[asc_pid] = "TITLE_ASCENDANT"
		assigned[asc_pid] = true

	# 3) Iron Wall: most successful defense blocks (min 1)
	var iw_pid: String = _pick_best_title_candidate(assigned,
		func(e: Dictionary) -> bool: return int(e.get("defenses_won", 0)) >= 1,
		func(a: Dictionary, b: Dictionary) -> bool:
			var da: int = int(a.get("defenses_won", 0))
			var db: int = int(b.get("defenses_won", 0))
			if da != db:
				return da > db
			var ca: int = int(a.get("questions_correct", 0))
			var cb: int = int(b.get("questions_correct", 0))
			if ca != cb:
				return ca > cb
			return int(a.get("mvp_score", 0)) > int(b.get("mvp_score", 0))
	)
	if not iw_pid.is_empty():
		titles[iw_pid] = "TITLE_IRON_WALL"
		assigned[iw_pid] = true

	# 4) Conqueror: most tiles captured (min 2)
	var con_pid: String = _pick_best_title_candidate(assigned,
		func(e: Dictionary) -> bool: return int(e.get("tiles_captured", 0)) >= 2,
		func(a: Dictionary, b: Dictionary) -> bool:
			var ta: int = int(a.get("tiles_captured", 0))
			var tb: int = int(b.get("tiles_captured", 0))
			if ta != tb:
				return ta > tb
			return int(a.get("mvp_score", 0)) > int(b.get("mvp_score", 0))
	)
	if not con_pid.is_empty():
		titles[con_pid] = "TITLE_CONQUEROR"
		assigned[con_pid] = true

	# 5) Sharpshooter: highest accuracy (min 3 answers and >= 70%)
	var ss_pid: String = _pick_best_title_candidate(assigned,
		func(e: Dictionary) -> bool:
			return int(e.get("questions_answered", 0)) >= 3 and int(e.get("accuracy_pct", 0)) >= 70,
		func(a: Dictionary, b: Dictionary) -> bool:
			var aa: int = int(a.get("accuracy_pct", 0))
			var ab: int = int(b.get("accuracy_pct", 0))
			if aa != ab:
				return aa > ab
			var ca: int = int(a.get("questions_correct", 0))
			var cb: int = int(b.get("questions_correct", 0))
			if ca != cb:
				return ca > cb
			return int(a.get("mvp_score", 0)) > int(b.get("mvp_score", 0))
	)
	if not ss_pid.is_empty():
		titles[ss_pid] = "TITLE_SHARPSHOOTER"
		assigned[ss_pid] = true

	return titles


func _pick_best_title_candidate(assigned: Dictionary, filter_fn: Callable, better_fn: Callable) -> String:
	var best_pid: String = ""
	var best_entry: Dictionary = {}
	for seat_id: String in SEAT_IDS:
		if assigned.has(seat_id):
			continue
		var entry: Dictionary = _seats.get(seat_id, {}) as Dictionary
		if entry.is_empty():
			continue
		if not bool(filter_fn.call(entry)):
			continue
		if best_pid.is_empty() or bool(better_fn.call(entry, best_entry)):
			best_pid = seat_id
			best_entry = entry
	return best_pid


func finalize_match(winner_team: int = GameTypes.Team.NONE, end_reason: String = "", final_turn: int = 1) -> void:
	_turning_point = compute_turning_point(winner_team, end_reason, final_turn)
	_player_titles = compute_player_titles()


func get_turning_point() -> Dictionary:
	return _turning_point.duplicate(true)


func get_player_titles() -> Dictionary:
	return _player_titles.duplicate(true)


func get_format_label() -> String:
	var alpha_count: int = 0
	var bravo_count: int = 0
	for seat_id: String in SEAT_IDS:
		if not _seats.has(seat_id):
			continue
		var t: int = int((_seats[seat_id] as Dictionary).get("team", GameTypes.Team.ALPHA))
		if t == GameTypes.Team.BRAVO:
			bravo_count += 1
		else:
			alpha_count += 1
	return GameTypes.format_match_roster_label(alpha_count, bravo_count)


func to_dict() -> Dictionary:
	var seats_copy: Dictionary = {}
	for seat_id: String in SEAT_IDS:
		if _seats.has(seat_id):
			seats_copy[seat_id] = (_seats[seat_id] as Dictionary).duplicate(true)
	var tp: Dictionary = _turning_point.duplicate(true) if not _turning_point.is_empty() else compute_turning_point()
	var titles: Dictionary = _player_titles.duplicate(true) if not _player_titles.is_empty() else compute_player_titles()
	return {
		"mvp_piece_id": get_mvp_piece_id(),
		"seats": seats_copy,
		"turning_point": tp,
		"player_titles": titles,
		"format_label": get_format_label(),
		"active_seat_count": seats_copy.size(),
	}


func from_dict(data: Dictionary) -> void:
	reset()
	var raw_tp: Variant = data.get("turning_point", {})
	if typeof(raw_tp) == TYPE_DICTIONARY:
		_turning_point = (raw_tp as Dictionary).duplicate(true)
	var raw_titles: Variant = data.get("player_titles", {})
	if typeof(raw_titles) == TYPE_DICTIONARY:
		_player_titles = (raw_titles as Dictionary).duplicate(true)
	var raw_seats: Variant = data.get("seats", {})
	if typeof(raw_seats) != TYPE_DICTIONARY:
		return
	var seats_dict: Dictionary = raw_seats as Dictionary
	if not seats_dict.is_empty():
		_seats.clear()
	for seat_id: String in SEAT_IDS:
		if not seats_dict.has(seat_id):
			continue
		var src: Dictionary = seats_dict[seat_id] as Dictionary
		var default_team: int = GameTypes.Team.BRAVO if seat_id.begins_with("bravo") else GameTypes.Team.ALPHA
		var entry: Dictionary = {
			"piece_id": seat_id,
			"team": int(src.get("team", default_team)),
			"role": int(src.get("role", GameTypes.PieceRole.KNIGHT)),
			"display_name": str(src.get("display_name", "")),
			"is_bot": bool(src.get("is_bot", true)),
			"is_human": not bool(src.get("is_bot", true)),
			"tiles_captured": int(src.get("tiles_captured", 0)),
			"moves_played": int(src.get("moves_played", 0)),
			"captures": int(src.get("captures", 0)),
			"parries_won": int(src.get("parries_won", 0)),
			"questions_answered": int(src.get("questions_answered", 0)),
			"questions_correct": int(src.get("questions_correct", 0)),
			"king_fort_damage": int(src.get("king_fort_damage", 0)),
			"king_damage": int(src.get("king_damage", 0)),
			"duels_won": int(src.get("duels_won", 0)),
			"defenses_won": int(src.get("defenses_won", 0)),
			"promotions_count": int(src.get("promotions_count", 0)),
			"auctions_won": int(src.get("auctions_won", 0)),
			"total_response_time_ms": int(src.get("total_response_time_ms", 0)),
			"timed_answers_count": int(src.get("timed_answers_count", 0)),
			"mvp_score": 0,
			"accuracy_pct": 0,
			"answer_history": [],
			"best_play": {},
			"critical_loss": {},
		}
		var raw_bp: Variant = src.get("best_play", {})
		if typeof(raw_bp) == TYPE_DICTIONARY:
			entry["best_play"] = (raw_bp as Dictionary).duplicate(true)
		var raw_cl: Variant = src.get("critical_loss", {})
		if typeof(raw_cl) == TYPE_DICTIONARY:
			entry["critical_loss"] = (raw_cl as Dictionary).duplicate(true)
		var hist_out: Array = []
		var raw_hist: Variant = src.get("answer_history", [])
		if typeof(raw_hist) == TYPE_ARRAY:
			for h_var: Variant in raw_hist as Array:
				if typeof(h_var) != TYPE_DICTIONARY:
					continue
				var h: Dictionary = h_var as Dictionary
				hist_out.append({
					"turn": int(h.get("turn", 1)),
					"move_number": int(h.get("move_number", h.get("turn", 1))),
					"category": str(h.get("category", "")),
					"question_id": str(h.get("question_id", "")),
					"question_type": str(h.get("question_type", "")),
					"question_text": str(h.get("question_text", "")),
					"player_answer": h.get("player_answer", null),
					"player_answer_text": str(h.get("player_answer_text", "")),
					"opponent_answer_text": str(h.get("opponent_answer_text", "")),
					"correct_answer": h.get("correct_answer", null),
					"correct_answer_text": str(h.get("correct_answer_text", "")),
					"is_correct": bool(h.get("is_correct", false)),
					"is_final": bool(h.get("is_final", false)),
					"response_time": float(h.get("response_time", float(h.get("response_time_ms", 0)) / 1000.0)),
					"response_time_ms": int(h.get("response_time_ms", 0)),
					"capture_summary": str(h.get("capture_summary", "")),
					"fact": str(h.get("fact", "")),
					"event_note": str(h.get("event_note", "")),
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


static func format_turning_point(
	tp: Dictionary,
	seats: Dictionary = {},
	local_piece_id: String = "",
	is_local_match: bool = false
) -> Dictionary:
	if tp.is_empty():
		return {}
	var event_key: String = str(tp.get("event_key", ""))
	if event_key.is_empty():
		return {}

	var turn_num: int = maxi(1, int(tp.get("turn", 1)))
	var header: String = TranslationServer.translate("TP_HEADER_FMT") % turn_num

	var team_val: int = int(tp.get("team", GameTypes.Team.ALPHA))
	var team_str: String = TranslationServer.translate("TEAM_ALPHA" if team_val == GameTypes.Team.ALPHA else "TEAM_BRAVO")

	var pid: String = str(tp.get("piece_id", ""))
	var actor_str: String = team_str
	if not pid.is_empty():
		var seat_entry: Dictionary = (seats.get(pid, {}) as Dictionary).duplicate(true)
		var explicit_name: String = str(tp.get("actor_name", "")).strip_edges()
		if not explicit_name.is_empty() and str(seat_entry.get("display_name", "")).strip_edges().is_empty():
			seat_entry["display_name"] = explicit_name
		var role_id: int = int(tp.get("piece_role", seat_entry.get("role", GameTypes.PieceRole.KNIGHT)))
		var role_name: String = TranslationServer.translate(get_role_name_key(role_id))
		actor_str = format_seat_display_name(pid, seat_entry, role_name, local_piece_id, is_local_match)

	var value: int = int(tp.get("value", 0))
	var mult: int = int(tp.get("multiplier", 1))
	var bid: int = int(tp.get("bid_amount", value))
	var coord_lbl: String = str(tp.get("coord_label", "?"))
	var promo_role: int = int(tp.get("promoted_role", GameTypes.PieceRole.QUEEN))
	var promo_role_str: String = TranslationServer.translate(get_role_name_key(promo_role))

	var desc: String = ""
	match event_key:
		"TP_EVENT_KING_KO", "TP_EVENT_KING_DAMAGE":
			desc = TranslationServer.translate(event_key) % [actor_str, value]
		"TP_EVENT_GOLDEN_GAIN", "TP_EVENT_GOLDEN_LOSS":
			desc = TranslationServer.translate(event_key) % [team_str, mult, value]
		"TP_EVENT_OVERTIME_WIN", "TP_EVENT_SCORE_SWING":
			desc = TranslationServer.translate(event_key) % [team_str, value]
		"TP_EVENT_POWER_STAR_AUCTION":
			desc = TranslationServer.translate(event_key) % [actor_str, coord_lbl, bid]
		"TP_EVENT_POWER_STAR":
			desc = TranslationServer.translate(event_key) % [actor_str, coord_lbl]
		"TP_EVENT_PROMOTION":
			desc = TranslationServer.translate(event_key) % [actor_str, promo_role_str]
		"TP_EVENT_DEFENSE_BLOCK":
			desc = TranslationServer.translate(event_key) % [actor_str]
		"TP_EVENT_SURRENDER", "TP_EVENT_FALLBACK":
			desc = TranslationServer.translate(event_key) % [team_str]
		_:
			desc = TranslationServer.translate("TP_EVENT_FALLBACK") % [team_str]

	return {
		"header": header,
		"description": desc,
	}


func _update_seat_best_play(piece_id: String, kind: String, turn_num: int, coord_lbl: String, time_ms: int, impact: int) -> void:
	if not _seats.has(piece_id):
		return
	var entry: Dictionary = _seats[piece_id]
	var cur_best: Dictionary = entry.get("best_play", {}) as Dictionary
	if cur_best.is_empty() or impact > int(cur_best.get("impact", 0)):
		entry["best_play"] = {
			"kind": kind,
			"turn": maxi(1, turn_num),
			"coord": coord_lbl,
			"time_ms": maxi(0, time_ms),
			"impact": impact,
		}
		_seats[piece_id] = entry


static func format_mini_analysis(stats_dict: Dictionary, local_piece_id: String) -> String:
	var seats: Dictionary = stats_dict.get("seats", {}) as Dictionary
	if seats.is_empty():
		return ""
	var seat_id: String = local_piece_id
	if not seats.has(seat_id):
		seat_id = str(stats_dict.get("mvp_piece_id", ""))
	if not seats.has(seat_id):
		return ""
	var entry: Dictionary = seats[seat_id] as Dictionary
	var best_play: Dictionary = entry.get("best_play", {}) as Dictionary
	var crit_loss: Dictionary = entry.get("critical_loss", {}) as Dictionary

	# Fallback scan from answer_history if dicts were not pre-populated
	var history: Array = entry.get("answer_history", []) if typeof(entry.get("answer_history", [])) == TYPE_ARRAY else []
	if best_play.is_empty():
		for item_v: Variant in history:
			if typeof(item_v) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = item_v as Dictionary
			if bool(item.get("is_correct", false)):
				var t_ms: int = int(item.get("response_time_ms", 0))
				var cand_imp: int = (90 if bool(item.get("is_final", false)) else 60) + (clampi(int((10000 - t_ms) / 200), 0, 30) if t_ms > 0 else 10)
				if best_play.is_empty() or cand_imp > int(best_play.get("impact", 0)):
					best_play = {
						"kind": "fast_correct",
						"turn": maxi(1, int(item.get("turn", 1))),
						"coord": "",
						"time_ms": t_ms,
						"impact": cand_imp,
					}
	if crit_loss.is_empty():
		for item_v: Variant in history:
			if typeof(item_v) != TYPE_DICTIONARY:
				continue
			var item: Dictionary = item_v as Dictionary
			if not bool(item.get("is_correct", false)):
				var ev_note: String = str(item.get("event_note", ""))
				var l_kind: String = "fair_play" if ev_note == "fair_play" else ("timeout" if item.get("player_answer", null) == null else "wrong")
				var l_imp: int = 90 if l_kind == "fair_play" else (85 if bool(item.get("is_final", false)) else (55 if l_kind == "timeout" else 45))
				if crit_loss.is_empty() or l_imp > int(crit_loss.get("impact", 0)):
					crit_loss = {
						"kind": l_kind,
						"turn": maxi(1, int(item.get("turn", 1))),
						"coord": "",
						"impact": l_imp,
					}

	var parts: Array[String] = []
	if not best_play.is_empty():
		var bp_kind: String = str(best_play.get("kind", "fast_correct"))
		var bp_turn: int = maxi(1, int(best_play.get("turn", 1)))
		if bp_kind == "king_hit":
			parts.append(TranslationServer.translate("ANALYSIS_BEST_PLAY_KING_FMT") % bp_turn)
		elif bp_kind == "power_star":
			parts.append(TranslationServer.translate("ANALYSIS_BEST_PLAY_STAR_FMT") % [bp_turn, str(best_play.get("coord", "3*"))])
		else:
			var sec_val: float = float(best_play.get("time_ms", 0)) / 1000.0
			var sec_str: String = ("%.1fs" % sec_val) if sec_val > 0.0 else "OK"
			parts.append(TranslationServer.translate("ANALYSIS_BEST_PLAY_FAST_FMT") % [bp_turn, sec_str])

	if not crit_loss.is_empty():
		var cl_kind: String = str(crit_loss.get("kind", "wrong"))
		var cl_turn: int = maxi(1, int(crit_loss.get("turn", 1)))
		if cl_kind == "fair_play":
			parts.append(TranslationServer.translate("ANALYSIS_CRIT_LOSS_FAIRPLAY_FMT") % cl_turn)
		elif cl_kind == "timeout":
			parts.append(TranslationServer.translate("ANALYSIS_CRIT_LOSS_TIMEOUT_FMT") % cl_turn)
		else:
			parts.append(TranslationServer.translate("ANALYSIS_CRIT_LOSS_WRONG_FMT") % cl_turn)

	return "  •  ".join(parts)
