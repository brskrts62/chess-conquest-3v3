class_name DedicatedServer
extends Node
## Standalone headless WebSocket server runner for Chess Conquest 3v3.
## Launch: godot --headless --path . -- --server --port=8765 --room=TEST

signal idle_room_cleaned(room_code: String)

const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const RemoteQuestionProvider = preload("res://scripts/core/remote_question_provider.gd")

const DEFAULT_CLOUD_PORT: int = 8080
const DEFAULT_BIND_ADDRESS: String = NetworkManager.DEFAULT_WS_BIND_ADDRESS
const DEFAULT_IDLE_ROOM_TIMEOUT_SECONDS: float = 300.0
const POST_MATCH_RESET_SECONDS: float = 5.0

var _network_manager: NetworkManager = null
var _online_bridge: OnlineMatchBridge = null
var _locale: String = "en"
var _auto_start_players: int = 0
var _post_match_reset_timer: float = -1.0
var _idle_timeout_seconds: float = DEFAULT_IDLE_ROOM_TIMEOUT_SECONDS
var _idle_seconds: float = 0.0


static func has_server_flag() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--server":
			return true
	for arg: String in OS.get_cmdline_args():
		if arg == "--server":
			return true
	return false


static func parse_cli_args(args: PackedStringArray) -> Dictionary:
	var config: Dictionary = {
		"is_server": false,
		"port": NetworkManager.DEFAULT_WS_PORT,
		"room_code": "",
		"locale": "en",
		"auto_start_players": 0,
	}

	var i: int = 0
	while i < args.size():
		var arg: String = str(args[i]).strip_edges()
		if arg == "--server":
			config["is_server"] = true
		elif arg.begins_with("--port="):
			var p_str: String = arg.substr("--port=".length()).strip_edges()
			if p_str.is_valid_int():
				var p: int = p_str.to_int()
				if p >= 1 and p <= 65535:
					config["port"] = p
		elif arg == "--port" and i + 1 < args.size():
			var p_next: String = str(args[i + 1]).strip_edges()
			if p_next.is_valid_int():
				var p2: int = p_next.to_int()
				if p2 >= 1 and p2 <= 65535:
					config["port"] = p2
			i += 1
		elif arg.begins_with("--room="):
			config["room_code"] = NetworkManager.normalize_room_code(arg.substr("--room=".length()))
		elif arg == "--room" and i + 1 < args.size():
			config["room_code"] = NetworkManager.normalize_room_code(str(args[i + 1]))
			i += 1
		elif arg.begins_with("--locale="):
			var loc: String = arg.substr("--locale=".length()).strip_edges().to_lower()
			if not loc.is_empty():
				config["locale"] = loc
		elif arg == "--locale" and i + 1 < args.size():
			var loc2: String = str(args[i + 1]).strip_edges().to_lower()
			if not loc2.is_empty():
				config["locale"] = loc2
			i += 1
		elif arg.begins_with("--auto-start="):
			var n_str: String = arg.substr("--auto-start=".length()).strip_edges()
			if n_str.is_valid_int():
				config["auto_start_players"] = maxi(0, n_str.to_int())
		elif arg == "--auto-start" and i + 1 < args.size():
			var n_next: String = str(args[i + 1]).strip_edges()
			if n_next.is_valid_int():
				config["auto_start_players"] = maxi(0, n_next.to_int())
			i += 1
		i += 1

	return config


static func resolve_cloud_port(args: PackedStringArray, env_port: String = "") -> int:
	var has_cli_port: bool = false
	for arg: String in args:
		var trimmed: String = str(arg).strip_edges()
		if trimmed == "--port" or trimmed.begins_with("--port="):
			has_cli_port = true
			break
	if has_cli_port:
		var parsed: Dictionary = parse_cli_args(args)
		return int(parsed.get("port", DEFAULT_CLOUD_PORT))
	var clean_env: String = env_port.strip_edges()
	if clean_env.is_valid_int():
		var p: int = clean_env.to_int()
		if p >= 1 and p <= 65535:
			return p
	return DEFAULT_CLOUD_PORT


func attach_network(net_mgr: NetworkManager, bridge: OnlineMatchBridge) -> void:
	_network_manager = net_mgr
	_online_bridge = bridge
	_bind_server_signals()


func start_from_cli() -> Error:
	var combined := PackedStringArray()
	combined.append_array(OS.get_cmdline_args())
	combined.append_array(OS.get_cmdline_user_args())
	var config: Dictionary = parse_cli_args(combined)
	var env_port: String = OS.get_environment("PORT").strip_edges()
	if not env_port.is_empty():
		config["port"] = resolve_cloud_port(combined, env_port)
	if str(config.get("room_code", "")).is_empty():
		var env_room: String = NetworkManager.normalize_room_code(OS.get_environment("ROOM_CODE"))
		if not env_room.is_empty():
			config["room_code"] = env_room
	return start_server(config)


func start_server(config: Dictionary) -> Error:
	if _network_manager == null:
		_network_manager = NetworkManager.new()
		_network_manager.name = "NetworkManager"
		add_child(_network_manager)

	if _online_bridge == null:
		_online_bridge = OnlineMatchBridge.new()
		_online_bridge.name = "OnlineMatchBridge"
		add_child(_online_bridge)
		_online_bridge.bind_network_manager(_network_manager)

	var port: int = int(config.get("port", NetworkManager.DEFAULT_WS_PORT))
	var room_code: String = str(config.get("room_code", ""))
	_locale = str(config.get("locale", "en"))
	_auto_start_players = int(config.get("auto_start_players", 0))
	_post_match_reset_timer = -1.0

	_bind_server_signals()

	var err: Error = _network_manager.host_websocket_game(
		port,
		"DedicatedServer",
		_locale,
		room_code,
		true
	)
	if err != OK:
		printerr("[DedicatedServer] Failed to start WebSocket server (port=%d, bind_address='%s', room_code='%s', err=%d:%s)" % [
			port,
			DEFAULT_BIND_ADDRESS,
			room_code,
			err,
			error_string(err),
		])
		return err

	print("[DedicatedServer] Listening on ws://%s:%d | Room Code: %s | Locale: %s" % [
		DEFAULT_BIND_ADDRESS,
		port,
		_network_manager.get_room_code(),
		_locale,
	])
	if RemoteQuestionProvider.is_configured():
		RemoteQuestionProvider.load_questions_async(self, func(bank_dict: Dictionary, source: String) -> void:
			if _online_bridge != null and not bank_dict.is_empty() and _online_bridge.has_method("set_remote_question_bank_dict"):
				_online_bridge.call("set_remote_question_bank_dict", bank_dict)
			print("[DedicatedServer] Question bank source ready: %s" % source)
		)
	return OK


func set_idle_timeout(seconds: float) -> void:
	_idle_timeout_seconds = maxf(1.0, seconds)


func tick_idle_room_gc(delta: float) -> bool:
	if _network_manager == null:
		return false
	var active_humans: int = _network_manager.get_human_player_count()
	var reserved: int = _network_manager.get_reserved_seat_count()
	if active_humans > 0 or reserved > 0:
		_idle_seconds = 0.0
		return false
	_idle_seconds += maxf(0.0, delta)
	if _idle_seconds < _idle_timeout_seconds:
		return false
	_reset_empty_room_immediately()
	return true


func _reset_empty_room_immediately() -> void:
	if _network_manager == null:
		return
	_idle_seconds = 0.0
	_post_match_reset_timer = -1.0
	if _online_bridge != null and _online_bridge.is_match_active():
		_online_bridge.stop_match()
	_network_manager.reset_room_to_clean_default()
	idle_room_cleaned.emit(_network_manager.get_room_code())


func _process(delta: float) -> void:
	if _network_manager != null:
		_network_manager.tick_reconnect_reservations(delta)
	if _online_bridge != null and _online_bridge.is_match_active():
		_online_bridge.process_host_tick(delta)
	tick_idle_room_gc(delta)


func _bind_server_signals() -> void:
	if _network_manager != null:
		if not _network_manager.lobby_state_changed.is_connected(_on_lobby_state_changed):
			_network_manager.lobby_state_changed.connect(_on_lobby_state_changed)
		if not _network_manager.match_start_requested_by_client.is_connected(_on_match_start_requested_by_client):
			_network_manager.match_start_requested_by_client.connect(_on_match_start_requested_by_client)
		if not _network_manager.human_peer_left.is_connected(_on_human_peer_left):
			_network_manager.human_peer_left.connect(_on_human_peer_left)
	if _online_bridge != null:
		if not _online_bridge.online_match_ended.is_connected(_on_online_match_ended):
			_online_bridge.online_match_ended.connect(_on_online_match_ended)


func _on_lobby_state_changed(_snapshot: Dictionary) -> void:
	if _auto_start_players <= 0 or _network_manager == null or _online_bridge == null:
		return
	if _online_bridge.is_match_active():
		return
	if _network_manager.get_human_player_count() >= _auto_start_players:
		_start_match()


func _on_match_start_requested_by_client(peer_id: int) -> void:
	print("[DedicatedServer] Match start requested by room owner peer %d." % peer_id)
	_start_match()


func _start_match() -> void:
	if _network_manager == null or _online_bridge == null:
		return
	if _online_bridge.is_match_active():
		return
	if not bool(_network_manager.can_start_match_with_current_roster().get("ok", false)):
		return
	var roster: Dictionary = _network_manager.build_final_match_roster()
	var err: Error = _online_bridge.host_start_match(roster, _locale, QuestionBank.DEFAULT_QUESTIONS_PATH)
	if err == OK:
		print("[DedicatedServer] Match started with %d human player(s)." % _network_manager.get_human_player_count())
	else:
		printerr("[DedicatedServer] Failed to start match (err=%d)" % err)


func _on_human_peer_left(_peer_id: int, remaining_humans: int) -> void:
	if _network_manager != null and remaining_humans <= 0:
		_reset_empty_room_immediately()


func _on_online_match_ended(winner_team: int, reason: String, final_turn: int) -> void:
	_post_match_reset_timer = -1.0
	print("[DedicatedServer] Match ended (winner=%d, reason=%s, turn=%d). Awaiting room owner Rematch / Return to Lobby." % [
		winner_team,
		reason,
		final_turn,
	])
	if _network_manager != null and _network_manager.get_human_player_count() <= 0:
		_reset_empty_room_immediately()
