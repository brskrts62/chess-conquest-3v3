extends SceneTree
## Headless unit tests for Phase 5B: WebSocket transport, 4-char Room Code
## generation/validation, URL normalization, DedicatedServer CLI parsing,
## room code mismatch rejection, WebSocket loopback handshake, and BoardView badge layout.
## Run: godot --headless --path . --script res://scripts/tests/test_websocket_lobby.gd

const NetworkManager = preload("res://scripts/network/network_manager.gd")
const DedicatedServer = preload("res://scripts/network/dedicated_server.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")

var _passed_count: int = 0
var _failed_count: int = 0


func _initialize() -> void:
	print("=== Chess Conquest 3v3 Phase 5B WebSocket & Lobby Tests ===")
	_test_room_code_generation_and_validation()
	_test_ws_url_normalization_and_validation()
	_test_dedicated_server_cli_parsing()
	_test_room_code_handshake_and_mismatch_rejection()
	_test_websocket_loopback_handshake()
	_test_board_view_badge_non_overlap()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_room_code_generation_and_validation() -> void:
	var all_valid: bool = true
	var has_confusing_char: bool = false
	for _i: int in range(50):
		var code: String = NetworkManager.generate_room_code()
		if not NetworkManager.is_valid_room_code(code):
			all_valid = false
		for bad: String in ["0", "O", "1", "I"]:
			if code.find(bad) != -1:
				has_confusing_char = true

	_assert_true(all_valid, "50 generated room codes pass is_valid_room_code()")
	_assert_true(not has_confusing_char, "Generated room codes never contain 0, O, 1, or I")
	_assert_true(NetworkManager.normalize_room_code(" abcd ") == "ABCD", "normalize_room_code trims and uppercases")
	_assert_true(NetworkManager.is_valid_room_code("test"), "Lowercase 'test' is valid after normalization")
	_assert_true(not NetworkManager.is_valid_room_code("AB01"), "Room code with 0/1 is rejected")
	_assert_true(not NetworkManager.is_valid_room_code("ABOI"), "Room code with O/I is rejected")
	_assert_true(not NetworkManager.is_valid_room_code("ABC"), "3-char room code is rejected")
	_assert_true(not NetworkManager.is_valid_room_code("ABCDE"), "5-char room code is rejected")


func _test_ws_url_normalization_and_validation() -> void:
	_assert_true(
		NetworkManager.normalize_ws_url("") == "ws://127.0.0.1:8765",
		"Empty WS URL normalizes to default ws://127.0.0.1:8765"
	)
	_assert_true(
		NetworkManager.normalize_ws_url("play.example.com") == "ws://play.example.com:8765",
		"Bare host normalizes to ws://host:8765"
	)
	_assert_true(
		NetworkManager.normalize_ws_url("WS://192.168.1.10:9000/room") == "ws://192.168.1.10:9000/room",
		"ws:// URL preserves explicit port and path"
	)
	_assert_true(
		NetworkManager.normalize_ws_url("https://chess.example.com/ws") == "wss://chess.example.com/ws",
		"https:// URL normalizes to wss:// without forcing :8765"
	)
	_assert_true(
		NetworkManager.normalize_ws_url("http://localhost:8765") == "ws://localhost:8765",
		"http:// URL normalizes to ws://"
	)
	_assert_true(
		NetworkManager.is_valid_ws_url("ws://127.0.0.1:8765")
		and NetworkManager.is_valid_ws_url("wss://chess.example.com"),
		"Valid ws:// and wss:// URLs pass validation"
	)
	_assert_true(
		not NetworkManager.is_valid_ws_url("")
		and not NetworkManager.is_valid_ws_url("ws://bad host:8765")
		and not NetworkManager.is_valid_ws_url("ftp://example.com"),
		"Empty, whitespace, and non-WS scheme URLs fail validation"
	)
	_assert_true(
		NetworkManager.extract_port_from_ws_url("ws://127.0.0.1:9123/game") == 9123
		and NetworkManager.extract_port_from_ws_url("wss://chess.example.com", 8765) == 8765,
		"extract_port_from_ws_url extracts explicit port or returns fallback"
	)


func _test_dedicated_server_cli_parsing() -> void:
	var args_eq := PackedStringArray(["--server", "--port=8765", "--room=TEST", "--locale=tr", "--auto-start=2"])
	var cfg_eq: Dictionary = DedicatedServer.parse_cli_args(args_eq)
	_assert_true(
		bool(cfg_eq.get("is_server", false))
		and int(cfg_eq.get("port", 0)) == 8765
		and str(cfg_eq.get("room_code", "")) == "TEST"
		and str(cfg_eq.get("locale", "")) == "tr"
		and int(cfg_eq.get("auto_start_players", 0)) == 2,
		"DedicatedServer.parse_cli_args parses --server --port=8765 --room=TEST --locale=tr --auto-start=2"
	)

	var args_sp := PackedStringArray(["--server", "--port", "9001", "--room", "ab23"])
	var cfg_sp: Dictionary = DedicatedServer.parse_cli_args(args_sp)
	_assert_true(
		int(cfg_sp.get("port", 0)) == 9001 and str(cfg_sp.get("room_code", "")) == "AB23",
		"DedicatedServer.parse_cli_args supports space-separated flags and uppercases room code"
	)

	var cfg_def: Dictionary = DedicatedServer.parse_cli_args(PackedStringArray([]))
	_assert_true(
		not bool(cfg_def.get("is_server", true))
		and int(cfg_def.get("port", 0)) == NetworkManager.DEFAULT_WS_PORT
		and str(cfg_def.get("locale", "")) == "en",
		"DedicatedServer.parse_cli_args returns clean defaults when no flags provided"
	)


func _test_room_code_handshake_and_mismatch_rejection() -> void:
	var srv := NetworkManager.new()
	srv.configure_server_room_for_test("K7M9", NetworkManager.TransportMode.WEBSOCKET, true)

	_assert_true(
		srv.get_human_player_count() == 0 and srv.get_room_owner_peer_id() == 0,
		"Dedicated server starts with 0 human players and no room owner"
	)

	var bad_empty: Dictionary = srv.server_register_player(101, "Intruder", "en", "")
	var bad_wrong: Dictionary = srv.server_register_player(102, "Intruder2", "en", "ZZZZ")
	_assert_true(
		not bool(bad_empty.get("ok", true))
		and str(bad_empty.get("reason", "")) == "ERR_ROOM_CODE_MISMATCH"
		and not bool(bad_wrong.get("ok", true))
		and str(bad_wrong.get("reason", "")) == "ERR_ROOM_CODE_MISMATCH"
		and srv.get_human_player_count() == 0,
		"Empty or mismatched room code rejected with ERR_ROOM_CODE_MISMATCH"
	)

	var ok_p1: Dictionary = srv.server_register_player(101, "Alice", "tr", "k7m9")
	var ok_p2: Dictionary = srv.server_register_player(102, "Bob", "en", "K7M9")
	_assert_true(
		bool(ok_p1.get("ok", false))
		and bool(ok_p2.get("ok", false))
		and srv.get_human_player_count() == 2
		and srv.get_room_owner_peer_id() == 101,
		"Matching room code accepted and first peer (101) becomes dedicated room owner"
	)

	var snap: Dictionary = srv.get_lobby_snapshot()
	var client_copy := NetworkManager.new()
	client_copy.apply_lobby_snapshot(snap)
	_assert_true(
		client_copy.get_room_code() == "K7M9"
		and client_copy.get_transport_mode() == NetworkManager.TransportMode.WEBSOCKET
		and client_copy.is_dedicated_server()
		and client_copy.get_room_owner_peer_id() == 101,
		"Lobby snapshot preserves room_code, WEBSOCKET mode, dedicated flag, and room_owner_peer_id"
	)

	srv.server_handle_peer_disconnected(101)
	_assert_true(
		srv.get_room_owner_peer_id() == 102,
		"Room owner transfers to remaining peer (102) when owner disconnects"
	)

	client_copy.free()
	srv.free()


func _test_websocket_loopback_handshake() -> void:
	var ws_server := WebSocketMultiplayerPeer.new()
	var srv_err: Error = ws_server.create_server(18765)
	_assert_true(srv_err == OK, "WebSocketMultiplayerPeer server binds localhost:18765")

	var ws_client := WebSocketMultiplayerPeer.new()
	var cli_err: Error = ws_client.create_client("ws://127.0.0.1:18765")
	_assert_true(cli_err == OK, "WebSocketMultiplayerPeer client initiates handshake to ws://127.0.0.1:18765")

	if srv_err == OK and cli_err == OK:
		var connected: bool = false
		for _step: int in range(50):
			ws_server.poll()
			ws_client.poll()
			if ws_client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				connected = true
				break
			OS.delay_msec(10)
		_assert_true(connected, "WebSocket client completes loopback handshake with WebSocket server")

	ws_client.close()
	ws_server.close()


func _test_board_view_badge_non_overlap() -> void:
	var all_clear: bool = true
	for tile_sz: float in [48.0, 64.0, 96.0]:
		var tile_rect := Rect2(Vector2(100.0, 100.0), Vector2(tile_sz, tile_sz))
		var res_rect: Rect2 = BoardView.get_resolution_badge_rect(tile_rect)
		var fort_rect: Rect2 = BoardView.get_fortification_badge_rect(tile_rect)
		if res_rect.intersects(fort_rect):
			all_clear = false
	_assert_true(
		all_clear,
		"BoardView resolution badge (top-left) and fortification badge (top-right) never overlap across tile sizes"
	)
