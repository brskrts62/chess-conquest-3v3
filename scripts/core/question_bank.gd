class_name QuestionBank
extends RefCounted
## Deterministic question repository, localization adapter (tr/en/ru),
## server-authoritative answer validator, duel comparator, and Bishop elimination helper.

const GameTypes = preload("res://scripts/core/game_types.gd")

const SUPPORTED_LOCALES: PackedStringArray = ["tr", "en", "ru"]
const DEFAULT_LOCALE: String = "en"
const DEFAULT_QUESTIONS_PATH: String = "res://data/questions_sample.json"
const VALID_CATEGORIES: PackedStringArray = ["history", "geography", "science", "culture", "sports", "chess"]

var _questions_by_id: Dictionary = {}
var _white_ids: Array[String] = []
var _black_ids: Array[String] = []
var _final_ids: Array[String] = []
var _white_cursor: int = 0
var _black_cursor: int = 0
var _final_cursor: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


static func get_category_localization_key(category: String) -> String:
	match category.strip_edges().to_lower():
		"history":
			return "CAT_HISTORY"
		"geography":
			return "CAT_GEOGRAPHY"
		"science":
			return "CAT_SCIENCE"
		"culture":
			return "CAT_CULTURE"
		"sports":
			return "CAT_SPORTS"
		"chess":
			return "CAT_CHESS"
	return "CAT_GENERAL"


func load_from_file(path: String = DEFAULT_QUESTIONS_PATH) -> Error:
	if not FileAccess.file_exists(path):
		return ERR_FILE_NOT_FOUND

	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return FileAccess.get_open_error()

	var text: String = file.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return ERR_PARSE_ERROR

	return load_from_dict(parsed as Dictionary)


func load_from_dict(data: Dictionary) -> Error:
	_questions_by_id.clear()
	_white_ids.clear()
	_black_ids.clear()
	_final_ids.clear()
	_white_cursor = 0
	_black_cursor = 0
	_final_cursor = 0

	var raw_list: Variant = data.get("questions", [])
	if typeof(raw_list) != TYPE_ARRAY:
		return ERR_INVALID_DATA

	for item in raw_list:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var q: Dictionary = item as Dictionary
		var q_id: String = str(q.get("id", ""))
		if q_id.is_empty():
			continue

		_questions_by_id[q_id] = q
		var difficulty: String = str(q.get("difficulty", "normal"))
		var tile_color: String = str(q.get("tile_color", "white"))

		if difficulty == "final":
			_final_ids.append(q_id)
		elif tile_color == "black":
			_black_ids.append(q_id)
		else:
			_white_ids.append(q_id)

	if _questions_by_id.is_empty():
		return ERR_INVALID_DATA
	reset_decks(true)
	return OK


func reset_decks(shuffle: bool = true, seed_val: int = 0) -> void:
	_white_cursor = 0
	_black_cursor = 0
	_final_cursor = 0
	if not shuffle:
		return
	if seed_val != 0:
		_rng.seed = seed_val
	else:
		_rng.randomize()
	_shuffle_array(_white_ids)
	_shuffle_array(_black_ids)
	_shuffle_array(_final_ids)


func get_question_count() -> int:
	return _questions_by_id.size()


func get_white_deck_size() -> int:
	return _white_ids.size()


func get_black_deck_size() -> int:
	return _black_ids.size()


func get_final_deck_size() -> int:
	return _final_ids.size()


func get_all_question_ids() -> Array[String]:
	var ids: Array[String] = []
	for k: Variant in _questions_by_id.keys():
		ids.append(str(k))
	ids.sort()
	return ids


func get_question_raw(question_id: String) -> Dictionary:
	return _questions_by_id.get(question_id, {})


func resolve_locale(requested_locale: String = "") -> String:
	var candidate: String = requested_locale.strip_edges().to_lower()
	if candidate.is_empty():
		candidate = TranslationServer.get_locale().strip_edges().to_lower()
	candidate = candidate.split(".")[0].replace("-", "_").split("_")[0]
	if candidate in SUPPORTED_LOCALES:
		return candidate
	return DEFAULT_LOCALE


func draw_question_for_tile(
	tile_type: int,
	base_color_type: int,
	locale: String = "",
	is_final_question: bool = false
) -> Dictionary:
	var q_id: String = ""

	if is_final_question and not _final_ids.is_empty():
		q_id = _draw_from_deck(_final_ids, "final")
	else:
		var effective_color: int = tile_type
		if tile_type == GameTypes.TileType.POWER_STAR or tile_type == GameTypes.TileType.KING_BASE:
			effective_color = base_color_type

		if effective_color == GameTypes.TileType.BLACK and not _black_ids.is_empty():
			q_id = _draw_from_deck(_black_ids, "black")
		elif not _white_ids.is_empty():
			q_id = _draw_from_deck(_white_ids, "white")
		elif not _black_ids.is_empty():
			q_id = _draw_from_deck(_black_ids, "black")
		elif not _final_ids.is_empty():
			q_id = _draw_from_deck(_final_ids, "final")

	if q_id.is_empty():
		return {}
	return get_localized_question(q_id, locale)


func _draw_from_deck(deck: Array[String], deck_kind: String) -> String:
	if deck.is_empty():
		return ""

	var cursor: int = 0
	if deck_kind == "black":
		cursor = _black_cursor
	elif deck_kind == "final":
		cursor = _final_cursor
	else:
		cursor = _white_cursor

	if cursor >= deck.size():
		var last_id: String = deck[deck.size() - 1]
		_shuffle_array(deck)
		if deck.size() > 1 and deck[0] == last_id:
			var swap_idx: int = _rng.randi_range(1, deck.size() - 1)
			var tmp: String = deck[0]
			deck[0] = deck[swap_idx]
			deck[swap_idx] = tmp
		cursor = 0

	var picked: String = deck[cursor]
	cursor += 1
	if deck_kind == "black":
		_black_cursor = cursor
	elif deck_kind == "final":
		_final_cursor = cursor
	else:
		_white_cursor = cursor
	return picked


func _shuffle_array(arr: Array[String]) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = _rng.randi_range(0, i)
		var tmp: String = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func get_localized_question(question_id: String, locale: String = "") -> Dictionary:
	var q: Dictionary = get_question_raw(question_id)
	if q.is_empty():
		return {}

	var lang: String = resolve_locale(locale)
	var prompt_map: Dictionary = q.get("prompt", {})
	var payload: Dictionary = {
		"id": question_id,
		"tile_color": q.get("tile_color", "white"),
		"type": q.get("type", "multiple_choice"),
		"difficulty": q.get("difficulty", "normal"),
		"category": q.get("category", ""),
		"locale": lang,
		"prompt": prompt_map.get(lang, prompt_map.get(DEFAULT_LOCALE, "")),
	}

	var q_type: String = str(payload["type"])
	if q_type == "multiple_choice":
		var options_map: Dictionary = q.get("options", {})
		var localized_options: Array = options_map.get(lang, options_map.get(DEFAULT_LOCALE, []))
		payload["options"] = localized_options.duplicate()
	elif q_type == "numeric_estimation":
		var unit_map: Dictionary = q.get("unit", {})
		payload["unit"] = unit_map.get(lang, unit_map.get(DEFAULT_LOCALE, ""))
	elif q_type == "mate_in_1":
		payload["fen"] = q.get("fen", "")

	return payload


func validate_answer(question_id: String, answer: Variant) -> Dictionary:
	var q: Dictionary = get_question_raw(question_id)
	if q.is_empty():
		return {
			"valid": false,
			"is_correct": false,
			"error_distance": INF,
			"question_type": "",
		}

	var q_type: String = str(q.get("type", ""))
	if q_type == "multiple_choice":
		if typeof(answer) != TYPE_INT and typeof(answer) != TYPE_FLOAT:
			return {
				"valid": true,
				"is_correct": false,
				"error_distance": 1.0,
				"question_type": q_type,
			}
		var chosen_idx: int = int(answer)
		var correct_idx: int = int(q.get("correct_index", -1))
		var ok: bool = chosen_idx == correct_idx
		return {
			"valid": true,
			"is_correct": ok,
			"error_distance": 0.0 if ok else 1.0,
			"question_type": q_type,
		}

	if q_type == "numeric_estimation":
		if typeof(answer) != TYPE_INT and typeof(answer) != TYPE_FLOAT:
			return {
				"valid": true,
				"is_correct": false,
				"error_distance": INF,
				"question_type": q_type,
			}
		var guess: float = float(answer)
		var target_val: float = float(q.get("correct_value", 0.0))
		var tolerance: float = float(q.get("tolerance", 0.0))
		var distance: float = absf(guess - target_val)
		return {
			"valid": true,
			"is_correct": distance <= tolerance,
			"error_distance": distance,
			"question_type": q_type,
		}

	if q_type == "mate_in_1":
		if typeof(answer) != TYPE_STRING:
			return {
				"valid": true,
				"is_correct": false,
				"error_distance": 1.0,
				"question_type": q_type,
			}
		var move_str: String = str(answer).strip_edges().to_lower()
		var expected_uci: String = str(q.get("solution_uci", "")).strip_edges().to_lower()
		var ok: bool = not move_str.is_empty() and move_str == expected_uci
		return {
			"valid": true,
			"is_correct": ok,
			"error_distance": 0.0 if ok else 1.0,
			"question_type": q_type,
		}

	return {
		"valid": false,
		"is_correct": false,
		"error_distance": INF,
		"question_type": q_type,
	}


func compare_duel_answers(
	question_id: String,
	submission_a: Dictionary,
	submission_b: Dictionary
) -> int:
	var q: Dictionary = get_question_raw(question_id)
	var q_type: String = str(q.get("type", "multiple_choice"))

	var has_a: bool = not submission_a.is_empty()
	var has_b: bool = not submission_b.is_empty()
	if not has_a and not has_b:
		return 0
	if has_a and not has_b:
		return 1
	if has_b and not has_a:
		return -1

	var eval_a: Dictionary = validate_answer(question_id, submission_a.get("answer", null))
	var eval_b: Dictionary = validate_answer(question_id, submission_b.get("answer", null))
	var time_a: int = int(submission_a.get("response_time_ms", 999999))
	var time_b: int = int(submission_b.get("response_time_ms", 999999))

	if q_type == "numeric_estimation":
		var dist_a: float = float(eval_a.get("error_distance", INF))
		var dist_b: float = float(eval_b.get("error_distance", INF))
		if not is_equal_approx(dist_a, dist_b):
			return 1 if dist_a < dist_b else -1
		if time_a != time_b:
			return 1 if time_a < time_b else -1
		return 0

	var ok_a: bool = bool(eval_a.get("is_correct", false))
	var ok_b: bool = bool(eval_b.get("is_correct", false))
	if ok_a != ok_b:
		return 1 if ok_a else -1
	if not ok_a and not ok_b:
		return 0
	if time_a != time_b:
		return 1 if time_a < time_b else -1
	return 0


func apply_bishop_elimination(question_id: String, remove_count: int = 2) -> Dictionary:
	var q: Dictionary = get_question_raw(question_id)
	if q.is_empty() or str(q.get("type", "")) != "multiple_choice":
		return {
			"ok": false,
			"reason": "not_multiple_choice",
			"eliminated_indices": [],
			"remaining_indices": [],
		}

	var options_map: Dictionary = q.get("options", {})
	var sample_options: Array = options_map.get(DEFAULT_LOCALE, [])
	var option_count: int = sample_options.size()
	var correct_idx: int = int(q.get("correct_index", -1))

	var wrong_indices: Array[int] = []
	for i in range(option_count):
		if i != correct_idx:
			wrong_indices.append(i)

	var clamped_remove: int = mini(maxi(0, remove_count), wrong_indices.size())
	var eliminated: Array[int] = []
	for i in range(clamped_remove):
		eliminated.append(wrong_indices[i])

	var remaining: Array[int] = []
	for i in range(option_count):
		if not (i in eliminated):
			remaining.append(i)

	return {
		"ok": true,
		"eliminated_indices": eliminated,
		"remaining_indices": remaining,
	}
