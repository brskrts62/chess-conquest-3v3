class_name RemoteQuestionProvider
extends RefCounted
## Optional Supabase REST API loader for the server-authoritative question bank.
## Falls back silently and instantaneously to local data/questions_sample.json when
## SUPABASE_URL or SUPABASE_SERVICE_KEY environment variables are not configured.

const LOCAL_FALLBACK_PATH: String = "res://data/questions_sample.json"
const REST_ENDPOINT_SUFFIX: String = "/rest/v1/questions?select=*&is_active=eq.true"


static func get_supabase_url() -> String:
	return OS.get_environment("SUPABASE_URL").strip_edges().trim_suffix("/")


static func get_service_key() -> String:
	return OS.get_environment("SUPABASE_SERVICE_KEY").strip_edges()


static func is_configured() -> bool:
	return not get_supabase_url().is_empty() and not get_service_key().is_empty()


static func parse_supabase_rows_to_bank_dict(rows: Array) -> Dictionary:
	var questions: Array = []
	for raw_row: Variant in rows:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var r: Dictionary = raw_row as Dictionary
		if r.has("is_active") and not bool(r.get("is_active", true)):
			continue
		var q_id: String = str(r.get("id", "")).strip_edges()
		if q_id.is_empty():
			continue
		var q_type: String = str(r.get("q_type", r.get("type", "multiple_choice"))).strip_edges().to_lower()
		var entry: Dictionary = {
			"id": q_id,
			"topic_key": str(r.get("topic_key", q_id)).strip_edges(),
			"category": str(r.get("category", "history")).strip_edges().to_lower(),
			"difficulty": clampi(int(r.get("difficulty", 1)), 1, 3),
			"type": q_type,
			"prompt": r.get("text_jsonb", r.get("prompt", {})) if typeof(r.get("text_jsonb", r.get("prompt", {}))) == TYPE_DICTIONARY else {},
			"hint": r.get("hint_jsonb", r.get("hint", {})) if typeof(r.get("hint_jsonb", r.get("hint", {}))) == TYPE_DICTIONARY else {},
			"fact": r.get("fact_jsonb", r.get("fact", {})) if typeof(r.get("fact_jsonb", r.get("fact", {}))) == TYPE_DICTIONARY else {},
		}
		if q_type == "multiple_choice":
			entry["options"] = r.get("options_jsonb", r.get("options", {})) if typeof(r.get("options_jsonb", r.get("options", {}))) == TYPE_DICTIONARY else {}
			entry["correct_index"] = int(r.get("correct_index", 0))
		elif q_type == "numeric_estimation":
			var num_raw: Variant = r.get("numeric_answer", null)
			if typeof(num_raw) == TYPE_DICTIONARY:
				var nd: Dictionary = num_raw as Dictionary
				entry["correct_value"] = float(nd.get("correct_value", 0.0))
				entry["tolerance"] = maxf(float(nd.get("tolerance", 1.0)), 0.1)
				entry["unit"] = nd.get("unit", {}) if typeof(nd.get("unit", {})) == TYPE_DICTIONARY else {}
			else:
				entry["correct_value"] = float(r.get("correct_value", 0.0))
				entry["tolerance"] = maxf(float(r.get("tolerance", 1.0)), 0.1)
				entry["unit"] = r.get("unit", {}) if typeof(r.get("unit", {})) == TYPE_DICTIONARY else {}
		elif q_type == "mate_in_1" or q_type == "chess_tactic":
			entry["fen"] = str(r.get("fen", ""))
			entry["solution_uci"] = str(r.get("solution_uci", ""))
		questions.append(entry)
	return {
		"schema_version": 3,
		"source": "supabase",
		"questions": questions,
	}


static func load_local_fallback_dict(path: String = LOCAL_FALLBACK_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed as Dictionary
	return {}


static func load_questions_async(host_node: Node, on_complete: Callable, fallback_path: String = LOCAL_FALLBACK_PATH) -> void:
	if not is_configured() or host_node == null:
		var local_dict: Dictionary = load_local_fallback_dict(fallback_path)
		if on_complete.is_valid():
			on_complete.call(local_dict, "local")
		return

	var http := HTTPRequest.new()
	http.timeout = 8.0
	host_node.add_child(http)
	var url: String = get_supabase_url() + REST_ENDPOINT_SUFFIX
	var headers := PackedStringArray([
		"apikey: %s" % get_service_key(),
		"Authorization: Bearer %s" % get_service_key(),
		"Accept: application/json",
	])
	http.request_completed.connect(func(result: int, response_code: int, _resp_headers: PackedStringArray, body: PackedByteArray) -> void:
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and response_code >= 200 and response_code < 300:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_ARRAY:
				var bank_dict: Dictionary = parse_supabase_rows_to_bank_dict(parsed as Array)
				var q_arr: Array = bank_dict.get("questions", [])
				if not q_arr.is_empty():
					if on_complete.is_valid():
						on_complete.call(bank_dict, "supabase")
					return
		var fallback_dict: Dictionary = load_local_fallback_dict(fallback_path)
		if on_complete.is_valid():
			on_complete.call(fallback_dict, "local_fallback")
	)
	var req_err: Error = http.request(url, headers, HTTPClient.METHOD_GET)
	if req_err != OK:
		http.queue_free()
		var err_fallback: Dictionary = load_local_fallback_dict(fallback_path)
		if on_complete.is_valid():
			on_complete.call(err_fallback, "local_fallback")
