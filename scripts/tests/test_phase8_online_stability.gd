extends SceneTree
## Headless unit tests for Phase 8-A:
## - Dynamic PORT resolution (8080 cloud default, env override, CLI override) & render.yaml
## - DedicatedServer idle room GC
## - Production wss:// config, ?server=wss://... query param, HTTPS ws:// warning, & connection states
## - SessionStore token generation, JSON persistence, & in-memory fallback
## - Mid-match disconnect -> 45s reservation + bot fallback -> reconnect with session_token & stage_snapshot restore
## - Online Rematch & Return to Lobby clean reset (zero ghost peers / locked rooms)
## - TR/EN/RU localization keys
## Run: godot --headless --path . --script res://scripts/tests/test_phase8_online_stability.gd

const GameTypes = preload("res://scripts/core/game_types.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const SessionStore = preload("res://scripts/network/session_store.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const DedicatedServer = preload("res://scripts/network/dedicated_server.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MainScene = preload("res://scripts/ui/main_scene.gd")

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 8-A Online Stability & Cloud Tests ===")
	_test_cloud_port_and_render_yaml()
	_test_dedicated_server_live_ws_bind()
	_test_idle_room_gc()
	_test_wss_query_mixed_content_and_states()
	_test_render_wss_default_and_cold_start_ux()
	_test_wss_url_preservation_and_https_fallback()
	_test_session_store_persistence_and_fallback()
	_test_disconnect_45s_bot_fallback_and_reconnect_snapshot()
	_test_online_rematch_and_return_to_lobby()
	_test_localization_keys_tr_en_ru()
	_test_phase8c_surrender_confirm_and_majority()
	_test_phase8c_change_leader_rpc_and_bot_support()
	_test_phase8c_reveal_names_and_reconnect_consistency()
	_test_phase8c_non_turn_board_and_hud_cleanliness()
	_test_phase8c_dedicated_reconnect_rematch_and_lobby_flow()
	_test_phase8c_localization_keys_tr_en_ru()
	_test_phase8d_act3_golden_final_online_transition()
	_test_phase8d_match_over_reconnect_no_risk_panel_reopen()
	_test_phase8d_resolving_and_act3_surrender_and_post_match_flow()
	_test_phase8e_surrender_match_over_reason_and_tooltip()
	_test_phase8e_online_team_signals_same_team_only()
	_test_phase8e_act2_turn7_and_leader_change_highlights_and_pass_lock()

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


func _test_cloud_port_and_render_yaml() -> void:
	_assert_true(
		DedicatedServer.resolve_cloud_port(PackedStringArray(["--server"]), "") == 8080,
		"resolve_cloud_port defaults to 8080 when neither CLI nor env PORT is set"
	)
	_assert_true(
		DedicatedServer.resolve_cloud_port(PackedStringArray(["--server"]), "9090") == 9090,
		"resolve_cloud_port uses PORT environment variable (9090)"
	)
	_assert_true(
		DedicatedServer.resolve_cloud_port(PackedStringArray(["--server", "--port=7788"]), "9090") == 7788,
		"resolve_cloud_port prefers explicit CLI --port over env PORT"
	)

	var render_yaml: String = FileAccess.get_file_as_string("res://render.yaml")
	_assert_true(
		not render_yaml.is_empty() and render_yaml.find("Dockerfile") != -1 and render_yaml.find("8080") != -1,
		"render.yaml exists and configures Docker cloud service with PORT 8080"
	)
	_assert_true(
		render_yaml.find("healthCheckPath") == -1,
		"render.yaml omits HTTP healthCheckPath so Render uses TCP port probing"
	)
	var render_room_code: String = ""
	var yaml_lines: PackedStringArray = render_yaml.split("\n")
	for idx: int in range(yaml_lines.size()):
		if yaml_lines[idx].find("key: ROOM_CODE") != -1 and idx + 1 < yaml_lines.size():
			var val_line: String = yaml_lines[idx + 1].strip_edges()
			if val_line.begins_with("value:"):
				render_room_code = val_line.substr("value:".length()).strip_edges().trim_prefix("\"").trim_suffix("\"")
				break
	_assert_true(
		not render_room_code.is_empty() and NetworkManager.is_valid_room_code(render_room_code),
		"render.yaml ROOM_CODE ('%s') is valid under ROOM_CODE_ALPHABET" % render_room_code
	)


func _test_dedicated_server_live_ws_bind() -> void:
	var server := DedicatedServer.new()
	root.add_child(server)
	var err: Error = server.start_server({
		"port": 18082,
		"room_code": "PLAY",
		"locale": "tr",
	})
	_assert_true(err == OK, "DedicatedServer.start_server binds WebSocket on port 18082 with ROOM_CODE=PLAY")

	var ws_client := WebSocketMultiplayerPeer.new()
	var cli_err: Error = ws_client.create_client("ws://127.0.0.1:18082")
	_assert_true(cli_err == OK, "Local WebSocketMultiplayerPeer client initiates connection to ws://127.0.0.1:18082")

	if err == OK and cli_err == OK:
		var connected: bool = false
		var srv_peer: MultiplayerPeer = server._network_manager._peer
		for _step: int in range(50):
			if srv_peer != null:
				srv_peer.poll()
			ws_client.poll()
			if ws_client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				connected = true
				break
			OS.delay_msec(10)
		_assert_true(connected, "Local WebSocketMultiplayerPeer client reaches CONNECTION_CONNECTED against DedicatedServer")

	ws_client.close()
	if server._network_manager != null:
		server._network_manager.leave_game()
	root.remove_child(server)
	server.free()


func _test_idle_room_gc() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("IDLE", NetworkManager.TransportMode.WEBSOCKET, true)
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)

	var server := DedicatedServer.new()
	server.attach_network(net, bridge)
	server.set_idle_timeout(2.0)

	var cleaned: Array = []
	server.idle_room_cleaned.connect(func(code: String) -> void: cleaned.append(code))

	_assert_true(not server.tick_idle_room_gc(1.0), "Idle room GC does not trigger before timeout")
	_assert_true(server.tick_idle_room_gc(1.5) and cleaned.size() == 1 and str(cleaned[0]) == "IDLE", "Idle room GC cleans up empty room after timeout")

	server.free()
	bridge.free()
	net.free()


func _test_wss_query_mixed_content_and_states() -> void:
	_assert_true(
		NetworkManager.DEFAULT_PRODUCTION_WSS_URL.begins_with("wss://"),
		"DEFAULT_PRODUCTION_WSS_URL uses wss://"
	)
	_assert_true(
		NetworkManager.extract_server_url_from_query("?room=ABCD&server=wss%3A%2F%2Fplay.example.com%2Fws") == "wss://play.example.com/ws",
		"extract_server_url_from_query parses and URI-decodes ?server=wss://..."
	)
	_assert_true(
		NetworkManager.is_insecure_ws_on_https("ws://play.example.com:8080", "https:")
		and not NetworkManager.is_insecure_ws_on_https("wss://play.example.com", "https:")
		and not NetworkManager.is_insecure_ws_on_https("ws://127.0.0.1:8765", "http:"),
		"is_insecure_ws_on_https flags ws:// on HTTPS pages and allows wss://"
	)
	_assert_true(
		NetworkManager.get_connection_state_key(NetworkManager.ConnectionState.ONLINE) == "NET_STATUS_ONLINE"
		and NetworkManager.get_connection_state_key(NetworkManager.ConnectionState.RECONNECTING) == "NET_STATUS_RECONNECTING",
		"ConnectionState maps cleanly to localization keys"
	)


func _test_render_wss_default_and_cold_start_ux() -> void:
	_assert_true(
		NetworkManager.DEFAULT_PRODUCTION_WSS_URL == "wss://chess-conquest-3v3-server.onrender.com"
		and NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE == "PLAY",
		"NetworkManager targets live Render wss:// URL and PLAY default room"
	)
	_assert_true(
		OnlineLobbyView.resolve_default_ws_url("") == "wss://chess-conquest-3v3-server.onrender.com"
		and OnlineLobbyView.resolve_default_ws_url("?server=wss%3A%2F%2Fcustom.example.com") == "wss://custom.example.com",
		"OnlineLobbyView.resolve_default_ws_url defaults to Render wss:// and respects ?server= override"
	)

	var net := NetworkManager.new()
	var lobby := OnlineLobbyView.new()
	root.add_child(net)
	root.add_child(lobby)
	lobby.bind_network_manager(net)

	_assert_true(
		lobby._ws_url_input.text == NetworkManager.DEFAULT_PRODUCTION_WSS_URL
		and lobby._room_code_input.text == "PLAY",
		"OnlineLobbyView initializes with live Render wss:// URL and PLAY room code"
	)

	var cold_events: Array = []
	var fail_events: Array = []
	net.cold_start_waiting.connect(func(sec: int, attempt: int) -> void: cold_events.append({"sec": sec, "attempt": attempt}))
	net.connection_failed.connect(func(reason: String) -> void: fail_events.append(reason))

	net.begin_ws_connect_tracking_for_test(NetworkManager.DEFAULT_PRODUCTION_WSS_URL)
	net.tick_connection_wait(3.0)
	_assert_true(
		net.is_ws_connecting() and not net.is_cold_start_waiting() and cold_events.is_empty(),
		"Cold-start hint does not trigger before 5 seconds"
	)

	net.tick_connection_wait(2.5)
	_assert_true(
		net.is_cold_start_waiting()
		and cold_events.size() == 1
		and int(cold_events[0]["sec"]) == 5
		and lobby._status_key == "LOBBY_STATUS_COLD_START",
		"After >5s connect wait, cold_start_waiting fires and OnlineLobbyView shows LOBBY_STATUS_COLD_START"
	)

	var retried: bool = net.handle_ws_attempt_failed_for_retry()
	_assert_true(
		retried and fail_events.is_empty() and net.is_ws_connecting(),
		"Early Render 502/503 drop during cold-start schedules retry without premature ERR_JOIN_FAILED"
	)

	net.tick_connection_wait(4.5)
	_assert_true(
		net.get_ws_connect_attempt() >= 2 and fail_events.is_empty(),
		"Cold-start retry increments attempt (>=2) after retry interval"
	)

	net.tick_connection_wait(56.0)
	_assert_true(
		not net.is_ws_connecting() and fail_events.size() == 1 and str(fail_events[0]) == "ERR_JOIN_FAILED",
		"Cold-start times out cleanly after >=65s and emits ERR_JOIN_FAILED"
	)

	root.remove_child(lobby)
	root.remove_child(net)
	lobby.free()
	net.free()


func _test_wss_url_preservation_and_https_fallback() -> void:
	var client := NetworkManager.new()
	client.set_client_ws_url_for_test(NetworkManager.DEFAULT_PRODUCTION_WSS_URL)
	client.apply_lobby_snapshot({
		"room_code": "PLAY",
		"transport_mode": NetworkManager.TransportMode.WEBSOCKET,
		"ws_url": "ws://127.0.0.1:8080",
		"is_dedicated_server": true,
		"room_owner_peer_id": 2,
		"seats": {},
		"players": {},
	})
	_assert_true(
		client.get_ws_url() == NetworkManager.DEFAULT_PRODUCTION_WSS_URL,
		"Server snapshot ws://127.0.0.1:8080 never overwrites client connected wss:// URL"
	)

	var store := SessionStore.new()
	store.configure_persistence("/tmp/test_session_8b_hotfix.json", false)
	store.save_session("tok_wss_keep", client.get_room_code(), client.get_ws_url(), "Alice")
	_assert_true(
		str(store.load_session().get("ws_url", "")) == NetworkManager.DEFAULT_PRODUCTION_WSS_URL,
		"SessionStore saves client's actual wss:// URL instead of ws://127.0.0.1:8080"
	)
	client.free()

	_assert_true(
		OnlineLobbyView.resolve_default_ws_url("", "ws://127.0.0.1:8080", "https:") == NetworkManager.DEFAULT_PRODUCTION_WSS_URL
		and OnlineLobbyView.resolve_default_ws_url("", "ws://localhost:8765", "https:") == NetworkManager.DEFAULT_PRODUCTION_WSS_URL
		and OnlineLobbyView.resolve_default_ws_url("", "wss://custom.example.com", "https:") == "wss://custom.example.com",
		"HTTPS page ignores saved insecure ws://localhost/127.0.0.1 and falls back to DEFAULT_PRODUCTION_WSS_URL"
	)
	_assert_true(
		OnlineLobbyView.sanitize_saved_room_code("TEST", NetworkManager.DEFAULT_PRODUCTION_WSS_URL) == "PLAY"
		and OnlineLobbyView.sanitize_saved_room_code("TEST", "ws://127.0.0.1:8765") == "TEST",
		"Stale TEST room code resets to PLAY for Render production URL while keeping TEST for local ws://"
	)


func _test_session_store_persistence_and_fallback() -> void:
	var tmp_path: String = "/tmp/test_session_8a.json"
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	var store := SessionStore.new()
	store.configure_persistence(tmp_path, true)
	var tok: String = store.get_or_create_token()
	_assert_true(tok.length() >= 16, "SessionStore generates non-empty session_token")
	_assert_true(store.save_session(tok, "MAIN", "wss://example.com", "Alice"), "SessionStore saves session JSON to writable path")

	var store2 := SessionStore.new()
	store2.configure_persistence(tmp_path, true)
	var loaded: Dictionary = store2.load_session()
	_assert_true(
		str(loaded.get("session_token", "")) == tok and str(loaded.get("room_code", "")) == "MAIN",
		"SessionStore round-trips session_token and room_code across instances"
	)
	if FileAccess.file_exists(tmp_path):
		DirAccess.remove_absolute(tmp_path)

	# Unwritable user:// fallback
	var mem_store := SessionStore.new()
	mem_store.configure_persistence("user://session_state.json", true)
	var mem_tok: String = mem_store.get_or_create_token()
	_assert_true(not mem_tok.is_empty() and mem_store.load_session().get("session_token", "") == mem_tok, "SessionStore falls back safely to memory on unwritable user://")


func _test_disconnect_45s_bot_fallback_and_reconnect_snapshot() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("ABCD", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "HostP1", "tr", "ABCD", "tok_host_101")
	net.server_register_player(102, "GuestP2", "en", "ABCD", "tok_guest_102")
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = 2 # bravo_0 (peer 102) is active in Act 1
	mm.team_scores[GameTypes.Team.ALPHA] = 25
	mm.team_scores[GameTypes.Team.BRAVO] = 15

	# Peer 102 disconnects mid-match -> seat reserved for 45s + bot fallback acts
	var disc: Dictionary = net.server_handle_peer_disconnected(102)
	_assert_true(
		bool(disc.get("ok", false))
		and net.has_reserved_session("tok_guest_102")
		and net.get_reserved_seat_count() == 1,
		"Mid-match disconnect reserves seat for session_token (45s grace)"
	)

	var bot_ai: LocalBotAI = bridge.get_host_bot_ai()
	bot_ai.on_phase_started(TurnResolver.TurnPhase.SELECTION, mm)
	bridge.process_host_tick(0.5)
	bridge.process_host_tick(1.1)
	_assert_true(
		mm._pending_actions.has("bravo_0"),
		"Temporary bot fallback automatically submits move for disconnected player"
	)

	# Peer reconnects with new peer_id 205 and same room_code + session_token
	var reconnected_events: Array = []
	bridge.player_reconnected.connect(func(pid: String, pname: String) -> void: reconnected_events.append({"pid": pid, "name": pname}))

	var reg_reconn: Dictionary = net.server_register_player(205, "GuestP2", "en", "ABCD", "tok_guest_102")
	_assert_true(
		bool(reg_reconn.get("ok", false))
		and bool(reg_reconn.get("reconnected", false))
		and str(reg_reconn.get("piece_id", "")) == "bravo_0"
		and not net.has_reserved_session("tok_guest_102")
		and ("bravo_0" in bot_ai.human_piece_ids),
		"Reconnecting with same room_code + session_token restores seat and hands control back from bot to human"
	)

	# Verify client snapshot restoration
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(205, "bravo_0", "GuestP2")
	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))
	var client_snap: Dictionary = client_bridge.get_stage_snapshot()
	_assert_true(
		client_bridge.get_my_piece_id() == "bravo_0"
		and int((client_snap.get("team_scores", {}) as Dictionary).get(GameTypes.Team.ALPHA, 0)) == 25,
		"Client applying reconnect snapshot restores piece_id and live stage_snapshot"
	)

	# Verify reservation expires after 45s
	net.server_register_player(301, "Temp", "en", "ABCD", "tok_expire")
	net.server_handle_peer_disconnected(301)
	var expired: Array[String] = net.tick_reconnect_reservations(NetworkManager.RECONNECT_GRACE_SECONDS + 1.0)
	_assert_true("tok_expire" in expired and not net.has_reserved_session("tok_expire"), "Seat reservation expires cleanly after 45s")

	client_bridge.free()
	bridge.free()
	net.free()


func _test_online_rematch_and_return_to_lobby() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("RMAT", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "Owner", "tr", "RMAT", "tok_101")
	net.server_register_player(102, "Guest", "en", "RMAT", "tok_102")

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(net.build_final_match_roster(), "tr")
	net.set_in_match(true)

	# Rematch by room owner (101) resets match cleanly without ghost peers
	var rematch_res: Dictionary = bridge.server_handle_rematch(101)
	_assert_true(
		bool(rematch_res.get("ok", false))
		and bridge.is_match_active()
		and bridge.get_host_match_manager().get_board().current_turn == 1
		and net.get_reserved_seat_count() == 0,
		"Online rematch starts a fresh Turn 1 match cleanly with zero stale reservations"
	)

	# Return to lobby by room owner (101) clears match & unlocks room
	var lobby_returned: Array = []
	bridge.returned_to_lobby.connect(func() -> void: lobby_returned.append(true))
	var ret_res: Dictionary = bridge.server_handle_return_to_lobby(101)
	_assert_true(
		bool(ret_res.get("ok", false))
		and not bridge.is_match_active()
		and not net.is_in_match()
		and lobby_returned.size() == 1
		and net.get_human_player_count() == 2,
		"Return to lobby resets match state and preserves connected lobby players cleanly"
	)

	bridge.free()
	net.free()


func _test_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"NET_STATUS_OFFLINE", "NET_STATUS_CONNECTING", "NET_STATUS_ONLINE", "NET_STATUS_RECONNECTING",
		"ERR_INSECURE_WS_ON_HTTPS", "NET_RECONNECT_RESTORED", "UI_BTN_REMATCH", "UI_BTN_RETURN_LOBBY",
		"LOBBY_STATUS_COLD_START", "LOBBY_STATUS_COLD_START_RETRY",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var translated: String = TranslationServer.translate(k)
			if translated.is_empty() or translated == k:
				all_ok = false
				printerr("[FAIL] Missing translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All Phase 8-A localization keys translate cleanly in '%s'" % loc)
	TranslationServer.set_locale(prev_locale)


func _test_phase8c_surrender_confirm_and_majority() -> void:
	var scene := MainScene.new()
	root.add_child(scene)
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)
	scene._match_manager.get_board().current_turn = 12

	scene._on_surrender_requested()
	_assert_true(
		scene.is_surrender_confirm_visible()
		and scene._match_manager.get_phase() != TurnResolver.TurnPhase.MATCH_OVER,
		"Surrender button opens localized confirmation modal without immediately ending match"
	)

	scene._on_surrender_confirm_cancelled()
	_assert_true(
		not scene.is_surrender_confirm_visible()
		and scene._match_manager.get_phase() != TurnResolver.TurnPhase.MATCH_OVER,
		"Cancelling surrender confirmation keeps match active"
	)

	scene._on_surrender_requested()
	scene._on_surrender_confirm_accepted()
	_assert_true(
		not scene.is_surrender_confirm_visible()
		and scene._match_manager.get_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and scene._match_manager.get_winner_team() == GameTypes.Team.BRAVO,
		"Confirming surrender in single-human match ends match cleanly"
	)

	root.remove_child(scene)
	scene.free()

	# Online 2-human team majority surrender
	var net := NetworkManager.new()
	net.configure_server_room_for_test("SURR", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "Alice", "tr", "SURR", "tok_a")
	net.server_register_player(102, "Bob", "tr", "SURR", "tok_b")
	net.server_set_player_team(102, GameTypes.Team.ALPHA)
	net.server_fill_open_seats_with_bots(101)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	bridge.get_host_match_manager().get_board().current_turn = 12

	var vote_events: Array = []
	bridge.surrender_vote_updated.connect(func(team: int, state: Dictionary) -> void: vote_events.append({"team": team, "state": state}))

	var init_res: Dictionary = bridge.server_handle_surrender(101)
	_assert_true(
		bool(init_res.get("ok", false))
		and bool(init_res.get("pending_majority", false))
		and not bool(init_res.get("surrendered", true))
		and vote_events.size() == 1,
		"Online 2+ human team surrender initiates team majority vote instead of instant end"
	)

	var agree_res: Dictionary = bridge.server_handle_surrender_vote(102, true)
	_assert_true(
		bool(agree_res.get("ok", false))
		and bool(agree_res.get("surrendered", false))
		and bridge.get_host_match_manager().get_phase() == TurnResolver.TurnPhase.MATCH_OVER,
		"Online 2-human team surrender completes when majority agrees"
	)

	bridge.free()
	net.free()


func _test_phase8c_change_leader_rpc_and_bot_support() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var hud := HudPanel.new()
	var top: PanelContainer = hud.create_top_panel()
	var bot: PanelContainer = hud.create_bottom_panel()
	root.add_child(top)
	root.add_child(bot)

	# Opponent turn -> hidden
	hud.update_hud(8, TurnResolver.TurnPhase.SELECTION, 12.0, 18.0, 5, 5, GameTypes.PieceRole.KNIGHT, false, false, false, 0, "STAGE_WAIT_OPPONENT_TEAM", GameTypes.Team.ALPHA)
	hud.update_stage_hud({
		"turn": 8,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"attacking_team": GameTypes.Team.BRAVO,
		"team_captains": {GameTypes.Team.ALPHA: "alpha_1", GameTypes.Team.BRAVO: "bravo_0"},
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
	})
	_assert_true(not hud.is_captain_transfer_visible(), "Change Leader button is hidden on opponent team turn")

	# Own team turn, non-captain -> visible with "Lideri Değiş"
	hud.update_stage_hud({
		"turn": 9,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"attacking_team": GameTypes.Team.ALPHA,
		"team_captains": {GameTypes.Team.ALPHA: "alpha_1", GameTypes.Team.BRAVO: "bravo_0"},
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
	})
	_assert_true(
		hud.is_captain_transfer_visible() and hud.get_captain_transfer_button_text() == "Lideri Değiş",
		"Change Leader button is visible on own team turn in Act 2 and displays 'Lideri Değiş'"
	)

	# Own team captain -> hidden
	hud.update_stage_hud({
		"turn": 9,
		"act": GameTypes.MatchAct.ACT_2_TEAM_WAR,
		"attacking_team": GameTypes.Team.ALPHA,
		"team_captains": {GameTypes.Team.ALPHA: "alpha_0", GameTypes.Team.BRAVO: "bravo_0"},
		"local_piece_id": "alpha_0",
		"local_team": GameTypes.Team.ALPHA,
	})
	_assert_true(not hud.is_captain_transfer_visible(), "Change Leader button is hidden for current team leader")

	root.remove_child(top)
	root.remove_child(bot)
	top.free()
	bot.free()
	TranslationServer.set_locale(prev_locale)

	# 1 human + 2 bots with bot leader -> bot teammate supports human request
	var net := NetworkManager.new()
	net.configure_server_room_for_test("LEAD", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "HumanAlpha", "tr", "LEAD", "tok_h1")
	net.server_fill_open_seats_with_bots(101)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = 7
	mm.team_captains[GameTypes.Team.ALPHA] = "alpha_1" # Bot is currently leader
	mm.team_captains[GameTypes.Team.BRAVO] = "bravo_0"

	var cap_events: Array = []
	bridge.captain_updated.connect(func(team: int, new_cap: String, _reason: String) -> void: cap_events.append({"team": team, "cap": new_cap}))

	var tr_res: Dictionary = bridge.server_handle_captain_transfer(101)
	_assert_true(
		bool(tr_res.get("ok", false))
		and not bool(tr_res.get("transferred", false))
		and int(tr_res.get("vote_count", 0)) == 1
		and mm.get_team_captain(GameTypes.Team.ALPHA) == "alpha_1",
		"Human Change Leader request starts staged vote at 1/3 before bot teammate responds"
	)
	bridge.process_host_tick(1.2)
	_assert_true(
		mm.get_team_captain(GameTypes.Team.ALPHA) == "alpha_0"
		and not cap_events.is_empty()
		and str(cap_events[-1]["cap"]) == "alpha_0",
		"Bot teammate supports human Change Leader request after delay, transferring leadership to human via bridge"
	)

	bridge.free()
	net.free()


func _test_phase8c_reveal_names_and_reconnect_consistency() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("REVL", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlpHost", "tr", "REVL", "tok_101")
	net.server_register_player(102, "BoraGuest", "tr", "REVL", "tok_102")
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")

	# Disconnect BoraGuest (bravo_0) and reconnect with new peer 205
	net.server_handle_peer_disconnected(102)
	var reg_reconn: Dictionary = net.server_register_player(205, "BoraGuest", "tr", "REVL", "tok_102")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(205, "bravo_0", "BoraGuest")

	var client_bridge := OnlineMatchBridge.new()
	client_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))

	var mm: MatchManager = bridge.get_host_match_manager()
	var q_bank := QuestionBank.new()
	q_bank.load_from_file(QuestionBank.DEFAULT_QUESTIONS_PATH)

	# Simulate turn resolution reveal data
	mm.advance_to_question_phase()
	var reveal_data: Dictionary = mm.resolve_current_turn().get("reveal_data", {})
	var reveal_card := TurnRevealCard.new()
	root.add_child(reveal_card)
	reveal_card.open_reveal(reveal_data, q_bank, client_bridge.get_seats_metadata(), "alpha_0", false)

	var rows: Dictionary = reveal_card.get_displayed_seat_rows()
	var bravo_rows: Array = rows.get(GameTypes.Team.BRAVO, [])
	var found_bora: bool = false
	for r_var: Variant in bravo_rows:
		var r: Dictionary = r_var as Dictionary
		if str(r.get("piece_id", "")) == "bravo_0":
			var lbl: String = str(r.get("label", ""))
			found_bora = (lbl.find("BoraGuest") != -1 and lbl.find("Bot") == -1)
	_assert_true(
		bool(reg_reconn.get("reconnected", false))
		and not bool((client_bridge.get_seats_metadata().get("bravo_0", {}) as Dictionary).get("is_bot", true))
		and found_bora,
		"TurnRevealCard displays real player name for reconnected opponent instead of 'Bot (...)'"
	)

	root.remove_child(reveal_card)
	reveal_card.free()
	client_bridge.free()
	bridge.free()
	net.free()


func _test_phase8c_non_turn_board_and_hud_cleanliness() -> void:
	var scene := MainScene.new()
	root.add_child(scene)

	# Simulate online match on Turn 2 (Act 1, active piece is bravo_0, local player is alpha_0)
	var net := NetworkManager.new()
	net.configure_server_room_for_test("WAIT", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "Alp", "tr", "WAIT", "tok_alp")
	net.server_register_player(102, "Bora", "tr", "WAIT", "tok_bora")
	var roster: Dictionary = net.build_final_match_roster()

	var old_net: NetworkManager = scene._network_manager
	scene._network_manager = net
	scene._online_bridge.bind_network_manager(net)
	scene._online_bridge.host_start_match(roster, "tr")

	var mm: MatchManager = scene._online_bridge.get_host_match_manager()
	mm.get_board().current_turn = 2 # bravo_0's turn in Act 1
	scene._local_piece_id = "alpha_0"
	scene._local_team = GameTypes.Team.ALPHA
	scene._is_online_match = true
	scene._enter_online_visual_phase(TurnResolver.TurnPhase.SELECTION)

	_assert_true(
		scene._board_view._valid_moves.is_empty()
		and not scene._board_view._interactive
		and not scene._hud.is_pass_button_enabled()
		and scene._status_key == "STAGE_WAIT_TURN",
		"Act 1 non-active player sees no green valid moves, Pass/Defend is disabled, and waiting status is shown"
	)

	# Turn 8 (Act 2, Bravo attacking, Alpha waiting)
	mm.get_board().current_turn = 8
	scene._enter_online_visual_phase(TurnResolver.TurnPhase.SELECTION)
	_assert_true(
		scene._board_view._valid_moves.is_empty()
		and not scene._board_view._interactive
		and not scene._hud.is_pass_button_enabled()
		and scene._status_key == "STAGE_WAIT_OPPONENT_TEAM",
		"Act 2 waiting team sees no green valid moves, Pass/Defend is disabled, and opponent waiting status is shown"
	)

	scene._online_bridge.stop_match()
	scene._network_manager = old_net
	net.free()
	root.remove_child(scene)
	scene.free()


func _test_phase8c_dedicated_reconnect_rematch_and_lobby_flow() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("PLAY", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "HostOwner", "tr", "PLAY", "tok_owner")
	net.server_register_player(102, "GuestPlayer", "tr", "PLAY", "tok_guest")

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	var server := DedicatedServer.new()
	server.attach_network(net, bridge)
	server._bind_server_signals()

	bridge.host_start_match(net.build_final_match_roster(), "tr")
	net.set_in_match(true)

	# Owner (101) refreshes / reconnects with new peer_id 205 -> must reclaim room_owner_peer_id
	net.server_handle_peer_disconnected(101)
	_assert_true(net.get_room_owner_peer_id() == 102, "Temporary owner transfers to guest while original owner is disconnected")
	var owner_reconn: Dictionary = net.server_register_player(205, "HostOwner", "tr", "PLAY", "tok_owner")
	_assert_true(
		bool(owner_reconn.get("ok", false))
		and net.get_room_owner_peer_id() == 205
		and net.is_room_owner(205),
		"Original room owner reconnecting with new peer_id automatically reclaims room_owner_peer_id"
	)

	# End match and tick DedicatedServer for >6s -> server must stay ready (not auto-stop match!)
	bridge.get_host_match_manager().get_board().current_turn = 12
	bridge.server_handle_surrender(102)
	for _i: int in range(7):
		server._process(1.0)

	# Non-owner (102) cannot trigger rematch, owner (205) can
	var guest_rematch: Dictionary = bridge.server_handle_rematch(102)
	_assert_true(not bool(guest_rematch.get("ok", true)) and str(guest_rematch.get("reason", "")) == "not_room_owner", "Non-owner cannot trigger rematch")

	var owner_rematch: Dictionary = bridge.server_handle_rematch(205)
	_assert_true(
		bool(owner_rematch.get("ok", false))
		and bridge.is_match_active()
		and bridge.get_host_match_manager().get_board().current_turn == 1
		and net.is_in_match(),
		"Reconnected room owner triggers Rematch cleanly even >6s after match end -> Turn 1/19"
	)

	# Owner triggers Return to Lobby -> preserves PLAY room & both players
	var returned_events: Array = []
	bridge.returned_to_lobby.connect(func() -> void: returned_events.append(true))
	var lobby_res: Dictionary = bridge.server_handle_return_to_lobby(205)
	_assert_true(
		bool(lobby_res.get("ok", false))
		and returned_events.size() == 1
		and not bridge.is_match_active()
		and not net.is_in_match()
		and net.get_room_code() == "PLAY"
		and net.get_human_player_count() == 2,
		"Room owner triggers Return to Lobby -> preserves PLAY room & connected players without disconnecting"
	)

	server.free()
	bridge.free()
	net.free()


func _test_phase8c_localization_keys_tr_en_ru() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var keys: Array[String] = [
		"SURRENDER_CONFIRM_PROMPT", "UI_BTN_CONFIRM", "UI_BTN_CANCEL",
		"LEADER_CHANGE_VOTE_NOTICE", "STAGE_WAIT_OPPONENT_TEAM", "MATCH_OVER_WAITING_HOST",
		"STAGE_WAIT_TURN", "CAPTAIN_ASSIGNED", "UI_BTN_CAPTAIN_TRANSFER", "HUD_CAPTAIN_LABEL",
	]
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var all_ok: bool = true
		for k: String in keys:
			var translated: String = TranslationServer.translate(k)
			if translated.is_empty() or translated == k:
				all_ok = false
				printerr("[FAIL] Missing Phase 8-C translation for '%s' in '%s'" % [k, loc])
		_assert_true(all_ok, "All Phase 8-C localization keys translate cleanly in '%s'" % loc)
	_assert_true(
		TranslationServer.translate("UI_BTN_CAPTAIN_TRANSFER") == "Сменить лидера",
		"RU translation for UI_BTN_CAPTAIN_TRANSFER is 'Сменить лидера'"
	)
	TranslationServer.set_locale("tr")
	_assert_true(
		TranslationServer.translate("UI_BTN_CAPTAIN_TRANSFER") == "Lideri Değiş",
		"TR translation for UI_BTN_CAPTAIN_TRANSFER is 'Lideri Değiş'"
	)
	TranslationServer.set_locale("en")
	_assert_true(
		TranslationServer.translate("UI_BTN_CAPTAIN_TRANSFER") == "Change Leader",
		"EN translation for UI_BTN_CAPTAIN_TRANSFER is 'Change Leader'"
	)
	TranslationServer.set_locale(prev_locale)


func _test_phase8d_act3_golden_final_online_transition() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("ACT3", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "HostP1", "tr", "ACT3", "tok_101")
	net.server_register_player(102, "GuestP2", "tr", "ACT3", "tok_102")
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = GameTypes.GOLDEN_FINAL_TURN
	mm.team_scores[GameTypes.Team.ALPHA] = 75
	mm.team_scores[GameTypes.Team.BRAVO] = 95
	mm.team_captains[GameTypes.Team.ALPHA] = "alpha_1"
	mm.team_captains[GameTypes.Team.BRAVO] = "bravo_0"
	mm._golden_final_question = mm.get_question_bank().draw_question_for_golden_final("tr")
	mm._enter_phase(TurnResolver.TurnPhase.SELECTION)

	var scene_host := MainScene.new()
	root.add_child(scene_host)
	var old_net_h: NetworkManager = scene_host._network_manager
	scene_host._network_manager = net
	var old_bridge_h: OnlineMatchBridge = scene_host._online_bridge
	scene_host._online_bridge = bridge
	scene_host._local_piece_id = "alpha_0"
	scene_host._local_team = GameTypes.Team.ALPHA
	scene_host._is_online_match = true

	var scene_guest := MainScene.new()
	root.add_child(scene_guest)
	var old_bridge_g: OnlineMatchBridge = scene_guest._online_bridge
	scene_guest._online_bridge = bridge
	scene_guest._local_piece_id = "bravo_0"
	scene_guest._local_team = GameTypes.Team.BRAVO
	scene_guest._is_online_match = true

	# Connect bridge signals to guest scene
	bridge.state_synced.connect(scene_guest._on_online_state_synced)
	bridge.online_match_ended.connect(scene_guest._on_online_match_ended)
	bridge.turn_resolution_received.connect(scene_guest._on_online_turn_resolution)
	bridge.question_received.connect(scene_guest._on_online_question_received)

	# Connect bridge signals to host scene
	bridge.state_synced.connect(scene_host._on_online_state_synced)
	bridge.online_match_ended.connect(scene_host._on_online_match_ended)
	bridge.turn_resolution_received.connect(scene_host._on_online_turn_resolution)
	bridge.question_received.connect(scene_host._on_online_question_received)

	# Sync Act 3 Selection -> both clients open Golden Final risk panel, Lideri Degis hidden
	bridge._broadcast_state_sync()
	_assert_true(
		scene_host._golden_final_panel.visible
		and scene_guest._golden_final_panel.visible
		and not scene_host._hud.is_captain_transfer_visible(),
		"Act 3 Selection opens Golden Final risk panel and hides Change Leader button"
	)

	# Both humans pick risk x1 / x3 -> advances cleanly to QUESTION and closes risk panel
	bridge.server_handle_risk_multiplier(101, GameTypes.RiskMultiplier.SAFE)
	bridge.server_handle_risk_multiplier(102, GameTypes.RiskMultiplier.ALL_IN)
	bridge.process_host_tick(0.05)
	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.QUESTION
		and not scene_host._golden_final_panel.visible
		and not scene_guest._golden_final_panel.visible,
		"Act 3 risk selection transitions cleanly to QUESTION and closes Golden Final panel"
	)

	# Submit answers -> resolve_current_turn -> MATCH_OVER (no 0s resolution hang!)
	var q_payload: Dictionary = mm.get_assigned_question("alpha_0")
	var q_id: String = str(q_payload.get("id", ""))
	var raw_q: Dictionary = mm.get_question_bank().get_question_raw(q_id)
	var correct_idx: int = int(raw_q.get("correct_index", 0))
	bridge.server_handle_answer(101, (correct_idx + 1) % 4, 800)
	bridge.server_handle_answer(102, correct_idx, 800)
	mm.resolve_current_turn()

	_assert_true(
		mm.get_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and bridge.get_current_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and scene_host._match_over_overlay.visible
		and scene_guest._match_over_overlay.visible
		and not scene_host._golden_final_panel.visible
		and not scene_guest._golden_final_panel.visible
		and not scene_host._hud.is_surrender_button_visible()
		and not scene_host._hud.is_captain_transfer_visible()
		and scene_guest._match_over_waiting_label.visible,
		"Act 3 Turn 19 resolves deterministically to MATCH_OVER with Match Over overlay open on both clients and HUD buttons hidden"
	)

	scene_host._network_manager = old_net_h
	scene_host._online_bridge = old_bridge_h
	scene_guest._online_bridge = old_bridge_g
	root.remove_child(scene_guest)
	root.remove_child(scene_host)
	scene_guest.free()
	scene_host.free()
	bridge.free()
	net.free()


func _test_phase8d_match_over_reconnect_no_risk_panel_reopen() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("MREC", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "HostP1", "tr", "MREC", "tok_h")
	net.server_register_player(102, "GuestP2", "tr", "MREC", "tok_g")
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = GameTypes.GOLDEN_FINAL_TURN
	mm.team_scores[GameTypes.Team.ALPHA] = 75
	mm.team_scores[GameTypes.Team.BRAVO] = 95
	mm._execute_surrender(GameTypes.Team.ALPHA)

	# Guest disconnects and reconnects during MATCH_OVER
	net.server_handle_peer_disconnected(102)
	net.server_register_player(205, "GuestP2", "tr", "MREC", "tok_g")
	var restore_res: Dictionary = bridge.server_handle_reconnect_restore(205, "bravo_0", "GuestP2")

	var scene := MainScene.new()
	root.add_child(scene)
	var old_net: NetworkManager = scene._network_manager
	scene._network_manager = net
	scene._online_bridge.apply_reconnect_snapshot(restore_res.get("payload", {}))

	_assert_true(
		not scene._golden_final_panel.visible
		and scene._match_over_overlay.visible
		and scene._match_over_waiting_label.visible
		and not scene._hud.is_surrender_button_visible(),
		"Reconnecting during Turn 19 MATCH_OVER opens Match Over overlay directly and never reopens Golden Final risk panel"
	)

	scene._network_manager = old_net
	root.remove_child(scene)
	scene.free()
	bridge.free()
	net.free()


func _test_phase8d_resolving_and_act3_surrender_and_post_match_flow() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("RSUR", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "HostP1", "tr", "RSUR", "tok_h")
	net.server_register_player(102, "GuestP2", "tr", "RSUR", "tok_g")
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")
	net.set_in_match(true)

	var mm: MatchManager = bridge.get_host_match_manager()
	mm.get_board().current_turn = 18
	mm.advance_to_question_phase()
	mm.resolve_current_turn() # Bridge enters _host_resolution_pause > 0 (RESOLUTION)

	var scene := MainScene.new()
	root.add_child(scene)
	var old_net: NetworkManager = scene._network_manager
	scene._network_manager = net
	scene._local_piece_id = "alpha_0"
	scene._local_team = GameTypes.Team.ALPHA
	scene._is_online_match = true
	bridge.online_match_ended.connect(scene._on_online_match_ended)

	# Surrender during RESOLUTION pause -> must immediately end match & open Match Over
	var res_surr: Dictionary = bridge.server_handle_surrender(101)
	_assert_true(
		bool(res_surr.get("ok", false))
		and bool(res_surr.get("surrendered", false))
		and mm.get_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and bridge.get_current_phase() == TurnResolver.TurnPhase.MATCH_OVER
		and scene._match_over_overlay.visible
		and not scene._turn_reveal_card.visible,
		"Surrender during RESOLUTION phase immediately cancels pause, enters MATCH_OVER, and opens Match Over overlay"
	)

	# Rematch & Return to Lobby still work cleanly after resolving surrender
	var rem_res: Dictionary = bridge.server_handle_rematch(101)
	_assert_true(
		bool(rem_res.get("ok", false))
		and bridge.is_match_active()
		and bridge.get_host_match_manager().get_board().current_turn == 1,
		"Host Rematch works cleanly after RESOLUTION surrender"
	)

	var ret_res: Dictionary = bridge.server_handle_return_to_lobby(101)
	_assert_true(
		bool(ret_res.get("ok", false))
		and not bridge.is_match_active()
		and net.get_human_player_count() == 2,
		"Host Return to Lobby works cleanly after Rematch"
	)

	scene._network_manager = old_net
	root.remove_child(scene)
	scene.free()
	bridge.free()
	net.free()


func _test_phase8e_surrender_match_over_reason_and_tooltip() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var scene := MainScene.new()
	root.add_child(scene)
	scene._start_new_match(GameTypes.PieceRole.KNIGHT)

	_assert_true(
		not scene._hud.is_surrender_button_enabled()
		and scene._hud.get_surrender_tooltip_text() == TranslationServer.translate("SURRENDER_TOO_EARLY"),
		"Pre-Turn 12 Surrender button is disabled with localized Turn 12 tooltip"
	)

	# Surrendering team (Alpha) sees "Takımınız teslim oldu."
	scene._local_team = GameTypes.Team.ALPHA
	scene._on_match_ended(GameTypes.Team.BRAVO, "surrender")
	_assert_true(
		scene.get_match_over_reason_text() == "Takımınız teslim oldu.",
		"Surrendering team sees 'Takımınız teslim oldu.' on Match Over screen"
	)

	# Winning team (Bravo) sees "Rakip teslim oldu!" / "Opponent surrendered!" / "Соперник сдался!"
	scene._local_team = GameTypes.Team.BRAVO
	scene._update_match_over_texts(GameTypes.Team.BRAVO)
	_assert_true(
		scene.get_match_over_reason_text() == "Rakip teslim oldu!",
		"Winning team sees 'Rakip teslim oldu!' in TR when opponent surrendered"
	)
	TranslationServer.set_locale("en")
	scene._update_match_over_texts(GameTypes.Team.BRAVO)
	_assert_true(
		scene.get_match_over_reason_text() == "Opponent surrendered!",
		"Winning team sees 'Opponent surrendered!' in EN when opponent surrendered"
	)
	TranslationServer.set_locale("ru")
	scene._update_match_over_texts(GameTypes.Team.BRAVO)
	_assert_true(
		scene.get_match_over_reason_text() == "Соперник сдался!",
		"Winning team sees 'Соперник сдался!' in RU when opponent surrendered"
	)

	TranslationServer.set_locale(prev_locale)
	root.remove_child(scene)
	scene.free()


func _test_phase8e_online_team_signals_same_team_only() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	TranslationServer.set_locale("tr")
	var net := NetworkManager.new()
	net.configure_server_room_for_test("SIG8", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaOne", "tr", "SIG8", "tok_101")
	net.server_register_player(102, "BravoOne", "tr", "SIG8", "tok_102")
	net.server_register_player(103, "AlphaTwo", "tr", "SIG8", "tok_103")
	net.server_set_player_team(103, GameTypes.Team.ALPHA)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")

	var alpha_peers: Array[int] = bridge.get_same_team_peers(GameTypes.Team.ALPHA)
	var bravo_peers: Array[int] = bridge.get_same_team_peers(GameTypes.Team.BRAVO)
	_assert_true(
		(101 in alpha_peers) and (103 in alpha_peers) and not (102 in alpha_peers)
		and (102 in bravo_peers) and bravo_peers.size() == 1,
		"get_same_team_peers routes team signals exclusively to same-team peers"
	)

	var scene_alpha := MainScene.new()
	root.add_child(scene_alpha)
	var old_bridge_a: OnlineMatchBridge = scene_alpha._online_bridge
	scene_alpha._online_bridge = bridge
	scene_alpha._local_piece_id = "alpha_0"
	scene_alpha._local_team = GameTypes.Team.ALPHA
	scene_alpha._is_online_match = true
	bridge.team_signal_received.connect(scene_alpha._on_local_team_signal_emitted)

	var scene_bravo := MainScene.new()
	root.add_child(scene_bravo)
	var old_bridge_b: OnlineMatchBridge = scene_bravo._online_bridge
	scene_bravo._online_bridge = bridge
	scene_bravo._local_piece_id = "bravo_0"
	scene_bravo._local_team = GameTypes.Team.BRAVO
	scene_bravo._is_online_match = true
	bridge.team_signal_received.connect(scene_bravo._on_local_team_signal_emitted)

	bridge.server_handle_team_signal(101, GameTypes.TeamSignal.PUSH_KING)
	_assert_true(
		scene_alpha._hud.get_signal_toast_text().find("AlphaOne") != -1
		and scene_alpha._hud.get_signal_toast_text().find("Şah'a Yüklen") != -1
		and scene_bravo._hud.get_signal_toast_text().is_empty(),
		"Online team signal displays '[Player] ([Role]): \"[Message]\"' on same team and is hidden from opponent team"
	)

	# Button feedback cooldown & recovery
	scene_alpha._hud.trigger_signal_feedback(GameTypes.TeamSignal.PUSH_KING, 1.2)
	var sig_btn: Button = scene_alpha._hud._signal_buttons[GameTypes.TeamSignal.PUSH_KING]
	var was_disabled: bool = sig_btn.disabled
	scene_alpha._hud.tick_signal_feedback(1.3)
	_assert_true(
		was_disabled and not sig_btn.disabled,
		"Team signal button applies short anti-spam cooldown and recovers cleanly"
	)

	scene_alpha._online_bridge = old_bridge_a
	scene_bravo._online_bridge = old_bridge_b
	root.remove_child(scene_bravo)
	root.remove_child(scene_alpha)
	scene_bravo.free()
	scene_alpha.free()
	bridge.free()
	net.free()
	TranslationServer.set_locale(prev_locale)


func _test_phase8e_act2_turn7_and_leader_change_highlights_and_pass_lock() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("ACT2", NetworkManager.TransportMode.WEBSOCKET, true)
	net.server_register_player(101, "AlphaPlayer", "tr", "ACT2", "tok_101")
	net.server_fill_open_seats_with_bots(101)
	var roster: Dictionary = net.build_final_match_roster()

	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	bridge.host_start_match(roster, "tr")

	var scene := MainScene.new()
	root.add_child(scene)
	var old_net: NetworkManager = scene._network_manager
	var old_bridge: OnlineMatchBridge = scene._online_bridge
	scene._network_manager = net
	scene._online_bridge = bridge
	scene._local_piece_id = "alpha_0"
	scene._local_team = GameTypes.Team.ALPHA
	scene._is_online_match = true
	scene._screen_state = MainScene.ScreenState.IN_MATCH

	var mm: MatchManager = bridge.get_host_match_manager()
	# Simulate Turn 7 board while stage_snapshot still has stale Turn 6 Act 1 metadata
	mm.get_board().current_turn = 7
	bridge._client_stage_snapshot = {
		"turn": 6,
		"act": GameTypes.MatchAct.ACT_1_OPENING,
		"active_piece_id": "bravo_2",
		"attacking_team": GameTypes.Team.BRAVO,
	}
	scene._enter_online_visual_phase(TurnResolver.TurnPhase.SELECTION)
	_assert_true(
		not scene._board_view._valid_moves.is_empty()
		and scene._board_view._interactive
		and scene._status_key == "BOARD_SELECT_TARGET"
		and scene._hud.is_pass_button_enabled(),
		"Turn 7 Act 2 opening draws green valid moves and enables interactive board even if snapshot was still on Turn 6"
	)

	# Simulate Lideri Degis -> alpha_0 becomes leader -> board & valid moves stay active
	scene._board_view.set_valid_moves([])
	scene._board_view.set_interactive(false)
	scene._status_key = "STAGE_WAIT_TURN"
	mm.team_captains[GameTypes.Team.ALPHA] = "alpha_0"
	scene._on_captain_updated(GameTypes.Team.ALPHA, "alpha_0", "silent_transfer_vote")
	_assert_true(
		not scene._board_view._valid_moves.is_empty()
		and scene._board_view._interactive
		and (scene._status_key == "BOARD_SELECT_TARGET" or scene._status_key == "BOARD_ACT2_TEAM_VOTE"),
		"Becoming team leader via Change Leader immediately restores green valid moves and interactive board"
	)

	# Turn 8 (Bravo attacking, Alpha waiting) -> Pass/Defend disabled and dimmed
	mm.get_board().current_turn = 8
	bridge._client_stage_snapshot = mm.get_stage_snapshot()
	scene._enter_online_visual_phase(TurnResolver.TurnPhase.SELECTION)
	_assert_true(
		not scene._hud.is_pass_button_enabled()
		and scene._hud._pass_button.modulate.a < 0.8
		and scene._status_key == "STAGE_WAIT_OPPONENT_TEAM",
		"Opponent team turn keeps Pass/Defend disabled and visually dimmed"
	)

	scene._network_manager = old_net
	scene._online_bridge = old_bridge
	root.remove_child(scene)
	scene.free()
	bridge.free()
	net.free()
