extends SceneTree
## Headless unit tests for Phase 7F-B:
## - BoardView category icon & vote pin geometry, Act 2 ally selection, & grouped 1/3 -> 2/3 vote pins
## - HudPanel Single-Stage HUD (scores, +5 center badge, surrender lock/unlock, captain transfer, 4 team signals)
## - MatchManager 4 team signals + spam protection & LocalBotAI smart risk/signals
## - TurnRevealCard 6-player Open Answer binding & GoldenFinalPanel risk selector
## - OnboardingTracker 3 milestone tips + JSON persistence & memory fallback
## - OnlineMatchBridge new protocol handlers (votes, signals, captain transfer, surrender, risk, snapshot)
## - TR/EN/RU localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase7f_b_single_stage_ui.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const OnboardingTracker = preload("res://scripts/core/onboarding_tracker.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const GoldenFinalPanel = preload("res://scripts/ui/golden_final_panel.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 7F-B Single-Stage UI & Protocol Tests ===")
	_test_board_view_icons_pins_and_act2_selection()
	_test_hud_stage_scores_signals_and_quiet_controls()
	_test_phase7fc_timers_readable_names_and_clean_titles()
	_test_team_signals_spam_guard_and_bot_behavior()
	_test_turn_reveal_card_and_golden_final_panel()
	_test_onboarding_tracker_3_tips_and_fallback()
	_test_online_bridge_phase7fb_protocol()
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


func _test_board_view_icons_pins_and_act2_selection() -> void:
	var geo_ok: bool = true
	for tile_sz: float in [36.0, 48.0, 64.0, 96.0]:
		var tile_rect := Rect2(Vector2(50.0, 50.0), Vector2(tile_sz, tile_sz))
		var cat_rect: Rect2 = BoardView.get_category_icon_rect(tile_rect)
		var pin_rect: Rect2 = BoardView.get_vote_pin_badge_rect(tile_rect)
		var you_rect: Rect2 = BoardView.get_local_you_badge_rect(tile_rect)
		if not tile_rect.encloses(cat_rect) or not tile_rect.encloses(pin_rect):
			geo_ok = false
		if pin_rect.intersects(you_rect):
			geo_ok = false
	_assert_true(geo_ok, "BoardView category icon and vote pin rects fit inside tile and never overlap YOU badge")

	var board := BoardState.new()
	board.setup_default_board()
	var view := BoardView.new()
	view.size = Vector2(800, 1000)
	root.add_child(view)
	view.set_board_state(board, "alpha_0")
	view.set_act2_team_selection(GameTypes.Team.ALPHA, "alpha_0")
	view.set_interactive(true)

	var ally_picked: Array = []
	var vote_picked: Array = []
	view.ally_piece_selected.connect(func(pid: String) -> void: ally_picked.append(pid))
	view.team_vote_selected.connect(func(pid: String, coord: Vector2i) -> void: vote_picked.append({"pid": pid, "coord": coord}))

	var alpha_1_coord: Vector2i = board.get_piece("alpha_1").coord
	view._handle_tile_click(alpha_1_coord)
	_assert_true(
		ally_picked.size() == 1 and str(ally_picked[0]) == "alpha_1"
		and view.get_selected_piece_id() == "alpha_1"
		and view.is_suggesting_for_ally(),
		"Act 2 tapping friendly piece switches selected ally to alpha_1 and enables ally suggestion pin mode"
	)

	view._handle_tile_click(board.get_piece("alpha_0").coord)
	_assert_true(
		not view.is_suggesting_for_ally(),
		"Act 2 tapping own piece (alpha_0) switches back from ally suggestion pin mode"
	)
	view._handle_tile_click(alpha_1_coord)

	var moves_a1: Array[Vector2i] = MoveRules.get_valid_moves(board, "alpha_1")
	view.set_valid_moves(moves_a1)
	view._handle_tile_click(moves_a1[0])
	_assert_true(
		vote_picked.size() == 1 and str(vote_picked[0]["pid"]) == "alpha_1" and vote_picked[0]["coord"] == moves_a1[0],
		"Act 2 tapping valid square emits team_vote_selected for selected ally"
	)

	# Grouped vote pins: 2 votes on same move -> count=2, is_locked=true
	var votes := {
		"alpha_0": {"type": "move", "piece_id": "alpha_1", "target_coord": moves_a1[0]},
		"alpha_1": {"type": "move", "piece_id": "alpha_1", "target_coord": moves_a1[0]},
	}
	view.set_team_vote_pins(votes, {"type": "move", "piece_id": "alpha_1", "target_coord": moves_a1[0]})
	var pins: Array[Dictionary] = view.get_grouped_vote_pins()
	_assert_true(
		pins.size() == 1 and int(pins[0]["count"]) == 2 and bool(pins[0]["is_locked"]),
		"BoardView groups Act 2 team votes into 2/3 locked ghost pin"
	)

	root.remove_child(view)
	view.free()


func _test_hud_stage_scores_signals_and_quiet_controls() -> void:
	var hud := HudPanel.new()
	var top: PanelContainer = hud.create_top_panel()
	var bot: PanelContainer = hud.create_bottom_panel()
	root.add_child(top)
	root.add_child(bot)

	# Act 1 Turn 3 -> Surrender locked, signals hidden, captain transfer hidden
	hud.update_hud(3, TurnResolver.TurnPhase.SELECTION, 7.0, 7.0, 5, 5, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_SELECT_TARGET", GameTypes.Team.ALPHA)
	hud.update_stage_hud({
		"turn": 3,
		"act": GameTypes.MatchAct.ACT_1_OPENING,
		"active_piece_id": "alpha_1",
		"attacking_team": GameTypes.Team.ALPHA,
		"team_scores": {GameTypes.Team.ALPHA: 25, GameTypes.Team.BRAVO: 10},
		"team_captains": {},
		"center_owner": GameTypes.Team.ALPHA,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
	})
	_assert_true(
		hud.get_alpha_score_text().find("25") != -1 and hud.get_alpha_score_text().find("+5") != -1,
		"HudPanel displays Alpha live score and +5 Center Control badge"
	)
	_assert_true(not hud.is_surrender_button_enabled(), "Surrender button is locked before Turn 12")
	_assert_true(not hud.are_team_signals_visible(), "4 team signals are hidden during Act 1")

	# Act 2 Turn 12 (non-captain alpha_0) -> Surrender enabled, 4 signals visible, captain transfer visible
	hud.update_hud(12, TurnResolver.TurnPhase.SELECTION, 10.0, 10.0, 5, 5, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_SELECT_TARGET", GameTypes.Team.ALPHA)
	hud.update_stage_hud({
		"turn": 12,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"active_piece_id": "",
		"attacking_team": GameTypes.Team.BRAVO,
		"team_scores": {GameTypes.Team.ALPHA: 40, GameTypes.Team.BRAVO: 35},
		"team_captains": {GameTypes.Team.ALPHA: "alpha_1", GameTypes.Team.BRAVO: "bravo_0"},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
	})
	_assert_true(hud.is_surrender_button_enabled(), "Surrender button unlocks on Turn 12+")
	_assert_true(hud.are_team_signals_visible(), "4 team signal buttons are visible during Act 2 Selection")
	_assert_true(not hud.is_captain_transfer_visible(), "Change Leader button is hidden when opponent team is active")

	hud.update_stage_hud({
		"turn": 12,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"active_piece_id": "",
		"attacking_team": GameTypes.Team.ALPHA,
		"team_scores": {GameTypes.Team.ALPHA: 40, GameTypes.Team.BRAVO: 35},
		"team_captains": {GameTypes.Team.ALPHA: "alpha_1", GameTypes.Team.BRAVO: "bravo_0"},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
	})
	_assert_true(hud.is_captain_transfer_visible(), "Change Leader button is visible for non-captain teammate on own team turn in Act 2")

	root.remove_child(top)
	root.remove_child(bot)
	top.free()
	bot.free()


func _test_phase7fc_timers_readable_names_and_clean_titles() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([], [], "tr")

	_assert_true(
		is_equal_approx(mm.get_phase_duration(TurnResolver.TurnPhase.SELECTION), 12.0)
		and is_equal_approx(mm.get_phase_duration(TurnResolver.TurnPhase.QUESTION), 15.0)
		and is_equal_approx(mm.turn_resolver.get_phase_duration(TurnResolver.TurnPhase.SELECTION, GameTypes.MatchAct.ACT_2_TEAM_WAR), 18.0)
		and is_equal_approx(mm.turn_resolver.get_phase_duration(TurnResolver.TurnPhase.SELECTION, GameTypes.MatchAct.ACT_3_GOLDEN_FINAL), 15.0),
		"TurnResolver and MatchManager share SSOT durations (12s/18s/15s selection, 15s default question)"
	)

	mm.get_board().current_turn = 7
	_assert_true(
		is_equal_approx(mm.get_phase_duration(TurnResolver.TurnPhase.SELECTION), 18.0)
		and is_equal_approx(mm.get_phase_duration(TurnResolver.TurnPhase.QUESTION), 15.0),
		"Act 2 Selection is 18s and default Question is 15s"
	)

	mm.get_board().current_turn = 19
	_assert_true(
		is_equal_approx(mm.get_phase_duration(TurnResolver.TurnPhase.SELECTION), 15.0)
		and is_equal_approx(mm.get_phase_duration(TurnResolver.TurnPhase.QUESTION), 15.0),
		"Act 3 Golden Final Selection is 15s and default Question is 15s"
	)

	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var hud := HudPanel.new()
	var top: PanelContainer = hud.create_top_panel()
	var bot: PanelContainer = hud.create_bottom_panel()
	root.add_child(top)
	root.add_child(bot)

	var seats_sample := {
		"alpha_0": {"role": GameTypes.PieceRole.KNIGHT, "display_name": "", "is_bot": false},
		"alpha_1": {"role": GameTypes.PieceRole.BISHOP, "display_name": "", "is_bot": true},
		"alpha_2": {"role": GameTypes.PieceRole.ROOK, "display_name": "AlphaCap", "is_bot": false},
		"bravo_0": {"role": GameTypes.PieceRole.QUEEN, "display_name": "BravoCap", "is_bot": true},
	}
	hud.update_hud(2, TurnResolver.TurnPhase.SELECTION, 15.0, 15.0, 5, 5, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_SELECT_TARGET", GameTypes.Team.ALPHA)
	hud.update_stage_hud({
		"turn": 2,
		"act": GameTypes.MatchAct.ACT_1_OPENING,
		"active_piece_id": "alpha_1",
		"attacking_team": GameTypes.Team.BRAVO,
		"team_scores": {GameTypes.Team.ALPHA: 0, GameTypes.Team.BRAVO: 0},
		"team_captains": {},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
		"seats": seats_sample,
	})
	var actor_txt: String = hud.get_stage_actor_text()
	_assert_true(
		actor_txt.find("ALPHA_1") == -1 and actor_txt.find(TranslationServer.translate("STATS_BOT_LABEL")) != -1,
		"HUD active player displays readable Bot (Role) label instead of raw ALPHA_1"
	)

	hud.update_stage_hud({
		"turn": 8,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"active_piece_id": "",
		"attacking_team": GameTypes.Team.BRAVO,
		"team_scores": {GameTypes.Team.ALPHA: 20, GameTypes.Team.BRAVO: 15},
		"team_captains": {GameTypes.Team.ALPHA: "alpha_2", GameTypes.Team.BRAVO: "bravo_0"},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
		"seats": seats_sample,
	})
	var bravo_actor_txt: String = hud.get_stage_actor_text()
	_assert_true(
		bravo_actor_txt.find("BravoCap") != -1 and bravo_actor_txt.find("AlphaCap") == -1,
		"Bravo attacking turn displays Bravo's captain (BravoCap), not Alpha's captain"
	)

	hud.update_stage_hud({
		"turn": 20,
		"act": GameTypes.MatchAct.OVERTIME,
		"active_piece_id": "",
		"attacking_team": GameTypes.Team.NONE,
		"team_scores": {GameTypes.Team.ALPHA: 60, GameTypes.Team.BRAVO: 60},
		"team_captains": {},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
		"seats": seats_sample,
	})
	var ot_title: String = hud.get_turn_label_text()
	_assert_true(
		ot_title.count("Uzatma") == 1,
		"Overtime HUD header has no duplicate 'Uzatma' word (got '%s')" % ot_title
	)

	var card := TurnRevealCard.new()
	root.add_child(card)
	card.open_reveal({
		"turn": 19,
		"act": GameTypes.MatchAct.ACT_3_GOLDEN_FINAL,
		"category": "geography",
		"question_id": "",
		"seats": {},
		"team_scores_before": {},
		"team_scores_after": {},
	}, mm.get_question_bank(), seats_sample, "alpha_0")
	var rev_title: String = card.get_title_text()
	_assert_true(
		rev_title.find("#19") == -1 and rev_title.find("19/19") != -1,
		"TurnRevealCard title has no duplicate '#19' (got '%s')" % rev_title
	)

	# Act 3 Turn 19 SELECTION displays PHASE_RISK_SELECTION ("Risk Seçimi")
	hud.update_hud(19, TurnResolver.TurnPhase.SELECTION, 15.0, 15.0, 5, 5, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "ACT_3_GOLDEN_FINAL", GameTypes.Team.ALPHA)
	hud.update_stage_hud({
		"turn": 19,
		"act": GameTypes.MatchAct.ACT_3_GOLDEN_FINAL,
		"team_scores": {GameTypes.Team.ALPHA: 40, GameTypes.Team.BRAVO: 40},
		"team_captains": {},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
		"seats": seats_sample,
	})
	_assert_true(
		hud.get_phase_label_text() == TranslationServer.translate("PHASE_RISK_SELECTION"),
		"Turn 19 SELECTION displays Risk Selection phase label instead of Square Selection"
	)

	# Act 2 Lock Move button: disabled before vote, enabled after human vote
	hud.update_hud(7, TurnResolver.TurnPhase.SELECTION, 18.0, 18.0, 5, 5, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_ACT2_TEAM_VOTE", GameTypes.Team.ALPHA)
	hud.update_stage_hud({
		"turn": 7,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"attacking_team": GameTypes.Team.ALPHA,
		"team_scores": {GameTypes.Team.ALPHA: 20, GameTypes.Team.BRAVO: 15},
		"team_captains": {GameTypes.Team.ALPHA: "alpha_0", GameTypes.Team.BRAVO: "bravo_0"},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
		"human_has_voted": false,
		"human_lock_confirmed": false,
		"seats": seats_sample,
	})
	var lock_disabled_before: bool = hud.is_lock_move_button_visible() and not hud.is_lock_move_button_enabled()
	hud.update_stage_hud({
		"turn": 7,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"attacking_team": GameTypes.Team.ALPHA,
		"team_scores": {GameTypes.Team.ALPHA: 20, GameTypes.Team.BRAVO: 15},
		"team_captains": {GameTypes.Team.ALPHA: "alpha_0", GameTypes.Team.BRAVO: "bravo_0"},
		"center_owner": GameTypes.Team.NONE,
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
		"human_has_voted": true,
		"human_lock_confirmed": false,
		"seats": seats_sample,
	})
	var lock_enabled_after: bool = hud.is_lock_move_button_enabled()
	_assert_true(
		lock_disabled_before and lock_enabled_after,
		"Act 2 Lock Move button is disabled before voting and enabled once human places a vote"
	)

	root.remove_child(card)
	card.free()
	root.remove_child(top)
	root.remove_child(bot)
	top.free()
	bot.free()
	TranslationServer.set_locale(prev_locale)


func _test_team_signals_spam_guard_and_bot_behavior() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([], [], "en")

	var emitted_signals: Array = []
	mm.team_signal_emitted.connect(func(team: int, pid: String, sid: int) -> void:
		emitted_signals.append({"team": team, "pid": pid, "sid": sid})
	)

	var s1: Dictionary = mm.send_team_signal("alpha_0", GameTypes.TeamSignal.GOT_THIS)
	var s2: Dictionary = mm.send_team_signal("alpha_0", GameTypes.TeamSignal.HOLD_CENTER)
	var s3: Dictionary = mm.send_team_signal("alpha_0", GameTypes.TeamSignal.PUSH_KING)
	_assert_true(
		bool(s1.get("ok", false)) and bool(s2.get("ok", false))
		and not bool(s3.get("ok", true)) and str(s3.get("reason", "")) == "signal_rate_limited"
		and emitted_signals.size() == 2,
		"MatchManager enforces per-turn team signal spam guard (max 2 per turn)"
	)

	var bot := LocalBotAI.new()
	# LocalBotAI staggers allied bots (>= 2.0s) in Act 2 when a human is on the team
	mm.get_board().current_turn = 7
	bot.configure("alpha_0", 0.72)
	bot.on_phase_started(TurnResolver.TurnPhase.SELECTION, mm)
	bot.tick(1.0, mm)
	_assert_true(
		mm.get_team_move_votes().is_empty(),
		"Act 2 allied bots do not immediately lock 2/3 majority at 1.0s while human is deciding"
	)

	# LocalBotAI smart risk selection on Turn 19
	mm.get_board().current_turn = 19
	mm.team_scores[GameTypes.Team.ALPHA] = 80
	mm.team_scores[GameTypes.Team.BRAVO] = 40
	_assert_true(
		bot._pick_smart_risk_multiplier(mm, GameTypes.Team.BRAVO) == GameTypes.RiskMultiplier.ALL_IN
		and bot._pick_smart_risk_multiplier(mm, GameTypes.Team.ALPHA) == GameTypes.RiskMultiplier.SAFE,
		"LocalBotAI picks x3 All-In when trailing >=20 and x1 Safe when leading >=25"
	)


func _test_turn_reveal_card_and_golden_final_panel() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	mm.start_match([], [], "en")
	mm.get_board().current_turn = 19
	mm.team_scores[GameTypes.Team.ALPHA] = 50
	mm.team_scores[GameTypes.Team.BRAVO] = 40

	var gf_panel := GoldenFinalPanel.new()
	root.add_child(gf_panel)
	var selected_mults: Array = []
	gf_panel.risk_selected.connect(func(m: int) -> void: selected_mults.append(m))
	gf_panel.open_panel("science", 50, 40, GameTypes.Team.ALPHA)
	_assert_true(
		gf_panel.visible and gf_panel.get_displayed_category() == "science",
		"GoldenFinalPanel opens with open category and live score gap"
	)
	gf_panel._btn_x2.pressed.emit()
	_assert_true(
		selected_mults.size() == 1 and int(selected_mults[0]) == GameTypes.RiskMultiplier.BOLD
		and gf_panel.get_selected_multiplier() == GameTypes.RiskMultiplier.BOLD,
		"GoldenFinalPanel locks x2 Bold and emits risk_selected(2)"
	)
	root.remove_child(gf_panel)
	gf_panel.free()

	mm.submit_risk_multiplier(GameTypes.Team.ALPHA, GameTypes.RiskMultiplier.BOLD)
	mm.submit_risk_multiplier(GameTypes.Team.BRAVO, GameTypes.RiskMultiplier.SAFE)
	var assigned: Dictionary = mm.advance_to_question_phase()
	var q_id: String = str(assigned["alpha_0"]["id"])
	var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var correct_ans: Variant = raw_q.get("correct_index", 0)
	if str(raw_q.get("type", "")) == "numeric_estimation":
		correct_ans = float(raw_q.get("correct_value", 0.0))
	elif str(raw_q.get("type", "")) == "mate_in_1" or str(raw_q.get("type", "")) == "chess_tactic":
		correct_ans = str(raw_q.get("solution_uci", ""))

	for pid: String in ["alpha_0", "alpha_1", "alpha_2", "bravo_0"]:
		mm.submit_answer(pid, correct_ans, 900)
	var summary: Dictionary = mm.resolve_current_turn()
	var reveal_data: Dictionary = summary.get("reveal_data", {})

	var card := TurnRevealCard.new()
	root.add_child(card)
	card.open_reveal(reveal_data, mm.get_question_bank(), mm.get_match_stats().to_dict().get("seats", {}), "alpha_0")
	var rows: Dictionary = card.get_displayed_seat_rows()
	_assert_true(
		card.visible
		and (rows.get(GameTypes.Team.ALPHA, []) as Array).size() == 3
		and (rows.get(GameTypes.Team.BRAVO, []) as Array).size() == 3,
		"TurnRevealCard binds 6-player Open Answer rows (3 Alpha + 3 Bravo) on Turn 19"
	)
	root.remove_child(card)
	card.free()


func _test_onboarding_tracker_3_tips_and_fallback() -> void:
	var tmp_path: String = "/tmp/test_onboarding_7fb.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var tracker := OnboardingTracker.new()
	tracker.configure_persistence(tmp_path, true)
	tracker.reset_state(true)

	_assert_true(tracker.should_show_tip_for_turn(1) == "TIP_ACT1_OPENING", "Turn 1 shows TIP_ACT1_OPENING")
	_assert_true(tracker.should_show_tip_for_turn(2) == "", "Turn 2 has no onboarding tip")
	_assert_true(tracker.should_show_tip_for_turn(7) == "TIP_ACT2_TEAM_WAR", "Turn 7 shows TIP_ACT2_TEAM_WAR")
	_assert_true(tracker.should_show_tip_for_turn(19) == "TIP_ACT3_GOLDEN_FINAL", "Turn 19 shows TIP_ACT3_GOLDEN_FINAL")

	tracker.mark_turn_tip_seen(1)
	var tracker2 := OnboardingTracker.new()
	tracker2.configure_persistence(tmp_path, true)
	tracker2.load_state()
	_assert_true(
		tracker2.should_show_tip_for_turn(1) == "" and tracker2.should_show_tip_for_turn(7) == "TIP_ACT2_TEAM_WAR",
		"OnboardingTracker persists seen tips across instances"
	)
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	# Unwritable user:// fallback test
	var mem_tracker := OnboardingTracker.new()
	mem_tracker.configure_persistence("user://onboarding_state.json", true)
	mem_tracker.mark_turn_tip_seen(1)
	_assert_true(mem_tracker.should_show_tip_for_turn(1) == "", "Unwritable user:// path falls back safely to in-memory tracking")


func _test_online_bridge_phase7fb_protocol() -> void:
	var net := NetworkManager.new()
	net.init_empty_seats()
	net.server_register_player(1, "HostA1", "en")
	net.server_register_player(202, "ClientA2", "en")
	net.server_set_player_team(202, GameTypes.Team.ALPHA)
	net.server_fill_open_seats_with_bots(1)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "en")

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = 7 # Act 2 Alpha attacking
	mm._elect_initial_captains_for_act2()

	var move_target: Vector2i = MoveRules.get_valid_moves(mm.get_board(), "alpha_0")[0]
	var v1: Dictionary = bridge.server_handle_team_move_vote(1, "alpha_0", move_target)
	var v2: Dictionary = bridge.server_handle_team_move_vote(202, "alpha_0", move_target)
	_assert_true(
		bool(v1.get("accepted", false)) and bool(v2.get("locked", false)),
		"OnlineMatchBridge server_handle_team_move_vote locks 2/3 majority"
	)

	var sig_res: Dictionary = bridge.server_handle_team_signal(1, GameTypes.TeamSignal.HOLD_CENTER)
	_assert_true(bool(sig_res.get("ok", false)), "OnlineMatchBridge server_handle_team_signal succeeds")

	var snap: Dictionary = bridge.get_stage_snapshot()
	_assert_true(int(snap.get("turn", 0)) == 7 and int(snap.get("act", 0)) == GameTypes.MatchAct.ACT_2_TEAM_WAR, "OnlineMatchBridge exposes live stage snapshot")

	mm.get_board().current_turn = 12
	var surr_init: Dictionary = bridge.server_handle_surrender(1)
	var surr_vote: Dictionary = bridge.server_handle_surrender_vote(202, true)
	_assert_true(
		bool(surr_init.get("pending_unanimity", false)) and bool(surr_vote.get("surrendered", false)),
		"OnlineMatchBridge coordinates multi-human surrender unanimity"
	)

	bridge._apply_turn_resolution({"reveal_data": {"question_id": "mc_01"}}, mm.get_board().to_dict(), TurnResolver.TurnPhase.SELECTION)
	_assert_true(
		is_equal_approx(bridge.get_phase_duration(), GameTypes.REVEAL_CARD_DURATION_SECONDS),
		"OnlineMatchBridge syncs resolution duration to REVEAL_CARD_DURATION_SECONDS (5.0s) when reveal_data has question_id"
	)

	bridge.free()
	net.free()


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"SIGNAL_GOT_THIS", "SIGNAL_PUSH_KING", "SIGNAL_HOLD_CENTER", "SIGNAL_PLAY_SAFE",
		"UI_BTN_SURRENDER", "UI_BTN_CAPTAIN_TRANSFER", "UI_BTN_AGREE", "UI_BTN_DECLINE", "UI_BTN_CONTINUE",
		"HUD_SCORE_PTS", "HUD_CENTER_BONUS_BADGE", "HUD_CAPTAIN_LABEL", "HUD_ACTIVE_PLAYER_LABEL",
		"HUD_TURN_OF_19", "HUD_OVERTIME_TURN",
		"REVEAL_TITLE", "REVEAL_CORRECT_ANSWER", "REVEAL_NO_ANSWER", "REVEAL_TILE_CAPTURED",
		"REVEAL_ATTACK_BLOCKED", "REVEAL_RISK_SUMMARY",
		"GOLDEN_FINAL_TITLE", "GOLDEN_FINAL_CATEGORY_FMT", "GOLDEN_FINAL_GAP_FMT",
		"GOLDEN_FINAL_LOCKED_FMT", "GOLDEN_FINAL_STAKE_FMT",
		"SURRENDER_VOTE_BANNER", "TIP_ACT1_OPENING", "TIP_ACT2_TEAM_WAR", "TIP_ACT3_GOLDEN_FINAL",
		"PHASE_RISK_SELECTION", "UI_BTN_LOCK_MOVE", "BOARD_ACT2_TEAM_VOTE", "BOARD_ACT2_ALLY_PIN", "BOARD_ACT2_VOTE_READY",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var translated: String = TranslationServer.translate(k)
			if translated.is_empty() or translated == k:
				all_ok = false
				printerr("[FAIL] Missing translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All Phase 7F-B localization keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)
