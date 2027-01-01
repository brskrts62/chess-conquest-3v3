class_name QuestionBank
extends RefCounted
## Deterministic question repository, localization adapter (tr/en/ru),
## server-authoritative answer validator, duel comparator, and Bishop elimination helper.

const GameTypes = preload("res://scripts/core/game_types.gd")

const SUPPORTED_LOCALES: PackedStringArray = ["tr", "en", "ru"]
const DEFAULT_LOCALE: String = "tr"
const DEFAULT_QUESTIONS_PATH: String = "res://data/questions_sample.json"
const DEFAULT_SEEN_HISTORY_PATH: String = "user://seen_questions.json"
const RECENT_QUESTION_COOLDOWN_LIMIT: int = 400
const WEB_SEEN_STORAGE_KEY: String = "lc_seen_q_v30b"
const VALID_CATEGORIES: PackedStringArray = ["history", "geography", "science", "culture", "sports", "chess"]
const GENERAL_KNOWLEDGE_CATEGORIES: PackedStringArray = ["history", "geography", "science", "culture", "sports"]

var _questions_by_id: Dictionary = {}
var _white_ids: Array[String] = []
var _black_ids: Array[String] = []
var _final_ids: Array[String] = []
var _white_cursor: int = 0
var _black_cursor: int = 0
var _final_cursor: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _seen_history_path: String = DEFAULT_SEEN_HISTORY_PATH
var _persistence_enabled: bool = true
var _disk_fallback_active: bool = false
var _seen_question_ids: Dictionary = {}
var _recent_question_ids: Array[String] = []
var _recent_question_set: Dictionary = {}
var _session_seen_ids: Dictionary = {}
var _used_question_ids: Dictionary = {}
var _used_topic_keys: Dictionary = {}
var _recent_topic_keys: Dictionary = {}
var _used_prompt_hashes: Dictionary = {}
var _last_drawn_by_deck: Dictionary = {}

const _BOILERPLATE_FACTS: PackedStringArray = [
	"Satrançta merkez kontrolü ve taş koordinasyonu, taktik fırsatların temelini oluşturur.",
	"Coğrafi konum ve iklim, tarih boyunca ticaret yollarını ve yerleşimleri belirlemiştir.",
	"Bilimsel keşifler, gözlem ve deneylerin birbirinin üzerine inşa edilmesiyle ilerler.",
	"Tarihsel olayların kronolojisi, uygarlıkların birbirini nasıl etkilediğini anlamamızı sağlar.",
	"Sanat ve edebiyat eserleri, üretildikleri dönemin düşünsel dünyasını günümüze taşır.",
	"Uluslararası turnuvalar, strateji ile fiziksel dayanıklılığı aynı sahada buluşturur.",
]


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


static func _parse_difficulty_tier(q: Dictionary) -> int:
	var raw_d: Variant = q.get("difficulty", 1)
	if typeof(raw_d) == TYPE_INT or typeof(raw_d) == TYPE_FLOAT:
		return clampi(int(raw_d), 1, 3)
	var s: String = str(raw_d).strip_edges().to_lower()
	if s == "final":
		return 3
	if s.is_valid_int():
		return clampi(int(s), 1, 3)
	return 1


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

		var diff_tier: int = _parse_difficulty_tier(q)
		var is_final_flag: bool = bool(q.get("is_final", false)) or str(q.get("difficulty", "")).strip_edges().to_lower() == "final"
		q["difficulty"] = diff_tier
		_questions_by_id[q_id] = q
		var tile_color: String = str(q.get("tile_color", "white"))

		if is_final_flag or diff_tier == 3:
			_final_ids.append(q_id)
		if tile_color == "black":
			_black_ids.append(q_id)
		else:
			_white_ids.append(q_id)

	if _questions_by_id.is_empty():
		return ERR_INVALID_DATA
	if _persistence_enabled and _seen_question_ids.is_empty():
		load_seen_history()
	reset_decks(true)
	return OK


func reset_decks(shuffle: bool = true, seed_val: int = 0) -> void:
	_white_cursor = 0
	_black_cursor = 0
	_final_cursor = 0
	_session_seen_ids.clear()
	reset_match_used_questions()
	_last_drawn_by_deck.clear()
	if not shuffle:
		return
	if seed_val != 0:
		_rng.seed = seed_val
	else:
		randomize()
		_rng.randomize()
	_shuffle_array(_white_ids)
	_shuffle_array(_black_ids)
	_shuffle_array(_final_ids)


func configure_history_persistence(path: String = DEFAULT_SEEN_HISTORY_PATH, enabled: bool = true) -> void:
	_seen_history_path = path if not path.is_empty() else DEFAULT_SEEN_HISTORY_PATH
	_persistence_enabled = enabled
	_disk_fallback_active = false


func load_seen_history() -> bool:
	if not _persistence_enabled:
		return false
	var loaded: bool = false
	if FileAccess.file_exists(_seen_history_path):
		var file := FileAccess.open(_seen_history_path, FileAccess.READ)
		if file == null:
			_disk_fallback_active = true
		else:
			var text: String = file.get_as_text()
			var parsed: Variant = JSON.parse_string(text)
			if typeof(parsed) == TYPE_DICTIONARY:
				var data: Dictionary = parsed as Dictionary
				var raw_seen: Variant = data.get("seen_ids", [])
				if typeof(raw_seen) == TYPE_ARRAY:
					_seen_question_ids.clear()
					for entry: Variant in (raw_seen as Array):
						var q_id: String = str(entry)
						if not q_id.is_empty():
							_seen_question_ids[q_id] = true
				var raw_recent: Variant = data.get("recent_question_ids", [])
				if typeof(raw_recent) == TYPE_ARRAY:
					import_recent_question_ids(raw_recent as Array)
				loaded = true
	if OS.has_feature("web"):
		var raw_web: Variant = JavaScriptBridge.eval("window.localStorage.getItem('" + WEB_SEEN_STORAGE_KEY + "') || ''", true)
		if raw_web != null and str(raw_web).length() > 2:
			var parsed_web: Variant = JSON.parse_string(str(raw_web))
			if typeof(parsed_web) == TYPE_ARRAY:
				import_recent_question_ids(parsed_web as Array)
				loaded = true
	return loaded


func save_seen_history() -> bool:
	if not _persistence_enabled:
		return false
	if OS.has_feature("web"):
		var js_payload: String = JSON.stringify(_recent_question_ids.duplicate()).replace("\\", "\\\\").replace("'", "\\'")
		JavaScriptBridge.eval("try { window.localStorage.setItem('" + WEB_SEEN_STORAGE_KEY + "', '" + js_payload + "'); } catch(e) {}", true)
	var file := FileAccess.open(_seen_history_path, FileAccess.WRITE)
	if file == null:
		_disk_fallback_active = true
		return OS.has_feature("web")
	var seen_list: Array[String] = get_seen_question_ids()
	var payload: Dictionary = {
		"version": 3,
		"seen_ids": seen_list,
		"recent_question_ids": _recent_question_ids.duplicate(),
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	_disk_fallback_active = false
	return true


func clear_seen_history(save_to_disk: bool = true) -> void:
	_seen_question_ids.clear()
	_recent_question_ids.clear()
	_recent_question_set.clear()
	_recent_topic_keys.clear()
	_session_seen_ids.clear()
	reset_match_used_questions()
	_last_drawn_by_deck.clear()
	if save_to_disk and _persistence_enabled:
		if OS.has_feature("web"):
			JavaScriptBridge.eval("try { window.localStorage.removeItem('" + WEB_SEEN_STORAGE_KEY + "'); } catch(e) {}", true)
		save_seen_history()


func reset_match_used_questions() -> void:
	_used_question_ids.clear()
	_used_topic_keys.clear()
	_used_prompt_hashes.clear()


func get_used_question_ids() -> Array[String]:
	var ids: Array[String] = []
	for k: Variant in _used_question_ids.keys():
		ids.append(str(k))
	ids.sort()
	return ids


func has_used_question(question_id: String) -> bool:
	return _used_question_ids.has(question_id)


func _compute_prompt_key(question_id: String) -> String:
	var raw: Dictionary = _questions_by_id.get(question_id, {})
	if raw.is_empty():
		return ""
	var prompt_map: Variant = raw.get("prompt", {})
	if typeof(prompt_map) != TYPE_DICTIONARY:
		return ""
	var pm: Dictionary = prompt_map as Dictionary
	var tr_norm: String = str(pm.get("tr", "")).strip_edges().to_lower()
	var en_norm: String = str(pm.get("en", "")).strip_edges().to_lower()
	var fen_norm: String = str(raw.get("fen", "")).strip_edges()
	if tr_norm.is_empty() and en_norm.is_empty():
		return ""
	if not fen_norm.is_empty():
		return "%s|%s|%s" % [tr_norm, en_norm, fen_norm]
	return "%s|%s" % [tr_norm, en_norm]


func _is_used_in_match(question_id: String) -> bool:
	if _used_question_ids.has(question_id):
		return true
	var p_key: String = _compute_prompt_key(question_id)
	if not p_key.is_empty() and _used_prompt_hashes.has(p_key):
		return true
	return false


func _get_topic_key(question_id: String) -> String:
	var raw: Dictionary = _questions_by_id.get(question_id, {})
	if raw.is_empty():
		return ""
	return str(raw.get("topic_key", "")).strip_edges().to_lower()


func _record_recent_question(question_id: String) -> void:
	if question_id.is_empty():
		return
	var existing_idx: int = _recent_question_ids.find(question_id)
	if existing_idx >= 0:
		_recent_question_ids.remove_at(existing_idx)
	_recent_question_ids.append(question_id)
	_recent_question_set[question_id] = true
	var t_key: String = _get_topic_key(question_id)
	if not t_key.is_empty():
		_recent_topic_keys[t_key] = true
	while _recent_question_ids.size() > RECENT_QUESTION_COOLDOWN_LIMIT:
		var dropped: String = _recent_question_ids.pop_front()
		_recent_question_set.erase(dropped)
		var dropped_topic: String = _get_topic_key(dropped)
		if not dropped_topic.is_empty():
			_recent_topic_keys.erase(dropped_topic)


func _mark_used_in_match(question_id: String) -> void:
	if question_id.is_empty():
		return
	_used_question_ids[question_id] = true
	var t_key: String = _get_topic_key(question_id)
	if not t_key.is_empty():
		_used_topic_keys[t_key] = true
	var p_key: String = _compute_prompt_key(question_id)
	if not p_key.is_empty():
		_used_prompt_hashes[p_key] = true
	_seen_question_ids[question_id] = true
	_session_seen_ids[question_id] = true
	_record_recent_question(question_id)


func get_recent_question_ids() -> Array[String]:
	return _recent_question_ids.duplicate()


func export_recent_question_ids() -> Array[String]:
	return _recent_question_ids.duplicate()


func import_recent_question_ids(ids: Array) -> void:
	for raw_id: Variant in ids:
		var q_id: String = str(raw_id)
		if not q_id.is_empty() and (_questions_by_id.is_empty() or _questions_by_id.has(q_id)):
			_record_recent_question(q_id)


func get_seen_question_ids() -> Array[String]:
	var ids: Array[String] = []
	for k: Variant in _seen_question_ids.keys():
		ids.append(str(k))
	ids.sort()
	return ids


func export_seen_question_ids() -> Array[String]:
	return get_seen_question_ids()


func import_seen_question_ids(ids: Array) -> void:
	for raw_id: Variant in ids:
		var q_id: String = str(raw_id)
		if not q_id.is_empty() and _questions_by_id.has(q_id):
			_seen_question_ids[q_id] = true


func is_disk_fallback_active() -> bool:
	return _disk_fallback_active


func get_unseen_count(deck_kind: String = "all") -> int:
	var target_ids: Array[String] = []
	if deck_kind == "white":
		target_ids = _white_ids
	elif deck_kind == "black":
		target_ids = _black_ids
	elif deck_kind == "final":
		target_ids = _final_ids
	else:
		target_ids = get_all_question_ids()
	var count: int = 0
	for q_id: String in target_ids:
		if not _seen_question_ids.has(q_id):
			count += 1
	return count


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


func get_question_hint(question_id: String, locale: String = "") -> String:
	var raw: Dictionary = _questions_by_id.get(question_id, {})
	if raw.is_empty():
		return ""
	var raw_hint: Variant = raw.get("hint", null)
	if typeof(raw_hint) != TYPE_DICTIONARY:
		return ""
	var hint_dict: Dictionary = raw_hint as Dictionary
	var loc: String = resolve_locale(locale)
	var val: String = str(hint_dict.get(loc, "")).strip_edges()
	if val.is_empty():
		val = str(hint_dict.get("tr", hint_dict.get("en", ""))).strip_edges()
	return val


func draw_general_knowledge_question(
	tier: int = 1,
	locale: String = "",
	excluded_ids: Dictionary = {},
	preferred_category: String = "",
	exclude_category: String = "",
	excluded_topic_keys: Dictionary = {}
) -> Dictionary:
	var target_tier: int = clampi(tier, 1, 3)
	var pref_cat: String = preferred_category.strip_edges().to_lower()
	var excl_cat: String = exclude_category.strip_edges().to_lower()

	var tier_fresh: Array[String] = []
	var near_fresh: Array[String] = []
	var any_fresh: Array[String] = []
	var tier_fallback: Array[String] = []
	var any_fallback: Array[String] = []

	for q_id: String in _questions_by_id.keys():
		if excluded_ids.has(q_id):
			continue
		var q: Dictionary = _questions_by_id[q_id]
		var cat: String = str(q.get("category", "")).strip_edges().to_lower()
		if not (cat in GENERAL_KNOWLEDGE_CATEGORIES):
			continue
		if not pref_cat.is_empty() and cat != pref_cat:
			continue
		if not excl_cat.is_empty() and cat == excl_cat:
			continue
		var q_type: String = str(q.get("type", "multiple_choice")).strip_edges().to_lower()
		if q_type != "multiple_choice" and q_type != "numeric_estimation":
			continue
		var t_key: String = str(q.get("topic_key", "")).strip_edges().to_lower()
		if not t_key.is_empty() and (excluded_topic_keys.has(t_key) or _used_topic_keys.has(t_key)):
			continue
		var q_tier: int = _parse_difficulty_tier(q)
		var is_recent: bool = _recent_question_set.has(q_id) or (not t_key.is_empty() and _recent_topic_keys.has(t_key))
		if is_recent:
			any_fallback.append(q_id)
			if q_tier == target_tier:
				tier_fallback.append(q_id)
		else:
			any_fresh.append(q_id)
			if q_tier == target_tier:
				tier_fresh.append(q_id)
			elif absi(q_tier - target_tier) == 1:
				near_fresh.append(q_id)

	var pool: Array[String] = tier_fresh
	if pool.is_empty():
		pool = near_fresh
	if pool.is_empty():
		pool = any_fresh
	if pool.is_empty():
		pool = tier_fallback
	if pool.is_empty():
		pool = any_fallback
	# If strict category preference/exclusion left nothing, retry without category filter.
	if pool.is_empty() and (not pref_cat.is_empty() or not excl_cat.is_empty()):
		return draw_general_knowledge_question(target_tier, locale, excluded_ids, "", "", excluded_topic_keys)
	if pool.is_empty():
		return {}

	_shuffle_array(pool)
	var picked_id: String = pool[0]
	_mark_used_in_match(picked_id)
	return get_localized_question(picked_id, locale)


func draw_question_for_tile(
	tile_type: int,
	base_color_type: int,
	locale: String = "",
	is_final_question: bool = false,
	preferred_category: String = "",
	preferred_tiers: Array[int] = []
) -> Dictionary:
	var q_id: String = ""

	if is_final_question and not _final_ids.is_empty():
		q_id = _draw_from_deck(_final_ids, "final", preferred_category, preferred_tiers)
	else:
		var effective_color: int = tile_type
		if tile_type == GameTypes.TileType.POWER_STAR or tile_type == GameTypes.TileType.KING_BASE:
			effective_color = base_color_type

		var wants_chess: bool = (preferred_category == GameTypes.BLACK_TILE_CATEGORY) or (preferred_category.is_empty() and effective_color == GameTypes.TileType.BLACK)
		if wants_chess and not _black_ids.is_empty():
			q_id = _draw_from_deck(_black_ids, "black", preferred_category, preferred_tiers)
		elif not _white_ids.is_empty():
			q_id = _draw_from_deck(_white_ids, "white", preferred_category, preferred_tiers)
		elif not _black_ids.is_empty():
			q_id = _draw_from_deck(_black_ids, "black", preferred_category, preferred_tiers)
		elif not _final_ids.is_empty():
			q_id = _draw_from_deck(_final_ids, "final", preferred_category, preferred_tiers)

	if q_id.is_empty():
		return {}
	return get_localized_question(q_id, locale)


func get_question_fact(question_id: String, locale: String = "") -> String:
	var raw: Dictionary = _questions_by_id.get(question_id, {})
	if raw.is_empty():
		return ""
	var raw_fact: Variant = raw.get("fact", null)
	if typeof(raw_fact) != TYPE_DICTIONARY:
		return ""
	var fact_dict: Dictionary = raw_fact as Dictionary
	if fact_dict.is_empty():
		return ""
	var tr_val: String = str(fact_dict.get("tr", "")).strip_edges()
	if not tr_val.is_empty() and tr_val in _BOILERPLATE_FACTS:
		return ""
	var loc: String = resolve_locale(locale)
	var val: String = str(fact_dict.get(loc, "")).strip_edges()
	if val.is_empty():
		val = str(fact_dict.get("tr", fact_dict.get("en", ""))).strip_edges()
	if val in _BOILERPLATE_FACTS:
		return ""
	return val


func draw_question_for_golden_final(locale: String = "") -> Dictionary:
	var q_id: String = ""
	var tiers: Array[int] = [3, 2]
	if not _final_ids.is_empty():
		q_id = _draw_from_deck(_final_ids, "final", "", tiers)
	elif not _white_ids.is_empty():
		q_id = _draw_from_deck(_white_ids, "white", "", tiers)
	elif not _black_ids.is_empty():
		q_id = _draw_from_deck(_black_ids, "black", "", tiers)
	if q_id.is_empty():
		return {}
	return get_localized_question(q_id, locale)


func draw_question_for_king_siege(
	locale: String = "",
	question_mix: int = GameTypes.QuestionMixProfile.BALANCED
) -> Dictionary:
	var q_id: String = ""
	if question_mix == GameTypes.QuestionMixProfile.PURE_TRIVIA:
		var trivia_tiers: Array[int] = [3, 2]
		if not _final_ids.is_empty():
			q_id = _draw_from_deck(_final_ids, "final", "", trivia_tiers)
		elif not _white_ids.is_empty():
			q_id = _draw_from_deck(_white_ids, "white", "", trivia_tiers)
	else:
		# High-stakes King Siege: prefer Chess Tactics or Tier-3 Final questions.
		var prefer_chess: bool = (question_mix == GameTypes.QuestionMixProfile.CHESS_PRO) or (_rng.randf() < 0.5)
		if prefer_chess and not _black_ids.is_empty():
			var chess_tiers: Array[int] = [3, 2, 1]
			q_id = _draw_from_deck(_black_ids, "black", GameTypes.BLACK_TILE_CATEGORY, chess_tiers)
		elif not _final_ids.is_empty():
			var final_tiers: Array[int] = [3, 2]
			q_id = _draw_from_deck(_final_ids, "final", "", final_tiers)
		elif not _black_ids.is_empty():
			var fallback_chess_tiers: Array[int] = [3, 2, 1]
			q_id = _draw_from_deck(_black_ids, "black", GameTypes.BLACK_TILE_CATEGORY, fallback_chess_tiers)
	if q_id.is_empty():
		return draw_question_for_golden_final(locale)
	return get_localized_question(q_id, locale)


func _draw_from_deck(
	deck: Array[String],
	deck_kind: String,
	preferred_category: String = "",
	preferred_tiers: Array[int] = []
) -> String:
	if deck.is_empty():
		return ""

	var candidates: Array[String] = []
	# Pass 1: unseen, not in recent 120 cooldown, not session-seen, not used in match
	for q_id: String in deck:
		if not _seen_question_ids.has(q_id) and not _recent_question_set.has(q_id) and not _session_seen_ids.has(q_id) and not _is_used_in_match(q_id):
			candidates.append(q_id)

	# Pass 2: unseen and not used in match (if only blocked by recent cooldown)
	if candidates.is_empty():
		for q_id: String in deck:
			if not _seen_question_ids.has(q_id) and not _is_used_in_match(q_id):
				candidates.append(q_id)

	# Pass 3: full deck exhausted in persistent seen history -> reset seen history for this deck
	if candidates.is_empty():
		for q_id: String in deck:
			_seen_question_ids.erase(q_id)
		for q_id: String in deck:
			if not _recent_question_set.has(q_id) and not _session_seen_ids.has(q_id) and not _is_used_in_match(q_id):
				candidates.append(q_id)

	# Pass 4: unused in this match from this deck (prefer non-recent)
	if candidates.is_empty():
		for q_id: String in deck:
			if not _recent_question_set.has(q_id) and not _is_used_in_match(q_id):
				candidates.append(q_id)
	if candidates.is_empty():
		for q_id: String in deck:
			if not _is_used_in_match(q_id):
				candidates.append(q_id)

	# Pass 5: fallback across all other decks for any question not yet used in this match
	if candidates.is_empty():
		for other_deck: Array[String] in [_white_ids, _black_ids, _final_ids]:
			for q_id: String in other_deck:
				if not _is_used_in_match(q_id) and not (q_id in candidates):
					candidates.append(q_id)

	# Pass 6: exhausted entire question bank within this single match -> clean full reset
	if candidates.is_empty():
		reset_match_used_questions()
		_seen_question_ids.clear()
		_recent_question_ids.clear()
		_recent_question_set.clear()
		for q_id: String in deck:
			_session_seen_ids.erase(q_id)
		_shuffle_array(deck)
		var last_id: String = str(_last_drawn_by_deck.get(deck_kind, ""))
		for q_id: String in deck:
			candidates.append(q_id)
		if candidates.size() > 1 and candidates[0] == last_id:
			var swap_idx: int = _rng.randi_range(1, candidates.size() - 1)
			var tmp: String = candidates[0]
			candidates[0] = candidates[swap_idx]
			candidates[swap_idx] = tmp

	var pool: Array[String] = candidates
	var norm_cat: String = preferred_category.strip_edges().to_lower()
	var cat_matches: Array[String] = []
	if not norm_cat.is_empty():
		for q_id: String in candidates:
			var raw_q: Dictionary = get_question_raw(q_id)
			if str(raw_q.get("category", "")).strip_edges().to_lower() == norm_cat:
				cat_matches.append(q_id)

	var matched: bool = false
	if not cat_matches.is_empty() and not preferred_tiers.is_empty():
		for tier: int in preferred_tiers:
			var both_matches: Array[String] = []
			for q_id: String in cat_matches:
				if _parse_difficulty_tier(get_question_raw(q_id)) == tier:
					both_matches.append(q_id)
			if not both_matches.is_empty():
				pool = both_matches
				matched = true
				break

	if not matched and not cat_matches.is_empty():
		# Flexible tier fallback: keep same category from other difficulty tiers before switching category.
		pool = cat_matches
		matched = true

	if not matched and not preferred_tiers.is_empty():
		for tier: int in preferred_tiers:
			var tier_matches: Array[String] = []
			for q_id: String in candidates:
				if _parse_difficulty_tier(get_question_raw(q_id)) == tier:
					tier_matches.append(q_id)
			if not tier_matches.is_empty():
				pool = tier_matches
				break

	var pick_idx: int = _rng.randi_range(0, pool.size() - 1) if pool.size() > 1 else 0
	var picked: String = pool[pick_idx]
	_mark_used_in_match(picked)
	_last_drawn_by_deck[deck_kind] = picked
	if _persistence_enabled:
		save_seen_history()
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
		"topic_key": str(q.get("topic_key", "")),
		"tile_color": q.get("tile_color", "white"),
		"type": q.get("type", "multiple_choice"),
		"difficulty": _parse_difficulty_tier(q),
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
	elif q_type == "mate_in_1" or q_type == "chess_tactic":
		payload["fen"] = q.get("fen", "")

	return payload


static func format_answer_text(
	raw_q: Dictionary,
	loc_q: Dictionary,
	answer: Variant,
	no_answer_label: String = ""
) -> String:
	if answer == null:
		return no_answer_label if not no_answer_label.is_empty() else TranslationServer.translate("REVEAL_NO_ANSWER")
	var q_type: String = str(raw_q.get("type", loc_q.get("type", "")))
	if q_type == "multiple_choice":
		if typeof(answer) == TYPE_ARRAY:
			var arr_parts: Array[String] = []
			for item: Variant in (answer as Array):
				var a_idx: int = int(item)
				if a_idx >= 0 and a_idx < 4:
					arr_parts.append("ABCD".substr(a_idx, 1))
			return " / ".join(arr_parts) if not arr_parts.is_empty() else str(answer)
		var idx: int = -1
		if typeof(answer) == TYPE_INT or typeof(answer) == TYPE_FLOAT:
			idx = int(answer)
		elif str(answer).strip_edges().is_valid_int():
			idx = str(answer).strip_edges().to_int()
		var opts: Array = loc_q.get("options", [])
		if idx >= 0 and idx < opts.size():
			return "%s) %s" % ["ABCD".substr(idx, 1), str(opts[idx])]
		if idx >= 0 and idx < 4:
			return "ABCD".substr(idx, 1)
		return str(answer)
	if q_type == "numeric_estimation":
		var unit_str: String = str(loc_q.get("unit", "")).strip_edges()
		var num_val: float = float(answer)
		var num_str: String = (
			str(int(roundf(num_val)))
			if is_equal_approx(num_val, roundf(num_val))
			else str(snappedf(num_val, 0.01))
		)
		if num_str.ends_with(".0"):
			num_str = num_str.left(num_str.length() - 2)
		return ("%s %s" % [num_str, unit_str]).strip_edges()
	return str(answer)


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
		var correct_idx: int = int(q.get("correct_index", -1))
		if typeof(answer) == TYPE_ARRAY:
			var arr: Array = answer as Array
			var ok_arr: bool = false
			var checked: int = 0
			for item: Variant in arr:
				if checked >= 2:
					break
				if typeof(item) == TYPE_INT or typeof(item) == TYPE_FLOAT:
					checked += 1
					if int(item) == correct_idx:
						ok_arr = true
						break
			return {
				"valid": true,
				"is_correct": ok_arr,
				"error_distance": 0.0 if ok_arr else 1.0,
				"question_type": q_type,
			}
		if typeof(answer) != TYPE_INT and typeof(answer) != TYPE_FLOAT:
			return {
				"valid": true,
				"is_correct": false,
				"error_distance": 1.0,
				"question_type": q_type,
			}
		var chosen_idx: int = int(answer)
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

	if q_type == "mate_in_1" or q_type == "chess_tactic":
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


func get_numeric_narrow_range(question_id: String, locale: String = "") -> Dictionary:
	var q: Dictionary = get_question_raw(question_id)
	if q.is_empty() or str(q.get("type", "")) != "numeric_estimation":
		return {"ok": false, "reason": "not_numeric"}
	var target: float = float(q.get("correct_value", 0.0))
	var tol: float = maxf(float(q.get("tolerance", 1.0)), 1.0)
	var span: float = maxf(tol * 3.0, absf(target) * 0.12)
	span = maxf(span, 2.0)
	var lang: String = resolve_locale(locale)
	var unit_map: Dictionary = q.get("unit", {})
	var unit_str: String = str(unit_map.get(lang, unit_map.get(DEFAULT_LOCALE, "")))
	# Deterministic slight offset so target isn't trivially always the exact midpoint
	var hash_offset: float = float((question_id.hash() & 31) - 15) / 100.0
	var center: float = target + span * hash_offset
	var min_val: int = int(floor(center - span))
	var max_val: int = int(ceil(center + span))
	if min_val > int(floor(target)):
		min_val = int(floor(target)) - 1
	if max_val < int(ceil(target)):
		max_val = int(ceil(target)) + 1
	return {
		"ok": true,
		"kind": "numeric_range",
		"min_val": min_val,
		"max_val": max_val,
		"unit": unit_str,
	}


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


func apply_bishop_insight(question_id: String) -> Dictionary:
	var q: Dictionary = get_question_raw(question_id)
	if q.is_empty():
		return {"ok": false, "reason": "unknown_question"}
	var q_type: String = str(q.get("type", ""))
	if q_type == "multiple_choice":
		var elim: Dictionary = apply_bishop_elimination(question_id, 2)
		if bool(elim.get("ok", false)):
			elim["kind"] = "mc_eliminate"
		return elim
	if q_type == "mate_in_1" or q_type == "chess_tactic":
		var sol_uci: String = str(q.get("solution_uci", "")).strip_edges().to_lower()
		if sol_uci.length() < 2:
			return {"ok": false, "reason": "missing_solution"}
		return {
			"ok": true,
			"kind": "chess_hint",
			"hint_from_square": sol_uci.substr(0, 2),
		}
	if q_type == "numeric_estimation":
		var target_val: float = float(q.get("correct_value", 0.0))
		var tolerance: float = float(q.get("tolerance", 0.0))
		var span: float = maxf(tolerance * 2.0, maxf(1.0, absf(target_val) * 0.12))
		var low: float = floorf(target_val - span)
		var high: float = ceilf(target_val + span)
		if low > target_val:
			low = floorf(target_val)
		if high < target_val:
			high = ceilf(target_val)
		return {
			"ok": true,
			"kind": "numeric_range",
			"hint_range": [low, high],
		}
	return {"ok": false, "reason": "unsupported_type"}


func draw_replacement_question(current_q_id: String, locale: String = "") -> Dictionary:
	_mark_used_in_match(current_q_id)
	var cur_raw: Dictionary = get_question_raw(current_q_id)
	var tile_color: String = str(cur_raw.get("tile_color", "white"))
	var diff_tier: int = _parse_difficulty_tier(cur_raw) if not cur_raw.is_empty() else 1
	var deck: Array[String] = _black_ids if tile_color == "black" else _white_ids
	if deck.is_empty():
		deck = _white_ids if not _white_ids.is_empty() else _black_ids
	if deck.is_empty():
		return {}

	var rep_pool: Array[String] = []
	# Pass 0: same deck, unseen & not recent, unused in match, matching difficulty tier
	for q_id: String in deck:
		if q_id == current_q_id or _is_used_in_match(q_id) or _seen_question_ids.has(q_id) or _recent_question_set.has(q_id):
			continue
		if _parse_difficulty_tier(get_question_raw(q_id)) == diff_tier:
			rep_pool.append(q_id)
	# Pass 1: same deck, unseen & not recent, unused in match, any tier
	if rep_pool.is_empty():
		for q_id: String in deck:
			if q_id != current_q_id and not _is_used_in_match(q_id) and not _seen_question_ids.has(q_id) and not _recent_question_set.has(q_id):
				rep_pool.append(q_id)
	# Pass 2: same deck, unused in match, matching tier
	if rep_pool.is_empty():
		for q_id: String in deck:
			if q_id != current_q_id and not _is_used_in_match(q_id) and _parse_difficulty_tier(get_question_raw(q_id)) == diff_tier:
				rep_pool.append(q_id)
	# Pass 3: same deck, unused in match, any tier
	if rep_pool.is_empty():
		for q_id: String in deck:
			if q_id != current_q_id and not _is_used_in_match(q_id):
				rep_pool.append(q_id)
	# Pass 4: all decks, unused in match
	if rep_pool.is_empty():
		for other_deck: Array[String] in [_white_ids, _black_ids, _final_ids]:
			for q_id: String in other_deck:
				if q_id != current_q_id and not _is_used_in_match(q_id) and not (q_id in rep_pool):
					rep_pool.append(q_id)
	# Pass 5: fallback to any other question in deck
	if rep_pool.is_empty():
		for q_id: String in deck:
			if q_id != current_q_id:
				rep_pool.append(q_id)
	if rep_pool.is_empty():
		return {}

	var picked_id: String = rep_pool[_rng.randi_range(0, rep_pool.size() - 1)] if rep_pool.size() > 1 else rep_pool[0]

	_mark_used_in_match(picked_id)
	_last_drawn_by_deck["black" if tile_color == "black" else "white"] = picked_id
	if _persistence_enabled:
		save_seen_history()
	return get_localized_question(picked_id, locale)
