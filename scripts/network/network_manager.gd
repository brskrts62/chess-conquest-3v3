class_name NetworkManager
extends Node
## Dual-transport (ENet LAN + WebSocket Internet) room/lobby manager for Chess Conquest 3v3.
## Handles Host (server) / Join (client), 4-char Room Code validation,
## 6-seat Alpha vs Bravo lobby state, 5-role selection, RPC sync, and disconnect takeover.

signal lobby_state_changed(lobby_snapshot: Dictionary)
signal connection_succeeded(is_host: bool)
signal connection_failed(reason_key: String)
signal connection_lost(reason_key: String)
signal registration_rejected(reason_key: String)
signal match_start_requested_by_client(peer_id: int)
signal player_disconnected_mid_match(peer_id: int, piece_id: String, player_name: String)
signal player_reconnected_mid_match(new_peer_id: int, piece_id: String, player_name: String)
signal connection_state_changed(new_state: int, state_key: String)
signal heartbeat_updated(rtt_ms: int)
signal cold_start_waiting(elapsed_sec: int, attempt: int)
signal human_peer_left(peer_id: int, remaining_humans: int)

enum TransportMode {
	ENET = 0,
	WEBSOCKET = 1,
}

enum ConnectionState {
	OFFLINE = 0,
	CONNECTING = 1,
	ONLINE = 2,
	RECONNECTING = 3,
}

const GameTypes = preload("res://scripts/core/game_types.gd")
const SessionStore = preload("res://scripts/network/session_store.gd")

const DEFAULT_PORT: int = 7777
const DEFAULT_HOST: String = "127.0.0.1"
const DEFAULT_WS_PORT: int = 8765
const DEFAULT_WS_BIND_ADDRESS: String = "*"
const DEFAULT_WS_URL: String = "ws://127.0.0.1:8765"
const DEFAULT_PRODUCTION_WSS_URL: String = "wss://chess-conquest-3v3-server.onrender.com"
const DEFAULT_PRODUCTION_ROOM_CODE: String = "PLAY"
const COLD_START_HINT_SECONDS: float = 5.0
const COLD_START_TIMEOUT_SECONDS: float = 65.0
const COLD_START_RETRY_INTERVAL_SECONDS: float = 4.0
const RECONNECT_GRACE_SECONDS: float = 45.0
const HEARTBEAT_INTERVAL_SECONDS: float = 5.0
const MAX_PLAYERS: int = 10
const ROOM_CODE_LENGTH: int = 4
const ROOM_CODE_ALPHABET: String = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

const SEAT_IDS: Array[String] = [
	"alpha_0", "alpha_1", "alpha_2", "alpha_3", "alpha_4",
	"bravo_0", "bravo_1", "bravo_2", "bravo_3", "bravo_4",
]

const BALANCED_ROLE_ORDER: Array[int] = [
	GameTypes.PieceRole.KNIGHT,
	GameTypes.PieceRole.ROOK,
	GameTypes.PieceRole.QUEEN,
	GameTypes.PieceRole.BISHOP,
	GameTypes.PieceRole.PAWN,
]

var _peer: MultiplayerPeer = null
var _is_host: bool = false
var _in_match: bool = false
var _local_player_name: String = "Player"
var _local_locale: String = "en"
var _host_address: String = DEFAULT_HOST
var _host_port: int = DEFAULT_PORT
var _transport_mode: int = TransportMode.ENET
var _room_code: String = ""
var _room_code_required: bool = false
var _ws_url: String = DEFAULT_WS_URL
var _client_connected_ws_url: String = ""
var _is_dedicated_server: bool = false
var _allow_dynamic_rooms: bool = false
var _room_owner_peer_id: int = 1
var _room_owner_session_token: String = ""
var _connection_state: int = ConnectionState.OFFLINE
var _last_rtt_ms: int = 0
var _heartbeat_accum: float = 0.0
var _local_session_token: String = ""
var _session_store: SessionStore = SessionStore.new()
var _ws_connect_in_progress: bool = false
var _ws_connect_elapsed: float = 0.0
var _ws_connect_attempt: int = 0
var _ws_retry_countdown: float = -1.0
var _ws_cold_start_notified: bool = false
var _ws_last_reported_sec: int = -1
var _ws_pending_url: String = ""

var _prewarm_sent: bool = false
var _last_prewarm_url: String = ""

# peer_id (int) -> { peer_id, name, team, role, piece_id, locale, session_token }
var _players: Dictionary = {}
# piece_id (String) -> { piece_id, team, slot_index, peer_id, name, role, is_bot, locale }
var _seats: Dictionary = {}
# session_token (String) -> { piece_id, team, role, name, locale, remaining_sec }
var _reserved_seats: Dictionary = {}
var _match_settings: Dictionary = GameTypes.get_default_match_settings()
var _lobby_format_preset: int = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM


func _ready() -> void:
	init_empty_seats()


func init_empty_seats() -> void:
	_players.clear()
	_seats.clear()
	_lobby_format_preset = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
	for i: int in range(GameTypes.MAX_TEAM_SIZE):
		var a_id: String = "alpha_%d" % i
		_seats[a_id] = _make_empty_seat(a_id, GameTypes.Team.ALPHA, i, GameTypes.SEAT_MODE_OPEN)
		var b_id: String = "bravo_%d" % i
		_seats[b_id] = _make_empty_seat(b_id, GameTypes.Team.BRAVO, i, GameTypes.SEAT_MODE_OPEN)


func _make_empty_seat(
	piece_id: String,
	team: int,
	slot_index: int,
	seat_mode: String = GameTypes.SEAT_MODE_OPEN
) -> Dictionary:
	var clean_mode: String = seat_mode if (seat_mode in GameTypes.VALID_SEAT_MODES) else GameTypes.SEAT_MODE_OPEN
	return {
		"piece_id": piece_id,
		"team": team,
		"slot_index": slot_index,
		"peer_id": 0,
		"name": "",
		"display_name": "",
		"role": GameTypes.PieceRole.KNIGHT,
		"seat_mode": clean_mode,
		"locked": (clean_mode == GameTypes.SEAT_MODE_LOCKED),
		"is_bot": (clean_mode == GameTypes.SEAT_MODE_BOT),
		"is_human": false,
		"locale": "en",
	}


static func generate_room_code(length: int = ROOM_CODE_LENGTH) -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var code: String = ""
	var alphabet_len: int = ROOM_CODE_ALPHABET.length()
	for _i: int in range(maxi(1, length)):
		var idx: int = rng.randi_range(0, alphabet_len - 1)
		code += ROOM_CODE_ALPHABET.substr(idx, 1)
	return code


static func is_private_room_code(raw_code: String) -> bool:
	var clean: String = normalize_room_code(raw_code)
	return not clean.is_empty() and clean != DEFAULT_PRODUCTION_ROOM_CODE


static func generate_private_room_code() -> String:
	for _attempt: int in range(24):
		var candidate: String = generate_room_code()
		if candidate != DEFAULT_PRODUCTION_ROOM_CODE:
			return candidate
	return "PVT1"


static func normalize_room_code(raw_code: String) -> String:
	return raw_code.strip_edges().to_upper()


static func is_valid_room_code(raw_code: String) -> bool:
	var normalized: String = normalize_room_code(raw_code)
	if normalized.length() != ROOM_CODE_LENGTH:
		return false
	for i: int in range(normalized.length()):
		if ROOM_CODE_ALPHABET.find(normalized.substr(i, 1)) == -1:
			return false
	return true


static func normalize_ws_url(raw_url: String, default_port: int = DEFAULT_WS_PORT) -> String:
	var trimmed: String = raw_url.strip_edges()
	if trimmed.is_empty():
		return "ws://%s:%d" % [DEFAULT_HOST, default_port]

	var scheme: String = "ws"
	var rest: String = trimmed
	var scheme_sep: int = trimmed.find("://")
	if scheme_sep != -1:
		var raw_scheme: String = trimmed.substr(0, scheme_sep).to_lower()
		rest = trimmed.substr(scheme_sep + 3)
		if raw_scheme == "wss" or raw_scheme == "https":
			scheme = "wss"
		elif raw_scheme == "ws" or raw_scheme == "http":
			scheme = "ws"
		else:
			scheme = raw_scheme

	var path_idx: int = rest.find("/")
	var authority: String = rest if path_idx == -1 else rest.substr(0, path_idx)
	var path: String = "" if path_idx == -1 else rest.substr(path_idx)

	if scheme == "ws" and not authority.is_empty() and authority.find(":") == -1:
		authority = "%s:%d" % [authority, default_port]

	return "%s://%s%s" % [scheme, authority, path]


static func is_valid_ws_url(raw_url: String) -> bool:
	var trimmed: String = raw_url.strip_edges()
	if trimmed.is_empty():
		return false
	if trimmed.find(" ") != -1 or trimmed.find("\t") != -1 or trimmed.find("\n") != -1:
		return false

	var normalized: String = normalize_ws_url(trimmed)
	if not (normalized.begins_with("ws://") or normalized.begins_with("wss://")):
		return false

	var rest: String = normalized.substr(5) if normalized.begins_with("ws://") else normalized.substr(6)
	var path_idx: int = rest.find("/")
	var authority: String = rest if path_idx == -1 else rest.substr(0, path_idx)
	if authority.is_empty():
		return false

	var colon_idx: int = authority.find(":")
	var host_part: String = authority if colon_idx == -1 else authority.substr(0, colon_idx)
	if host_part.is_empty():
		return false
	if colon_idx != -1:
		var port_str: String = authority.substr(colon_idx + 1)
		if not port_str.is_valid_int():
			return false
		var p: int = port_str.to_int()
		if p < 1 or p > 65535:
			return false
	return true


static func extract_port_from_ws_url(raw_url: String, fallback_port: int = DEFAULT_WS_PORT) -> int:
	var normalized: String = normalize_ws_url(raw_url, fallback_port)
	var scheme_sep: int = normalized.find("://")
	if scheme_sep == -1:
		return fallback_port
	var rest: String = normalized.substr(scheme_sep + 3)
	var path_idx: int = rest.find("/")
	var authority: String = rest if path_idx == -1 else rest.substr(0, path_idx)
	var colon_idx: int = authority.find(":")
	if colon_idx == -1:
		return fallback_port
	var port_str: String = authority.substr(colon_idx + 1)
	if not port_str.is_valid_int():
		return fallback_port
	var p: int = port_str.to_int()
	if p >= 1 and p <= 65535:
		return p
	return fallback_port


static func extract_server_url_from_query(query_string: String) -> String:
	var trimmed: String = query_string.strip_edges()
	if trimmed.begins_with("?"):
		trimmed = trimmed.substr(1)
	if trimmed.is_empty():
		return ""
	for pair: String in trimmed.split("&"):
		var eq_idx: int = pair.find("=")
		if eq_idx == -1:
			continue
		var key: String = pair.substr(0, eq_idx).strip_edges().to_lower()
		if key == "server" or key == "ws":
			var raw_val: String = pair.substr(eq_idx + 1).uri_decode().strip_edges()
			if is_valid_ws_url(raw_val):
				return normalize_ws_url(raw_val)
	return ""


static func extract_room_code_from_query(query_string: String) -> String:
	var trimmed: String = query_string.strip_edges()
	if trimmed.begins_with("?"):
		trimmed = trimmed.substr(1)
	if trimmed.is_empty():
		return ""
	for pair: String in trimmed.split("&"):
		var eq_idx: int = pair.find("=")
		if eq_idx == -1:
			continue
		var key: String = pair.substr(0, eq_idx).strip_edges().to_lower()
		if key == "room":
			var raw_val: String = pair.substr(eq_idx + 1).uri_decode()
			var code: String = normalize_room_code(raw_val)
			if is_valid_room_code(code):
				return code
	return ""


static func extract_tab_from_query(query_string: String) -> String:
	var trimmed: String = query_string.strip_edges()
	if trimmed.begins_with("?"):
		trimmed = trimmed.substr(1)
	if trimmed.is_empty():
		return ""
	for pair: String in trimmed.split("&"):
		var eq_idx: int = pair.find("=")
		if eq_idx == -1:
			continue
		var key: String = pair.substr(0, eq_idx).strip_edges().to_lower()
		if key == "tab":
			var raw_val: String = pair.substr(eq_idx + 1).uri_decode().strip_edges().to_lower()
			if raw_val == "private" or raw_val == "public":
				return raw_val
	return ""


static func parse_invite_query(query_string: String, page_protocol: String = "") -> Dictionary:
	var room_code: String = extract_room_code_from_query(query_string)
	var ws_url: String = extract_server_url_from_query(query_string)
	var tab: String = extract_tab_from_query(query_string)
	var ws_rejected_insecure: bool = false
	if not ws_url.is_empty() and is_insecure_ws_on_https(ws_url, page_protocol):
		ws_rejected_insecure = true
		ws_url = ""
	return {
		"has_invite": not room_code.is_empty(),
		"room_code": room_code,
		"ws_url": ws_url,
		"ws_rejected_insecure": ws_rejected_insecure,
		"tab": tab,
	}


static func ws_url_to_http_root(raw_ws_url: String) -> String:
	if not is_valid_ws_url(raw_ws_url):
		return ""
	var normalized: String = normalize_ws_url(raw_ws_url)
	var scheme: String = "https" if normalized.begins_with("wss://") else "http"
	var rest: String = normalized.substr(6) if normalized.begins_with("wss://") else normalized.substr(5)
	var path_idx: int = rest.find("/")
	var authority: String = rest if path_idx == -1 else rest.substr(0, path_idx)
	if authority.is_empty():
		return ""
	return "%s://%s/" % [scheme, authority]


func prewarm_server(ws_url: String = DEFAULT_PRODUCTION_WSS_URL) -> bool:
	if _prewarm_sent:
		return false
	var http_url: String = ws_url_to_http_root(ws_url)
	if http_url.is_empty():
		return false
	_prewarm_sent = true
	_last_prewarm_url = http_url
	if DisplayServer.get_name() == "headless" or not is_inside_tree():
		return true
	var http := HTTPRequest.new()
	http.use_threads = false
	http.timeout = 15.0
	add_child(http)
	http.request_completed.connect(
		func(_result: int, _response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
			http.queue_free(),
		CONNECT_ONE_SHOT
	)
	var err: Error = http.request(http_url)
	if err != OK:
		http.queue_free()
	return true


func has_sent_prewarm() -> bool:
	return _prewarm_sent


func get_last_prewarm_url() -> String:
	return _last_prewarm_url


func cancel_pending_connection() -> void:
	leave_game()
	set_connection_state(ConnectionState.OFFLINE)


static func is_insecure_ws_on_https(ws_url: String, page_protocol: String) -> bool:
	var proto: String = page_protocol.strip_edges().to_lower()
	if not proto.begins_with("https"):
		return false
	var normalized: String = normalize_ws_url(ws_url)
	return normalized.begins_with("ws://")


static func is_localhost_ws_url(ws_url: String) -> bool:
	var normalized: String = normalize_ws_url(ws_url)
	var scheme_sep: int = normalized.find("://")
	if scheme_sep == -1:
		return false
	var rest: String = normalized.substr(scheme_sep + 3)
	var path_idx: int = rest.find("/")
	var authority: String = rest if path_idx == -1 else rest.substr(0, path_idx)
	var host_only: String = authority.to_lower()
	if host_only.begins_with("["):
		var close_idx: int = host_only.find("]")
		if close_idx != -1:
			host_only = host_only.substr(0, close_idx + 1)
	else:
		var colon_idx: int = host_only.find(":")
		if colon_idx != -1:
			host_only = host_only.substr(0, colon_idx)
	return host_only == "127.0.0.1" or host_only == "localhost" or host_only == "0.0.0.0" or host_only == "[::1]"


static func sanitize_saved_ws_url(raw_url: String, page_protocol: String = "") -> String:
	var trimmed: String = raw_url.strip_edges()
	if trimmed.is_empty():
		return ""
	if trimmed == "wss://chess-conquest-3v3.onrender.com" or trimmed == "wss://brskrts62.github.io":
		return ""
	if page_protocol.strip_edges().to_lower().begins_with("https"):
		if is_insecure_ws_on_https(trimmed, page_protocol) or is_localhost_ws_url(trimmed):
			return DEFAULT_PRODUCTION_WSS_URL
	return trimmed


static func get_connection_state_key(state: int) -> String:
	match state:
		ConnectionState.CONNECTING:
			return "NET_STATUS_CONNECTING"
		ConnectionState.ONLINE:
			return "NET_STATUS_ONLINE"
		ConnectionState.RECONNECTING:
			return "NET_STATUS_RECONNECTING"
	return "NET_STATUS_OFFLINE"


func get_connection_state() -> int:
	return _connection_state


func set_connection_state(state: int) -> void:
	if _connection_state == state:
		return
	_connection_state = state
	connection_state_changed.emit(state, get_connection_state_key(state))


func get_last_rtt_ms() -> int:
	return _last_rtt_ms


func get_session_store() -> SessionStore:
	return _session_store


func get_local_session_token() -> String:
	if _local_session_token.is_empty():
		_local_session_token = _session_store.get_or_create_token()
	return _local_session_token


func _process(delta: float) -> void:
	if _ws_connect_in_progress:
		tick_connection_wait(delta)
		return
	if _is_host or _connection_state != ConnectionState.ONLINE:
		return
	_heartbeat_accum += maxf(0.0, delta)
	if _heartbeat_accum >= HEARTBEAT_INTERVAL_SECONDS:
		_heartbeat_accum = 0.0
		send_heartbeat_ping()


func is_ws_connecting() -> bool:
	return _ws_connect_in_progress


func is_cold_start_waiting() -> bool:
	return _ws_connect_in_progress and _ws_cold_start_notified


func get_ws_connect_elapsed() -> float:
	return _ws_connect_elapsed


func get_ws_connect_attempt() -> int:
	return _ws_connect_attempt


func begin_ws_connect_tracking_for_test(ws_url: String) -> void:
	_transport_mode = TransportMode.WEBSOCKET
	_reset_ws_connect_tracking()
	_ws_connect_in_progress = true
	_ws_connect_attempt = 1
	_ws_pending_url = ws_url
	set_connection_state(ConnectionState.CONNECTING)


func tick_connection_wait(delta: float) -> Dictionary:
	if not _ws_connect_in_progress:
		return {"state": "idle", "elapsed": 0.0, "attempt": 0}
	_ws_connect_elapsed += maxf(0.0, delta)
	if _ws_connect_elapsed >= COLD_START_TIMEOUT_SECONDS:
		var final_elapsed: float = _ws_connect_elapsed
		var final_attempt: int = _ws_connect_attempt
		_reset_ws_connect_tracking()
		leave_game()
		set_connection_state(ConnectionState.OFFLINE)
		connection_failed.emit("ERR_JOIN_FAILED")
		return {"state": "timeout", "elapsed": final_elapsed, "attempt": final_attempt}
	if _ws_connect_elapsed >= COLD_START_HINT_SECONDS:
		_ws_cold_start_notified = true
		var sec: int = int(floorf(_ws_connect_elapsed))
		if sec != _ws_last_reported_sec:
			_ws_last_reported_sec = sec
			cold_start_waiting.emit(sec, _ws_connect_attempt)
	if _ws_retry_countdown >= 0.0:
		_ws_retry_countdown -= maxf(0.0, delta)
		if _ws_retry_countdown <= 0.0:
			_ws_retry_countdown = -1.0
			_retry_ws_client_connection()
	return {
		"state": "waking" if _ws_cold_start_notified else "connecting",
		"elapsed": _ws_connect_elapsed,
		"attempt": _ws_connect_attempt,
		"retrying": _ws_retry_countdown >= 0.0,
	}


func handle_ws_attempt_failed_for_retry() -> bool:
	if _ws_connect_in_progress and _transport_mode == TransportMode.WEBSOCKET and _ws_connect_elapsed < COLD_START_TIMEOUT_SECONDS:
		if _peer != null:
			_peer.close()
			_peer = null
		if is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer = null
		_ws_retry_countdown = COLD_START_RETRY_INTERVAL_SECONDS
		set_connection_state(ConnectionState.CONNECTING)
		if _ws_connect_elapsed >= COLD_START_HINT_SECONDS:
			_ws_cold_start_notified = true
			_ws_last_reported_sec = int(floorf(_ws_connect_elapsed))
			cold_start_waiting.emit(_ws_last_reported_sec, _ws_connect_attempt)
		return true
	return false


func _retry_ws_client_connection() -> void:
	_ws_connect_attempt += 1
	if _ws_pending_url.is_empty():
		return
	var ws_peer := WebSocketMultiplayerPeer.new()
	ws_peer.inbound_buffer_size = 524288
	ws_peer.outbound_buffer_size = 524288
	var ws_err: Error = ws_peer.create_client(_ws_pending_url)
	if ws_err == OK:
		_peer = ws_peer
		_bind_multiplayer_signals()
		if is_inside_tree() and multiplayer != null:
			multiplayer.multiplayer_peer = _peer
	else:
		_ws_retry_countdown = COLD_START_RETRY_INTERVAL_SECONDS


func _reset_ws_connect_tracking() -> void:
	_ws_connect_in_progress = false
	_ws_connect_elapsed = 0.0
	_ws_connect_attempt = 0
	_ws_retry_countdown = -1.0
	_ws_cold_start_notified = false
	_ws_last_reported_sec = -1
	_ws_pending_url = ""


func send_heartbeat_ping() -> void:
	if _can_send_rpc() and not _is_host:
		_rpc_heartbeat_ping.rpc_id(1, Time.get_ticks_msec())


func host_game(
	port: int = DEFAULT_PORT,
	player_name: String = "Host",
	locale: String = "en",
	transport_mode: int = TransportMode.ENET,
	room_code: String = "",
	dedicated: bool = false
) -> Error:
	leave_game()

	if port < 1 or port > 65535:
		printerr("[NetworkManager] Invalid port=%d (expected 1..65535)" % port)
		connection_failed.emit("ERR_HOST_FAILED")
		return ERR_INVALID_PARAMETER

	var clean_name: String = _sanitize_name(player_name, "Host")
	_local_player_name = clean_name
	_local_locale = locale if not locale.is_empty() else "en"
	_host_address = DEFAULT_HOST
	_host_port = port
	_transport_mode = transport_mode
	_is_dedicated_server = dedicated
	_allow_dynamic_rooms = false
	_room_owner_peer_id = 0 if dedicated else 1
	_room_owner_session_token = ""

	var peer: MultiplayerPeer = null
	if transport_mode == TransportMode.WEBSOCKET:
		var resolved_code: String = ""
		if room_code.strip_edges().is_empty():
			resolved_code = generate_room_code()
		else:
			if not is_valid_room_code(room_code):
				printerr("[NetworkManager] Invalid room_code='%s' (expected %d chars from '%s')" % [room_code, ROOM_CODE_LENGTH, ROOM_CODE_ALPHABET])
				connection_failed.emit("ERR_INVALID_ROOM_CODE")
				return ERR_INVALID_PARAMETER
			resolved_code = normalize_room_code(room_code)
		_room_code = resolved_code
		_room_code_required = true
		_allow_dynamic_rooms = dedicated and (resolved_code == DEFAULT_PRODUCTION_ROOM_CODE or room_code.strip_edges().is_empty())
		_ws_url = "ws://%s:%d" % [DEFAULT_HOST, port]

		var ws_peer := WebSocketMultiplayerPeer.new()
		ws_peer.inbound_buffer_size = 524288
		ws_peer.outbound_buffer_size = 524288
		var ws_err: Error = ws_peer.create_server(port, DEFAULT_WS_BIND_ADDRESS, null)
		if ws_err != OK:
			printerr("[NetworkManager] WebSocketMultiplayerPeer.create_server failed (port=%d, bind_address='%s', tls=null, err=%d:%s)" % [
				port,
				DEFAULT_WS_BIND_ADDRESS,
				ws_err,
				error_string(ws_err),
			])
			connection_failed.emit("ERR_HOST_FAILED")
			return ws_err
		peer = ws_peer
	else:
		_room_code = normalize_room_code(room_code)
		_room_code_required = not _room_code.is_empty()
		_allow_dynamic_rooms = false

		var enet_peer := ENetMultiplayerPeer.new()
		var enet_err: Error = enet_peer.create_server(port, MAX_PLAYERS - 1)
		if enet_err != OK:
			connection_failed.emit("ERR_HOST_FAILED")
			return enet_err
		peer = enet_peer

	_peer = peer
	_is_host = true
	_in_match = false
	_bind_multiplayer_signals()
	if is_inside_tree() and multiplayer != null:
		multiplayer.multiplayer_peer = _peer

	init_empty_seats()
	if not dedicated:
		server_register_player(1, _local_player_name, _local_locale, _room_code)
	connection_succeeded.emit(true)
	lobby_state_changed.emit(get_lobby_snapshot())
	return OK


func host_websocket_game(
	port: int = DEFAULT_WS_PORT,
	player_name: String = "Host",
	locale: String = "en",
	room_code: String = "",
	dedicated: bool = false
) -> Error:
	return host_game(port, player_name, locale, TransportMode.WEBSOCKET, room_code, dedicated)


func join_game(
	address: String = DEFAULT_HOST,
	port: int = DEFAULT_PORT,
	player_name: String = "Player",
	locale: String = "en",
	transport_mode: int = TransportMode.ENET,
	room_code: String = ""
) -> Error:
	leave_game()

	var clean_name: String = _sanitize_name(player_name, "Player")
	_local_player_name = clean_name
	_local_locale = locale if not locale.is_empty() else "en"
	_transport_mode = transport_mode
	_is_dedicated_server = false
	_room_owner_session_token = ""

	var peer: MultiplayerPeer = null
	if transport_mode == TransportMode.WEBSOCKET:
		if not is_valid_ws_url(address):
			connection_failed.emit("ERR_INVALID_WS_URL")
			return ERR_INVALID_PARAMETER
		var clean_code: String = normalize_room_code(room_code)
		if not is_valid_room_code(clean_code):
			connection_failed.emit("ERR_INVALID_ROOM_CODE")
			return ERR_INVALID_PARAMETER

		var normalized_url: String = normalize_ws_url(address, port)
		_ws_url = normalized_url
		_client_connected_ws_url = normalized_url
		_host_address = normalized_url
		_host_port = extract_port_from_ws_url(normalized_url, port)
		_room_code = clean_code
		_room_code_required = true

		var ws_peer := WebSocketMultiplayerPeer.new()
		ws_peer.inbound_buffer_size = 524288
		ws_peer.outbound_buffer_size = 524288
		var ws_err: Error = ws_peer.create_client(normalized_url)
		if ws_err != OK:
			connection_failed.emit("ERR_JOIN_FAILED")
			return ws_err
		peer = ws_peer
	else:
		var clean_addr: String = address.strip_edges()
		if clean_addr.is_empty():
			clean_addr = DEFAULT_HOST
		_host_address = clean_addr
		_host_port = port
		_room_code = normalize_room_code(room_code)
		_room_code_required = not _room_code.is_empty()
		_allow_dynamic_rooms = false

		var enet_peer := ENetMultiplayerPeer.new()
		var enet_err: Error = enet_peer.create_client(clean_addr, port)
		if enet_err != OK:
			connection_failed.emit("ERR_JOIN_FAILED")
			return enet_err
		peer = enet_peer

	_peer = peer
	_is_host = false
	_in_match = false
	init_empty_seats()
	_bind_multiplayer_signals()
	if is_inside_tree() and multiplayer != null:
		multiplayer.multiplayer_peer = _peer
	if transport_mode == TransportMode.WEBSOCKET:
		_ws_connect_in_progress = true
		_ws_connect_elapsed = 0.0
		_ws_connect_attempt = 1
		_ws_retry_countdown = -1.0
		_ws_cold_start_notified = false
		_ws_last_reported_sec = -1
		_ws_pending_url = _ws_url
		set_connection_state(ConnectionState.CONNECTING)
	return OK


func join_websocket_game(
	ws_url: String = DEFAULT_WS_URL,
	room_code: String = "",
	player_name: String = "Player",
	locale: String = "en"
) -> Error:
	return join_game(ws_url, DEFAULT_WS_PORT, player_name, locale, TransportMode.WEBSOCKET, room_code)


func leave_game() -> void:
	_reset_ws_connect_tracking()
	if _peer != null:
		_peer.close()
		_peer = null
	if is_inside_tree() and multiplayer != null and multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	_is_host = false
	_in_match = false
	_room_code = ""
	_room_code_required = false
	_client_connected_ws_url = ""
	_is_dedicated_server = false
	_room_owner_peer_id = 1
	_room_owner_session_token = ""
	_match_settings = GameTypes.get_default_match_settings()
	init_empty_seats()
	lobby_state_changed.emit(get_lobby_snapshot())


func set_in_match(active: bool) -> void:
	_in_match = active


func is_in_match() -> bool:
	return _in_match


func is_host() -> bool:
	return _is_host


func is_connected_to_network() -> bool:
	if _peer == null:
		return false
	if is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer():
		return multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED
	return _is_host


func get_local_peer_id() -> int:
	if _is_host:
		return 1
	if is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 0


func get_local_piece_id() -> String:
	var pid: int = get_local_peer_id()
	if _players.has(pid):
		return str((_players[pid] as Dictionary).get("piece_id", ""))
	return ""


func get_local_team() -> int:
	var pid: int = get_local_peer_id()
	if _players.has(pid):
		return int((_players[pid] as Dictionary).get("team", GameTypes.Team.NONE))
	return GameTypes.Team.NONE


func get_local_role() -> int:
	var pid: int = get_local_peer_id()
	if _players.has(pid):
		return int((_players[pid] as Dictionary).get("role", GameTypes.PieceRole.KNIGHT))
	return GameTypes.PieceRole.KNIGHT


func get_host_address() -> String:
	return _host_address


func get_host_port() -> int:
	return _host_port


func get_transport_mode() -> int:
	return _transport_mode


func get_room_code() -> String:
	return _room_code


func get_ws_url() -> String:
	if not _is_host and not _client_connected_ws_url.is_empty():
		return _client_connected_ws_url
	return _ws_url


func set_client_ws_url_for_test(ws_url: String) -> void:
	_is_host = false
	_transport_mode = TransportMode.WEBSOCKET
	var normalized: String = normalize_ws_url(ws_url)
	_ws_url = normalized
	_client_connected_ws_url = normalized


func is_dedicated_server() -> bool:
	return _is_dedicated_server


func get_room_owner_peer_id() -> int:
	return _room_owner_peer_id


func get_room_owner_session_token() -> String:
	return _room_owner_session_token


func is_room_owner(peer_id: int) -> bool:
	if _is_dedicated_server:
		return peer_id > 0 and peer_id == _room_owner_peer_id
	return peer_id == 1


func can_local_start_match() -> bool:
	if _is_host and not _is_dedicated_server:
		return true
	if _is_dedicated_server:
		var local_pid: int = get_local_peer_id()
		return local_pid > 0 and local_pid == _room_owner_peer_id
	return false


func configure_server_room_for_test(
	room_code: String,
	transport_mode: int = TransportMode.WEBSOCKET,
	dedicated: bool = false
) -> void:
	_transport_mode = transport_mode
	_room_code = normalize_room_code(room_code)
	_room_code_required = not _room_code.is_empty()
	_is_dedicated_server = dedicated
	_allow_dynamic_rooms = false
	_room_owner_peer_id = 0 if dedicated else 1
	_room_owner_session_token = ""
	_is_host = true
	init_empty_seats()


func get_human_player_count() -> int:
	return _players.size()


func get_reserved_seat_count() -> int:
	return _reserved_seats.size()


func has_reserved_session(session_token: String) -> bool:
	return not session_token.is_empty() and _reserved_seats.has(session_token)


func clear_reservations() -> void:
	_reserved_seats.clear()


func tick_reconnect_reservations(delta: float) -> Array[String]:
	var expired: Array[String] = []
	if _reserved_seats.is_empty():
		return expired
	for token: Variant in _reserved_seats.keys():
		var entry: Dictionary = _reserved_seats[token] as Dictionary
		var rem: float = float(entry.get("remaining_sec", 0.0)) - maxf(0.0, delta)
		if rem <= 0.0:
			expired.append(str(token))
		else:
			entry["remaining_sec"] = rem
			_reserved_seats[token] = entry
	for tok: String in expired:
		_reserved_seats.erase(tok)
		if _is_dedicated_server and tok == _room_owner_session_token:
			if _room_owner_peer_id > 0 and _players.has(_room_owner_peer_id):
				_room_owner_session_token = str((_players[_room_owner_peer_id] as Dictionary).get("session_token", ""))
			else:
				_room_owner_session_token = ""
	return expired


func reset_room_for_rematch() -> void:
	_in_match = false
	_reserved_seats.clear()
	for seat_id: String in SEAT_IDS:
		var seat: Dictionary = _seats.get(seat_id, {})
		if seat.is_empty():
			continue
		var peer_id: int = int(seat.get("peer_id", 0))
		if peer_id <= 0 or not _players.has(peer_id):
			var team: int = int(seat.get("team", GameTypes.Team.ALPHA))
			var slot_idx: int = int(seat.get("slot_index", 0))
			var preserved_mode: String = str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
			if not (preserved_mode in GameTypes.VALID_SEAT_MODES):
				preserved_mode = GameTypes.SEAT_MODE_BOT if bool(seat.get("is_bot", false)) else GameTypes.SEAT_MODE_OPEN
			var preserved_role: int = int(seat.get("role", GameTypes.PieceRole.KNIGHT))
			var restored: Dictionary = _make_empty_seat(seat_id, team, slot_idx, preserved_mode)
			restored["role"] = preserved_role
			_seats[seat_id] = restored
	_broadcast_lobby_state()


func set_allow_dynamic_rooms(enabled: bool) -> void:
	_allow_dynamic_rooms = enabled


func reset_room_to_clean_default() -> void:
	_in_match = false
	_reserved_seats.clear()
	_room_owner_peer_id = 0 if _is_dedicated_server else 1
	_room_owner_session_token = ""
	if _is_dedicated_server and _allow_dynamic_rooms:
		_room_code = DEFAULT_PRODUCTION_ROOM_CODE
	_match_settings = GameTypes.get_default_match_settings()
	init_empty_seats()
	_broadcast_lobby_state()


# --- Server-Authoritative Lobby Mutations (also directly testable headless) ---

func server_register_player(
	peer_id: int,
	player_name: String,
	locale: String = "en",
	room_code: String = "",
	session_token: String = ""
) -> Dictionary:
	if _seats.is_empty():
		init_empty_seats()

	if _room_code_required and peer_id != 1:
		var clean_code: String = normalize_room_code(room_code)
		if clean_code != _room_code:
			if _is_dedicated_server and _allow_dynamic_rooms and is_valid_room_code(clean_code) and _players.is_empty() and _reserved_seats.is_empty() and not _in_match:
				_room_code = clean_code
			else:
				return {"ok": false, "reason": "ERR_ROOM_CODE_MISMATCH"}

	if _players.has(peer_id):
		return {"ok": true, "seat": _players[peer_id]}

	# Reconnect mid-match using reserved session_token.
	if _in_match and not session_token.is_empty() and _reserved_seats.has(session_token):
		var resv: Dictionary = _reserved_seats[session_token] as Dictionary
		var r_seat_id: String = str(resv.get("piece_id", ""))
		var r_team: int = int(resv.get("team", GameTypes.Team.ALPHA))
		var r_role: int = int(resv.get("role", GameTypes.PieceRole.KNIGHT))
		var r_name: String = _sanitize_name(player_name, str(resv.get("name", "Player %d" % peer_id)))
		var r_locale: String = locale if not locale.is_empty() else str(resv.get("locale", "en"))
		var was_owner: bool = bool(resv.get("was_room_owner", false)) or (not _room_owner_session_token.is_empty() and session_token == _room_owner_session_token)
		_reserved_seats.erase(session_token)

		var restored_player := {
			"peer_id": peer_id,
			"name": r_name,
			"team": r_team,
			"role": r_role,
			"piece_id": r_seat_id,
			"locale": r_locale,
			"session_token": session_token,
		}
		_players[peer_id] = restored_player
		if _seats.has(r_seat_id):
			var seat: Dictionary = _seats[r_seat_id] as Dictionary
			seat["peer_id"] = peer_id
			seat["name"] = r_name
			seat["display_name"] = r_name
			seat["role"] = r_role
			seat["seat_mode"] = GameTypes.SEAT_MODE_OPEN
			seat["locked"] = false
			seat["is_bot"] = false
			seat["is_human"] = true
			seat["locale"] = r_locale
			_seats[r_seat_id] = seat
		if _is_dedicated_server and (was_owner or _room_owner_peer_id <= 0):
			_room_owner_peer_id = peer_id
			_room_owner_session_token = session_token
		player_reconnected_mid_match.emit(peer_id, r_seat_id, r_name)
		_broadcast_lobby_state()
		return {
			"ok": true,
			"reconnected": true,
			"piece_id": r_seat_id,
			"team": r_team,
			"role": r_role,
			"seat": restored_player,
		}

	if _players.size() >= MAX_PLAYERS:
		return {"ok": false, "reason": "ERR_ROOM_FULL"}

	var alpha_count: int = _count_humans_on_team(GameTypes.Team.ALPHA)
	var bravo_count: int = _count_humans_on_team(GameTypes.Team.BRAVO)
	var assigned_team: int = GameTypes.Team.ALPHA if alpha_count <= bravo_count else GameTypes.Team.BRAVO

	var seat_id: String = _find_open_seat_id(assigned_team)
	if seat_id.is_empty():
		assigned_team = GameTypes.get_enemy_team(assigned_team)
		seat_id = _find_open_seat_id(assigned_team)
	if seat_id.is_empty():
		return {"ok": false, "reason": "ERR_MATCH_IN_PROGRESS" if _in_match else "ERR_ROOM_FULL"}

	var clean_name: String = _sanitize_name(player_name, "Player %d" % peer_id)
	var clean_locale: String = locale if not locale.is_empty() else "en"
	var assigned_role: int = _pick_unused_role_on_team(assigned_team)

	var player_entry := {
		"peer_id": peer_id,
		"name": clean_name,
		"team": assigned_team,
		"role": assigned_role,
		"piece_id": seat_id,
		"locale": clean_locale,
		"session_token": session_token,
	}
	_players[peer_id] = player_entry

	var seat: Dictionary = _seats[seat_id]
	seat["peer_id"] = peer_id
	seat["name"] = clean_name
	seat["display_name"] = clean_name
	seat["role"] = assigned_role
	seat["seat_mode"] = GameTypes.SEAT_MODE_OPEN
	seat["locked"] = false
	seat["is_bot"] = false
	seat["is_human"] = true
	seat["locale"] = clean_locale
	_seats[seat_id] = seat

	if _is_dedicated_server:
		if not _room_owner_session_token.is_empty() and session_token == _room_owner_session_token:
			_room_owner_peer_id = peer_id
		elif _room_owner_peer_id <= 0:
			_room_owner_peer_id = peer_id
			_room_owner_session_token = session_token

	_broadcast_lobby_state()
	return {"ok": true, "piece_id": seat_id, "team": assigned_team, "role": assigned_role}


func server_set_player_team(peer_id: int, target_team: int) -> Dictionary:
	if not _players.has(peer_id):
		return {"ok": false, "reason": "unknown_peer"}
	if target_team != GameTypes.Team.ALPHA and target_team != GameTypes.Team.BRAVO:
		return {"ok": false, "reason": "invalid_team"}

	var player_entry: Dictionary = _players[peer_id]
	var old_team: int = int(player_entry.get("team", GameTypes.Team.NONE))
	if old_team == target_team:
		return {"ok": true, "piece_id": player_entry.get("piece_id", "")}

	var new_seat_id: String = _find_open_seat_id(target_team)
	if new_seat_id.is_empty():
		return {"ok": false, "reason": "ERR_TEAM_FULL"}

	var old_seat_id: String = str(player_entry.get("piece_id", ""))
	if _seats.has(old_seat_id):
		var old_seat: Dictionary = _seats[old_seat_id]
		var old_slot: int = int(old_seat.get("slot_index", 0))
		_seats[old_seat_id] = _make_empty_seat(old_seat_id, old_team, old_slot)

	var role: int = int(player_entry.get("role", GameTypes.PieceRole.KNIGHT))
	player_entry["team"] = target_team
	player_entry["piece_id"] = new_seat_id
	_players[peer_id] = player_entry

	var new_seat: Dictionary = _seats[new_seat_id]
	new_seat["peer_id"] = peer_id
	new_seat["name"] = str(player_entry.get("name", ""))
	new_seat["display_name"] = str(player_entry.get("name", ""))
	new_seat["role"] = role
	new_seat["seat_mode"] = GameTypes.SEAT_MODE_OPEN
	new_seat["locked"] = false
	new_seat["is_bot"] = false
	new_seat["is_human"] = true
	new_seat["locale"] = str(player_entry.get("locale", "en"))
	_seats[new_seat_id] = new_seat

	_broadcast_lobby_state()
	return {"ok": true, "piece_id": new_seat_id, "team": target_team}


func server_set_player_role(peer_id: int, role: int) -> Dictionary:
	if not _players.has(peer_id):
		return {"ok": false, "reason": "unknown_peer"}
	if not (role in BALANCED_ROLE_ORDER):
		return {"ok": false, "reason": "invalid_role"}

	var player_entry: Dictionary = _players[peer_id]
	player_entry["role"] = role
	_players[peer_id] = player_entry

	var seat_id: String = str(player_entry.get("piece_id", ""))
	if _seats.has(seat_id):
		var seat: Dictionary = _seats[seat_id]
		seat["role"] = role
		_seats[seat_id] = seat

	_broadcast_lobby_state()
	return {"ok": true, "role": role}


func server_handle_peer_disconnected(peer_id: int) -> Dictionary:
	if not _players.has(peer_id):
		return {"ok": false, "reason": "unknown_peer"}

	var player_entry: Dictionary = _players[peer_id]
	var seat_id: String = str(player_entry.get("piece_id", ""))
	var player_name: String = str(player_entry.get("name", ""))
	var preserved_role: int = int(player_entry.get("role", GameTypes.PieceRole.KNIGHT))
	var team: int = int(player_entry.get("team", GameTypes.Team.ALPHA))
	var session_token: String = str(player_entry.get("session_token", ""))
	var player_locale: String = str(player_entry.get("locale", "en"))
	var was_owner: bool = (peer_id == _room_owner_peer_id) or (not session_token.is_empty() and session_token == _room_owner_session_token)
	_players.erase(peer_id)

	if _in_match and not session_token.is_empty():
		_reserved_seats[session_token] = {
			"piece_id": seat_id,
			"team": team,
			"role": preserved_role,
			"name": player_name,
			"locale": player_locale,
			"was_room_owner": was_owner,
			"remaining_sec": RECONNECT_GRACE_SECONDS,
		}

	if _seats.has(seat_id):
		var slot_idx: int = int((_seats[seat_id] as Dictionary).get("slot_index", 0))
		var target_mode: String = GameTypes.SEAT_MODE_BOT if _in_match else GameTypes.SEAT_MODE_OPEN
		var bot_seat: Dictionary = _make_empty_seat(seat_id, team, slot_idx, target_mode)
		if _in_match:
			bot_seat["role"] = preserved_role
		_seats[seat_id] = bot_seat

	if _is_dedicated_server and peer_id == _room_owner_peer_id:
		var remaining_keys: Array = _players.keys()
		remaining_keys.sort()
		_room_owner_peer_id = int(remaining_keys[0]) if not remaining_keys.is_empty() else 0

	if _in_match:
		player_disconnected_mid_match.emit(peer_id, seat_id, player_name)

	_broadcast_lobby_state()
	human_peer_left.emit(peer_id, _players.size())
	return {
		"ok": true,
		"piece_id": seat_id,
		"player_name": player_name,
		"bot_takeover": true,
	}


func get_match_settings() -> Dictionary:
	return _match_settings.duplicate(true)


func server_set_match_settings(sender_peer_id: int, settings: Dictionary) -> Dictionary:
	if not _is_host:
		return {"ok": false, "reason": "not_host"}
	if _in_match:
		return {"ok": false, "reason": "already_in_match"}
	if not is_room_owner(sender_peer_id):
		return {"ok": false, "reason": "not_room_owner"}
	_match_settings = GameTypes.sanitize_match_settings(settings)
	_broadcast_lobby_state()
	return {"ok": true, "match_settings": _match_settings.duplicate(true)}


func get_lobby_format_preset() -> int:
	return _lobby_format_preset


func detect_lobby_format_preset() -> int:
	var a_open: int = 0
	var b_open: int = 0
	for i: int in range(GameTypes.MAX_TEAM_SIZE):
		var a_seat: Dictionary = _seats.get("alpha_%d" % i, {})
		var b_seat: Dictionary = _seats.get("bravo_%d" % i, {})
		var a_is_locked: bool = int(a_seat.get("peer_id", 0)) <= 0 and str(a_seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED
		var b_is_locked: bool = int(b_seat.get("peer_id", 0)) <= 0 and str(b_seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED
		if not a_is_locked:
			a_open += 1
		if not b_is_locked:
			b_open += 1
	if a_open == 5 and b_open == 5:
		return GameTypes.LobbyFormatPreset.FORMAT_5V5
	if a_open == 3 and b_open == 3:
		return GameTypes.LobbyFormatPreset.FORMAT_3V3
	if a_open == 2 and b_open == 2:
		return GameTypes.LobbyFormatPreset.FORMAT_2V2
	if a_open == 1 and b_open == 1:
		return GameTypes.LobbyFormatPreset.FORMAT_1V1
	return GameTypes.LobbyFormatPreset.FORMAT_CUSTOM


func server_apply_format_preset(sender_peer_id: int, preset: int) -> Dictionary:
	if not _is_host:
		return {"ok": false, "reason": "not_host"}
	if _in_match:
		return {"ok": false, "reason": "already_in_match"}
	if not is_room_owner(sender_peer_id):
		return {"ok": false, "reason": "not_room_owner"}
	if not (preset in [
		GameTypes.LobbyFormatPreset.FORMAT_5V5,
		GameTypes.LobbyFormatPreset.FORMAT_3V3,
		GameTypes.LobbyFormatPreset.FORMAT_2V2,
		GameTypes.LobbyFormatPreset.FORMAT_1V1,
		GameTypes.LobbyFormatPreset.FORMAT_CUSTOM,
	]):
		return {"ok": false, "reason": "invalid_preset"}

	if preset == GameTypes.LobbyFormatPreset.FORMAT_CUSTOM:
		_lobby_format_preset = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
		_broadcast_lobby_state()
		return {"ok": true, "format_preset": _lobby_format_preset}

	var max_slots: int = GameTypes.MAX_TEAM_SIZE
	if preset == GameTypes.LobbyFormatPreset.FORMAT_3V3:
		max_slots = 3
	elif preset == GameTypes.LobbyFormatPreset.FORMAT_2V2:
		max_slots = 2
	elif preset == GameTypes.LobbyFormatPreset.FORMAT_1V1:
		max_slots = 1

	# Compact human players into lower slots if their current slot would be locked.
	for team: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var prefix: String = "alpha_" if team == GameTypes.Team.ALPHA else "bravo_"
		for i: int in range(max_slots, GameTypes.MAX_TEAM_SIZE):
			var sid: String = "%s%d" % [prefix, i]
			var seat: Dictionary = _seats.get(sid, {})
			var occ_peer: int = int(seat.get("peer_id", 0))
			if occ_peer > 0:
				for j: int in range(0, max_slots):
					var cand_id: String = "%s%d" % [prefix, j]
					var cand_seat: Dictionary = _seats.get(cand_id, {})
					if int(cand_seat.get("peer_id", 0)) <= 0:
						_move_peer_between_seats(occ_peer, sid, cand_id)
						break

		for i: int in range(GameTypes.MAX_TEAM_SIZE):
			var sid: String = "%s%d" % [prefix, i]
			var seat: Dictionary = _seats.get(sid, {})
			if int(seat.get("peer_id", 0)) > 0:
				continue
			if i >= max_slots:
				seat["seat_mode"] = GameTypes.SEAT_MODE_LOCKED
				seat["locked"] = true
				seat["is_bot"] = false
			elif str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED:
				seat["seat_mode"] = GameTypes.SEAT_MODE_OPEN
				seat["locked"] = false
				seat["is_bot"] = false
			_seats[sid] = seat

	_lobby_format_preset = detect_lobby_format_preset()
	_broadcast_lobby_state()
	return {"ok": true, "format_preset": _lobby_format_preset}


func server_set_seat_mode(sender_peer_id: int, seat_id: String, mode: String) -> Dictionary:
	if not _is_host:
		return {"ok": false, "reason": "not_host"}
	if _in_match:
		return {"ok": false, "reason": "already_in_match"}
	if not is_room_owner(sender_peer_id):
		return {"ok": false, "reason": "not_room_owner"}
	if not _seats.has(seat_id):
		return {"ok": false, "reason": "unknown_seat"}
	if not (mode in GameTypes.VALID_SEAT_MODES):
		return {"ok": false, "reason": "invalid_seat_mode"}

	var seat: Dictionary = _seats[seat_id] as Dictionary
	if int(seat.get("peer_id", 0)) > 0:
		return {"ok": false, "reason": "seat_occupied"}

	seat["seat_mode"] = mode
	seat["locked"] = (mode == GameTypes.SEAT_MODE_LOCKED)
	seat["is_bot"] = (mode == GameTypes.SEAT_MODE_BOT)
	seat["is_human"] = false
	_seats[seat_id] = seat
	_lobby_format_preset = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
	_broadcast_lobby_state()
	return {"ok": true, "seat_id": seat_id, "seat_mode": mode, "locked": seat["locked"], "format_preset": _lobby_format_preset}


func server_cycle_seat_mode(sender_peer_id: int, seat_id: String) -> Dictionary:
	if not _seats.has(seat_id):
		return {"ok": false, "reason": "unknown_seat"}
	var seat: Dictionary = _seats[seat_id] as Dictionary
	if int(seat.get("peer_id", 0)) > 0:
		return {"ok": false, "reason": "seat_occupied"}
	var cur_mode: String = str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
	var next_mode: String = GameTypes.SEAT_MODE_BOT
	if cur_mode == GameTypes.SEAT_MODE_BOT:
		next_mode = GameTypes.SEAT_MODE_LOCKED
	elif cur_mode == GameTypes.SEAT_MODE_LOCKED:
		next_mode = GameTypes.SEAT_MODE_OPEN
	return server_set_seat_mode(sender_peer_id, seat_id, next_mode)


func server_fill_open_seats_with_bots(sender_peer_id: int) -> Dictionary:
	if not _is_host:
		return {"ok": false, "reason": "not_host"}
	if _in_match:
		return {"ok": false, "reason": "already_in_match"}
	if not is_room_owner(sender_peer_id):
		return {"ok": false, "reason": "not_room_owner"}

	var changed: int = 0
	for seat_id: String in SEAT_IDS:
		var seat: Dictionary = _seats.get(seat_id, {})
		if int(seat.get("peer_id", 0)) <= 0 and str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_OPEN and not bool(seat.get("locked", false)):
			seat["seat_mode"] = GameTypes.SEAT_MODE_BOT
			seat["locked"] = false
			seat["is_bot"] = true
			seat["is_human"] = false
			_seats[seat_id] = seat
			changed += 1
	_broadcast_lobby_state()
	return {"ok": true, "bots_added": changed}


func server_move_player_to_seat(peer_id: int, target_seat_id: String) -> Dictionary:
	if not _players.has(peer_id):
		return {"ok": false, "reason": "unknown_peer"}
	if _in_match:
		return {"ok": false, "reason": "already_in_match"}
	if not _seats.has(target_seat_id):
		return {"ok": false, "reason": "unknown_seat"}

	var target_seat: Dictionary = _seats[target_seat_id] as Dictionary
	if int(target_seat.get("peer_id", 0)) > 0:
		return {"ok": false, "reason": "seat_occupied"}
	var target_mode: String = str(target_seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
	if target_mode == GameTypes.SEAT_MODE_LOCKED or bool(target_seat.get("locked", false)):
		return {"ok": false, "reason": "ERR_SEAT_LOCKED"}
	if target_mode == GameTypes.SEAT_MODE_BOT:
		return {"ok": false, "reason": "seat_is_bot"}

	var old_seat_id: String = str((_players[peer_id] as Dictionary).get("piece_id", ""))
	if old_seat_id == target_seat_id:
		return {"ok": true, "piece_id": target_seat_id}
	_move_peer_between_seats(peer_id, old_seat_id, target_seat_id)
	_broadcast_lobby_state()
	return {"ok": true, "piece_id": target_seat_id, "team": int(target_seat.get("team", GameTypes.Team.ALPHA))}


func _move_peer_between_seats(peer_id: int, old_seat_id: String, new_seat_id: String) -> void:
	if not _players.has(peer_id) or not _seats.has(new_seat_id):
		return
	var player_entry: Dictionary = _players[peer_id]
	var new_seat: Dictionary = _seats[new_seat_id]
	var new_team: int = int(new_seat.get("team", GameTypes.Team.ALPHA))

	if _seats.has(old_seat_id):
		var old_seat: Dictionary = _seats[old_seat_id]
		var old_team: int = int(old_seat.get("team", GameTypes.Team.ALPHA))
		var old_slot: int = int(old_seat.get("slot_index", 0))
		_seats[old_seat_id] = _make_empty_seat(old_seat_id, old_team, old_slot, GameTypes.SEAT_MODE_OPEN)

	player_entry["team"] = new_team
	player_entry["piece_id"] = new_seat_id
	_players[peer_id] = player_entry

	new_seat["peer_id"] = peer_id
	new_seat["name"] = str(player_entry.get("name", ""))
	new_seat["display_name"] = str(player_entry.get("name", ""))
	new_seat["role"] = int(player_entry.get("role", GameTypes.PieceRole.KNIGHT))
	new_seat["seat_mode"] = GameTypes.SEAT_MODE_OPEN
	new_seat["locked"] = false
	new_seat["is_bot"] = false
	new_seat["is_human"] = true
	new_seat["locale"] = str(player_entry.get("locale", "en"))
	_seats[new_seat_id] = new_seat


func get_active_participant_counts() -> Dictionary:
	var alpha_count: int = 0
	var bravo_count: int = 0
	var bot_count: int = 0
	var human_count: int = 0
	for seat_id: String in SEAT_IDS:
		var seat: Dictionary = _seats.get(seat_id, {})
		var peer_id: int = int(seat.get("peer_id", 0))
		var mode: String = str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
		var is_active: bool = (peer_id > 0) or (mode == GameTypes.SEAT_MODE_BOT)
		if not is_active:
			continue
		if peer_id > 0:
			human_count += 1
		else:
			bot_count += 1
		if int(seat.get("team", GameTypes.Team.NONE)) == GameTypes.Team.ALPHA:
			alpha_count += 1
		else:
			bravo_count += 1
	var roster_label: String = GameTypes.format_live_roster_label(alpha_count, bravo_count)
	return {
		"alpha": alpha_count,
		"bravo": bravo_count,
		"humans": human_count,
		"bots": bot_count,
		"roster_label": roster_label,
		"format_label": roster_label,
		"preset": _lobby_format_preset,
	}


func can_start_match_with_current_roster() -> Dictionary:
	var counts: Dictionary = get_active_participant_counts()
	var alpha: int = int(counts.get("alpha", 0))
	var bravo: int = int(counts.get("bravo", 0))
	var roster_label: String = str(counts.get("format_label", "0v0"))
	if alpha < 1 or bravo < 1:
		return {
			"ok": false,
			"reason": "ERR_MIN_ONE_PER_TEAM",
			"alpha": alpha,
			"bravo": bravo,
			"format_label": roster_label,
			"preset": _lobby_format_preset,
		}
	# v2.2.2 Dynamic 1v1-5v5 start: once both teams have >= 1 human or bot,
	# empty seats are automatically ignored on match start (no manual locking needed).
	return {
		"ok": true,
		"reason": "",
		"alpha": alpha,
		"bravo": bravo,
		"format_label": roster_label,
		"preset": _lobby_format_preset,
	}


func build_final_match_roster() -> Dictionary:
	var final_seats: Dictionary = {}
	var alpha_roles: Array[int] = []
	var bravo_roles: Array[int] = []
	var alpha_piece_ids: Array[String] = []
	var bravo_piece_ids: Array[String] = []
	var human_piece_ids: Array[String] = []
	var peer_to_piece: Dictionary = {}
	var piece_to_peer: Dictionary = {}

	var used_alpha_roles: Array[int] = []
	var used_bravo_roles: Array[int] = []

	for seat_id: String in SEAT_IDS:
		var seat: Dictionary = (_seats.get(seat_id, {}) as Dictionary).duplicate(true)
		var peer_id: int = int(seat.get("peer_id", 0))
		var team: int = int(seat.get("team", GameTypes.Team.ALPHA))
		if peer_id > 0:
			var r: int = int(seat.get("role", GameTypes.PieceRole.KNIGHT))
			if team == GameTypes.Team.ALPHA:
				used_alpha_roles.append(r)
			else:
				used_bravo_roles.append(r)

	for i: int in range(GameTypes.MAX_TEAM_SIZE):
		var a_id: String = "alpha_%d" % i
		var a_raw: Dictionary = (_seats.get(a_id, {}) as Dictionary).duplicate(true)
		var a_peer: int = int(a_raw.get("peer_id", 0))
		var a_mode: String = str(a_raw.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
		if a_peer > 0:
			a_raw["is_bot"] = false
			a_raw["is_human"] = true
			a_raw["display_name"] = str(a_raw.get("name", ""))
			final_seats[a_id] = a_raw
			human_piece_ids.append(a_id)
			peer_to_piece[a_peer] = a_id
			piece_to_peer[a_id] = a_peer
			alpha_piece_ids.append(a_id)
			alpha_roles.append(int(a_raw.get("role", GameTypes.PieceRole.KNIGHT)))
		elif a_mode == GameTypes.SEAT_MODE_BOT:
			var bot_role_a: int = _pick_bot_role(used_alpha_roles)
			used_alpha_roles.append(bot_role_a)
			a_raw["role"] = bot_role_a
			a_raw["is_bot"] = true
			a_raw["is_human"] = false
			a_raw["display_name"] = ""
			a_raw["peer_id"] = 0
			final_seats[a_id] = a_raw
			alpha_piece_ids.append(a_id)
			alpha_roles.append(bot_role_a)

		var b_id: String = "bravo_%d" % i
		var b_raw: Dictionary = (_seats.get(b_id, {}) as Dictionary).duplicate(true)
		var b_peer: int = int(b_raw.get("peer_id", 0))
		var b_mode: String = str(b_raw.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
		if b_peer > 0:
			b_raw["is_bot"] = false
			b_raw["is_human"] = true
			b_raw["display_name"] = str(b_raw.get("name", ""))
			final_seats[b_id] = b_raw
			human_piece_ids.append(b_id)
			peer_to_piece[b_peer] = b_id
			piece_to_peer[b_id] = b_peer
			bravo_piece_ids.append(b_id)
			bravo_roles.append(int(b_raw.get("role", GameTypes.PieceRole.KNIGHT)))
		elif b_mode == GameTypes.SEAT_MODE_BOT:
			var bot_role_b: int = _pick_bot_role(used_bravo_roles)
			used_bravo_roles.append(bot_role_b)
			b_raw["role"] = bot_role_b
			b_raw["is_bot"] = true
			b_raw["is_human"] = false
			b_raw["display_name"] = ""
			b_raw["peer_id"] = 0
			final_seats[b_id] = b_raw
			bravo_piece_ids.append(b_id)
			bravo_roles.append(bot_role_b)

	return {
		"seats": final_seats,
		"alpha_roles": alpha_roles,
		"bravo_roles": bravo_roles,
		"alpha_piece_ids": alpha_piece_ids,
		"bravo_piece_ids": bravo_piece_ids,
		"format_label": GameTypes.format_match_roster_label(alpha_piece_ids.size(), bravo_piece_ids.size()),
		"human_piece_ids": human_piece_ids,
		"peer_to_piece": peer_to_piece,
		"piece_to_peer": piece_to_peer,
		"match_settings": _match_settings.duplicate(true),
	}


func get_lobby_snapshot() -> Dictionary:
	return {
		"seats": _seats.duplicate(true),
		"players": _players.duplicate(true),
		"in_match": _in_match,
		"host_port": _host_port,
		"room_code": _room_code,
		"transport_mode": _transport_mode,
		"ws_url": _ws_url,
		"is_dedicated_server": _is_dedicated_server,
		"room_owner_peer_id": _room_owner_peer_id,
		"match_settings": _match_settings.duplicate(true),
		"format_preset": _lobby_format_preset,
	}


func apply_lobby_snapshot(snapshot: Dictionary) -> void:
	_in_match = bool(snapshot.get("in_match", false))
	_host_port = int(snapshot.get("host_port", DEFAULT_PORT))
	_room_code = str(snapshot.get("room_code", _room_code))
	_transport_mode = int(snapshot.get("transport_mode", _transport_mode))
	var snap_ws_url: String = str(snapshot.get("ws_url", _ws_url))
	if _is_host:
		_ws_url = snap_ws_url
	elif not _client_connected_ws_url.is_empty():
		_ws_url = _client_connected_ws_url
	elif _ws_url.is_empty() or (not _ws_url.begins_with("wss://") and not is_localhost_ws_url(snap_ws_url)):
		_ws_url = snap_ws_url
	_is_dedicated_server = bool(snapshot.get("is_dedicated_server", false))
	_room_owner_peer_id = int(snapshot.get("room_owner_peer_id", 1))
	if snapshot.has("match_settings") and typeof(snapshot["match_settings"]) == TYPE_DICTIONARY:
		_match_settings = GameTypes.sanitize_match_settings(snapshot["match_settings"] as Dictionary)
	_lobby_format_preset = int(snapshot.get("format_preset", GameTypes.LobbyFormatPreset.FORMAT_CUSTOM))

	_seats.clear()
	var raw_seats: Dictionary = snapshot.get("seats", {})
	for key: Variant in raw_seats.keys():
		var sid: String = str(key)
		var seat_copy: Dictionary = (raw_seats[key] as Dictionary).duplicate(true)
		var s_mode: String = str(seat_copy.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
		var is_locked_val: bool = bool(seat_copy.get("locked", s_mode == GameTypes.SEAT_MODE_LOCKED))
		seat_copy["locked"] = is_locked_val
		if is_locked_val and int(seat_copy.get("peer_id", 0)) <= 0:
			seat_copy["seat_mode"] = GameTypes.SEAT_MODE_LOCKED
		_seats[sid] = seat_copy

	_players.clear()
	var raw_players: Dictionary = snapshot.get("players", {})
	for key: Variant in raw_players.keys():
		var pid: int = int(key)
		_players[pid] = (raw_players[key] as Dictionary).duplicate(true)

	lobby_state_changed.emit(get_lobby_snapshot())


# --- Client Request Wrappers ---

func request_switch_team(target_team: int) -> void:
	if _is_host:
		server_set_player_team(1, target_team)
		return
	if _can_send_rpc():
		_rpc_request_switch_team.rpc_id(1, target_team)


func request_select_role(role: int) -> void:
	if _is_host:
		server_set_player_role(1, role)
		return
	if _can_send_rpc():
		_rpc_request_select_role.rpc_id(1, role)


func request_start_match() -> void:
	if not bool(can_start_match_with_current_roster().get("ok", false)):
		return
	if _is_host and not _is_dedicated_server:
		match_start_requested_by_client.emit(1)
		return
	if _can_send_rpc():
		_rpc_request_start_match.rpc_id(1)


func request_apply_format_preset(preset: int) -> void:
	if _is_host and not _is_dedicated_server:
		server_apply_format_preset(1, preset)
		return
	if _can_send_rpc():
		_rpc_request_apply_format_preset.rpc_id(1, preset)


func request_set_seat_mode(seat_id: String, mode: String) -> void:
	if _is_host and not _is_dedicated_server:
		server_set_seat_mode(1, seat_id, mode)
		return
	if _can_send_rpc():
		_rpc_request_set_seat_mode.rpc_id(1, seat_id, mode)


func request_cycle_seat_mode(seat_id: String) -> void:
	if _is_host and not _is_dedicated_server:
		server_cycle_seat_mode(1, seat_id)
		return
	if _can_send_rpc():
		_rpc_request_cycle_seat_mode.rpc_id(1, seat_id)


func request_fill_open_seats_with_bots() -> void:
	if _is_host and not _is_dedicated_server:
		server_fill_open_seats_with_bots(1)
		return
	if _can_send_rpc():
		_rpc_request_fill_open_seats_with_bots.rpc_id(1)


func request_move_to_seat(seat_id: String) -> void:
	if _is_host and not _is_dedicated_server:
		server_move_player_to_seat(1, seat_id)
		return
	if _can_send_rpc():
		_rpc_request_move_to_seat.rpc_id(1, seat_id)


func request_update_match_settings(settings: Dictionary) -> void:
	var clean: Dictionary = GameTypes.sanitize_match_settings(settings)
	if _is_host and not _is_dedicated_server:
		server_set_match_settings(1, clean)
		return
	if _can_send_rpc():
		_rpc_request_update_match_settings.rpc_id(1, clean)


# --- RPCs ---

@rpc("any_peer", "reliable")
func _rpc_register_player(player_name: String, locale: String, room_code: String = "", session_token: String = "") -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	var res: Dictionary = server_register_player(sender_id, player_name, locale, room_code, session_token)
	if bool(res.get("ok", false)):
		if sender_id > 1 and _can_send_rpc():
			_rpc_registration_accepted.rpc_id(sender_id, get_lobby_snapshot())
	else:
		var reason_key: String = str(res.get("reason", "ERR_JOIN_FAILED"))
		if sender_id > 1 and _can_send_rpc():
			_rpc_registration_rejected.rpc_id(sender_id, reason_key)


@rpc("authority", "reliable")
func _rpc_registration_accepted(snapshot: Dictionary) -> void:
	apply_lobby_snapshot(snapshot)
	connection_succeeded.emit(false)


@rpc("authority", "reliable")
func _rpc_registration_rejected(reason_key: String) -> void:
	_reset_ws_connect_tracking()
	leave_game()
	registration_rejected.emit(reason_key)
	connection_failed.emit(reason_key)


@rpc("any_peer", "reliable")
func _rpc_request_start_match() -> void:
	if not _is_host or _in_match:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	if sender_id == _room_owner_peer_id and bool(can_start_match_with_current_roster().get("ok", false)):
		match_start_requested_by_client.emit(sender_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_apply_format_preset(preset: int) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_apply_format_preset(sender_id, preset)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_set_seat_mode(seat_id: String, mode: String) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_set_seat_mode(sender_id, seat_id, mode)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_cycle_seat_mode(seat_id: String) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_cycle_seat_mode(sender_id, seat_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_fill_open_seats_with_bots() -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_fill_open_seats_with_bots(sender_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_move_to_seat(seat_id: String) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_move_player_to_seat(sender_id, seat_id)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_switch_team(target_team: int) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_set_player_team(sender_id, target_team)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_select_role(role: int) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_set_player_role(sender_id, role)


@rpc("any_peer", "call_local", "reliable")
func _rpc_request_update_match_settings(settings: Dictionary) -> void:
	if not _is_host:
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id <= 0:
		sender_id = 1
	server_set_match_settings(sender_id, settings)


@rpc("authority", "call_local", "reliable")
func _rpc_sync_lobby_state(snapshot: Dictionary) -> void:
	apply_lobby_snapshot(snapshot)


@rpc("any_peer", "unreliable")
func _rpc_heartbeat_ping(sent_msec: int) -> void:
	if not _is_host or not _can_send_rpc():
		return
	var sender_id: int = multiplayer.get_remote_sender_id()
	if sender_id > 1:
		_rpc_heartbeat_pong.rpc_id(sender_id, sent_msec)


@rpc("authority", "unreliable")
func _rpc_heartbeat_pong(sent_msec: int) -> void:
	_last_rtt_ms = maxi(0, Time.get_ticks_msec() - sent_msec)
	heartbeat_updated.emit(_last_rtt_ms)


# --- Internal Helpers & Multiplayer Signals ---

func _broadcast_lobby_state() -> void:
	var snap: Dictionary = get_lobby_snapshot()
	if _is_host and _can_send_rpc():
		_rpc_sync_lobby_state.rpc(snap)
	else:
		lobby_state_changed.emit(snap)


func _can_send_rpc() -> bool:
	return is_inside_tree() and multiplayer != null and multiplayer.has_multiplayer_peer()


func _bind_multiplayer_signals() -> void:
	if not is_inside_tree() or multiplayer == null:
		return
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)


func _on_peer_connected(_peer_id: int) -> void:
	if _is_host:
		_broadcast_lobby_state()


func _on_peer_disconnected(peer_id: int) -> void:
	if _is_host:
		server_handle_peer_disconnected(peer_id)


func _on_connected_to_server() -> void:
	_reset_ws_connect_tracking()
	set_connection_state(ConnectionState.ONLINE)
	if _can_send_rpc():
		var tok: String = get_local_session_token()
		_session_store.save_session(tok, _room_code, get_ws_url(), _local_player_name)
		_rpc_register_player.rpc_id(1, _local_player_name, _local_locale, _room_code, tok)
	else:
		connection_succeeded.emit(false)


func _on_connection_failed() -> void:
	if handle_ws_attempt_failed_for_retry():
		return
	_reset_ws_connect_tracking()
	leave_game()
	set_connection_state(ConnectionState.OFFLINE)
	connection_failed.emit("ERR_JOIN_FAILED")


func _on_server_disconnected() -> void:
	leave_game()
	set_connection_state(ConnectionState.OFFLINE)
	connection_lost.emit("ERR_CONNECTION_LOST")


func _count_humans_on_team(team: int) -> int:
	var count: int = 0
	for seat_id: String in SEAT_IDS:
		var seat: Dictionary = _seats.get(seat_id, {})
		if int(seat.get("team", GameTypes.Team.NONE)) == team and int(seat.get("peer_id", 0)) > 0:
			count += 1
	return count


func _find_open_seat_id(team: int) -> String:
	var prefix: String = "alpha_" if team == GameTypes.Team.ALPHA else "bravo_"
	for i: int in range(GameTypes.MAX_TEAM_SIZE):
		var sid: String = "%s%d" % [prefix, i]
		var seat: Dictionary = _seats.get(sid, {})
		if int(seat.get("peer_id", 0)) <= 0 and str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_OPEN and not bool(seat.get("locked", false)):
			return sid
	return ""


func _pick_unused_role_on_team(team: int) -> int:
	var used: Array[int] = []
	for seat_id: String in SEAT_IDS:
		var seat: Dictionary = _seats.get(seat_id, {})
		if int(seat.get("team", GameTypes.Team.NONE)) == team and int(seat.get("peer_id", 0)) > 0:
			used.append(int(seat.get("role", GameTypes.PieceRole.KNIGHT)))
	return _pick_bot_role(used)


func _pick_bot_role(used_roles: Array[int]) -> int:
	var priority: Array[int] = [
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.PAWN,
	]
	for r: int in priority:
		if not (r in used_roles):
			return r
	return GameTypes.PieceRole.KNIGHT


func _sanitize_name(raw_name: String, fallback: String) -> String:
	var trimmed: String = raw_name.strip_edges()
	if trimmed.is_empty():
		return fallback
	if trimmed.length() > 18:
		return trimmed.substr(0, 18)
	return trimmed
