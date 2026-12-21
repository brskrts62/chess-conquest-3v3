class_name OnlineLobbyView
extends Control
## Pure GDScript Online 3v3 Lobby screen for Chess Conquest 3v3 (1080x1920 portrait).
## Provides Host / Join (default 127.0.0.1:7777), Alpha vs Bravo 3-seat roster,
## team switching, 5-piece role selection, and Host-only Start Match button.

signal back_requested
signal start_online_match_requested
signal rules_requested

enum LobbyEntryMode {
	PUBLIC = 0,
	PRIVATE = 1,
}

const GameTypes = preload("res://scripts/core/game_types.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const LOBBY_SETTINGS_PATH: String = "user://settings.cfg"
const LOBBY_SETTINGS_SECTION: String = "online_lobby"
const DEFAULT_WEB_INVITE_BASE_URL: String = "https://brskrts62.github.io/chess-conquest-3v3/"
const INVITE_COPIED_FEEDBACK_SECONDS: float = 2.0

const ROLE_DEFS: Array[Dictionary] = [
	{"role": GameTypes.PieceRole.KNIGHT, "code": "N", "name_key": "PIECE_KNIGHT_NAME"},
	{"role": GameTypes.PieceRole.ROOK, "code": "R", "name_key": "PIECE_ROOK_NAME"},
	{"role": GameTypes.PieceRole.BISHOP, "code": "B", "name_key": "PIECE_BISHOP_NAME"},
	{"role": GameTypes.PieceRole.QUEEN, "code": "Q", "name_key": "PIECE_QUEEN_NAME"},
	{"role": GameTypes.PieceRole.PAWN, "code": "P", "name_key": "PIECE_PAWN_NAME"},
]

var _network_manager: NetworkManager = null
var _is_connected_view: bool = false
var _is_connecting: bool = false
var _selected_transport_mode: int = NetworkManager.TransportMode.ENET
var _room_entry_mode: int = LobbyEntryMode.PUBLIC
var _web_mode_override: int = -1
var _status_key: String = "LOBBY_STATUS_IDLE"
var _status_args: Array = []

var _root_margin: MarginContainer
var _studio_center: CenterContainer
var _studio_shell: VBoxContainer
var _back_button: Button
var _title_label: Label
var _theme_button: Button
var _lang_button: Button
var _howto_button: Button
var _status_label: Label
var _open_private_room_button: Button

# Connection Section
var _connect_card: PanelContainer
var _public_lobby_mode_button: Button
var _private_room_mode_button: Button
var _room_mode_hint_label: Label
var _transport_label: Label
var _enet_mode_button: Button
var _ws_mode_button: Button
var _name_label: Label
var _name_input: LineEdit
var _name_edit_button: Button
var _enet_net_row: HBoxContainer
var _ip_label: Label
var _ip_input: LineEdit
var _port_label: Label
var _port_input: LineEdit
var _ws_fields_vbox: VBoxContainer
var _ws_url_label: Label
var _ws_url_input: LineEdit
var _ws_url_edit_button: Button
var _room_code_label: Label
var _room_code_input: LineEdit
var _room_code_edit_button: Button
var _host_button: Button
var _join_button: Button

# Room Section
var _room_vbox: VBoxContainer
var _room_code_bar: VBoxContainer
var _room_code_display_label: Label
var _copy_room_code_button: Button
var _copy_invite_link_button: Button
var _copy_invite_message_button: Button
var _invite_copied_feedback_remaining: float = 0.0
var _invite_msg_copied_feedback_remaining: float = 0.0
var _seat_invite_copied_remaining: Dictionary = {}
var _room_info_label: Label
var _leave_button: Button
var _alpha_header_label: Label
var _bravo_header_label: Label
var _team_cards: Array[PanelContainer] = []
var _seat_row_panels: Dictionary = {}
var _seat_labels: Dictionary = {}
var _seat_buttons: Dictionary = {}
var _seat_action_buttons: Dictionary = {}
var _format_label: Label
var _custom_format_hint_label: Label
var _format_hint_label: Label
var _format_buttons: Dictionary = {}
var _fill_bots_button: Button
var _start_validation_label: Label
var _switch_team_button: Button
var _role_pick_label: Label
var _role_buttons: Dictionary = {}
var _current_match_settings: Dictionary = GameTypes.get_default_match_settings()
var _settings_panel: PanelContainer
var _settings_title_label: Label
var _settings_readonly_label: Label
var _bot_diff_label: Label
var _match_len_label: Label
var _timer_preset_label: Label
var _bot_diff_buttons: Dictionary = {}
var _match_len_buttons: Dictionary = {}
var _timer_preset_buttons: Dictionary = {}
var _start_match_button: Button
var _waiting_host_label: Label


func _ready() -> void:
	_apply_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_ui()
	_apply_platform_constraints()
	_restore_saved_lobby_inputs()
	if not resized.is_connected(_apply_responsive_layout):
		resized.connect(_apply_responsive_layout)
	_apply_responsive_layout()

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_signal("theme_changed"):
		if not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_changed"))

	refresh_texts()
	_update_view_mode()


func _process(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	if _invite_copied_feedback_remaining > 0.0:
		_invite_copied_feedback_remaining = maxf(0.0, _invite_copied_feedback_remaining - dt)
		if _invite_copied_feedback_remaining <= 0.0:
			_invite_copied_feedback_remaining = 0.0
			if _copy_invite_link_button != null:
				_copy_invite_link_button.text = tr("LOBBY_BTN_COPY_INVITE")
	if _invite_msg_copied_feedback_remaining > 0.0:
		_invite_msg_copied_feedback_remaining = maxf(0.0, _invite_msg_copied_feedback_remaining - dt)
		if _invite_msg_copied_feedback_remaining <= 0.0:
			_invite_msg_copied_feedback_remaining = 0.0
			if _copy_invite_message_button != null:
				_copy_invite_message_button.text = tr("LOBBY_BTN_COPY_INVITE_MSG")
	if not _seat_invite_copied_remaining.is_empty():
		var expired_seats: Array[String] = []
		for sid: Variant in _seat_invite_copied_remaining.keys():
			var rem: float = maxf(0.0, float(_seat_invite_copied_remaining[sid]) - dt)
			if rem <= 0.0:
				expired_seats.append(str(sid))
			else:
				_seat_invite_copied_remaining[sid] = rem
		for sid: String in expired_seats:
			_seat_invite_copied_remaining.erase(sid)
			var actions: Dictionary = _seat_action_buttons.get(sid, {})
			var inv_btn: Button = actions.get("invite", null)
			if inv_btn != null:
				inv_btn.text = tr("LOBBY_SEAT_BTN_INVITE")


func bind_network_manager(net_mgr: NetworkManager) -> void:
	_network_manager = net_mgr
	if _network_manager == null:
		return
	if not _network_manager.lobby_state_changed.is_connected(_on_lobby_state_changed):
		_network_manager.lobby_state_changed.connect(_on_lobby_state_changed)
	if not _network_manager.connection_succeeded.is_connected(_on_connection_succeeded):
		_network_manager.connection_succeeded.connect(_on_connection_succeeded)
	if not _network_manager.connection_failed.is_connected(_on_connection_failed):
		_network_manager.connection_failed.connect(_on_connection_failed)
	if not _network_manager.connection_lost.is_connected(_on_connection_lost):
		_network_manager.connection_lost.connect(_on_connection_lost)
	if not _network_manager.connection_state_changed.is_connected(_on_connection_state_changed):
		_network_manager.connection_state_changed.connect(_on_connection_state_changed)
	if not _network_manager.cold_start_waiting.is_connected(_on_cold_start_waiting):
		_network_manager.cold_start_waiting.connect(_on_cold_start_waiting)


func _on_connection_state_changed(new_state: int, state_key: String) -> void:
	if not _is_connected_view and (new_state == NetworkManager.ConnectionState.CONNECTING or new_state == NetworkManager.ConnectionState.RECONNECTING):
		if _status_key == "LOBBY_STATUS_COLD_START" or _status_key == "LOBBY_STATUS_COLD_START_RETRY":
			return
		_set_status(state_key, [])


func _on_cold_start_waiting(elapsed_sec: int, attempt: int) -> void:
	if _is_connected_view:
		return
	if attempt > 1:
		_set_status("LOBBY_STATUS_COLD_START_RETRY", [elapsed_sec, attempt])
	else:
		_set_status("LOBBY_STATUS_COLD_START", [elapsed_sec])


func reset_to_idle(entry_mode: int = LobbyEntryMode.PUBLIC) -> void:
	_is_connected_view = false
	_is_connecting = false
	_room_entry_mode = LobbyEntryMode.PRIVATE if entry_mode == LobbyEntryMode.PRIVATE else LobbyEntryMode.PUBLIC
	_invite_copied_feedback_remaining = 0.0
	_invite_msg_copied_feedback_remaining = 0.0
	_seat_invite_copied_remaining.clear()
	if _join_button != null:
		_join_button.disabled = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	_status_key = "LOBBY_STATUS_IDLE_WEB" if _is_web_mode() else "LOBBY_STATUS_IDLE"
	_status_args = []
	_apply_platform_constraints()
	_restore_saved_lobby_inputs()
	if _room_code_input != null:
		if _room_entry_mode == LobbyEntryMode.PRIVATE:
			_room_code_input.text = NetworkManager.generate_private_room_code()
		else:
			_room_code_input.text = NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	_update_view_mode()
	refresh_texts()


func show_connected_room() -> void:
	_is_connected_view = true
	_is_connecting = false
	if _join_button != null:
		_join_button.disabled = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	_update_view_mode()
	refresh_texts()


static func is_web_platform() -> bool:
	return OS.has_feature("web")


static func resolve_transport_mode(requested_mode: int, is_web: bool) -> int:
	if is_web:
		return NetworkManager.TransportMode.WEBSOCKET
	return requested_mode


static func can_host_on_platform(is_web: bool) -> bool:
	return not is_web


static func resolve_default_ws_url(
	query_string: String = "",
	saved_url: String = "",
	page_protocol: String = ""
) -> String:
	var query_server: String = NetworkManager.extract_server_url_from_query(query_string)
	if not query_server.is_empty() and not NetworkManager.is_insecure_ws_on_https(query_server, page_protocol):
		return query_server
	if not saved_url.strip_edges().is_empty():
		var clean: String = NetworkManager.sanitize_saved_ws_url(saved_url, page_protocol)
		if not clean.is_empty() and NetworkManager.is_valid_ws_url(clean):
			return clean
	return NetworkManager.DEFAULT_PRODUCTION_WSS_URL


static func build_invite_url(base_url: String, room_code: String, ws_url: String = "") -> String:
	var clean_base: String = base_url.strip_edges()
	var q_idx: int = clean_base.find("?")
	if q_idx != -1:
		clean_base = clean_base.substr(0, q_idx)
	var h_idx: int = clean_base.find("#")
	if h_idx != -1:
		clean_base = clean_base.substr(0, h_idx)

	var code: String = NetworkManager.normalize_room_code(room_code)
	if code.is_empty():
		return clean_base

	var query: String = "room=%s" % code.uri_encode()
	var trimmed_ws: String = ws_url.strip_edges()
	if not trimmed_ws.is_empty() and NetworkManager.is_valid_ws_url(trimmed_ws):
		var norm_ws: String = NetworkManager.normalize_ws_url(trimmed_ws)
		if norm_ws != NetworkManager.DEFAULT_PRODUCTION_WSS_URL:
			var is_https_base: bool = clean_base.to_lower().begins_with("https://")
			if not (is_https_base and norm_ws.begins_with("ws://")):
				query += "&ws=%s" % norm_ws.uri_encode()

	return ("?%s" % query) if clean_base.is_empty() else ("%s?%s" % [clean_base, query])


func apply_invite_query(query_string: String, page_protocol: String = "") -> Dictionary:
	var parsed: Dictionary = NetworkManager.parse_invite_query(query_string, page_protocol)
	if bool(parsed.get("has_invite", false)):
		_selected_transport_mode = NetworkManager.TransportMode.WEBSOCKET
		var invited_code: String = str(parsed.get("room_code", ""))
		_room_entry_mode = LobbyEntryMode.PRIVATE if NetworkManager.is_private_room_code(invited_code) else LobbyEntryMode.PUBLIC
		if _room_code_input != null:
			_room_code_input.text = invited_code
		if _ws_url_input != null:
			var ws_val: String = str(parsed.get("ws_url", ""))
			_ws_url_input.text = ws_val if not ws_val.is_empty() else NetworkManager.DEFAULT_PRODUCTION_WSS_URL
		if bool(parsed.get("ws_rejected_insecure", false)):
			_set_status("ERR_INSECURE_WS_ON_HTTPS", [])
		else:
			_set_status("LOBBY_STATUS_INVITE_PREFILLED", [invited_code])
		_update_view_mode()
		refresh_texts()
	return parsed


static func sanitize_saved_room_code(raw_code: String, target_ws_url: String) -> String:
	var code: String = NetworkManager.normalize_room_code(raw_code)
	if code.is_empty():
		return NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	if NetworkManager.normalize_ws_url(target_ws_url) == NetworkManager.DEFAULT_PRODUCTION_WSS_URL and code == "TEST":
		return NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	return code


static func get_default_ws_url_for_context(
	is_web: bool,
	page_protocol: String = "",
	page_host: String = ""
) -> String:
	if not is_web:
		return NetworkManager.DEFAULT_WS_URL
	var clean_host: String = page_host.strip_edges()
	var is_https: bool = page_protocol.strip_edges().to_lower().begins_with("https")
	if is_https:
		if not clean_host.is_empty():
			return "wss://%s" % clean_host
		return "wss://127.0.0.1:%d" % NetworkManager.DEFAULT_WS_PORT
	if not clean_host.is_empty():
		var colon_idx: int = clean_host.find(":")
		var host_only: String = clean_host if colon_idx == -1 else clean_host.substr(0, colon_idx)
		return "ws://%s:%d" % [host_only, NetworkManager.DEFAULT_WS_PORT]
	return NetworkManager.DEFAULT_WS_URL


func set_web_mode_for_test(enabled: bool, page_protocol: String = "", page_host: String = "") -> void:
	_web_mode_override = 1 if enabled else 0
	_apply_platform_constraints(page_protocol, page_host)
	refresh_texts()


func _is_web_mode() -> bool:
	if _web_mode_override != -1:
		return _web_mode_override == 1
	return is_web_platform()


func _detect_browser_ws_url(override_protocol: String = "", override_host: String = "") -> String:
	if not override_protocol.is_empty() or not override_host.is_empty():
		return get_default_ws_url_for_context(true, override_protocol, override_host)
	if is_web_platform():
		var raw_search: Variant = JavaScriptBridge.eval("window.location.search", true)
		var search_str: String = "" if raw_search == null else str(raw_search)
		if search_str == "null":
			search_str = ""
		return resolve_default_ws_url(search_str)
	return NetworkManager.DEFAULT_PRODUCTION_WSS_URL


func _apply_platform_constraints(override_protocol: String = "", override_host: String = "") -> void:
	if _is_web_mode():
		_selected_transport_mode = NetworkManager.TransportMode.WEBSOCKET
		if _ws_url_input != null:
			_ws_url_input.text = _detect_browser_ws_url(override_protocol, override_host)
		if _room_code_input != null and _room_code_input.text.strip_edges().is_empty():
			_room_code_input.text = NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
		if _status_key == "LOBBY_STATUS_IDLE":
			_status_key = "LOBBY_STATUS_IDLE_WEB"
	else:
		if _ws_url_input != null and _ws_url_input.text.strip_edges().is_empty():
			_ws_url_input.text = NetworkManager.DEFAULT_PRODUCTION_WSS_URL
		if _status_key == "LOBBY_STATUS_IDLE_WEB":
			_status_key = "LOBBY_STATUS_IDLE"
	_update_view_mode()


func _update_dynamic_title() -> void:
	if _title_label == null:
		return
	var is_private: bool = (_room_entry_mode == LobbyEntryMode.PRIVATE)
	if _is_connected_view and _network_manager != null:
		var active_code: String = NetworkManager.normalize_room_code(_network_manager.get_room_code())
		if not active_code.is_empty():
			is_private = NetworkManager.is_private_room_code(active_code)
	_title_label.text = tr("LOBBY_TITLE_PRIVATE" if is_private else "LOBBY_TITLE_PUBLIC")


func refresh_texts() -> void:
	if _title_label == null:
		return

	_back_button.text = tr("UI_BTN_BACK")
	_update_dynamic_title()
	if _theme_button != null:
		var theme_name: String = ""
		var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
		if theme_mgr != null and theme_mgr.has_method("get_theme_display_name"):
			theme_name = str(theme_mgr.call("get_theme_display_name"))
		_theme_button.text = tr("HUD_BTN_THEME_SHORT")
		_theme_button.tooltip_text = tr("HUD_BTN_THEME_FMT") % theme_name if not theme_name.is_empty() else tr("HUD_BTN_THEME_SHORT")
	if _lang_button != null:
		_lang_button.text = tr("UI_BTN_LANG")
	if _howto_button != null:
		_howto_button.text = tr("MENU_BTN_HOW_TO_PLAY")
	if _public_lobby_mode_button != null:
		_public_lobby_mode_button.text = tr("LOBBY_MODE_PUBLIC")
	if _private_room_mode_button != null:
		_private_room_mode_button.text = tr("LOBBY_MODE_PRIVATE")
	if _room_mode_hint_label != null:
		_room_mode_hint_label.text = tr("LOBBY_ROOM_MODE_HINT_PRIVATE" if _room_entry_mode == LobbyEntryMode.PRIVATE else "LOBBY_ROOM_MODE_HINT_PUBLIC")
	_transport_label.text = tr("LOBBY_TRANSPORT_MODE_LABEL")
	_enet_mode_button.text = tr("LOBBY_MODE_ENET")
	_ws_mode_button.text = tr("LOBBY_MODE_WEBSOCKET")
	_name_label.text = tr("LOBBY_PLAYER_NAME")
	_name_input.placeholder_text = tr("LOBBY_PLAYER_DEFAULT")
	_name_edit_button.text = tr("LOBBY_BTN_EDIT")
	_ip_label.text = tr("LOBBY_IP_LABEL")
	_port_label.text = tr("LOBBY_PORT_LABEL")
	_ws_url_label.text = tr("LOBBY_WS_URL_LABEL")
	_ws_url_input.placeholder_text = tr("LOBBY_WS_URL_PLACEHOLDER")
	_ws_url_edit_button.text = tr("LOBBY_BTN_EDIT")
	_room_code_label.text = tr("LOBBY_ROOM_CODE_LABEL")
	_room_code_input.placeholder_text = tr("LOBBY_ROOM_CODE_PLACEHOLDER")
	_room_code_edit_button.text = tr("LOBBY_BTN_EDIT")
	_copy_room_code_button.text = tr("LOBBY_BTN_COPY_CODE")
	if _copy_invite_link_button != null:
		_copy_invite_link_button.text = tr("LOBBY_BTN_COPIED" if _invite_copied_feedback_remaining > 0.0 else "LOBBY_BTN_COPY_INVITE")
	if _copy_invite_message_button != null:
		_copy_invite_message_button.text = tr("LOBBY_BTN_COPIED" if _invite_msg_copied_feedback_remaining > 0.0 else "LOBBY_BTN_COPY_INVITE_MSG")
	_host_button.text = tr("LOBBY_BTN_HOST")
	_join_button.text = tr("LOBBY_BTN_JOIN")

	_leave_button.text = tr("LOBBY_BTN_LEAVE")
	_alpha_header_label.text = tr("TEAM_ALPHA")
	_bravo_header_label.text = tr("TEAM_BRAVO")
	_switch_team_button.text = tr("LOBBY_BTN_SWITCH_TEAM")
	_role_pick_label.text = tr("LOBBY_ROLE_PICK_LABEL")
	_start_match_button.text = tr("LOBBY_BTN_START_IDLE")
	_waiting_host_label.text = tr("LOBBY_WAITING_FOR_HOST")
	if _format_label != null:
		_format_label.text = tr("LOBBY_FORMAT_LABEL")
	if _custom_format_hint_label != null:
		_custom_format_hint_label.text = tr("LOBBY_FORMAT_CUSTOM_HINT")
	if _format_hint_label != null:
		_format_hint_label.text = tr("LOBBY_FORMAT_HINT")
	var fmt_keys: Dictionary = {
		GameTypes.LobbyFormatPreset.FORMAT_3V3: "LOBBY_FORMAT_3V3",
		GameTypes.LobbyFormatPreset.FORMAT_2V2: "LOBBY_FORMAT_2V2",
		GameTypes.LobbyFormatPreset.FORMAT_1V1: "LOBBY_FORMAT_1V1",
		GameTypes.LobbyFormatPreset.FORMAT_CUSTOM: "LOBBY_FORMAT_CUSTOM",
	}
	for k: Variant in _format_buttons.keys():
		(_format_buttons[k] as Button).text = tr(str(fmt_keys[int(k)]))
	if _fill_bots_button != null:
		_fill_bots_button.text = tr("LOBBY_BTN_FILL_BOTS")
	if _start_validation_label != null:
		_start_validation_label.text = tr("LOBBY_ERR_MIN_ONE_PER_TEAM")
	if _open_private_room_button != null:
		_open_private_room_button.text = tr("LOBBY_BTN_OPEN_PRIVATE_ROOM")

	for def: Dictionary in ROLE_DEFS:
		var role_id: int = int(def["role"])
		var btn: Button = _role_buttons.get(role_id, null)
		if btn != null:
			btn.text = "%s\n%s" % [str(def["code"]), tr(str(def["name_key"]))]

	_refresh_settings_texts()
	_refresh_status_label()
	if _network_manager != null:
		_render_lobby_snapshot(_network_manager.get_lobby_snapshot())


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09, 1.0)
	add_child(bg)
	_apply_full_rect(bg)

	var outer_scroll := ScrollContainer.new()
	outer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(outer_scroll)
	_apply_full_rect(outer_scroll)

	_root_margin = MarginContainer.new()
	_root_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_theme_constant_override("margin_left", 24)
	_root_margin.add_theme_constant_override("margin_right", 24)
	_root_margin.add_theme_constant_override("margin_top", 20)
	_root_margin.add_theme_constant_override("margin_bottom", 20)
	outer_scroll.add_child(_root_margin)

	_studio_center = CenterContainer.new()
	_studio_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_child(_studio_center)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 14)
	_studio_shell = root_vbox
	_studio_center.add_child(root_vbox)

	# Header Row
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 14)
	root_vbox.add_child(header_row)

	_back_button = Button.new()
	_back_button.custom_minimum_size = Vector2(110, 56)
	_back_button.add_theme_font_size_override("font_size", 26)
	_back_button.pressed.connect(_on_back_pressed)
	header_row.add_child(_back_button)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 38)
	_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header_row.add_child(_title_label)

	_theme_button = Button.new()
	_theme_button.custom_minimum_size = Vector2(96, 56)
	_theme_button.add_theme_font_size_override("font_size", 18)
	_theme_button.pressed.connect(_on_theme_cycle_pressed)
	header_row.add_child(_theme_button)

	_lang_button = Button.new()
	_lang_button.custom_minimum_size = Vector2(96, 56)
	_lang_button.add_theme_font_size_override("font_size", 20)
	_lang_button.pressed.connect(_on_lang_cycle_pressed)
	header_row.add_child(_lang_button)

	_howto_button = Button.new()
	_howto_button.custom_minimum_size = Vector2(150, 56)
	_howto_button.add_theme_font_size_override("font_size", 20)
	_howto_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_howto_button.pressed.connect(func() -> void: rules_requested.emit())
	header_row.add_child(_howto_button)

	# Status Banner + Private Room Fallback Button
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 12)
	root_vbox.add_child(status_row)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 24)
	_status_label.add_theme_color_override("font_color", Color(0.78, 0.88, 1.0, 1.0))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_row.add_child(_status_label)

	_open_private_room_button = Button.new()
	_open_private_room_button.custom_minimum_size = Vector2(260, 52)
	_open_private_room_button.add_theme_font_size_override("font_size", 19)
	_open_private_room_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_open_private_room_button, Color(0.28, 0.24, 0.58, 1.0), Color(1.0, 0.84, 0.25, 1.0), 12)
	_open_private_room_button.pressed.connect(_on_open_private_room_fallback_pressed)
	_open_private_room_button.visible = false
	status_row.add_child(_open_private_room_button)

	# Connection Card (Visible when disconnected)
	_connect_card = PanelContainer.new()
	_connect_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var c_style := StyleBoxFlat.new()
	c_style.bg_color = Color(0.10, 0.11, 0.15, 0.98)
	c_style.border_color = Color(0.76, 0.62, 0.30, 0.85)
	c_style.set_border_width_all(2)
	c_style.set_corner_radius_all(18)
	c_style.set_content_margin_all(24)
	_connect_card.add_theme_stylebox_override("panel", c_style)
	root_vbox.add_child(_connect_card)

	var c_vbox := VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 14)
	_connect_card.add_child(c_vbox)

	var entry_row := HBoxContainer.new()
	entry_row.add_theme_constant_override("separation", 10)
	c_vbox.add_child(entry_row)

	_public_lobby_mode_button = Button.new()
	_public_lobby_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_public_lobby_mode_button.custom_minimum_size = Vector2(0, 56)
	_public_lobby_mode_button.add_theme_font_size_override("font_size", 20)
	_public_lobby_mode_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_public_lobby_mode_button.pressed.connect(func() -> void: _set_room_entry_mode(LobbyEntryMode.PUBLIC))
	entry_row.add_child(_public_lobby_mode_button)

	_private_room_mode_button = Button.new()
	_private_room_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_private_room_mode_button.custom_minimum_size = Vector2(0, 56)
	_private_room_mode_button.add_theme_font_size_override("font_size", 20)
	_private_room_mode_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_private_room_mode_button.pressed.connect(func() -> void: _set_room_entry_mode(LobbyEntryMode.PRIVATE))
	entry_row.add_child(_private_room_mode_button)

	_room_mode_hint_label = Label.new()
	_room_mode_hint_label.add_theme_font_size_override("font_size", 18)
	_room_mode_hint_label.add_theme_color_override("font_color", Color(0.70, 0.78, 0.90, 1.0))
	_room_mode_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_vbox.add_child(_room_mode_hint_label)

	_transport_label = Label.new()
	_transport_label.add_theme_font_size_override("font_size", 24)
	c_vbox.add_child(_transport_label)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 12)
	c_vbox.add_child(mode_row)

	_enet_mode_button = Button.new()
	_enet_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enet_mode_button.custom_minimum_size = Vector2(0, 64)
	_enet_mode_button.add_theme_font_size_override("font_size", 22)
	_enet_mode_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_enet_mode_button.pressed.connect(func() -> void: _set_transport_mode(NetworkManager.TransportMode.ENET))
	mode_row.add_child(_enet_mode_button)

	_ws_mode_button = Button.new()
	_ws_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ws_mode_button.custom_minimum_size = Vector2(0, 64)
	_ws_mode_button.add_theme_font_size_override("font_size", 22)
	_ws_mode_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ws_mode_button.pressed.connect(func() -> void: _set_transport_mode(NetworkManager.TransportMode.WEBSOCKET))
	mode_row.add_child(_ws_mode_button)

	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 24)
	c_vbox.add_child(_name_label)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	c_vbox.add_child(name_row)

	_name_input = LineEdit.new()
	_name_input.text = "Player"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 64)
	_name_input.add_theme_font_size_override("font_size", 26)
	name_row.add_child(_name_input)

	_name_edit_button = _create_web_edit_button()
	_name_edit_button.pressed.connect(func() -> void: _open_web_prompt_for_input(_name_input, "LOBBY_PLAYER_NAME", false))
	name_row.add_child(_name_edit_button)

	_enet_net_row = HBoxContainer.new()
	_enet_net_row.add_theme_constant_override("separation", 14)
	c_vbox.add_child(_enet_net_row)

	var ip_vbox := VBoxContainer.new()
	ip_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_vbox.size_flags_stretch_ratio = 2.0
	ip_vbox.add_theme_constant_override("separation", 6)
	_enet_net_row.add_child(ip_vbox)

	_ip_label = Label.new()
	_ip_label.add_theme_font_size_override("font_size", 24)
	ip_vbox.add_child(_ip_label)

	_ip_input = LineEdit.new()
	_ip_input.text = NetworkManager.DEFAULT_HOST
	_ip_input.custom_minimum_size = Vector2(0, 64)
	_ip_input.add_theme_font_size_override("font_size", 26)
	ip_vbox.add_child(_ip_input)

	var port_vbox := VBoxContainer.new()
	port_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_vbox.size_flags_stretch_ratio = 1.0
	port_vbox.add_theme_constant_override("separation", 6)
	_enet_net_row.add_child(port_vbox)

	_port_label = Label.new()
	_port_label.add_theme_font_size_override("font_size", 24)
	port_vbox.add_child(_port_label)

	_port_input = LineEdit.new()
	_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_port_input.custom_minimum_size = Vector2(0, 64)
	_port_input.add_theme_font_size_override("font_size", 26)
	port_vbox.add_child(_port_input)

	_ws_fields_vbox = VBoxContainer.new()
	_ws_fields_vbox.add_theme_constant_override("separation", 10)
	_ws_fields_vbox.visible = false
	c_vbox.add_child(_ws_fields_vbox)

	_ws_url_label = Label.new()
	_ws_url_label.add_theme_font_size_override("font_size", 24)
	_ws_fields_vbox.add_child(_ws_url_label)

	var ws_url_row := HBoxContainer.new()
	ws_url_row.add_theme_constant_override("separation", 10)
	_ws_fields_vbox.add_child(ws_url_row)

	_ws_url_input = LineEdit.new()
	_ws_url_input.text = NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	_ws_url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ws_url_input.custom_minimum_size = Vector2(0, 64)
	_ws_url_input.add_theme_font_size_override("font_size", 26)
	ws_url_row.add_child(_ws_url_input)

	_ws_url_edit_button = _create_web_edit_button()
	_ws_url_edit_button.pressed.connect(func() -> void: _open_web_prompt_for_input(_ws_url_input, "LOBBY_WS_URL_LABEL", false))
	ws_url_row.add_child(_ws_url_edit_button)

	_room_code_label = Label.new()
	_room_code_label.add_theme_font_size_override("font_size", 24)
	_ws_fields_vbox.add_child(_room_code_label)

	var room_code_row := HBoxContainer.new()
	room_code_row.add_theme_constant_override("separation", 10)
	_ws_fields_vbox.add_child(room_code_row)

	_room_code_input = LineEdit.new()
	_room_code_input.text = NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	_room_code_input.max_length = NetworkManager.ROOM_CODE_LENGTH
	_room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_input.custom_minimum_size = Vector2(0, 64)
	_room_code_input.add_theme_font_size_override("font_size", 28)
	_room_code_input.text_changed.connect(_on_room_code_text_changed)
	room_code_row.add_child(_room_code_input)

	_room_code_edit_button = _create_web_edit_button()
	_room_code_edit_button.pressed.connect(func() -> void: _open_web_prompt_for_input(_room_code_input, "LOBBY_ROOM_CODE_LABEL", true))
	room_code_row.add_child(_room_code_edit_button)

	_host_button = Button.new()
	_host_button.custom_minimum_size = Vector2(0, 84)
	_host_button.add_theme_font_size_override("font_size", 30)
	_host_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_host_button, Color(0.16, 0.54, 0.34, 1.0), Color(0.32, 0.88, 0.56, 1.0))
	_host_button.pressed.connect(_on_host_pressed)
	c_vbox.add_child(_host_button)

	_join_button = Button.new()
	_join_button.custom_minimum_size = Vector2(0, 84)
	_join_button.add_theme_font_size_override("font_size", 30)
	_join_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_join_button, Color(0.18, 0.42, 0.78, 1.0), Color(0.42, 0.72, 1.0, 1.0))
	_join_button.pressed.connect(_on_join_pressed)
	c_vbox.add_child(_join_button)

	# Room Section (Visible when connected)
	_room_vbox = VBoxContainer.new()
	_room_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room_vbox.add_theme_constant_override("separation", 14)
	_room_vbox.visible = false
	root_vbox.add_child(_room_vbox)

	var room_top := HBoxContainer.new()
	room_top.add_theme_constant_override("separation", 12)
	_room_vbox.add_child(room_top)

	_room_info_label = Label.new()
	_room_info_label.add_theme_font_size_override("font_size", 24)
	_room_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_top.add_child(_room_info_label)

	_leave_button = Button.new()
	_leave_button.custom_minimum_size = Vector2(130, 56)
	_leave_button.add_theme_font_size_override("font_size", 22)
	_leave_button.pressed.connect(_on_leave_pressed)
	room_top.add_child(_leave_button)

	_room_code_bar = VBoxContainer.new()
	_room_code_bar.add_theme_constant_override("separation", 8)
	_room_code_bar.visible = false
	_room_vbox.add_child(_room_code_bar)

	_room_code_display_label = Label.new()
	_room_code_display_label.add_theme_font_size_override("font_size", 28)
	_room_code_display_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.25, 1.0))
	_room_code_display_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_display_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_code_bar.add_child(_room_code_display_label)

	var room_copy_row := HBoxContainer.new()
	room_copy_row.add_theme_constant_override("separation", 10)
	_room_code_bar.add_child(room_copy_row)

	_copy_room_code_button = Button.new()
	_copy_room_code_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_room_code_button.custom_minimum_size = Vector2(0, 56)
	_copy_room_code_button.add_theme_font_size_override("font_size", 20)
	_copy_room_code_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_copy_room_code_button, Color(0.20, 0.34, 0.58, 1.0), Color(0.45, 0.72, 1.0, 1.0))
	_copy_room_code_button.pressed.connect(_on_copy_room_code_pressed)
	room_copy_row.add_child(_copy_room_code_button)

	_copy_invite_link_button = Button.new()
	_copy_invite_link_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_invite_link_button.custom_minimum_size = Vector2(0, 56)
	_copy_invite_link_button.add_theme_font_size_override("font_size", 20)
	_copy_invite_link_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_copy_invite_link_button, Color(0.16, 0.48, 0.36, 1.0), Color(0.36, 0.88, 0.64, 1.0))
	_copy_invite_link_button.pressed.connect(_on_copy_invite_link_pressed)
	room_copy_row.add_child(_copy_invite_link_button)

	_copy_invite_message_button = Button.new()
	_copy_invite_message_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_invite_message_button.custom_minimum_size = Vector2(0, 56)
	_copy_invite_message_button.add_theme_font_size_override("font_size", 20)
	_copy_invite_message_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_copy_invite_message_button, Color(0.32, 0.28, 0.56, 1.0), Color(0.62, 0.68, 1.0, 1.0))
	_copy_invite_message_button.pressed.connect(_on_copy_invite_message_pressed)
	room_copy_row.add_child(_copy_invite_message_button)

	# Alpha & Bravo Team Panels
	var teams_scroll := ScrollContainer.new()
	teams_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	teams_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	teams_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_room_vbox.add_child(teams_scroll)

	var teams_list := VBoxContainer.new()
	teams_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	teams_list.add_theme_constant_override("separation", 14)
	teams_scroll.add_child(teams_list)

	_alpha_header_label = _build_team_card(teams_list, GameTypes.Team.ALPHA, Color(0.22, 0.54, 0.92, 1.0))
	_bravo_header_label = _build_team_card(teams_list, GameTypes.Team.BRAVO, Color(0.88, 0.28, 0.28, 1.0))

	_switch_team_button = Button.new()
	_switch_team_button.custom_minimum_size = Vector2(0, 70)
	_switch_team_button.add_theme_font_size_override("font_size", 26)
	_switch_team_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_switch_team_button.pressed.connect(_on_switch_team_pressed)
	_room_vbox.add_child(_switch_team_button)

	_role_pick_label = Label.new()
	_role_pick_label.add_theme_font_size_override("font_size", 24)
	_room_vbox.add_child(_role_pick_label)

	var role_row := HBoxContainer.new()
	role_row.add_theme_constant_override("separation", 6)
	_room_vbox.add_child(role_row)

	for def: Dictionary in ROLE_DEFS:
		var role_id: int = int(def["role"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 82)
		btn.add_theme_font_size_override("font_size", 18)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.pressed.connect(func() -> void: _on_role_selected(role_id))
		role_row.add_child(btn)
		_role_buttons[role_id] = btn

	_build_room_settings_panel(_room_vbox)

	_start_match_button = Button.new()
	_start_match_button.custom_minimum_size = Vector2(0, 88)
	_start_match_button.add_theme_font_size_override("font_size", 28)
	_start_match_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_apply_button_style(_start_match_button, Color(0.16, 0.54, 0.34, 1.0), Color(0.32, 0.88, 0.56, 1.0))
	_start_match_button.pressed.connect(func() -> void: start_online_match_requested.emit())
	_room_vbox.add_child(_start_match_button)

	_start_validation_label = Label.new()
	_start_validation_label.add_theme_font_size_override("font_size", 20)
	_start_validation_label.add_theme_color_override("font_color", Color(1.0, 0.52, 0.45, 1.0))
	_start_validation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start_validation_label.visible = false
	_room_vbox.add_child(_start_validation_label)

	_waiting_host_label = Label.new()
	_waiting_host_label.add_theme_font_size_override("font_size", 26)
	_waiting_host_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28, 1.0))
	_waiting_host_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_waiting_host_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_vbox.add_child(_waiting_host_label)


func _build_team_card(parent: VBoxContainer, team: int, accent: Color) -> Label:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.13, 0.18, 0.96)
	style.border_color = accent
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", style)
	parent.add_child(card)
	_team_cards.append(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	card.add_child(vbox)

	var header := Label.new()
	header.add_theme_font_size_override("font_size", 28)
	header.add_theme_color_override("font_color", accent)
	vbox.add_child(header)

	var prefix: String = "alpha_" if team == GameTypes.Team.ALPHA else "bravo_"
	for i: int in range(GameTypes.TEAM_SIZE):
		var seat_id: String = "%s%d" % [prefix, i]
		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_panel_style(row_panel, Color(0.15, 0.18, 0.24, 1.0), Color(0.28, 0.34, 0.44, 1.0))
		vbox.add_child(row_panel)
		_seat_row_panels[seat_id] = row_panel

		var row_hbox := HBoxContainer.new()
		row_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_theme_constant_override("separation", 6)
		row_panel.add_child(row_hbox)

		var seat_btn := Button.new()
		seat_btn.flat = true
		seat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seat_btn.custom_minimum_size = Vector2(0, 48)
		seat_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		seat_btn.clip_text = true
		seat_btn.add_theme_font_size_override("font_size", 20)
		var captured_seat_id: String = seat_id
		seat_btn.pressed.connect(func() -> void: _on_seat_pressed(captured_seat_id))
		row_hbox.add_child(seat_btn)
		_seat_buttons[seat_id] = seat_btn
		_seat_labels[seat_id] = seat_btn

		var actions_hbox := HBoxContainer.new()
		actions_hbox.add_theme_constant_override("separation", 4)
		row_hbox.add_child(actions_hbox)

		var inv_btn := _create_seat_action_button(Color(0.16, 0.48, 0.36, 1.0), Color(0.36, 0.88, 0.64, 1.0))
		inv_btn.pressed.connect(func() -> void: _on_seat_invite_pressed(captured_seat_id))
		actions_hbox.add_child(inv_btn)

		var bot_btn := _create_seat_action_button(Color(0.18, 0.32, 0.54, 1.0), Color(0.45, 0.72, 1.0, 1.0))
		bot_btn.pressed.connect(func() -> void: _on_seat_mode_action_pressed(captured_seat_id, GameTypes.SEAT_MODE_BOT))
		actions_hbox.add_child(bot_btn)

		var open_btn := _create_seat_action_button(Color(0.14, 0.32, 0.24, 1.0), Color(0.34, 0.76, 0.54, 1.0))
		open_btn.pressed.connect(func() -> void: _on_seat_mode_action_pressed(captured_seat_id, GameTypes.SEAT_MODE_OPEN))
		actions_hbox.add_child(open_btn)

		var lock_btn := _create_seat_action_button(Color(0.22, 0.20, 0.26, 1.0), Color(0.54, 0.48, 0.62, 1.0))
		lock_btn.pressed.connect(func() -> void: _on_seat_mode_action_pressed(captured_seat_id, GameTypes.SEAT_MODE_LOCKED))
		actions_hbox.add_child(lock_btn)

		_seat_action_buttons[seat_id] = {
			"invite": inv_btn,
			"bot": bot_btn,
			"open": open_btn,
			"lock": lock_btn,
		}

	return header


func _create_seat_action_button(bg: Color, border: Color) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 40)
	btn.add_theme_font_size_override("font_size", 15)
	_apply_button_style(btn, bg, border, 6)
	return btn


func _set_room_entry_mode(mode: int) -> void:
	_room_entry_mode = LobbyEntryMode.PRIVATE if mode == LobbyEntryMode.PRIVATE else LobbyEntryMode.PUBLIC
	if _room_code_input != null:
		if _room_entry_mode == LobbyEntryMode.PRIVATE:
			if not NetworkManager.is_private_room_code(_room_code_input.text):
				_room_code_input.text = NetworkManager.generate_private_room_code()
		else:
			_room_code_input.text = NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	_update_view_mode()
	refresh_texts()


func _set_transport_mode(mode: int) -> void:
	_selected_transport_mode = resolve_transport_mode(mode, _is_web_mode())
	_update_view_mode()


func _on_room_code_text_changed(new_text: String) -> void:
	var upper: String = NetworkManager.normalize_room_code(new_text)
	if upper != new_text and _room_code_input != null:
		var caret: int = _room_code_input.caret_column
		_room_code_input.text = upper
		_room_code_input.caret_column = mini(caret, upper.length())


func _on_copy_room_code_pressed() -> void:
	if _network_manager == null:
		return
	var code: String = _network_manager.get_room_code()
	if code.is_empty():
		return
	DisplayServer.clipboard_set(code)
	_set_status("LOBBY_STATUS_CODE_COPIED", [code])


static func build_invite_message(room_code: String, invite_url: String) -> String:
	var code: String = NetworkManager.normalize_room_code(room_code)
	return TranslationServer.translate("LOBBY_INVITE_MSG_FMT") % [code, invite_url]


func get_current_invite_url() -> String:
	if _network_manager == null:
		return ""
	var code: String = _network_manager.get_room_code()
	if code.is_empty():
		return ""
	var base_url: String = DEFAULT_WEB_INVITE_BASE_URL
	if is_web_platform():
		var raw_base: Variant = JavaScriptBridge.eval("window.location.origin + window.location.pathname", true)
		var base_str: String = "" if raw_base == null else str(raw_base).strip_edges()
		if not base_str.is_empty() and base_str != "null":
			base_url = base_str
	return build_invite_url(base_url, code, _network_manager.get_ws_url())


func get_current_invite_message() -> String:
	if _network_manager == null:
		return ""
	var code: String = _network_manager.get_room_code()
	var invite_url: String = get_current_invite_url()
	if code.is_empty() or invite_url.is_empty():
		return ""
	return build_invite_message(code, invite_url)


func _copy_text_to_clipboard(text: String) -> void:
	if text.is_empty():
		return
	if is_web_platform():
		JavaScriptBridge.eval(
			"(function(t){try{if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t);}}catch(e){}})(%s)" % JSON.stringify(text),
			true
		)
	DisplayServer.clipboard_set(text)


func _on_copy_invite_link_pressed() -> void:
	var invite_url: String = get_current_invite_url()
	if invite_url.is_empty():
		return
	_copy_text_to_clipboard(invite_url)
	_invite_copied_feedback_remaining = INVITE_COPIED_FEEDBACK_SECONDS
	if _copy_invite_link_button != null:
		_copy_invite_link_button.text = tr("LOBBY_BTN_COPIED")
	_set_status("LOBBY_STATUS_INVITE_COPIED", [])


func _on_copy_invite_message_pressed() -> String:
	var msg: String = get_current_invite_message()
	if msg.is_empty():
		return ""
	_copy_text_to_clipboard(msg)
	_invite_msg_copied_feedback_remaining = INVITE_COPIED_FEEDBACK_SECONDS
	if _copy_invite_message_button != null:
		_copy_invite_message_button.text = tr("LOBBY_BTN_COPIED")
	_set_status("LOBBY_STATUS_INVITE_MSG_COPIED", [])
	return msg


func _on_seat_invite_pressed(seat_id: String) -> void:
	var invite_url: String = get_current_invite_url()
	if invite_url.is_empty():
		return
	_copy_text_to_clipboard(invite_url)
	_seat_invite_copied_remaining[seat_id] = INVITE_COPIED_FEEDBACK_SECONDS
	var actions: Dictionary = _seat_action_buttons.get(seat_id, {})
	var inv_btn: Button = actions.get("invite", null)
	if inv_btn != null:
		inv_btn.text = tr("LOBBY_BTN_COPIED")
	_set_status("LOBBY_STATUS_INVITE_COPIED", [])


func _on_seat_mode_action_pressed(seat_id: String, mode: String) -> void:
	if _network_manager == null or not are_settings_editable():
		return
	_network_manager.request_set_seat_mode(seat_id, mode)


func _on_host_pressed() -> void:
	if _network_manager == null or not can_host_on_platform(_is_web_mode()):
		return
	var p_name: String = _name_input.text.strip_edges()
	if _selected_transport_mode == NetworkManager.TransportMode.WEBSOCKET:
		var ws_port: int = NetworkManager.extract_port_from_ws_url(_ws_url_input.text, NetworkManager.DEFAULT_WS_PORT)
		var desired_code: String = _room_code_input.text.strip_edges()
		var ws_err: Error = _network_manager.host_websocket_game(
			ws_port,
			p_name,
			_get_active_locale(),
			desired_code
		)
		if ws_err == OK:
			_is_connected_view = true
			_set_status("LOBBY_STATUS_WS_HOSTING", [_network_manager.get_ws_url(), _network_manager.get_room_code()])
			_update_view_mode()
		return

	var port: int = _parse_port(_port_input.text)
	if port <= 0:
		_set_status("ERR_INVALID_PORT", [])
		return
	var err: Error = _network_manager.host_game(port, p_name, _get_active_locale())
	if err == OK:
		_is_connected_view = true
		_set_status("LOBBY_STATUS_HOSTING", [NetworkManager.DEFAULT_HOST, port])
		_update_view_mode()


func _on_join_pressed() -> void:
	if _network_manager == null:
		return
	var p_name: String = _name_input.text.strip_edges()
	if _selected_transport_mode == NetworkManager.TransportMode.WEBSOCKET:
		var raw_url: String = _ws_url_input.text.strip_edges()
		if raw_url.is_empty():
			raw_url = _detect_browser_ws_url()
		var page_proto: String = ""
		if is_web_platform():
			var raw_p: Variant = JavaScriptBridge.eval("window.location.protocol", true)
			page_proto = "" if raw_p == null or str(raw_p) == "null" else str(raw_p)
		if NetworkManager.is_insecure_ws_on_https(raw_url, page_proto):
			_set_status("ERR_INSECURE_WS_ON_HTTPS", [])
			return
		var code: String = NetworkManager.normalize_room_code(_room_code_input.text)
		var norm_url: String = NetworkManager.normalize_ws_url(raw_url)
		_save_lobby_inputs(p_name, norm_url, code)
		_set_status("LOBBY_STATUS_WS_CONNECTING", [norm_url, code])
		var join_err: Error = _network_manager.join_websocket_game(raw_url, code, p_name, _get_active_locale())
		if join_err == OK:
			_is_connecting = true
			if _join_button != null:
				_join_button.disabled = true
		return

	var port: int = _parse_port(_port_input.text)
	if port <= 0:
		_set_status("ERR_INVALID_PORT", [])
		return
	var ip: String = _ip_input.text.strip_edges()
	if ip.is_empty():
		ip = NetworkManager.DEFAULT_HOST
	_set_status("LOBBY_STATUS_CONNECTING", [ip, port])
	_network_manager.join_game(ip, port, p_name, _get_active_locale())


func _on_leave_pressed() -> void:
	if _network_manager != null:
		_network_manager.leave_game()
	reset_to_idle()


func _on_back_pressed() -> void:
	if _network_manager != null and _network_manager.is_connected_to_network():
		_network_manager.leave_game()
	reset_to_idle()
	back_requested.emit()


func _on_switch_team_pressed() -> void:
	if _network_manager == null:
		return
	var current_team: int = _network_manager.get_local_team()
	var target_team: int = GameTypes.Team.BRAVO if current_team == GameTypes.Team.ALPHA else GameTypes.Team.ALPHA
	_network_manager.request_switch_team(target_team)


func _on_role_selected(role_id: int) -> void:
	if _network_manager != null:
		_network_manager.request_select_role(role_id)


func _on_connection_succeeded(is_host_flag: bool) -> void:
	_is_connected_view = true
	_is_connecting = false
	if _join_button != null:
		_join_button.disabled = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	if _network_manager != null and _network_manager.get_transport_mode() == NetworkManager.TransportMode.WEBSOCKET:
		_save_lobby_inputs(_name_input.text.strip_edges(), _network_manager.get_ws_url(), _network_manager.get_room_code())
		if is_host_flag:
			_set_status("LOBBY_STATUS_WS_HOSTING", [_network_manager.get_ws_url(), _network_manager.get_room_code()])
		else:
			_set_status("LOBBY_STATUS_WS_CONNECTED", [_network_manager.get_ws_url(), _network_manager.get_room_code()])
	else:
		if is_host_flag:
			_set_status("LOBBY_STATUS_HOSTING", [_network_manager.get_host_address(), _network_manager.get_host_port()])
		else:
			_set_status("LOBBY_STATUS_CONNECTED", [_network_manager.get_host_address(), _network_manager.get_host_port()])
	_update_view_mode()
	refresh_texts()


func _on_connection_failed(reason_key: String) -> void:
	_is_connected_view = false
	_is_connecting = false
	if _join_button != null:
		_join_button.disabled = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	_set_status(reason_key, [])
	_update_view_mode()


func _on_connection_lost(reason_key: String) -> void:
	_is_connected_view = false
	_is_connecting = false
	if _join_button != null:
		_join_button.disabled = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	_set_status(reason_key, [])
	_update_view_mode()


func _on_lobby_state_changed(snapshot: Dictionary) -> void:
	_render_lobby_snapshot(snapshot)


func _render_lobby_snapshot(snapshot: Dictionary) -> void:
	if _seat_labels.is_empty():
		return

	var seats: Dictionary = snapshot.get("seats", {})
	var local_peer_id: int = _network_manager.get_local_peer_id() if _network_manager != null else 0
	var local_role: int = _network_manager.get_local_role() if _network_manager != null else GameTypes.PieceRole.KNIGHT
	var is_owner: bool = are_settings_editable()
	var counts: Dictionary = _network_manager.get_active_participant_counts() if _network_manager != null else {"humans": 0, "bots": 0, "format_label": "0v0"}
	var cur_fmt: int = int(snapshot.get("format_preset", _network_manager.get_lobby_format_preset() if _network_manager != null else GameTypes.LobbyFormatPreset.FORMAT_3V3))
	var preset_label: String = GameTypes.get_preset_short_label(cur_fmt)
	if preset_label.is_empty():
		preset_label = tr("LOBBY_FORMAT_CUSTOM")

	if _room_info_label != null:
		_room_info_label.text = tr("LOBBY_ROOM_INFO_FLEX") % [
			int(counts.get("humans", 0)),
			int(counts.get("bots", 0)),
			str(counts.get("format_label", "0v0")),
			preset_label,
		]

	var code: String = str(snapshot.get("room_code", ""))
	if _room_code_bar != null:
		_room_code_bar.visible = not code.is_empty()
		if _room_code_display_label != null and not code.is_empty():
			_room_code_display_label.text = tr("LOBBY_ROOM_CODE_DISPLAY") % code
	_update_view_mode()

	for seat_id: String in NetworkManager.SEAT_IDS:
		var seat_btn: Button = _seat_buttons.get(seat_id, null)
		if seat_btn == null:
			continue
		var row_panel: PanelContainer = _seat_row_panels.get(seat_id, null)
		var actions: Dictionary = _seat_action_buttons.get(seat_id, {})
		var inv_btn: Button = actions.get("invite", null)
		var bot_btn: Button = actions.get("bot", null)
		var open_btn: Button = actions.get("open", null)
		var lock_btn: Button = actions.get("lock", null)
		if inv_btn != null:
			inv_btn.text = tr("LOBBY_BTN_COPIED") if float(_seat_invite_copied_remaining.get(seat_id, 0.0)) > 0.0 else tr("LOBBY_SEAT_BTN_INVITE")
		if bot_btn != null:
			bot_btn.text = tr("LOBBY_SEAT_BTN_BOT")
		if lock_btn != null:
			lock_btn.text = tr("LOBBY_SEAT_BTN_LOCK")

		var seat: Dictionary = seats.get(seat_id, {})
		var peer_id: int = int(seat.get("peer_id", 0))
		var seat_mode: String = str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
		if peer_id <= 0:
			if seat_mode == GameTypes.SEAT_MODE_LOCKED:
				seat_btn.text = "• %s" % tr("LOBBY_SEAT_LOCKED")
				if row_panel != null:
					_apply_panel_style(row_panel, Color(0.10, 0.11, 0.14, 0.85), Color(0.24, 0.26, 0.32, 0.7))
				seat_btn.add_theme_color_override("font_color", Color(0.50, 0.54, 0.62, 0.85))
				seat_btn.add_theme_color_override("font_disabled_color", Color(0.50, 0.54, 0.62, 0.85))
				seat_btn.disabled = true
				if inv_btn != null:
					inv_btn.visible = false
				if bot_btn != null:
					bot_btn.visible = false
				if open_btn != null:
					open_btn.text = tr("LOBBY_SEAT_BTN_OPEN")
					open_btn.visible = is_owner
				if lock_btn != null:
					lock_btn.visible = false
			elif seat_mode == GameTypes.SEAT_MODE_BOT:
				seat_btn.text = "• %s" % tr("LOBBY_SEAT_BOT")
				if row_panel != null:
					_apply_panel_style(row_panel, Color(0.18, 0.22, 0.30, 1.0), Color(0.42, 0.68, 0.96, 0.9))
				seat_btn.add_theme_color_override("font_color", Color(0.75, 0.88, 1.0, 1.0))
				seat_btn.add_theme_color_override("font_disabled_color", Color(0.75, 0.88, 1.0, 1.0))
				seat_btn.disabled = true
				if inv_btn != null:
					inv_btn.visible = false
				if bot_btn != null:
					bot_btn.visible = false
				if open_btn != null:
					open_btn.text = tr("LOBBY_SEAT_BTN_OPEN_PLUS")
					open_btn.visible = is_owner
				if lock_btn != null:
					lock_btn.visible = is_owner
			else:
				seat_btn.text = "• %s" % tr("LOBBY_SEAT_OPEN")
				if row_panel != null:
					_apply_panel_style(row_panel, Color(0.13, 0.22, 0.18, 1.0), Color(0.32, 0.72, 0.52, 0.85))
				seat_btn.add_theme_color_override("font_color", Color(0.68, 0.92, 0.78, 1.0))
				seat_btn.add_theme_color_override("font_disabled_color", Color(0.68, 0.92, 0.78, 1.0))
				seat_btn.disabled = is_owner
				if inv_btn != null:
					inv_btn.visible = true
				if bot_btn != null:
					bot_btn.visible = is_owner
				if open_btn != null:
					open_btn.visible = false
				if lock_btn != null:
					lock_btn.visible = is_owner
		else:
			var p_name: String = str(seat.get("name", "Player"))
			var role_name: String = _get_role_name(int(seat.get("role", GameTypes.PieceRole.KNIGHT)))
			var owner_pid: int = int(snapshot.get("room_owner_peer_id", 1))
			var tags: Array[String] = []
			if peer_id == owner_pid:
				tags.append(tr("LOBBY_BADGE_HOST"))
			if peer_id == local_peer_id:
				tags.append(tr("LOBBY_BADGE_YOU"))
			var tag_str: String = (" [%s]" % ", ".join(tags)) if not tags.is_empty() else ""
			seat_btn.text = "• %s%s — %s" % [p_name, tag_str, role_name]
			if row_panel != null:
				_apply_panel_style(row_panel, Color(0.17, 0.21, 0.30, 1.0), Color(0.48, 0.72, 1.0, 1.0))
			seat_btn.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 1.0))
			seat_btn.add_theme_color_override("font_disabled_color", Color(0.95, 0.97, 1.0, 1.0))
			seat_btn.disabled = true
			if inv_btn != null:
				inv_btn.visible = false
			if bot_btn != null:
				bot_btn.visible = false
			if open_btn != null:
				open_btn.visible = false
			if lock_btn != null:
				lock_btn.visible = false

	for k: Variant in _format_buttons.keys():
		var f_btn: Button = _format_buttons[k] as Button
		f_btn.disabled = not is_owner
		if int(k) == cur_fmt:
			_apply_button_style(f_btn, Color(0.20, 0.42, 0.76, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(f_btn, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))
	if _custom_format_hint_label != null:
		_custom_format_hint_label.visible = (cur_fmt == GameTypes.LobbyFormatPreset.FORMAT_CUSTOM)
	if _fill_bots_button != null:
		_fill_bots_button.visible = is_owner
		_fill_bots_button.disabled = not is_owner

	for r_id: int in _role_buttons.keys():
		var btn: Button = _role_buttons[r_id]
		if r_id == local_role:
			_apply_button_style(btn, Color(0.20, 0.42, 0.76, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(btn, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))

	if snapshot.has("match_settings") and typeof(snapshot["match_settings"]) == TYPE_DICTIONARY:
		_current_match_settings = GameTypes.sanitize_match_settings(snapshot["match_settings"] as Dictionary)
	elif _network_manager != null:
		_current_match_settings = _network_manager.get_match_settings()
	_refresh_settings_visuals()


func _update_view_mode() -> void:
	if _connect_card == null or _room_vbox == null:
		return
	_connect_card.visible = not _is_connected_view
	_room_vbox.visible = _is_connected_view
	_update_dynamic_title()

	if _public_lobby_mode_button != null and _private_room_mode_button != null:
		if _room_entry_mode == LobbyEntryMode.PRIVATE:
			_apply_button_style(_public_lobby_mode_button, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))
			_apply_button_style(_private_room_mode_button, Color(0.26, 0.28, 0.62, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(_public_lobby_mode_button, Color(0.18, 0.42, 0.78, 1.0), Color(1.0, 0.84, 0.25, 1.0))
			_apply_button_style(_private_room_mode_button, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))
	if _room_mode_hint_label != null:
		_room_mode_hint_label.text = tr("LOBBY_ROOM_MODE_HINT_PRIVATE" if _room_entry_mode == LobbyEntryMode.PRIVATE else "LOBBY_ROOM_MODE_HINT_PUBLIC")

	var web_mode: bool = _is_web_mode()
	if web_mode:
		_selected_transport_mode = NetworkManager.TransportMode.WEBSOCKET

	var is_ws: bool = (_selected_transport_mode == NetworkManager.TransportMode.WEBSOCKET)
	if _enet_net_row != null:
		_enet_net_row.visible = not is_ws
	if _ws_fields_vbox != null:
		_ws_fields_vbox.visible = is_ws
	if _enet_mode_button != null:
		_enet_mode_button.visible = not web_mode
		_enet_mode_button.disabled = web_mode
	if _host_button != null:
		_host_button.visible = not web_mode
		_host_button.disabled = web_mode
	if _name_edit_button != null:
		_name_edit_button.visible = web_mode
	if _ws_url_edit_button != null:
		_ws_url_edit_button.visible = web_mode
	if _room_code_edit_button != null:
		_room_code_edit_button.visible = web_mode
	if _enet_mode_button != null and _ws_mode_button != null:
		if is_ws:
			_apply_button_style(_enet_mode_button, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))
			_apply_button_style(_ws_mode_button, Color(0.18, 0.42, 0.78, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(_enet_mode_button, Color(0.18, 0.42, 0.78, 1.0), Color(1.0, 0.84, 0.25, 1.0))
			_apply_button_style(_ws_mode_button, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))

	var is_owner: bool = _network_manager != null and _network_manager.can_local_start_match()
	var roster_check: Dictionary = _network_manager.can_start_match_with_current_roster() if _network_manager != null else {"ok": false, "reason": "ERR_MIN_ONE_PER_TEAM", "format_label": "0v0"}
	var roster_valid: bool = bool(roster_check.get("ok", false))
	_start_match_button.visible = is_owner
	_start_match_button.disabled = not (is_owner and roster_valid)
	if is_owner:
		if roster_valid:
			_start_match_button.text = tr("LOBBY_BTN_START_MATCH_FMT") % str(roster_check.get("format_label", "3v3"))
		else:
			_start_match_button.text = tr("LOBBY_BTN_START_IDLE")
	if _start_validation_label != null:
		_start_validation_label.visible = _is_connected_view and is_owner and not roster_valid
		if str(roster_check.get("reason", "")) == "ERR_PRESET_INCOMPLETE":
			_start_validation_label.text = tr("LOBBY_ERR_PRESET_INCOMPLETE")
		else:
			_start_validation_label.text = tr("LOBBY_ERR_MIN_ONE_PER_TEAM")
	_waiting_host_label.visible = _is_connected_view and not is_owner
	_refresh_settings_visuals()


func get_displayed_match_settings() -> Dictionary:
	return _current_match_settings.duplicate(true)


func are_settings_editable() -> bool:
	return _network_manager != null and _network_manager.can_local_start_match()


func _build_room_settings_panel(parent: VBoxContainer) -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.11, 0.13, 0.18, 0.96)
	st.border_color = Color(0.28, 0.38, 0.54, 1.0)
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.set_content_margin_all(12)
	_settings_panel.add_theme_stylebox_override("panel", st)
	parent.add_child(_settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_settings_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	_settings_title_label = Label.new()
	_settings_title_label.add_theme_font_size_override("font_size", 21)
	_settings_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28, 1.0))
	_settings_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_settings_title_label)

	_settings_readonly_label = Label.new()
	_settings_readonly_label.add_theme_font_size_override("font_size", 17)
	_settings_readonly_label.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90, 1.0))
	hdr.add_child(_settings_readonly_label)

	_format_label = Label.new()
	_format_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_format_label)
	_custom_format_hint_label = Label.new()
	_custom_format_hint_label.add_theme_font_size_override("font_size", 16)
	_custom_format_hint_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.35, 1.0))
	_custom_format_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_custom_format_hint_label.visible = false
	vbox.add_child(_custom_format_hint_label)
	var fmt_row := HBoxContainer.new()
	fmt_row.add_theme_constant_override("separation", 6)
	vbox.add_child(fmt_row)
	for fmt_id: int in [
		GameTypes.LobbyFormatPreset.FORMAT_3V3,
		GameTypes.LobbyFormatPreset.FORMAT_2V2,
		GameTypes.LobbyFormatPreset.FORMAT_1V1,
		GameTypes.LobbyFormatPreset.FORMAT_CUSTOM,
	]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 18)
		var captured_fmt: int = fmt_id
		b.pressed.connect(func() -> void: _on_format_preset_pressed(captured_fmt))
		fmt_row.add_child(b)
		_format_buttons[fmt_id] = b

	_format_hint_label = Label.new()
	_format_hint_label.add_theme_font_size_override("font_size", 15)
	_format_hint_label.add_theme_color_override("font_color", Color(0.68, 0.78, 0.90, 1.0))
	_format_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_format_hint_label)

	_fill_bots_button = Button.new()
	_fill_bots_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fill_bots_button.custom_minimum_size = Vector2(0, 44)
	_fill_bots_button.add_theme_font_size_override("font_size", 18)
	_apply_button_style(_fill_bots_button, Color(0.18, 0.34, 0.56, 1.0), Color(0.45, 0.72, 1.0, 1.0))
	_fill_bots_button.pressed.connect(_on_fill_bots_pressed)
	vbox.add_child(_fill_bots_button)

	_bot_diff_label = Label.new()
	_bot_diff_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_bot_diff_label)
	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	vbox.add_child(diff_row)
	for diff_id: int in [GameTypes.BotDifficulty.EASY, GameTypes.BotDifficulty.MEDIUM, GameTypes.BotDifficulty.MASTER]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: _on_setting_changed("bot_difficulty", diff_id))
		diff_row.add_child(b)
		_bot_diff_buttons[diff_id] = b

	_match_len_label = Label.new()
	_match_len_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_match_len_label)
	var len_row := HBoxContainer.new()
	len_row.add_theme_constant_override("separation", 6)
	vbox.add_child(len_row)
	for len_id: int in [GameTypes.MatchLengthPreset.FAST_11, GameTypes.MatchLengthPreset.STANDARD_19]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: _on_setting_changed("match_length", len_id))
		len_row.add_child(b)
		_match_len_buttons[len_id] = b

	_timer_preset_label = Label.new()
	_timer_preset_label.add_theme_font_size_override("font_size", 18)
	vbox.add_child(_timer_preset_label)
	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 6)
	vbox.add_child(timer_row)
	for t_id: int in [GameTypes.QuestionTimerPreset.FAST, GameTypes.QuestionTimerPreset.STANDARD, GameTypes.QuestionTimerPreset.RELAXED]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 44)
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: _on_setting_changed("question_timer", t_id))
		timer_row.add_child(b)
		_timer_preset_buttons[t_id] = b


func _on_format_preset_pressed(preset: int) -> void:
	if not are_settings_editable() or _network_manager == null:
		return
	_network_manager.request_apply_format_preset(preset)


func _on_fill_bots_pressed() -> void:
	if not are_settings_editable() or _network_manager == null:
		return
	_network_manager.request_fill_open_seats_with_bots()


func _on_seat_pressed(seat_id: String) -> void:
	if _network_manager == null:
		return
	if not are_settings_editable():
		_network_manager.request_move_to_seat(seat_id)


func _on_setting_changed(key: String, val: int) -> void:
	if not are_settings_editable():
		return
	var updated: Dictionary = _current_match_settings.duplicate(true)
	updated[key] = val
	_current_match_settings = GameTypes.sanitize_match_settings(updated)
	_refresh_settings_visuals()
	if _network_manager != null:
		_network_manager.request_update_match_settings(_current_match_settings)


func _refresh_settings_texts() -> void:
	if _settings_title_label == null:
		return
	_settings_title_label.text = tr("LOBBY_SETTINGS_TITLE")
	_settings_readonly_label.text = tr("LOBBY_SETTINGS_READONLY_HINT")
	_bot_diff_label.text = tr("SETTING_BOT_DIFF_LABEL")
	_match_len_label.text = tr("SETTING_MATCH_LEN_LABEL")
	_timer_preset_label.text = tr("SETTING_TIMER_LABEL")

	var diff_keys: Dictionary = {
		GameTypes.BotDifficulty.EASY: "SETTING_BOT_EASY",
		GameTypes.BotDifficulty.MEDIUM: "SETTING_BOT_MEDIUM",
		GameTypes.BotDifficulty.MASTER: "SETTING_BOT_MASTER",
	}
	for k: Variant in _bot_diff_buttons.keys():
		(_bot_diff_buttons[k] as Button).text = tr(str(diff_keys[int(k)]))

	var len_keys: Dictionary = {
		GameTypes.MatchLengthPreset.FAST_11: "SETTING_LEN_FAST_11",
		GameTypes.MatchLengthPreset.STANDARD_19: "SETTING_LEN_STANDARD_19",
	}
	for k: Variant in _match_len_buttons.keys():
		(_match_len_buttons[k] as Button).text = tr(str(len_keys[int(k)]))

	var timer_keys: Dictionary = {
		GameTypes.QuestionTimerPreset.FAST: "SETTING_TIMER_FAST",
		GameTypes.QuestionTimerPreset.STANDARD: "SETTING_TIMER_STANDARD",
		GameTypes.QuestionTimerPreset.RELAXED: "SETTING_TIMER_RELAXED",
	}
	for k: Variant in _timer_preset_buttons.keys():
		(_timer_preset_buttons[k] as Button).text = tr(str(timer_keys[int(k)]))


func _refresh_settings_visuals() -> void:
	if _settings_panel == null:
		return
	var editable: bool = are_settings_editable()
	if _settings_readonly_label != null:
		_settings_readonly_label.visible = not editable

	var cur_diff: int = int(_current_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM))
	for k: Variant in _bot_diff_buttons.keys():
		var btn: Button = _bot_diff_buttons[k] as Button
		btn.disabled = not editable
		if int(k) == cur_diff:
			_apply_button_style(btn, Color(0.20, 0.42, 0.76, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(btn, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))

	var cur_len: int = int(_current_match_settings.get("match_length", GameTypes.MatchLengthPreset.STANDARD_19))
	for k: Variant in _match_len_buttons.keys():
		var btn: Button = _match_len_buttons[k] as Button
		btn.disabled = not editable
		if int(k) == cur_len:
			_apply_button_style(btn, Color(0.20, 0.42, 0.76, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(btn, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))

	var cur_timer: int = int(_current_match_settings.get("question_timer", GameTypes.QuestionTimerPreset.STANDARD))
	for k: Variant in _timer_preset_buttons.keys():
		var btn: Button = _timer_preset_buttons[k] as Button
		btn.disabled = not editable
		if int(k) == cur_timer:
			_apply_button_style(btn, Color(0.20, 0.42, 0.76, 1.0), Color(1.0, 0.84, 0.25, 1.0))
		else:
			_apply_button_style(btn, Color(0.14, 0.16, 0.22, 1.0), Color(0.28, 0.34, 0.44, 1.0))


func _set_status(key: String, args: Array) -> void:
	_status_key = key
	_status_args = args.duplicate()
	_refresh_status_label()


func _refresh_status_label() -> void:
	if _status_label == null:
		return
	var is_cold_start: bool = (_status_key == "LOBBY_STATUS_COLD_START" or _status_key == "LOBBY_STATUS_COLD_START_RETRY")
	var is_room_blocked: bool = (not _is_connected_view) and (_status_key == "ERR_ROOM_FULL" or _status_key == "ERR_MATCH_IN_PROGRESS")
	_status_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.84, 0.35, 1.0) if (is_cold_start or is_room_blocked) else Color(0.78, 0.88, 1.0, 1.0)
	)
	var raw: String = tr(_status_key)
	if _status_args.is_empty():
		_status_label.text = raw
	else:
		_status_label.text = raw % _status_args
	if _open_private_room_button != null:
		_open_private_room_button.visible = is_room_blocked


func is_private_room_redirect_visible() -> bool:
	return _open_private_room_button != null and _open_private_room_button.visible


func _on_open_private_room_fallback_pressed() -> void:
	var new_code: String = NetworkManager.generate_private_room_code()
	_room_entry_mode = LobbyEntryMode.PRIVATE
	if _room_code_input != null:
		_room_code_input.text = new_code
	_set_status("LOBBY_STATUS_PRIVATE_ROOM_READY", [new_code])
	_update_view_mode()
	refresh_texts()


func _parse_port(raw_text: String) -> int:
	var clean: String = raw_text.strip_edges()
	if not clean.is_valid_int():
		return -1
	var port: int = clean.to_int()
	if port < 1024 or port > 65535:
		return -1
	return port


func _get_role_name(role_id: int) -> String:
	for def: Dictionary in ROLE_DEFS:
		if int(def["role"]) == role_id:
			return tr(str(def["name_key"]))
	return tr("PIECE_KNIGHT_NAME")


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		return str(locale_mgr.call("get_locale"))
	return TranslationServer.get_locale().split("_")[0].to_lower()


func _on_locale_changed(_new_locale: String) -> void:
	refresh_texts()


func _on_theme_changed(_new_theme_id: String) -> void:
	refresh_texts()


func _on_theme_cycle_pressed() -> void:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("cycle_theme"):
		theme_mgr.call("cycle_theme")
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("play_tile_select"):
		sfx_mgr.call("play_tile_select")
	refresh_texts()


func _on_lang_cycle_pressed() -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("cycle_locale"):
		locale_mgr.call("cycle_locale")
	refresh_texts()


func _create_web_edit_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(130, 64)
	btn.add_theme_font_size_override("font_size", 22)
	_apply_button_style(btn, Color(0.20, 0.30, 0.48, 1.0), Color(0.45, 0.72, 1.0, 1.0))
	btn.visible = false
	return btn


func _open_web_prompt_for_input(target_input: LineEdit, label_key: String, is_room_code: bool = false) -> void:
	if target_input == null or not OS.has_feature("web"):
		return
	var prompt_title: String = JSON.stringify(tr(label_key))
	var current_val: String = JSON.stringify(target_input.text)
	var js_expr: String = "(function(){ var r = window.prompt(%s, %s); return r === null ? null : String(r); })()" % [prompt_title, current_val]
	var result: Variant = JavaScriptBridge.eval(js_expr, true)
	_apply_web_prompt_result(target_input, result, is_room_code)


func _apply_web_prompt_result(target_input: LineEdit, result: Variant, is_room_code: bool = false) -> bool:
	if target_input == null or result == null:
		return false
	var val: String = str(result)
	if is_room_code:
		val = NetworkManager.normalize_room_code(val)
	else:
		val = val.strip_edges()
	target_input.text = val
	return true


func _apply_panel_style(panel: PanelContainer, bg: Color, border: Color) -> void:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", st)


func _apply_responsive_layout() -> void:
	if _root_margin == null:
		return
	var compact: bool = (size.x > 0.0 and size.x <= 460.0)
	var is_wide: bool = (size.x <= 0.0 or (size.x >= size.y and size.x >= 720.0))
	var h_margin: int = 10 if compact else 24
	var v_margin: int = 12 if compact else 20
	_root_margin.add_theme_constant_override("margin_left", h_margin)
	_root_margin.add_theme_constant_override("margin_right", h_margin)
	_root_margin.add_theme_constant_override("margin_top", v_margin)
	_root_margin.add_theme_constant_override("margin_bottom", v_margin)
	if _studio_shell != null:
		var shell_w: float = 980.0
		if size.x > 0.0:
			shell_w = minf(1020.0 if is_wide else 900.0, maxf(260.0, floorf(size.x - float(h_margin * 2))))
		_studio_shell.custom_minimum_size = Vector2(shell_w, 0.0)

	if _back_button != null:
		_back_button.custom_minimum_size = Vector2(72 if compact else 110, 44 if compact else 56)
		_back_button.add_theme_font_size_override("font_size", 18 if compact else 26)
	if _title_label != null:
		_title_label.add_theme_font_size_override("font_size", 24 if compact else 38)
	if _theme_button != null:
		_theme_button.custom_minimum_size = Vector2(70 if compact else 96, 44 if compact else 56)
		_theme_button.add_theme_font_size_override("font_size", 14 if compact else 18)
	if _howto_button != null:
		_howto_button.custom_minimum_size = Vector2(88 if compact else 150, 44 if compact else 56)
		_howto_button.add_theme_font_size_override("font_size", 14 if compact else 20)
	if _leave_button != null:
		_leave_button.custom_minimum_size = Vector2(88 if compact else 130, 44 if compact else 56)
		_leave_button.add_theme_font_size_override("font_size", 16 if compact else 22)
	if _name_edit_button != null:
		_name_edit_button.custom_minimum_size = Vector2(84 if compact else 130, 48 if compact else 64)
	if _ws_url_edit_button != null:
		_ws_url_edit_button.custom_minimum_size = Vector2(84 if compact else 130, 48 if compact else 64)
	if _room_code_edit_button != null:
		_room_code_edit_button.custom_minimum_size = Vector2(84 if compact else 130, 48 if compact else 64)

	for card: PanelContainer in _team_cards:
		var st := card.get_theme_stylebox("panel") as StyleBoxFlat
		if st != null:
			st.set_content_margin_all(10 if compact else 18)

	var copy_font: int = 14 if compact else 20
	for b: Button in [_copy_room_code_button, _copy_invite_link_button, _copy_invite_message_button]:
		if b != null:
			b.add_theme_font_size_override("font_size", copy_font)
			b.custom_minimum_size = Vector2(0, 44 if compact else 56)

	var seat_font: int = 15 if compact else 20
	var action_font: int = 13 if compact else 15
	for sid: String in _seat_buttons.keys():
		var sb: Button = _seat_buttons[sid]
		sb.add_theme_font_size_override("font_size", seat_font)
		sb.custom_minimum_size = Vector2(0, 40 if compact else 48)
		var actions: Dictionary = _seat_action_buttons.get(sid, {})
		for ak: Variant in actions.keys():
			var ab: Button = actions[ak] as Button
			if ab != null:
				ab.add_theme_font_size_override("font_size", action_font)
				ab.custom_minimum_size = Vector2(0, 34 if compact else 40)


func _apply_button_style(btn: Button, bg: Color, border: Color, h_pad: int = -1) -> void:
	var normal := StyleBoxFlat.new()
	normal.bg_color = bg
	normal.border_color = border
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(12)
	if h_pad >= 0:
		normal.content_margin_left = h_pad
		normal.content_margin_right = h_pad
		normal.content_margin_top = 4
		normal.content_margin_bottom = 4

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.08)

	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)


func _apply_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0
	ctrl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	ctrl.grow_vertical = Control.GROW_DIRECTION_BOTH


func _save_lobby_inputs(p_name: String, ws_url: String, room: String) -> void:
	if _web_mode_override != -1 or DisplayServer.get_name() == "headless":
		return
	var cfg := ConfigFile.new()
	cfg.load(LOBBY_SETTINGS_PATH)
	for kv: Array in [["player_name", p_name], ["ws_url", ws_url], ["room_code", room]]:
		var k: String = str(kv[0])
		var v: String = str(kv[1]).strip_edges()
		if v.is_empty():
			continue
		cfg.set_value(LOBBY_SETTINGS_SECTION, k, v)
		if OS.has_feature("web"):
			JavaScriptBridge.eval("try{localStorage.setItem(%s,%s);}catch(e){}" % [JSON.stringify("cc3v3_" + k), JSON.stringify(v)], true)
	cfg.save(LOBBY_SETTINGS_PATH)


func _read_web_value(s_key: String, q_key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var js: String = "(function(){try{var p=new URLSearchParams(window.location.search);var q=p.get(%s);if(q)return String(q);var s=localStorage.getItem(%s);return s?String(s):'';}catch(e){return '';}})()" % [JSON.stringify(q_key), JSON.stringify(s_key)]
	var val: Variant = JavaScriptBridge.eval(js, true)
	var txt: String = "" if val == null else str(val).strip_edges()
	return "" if txt == "null" else txt


func _restore_saved_lobby_inputs() -> void:
	if _web_mode_override != -1 or DisplayServer.get_name() == "headless":
		return
	var search_str: String = ""
	var page_proto: String = ""
	if is_web_platform():
		var raw_search: Variant = JavaScriptBridge.eval("window.location.search", true)
		search_str = "" if raw_search == null or str(raw_search) == "null" else str(raw_search)
		var raw_proto: Variant = JavaScriptBridge.eval("window.location.protocol", true)
		page_proto = "" if raw_proto == null or str(raw_proto) == "null" else str(raw_proto)
	var cfg := ConfigFile.new()
	var ok: bool = (cfg.load(LOBBY_SETTINGS_PATH) == OK)

	var saved_name: String = _read_web_value("cc3v3_player_name", "name")
	if saved_name.is_empty() and ok:
		saved_name = str(cfg.get_value(LOBBY_SETTINGS_SECTION, "player_name", "")).strip_edges()
	if not saved_name.is_empty() and _name_input != null:
		_name_input.text = saved_name

	var saved_ws: String = _read_web_value("cc3v3_ws_url", "ws")
	if saved_ws.is_empty() and ok:
		saved_ws = str(cfg.get_value(LOBBY_SETTINGS_SECTION, "ws_url", "")).strip_edges()
	if _ws_url_input != null:
		_ws_url_input.text = resolve_default_ws_url(search_str, saved_ws, page_proto)

	var saved_room: String = _read_web_value("cc3v3_room_code", "room")
	if saved_room.is_empty() and ok:
		saved_room = str(cfg.get_value(LOBBY_SETTINGS_SECTION, "room_code", "")).strip_edges()
	if _room_code_input != null:
		var target_url: String = _ws_url_input.text if _ws_url_input != null else NetworkManager.DEFAULT_PRODUCTION_WSS_URL
		_room_code_input.text = sanitize_saved_room_code(saved_room, target_url)
