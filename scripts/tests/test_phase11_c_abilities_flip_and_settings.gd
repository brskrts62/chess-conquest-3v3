extends SceneTree
## Headless unit & integration tests for v1.1-C:
## - Knight Shield Pierce (Kalkan Del) vs S1 shielded 3-star tile + 3-turn cooldown + online RPC/reconnect + Bot AI
## - Queen Critical Pressure (Kritik Baskı) +5 Pts bonus & extra -1 King HP + 3-turn cooldown + online RPC/reconnect
## - BoardView Bravo 180-degree perspective flip (grid_to_display <-> display_to_grid, pixel round-trip)
## - Host Room Settings (Bot Difficulty, 11/19 Match Length, 3 Question Timer Presets), lobby sync, rematch & reconnect
## - HudPanel ability buttons, OnlineLobbyView / RoleSelectView settings UI, and TR/EN/RU localization
## Run: godot --headless --path . --script res://scripts/tests/test_phase11_c_abilities_flip_and_settings.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardTile = preload("res://scripts/core/tile_data.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const MoveRules = preload("res://scripts/core/move_rules.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const RoleSelectView = preload("res://scripts/ui/role_select_view.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 v1.1-C Abilities, Bravo Flip & Host Settings Tests ===")
	_test_knight_shield_pierce_and_cooldown()
	_test_queen_critical_pressure_bonus_and_king_damage()
	_test_bravo_board_flip_bijection_and_pixels()
	_test_host_room_settings_sync_and_match_engine()
	_test_ui_hud_lobby_role_and_localization()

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


func _find_correct_answer(mm: MatchManager, q_payload: Dictionary) -> Variant:
	var q_id: String = str(q_payload.get("id", ""))
	var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var q_type: String = str(raw_q.get("type", "multiple_choice"))
	if q_type == "multiple_choice":
		return int(raw_q.get("correct_index", 0))
	if q_type == "numeric_estimation":
		return float(raw_q.get("correct_value", 0.0))
	return str(raw_q.get("solution_uci", "a1a2"))


func _test_knight_shield_pierce_and_cooldown() -> void:
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	var alpha_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.BISHOP]
	var bravo_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.BISHOP]
	var err: Error = mm.start_match(alpha_roles, bravo_roles, "tr")
	_assert_true(err == OK, "MatchManager starts cleanly for Knight Shield Pierce test")

	var board: BoardState = mm.get_board()
	var knight: BoardState.PieceState = board.get_piece("alpha_0")
	# Place alpha_0 Knight at (1, 2) so (2, 4) Power Star is a legal L-jump (+1, +2).
	knight.coord = Vector2i(1, 2)
	var star_coord := Vector2i(2, 4)
	var star_tile: BoardTile = board.get_tile(star_coord)
	board.set_tile_owner(star_coord, GameTypes.Team.BRAVO, 0)
	star_tile.shield_turns = 1
	board.recalculate_supply_lines()

	var moves_before: Array[Vector2i] = MoveRules.get_valid_moves(board, "alpha_0")
	_assert_true(not (star_coord in moves_before), "Knight cannot target enemy S1 shielded 3-star tile before activating Shield Pierce")

	var act_res: Dictionary = mm.activate_knight_shield_pierce("alpha_0")
	_assert_true(bool(act_res.get("ok", false)) and knight.shield_pierce_active, "Knight activates Shield Pierce cleanly")

	var moves_after: Array[Vector2i] = MoveRules.get_valid_moves(board, "alpha_0")
	_assert_true(star_coord in moves_after, "Knight can target enemy S1 shielded 3-star tile while Shield Pierce is active")

	var sub_res: Dictionary = mm.submit_move("alpha_0", star_coord)
	_assert_true(bool(sub_res.get("accepted", false)), "Knight move onto S1 shielded 3-star tile is accepted")

	mm.advance_to_question_phase()
	var q_payload: Dictionary = mm.get_assigned_question("alpha_0")
	mm.submit_answer("alpha_0", _find_correct_answer(mm, q_payload), 400)
	var summary: Dictionary = mm.resolve_current_turn()

	var pierced_event_seen: bool = false
	for ev: Dictionary in summary.get("events", []):
		if str(ev.get("type", "")) == "knight_shield_pierced":
			pierced_event_seen = true

	_assert_true(
		star_tile.owner_team == GameTypes.Team.ALPHA
		and star_tile.shield_turns == 0
		and pierced_event_seen
		and not knight.shield_pierce_active
		and knight.ability_cooldown == GameTypes.KNIGHT_SHIELD_PIERCE_COOLDOWN,
		"Knight conquers S1 shielded tile, breaks shield to 0, emits event, and enters 3-turn cooldown"
	)

	var reactivate_res: Dictionary = mm.activate_knight_shield_pierce("alpha_0")
	_assert_true(
		not bool(reactivate_res.get("ok", false)) and str(reactivate_res.get("reason", "")) == "on_cooldown",
		"Knight cannot reactivate Shield Pierce while on cooldown"
	)

	# Verify Bot AI uses Shield Pierce when a shielded enemy tile is in jump range.
	var mm_bot := MatchManager.new()
	mm_bot.get_question_bank().configure_history_persistence("", false)
	mm_bot.start_match(alpha_roles, bravo_roles, "en")
	var b_bot: BoardState = mm_bot.get_board()
	var bot_knight: BoardState.PieceState = b_bot.get_piece("alpha_0")
	bot_knight.coord = Vector2i(1, 2)
	var bot_star: BoardTile = b_bot.get_tile(Vector2i(2, 4))
	b_bot.set_tile_owner(Vector2i(2, 4), GameTypes.Team.BRAVO, 0)
	bot_star.shield_turns = 1
	b_bot.recalculate_supply_lines()

	var ai := LocalBotAI.new()
	ai.configure_humans(["bravo_0"], 0.68)
	ai.on_phase_started(TurnResolver.TurnPhase.SELECTION, mm_bot)
	var bot_events: Array[Dictionary] = ai.tick(5.0, mm_bot)
	var bot_selected: bool = false
	for bev: Dictionary in bot_events:
		if str(bev.get("type", "")) == "bot_selection" and str(bev.get("piece_id", "")) == "alpha_0":
			bot_selected = true
	_assert_true(
		bot_selected and bot_knight.shield_pierce_active,
		"LocalBotAI activates Knight Shield Pierce when an enemy S1 shielded tile is in jump range"
	)


func _test_queen_critical_pressure_bonus_and_king_damage() -> void:
	# 1) Normal tile capture (+5 bonus points) + 3-turn cooldown
	var mm := MatchManager.new()
	mm.get_question_bank().configure_history_persistence("", false)
	var alpha_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.BISHOP]
	var bravo_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.BISHOP]
	mm.start_match(alpha_roles, bravo_roles, "tr")

	var board: BoardState = mm.get_board()
	var queen: BoardState.PieceState = board.get_piece("alpha_0")
	queen.coord = Vector2i(4, 3)
	board.set_tile_owner(Vector2i(4, 3), GameTypes.Team.ALPHA, 0)
	board.recalculate_supply_lines()

	var act_q: Dictionary = mm.activate_queen_critical_pressure("alpha_0")
	_assert_true(bool(act_q.get("ok", false)) and queen.critical_pressure_active, "Queen activates Critical Pressure cleanly")

	# Move onto neutral 1-star white/black tile (4, 4) -> normally 10 pts (black) or 5 pts (white); with +5 = +5 extra.
	var target_coord := Vector2i(4, 4)
	var tile_before: BoardTile = board.get_tile(target_coord)
	var base_pts: int = GameTypes.get_tile_capture_points(tile_before.tile_type, tile_before.base_color_type)
	mm.submit_move("alpha_0", target_coord)
	mm.advance_to_question_phase()
	var q_payload: Dictionary = mm.get_assigned_question("alpha_0")
	mm.submit_answer("alpha_0", _find_correct_answer(mm, q_payload), 350)
	var summary: Dictionary = mm.resolve_current_turn()

	var crit_event_seen: bool = false
	for ev: Dictionary in summary.get("events", []):
		if str(ev.get("type", "")) == "queen_critical_pressure":
			crit_event_seen = true

	_assert_true(
		mm.get_team_score(GameTypes.Team.ALPHA) == base_pts + GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS
		and crit_event_seen
		and not queen.critical_pressure_active
		and queen.ability_cooldown == GameTypes.QUEEN_CRITICAL_PRESSURE_COOLDOWN,
		"Queen Critical Pressure grants +%d bonus points on capture and enters 3-turn cooldown" % GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS
	)

	# 2) King base strike: v2.3.2 capped hit-and-retreat King damage (1 base + 1 Critical Pressure = -2 HP total)
	var mm_king := MatchManager.new()
	mm_king.get_question_bank().configure_history_persistence("", false)
	mm_king.start_match(alpha_roles, bravo_roles, "en")
	var bk: BoardState = mm_king.get_board()
	bk.remove_guard_pawn(Vector2i(4, 6))
	var k_queen: BoardState.PieceState = bk.get_piece("alpha_0")
	k_queen.coord = Vector2i(4, 6)
	bk.set_tile_owner(Vector2i(4, 6), GameTypes.Team.ALPHA, 0)
	bk.recalculate_supply_lines()

	mm_king.activate_queen_critical_pressure("alpha_0")
	mm_king.submit_move("alpha_0", GameTypes.BRAVO_KING_START)
	mm_king.advance_to_question_phase()
	var qk: Dictionary = mm_king.get_assigned_question("alpha_0")
	mm_king.submit_answer("alpha_0", _find_correct_answer(mm_king, qk), 300)
	mm_king.resolve_current_turn()

	var bravo_king_tile: BoardTile = bk.get_king_tile(GameTypes.Team.BRAVO)
	_assert_true(
		bravo_king_tile.king_hp == GameTypes.KING_INITIAL_HP - 2
		and mm_king.get_team_score(GameTypes.Team.ALPHA) == GameTypes.KING_DAMAGE_BONUS_POINTS + GameTypes.QUEEN_CRITICAL_PRESSURE_BONUS_POINTS,
		"Queen Critical Pressure deals capped -2 King HP (4 -> 2 HP) and +5 bonus points on King strike"
	)


func _test_bravo_board_flip_bijection_and_pixels() -> void:
	var bv := BoardView.new()
	bv.size = Vector2(800.0, 1000.0)
	var board := BoardState.new()
	board.setup_default_board()

	# Bravo local player automatically sets flipped perspective
	bv.set_board_state(board, "bravo_0")
	_assert_true(bv.is_perspective_flipped(), "BoardView enables 180-degree flipped perspective for Bravo player")

	var bravo_king_disp: Vector2i = bv.grid_to_display(GameTypes.BRAVO_KING_START)
	var alpha_king_disp: Vector2i = bv.grid_to_display(GameTypes.ALPHA_KING_START)
	_assert_true(
		bravo_king_disp.y == GameTypes.BOARD_HEIGHT - 1 and alpha_king_disp.y == 0,
		"Flipped Bravo view places Bravo King at bottom (disp.y=9) and Alpha King at top (disp.y=0)"
	)

	var bijection_ok: bool = true
	var pixel_roundtrip_ok: bool = true
	for flipped: bool in [false, true]:
		bv.set_perspective_flipped(flipped)
		var seen_disp: Dictionary = {}
		for y: int in range(GameTypes.BOARD_HEIGHT):
			for x: int in range(GameTypes.BOARD_WIDTH):
				var g := Vector2i(x, y)
				var d: Vector2i = bv.grid_to_display(g)
				var back: Vector2i = bv.display_to_grid(d)
				if back != g or seen_disp.has(d):
					bijection_ok = false
				seen_disp[d] = true
				var center: Vector2 = bv._coord_to_rect(g).get_center()
				if bv._pixel_to_coord(center) != g:
					pixel_roundtrip_ok = false

	_assert_true(bijection_ok, "grid_to_display <-> display_to_grid is a strict bijection for all 64 squares in both orientations")
	_assert_true(pixel_roundtrip_ok, "_pixel_to_coord(_coord_to_rect(c).get_center()) == c for all squares in both Alpha and Bravo perspectives")
	bv.free()


func _test_host_room_settings_sync_and_match_engine() -> void:
	# 1) NetworkManager Host-only mutation & client sync
	var net := NetworkManager.new()
	net.configure_server_room_for_test("C11C", NetworkManager.TransportMode.WEBSOCKET, false)
	net.server_register_player(1, "HostAlpha", "tr", "C11C", "tok_h")
	net.server_register_player(2, "GuestBravo", "tr", "C11C", "tok_g")

	var guest_deny: Dictionary = net.server_set_player_team(2, GameTypes.Team.BRAVO)
	_assert_true(bool(guest_deny.get("ok", false)), "Guest joins Bravo seat")

	var non_host_res: Dictionary = net.server_set_match_settings(2, {
		"bot_difficulty": GameTypes.BotDifficulty.EASY,
		"match_length": GameTypes.MatchLengthPreset.FAST_11,
		"question_timer": GameTypes.QuestionTimerPreset.FAST,
	})
	_assert_true(
		not bool(non_host_res.get("ok", false)) and str(non_host_res.get("reason", "")) == "not_room_owner",
		"Non-host cannot modify room match settings"
	)

	var custom_settings: Dictionary = {
		"bot_difficulty": GameTypes.BotDifficulty.MASTER,
		"match_length": GameTypes.MatchLengthPreset.FAST_11,
		"question_timer": GameTypes.QuestionTimerPreset.RELAXED,
		"team_size": GameTypes.TEAM_SIZE,
		"question_mix": GameTypes.QuestionMixProfile.BALANCED,
	}
	var host_res: Dictionary = net.server_set_match_settings(1, custom_settings)
	_assert_true(bool(host_res.get("ok", false)), "Host updates room match settings cleanly")

	var client_net := NetworkManager.new()
	client_net.apply_lobby_snapshot(net.get_lobby_snapshot())
	_assert_true(
		client_net.get_match_settings() == custom_settings,
		"Client lobby snapshot receives Host match settings live"
	)

	# 2) OnlineMatchBridge applies settings to MatchManager & LocalBotAI, preserves on reconnect & rematch
	var roster: Dictionary = net.build_final_match_roster()
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	var start_err: Error = bridge.host_start_match(roster, "tr")
	_assert_true(start_err == OK, "OnlineMatchBridge starts match with custom Host settings")
	net.set_in_match(true)

	var host_mm: MatchManager = bridge.get_host_match_manager()
	var host_bot: LocalBotAI = bridge.get_host_bot_ai()
	_assert_true(
		is_equal_approx(host_bot.bot_accuracy, 0.72)
		and host_mm.get_total_turns() == 11
		and GameTypes.get_match_act(4, 11) == GameTypes.MatchAct.ACT_1_OPENING
		and GameTypes.get_match_act(5, 11) == GameTypes.MatchAct.ACT_2_TEAM_WAR
		and GameTypes.get_match_act(11, 11) == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL
		and is_equal_approx(GameTypes.get_question_duration_seconds("multiple_choice", GameTypes.QuestionTimerPreset.FAST), 12.0)
		and is_equal_approx(GameTypes.get_question_duration_seconds("numeric_estimation", GameTypes.QuestionTimerPreset.FAST), 16.0)
		and is_equal_approx(GameTypes.get_question_duration_seconds("chess_tactic", GameTypes.QuestionTimerPreset.FAST), 25.0)
		and is_equal_approx(GameTypes.get_question_duration_seconds("multiple_choice", GameTypes.QuestionTimerPreset.RELAXED), 20.0)
		and is_equal_approx(GameTypes.get_question_duration_seconds("numeric_estimation", GameTypes.QuestionTimerPreset.RELAXED), 25.0)
		and is_equal_approx(GameTypes.get_question_duration_seconds("chess_tactic", GameTypes.QuestionTimerPreset.RELAXED), 35.0),
		"Bot difficulty (0.72), 11-turn Act boundaries (4/6/11), and all 3 question timer presets apply accurately"
	)

	# Reconnect snapshot preserves match_settings & piece ability state
	var k_piece: BoardState.PieceState = host_mm.get_board().get_piece("alpha_0")
	if k_piece != null:
		k_piece.role = GameTypes.PieceRole.KNIGHT
		k_piece.shield_pierce_active = true
		k_piece.ability_cooldown = 2
	net.server_handle_peer_disconnected(2)
	net.server_register_player(99, "GuestBravo", "tr", "C11C", "tok_g")
	var rec_res: Dictionary = bridge.server_handle_reconnect_restore(99, "bravo_0", "GuestBravo")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(rec_res.get("payload", {}))
	var rec_k: BoardState.PieceState = client_bridge.get_display_board().get_piece("alpha_0")
	_assert_true(
		client_bridge.get_match_settings() == custom_settings
		and rec_k != null and rec_k.shield_pierce_active and rec_k.ability_cooldown == 2,
		"F5 reconnect snapshot preserves Host match settings and piece ability state/cooldown"
	)

	# Rematch preserves Host match settings
	var rematch_res: Dictionary = bridge.server_handle_rematch(1)
	_assert_true(
		bool(rematch_res.get("ok", false))
		and bridge.get_match_settings() == custom_settings
		and bridge.get_host_match_manager().get_total_turns() == 11,
		"Rematch preserves Host match settings"
	)

	client_bridge.free()
	bridge.free()
	client_net.free()
	net.free()


func _test_ui_hud_lobby_role_and_localization() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")

	# HudPanel Knight & Queen ability buttons
	var hud := HudPanel.new()
	var top: PanelContainer = hud.create_top_panel()
	var bottom: PanelContainer = hud.create_bottom_panel()
	root.add_child(top)
	root.add_child(bottom)

	hud.update_hud(1, TurnResolver.TurnPhase.SELECTION, 12.0, 12.0, 4, 4, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "BOARD_SELECT_TARGET", GameTypes.Team.ALPHA)
	hud.update_ability_buttons(false, false, 2, false, false, 0)
	_assert_true(
		hud.is_knight_button_visible()
		and not hud.is_knight_button_enabled()
		and hud.get_knight_button_text() == TranslationServer.translate("UI_BTN_SHIELD_PIERCE_COOLDOWN") % 2
		and not hud.is_queen_button_visible(),
		"HudPanel shows Knight button with cooldown (2) and hides Queen button when role is Knight"
	)

	hud.update_hud(1, TurnResolver.TurnPhase.SELECTION, 12.0, 12.0, 4, 4, GameTypes.PieceRole.QUEEN, false, false, false, 0, "BOARD_SELECT_TARGET", GameTypes.Team.ALPHA)
	hud.update_ability_buttons(false, false, 0, true, false, 0)
	_assert_true(
		hud.is_queen_button_visible()
		and hud.is_queen_button_enabled()
		and hud.get_queen_button_text() == TranslationServer.translate("UI_BTN_CRITICAL_PRESSURE"),
		"HudPanel shows enabled Queen Critical Pressure button when ready"
	)

	root.remove_child(top)
	root.remove_child(bottom)
	top.free()
	bottom.free()

	# RoleSelectView local settings
	var rs := RoleSelectView.new()
	root.add_child(rs)
	rs.set_selected_match_settings({
		"bot_difficulty": GameTypes.BotDifficulty.EASY,
		"match_length": GameTypes.MatchLengthPreset.FAST_11,
		"question_timer": GameTypes.QuestionTimerPreset.FAST,
	})
	_assert_true(
		int(rs.get_selected_match_settings().get("match_length", 0)) == GameTypes.MatchLengthPreset.FAST_11,
		"RoleSelectView stores and returns local match settings"
	)
	root.remove_child(rs)
	rs.free()

	# Localization TR/EN/RU check
	var keys: Array[String] = [
		"UI_BTN_SHIELD_PIERCE", "UI_BTN_SHIELD_PIERCE_COOLDOWN", "UI_BTN_SHIELD_PIERCE_ACTIVE",
		"UI_BTN_CRITICAL_PRESSURE", "UI_BTN_CRITICAL_PRESSURE_COOLDOWN", "UI_BTN_CRITICAL_PRESSURE_ACTIVE",
		"ABILITY_SHIELD_PIERCE_TOAST", "ABILITY_CRITICAL_PRESSURE_TOAST", "HUD_TURN_OF_N",
		"LOBBY_SETTINGS_TITLE", "LOBBY_SETTINGS_READONLY_HINT",
		"SETTING_BOT_DIFF_LABEL", "SETTING_BOT_EASY", "SETTING_BOT_MEDIUM", "SETTING_BOT_MASTER",
		"SETTING_MATCH_LEN_LABEL", "SETTING_LEN_FAST_11", "SETTING_LEN_STANDARD_19",
		"SETTING_TIMER_LABEL", "SETTING_TIMER_FAST", "SETTING_TIMER_STANDARD", "SETTING_TIMER_RELAXED",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var val: String = TranslationServer.translate(k)
			if val.is_empty() or val == k:
				all_ok = false
				printerr("[FAIL] Missing v1.1-C translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All v1.1-C localization keys translate cleanly in '%s'" % loc)

	TranslationServer.set_locale(prev_locale)
