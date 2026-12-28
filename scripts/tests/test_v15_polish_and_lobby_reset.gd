extends SceneTree

const LocalizationEmbedded = preload("res://scripts/core/localization_embedded.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const DedicatedServer = preload("res://scripts/network/dedicated_server.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const SfxManagerScript = preload("res://scripts/audio/sfx_manager.gd")

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("FAIL: " + msg)


func _run() -> void:
	_test_embedded_error_keys_and_join_label()
	_test_lobby_err_room_full_redirect()
	_test_dedicated_server_public_room_auto_reset()
	await _test_3d_calibration_and_cinematic_fx()
	_test_sfx_manager_v15_streams_and_web_gate()

	if _failures.is_empty():
		print("PASS: test_v15_polish_and_lobby_reset (all assertions)")
		quit(0)
	else:
		print("FAIL: test_v15_polish_and_lobby_reset (%d failures)" % _failures.size())
		quit(1)


func _test_embedded_error_keys_and_join_label() -> void:
	var required_err_keys: Array[String] = [
		"ERR_ROOM_FULL",
		"ERR_MATCH_IN_PROGRESS",
		"ERR_INVALID_ROOM",
		"ERR_SEAT_LOCKED",
		"ERR_PRESET_INCOMPLETE",
		"ERR_MIN_ONE_PER_TEAM",
		"ERR_HOST_FAILED",
		"ERR_JOIN_FAILED",
		"ERR_CONNECTION_LOST",
		"ERR_INVALID_PORT",
		"ERR_TEAM_FULL",
		"ERR_INVALID_WS_URL",
		"ERR_INVALID_ROOM_CODE",
		"ERR_ROOM_CODE_MISMATCH",
		"ERR_INSECURE_WS_ON_HTTPS",
		"LOBBY_BTN_OPEN_PRIVATE_ROOM",
		"LOBBY_STATUS_PRIVATE_ROOM_READY",
	]
	for loc: String in ["tr", "en", "ru"]:
		var table: Dictionary = LocalizationEmbedded.TRANSLATIONS.get(loc, {})
		for k: String in required_err_keys:
			var val: String = str(table.get(k, "")).strip_edges()
			_assert(not val.is_empty() and val != k, "Missing embedded '%s' for locale '%s'" % [k, loc])
	var tr_join: String = str((LocalizationEmbedded.TRANSLATIONS.get("tr", {}) as Dictionary).get("LOBBY_BTN_JOIN", ""))
	_assert(tr_join == "Odaya Katıl", "Expected TR LOBBY_BTN_JOIN == 'Odaya Katıl', got '%s'" % tr_join)


func _test_lobby_err_room_full_redirect() -> void:
	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)
	lobby._set_status("ERR_ROOM_FULL", [])
	_assert(lobby.is_private_room_redirect_visible(), "Expected private-room redirect button visible on ERR_ROOM_FULL")
	lobby._on_open_private_room_fallback_pressed()
	_assert(not lobby.is_private_room_redirect_visible(), "Expected private-room redirect button hidden after clicking")
	_assert(NetworkManager.is_private_room_code(lobby._room_code_input.text), "Expected private room code generated after fallback click")
	lobby._set_status("ERR_MATCH_IN_PROGRESS", [])
	_assert(lobby.is_private_room_redirect_visible(), "Expected private-room redirect button visible on ERR_MATCH_IN_PROGRESS")
	root.remove_child(lobby)
	lobby.free()


func _test_dedicated_server_public_room_auto_reset() -> void:
	var net := NetworkManager.new()
	net.configure_server_room_for_test("PLAY", NetworkManager.TransportMode.WEBSOCKET, true)
	var bridge := OnlineMatchBridge.new()
	bridge.bind_network_manager(net)
	var server := DedicatedServer.new()
	server.attach_network(net, bridge)

	# Simulate 1v1 locked seats + bot + active match with 1 human
	net.server_register_player(101, "SoloHuman", "tr", "PLAY", "tok_solo")
	net.server_apply_format_preset(101, GameTypes.LobbyFormatPreset.FORMAT_1V1)
	net.server_fill_open_seats_with_bots(101)
	bridge.host_start_match(net.build_final_match_roster(), "tr")
	net.set_in_match(true)

	# Last human disconnects -> PLAY room must immediately reset to clean 3v3 open state
	net.server_handle_peer_disconnected(101)
	var snap: Dictionary = net.get_lobby_snapshot()
	_assert(not net.is_in_match(), "Expected PLAY room not in match after last human left")
	_assert(not bridge.is_match_active(), "Expected OnlineMatchBridge stopped after last human left")
	_assert(int(snap.get("format_preset", -1)) == GameTypes.LobbyFormatPreset.FORMAT_CUSTOM, "Expected PLAY room format reset to dynamic FORMAT_CUSTOM")
	var seats: Dictionary = snap.get("seats", {})
	for sid: String in NetworkManager.SEAT_IDS:
		var seat: Dictionary = seats.get(sid, {})
		_assert(
			int(seat.get("peer_id", 0)) == 0
			and str(seat.get("seat_mode", "")) == GameTypes.SEAT_MODE_OPEN
			and not bool(seat.get("is_bot", false)),
			"Expected seat '%s' reset to open without bots or locks" % sid
		)

	server.free()
	bridge.free()
	net.free()


func _test_3d_calibration_and_cinematic_fx() -> void:
	var bv3d := BoardView3D.new()
	bv3d.size = Vector2(800, 960)
	root.add_child(bv3d)
	bv3d._on_resized()
	await process_frame

	_assert(bv3d._env_node != null and bv3d._env_node.environment != null, "Expected WorldEnvironment initialized")
	_assert(bv3d._env_node.environment.tonemap_exposure <= 0.95, "Expected calibrated WebGL exposure <= 0.95")

	var light_tiles: MeshInstance3D = bv3d._arena_scene_node.find_child("Board_Tiles_Light", true, false) as MeshInstance3D
	_assert(light_tiles != null, "Expected Board_Tiles_Light mesh")
	if light_tiles != null:
		var lmat := light_tiles.get_active_material(0) as BaseMaterial3D
		_assert(lmat != null and (lmat.albedo_texture != null or lmat.albedo_color.get_luminance() > 0.5), "Expected valid PBR/light material on Board_Tiles_Light")

	var board := BoardState.new()
	board.setup_default_board()
	bv3d.set_board_state(board, "alpha_0")
	bv3d.set_player_streaks({"alpha_0": 3})
	await process_frame

	# Knight jump animation
	var knight: BoardState.PieceState = board.get_piece("alpha_0")
	if knight != null:
		knight.role = GameTypes.PieceRole.KNIGHT
		knight.coord = Vector2i(knight.coord.x + 1, knight.coord.y + 2)
		bv3d.set_board_state(board, "alpha_0")
		await process_frame
		_assert(bv3d.has_active_move_animations(), "Expected active Knight parabolic jump tween")

	# Shield break, King hit, Promotion, Act 3 golden atmosphere
	bv3d.trigger_shield_break_effect(Vector2i(3, 4))
	_assert(bv3d.is_shield_break_active(), "Expected active shield break effect")
	bv3d.trigger_king_hit_effect(GameTypes.BRAVO_KING_START)
	bv3d.trigger_promotion_glow(Vector2i(2, 1))
	bv3d.set_match_act(3)
	_assert(bv3d.is_golden_final_atmosphere_active(), "Expected Act 3 golden atmosphere active")

	await process_frame
	bv3d.queue_free()
	await process_frame


func _test_sfx_manager_v15_streams_and_web_gate() -> void:
	var sfx: Node = SfxManagerScript.new()
	root.add_child(sfx)
	for s_name: String in [
		"tile_select", "piece_place", "shield_break", "shield_gain",
		"tile_capture", "king_damage", "auction_start", "auction_win",
		"answer_correct", "answer_wrong", "victory", "defeat",
	]:
		var stream: AudioStreamWAV = sfx.call("get_stream", s_name)
		_assert(stream != null and stream.data.size() > 0, "Expected non-empty PCM stream for '%s'" % s_name)

	sfx.call("configure_web_env_for_test", true, false)
	_assert(not bool(sfx.call("can_play_audio")), "Web audio must wait for user gesture before unlocking")
	sfx.call("unlock_web_audio")
	sfx.call("set_muted", false, false)
	_assert(bool(sfx.call("can_play_audio")), "Web audio unlocked after gesture when unmuted")
	sfx.call("set_muted", true, false)
	_assert(not bool(sfx.call("can_play_audio")), "Muted state blocks audio playback")

	root.remove_child(sfx)
	sfx.free()
