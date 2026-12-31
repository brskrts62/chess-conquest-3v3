extends SceneTree
## Headless unit & integration tests for Phase 9-B:
## - Turning Point (Kırılma Anı) tracking, priority, fallbacks, and multilingual formatting
## - Player Titles (Oyuncu Unvanları) thresholds, priority, max 1 per player, no 0-stat force
## - OnlineMatchBridge end-of-match sync + F5 reconnect restoration of turning_point & player_titles
## - MainScene match-over UI rendering of Turning Point & Player Titles in TR/EN/RU
## Run: godot --headless --path . --script res://scripts/tests/test_phase9b_match_awards.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 9-B Match Awards Tests ===")
	_test_turning_point_priority_and_fallbacks()
	_test_multilingual_turning_point_formatting()
	_test_player_titles_thresholds_and_priority()
	_test_match_manager_tracking_and_surrender()
	_test_online_sync_reconnect_and_ui_rendering()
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


func _test_turning_point_priority_and_fallbacks() -> void:
	var stats := MatchStats.new()
	stats.apply_roster_metadata({
		"alpha_0": {"name": "Ali", "role": GameTypes.PieceRole.PAWN, "is_bot": false},
		"bravo_0": {"name": "Bora", "role": GameTypes.PieceRole.KNIGHT, "is_bot": false},
	})

	# Low-action fallback
	var fb_empty: Dictionary = stats.compute_turning_point(GameTypes.Team.ALPHA, "score_victory", 19)
	_assert_true(
		str(fb_empty.get("event_key", "")) == "TP_EVENT_FALLBACK" and int(fb_empty.get("turn", 0)) == 19,
		"Empty match produces TP_EVENT_FALLBACK with final turn"
	)

	# Surrender fallback
	var fb_surr: Dictionary = stats.compute_turning_point(GameTypes.Team.ALPHA, "surrender", 12)
	_assert_true(
		str(fb_surr.get("event_key", "")) == "TP_EVENT_SURRENDER"
		and int(fb_surr.get("team", GameTypes.Team.NONE)) == GameTypes.Team.BRAVO,
		"Surrender with no high-impact events produces TP_EVENT_SURRENDER for surrendering team"
	)

	# Priority: Defense block < Power Star < Promotion < Golden Final x3 < King KO
	stats.record_turning_point_event({
		"event_key": "TP_EVENT_DEFENSE_BLOCK",
		"impact_score": 52,
		"turn": 3,
		"team": GameTypes.Team.BRAVO,
		"piece_id": "bravo_0",
	})
	stats.record_turning_point_event({
		"event_key": "TP_EVENT_POWER_STAR_AUCTION",
		"impact_score": 95,
		"turn": 8,
		"team": GameTypes.Team.ALPHA,
		"piece_id": "alpha_0",
		"coord_label": "c5",
		"bid_amount": 20,
	})
	stats.record_promotion("alpha_0", GameTypes.PieceRole.QUEEN, 10)
	var tp_before_gf: Dictionary = stats.compute_turning_point(GameTypes.Team.ALPHA, "score_victory", 19)
	_assert_true(
		str(tp_before_gf.get("event_key", "")) == "TP_EVENT_POWER_STAR_AUCTION",
		"Auction 3-star capture (95) outranks defense block (52) and promotion (78)"
	)

	# Golden Final x3 gain (impact 125) outranks auction
	stats.record_turning_point_event({
		"event_key": "TP_EVENT_GOLDEN_GAIN",
		"impact_score": 125,
		"turn": 19,
		"team": GameTypes.Team.BRAVO,
		"multiplier": 3,
		"value": 60,
	})
	var tp_after_gf: Dictionary = stats.compute_turning_point(GameTypes.Team.BRAVO, "score_victory", 19)
	_assert_true(
		str(tp_after_gf.get("event_key", "")) == "TP_EVENT_GOLDEN_GAIN"
		and int(tp_after_gf.get("turn", 0)) == 19
		and int(tp_after_gf.get("multiplier", 0)) == 3,
		"Golden Final x3 gain (125) becomes Turning Point"
	)

	# King KO (130+) outranks Golden Final x3
	stats.record_turning_point_event({
		"event_key": "TP_EVENT_KING_KO",
		"impact_score": 135,
		"turn": 16,
		"team": GameTypes.Team.ALPHA,
		"piece_id": "alpha_0",
		"value": 2,
	})
	var tp_ko: Dictionary = stats.compute_turning_point(GameTypes.Team.ALPHA, "king_knockout", 16)
	_assert_true(
		str(tp_ko.get("event_key", "")) == "TP_EVENT_KING_KO",
		"King knockout (135) outranks all other events"
	)


func _test_multilingual_turning_point_formatting() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var stats := MatchStats.new()
	stats.apply_roster_metadata({
		"alpha_0": {"name": "Deniz", "role": GameTypes.PieceRole.PAWN, "is_bot": false},
	})
	stats.record_promotion("alpha_0", GameTypes.PieceRole.QUEEN, 11)
	stats.finalize_match(GameTypes.Team.ALPHA, "score_victory", 19)
	var wire_dict: Dictionary = stats.to_dict()

	var tr_fmt: Dictionary = {}
	var en_fmt: Dictionary = {}
	var ru_fmt: Dictionary = {}

	TranslationServer.set_locale("tr")
	tr_fmt = MatchStats.format_turning_point(wire_dict.get("turning_point", {}), wire_dict.get("seats", {}))
	TranslationServer.set_locale("en")
	en_fmt = MatchStats.format_turning_point(wire_dict.get("turning_point", {}), wire_dict.get("seats", {}))
	TranslationServer.set_locale("ru")
	ru_fmt = MatchStats.format_turning_point(wire_dict.get("turning_point", {}), wire_dict.get("seats", {}))
	TranslationServer.set_locale(prev_locale)

	_assert_true(
		str(tr_fmt.get("header", "")).contains("Kırılma Anı")
		and str(en_fmt.get("header", "")).contains("Turning Point")
		and str(ru_fmt.get("header", "")).contains("Переломный момент")
		and str(tr_fmt.get("description", "")).contains("Deniz")
		and str(en_fmt.get("description", "")).contains("Deniz")
		and str(ru_fmt.get("description", "")).contains("Deniz")
		and not str(tr_fmt.get("description", "")).contains("TP_")
		and not str(en_fmt.get("description", "")).contains("TP_")
		and not str(ru_fmt.get("description", "")).contains("TP_"),
		"Same server turning_point dict formats cleanly into TR, EN, and RU without raw keys"
	)


func _test_player_titles_thresholds_and_priority() -> void:
	# 1) Zero-stat players receive NO forced titles
	var empty_stats := MatchStats.new()
	var empty_titles: Dictionary = empty_stats.compute_player_titles()
	_assert_true(
		empty_titles.is_empty(),
		"Zero-stat players do not receive forced titles"
	)

	# 2) Below-threshold players do not receive Sharpshooter (needs >=3 answers & >=70%) or Conqueror (needs >=2 tiles)
	var low_stats := MatchStats.new()
	low_stats.record_question_result("alpha_0", true)
	low_stats.record_question_result("alpha_0", true) # 2/2 = 100%, but <3 answers
	low_stats.record_tile_capture("alpha_1") # 1 tile (<2)
	var low_titles: Dictionary = low_stats.compute_player_titles()
	_assert_true(
		not low_titles.has("alpha_0") and not low_titles.has("alpha_1"),
		"Thresholds enforced: <3 answers does not earn Sharpshooter and 1 tile does not earn Conqueror"
	)

	# 3) All 5 titles awarded cleanly, max 1 title per player
	var full_stats := MatchStats.new()
	full_stats.record_king_damage("alpha_0", 2)
	full_stats.record_tile_capture("alpha_0")
	full_stats.record_tile_capture("alpha_0") # alpha_0 qualifies for both Kingslayer & Conqueror -> gets Kingslayer only
	full_stats.record_promotion("alpha_1", GameTypes.PieceRole.QUEEN, 9) # Ascendant
	full_stats.record_defense_win("alpha_2") # Iron Wall
	full_stats.record_tile_capture("bravo_0")
	full_stats.record_tile_capture("bravo_0")
	full_stats.record_tile_capture("bravo_0") # Conqueror
	for _i: int in range(3):
		full_stats.record_question_result("bravo_1", true) # 3/3 = 100% -> Sharpshooter
	# bravo_2 has 0 stats -> no title

	var titles: Dictionary = full_stats.compute_player_titles()
	_assert_true(
		str(titles.get("alpha_0", "")) == "TITLE_KINGSLAYER"
		and str(titles.get("alpha_1", "")) == "TITLE_ASCENDANT"
		and str(titles.get("alpha_2", "")) == "TITLE_IRON_WALL"
		and str(titles.get("bravo_0", "")) == "TITLE_CONQUEROR"
		and str(titles.get("bravo_1", "")) == "TITLE_SHARPSHOOTER"
		and not titles.has("bravo_2")
		and titles.size() == 5,
		"All 5 titles assigned accurately with max 1 title per player and none for 0-stat seat"
	)


func _test_match_manager_tracking_and_surrender() -> void:
	# Test King damage, defense block, and surrender finalization through MatchManager
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.BISHOP, GameTypes.PieceRole.ROOK], [], "en")
	mm.set_human_pieces(["alpha_0", "bravo_0"])

	# Turn 1: Alpha Queen attacks Bravo King directly from adjacent (4, 6) after clearing Guard Pawn
	mm.get_board().remove_guard_pawn(Vector2i(4, 6))
	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(4, 6)
	mm.submit_move("alpha_0", GameTypes.BRAVO_KING_START)
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans: Variant = MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
	mm.submit_answer("alpha_0", ans, 300)
	mm.resolve_current_turn()

	var a0_stats: Dictionary = mm.get_match_stats().get_seat_stats("alpha_0")
	_assert_true(
		int(a0_stats.get("king_damage", 0)) >= 1,
		"MatchManager records king_damage on enemy King attack"
	)

	# Surrender on turn 12+ finalizes turning_point & player_titles
	mm.get_board().current_turn = 12
	mm.request_surrender("bravo_0")
	var final_dict: Dictionary = mm.get_match_stats().to_dict()
	var tp: Dictionary = final_dict.get("turning_point", {}) as Dictionary
	var titles: Dictionary = final_dict.get("player_titles", {}) as Dictionary
	_assert_true(
		str(tp.get("event_key", "")) == "TP_EVENT_KING_DAMAGE"
		and str(titles.get("alpha_0", "")) == "TITLE_KINGSLAYER",
		"Surrender finalizes match_stats with Turning Point and Kingslayer title"
	)


func _test_online_sync_reconnect_and_ui_rendering() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("PH9B", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaPlayer", "tr", "PH9B", "tok_a")
	net.server_register_player(102, "BravoPlayer", "en", "PH9B", "tok_b")
	net.server_set_player_role(101, GameTypes.PieceRole.PAWN)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "en")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	var a0: BoardState.PieceState = mm.get_board().get_piece("alpha_0")
	a0.coord = Vector2i(1, 6)
	mm.get_board().set_tile_owner(Vector2i(1, 7), GameTypes.Team.NONE, 0)
	bridge.server_handle_move(101, Vector2i(1, 7))
	mm.advance_to_question_phase()
	var q_id: String = str(mm.get_assigned_question("alpha_0").get("id", ""))
	var ans: Variant = MatchStats._extract_correct_answer(mm.get_question_bank().get_question_raw(q_id))
	bridge.server_handle_answer(101, ans, 400)
	mm.resolve_current_turn()
	bridge.process_host_tick(6.0)
	bridge.server_handle_promotion_choice(101, GameTypes.PieceRole.QUEEN)

	mm.get_board().current_turn = 12
	bridge.server_handle_surrender(102)

	var host_stats: Dictionary = bridge.get_final_stats_dict()
	_assert_true(
		str((host_stats.get("turning_point", {}) as Dictionary).get("event_key", "")) == "TP_EVENT_PROMOTION"
		and str((host_stats.get("player_titles", {}) as Dictionary).get("alpha_0", "")) == "TITLE_ASCENDANT",
		"OnlineMatchBridge end-of-match stats_dict includes turning_point and player_titles"
	)

	# F5 reconnect while MATCH_OVER restores turning_point & player_titles
	net.server_handle_peer_disconnected(101)
	net.server_register_player(205, "AlphaPlayer", "tr", "PH9B", "tok_a")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(205, "alpha_0", "AlphaPlayer")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))
	var restored_stats: Dictionary = client_bridge.get_final_stats_dict()
	_assert_true(
		str((restored_stats.get("turning_point", {}) as Dictionary).get("event_key", "")) == "TP_EVENT_PROMOTION"
		and str((restored_stats.get("player_titles", {}) as Dictionary).get("alpha_0", "")) == "TITLE_ASCENDANT",
		"F5 reconnect snapshot preserves turning_point and player_titles on MATCH_OVER"
	)

	# MainScene renders Turning Point & Titles in TR & EN
	var prev_locale: String = TranslationServer.get_locale()
	var scene := MainScene.new()
	root.add_child(scene)
	scene._is_online_match = true
	scene._local_piece_id = "alpha_0"
	scene._local_team = GameTypes.Team.ALPHA
	scene._online_final_turn = 12

	TranslationServer.set_locale("tr")
	scene._render_match_over_stats(restored_stats)
	var tr_tp_txt: String = scene.get_turning_point_text()
	TranslationServer.set_locale("en")
	scene._render_match_over_stats(restored_stats)
	var en_tp_txt: String = scene.get_turning_point_text()
	TranslationServer.set_locale(prev_locale)

	_assert_true(
		tr_tp_txt.contains("Kırılma Anı") and en_tp_txt.contains("Turning Point"),
		"MainScene renders Turning Point panel in both TR and EN from online stats_dict"
	)

	root.remove_child(scene)
	scene.free()
	client_bridge.free()
	bridge.free()
	net.free()


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"TP_HEADER_FMT", "TP_EVENT_KING_KO", "TP_EVENT_GOLDEN_GAIN",
		"TP_EVENT_GOLDEN_LOSS", "TP_EVENT_OVERTIME_WIN", "TP_EVENT_KING_DAMAGE",
		"TP_EVENT_POWER_STAR_AUCTION", "TP_EVENT_POWER_STAR", "TP_EVENT_PROMOTION",
		"TP_EVENT_DEFENSE_BLOCK", "TP_EVENT_SCORE_SWING", "TP_EVENT_SURRENDER",
		"TP_EVENT_FALLBACK", "TITLE_SHARPSHOOTER", "TITLE_CONQUEROR",
		"TITLE_KINGSLAYER", "TITLE_IRON_WALL", "TITLE_ASCENDANT",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var translated: String = TranslationServer.translate(k)
			if translated.is_empty() or translated == k:
				all_ok = false
				printerr("[FAIL] Missing Phase 9-B translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All Phase 9-B localization keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)
