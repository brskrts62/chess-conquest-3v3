extends SceneTree
## Headless network protocol, lobby seat assignment, bot-fill, disconnect takeover,
## and server-authoritative OnlineMatchBridge tests.
## Run: godot --headless --path . --script res://scripts/tests/test_network_protocol.gd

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

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Network Protocol Tests ===")
	_test_enet_defaults_and_lobby_seats()
	_test_team_switch_role_sync_and_bot_fill()
	_test_board_state_serialization_roundtrip()
	_test_authoritative_match_bridge_and_validation()
	_test_mid_match_disconnect_bot_takeover()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_enet_defaults_and_lobby_seats() -> void:
	var enet := ENetMultiplayerPeer.new()
	_assert_true(enet != null, "ENetMultiplayerPeer instantiates cleanly")
	_assert_true(
		NetworkManager.DEFAULT_PORT == 7777
		and NetworkManager.DEFAULT_HOST == "127.0.0.1"
		and NetworkManager.MAX_PLAYERS == 10,
		"NetworkManager defaults match 127.0.0.1:7777 and max 10 players (5v5)"
	)

	var net := NetworkManager.new()
	net.init_empty_seats()

	var reg1: Dictionary = net.server_register_player(1, "HostAlice", "tr")
	var reg2: Dictionary = net.server_register_player(2001, "ClientBob", "en")
	var reg3: Dictionary = net.server_register_player(2002, "ClientIvan", "ru")

	_assert_true(
		bool(reg1.get("ok", false)) and str(reg1.get("piece_id", "")) == "alpha_0",
		"Host peer 1 assigned to alpha_0"
	)
	_assert_true(
		bool(reg2.get("ok", false)) and str(reg2.get("piece_id", "")) == "bravo_0",
		"Second peer balanced onto bravo_0"
	)
	_assert_true(
		bool(reg3.get("ok", false)) and str(reg3.get("piece_id", "")) == "alpha_1",
		"Third peer balanced onto alpha_1"
	)
	_assert_true(net.get_human_player_count() == 3, "Lobby tracks 3 registered human peers")
	net.free()


func _test_team_switch_role_sync_and_bot_fill() -> void:
	var host_net := NetworkManager.new()
	host_net.init_empty_seats()
	host_net.server_register_player(1, "Host", "en")
	host_net.server_register_player(2, "P2", "en")
	host_net.server_register_player(3, "P3", "tr")
	host_net.server_register_player(4, "P4", "ru")

	# Currently Alpha has peers 1, 3 and Bravo has peers 2, 4.
	var sw_ok: Dictionary = host_net.server_set_player_team(2, GameTypes.Team.ALPHA)
	_assert_true(
		bool(sw_ok.get("ok", false)) and str(sw_ok.get("piece_id", "")) == "alpha_2",
		"Peer 2 switches from Bravo to open seat alpha_2"
	)

	# Fill remaining Alpha slots (alpha_3, alpha_4) then test ERR_TEAM_FULL when Alpha has 5 humans.
	host_net.server_register_player(5, "P5", "en")
	host_net.server_set_player_team(5, GameTypes.Team.ALPHA)
	host_net.server_register_player(6, "P6", "en")
	host_net.server_set_player_team(6, GameTypes.Team.ALPHA)
	var sw_full: Dictionary = host_net.server_set_player_team(4, GameTypes.Team.ALPHA)
	_assert_true(
		not bool(sw_full.get("ok", true)) and str(sw_full.get("reason", "")) == "ERR_TEAM_FULL",
		"Team switch rejected with ERR_TEAM_FULL when Alpha already has 5 humans"
	)

	var role_res: Dictionary = host_net.server_set_player_role(1, GameTypes.PieceRole.QUEEN)
	var invalid_role: Dictionary = host_net.server_set_player_role(1, 99)
	_assert_true(bool(role_res.get("ok", false)), "Valid role selection (QUEEN) accepted")
	_assert_true(not bool(invalid_role.get("ok", true)), "Invalid role ID rejected")

	# Snapshot sync to client NetworkManager
	var client_net := NetworkManager.new()
	client_net.apply_lobby_snapshot(host_net.get_lobby_snapshot())
	var client_snap: Dictionary = client_net.get_lobby_snapshot()
	var client_seats: Dictionary = client_snap.get("seats", {})
	_assert_true(
		int((client_seats.get("alpha_0", {}) as Dictionary).get("role", -1)) == GameTypes.PieceRole.QUEEN
		and str((client_seats.get("alpha_2", {}) as Dictionary).get("name", "")) == "P2",
		"Lobby snapshot sync preserves team seats and selected roles"
	)

	# Test 2-human + 4-bot roster fill (localhost 2-window scenario)
	var two_player_net := NetworkManager.new()
	two_player_net.configure_server_room_for_test("", NetworkManager.TransportMode.ENET, false)
	two_player_net.server_register_player(1, "Host", "tr")
	two_player_net.server_register_player(555, "Guest", "en")
	two_player_net.server_set_player_role(1, GameTypes.PieceRole.KNIGHT)
	two_player_net.server_set_player_role(555, GameTypes.PieceRole.BISHOP)
	two_player_net.server_fill_open_seats_with_bots(1)

	var roster: Dictionary = two_player_net.build_final_match_roster()
	var seats: Dictionary = roster.get("seats", {})
	var human_ids: Array = roster.get("human_piece_ids", [])
	var alpha_roles: Array = roster.get("alpha_roles", [])
	var bravo_roles: Array = roster.get("bravo_roles", [])

	var bot_count: int = 0
	for sid: String in NetworkManager.SEAT_IDS:
		if bool((seats.get(sid, {}) as Dictionary).get("is_bot", false)):
			bot_count += 1

	_assert_true(
		human_ids.size() == 2 and bot_count == 8 and alpha_roles.size() == 5 and bravo_roles.size() == 5,
		"2-human lobby fills remaining 8 seats with bots for a full 5v5 roster"
	)

	host_net.free()
	client_net.free()
	two_player_net.free()


func _test_board_state_serialization_roundtrip() -> void:
	var src := BoardState.new()
	var a_roles: Array[int] = [GameTypes.PieceRole.KNIGHT, GameTypes.PieceRole.ROOK, GameTypes.PieceRole.BISHOP]
	var b_roles: Array[int] = [GameTypes.PieceRole.QUEEN, GameTypes.PieceRole.PAWN, GameTypes.PieceRole.KNIGHT]
	src.setup_default_board(a_roles, b_roles)
	src.set_tile_owner(Vector2i(1, 2), GameTypes.Team.ALPHA, 1)
	src.get_piece("alpha_0").coord = Vector2i(1, 2)
	src.current_turn = 7
	src.recalculate_supply_lines()

	var payload: Dictionary = src.to_dict()
	var dst := BoardState.new()
	dst.apply_dict(payload)

	var dst_tile: BoardTile = dst.get_tile(Vector2i(1, 2))
	var dst_piece: BoardState.PieceState = dst.get_piece("alpha_0")
	_assert_true(
		dst.get_tile_count() == 64
		and dst.current_turn == 7
		and dst.get_king_coord(GameTypes.Team.ALPHA) == GameTypes.ALPHA_KING_START
		and dst.get_king_coord(GameTypes.Team.BRAVO) == GameTypes.BRAVO_KING_START
		and dst_tile != null and dst_tile.owner_team == GameTypes.Team.ALPHA and dst_tile.fortification_hp == 1
		and dst_piece != null and dst_piece.coord == Vector2i(1, 2),
		"BoardState to_dict/apply_dict round-trips all 64 tiles, kings, and pieces"
	)


func _test_authoritative_match_bridge_and_validation() -> void:
	var net := NetworkManager.new()
	net.init_empty_seats()
	net.server_register_player(1, "HostP1", "tr")
	net.server_register_player(202, "ClientP2", "en")
	net.server_set_player_role(1, GameTypes.PieceRole.KNIGHT)
	net.server_set_player_role(202, GameTypes.PieceRole.BISHOP)
	net.server_fill_open_seats_with_bots(1)

	var roster: Dictionary = net.build_final_match_roster()
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)

	var err: Error = bridge.host_start_match(roster, "tr")
	_assert_true(
		err == OK and bridge.is_match_active() and bridge.get_current_phase() == TurnResolver.TurnPhase.SELECTION,
		"OnlineMatchBridge starts authoritative 2-human + 4-bot match in SELECTION phase"
	)

	# Spoofed/unknown peer must be rejected.
	var spoof_res: Dictionary = bridge.server_handle_move(9999, Vector2i(1, 2))
	_assert_true(
		not bool(spoof_res.get("accepted", true)) and str(spoof_res.get("reason", "")) == "unknown_peer",
		"Server rejects move from unknown/unregistered peer"
	)

	# Invalid move for alpha_0 Knight at (0,0) -> (5,5) must be rejected.
	var invalid_move: Dictionary = bridge.server_handle_move(1, Vector2i(5, 5))
	_assert_true(
		not bool(invalid_move.get("accepted", true)) and str(invalid_move.get("reason", "")) == "invalid_move",
		"Server rejects illegal Knight move"
	)

	# Answer submitted during SELECTION phase must be rejected.
	var wrong_phase_ans: Dictionary = bridge.server_handle_answer(1, 0, 500)
	_assert_true(
		not bool(wrong_phase_ans.get("accepted", true)) and str(wrong_phase_ans.get("reason", "")) == "wrong_phase",
		"Server rejects answer submitted during SELECTION phase"
	)

	# Turn 1 active player is alpha_0 (Host, peer 1):
	# alpha_0 Knight at b1 (1,0) -> c3 (2,2) is accepted; bravo_0 (peer 202) is rejected as not_active_player on Turn 1.
	# Ensure target c3 (2,2) is a trivia WHITE tile so Turn 1 assigns a multiple-choice question for Bishop support.
	var target_tile: BoardTile = bridge.get_host_match_manager().get_board().get_tile(Vector2i(2, 2))
	if target_tile != null:
		target_tile.base_color_type = GameTypes.TileType.WHITE
		target_tile.tile_type = GameTypes.TileType.WHITE
		target_tile.category = "science"
	var m1: Dictionary = bridge.server_handle_move(1, Vector2i(2, 2))
	var m2: Dictionary = bridge.server_handle_move(202, Vector2i(4, 5))
	_assert_true(
		bool(m1.get("accepted", false)) and not bool(m2.get("accepted", true)) and str(m2.get("reason", "")) == "not_active_player",
		"Server accepts active Host move on Turn 1 and rejects non-active Client move"
	)

	var mm: MatchManager = bridge.get_host_match_manager()
	var assigned: Dictionary = mm.advance_to_question_phase()
	var q_alpha: Dictionary = assigned.get("alpha_0", {})
	var q_bravo: Dictionary = assigned.get("bravo_0", {})
	_assert_true(
		bridge.get_current_phase() == TurnResolver.TurnPhase.QUESTION
		and not q_alpha.is_empty() and not q_bravo.is_empty()
		and not q_alpha.has("correct_index") and not q_alpha.has("correct_value") and not q_alpha.has("solution_uci"),
		"QUESTION phase assigns sanitized questions without secret answer keys"
	)

	# Test Bishop support packet from Alpha Bishop (alpha_1 is a bot Bishop or peer 202 is Bravo Bishop).
	# Peer 202 is Bravo Bishop (bravo_0) and has a multiple-choice question on White tile (1,8).
	var bishop_res: Dictionary = bridge.server_handle_bishop_support(202, "bravo_0")
	_assert_true(
		bool(bishop_res.get("ok", false)) and (bishop_res.get("eliminated_indices", []) as Array).size() == 2,
		"Server validates Bishop support and eliminates 2 wrong options"
	)

	# Submit answers for both human peers and verify resolution.
	var q_id_a: String = str(q_alpha.get("id", ""))
	var raw_a: Dictionary = mm.get_question_bank().get_question_raw(q_id_a)
	var ans_a: Variant = raw_a.get("correct_index", 0)

	var a1: Dictionary = bridge.server_handle_answer(1, ans_a, 1200)
	var a2: Dictionary = bridge.server_handle_answer(202, 0, 1500)
	_assert_true(
		bool(a1.get("accepted", false)) and bool(a2.get("accepted", false)),
		"Server accepts question answers from both human peers"
	)

	var summary: Dictionary = mm.resolve_current_turn()
	_assert_true(
		not summary.is_empty() and mm.get_board().get_tile(Vector2i(2, 2)).owner_team == GameTypes.Team.ALPHA,
		"Turn resolution captures validated target tile for Alpha Knight"
	)

	bridge.free()
	net.free()


func _test_mid_match_disconnect_bot_takeover() -> void:
	var net := NetworkManager.new()
	net.init_empty_seats()
	net.server_register_player(1, "Host", "en")
	net.server_register_player(303, "Leaver", "en")
	net.server_fill_open_seats_with_bots(1)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "en")

	# Simulate mid-match disconnect of peer 303 (bravo_0).
	var disc: Dictionary = net.server_handle_peer_disconnected(303)
	_assert_true(
		bool(disc.get("ok", false))
		and bool(disc.get("bot_takeover", false))
		and str(disc.get("piece_id", "")) == "bravo_0",
		"Disconnect handler converts peer 303 seat bravo_0 to bot"
	)

	var bot_ai: LocalBotAI = bridge.get_host_bot_ai()
	_assert_true(
		not ("bravo_0" in bot_ai.human_piece_ids) and ("alpha_0" in bot_ai.human_piece_ids),
		"LocalBotAI takes over bravo_0 while keeping alpha_0 human-controlled"
	)

	# Advance to Turn 2 (bravo_0 is active in Act 1) and tick host so takeover bot submits its selection move.
	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = 2
	bot_ai.on_phase_started(TurnResolver.TurnPhase.SELECTION, mm)
	bridge.process_host_tick(0.5)
	bridge.process_host_tick(0.6)
	bridge.process_host_tick(0.6)
	_assert_true(
		mm._pending_actions.has("bravo_0"),
		"Takeover bot automatically submits a valid move for disconnected player on its active turn"
	)

	bridge.free()
	net.free()
