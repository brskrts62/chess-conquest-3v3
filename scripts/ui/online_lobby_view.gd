class_name OnlineLobbyView
extends Control
## Web-First Desktop 2-Column Online Lobby for LoreConquest (Obsidyen & Antik Altın).
## Features a live 3D board backdrop, slim top bar, Left Room/Settings card,
## Right Alpha vs Bravo Roster card, and an optional Server Settings modal.

signal back_requested
signal start_online_match_requested
signal rules_requested
signal settings_requested

enum LobbyEntryMode {
	PUBLIC = 0,
	PRIVATE = 1,
}

const GameTypes = preload("res://scripts/core/game_types.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")
const LOBBY_SETTINGS_PATH: String = "user://settings.cfg"
const LOBBY_SETTINGS_SECTION: String = "online_lobby"
const DEFAULT_WEB_INVITE_BASE_URL: String = "https://loreconquest.com/"
const INVITE_COPIED_FEEDBACK_SECONDS: float = 2.0

const ROLE_DEFS: Array[Dictionary] = [
	{"role": GameTypes.PieceRole.KNIGHT, "code": "N", "name_key": "DOCTRINE_TACTICIAN_NAME"},
	{"role": GameTypes.PieceRole.BISHOP, "code": "B", "name_key": "DOCTRINE_ANALYST_NAME"},
	{"role": GameTypes.PieceRole.ROOK, "code": "R", "name_key": "DOCTRINE_STRATEGIST_NAME"},
	{"role": GameTypes.PieceRole.QUEEN, "code": "Q", "name_key": "DOCTRINE_CHAMPION_NAME"},
	{"role": GameTypes.PieceRole.PAWN, "code": "P", "name_key": "DOCTRINE_OPPORTUNIST_NAME"},
]

var _network_manager: NetworkManager = null
var _is_connected_view: bool = false
var _is_connecting: bool = false
var _selected_transport_mode: int = NetworkManager.TransportMode.WEBSOCKET
var _room_entry_mode: int = LobbyEntryMode.PUBLIC
var _web_mode_override: int = -1
var _status_key: String = "LOBBY_STATUS_IDLE"
var _status_args: Array = []

var _backdrop_3d: BoardView3D
var _outer_scroll: ScrollContainer
var _root_margin: MarginContainer
var _studio_center: CenterContainer
var _studio_shell: VBoxContainer
var _top_bar: PanelContainer
var _lobby_columns: BoxContainer
var _connect_card: PanelContainer
var _roster_card: PanelContainer

var _back_button: Button
var _title_label: Label
var _theme_button: Button
var _lang_button: Button
var _howto_button: Button
var _server_settings_button: Button
var _settings_drawer_button: Button
var _conn_dot: ColorRect
var _conn_short_label: Label
var _embedded_portal: bool = false
var _status_label: Label
var _open_private_room_button: Button

# Connection / Room Entry Controls
var _public_lobby_mode_button: Button
var _private_room_mode_button: Button
var _room_mode_hint_label: Label
var _name_label: Label
var _name_input: LineEdit
var _name_edit_button: Button
var _room_code_label: Label
var _room_code_input: LineEdit
var _room_code_edit_button: Button
var _join_button: Button
var _cancel_connect_button: Button
var _leave_button: Button

# Optional Server Settings Modal Controls
var _server_settings_overlay: Control
var _server_settings_panel: PanelContainer
var _server_settings_title_label: Label
var _server_settings_close_button: Button
var _transport_label: Label
var _enet_mode_button: Button
var _ws_mode_button: Button
var _enet_net_row: HBoxContainer
var _ip_label: Label
var _ip_input: LineEdit
var _port_label: Label
var _port_input: LineEdit
var _ws_fields_vbox: VBoxContainer
var _ws_url_label: Label
var _ws_url_input: LineEdit
var _ws_url_edit_button: Button
var _host_button: Button

# Room & Roster Section
var _room_vbox: VBoxContainer
var _teams_grid: BoxContainer
var _room_code_input_row: HBoxContainer
var _room_code_bar: VBoxContainer
var _room_code_display_label: Label
var _invite_actions_row: HBoxContainer
var _copy_room_code_button: Button
var _copy_invite_link_button: Button
var _copy_invite_message_button: Button
var _invite_copied_feedback_remaining: float = 0.0
var _invite_msg_copied_feedback_remaining: float = 0.0
var _seat_invite_copied_remaining: Dictionary = {}
var _room_info_label: Label
var _alpha_header_label: Label
var _bravo_header_label: Label
var _team_cards: Array[PanelContainer] = []
var _seat_row_panels: Dictionary = {}
var _seat_labels: Dictionary = {}
var _seat_buttons: Dictionary = {}
var _seat_action_buttons: Dictionary = {}
var _preview_seats: Dictionary = {}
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
var _selected_format_preset: int = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
var _settings_panel: PanelContainer
var _settings_title_label: Label
var _settings_readonly_label: Label
var _bot_diff_label: Label
var _match_len_label: Label
var _timer_preset_label: Label
var _q_mix_label: Label
var _bot_diff_buttons: Dictionary = {}
var _match_len_buttons: Dictionary = {}
var _timer_preset_buttons: Dictionary = {}
var _q_mix_buttons: Dictionary = {}
var _start_match_button: Button
var _waiting_host_label: Label


func _ready() -> void:
	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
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


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and _backdrop_3d != null:
		_backdrop_3d.set_render_active(is_visible_in_tree())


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
	_selected_format_preset = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
	_room_entry_mode = LobbyEntryMode.PRIVATE if entry_mode == LobbyEntryMode.PRIVATE else LobbyEntryMode.PUBLIC
	_invite_copied_feedback_remaining = 0.0
	_invite_msg_copied_feedback_remaining = 0.0
	_seat_invite_copied_remaining.clear()
	_preview_seats = _build_idle_preview_seats()
	if _join_button != null:
		_join_button.disabled = false
	if _cancel_connect_button != null:
		_cancel_connect_button.visible = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	if _server_settings_overlay != null:
		_server_settings_overlay.visible = false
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
	if _cancel_connect_button != null:
		_cancel_connect_button.visible = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	if _server_settings_overlay != null:
		_server_settings_overlay.visible = false
	_update_view_mode()
	refresh_texts()


func set_embedded_portal(enabled: bool) -> void:
	_embedded_portal = enabled
	if _top_bar != null:
		var sb := _top_bar.get_theme_stylebox("panel") as StyleBoxFlat
		if sb != null:
			sb.content_margin_left = 124 if _embedded_portal else 20


func get_room_entry_mode() -> int:
	return _room_entry_mode


func get_player_name() -> String:
	return _name_input.text.strip_edges() if _name_input != null else ""


func set_player_name(raw_name: String) -> void:
	var clean: String = raw_name.strip_edges().substr(0, 24)
	if clean.is_empty():
		return
	if _name_input != null:
		_name_input.text = clean
	var ws_val: String = _ws_url_input.text.strip_edges() if _ws_url_input != null else NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	var room_val: String = _room_code_input.text.strip_edges() if _room_code_input != null else NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	_save_lobby_inputs(clean, ws_val, room_val)


func is_server_settings_open() -> bool:
	return _server_settings_overlay != null and _server_settings_overlay.visible


func open_server_settings() -> void:
	if _server_settings_overlay != null:
		_server_settings_overlay.visible = true


func close_server_settings() -> void:
	if _server_settings_overlay != null:
		_server_settings_overlay.visible = false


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
	var tab_req: String = str(parsed.get("tab", ""))
	if bool(parsed.get("has_invite", false)):
		_selected_transport_mode = NetworkManager.TransportMode.WEBSOCKET
		var invited_code: String = str(parsed.get("room_code", ""))
		if tab_req == "private":
			_room_entry_mode = LobbyEntryMode.PRIVATE
		elif tab_req == "public":
			_room_entry_mode = LobbyEntryMode.PUBLIC
		else:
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
	elif tab_req == "private":
		_selected_transport_mode = NetworkManager.TransportMode.WEBSOCKET
		_room_entry_mode = LobbyEntryMode.PRIVATE
		if _room_code_input != null and not NetworkManager.is_private_room_code(_room_code_input.text):
			_room_code_input.text = NetworkManager.generate_private_room_code()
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
		_selected_transport_mode = NetworkManager.TransportMode.WEBSOCKET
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
	if _settings_drawer_button != null:
		var set_txt: String = tr("SETTINGS_TITLE")
		_settings_drawer_button.text = set_txt if set_txt != "SETTINGS_TITLE" else "Ayarlar"
	if _conn_dot != null:
		_conn_dot.color = UiStyle.SUCCESS if _is_connected_view else (UiStyle.ACCENT_GOLD if _is_connecting else UiStyle.TEXT_MUTED)
	if _conn_short_label != null:
		var ck: String = "LOBBY_CONN_CONNECTED" if _is_connected_view else ("LOBBY_CONN_CONNECTING" if _is_connecting else "LOBBY_CONN_READY")
		_conn_short_label.text = tr(ck)
	if _server_settings_button != null:
		_server_settings_button.text = tr("LOBBY_BTN_SERVER_SETTINGS")
	if _server_settings_title_label != null:
		_server_settings_title_label.text = tr("LOBBY_SERVER_SETTINGS_TITLE")
	if _server_settings_close_button != null:
		_server_settings_close_button.text = tr("UI_BTN_CLOSE")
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
	_ip_label.text = tr("LOBBY_IP_LABEL")
	_port_label.text = tr("LOBBY_PORT_LABEL")
	_ws_url_label.text = tr("LOBBY_WS_URL_LABEL")
	_ws_url_input.placeholder_text = tr("LOBBY_WS_URL_PLACEHOLDER")
	_room_code_label.text = tr("LOBBY_ROOM_CODE_LABEL")
	_room_code_input.placeholder_text = tr("LOBBY_ROOM_CODE_PLACEHOLDER")
	_copy_room_code_button.text = tr("LOBBY_BTN_COPY_CODE")
	if _copy_invite_link_button != null:
		_copy_invite_link_button.text = tr("LOBBY_BTN_COPIED" if _invite_copied_feedback_remaining > 0.0 else "LOBBY_BTN_COPY_INVITE")
	if _copy_invite_message_button != null:
		_copy_invite_message_button.text = tr("LOBBY_BTN_COPIED" if _invite_msg_copied_feedback_remaining > 0.0 else "LOBBY_BTN_COPY_INVITE_MSG")
	_host_button.text = tr("LOBBY_BTN_HOST")
	_join_button.text = tr("LOBBY_BTN_JOIN")
	if _cancel_connect_button != null:
		_cancel_connect_button.text = tr("UI_BTN_CANCEL")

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
			btn.text = "%s - %s" % [str(def["code"]), tr(str(def["name_key"]))]

	_refresh_settings_texts()
	_refresh_status_label()
	if _network_manager != null:
		_render_lobby_snapshot(_network_manager.get_lobby_snapshot())
	else:
		_render_lobby_snapshot({})


func _build_ui() -> void:
	# Hidden legacy web edit buttons (never added to UI, kept for API safety)
	_name_edit_button = Button.new()
	_name_edit_button.visible = false
	_ws_url_edit_button = Button.new()
	_ws_url_edit_button.visible = false
	_room_code_edit_button = Button.new()
	_room_code_edit_button.visible = false

	# Layer 0: Obsidian canvas + live 3D backdrop + dark translucent scrim
	var bg := ColorRect.new()
	bg.color = UiStyle.BG_CANVAS
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_apply_full_rect(bg)

	_backdrop_3d = BoardView3D.new()
	_backdrop_3d.name = "LobbyBackdrop3D"
	add_child(_backdrop_3d)
	_apply_full_rect(_backdrop_3d)
	_backdrop_3d.set_menu_backdrop_mode(true)

	var scrim := ColorRect.new()
	scrim.color = Color(0.043, 0.051, 0.067, 0.72)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	_apply_full_rect(scrim)

	# Root Vertical Shell: Slim Top Bar + 2-Column Body
	var shell_vbox := VBoxContainer.new()
	shell_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shell_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell_vbox.add_theme_constant_override("separation", 0)
	add_child(shell_vbox)
	_apply_full_rect(shell_vbox)

	# 1. Slim Top Bar (46px, Docked)
	_top_bar = PanelContainer.new()
	_top_bar.custom_minimum_size = Vector2(0, 46)
	_top_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_bar.add_theme_stylebox_override("panel", UiStyle.make_docked_bar(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, 20, 6))
	shell_vbox.add_child(_top_bar)

	var header_row := HBoxContainer.new()
	header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_theme_constant_override("separation", 10)
	_top_bar.add_child(header_row)

	_back_button = Button.new()
	_back_button.custom_minimum_size = Vector2(0, 32)
	_back_button.clip_text = false
	_back_button.add_theme_font_size_override("font_size", 14)
	UiStyle.style_ghost_button(_back_button, UiStyle.RADIUS_SM, 10, 4)
	_back_button.pressed.connect(_on_back_pressed)
	header_row.add_child(_back_button)

	var left_spacer := Control.new()
	left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(left_spacer)

	# Centered Mode Tabs (Genel Lobi | Özel Oda)
	var tabs_box := HBoxContainer.new()
	tabs_box.add_theme_constant_override("separation", 6)
	header_row.add_child(tabs_box)

	_public_lobby_mode_button = Button.new()
	_public_lobby_mode_button.custom_minimum_size = Vector2(0, 32)
	_public_lobby_mode_button.clip_text = false
	_public_lobby_mode_button.add_theme_font_size_override("font_size", 14)
	_public_lobby_mode_button.pressed.connect(func() -> void: _set_room_entry_mode(LobbyEntryMode.PUBLIC))
	tabs_box.add_child(_public_lobby_mode_button)

	_private_room_mode_button = Button.new()
	_private_room_mode_button.custom_minimum_size = Vector2(0, 32)
	_private_room_mode_button.clip_text = false
	_private_room_mode_button.add_theme_font_size_override("font_size", 14)
	_private_room_mode_button.pressed.connect(func() -> void: _set_room_entry_mode(LobbyEntryMode.PRIVATE))
	tabs_box.add_child(_private_room_mode_button)

	var right_spacer := Control.new()
	right_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_row.add_child(right_spacer)

	var conn_chip := HBoxContainer.new()
	conn_chip.add_theme_constant_override("separation", 6)
	conn_chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header_row.add_child(conn_chip)

	_conn_dot = ColorRect.new()
	_conn_dot.custom_minimum_size = Vector2(8, 8)
	_conn_dot.color = UiStyle.ACCENT_GOLD
	_conn_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	conn_chip.add_child(_conn_dot)

	_conn_short_label = Label.new()
	_conn_short_label.text = "Online"
	_conn_short_label.add_theme_font_size_override("font_size", 11)
	_conn_short_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	conn_chip.add_child(_conn_short_label)

	_settings_drawer_button = Button.new()
	_settings_drawer_button.name = "LobbySettingsButton"
	_settings_drawer_button.custom_minimum_size = Vector2(0, 32)
	_settings_drawer_button.clip_text = false
	_settings_drawer_button.icon = UiStyle.get_icon("settings")
	_settings_drawer_button.expand_icon = true
	_settings_drawer_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_secondary_button(_settings_drawer_button, UiStyle.RADIUS_SM, 10, 4)
	_settings_drawer_button.pressed.connect(func() -> void: settings_requested.emit())
	header_row.add_child(_settings_drawer_button)

	# Legacy scattered buttons kept hidden (unified into SettingsDrawer)
	_theme_button = Button.new()
	_theme_button.visible = false
	_theme_button.pressed.connect(_on_theme_cycle_pressed)
	header_row.add_child(_theme_button)

	_lang_button = Button.new()
	_lang_button.visible = false
	_lang_button.pressed.connect(_on_lang_cycle_pressed)
	header_row.add_child(_lang_button)

	_howto_button = Button.new()
	_howto_button.visible = false
	_howto_button.pressed.connect(func() -> void: rules_requested.emit())
	header_row.add_child(_howto_button)

	_server_settings_button = Button.new()
	_server_settings_button.visible = false
	_server_settings_button.pressed.connect(open_server_settings)
	header_row.add_child(_server_settings_button)

	# 2. Body Area (2-column landscape, 1-column portrait scroll)
	_outer_scroll = ScrollContainer.new()
	_outer_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_outer_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_outer_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_outer_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	shell_vbox.add_child(_outer_scroll)

	_root_margin = MarginContainer.new()
	_root_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_theme_constant_override("margin_left", 20)
	_root_margin.add_theme_constant_override("margin_right", 20)
	_root_margin.add_theme_constant_override("margin_top", 14)
	_root_margin.add_theme_constant_override("margin_bottom", 14)
	_outer_scroll.add_child(_root_margin)

	_studio_center = CenterContainer.new()
	_studio_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_child(_studio_center)

	_studio_shell = VBoxContainer.new()
	_studio_shell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_studio_shell.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_studio_shell.add_theme_constant_override("separation", 10)
	_studio_center.add_child(_studio_shell)

	_lobby_columns = BoxContainer.new()
	_lobby_columns.vertical = false
	_lobby_columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lobby_columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_lobby_columns.add_theme_constant_override("separation", 16)
	_studio_shell.add_child(_lobby_columns)

	# --- LEFT CARD: Room Setup / Join / Settings (~39% width) ---
	_connect_card = PanelContainer.new()
	_connect_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_connect_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_connect_card.size_flags_stretch_ratio = 0.39
	UiStyle.apply_crafted_panel(_connect_card, UiStyle.BORDER_GOLD, UiStyle.RADIUS_MD, 16, 14, true)
	_lobby_columns.add_child(_connect_card)

	var c_vbox := VBoxContainer.new()
	c_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_vbox.add_theme_constant_override("separation", 10)
	_connect_card.add_child(c_vbox)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	c_vbox.add_child(title_row)

	_title_label = Label.new()
	_title_label.add_theme_font_size_override("font_size", 20)
	_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_title_label, false)
	title_row.add_child(_title_label)

	_leave_button = Button.new()
	_leave_button.custom_minimum_size = Vector2(0, 32)
	_leave_button.clip_text = false
	_leave_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_danger_button(_leave_button, UiStyle.RADIUS_SM, 10, 4)
	_leave_button.visible = false
	_leave_button.pressed.connect(_on_leave_pressed)
	title_row.add_child(_leave_button)

	_room_mode_hint_label = Label.new()
	_room_mode_hint_label.add_theme_font_size_override("font_size", 12)
	_room_mode_hint_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_room_mode_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_vbox.add_child(_room_mode_hint_label)

	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 8)
	c_vbox.add_child(status_row)

	_status_label = Label.new()
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_row.add_child(_status_label)

	_open_private_room_button = Button.new()
	_open_private_room_button.custom_minimum_size = Vector2(0, 32)
	_open_private_room_button.clip_text = false
	_open_private_room_button.add_theme_font_size_override("font_size", 12)
	UiStyle.style_secondary_button(_open_private_room_button, UiStyle.RADIUS_SM, 10, 4)
	_open_private_room_button.pressed.connect(_on_open_private_room_fallback_pressed)
	_open_private_room_button.visible = false
	status_row.add_child(_open_private_room_button)

	# Player Name
	_name_label = Label.new()
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	c_vbox.add_child(_name_label)

	_name_input = LineEdit.new()
	_name_input.text = "Player"
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 38)
	_name_input.add_theme_font_size_override("font_size", 15)
	UiStyle.style_line_edit(_name_input)
	c_vbox.add_child(_name_input)

	# Room Code Input (shown while disconnected; replaced by single display label when connected)
	_room_code_label = Label.new()
	_room_code_label.add_theme_font_size_override("font_size", 13)
	_room_code_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	c_vbox.add_child(_room_code_label)

	_room_code_input_row = HBoxContainer.new()
	_room_code_input_row.add_theme_constant_override("separation", 8)
	c_vbox.add_child(_room_code_input_row)

	_room_code_input = LineEdit.new()
	_room_code_input.text = NetworkManager.DEFAULT_PRODUCTION_ROOM_CODE
	_room_code_input.max_length = NetworkManager.ROOM_CODE_LENGTH
	_room_code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_code_input.custom_minimum_size = Vector2(0, 36)
	_room_code_input.add_theme_font_size_override("font_size", 15)
	UiStyle.style_line_edit(_room_code_input)
	_room_code_input.text_changed.connect(_on_room_code_text_changed)
	_room_code_input_row.add_child(_room_code_input)

	# Connected Room Single Display Label (replaces editable Room Code input when connected)
	_room_code_bar = VBoxContainer.new()
	_room_code_bar.add_theme_constant_override("separation", 4)
	_room_code_bar.visible = false
	c_vbox.add_child(_room_code_bar)

	_room_code_display_label = Label.new()
	_room_code_display_label.add_theme_font_size_override("font_size", 14)
	_room_code_display_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_room_code_display_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_code_bar.add_child(_room_code_display_label)

	# Single Compact Horizontal Share/Invite Row: Invite Link | Copy Code | Invite Message
	_invite_actions_row = HBoxContainer.new()
	_invite_actions_row.add_theme_constant_override("separation", 6)
	c_vbox.add_child(_invite_actions_row)

	_copy_invite_link_button = Button.new()
	_copy_invite_link_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_invite_link_button.custom_minimum_size = Vector2(0, 30)
	_copy_invite_link_button.clip_text = false
	_copy_invite_link_button.add_theme_font_size_override("font_size", 12)
	UiStyle.style_secondary_button(_copy_invite_link_button, UiStyle.RADIUS_SM, 8, 3)
	_copy_invite_link_button.pressed.connect(_on_copy_invite_link_pressed)
	_invite_actions_row.add_child(_copy_invite_link_button)

	_copy_room_code_button = Button.new()
	_copy_room_code_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_room_code_button.custom_minimum_size = Vector2(0, 30)
	_copy_room_code_button.clip_text = false
	_copy_room_code_button.add_theme_font_size_override("font_size", 12)
	UiStyle.style_secondary_button(_copy_room_code_button, UiStyle.RADIUS_SM, 8, 3)
	_copy_room_code_button.pressed.connect(_on_copy_room_code_pressed)
	_invite_actions_row.add_child(_copy_room_code_button)

	_copy_invite_message_button = Button.new()
	_copy_invite_message_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_copy_invite_message_button.custom_minimum_size = Vector2(0, 30)
	_copy_invite_message_button.clip_text = false
	_copy_invite_message_button.add_theme_font_size_override("font_size", 12)
	UiStyle.style_secondary_button(_copy_invite_message_button, UiStyle.RADIUS_SM, 8, 3)
	_copy_invite_message_button.pressed.connect(_on_copy_invite_message_pressed)
	_invite_actions_row.add_child(_copy_invite_message_button)

	# Format & Match Settings Panel
	_build_room_settings_panel(c_vbox)

	var left_spacer_v := Control.new()
	left_spacer_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_spacer_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_vbox.add_child(left_spacer_v)

	# Primary Join + Cancel Row
	var join_row := HBoxContainer.new()
	join_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_row.add_theme_constant_override("separation", 8)
	c_vbox.add_child(join_row)

	_join_button = Button.new()
	_join_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_join_button.custom_minimum_size = Vector2(0, 44)
	_join_button.clip_text = false
	_join_button.add_theme_font_size_override("font_size", 16)
	UiStyle.style_primary_button(_join_button, 5, 16, 8)
	_join_button.pressed.connect(_on_join_pressed)
	join_row.add_child(_join_button)

	_cancel_connect_button = Button.new()
	_cancel_connect_button.custom_minimum_size = Vector2(110, 44)
	_cancel_connect_button.clip_text = false
	_cancel_connect_button.add_theme_font_size_override("font_size", 14)
	UiStyle.style_danger_button(_cancel_connect_button, 5, 14, 8)
	_cancel_connect_button.visible = false
	_cancel_connect_button.pressed.connect(_on_cancel_connect_pressed)
	join_row.add_child(_cancel_connect_button)

	# --- RIGHT CARD: Alpha vs Bravo Team Roster & Start Match (~61% width) ---
	_roster_card = PanelContainer.new()
	_roster_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_roster_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_roster_card.size_flags_stretch_ratio = 0.61
	UiStyle.apply_crafted_panel(_roster_card, UiStyle.BORDER_GOLD, UiStyle.RADIUS_MD, 16, 14, true)
	_lobby_columns.add_child(_roster_card)

	_room_vbox = VBoxContainer.new()
	_room_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room_vbox.add_theme_constant_override("separation", 12)
	_roster_card.add_child(_room_vbox)

	var room_top := HBoxContainer.new()
	room_top.add_theme_constant_override("separation", 10)
	_room_vbox.add_child(room_top)

	_room_info_label = Label.new()
	_room_info_label.add_theme_font_size_override("font_size", 15)
	_room_info_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_room_info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	room_top.add_child(_room_info_label)

	_fill_bots_button = Button.new()
	_fill_bots_button.custom_minimum_size = Vector2(0, 32)
	_fill_bots_button.clip_text = false
	_fill_bots_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_secondary_button(_fill_bots_button, UiStyle.RADIUS_SM, 10, 4)
	_fill_bots_button.pressed.connect(_on_fill_bots_pressed)
	room_top.add_child(_fill_bots_button)

	# Side-by-side Alpha vs Bravo Team Cards
	_teams_grid = BoxContainer.new()
	_teams_grid.vertical = false
	_teams_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_teams_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_teams_grid.add_theme_constant_override("separation", 12)
	_room_vbox.add_child(_teams_grid)

	_alpha_header_label = _build_team_card(_teams_grid, GameTypes.Team.ALPHA, UiStyle.TEAM_ALPHA)
	_bravo_header_label = _build_team_card(_teams_grid, GameTypes.Team.BRAVO, UiStyle.TEAM_BRAVO)

	# Team Switch + 5-Role Picker
	var role_hdr_row := HBoxContainer.new()
	role_hdr_row.add_theme_constant_override("separation", 10)
	_room_vbox.add_child(role_hdr_row)

	_role_pick_label = Label.new()
	_role_pick_label.add_theme_font_size_override("font_size", 13)
	_role_pick_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_role_pick_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	role_hdr_row.add_child(_role_pick_label)

	_switch_team_button = Button.new()
	_switch_team_button.custom_minimum_size = Vector2(0, 34)
	_switch_team_button.clip_text = false
	_switch_team_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_secondary_button(_switch_team_button, UiStyle.RADIUS_SM, 12, 4)
	_switch_team_button.pressed.connect(_on_switch_team_pressed)
	role_hdr_row.add_child(_switch_team_button)

	var role_row := HBoxContainer.new()
	role_row.add_theme_constant_override("separation", 6)
	_room_vbox.add_child(role_row)

	for def: Dictionary in ROLE_DEFS:
		var role_id: int = int(def["role"])
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.clip_text = false
		btn.icon = UiStyle.get_piece_icon(role_id)
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 16)
		btn.add_theme_font_size_override("font_size", 13)
		UiStyle.style_chip_button(btn, false, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 6)
		btn.pressed.connect(func() -> void: _on_role_selected(role_id))
		role_row.add_child(btn)
		_role_buttons[role_id] = btn

	# Bottom Start Match Row
	var start_row := HBoxContainer.new()
	start_row.add_theme_constant_override("separation", 12)
	_room_vbox.add_child(start_row)

	_start_validation_label = Label.new()
	_start_validation_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_validation_label.add_theme_font_size_override("font_size", 13)
	_start_validation_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_start_validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_start_validation_label.visible = false
	start_row.add_child(_start_validation_label)

	_waiting_host_label = Label.new()
	_waiting_host_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_waiting_host_label.add_theme_font_size_override("font_size", 14)
	_waiting_host_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_waiting_host_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waiting_host_label.visible = false
	start_row.add_child(_waiting_host_label)

	_start_match_button = Button.new()
	_start_match_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_start_match_button.custom_minimum_size = Vector2(220, 44)
	_start_match_button.clip_text = false
	_start_match_button.add_theme_font_size_override("font_size", 16)
	UiStyle.style_primary_button(_start_match_button, 5, 16, 8)
	_start_match_button.pressed.connect(func() -> void: start_online_match_requested.emit())
	start_row.add_child(_start_match_button)

	# 3. Optional Server Settings Modal (hidden by default)
	_build_server_settings_modal()


func _build_server_settings_modal() -> void:
	_server_settings_overlay = Control.new()
	_server_settings_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_server_settings_overlay.visible = false
	add_child(_server_settings_overlay)
	_apply_full_rect(_server_settings_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.04, 0.035, 0.82)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_server_settings_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	_server_settings_overlay.add_child(center)
	_apply_full_rect(center)

	_server_settings_panel = PanelContainer.new()
	_server_settings_panel.custom_minimum_size = Vector2(460, 0)
	_server_settings_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_MD, 1, 22, 18))
	center.add_child(_server_settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_server_settings_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	_server_settings_title_label = Label.new()
	_server_settings_title_label.add_theme_font_size_override("font_size", 18)
	_server_settings_title_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_server_settings_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_server_settings_title_label)

	_server_settings_close_button = Button.new()
	_server_settings_close_button.custom_minimum_size = Vector2(0, 32)
	_server_settings_close_button.clip_text = false
	_server_settings_close_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_ghost_button(_server_settings_close_button, UiStyle.RADIUS_SM, 10, 4)
	_server_settings_close_button.pressed.connect(close_server_settings)
	hdr.add_child(_server_settings_close_button)

	_transport_label = Label.new()
	_transport_label.add_theme_font_size_override("font_size", 13)
	_transport_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_transport_label)

	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	vbox.add_child(mode_row)

	_enet_mode_button = Button.new()
	_enet_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enet_mode_button.custom_minimum_size = Vector2(0, 38)
	_enet_mode_button.clip_text = false
	_enet_mode_button.add_theme_font_size_override("font_size", 14)
	_enet_mode_button.pressed.connect(func() -> void: _set_transport_mode(NetworkManager.TransportMode.ENET))
	mode_row.add_child(_enet_mode_button)

	_ws_mode_button = Button.new()
	_ws_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ws_mode_button.custom_minimum_size = Vector2(0, 38)
	_ws_mode_button.clip_text = false
	_ws_mode_button.add_theme_font_size_override("font_size", 14)
	_ws_mode_button.pressed.connect(func() -> void: _set_transport_mode(NetworkManager.TransportMode.WEBSOCKET))
	mode_row.add_child(_ws_mode_button)

	_enet_net_row = HBoxContainer.new()
	_enet_net_row.add_theme_constant_override("separation", 10)
	vbox.add_child(_enet_net_row)

	var ip_vbox := VBoxContainer.new()
	ip_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_vbox.size_flags_stretch_ratio = 2.0
	ip_vbox.add_theme_constant_override("separation", 4)
	_enet_net_row.add_child(ip_vbox)

	_ip_label = Label.new()
	_ip_label.add_theme_font_size_override("font_size", 13)
	_ip_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	ip_vbox.add_child(_ip_label)

	_ip_input = LineEdit.new()
	_ip_input.text = NetworkManager.DEFAULT_HOST
	_ip_input.custom_minimum_size = Vector2(0, 38)
	_ip_input.add_theme_font_size_override("font_size", 14)
	UiStyle.style_line_edit(_ip_input)
	ip_vbox.add_child(_ip_input)

	var port_vbox := VBoxContainer.new()
	port_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	port_vbox.size_flags_stretch_ratio = 1.0
	port_vbox.add_theme_constant_override("separation", 4)
	_enet_net_row.add_child(port_vbox)

	_port_label = Label.new()
	_port_label.add_theme_font_size_override("font_size", 13)
	_port_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	port_vbox.add_child(_port_label)

	_port_input = LineEdit.new()
	_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_port_input.custom_minimum_size = Vector2(0, 38)
	_port_input.add_theme_font_size_override("font_size", 14)
	UiStyle.style_line_edit(_port_input)
	port_vbox.add_child(_port_input)

	_ws_fields_vbox = VBoxContainer.new()
	_ws_fields_vbox.add_theme_constant_override("separation", 6)
	vbox.add_child(_ws_fields_vbox)

	_ws_url_label = Label.new()
	_ws_url_label.add_theme_font_size_override("font_size", 13)
	_ws_url_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_ws_fields_vbox.add_child(_ws_url_label)

	_ws_url_input = LineEdit.new()
	_ws_url_input.text = NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	_ws_url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ws_url_input.custom_minimum_size = Vector2(0, 38)
	_ws_url_input.add_theme_font_size_override("font_size", 14)
	UiStyle.style_line_edit(_ws_url_input)
	_ws_fields_vbox.add_child(_ws_url_input)

	_host_button = Button.new()
	_host_button.custom_minimum_size = Vector2(0, 40)
	_host_button.clip_text = false
	_host_button.add_theme_font_size_override("font_size", 14)
	UiStyle.style_secondary_button(_host_button, UiStyle.RADIUS_SM, 12, 6)
	_host_button.pressed.connect(_on_host_pressed)
	vbox.add_child(_host_button)


func _build_team_card(parent: Control, team: int, accent: Color) -> Label:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := UiStyle.make_museum_modal_panel(12, 10, accent)
	sb.bg_color = UiStyle.BG_SURFACE_INSET
	sb.shadow_size = 0
	card.add_theme_stylebox_override("panel", sb)
	parent.add_child(card)
	_team_cards.append(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	card.add_child(vbox)

	var header := Label.new()
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", accent if team == GameTypes.Team.ALPHA else Color("#D8828B"))
	UiStyle.apply_display_font(header, true)
	vbox.add_child(header)

	var prefix: String = "alpha_" if team == GameTypes.Team.ALPHA else "bravo_"
	for i: int in range(GameTypes.MAX_TEAM_SIZE):
		var seat_id: String = "%s%d" % [prefix, i]
		var row_panel := PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_apply_panel_style(row_panel, UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE)
		vbox.add_child(row_panel)
		_seat_row_panels[seat_id] = row_panel

		var row_hbox := HBoxContainer.new()
		row_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_hbox.add_theme_constant_override("separation", 4)
		row_panel.add_child(row_hbox)

		var seat_btn := Button.new()
		seat_btn.flat = true
		seat_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		seat_btn.custom_minimum_size = Vector2(0, 26)
		seat_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		seat_btn.clip_text = true
		seat_btn.add_theme_font_size_override("font_size", 12)
		var captured_seat_id: String = seat_id
		seat_btn.pressed.connect(func() -> void: _on_seat_pressed(captured_seat_id))
		row_hbox.add_child(seat_btn)
		_seat_buttons[seat_id] = seat_btn
		_seat_labels[seat_id] = seat_btn

		var actions_hbox := HBoxContainer.new()
		actions_hbox.add_theme_constant_override("separation", 3)
		row_hbox.add_child(actions_hbox)

		var inv_btn := _create_seat_action_button()
		inv_btn.pressed.connect(func() -> void: _on_seat_invite_pressed(captured_seat_id))
		inv_btn.visible = false
		actions_hbox.add_child(inv_btn)

		var bot_btn := _create_seat_action_button()
		bot_btn.pressed.connect(func() -> void: _on_seat_mode_action_pressed(captured_seat_id, GameTypes.SEAT_MODE_BOT))
		actions_hbox.add_child(bot_btn)

		var open_btn := _create_seat_action_button()
		open_btn.pressed.connect(func() -> void: _on_seat_mode_action_pressed(captured_seat_id, GameTypes.SEAT_MODE_OPEN))
		actions_hbox.add_child(open_btn)

		var lock_btn := _create_seat_action_button()
		lock_btn.pressed.connect(func() -> void: _on_seat_lock_toggle_pressed(captured_seat_id))
		lock_btn.visible = true
		actions_hbox.add_child(lock_btn)

		_seat_action_buttons[seat_id] = {
			"invite": inv_btn,
			"bot": bot_btn,
			"open": open_btn,
			"lock": lock_btn,
		}

	return header


func _create_seat_action_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 22)
	btn.clip_text = false
	btn.add_theme_font_size_override("font_size", 11)
	UiStyle.style_secondary_button(btn, 3, 5, 1)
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
	var code: String = _network_manager.get_room_code() if _network_manager != null else ""
	if code.is_empty() and _room_code_input != null:
		code = NetworkManager.normalize_room_code(_room_code_input.text)
	if code.is_empty():
		return
	DisplayServer.clipboard_set(code)
	_set_status("LOBBY_STATUS_CODE_COPIED", [code])


static func build_invite_message(room_code: String, invite_url: String) -> String:
	var code: String = NetworkManager.normalize_room_code(room_code)
	return TranslationServer.translate("LOBBY_INVITE_MSG_FMT") % [code, invite_url]


func get_current_invite_url() -> String:
	var code: String = ""
	var ws_url: String = NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	if _network_manager != null and not _network_manager.get_room_code().is_empty():
		code = _network_manager.get_room_code()
		ws_url = _network_manager.get_ws_url()
	elif _room_code_input != null:
		code = NetworkManager.normalize_room_code(_room_code_input.text)
		if _ws_url_input != null and not _ws_url_input.text.strip_edges().is_empty():
			ws_url = _ws_url_input.text.strip_edges()
	if code.is_empty():
		return ""
	var base_url: String = DEFAULT_WEB_INVITE_BASE_URL
	if is_web_platform():
		var raw_base: Variant = JavaScriptBridge.eval("window.location.origin + window.location.pathname", true)
		var base_str: String = "" if raw_base == null else str(raw_base).strip_edges()
		if not base_str.is_empty() and base_str != "null":
			base_url = base_str
	return build_invite_url(base_url, code, ws_url)


func get_current_invite_message() -> String:
	var code: String = _network_manager.get_room_code() if _network_manager != null else ""
	if code.is_empty() and _room_code_input != null:
		code = NetworkManager.normalize_room_code(_room_code_input.text)
	var invite_url: String = get_current_invite_url()
	if code.is_empty() or invite_url.is_empty():
		return ""
	return build_invite_message(code, invite_url)


func _copy_text_to_clipboard(text: String) -> void:
	if text.is_empty():
		return
	if is_web_platform():
		JavaScriptBridge.eval(
			"(function(t){try{if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t).catch(function(){});}else{var ta=document.createElement('textarea');ta.value=t;ta.style.position='fixed';ta.style.opacity='0';document.body.appendChild(ta);ta.select();document.execCommand('copy');document.body.removeChild(ta);}}catch(e){}})(%s)" % JSON.stringify(text),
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


func _on_seat_lock_toggle_pressed(seat_id: String) -> void:
	if not _is_connected_view:
		if _preview_seats.is_empty():
			_preview_seats = _build_idle_preview_seats()
		var p_seat: Dictionary = (_preview_seats.get(seat_id, {"peer_id": 0, "seat_mode": GameTypes.SEAT_MODE_OPEN, "locked": false}) as Dictionary).duplicate(true)
		var was_locked: bool = str(p_seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED or bool(p_seat.get("locked", false))
		var next_locked: bool = not was_locked
		p_seat["locked"] = next_locked
		p_seat["seat_mode"] = GameTypes.SEAT_MODE_LOCKED if next_locked else GameTypes.SEAT_MODE_OPEN
		_preview_seats[seat_id] = p_seat
		_render_lobby_snapshot({})
		return
	if _network_manager == null or not are_settings_editable():
		return
	var snap: Dictionary = _network_manager.get_lobby_snapshot()
	var seat: Dictionary = (snap.get("seats", {}) as Dictionary).get(seat_id, {})
	if int(seat.get("peer_id", 0)) > 0:
		return
	var is_locked: bool = str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED or bool(seat.get("locked", false))
	_network_manager.request_set_seat_mode(seat_id, GameTypes.SEAT_MODE_OPEN if is_locked else GameTypes.SEAT_MODE_LOCKED)


func _sync_preview_locked_seats_to_network() -> void:
	if not _is_connected_view or _network_manager == null or not are_settings_editable() or _preview_seats.is_empty():
		return
	var snap_seats: Dictionary = _network_manager.get_lobby_snapshot().get("seats", {})
	for seat_id: String in NetworkManager.SEAT_IDS:
		var p_seat: Dictionary = _preview_seats.get(seat_id, {})
		var wants_lock: bool = bool(p_seat.get("locked", false)) or str(p_seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED
		if not wants_lock:
			continue
		var s_seat: Dictionary = snap_seats.get(seat_id, {})
		if int(s_seat.get("peer_id", 0)) > 0:
			continue
		var already_locked: bool = bool(s_seat.get("locked", false)) or str(s_seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN)) == GameTypes.SEAT_MODE_LOCKED
		if not already_locked:
			_network_manager.request_set_seat_mode(seat_id, GameTypes.SEAT_MODE_LOCKED)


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
			_sync_preview_locked_seats_to_network()
			close_server_settings()
			_set_status("LOBBY_STATUS_WS_HOSTING", [_network_manager.get_room_code()])
			_update_view_mode()
		return

	var port: int = _parse_port(_port_input.text)
	if port <= 0:
		_set_status("ERR_INVALID_PORT", [])
		return
	var err: Error = _network_manager.host_game(port, p_name, _get_active_locale())
	if err == OK:
		_is_connected_view = true
		_sync_preview_locked_seats_to_network()
		close_server_settings()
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
		_set_status("LOBBY_STATUS_WS_CONNECTING", [code])
		var join_err: Error = _network_manager.join_websocket_game(raw_url, code, p_name, _get_active_locale())
		if join_err == OK:
			_is_connecting = true
			_update_view_mode()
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


func _on_cancel_connect_pressed() -> void:
	if _network_manager != null:
		_network_manager.cancel_pending_connection()
	_is_connecting = false
	if _join_button != null:
		_join_button.disabled = false
	_set_status("LOBBY_STATUS_CONNECT_CANCELLED", [])
	_update_view_mode()


func _on_leave_pressed() -> void:
	if _network_manager != null:
		_network_manager.leave_game()
	reset_to_idle(_room_entry_mode)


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
	if _cancel_connect_button != null:
		_cancel_connect_button.visible = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	if _network_manager != null and _network_manager.get_transport_mode() == NetworkManager.TransportMode.WEBSOCKET:
		_save_lobby_inputs(_name_input.text.strip_edges(), _network_manager.get_ws_url(), _network_manager.get_room_code())
		if is_host_flag:
			_set_status("LOBBY_STATUS_WS_HOSTING", [_network_manager.get_room_code()])
		else:
			_set_status("LOBBY_STATUS_WS_CONNECTED", [_network_manager.get_room_code()])
	else:
		if is_host_flag:
			_set_status("LOBBY_STATUS_HOSTING", [_network_manager.get_host_address(), _network_manager.get_host_port()])
		else:
			_set_status("LOBBY_STATUS_CONNECTED", [_network_manager.get_host_address(), _network_manager.get_host_port()])
	_update_view_mode()
	refresh_texts()
	if _network_manager != null and _network_manager.can_local_start_match():
		_network_manager.request_update_match_settings(_current_match_settings)
		_sync_preview_locked_seats_to_network()


func _on_connection_failed(reason_key: String) -> void:
	_is_connected_view = false
	_is_connecting = false
	_selected_format_preset = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
	if _join_button != null:
		_join_button.disabled = false
	if _cancel_connect_button != null:
		_cancel_connect_button.visible = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	_set_status(reason_key, [])
	_update_view_mode()


func _on_connection_lost(reason_key: String) -> void:
	_is_connected_view = false
	_is_connecting = false
	_selected_format_preset = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM
	if _join_button != null:
		_join_button.disabled = false
	if _cancel_connect_button != null:
		_cancel_connect_button.visible = false
	if _open_private_room_button != null:
		_open_private_room_button.visible = false
	_set_status(reason_key, [])
	_update_view_mode()


func _on_lobby_state_changed(snapshot: Dictionary) -> void:
	_render_lobby_snapshot(snapshot)


func _build_idle_preview_seats(_preset: int = GameTypes.LobbyFormatPreset.FORMAT_CUSTOM) -> Dictionary:
	var preview: Dictionary = {}
	for i: int in range(GameTypes.MAX_TEAM_SIZE):
		preview["alpha_%d" % i] = {"peer_id": 0, "seat_mode": GameTypes.SEAT_MODE_OPEN, "locked": false}
		preview["bravo_%d" % i] = {"peer_id": 0, "seat_mode": GameTypes.SEAT_MODE_OPEN, "locked": false}
	return preview


func _render_lobby_snapshot(snapshot: Dictionary) -> void:
	if _seat_labels.is_empty():
		return

	var local_peer_id: int = _network_manager.get_local_peer_id() if _network_manager != null else 0
	var local_role: int = _network_manager.get_local_role() if _network_manager != null else GameTypes.PieceRole.KNIGHT
	var is_owner: bool = are_settings_editable()
	var can_edit_lock: bool = is_owner if _is_connected_view else true
	var seats: Dictionary = {}
	var counts: Dictionary = {}
	if _is_connected_view:
		seats = snapshot.get("seats", {})
		for sid_sync: String in NetworkManager.SEAT_IDS:
			if seats.has(sid_sync):
				var ss: Dictionary = seats[sid_sync] as Dictionary
				var sm_sync: String = str(ss.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
				_preview_seats[sid_sync] = {
					"peer_id": int(ss.get("peer_id", 0)),
					"seat_mode": sm_sync,
					"locked": bool(ss.get("locked", sm_sync == GameTypes.SEAT_MODE_LOCKED)),
				}
		counts = _network_manager.get_active_participant_counts() if _network_manager != null else {"humans": 0, "bots": 0, "format_label": "0v0"}
	else:
		if _preview_seats.is_empty():
			_preview_seats = _build_idle_preview_seats()
		seats = _preview_seats
		counts = {"humans": 0, "bots": 0, "format_label": "1v1-5v5"}

	if _room_info_label != null:
		_room_info_label.text = tr("LOBBY_ROOM_INFO_DYNAMIC") % [
			int(counts.get("humans", 0)),
			int(counts.get("bots", 0)),
			str(counts.get("format_label", "0v0")),
		]

	var code: String = str(snapshot.get("room_code", ""))
	if _room_code_bar != null:
		_room_code_bar.visible = _is_connected_view and not code.is_empty()
		if _room_code_display_label != null and not code.is_empty():
			_room_code_display_label.text = tr("LOBBY_ROOM_CODE_DISPLAY") % code
	if _room_code_label != null:
		_room_code_label.visible = not _is_connected_view
	if _room_code_input_row != null:
		_room_code_input_row.visible = not _is_connected_view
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
			inv_btn.visible = false
		if bot_btn != null:
			bot_btn.text = tr("LOBBY_SEAT_BTN_ADD_BOT")
		if lock_btn != null:
			lock_btn.visible = false

		var seat: Dictionary = seats.get(seat_id, {})
		var peer_id: int = int(seat.get("peer_id", 0))
		var seat_mode: String = str(seat.get("seat_mode", GameTypes.SEAT_MODE_OPEN))
		var is_locked: bool = (seat_mode == GameTypes.SEAT_MODE_LOCKED) or bool(seat.get("locked", false))
		if peer_id <= 0:
			if is_locked:
				seat_btn.text = "• %s" % tr("LOBBY_SEAT_LOCKED")
				if row_panel != null:
					_apply_panel_style(row_panel, UiStyle.BG_DISABLED, UiStyle.BORDER_SUBTLE)
					row_panel.modulate = Color(1.0, 1.0, 1.0, 0.78)
				seat_btn.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
				seat_btn.add_theme_color_override("font_disabled_color", UiStyle.TEXT_MUTED)
				seat_btn.disabled = true
				if bot_btn != null:
					bot_btn.visible = false
				if open_btn != null:
					open_btn.visible = false
				if lock_btn != null:
					lock_btn.text = tr("LOBBY_SEAT_BTN_OPEN")
					lock_btn.visible = can_edit_lock
			elif seat_mode == GameTypes.SEAT_MODE_BOT:
				seat_btn.text = "• %s" % tr("LOBBY_SEAT_BOT")
				if row_panel != null:
					_apply_panel_style(row_panel, UiStyle.BG_ELEVATED, UiStyle.BORDER_SUBTLE)
					row_panel.modulate = Color.WHITE
				seat_btn.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
				seat_btn.add_theme_color_override("font_disabled_color", UiStyle.TEXT_SECONDARY)
				seat_btn.disabled = true
				if bot_btn != null:
					bot_btn.visible = false
				if open_btn != null:
					open_btn.text = "×"
					open_btn.tooltip_text = tr("LOBBY_SEAT_BTN_REMOVE_BOT")
					open_btn.visible = is_owner
				if lock_btn != null:
					lock_btn.visible = false
			else:
				seat_btn.text = "• %s" % tr("LOBBY_SEAT_OPEN")
				if row_panel != null:
					_apply_panel_style(row_panel, UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE)
					row_panel.modulate = Color.WHITE
				seat_btn.add_theme_color_override("font_color", UiStyle.SUCCESS)
				seat_btn.add_theme_color_override("font_disabled_color", UiStyle.SUCCESS)
				seat_btn.disabled = is_owner or not _is_connected_view
				if bot_btn != null:
					bot_btn.visible = is_owner
				if open_btn != null:
					open_btn.visible = false
				if lock_btn != null:
					lock_btn.text = tr("LOBBY_SEAT_BTN_LOCK")
					lock_btn.visible = can_edit_lock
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
			seat_btn.text = "• %s%s - %s" % [p_name, tag_str, role_name]
			if row_panel != null:
				_apply_panel_style(row_panel, UiStyle.BG_ELEVATED, UiStyle.BORDER_GOLD if peer_id == local_peer_id else UiStyle.BORDER_SUBTLE)
				row_panel.modulate = Color.WHITE
			seat_btn.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
			seat_btn.add_theme_color_override("font_disabled_color", UiStyle.TEXT_PRIMARY)
			seat_btn.disabled = true
			if bot_btn != null:
				bot_btn.visible = false
			if open_btn != null:
				open_btn.visible = false
			if lock_btn != null:
				lock_btn.visible = false

	if _fill_bots_button != null:
		_fill_bots_button.visible = _is_connected_view and is_owner
		_fill_bots_button.disabled = not is_owner

	for r_id: int in _role_buttons.keys():
		var btn: Button = _role_buttons[r_id]
		btn.disabled = not _is_connected_view
		UiStyle.style_chip_button(btn, r_id == local_role, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 10, 6)

	if _is_connected_view:
		if snapshot.has("match_settings") and typeof(snapshot["match_settings"]) == TYPE_DICTIONARY:
			_current_match_settings = GameTypes.sanitize_match_settings(snapshot["match_settings"] as Dictionary)
		elif _network_manager != null:
			_current_match_settings = _network_manager.get_match_settings()
	_refresh_settings_visuals()


func _update_view_mode() -> void:
	if _connect_card == null or _room_vbox == null:
		return
	_join_button.visible = not _is_connected_view
	_join_button.disabled = _is_connecting
	if _cancel_connect_button != null:
		_cancel_connect_button.visible = _is_connecting and not _is_connected_view
	_leave_button.visible = _is_connected_view
	if _switch_team_button != null:
		_switch_team_button.disabled = not _is_connected_view
	if _room_code_label != null:
		_room_code_label.visible = not _is_connected_view
	if _room_code_input_row != null:
		_room_code_input_row.visible = not _is_connected_view
	_update_dynamic_title()

	if _public_lobby_mode_button != null and _private_room_mode_button != null:
		UiStyle.style_chip_button(_public_lobby_mode_button, _room_entry_mode != LobbyEntryMode.PRIVATE, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 12, 4)
		UiStyle.style_chip_button(_private_room_mode_button, _room_entry_mode == LobbyEntryMode.PRIVATE, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 12, 4)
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
	if _enet_mode_button != null and _ws_mode_button != null:
		UiStyle.style_chip_button(_enet_mode_button, not is_ws, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 10, 4)
		UiStyle.style_chip_button(_ws_mode_button, is_ws, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 10, 4)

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
	_settings_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 10, 6))
	parent.add_child(_settings_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)
	_settings_panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	_settings_title_label = Label.new()
	_settings_title_label.add_theme_font_size_override("font_size", 13)
	_settings_title_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_settings_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_settings_title_label)

	_settings_readonly_label = Label.new()
	_settings_readonly_label.add_theme_font_size_override("font_size", 11)
	_settings_readonly_label.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	hdr.add_child(_settings_readonly_label)

	# v2.2.2: Room Format preset buttons removed — dynamic 1v1-5v5 auto-detects active seats.
	_bot_diff_label = Label.new()
	_bot_diff_label.add_theme_font_size_override("font_size", 12)
	_bot_diff_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_bot_diff_label)

	var diff_row := HBoxContainer.new()
	diff_row.add_theme_constant_override("separation", 6)
	vbox.add_child(diff_row)
	for diff_id: int in [GameTypes.BotDifficulty.EASY, GameTypes.BotDifficulty.MEDIUM, GameTypes.BotDifficulty.MASTER]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 26)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func() -> void: _on_setting_changed("bot_difficulty", diff_id))
		diff_row.add_child(b)
		_bot_diff_buttons[diff_id] = b

	_match_len_label = Label.new()
	_match_len_label.add_theme_font_size_override("font_size", 12)
	_match_len_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_match_len_label)

	var len_row := HBoxContainer.new()
	len_row.add_theme_constant_override("separation", 6)
	vbox.add_child(len_row)
	for tc_id: int in [
		GameTypes.TimeControlPreset.BLITZ_5_0,
		GameTypes.TimeControlPreset.RAPID_10_0,
		GameTypes.TimeControlPreset.CLASSIC_15_10,
	]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 26)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func() -> void: _on_setting_changed("time_control", tc_id))
		len_row.add_child(b)
		_match_len_buttons[tc_id] = b

	_timer_preset_label = Label.new()
	_timer_preset_label.add_theme_font_size_override("font_size", 12)
	_timer_preset_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_timer_preset_label)

	var timer_row := HBoxContainer.new()
	timer_row.add_theme_constant_override("separation", 6)
	vbox.add_child(timer_row)
	for t_id: int in [GameTypes.QuestionTimerPreset.FAST, GameTypes.QuestionTimerPreset.STANDARD, GameTypes.QuestionTimerPreset.RELAXED]:
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 24)
		b.clip_text = false
		b.add_theme_font_size_override("font_size", 11)
		b.pressed.connect(func() -> void: _on_setting_changed("question_timer", t_id))
		timer_row.add_child(b)
		_timer_preset_buttons[t_id] = b

	_q_mix_label = Label.new()
	_q_mix_label.add_theme_font_size_override("font_size", 11)
	_q_mix_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	vbox.add_child(_q_mix_label)

	var mix_row := HBoxContainer.new()
	mix_row.add_theme_constant_override("separation", 6)
	vbox.add_child(mix_row)
	var b_gk := Button.new()
	b_gk.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_gk.custom_minimum_size = Vector2(0, 26)
	b_gk.clip_text = false
	b_gk.add_theme_font_size_override("font_size", 11)
	b_gk.disabled = true
	UiStyle.style_chip_button(b_gk, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 4)
	mix_row.add_child(b_gk)
	_q_mix_buttons[GameTypes.QuestionMixProfile.PURE_TRIVIA] = b_gk


func _on_format_preset_pressed(preset: int) -> void:
	if _is_connected_view and not are_settings_editable():
		return
	_selected_format_preset = preset
	if _is_connected_view and are_settings_editable() and _network_manager != null:
		_network_manager.request_apply_format_preset(preset)
		return
	_render_lobby_snapshot({})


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
	if _is_connected_view and not are_settings_editable():
		return
	var updated: Dictionary = _current_match_settings.duplicate(true)
	updated[key] = val
	_current_match_settings = GameTypes.sanitize_match_settings(updated)
	_refresh_settings_visuals()
	if _is_connected_view and are_settings_editable() and _network_manager != null:
		_network_manager.request_update_match_settings(_current_match_settings)


func _refresh_settings_texts() -> void:
	if _settings_title_label == null:
		return
	_settings_title_label.text = tr("LOBBY_SETTINGS_TITLE")
	_settings_readonly_label.text = tr("LOBBY_SETTINGS_READONLY_HINT")
	_bot_diff_label.text = tr("SETTING_BOT_DIFF_LABEL")
	_match_len_label.text = tr("SETTING_TIME_CONTROL_LABEL")
	_timer_preset_label.text = tr("SETTING_TIMER_LABEL")
	if _q_mix_label != null:
		_q_mix_label.text = tr("SETTING_QMIX_LABEL")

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
		GameTypes.MatchLengthPreset.EPIC_27: "SETTING_LEN_EPIC_27",
	}
	for k: Variant in _match_len_buttons.keys():
		(_match_len_buttons[k] as Button).text = tr(GameTypes.get_time_control_label_key(int(k)))

	var timer_keys: Dictionary = {
		GameTypes.QuestionTimerPreset.FAST: "SETTING_TIMER_FAST",
		GameTypes.QuestionTimerPreset.STANDARD: "SETTING_TIMER_STANDARD",
		GameTypes.QuestionTimerPreset.RELAXED: "SETTING_TIMER_RELAXED",
	}
	for k: Variant in _timer_preset_buttons.keys():
		(_timer_preset_buttons[k] as Button).text = tr(str(timer_keys[int(k)]))

	var mix_keys: Dictionary = {
		GameTypes.QuestionMixProfile.PURE_TRIVIA: "SETTING_QMIX_GK_DUEL",
	}
	for k: Variant in _q_mix_buttons.keys():
		(_q_mix_buttons[k] as Button).text = tr(str(mix_keys.get(int(k), "SETTING_QMIX_GK_DUEL")))


func _refresh_settings_visuals() -> void:
	if _settings_panel == null:
		return
	var editable: bool = are_settings_editable()
	if _settings_readonly_label != null:
		_settings_readonly_label.visible = _is_connected_view and not editable

	var cur_diff: int = int(_current_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM))
	for k: Variant in _bot_diff_buttons.keys():
		var btn: Button = _bot_diff_buttons[k] as Button
		btn.disabled = _is_connected_view and not editable
		UiStyle.style_chip_button(btn, int(k) == cur_diff, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 4)

	var cur_len: int = int(_current_match_settings.get("time_control", GameTypes.TimeControlPreset.RAPID_10_0))
	for k: Variant in _match_len_buttons.keys():
		var btn: Button = _match_len_buttons[k] as Button
		btn.disabled = _is_connected_view and not editable
		UiStyle.style_chip_button(btn, int(k) == cur_len, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 4)

	var cur_timer: int = int(_current_match_settings.get("question_timer", GameTypes.QuestionTimerPreset.STANDARD))
	for k: Variant in _timer_preset_buttons.keys():
		var btn: Button = _timer_preset_buttons[k] as Button
		btn.disabled = _is_connected_view and not editable
		UiStyle.style_chip_button(btn, int(k) == cur_timer, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 4)

	for k: Variant in _q_mix_buttons.keys():
		var btn: Button = _q_mix_buttons[k] as Button
		btn.disabled = true
		UiStyle.style_chip_button(btn, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 4)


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
		UiStyle.ACCENT_GOLD if (is_cold_start or is_room_blocked) else UiStyle.TEXT_SECONDARY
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


func _on_theme_changed(new_theme_id: String) -> void:
	if _backdrop_3d != null:
		_backdrop_3d.set_board_theme(new_theme_id)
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
	panel.add_theme_stylebox_override("panel", UiStyle.make_panel(bg, border, UiStyle.RADIUS_SM, 1, 8, 5))


func _apply_responsive_layout() -> void:
	if _root_margin == null:
		return
	var vp: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	var is_wide: bool = (vp.x >= vp.y and vp.x >= 760.0)
	var compact: bool = (vp.x <= 460.0)
	var h_margin: int = 10 if compact else 20
	var v_margin: int = 10 if compact else 14

	_root_margin.add_theme_constant_override("margin_left", h_margin)
	_root_margin.add_theme_constant_override("margin_right", h_margin)
	_root_margin.add_theme_constant_override("margin_top", v_margin)
	_root_margin.add_theme_constant_override("margin_bottom", v_margin)

	if _studio_shell != null:
		var shell_w: float = maxf(260.0, floorf(vp.x - float(h_margin * 2)))
		if is_wide:
			shell_w = minf(1240.0, shell_w)
		_studio_shell.custom_minimum_size = Vector2(shell_w, 0.0)

	if _lobby_columns != null:
		_lobby_columns.vertical = not is_wide
		_lobby_columns.add_theme_constant_override("separation", 16 if is_wide else 12)

	if _teams_grid != null:
		_teams_grid.vertical = not is_wide
		_teams_grid.add_theme_constant_override("separation", 12 if is_wide else 10)

	if _server_settings_panel != null:
		_server_settings_panel.custom_minimum_size = Vector2(minf(460.0, maxf(280.0, floorf(vp.x * 0.88))), 0.0)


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
