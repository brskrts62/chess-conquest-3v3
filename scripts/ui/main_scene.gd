class_name MainScene
extends Control
## Top-level LoreConquest v3.0.2 controller connecting MatchManager, LocalBotAI,
## BoardView (2D), BoardView3D (3D), HudPanel, QuestionModal, AuctionPanel,
## PromotionPanel, TurnRevealCard, OnlineMatchBridge, and Match Over overlay.

const GameTypes = preload("res://scripts/core/game_types.gd")
const BoardState = preload("res://scripts/core/board_state.gd")
const ChessEngine = preload("res://scripts/core/chess_engine.gd")
const QuestionBank = preload("res://scripts/core/question_bank.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")
const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const LocalBotAI = preload("res://scripts/core/local_bot_ai.gd")
const BoardView = preload("res://scripts/ui/board_view.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")
const HudPanel = preload("res://scripts/ui/hud_panel.gd")
const QuestionModal = preload("res://scripts/ui/question_modal.gd")
const TurnRevealCard = preload("res://scripts/ui/turn_reveal_card.gd")
const GoldenFinalPanel = preload("res://scripts/ui/golden_final_panel.gd")
const AuctionPanel = preload("res://scripts/ui/auction_panel.gd")
const PromotionPanel = preload("res://scripts/ui/promotion_panel.gd")
const FairPlayGuard = preload("res://scripts/core/fair_play_guard.gd")
const MomentumBar = preload("res://scripts/ui/momentum_bar.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const RoleSelectView = preload("res://scripts/ui/role_select_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const NetworkManager = preload("res://scripts/network/network_manager.gd")
const OnlineMatchBridge = preload("res://scripts/network/online_match_bridge.gd")
const DedicatedServer = preload("res://scripts/network/dedicated_server.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const SettingsDrawer = preload("res://scripts/ui/settings_drawer.gd")
const UserPrefs = preload("res://scripts/core/user_prefs.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

const HUMAN_PIECE_ID: String = "alpha_0"

enum ScreenState {
	MAIN_MENU = 0,
	ROLE_SELECT = 1,
	IN_MATCH = 2,
	ONLINE_LOBBY = 3,
}

var _match_manager: MatchManager = MatchManager.new()
var _bot_ai: LocalBotAI = LocalBotAI.new()
var _hud: HudPanel = HudPanel.new()
var _network_manager: NetworkManager
var _online_bridge: OnlineMatchBridge
var _dedicated_server: DedicatedServer = null

var _screen_state: int = ScreenState.MAIN_MENU
var _selected_human_role: int = GameTypes.PieceRole.KNIGHT
var _selected_match_settings: Dictionary = GameTypes.get_default_match_settings()
var _is_online_match: bool = false
var _local_piece_id: String = HUMAN_PIECE_ID
var _local_team: int = GameTypes.Team.ALPHA
var _online_last_visual_phase: int = -1
var _online_final_turn: int = 1

var _match_container: MarginContainer
var _main_vbox: VBoxContainer
var _content_hbox: HBoxContainer
var _side_panel: PanelContainer
var _portrait_resolution_slot: VBoxContainer
var _main_menu_view: MainMenuView
var _role_select_view: RoleSelectView
var _online_lobby_view: OnlineLobbyView
var _board_stage: Control
var _board_view: BoardView
var _board_view_3d: BoardView3D
var _momentum_bar: MomentumBar
var _is_3d_board_mode: bool = true
var _fair_play_guard: FairPlayGuard = FairPlayGuard.new()
var _question_modal: QuestionModal
var _turn_reveal_card: TurnRevealCard
var _golden_final_panel: GoldenFinalPanel
var _auction_panel: AuctionPanel
var _promotion_panel: PromotionPanel
var _rules_modal: RulesModal
var _match_over_overlay: Control
var _match_over_card: PanelContainer
var _match_over_body_box: VBoxContainer
var _winner_label: Label
var _match_over_reason_label: Label
var _summary_label: Label
var _series_score_label: Label
var _mvp_panel: PanelContainer
var _mvp_label: Label
var _turning_point_panel: PanelContainer
var _turning_point_header_label: Label
var _turning_point_desc_label: Label
var _mini_analysis_panel: PanelContainer
var _mini_analysis_label: Label
var _match_over_tab_row: HBoxContainer
var _tab_stats_button: Button
var _tab_answers_button: Button
var _stats_panel: PanelContainer
var _stats_scroll: ScrollContainer
var _stats_container: VBoxContainer
var _answers_panel: PanelContainer
var _wrong_only_toggle: CheckButton
var _answers_scroll: ScrollContainer
var _answers_list: VBoxContainer
var _share_result_button: Button
var _play_again_button: Button
var _return_lobby_button: Button
var _match_over_waiting_label: Label
var _main_menu_button: Button
var _match_over_actions_row: HBoxContainer
var _surrender_confirm_overlay: Control
var _surrender_confirm_panel: PanelContainer
var _surrender_confirm_label: Label
var _surrender_confirm_yes_btn: Button
var _surrender_confirm_no_btn: Button

var _match_over_winner_team: int = GameTypes.Team.NONE
var _match_over_reason: String = ""
var _match_over_active_tab: int = 0
var _review_wrong_only: bool = false
var _cached_match_over_stats: Dictionary = {}
var _local_series_wins: Dictionary = {
	GameTypes.Team.ALPHA: 0,
	GameTypes.Team.BRAVO: 0,
}
var _share_copied_feedback_remaining: float = 0.0
var _settings_drawer: SettingsDrawer
var _cinematic_overlay: ColorRect
var _user_prefs: Dictionary = {}
var _auto_queen_enabled: bool = false
var _active_salon_theme: String = "obsidian"
var _is_embedded_portal: bool = false
var _web_player_nick: String = ""

var _human_acted_this_phase: bool = false
var _status_key: String = "BOARD_SELECT_TARGET"
var _visual_resolution_remaining: float = 0.0
var _post_resolution_phase: int = MatchManager.TurnPhase.SELECTION


func _ready() -> void:
	if DedicatedServer.has_server_flag():
		_network_manager = NetworkManager.new()
		_network_manager.name = "NetworkManager"
		add_child(_network_manager)

		_online_bridge = OnlineMatchBridge.new()
		_online_bridge.name = "OnlineMatchBridge"
		add_child(_online_bridge)
		_online_bridge.bind_network_manager(_network_manager)

		_dedicated_server = DedicatedServer.new()
		_dedicated_server.name = "DedicatedServer"
		add_child(_dedicated_server)
		_dedicated_server.attach_network(_network_manager, _online_bridge)
		var server_err: Error = _dedicated_server.start_from_cli()
		if server_err != OK:
			printerr("[DedicatedServer] Fatal startup error (err=%d:%s). Exiting with code 1." % [
				server_err,
				error_string(server_err),
			])
			get_tree().quit(1)
		return

	_apply_full_rect(self)
	theme = UiStyle.create_app_theme()
	_build_scene_tree()
	_connect_signals()
	_hud.bind_locale_manager(self)
	_hud.bind_sfx_manager(self)
	resized.connect(apply_responsive_layout)
	apply_responsive_layout()
	_show_screen(ScreenState.MAIN_MENU)
	call_deferred("_run_deferred_startup")


func _run_deferred_startup() -> void:
	var prewarm_ws_url: String = NetworkManager.DEFAULT_PRODUCTION_WSS_URL
	if OnlineLobbyView.is_web_platform():
		var raw_search: Variant = JavaScriptBridge.eval("try{return String(window.location.search||'');}catch(e){return '';}", true)
		var search_str: String = "" if raw_search == null or str(raw_search) == "null" else str(raw_search)
		var raw_proto: Variant = JavaScriptBridge.eval("try{return String(window.location.protocol||'');}catch(e){return '';}", true)
		var proto_str: String = "" if raw_proto == null or str(raw_proto) == "null" else str(raw_proto)
		if not apply_web_launch_query(search_str, proto_str):
			apply_startup_invite_query(search_str, proto_str)
		var parsed_startup: Dictionary = NetworkManager.parse_invite_query(search_str, proto_str)
		var startup_ws: String = str(parsed_startup.get("ws_url", ""))
		if not startup_ws.is_empty():
			prewarm_ws_url = startup_ws
	if _network_manager != null:
		_network_manager.prewarm_server(prewarm_ws_url)


static func parse_web_launch_query(query_string: String) -> Dictionary:
	var result: Dictionary = {
		"has_launch": false,
		"mode": "",
		"tc": -1,
		"doctrine": -1,
		"lang": "",
		"salon": "",
		"nick": "",
		"embedded": false,
	}
	var cleaned: String = query_string.strip_edges()
	var hash_idx: int = cleaned.find("#")
	if hash_idx != -1:
		cleaned = cleaned.substr(0, hash_idx)
	if cleaned.begins_with("?"):
		cleaned = cleaned.substr(1)
	if cleaned.is_empty():
		return result

	var launch_flag: bool = false
	for pair: String in cleaned.split("&", false):
		var eq_idx: int = pair.find("=")
		if eq_idx == -1:
			continue
		var raw_key: String = pair.substr(0, eq_idx).replace("+", " ").uri_decode().strip_edges().to_lower()
		var raw_val: String = pair.substr(eq_idx + 1).replace("+", " ").uri_decode().strip_edges()
		var low_val: String = raw_val.to_lower()
		match raw_key:
			"launch":
				if low_val in ["1", "true", "yes"]:
					launch_flag = true
			"mode":
				if low_val in ["local", "public", "private"]:
					result["mode"] = low_val
			"tc":
				match low_val:
					"blitz", "5+0":
						result["tc"] = GameTypes.TimeControlPreset.BLITZ_5_0
					"rapid", "10+0":
						result["tc"] = GameTypes.TimeControlPreset.RAPID_10_0
					"classic", "15+10":
						result["tc"] = GameTypes.TimeControlPreset.CLASSIC_15_10
			"doctrine", "role":
				match low_val:
					"knight", "tactician":
						result["doctrine"] = GameTypes.PieceRole.KNIGHT
					"bishop", "analyst":
						result["doctrine"] = GameTypes.PieceRole.BISHOP
					"rook", "strategist":
						result["doctrine"] = GameTypes.PieceRole.ROOK
					"queen", "champion":
						result["doctrine"] = GameTypes.PieceRole.QUEEN
					"pawn", "opportunist":
						result["doctrine"] = GameTypes.PieceRole.PAWN
			"lang":
				if low_val in ["tr", "en", "ru"]:
					result["lang"] = low_val
			"salon", "theme", "atmosphere":
				if low_val in ["obsidian", "alexandria", "alabaster", "verdigris", "porphyry", "navy", "emerald", "burgundy", "walnut"]:
					result["salon"] = low_val
			"embedded":
				if low_val in ["1", "true", "yes"]:
					result["embedded"] = true
			"nick", "name":
				var safe_nick: String = raw_val.replace("<", "").replace(">", "").strip_edges().substr(0, 24)
				if not safe_nick.is_empty():
					result["nick"] = safe_nick

	result["has_launch"] = launch_flag or not str(result["mode"]).is_empty()
	return result


func apply_web_launch_query(query_string: String, page_protocol: String = "") -> bool:
	var parsed: Dictionary = parse_web_launch_query(query_string)
	if not bool(parsed.get("has_launch", false)):
		return false

	var lang_code: String = str(parsed.get("lang", ""))
	if not lang_code.is_empty():
		var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
		if locale_mgr != null and locale_mgr.has_method("set_locale"):
			locale_mgr.call("set_locale", lang_code, true)
		else:
			TranslationServer.set_locale(lang_code)

	var salon_id: String = str(parsed.get("salon", ""))
	if not salon_id.is_empty():
		_active_salon_theme = salon_id

	var nick_str: String = str(parsed.get("nick", ""))
	if not nick_str.is_empty():
		_web_player_nick = nick_str
		if _online_lobby_view != null:
			_online_lobby_view.set_player_name(nick_str)

	_is_embedded_portal = bool(parsed.get("embedded", false))
	_apply_embedded_portal_margins()

	var tc_val: int = int(parsed.get("tc", -1))
	if tc_val != -1:
		_selected_match_settings["time_control"] = tc_val
		if _role_select_view != null:
			_role_select_view.set_selected_match_settings(_selected_match_settings)

	var doc_val: int = int(parsed.get("doctrine", -1))
	if doc_val != -1:
		_selected_human_role = doc_val
		if _role_select_view != null:
			_role_select_view.select_role(doc_val)

	var mode_str: String = str(parsed.get("mode", ""))
	if mode_str == "local":
		_selected_match_settings["team_size"] = 1
		_start_new_match(_selected_human_role)
		if _board_view_3d != null:
			_board_view_3d.transition_to_match_camera()
		return true

	if mode_str == "public" or mode_str == "private":
		if _online_lobby_view != null:
			var entry_mode: int = OnlineLobbyView.LobbyEntryMode.PRIVATE if mode_str == "private" else OnlineLobbyView.LobbyEntryMode.PUBLIC
			_online_lobby_view.reset_to_idle(entry_mode)
			if not nick_str.is_empty():
				_online_lobby_view.set_player_name(nick_str)
			var invite_parsed: Dictionary = NetworkManager.parse_invite_query(query_string, page_protocol)
			if bool(invite_parsed.get("has_invite", false)):
				_online_lobby_view.apply_invite_query(query_string, page_protocol)
		_show_screen(ScreenState.ONLINE_LOBBY)
		return true

	return true


func get_active_salon_theme() -> String:
	return _active_salon_theme


func is_embedded_portal() -> bool:
	return _is_embedded_portal


func _apply_embedded_portal_margins() -> void:
	if _hud != null and _hud.has_method("set_embedded_portal"):
		_hud.set_embedded_portal(_is_embedded_portal)
	if _online_lobby_view != null and _online_lobby_view.has_method("set_embedded_portal"):
		_online_lobby_view.set_embedded_portal(_is_embedded_portal)
	if _main_menu_view != null and _main_menu_view.has_method("set_embedded_portal"):
		_main_menu_view.set_embedded_portal(_is_embedded_portal)
	if _role_select_view != null and _role_select_view.has_method("set_embedded_portal"):
		_role_select_view.set_embedded_portal(_is_embedded_portal)


func get_web_player_nick() -> String:
	return _web_player_nick


func _notify_portal_exit() -> bool:
	if not OS.has_feature("web"):
		return false
	var sent: Variant = JavaScriptBridge.eval(
		"(function(){try{if(window.parent&&window.parent!==window){window.parent.postMessage({type:'LC_EXIT_TO_PORTAL'},'*');return true;}}catch(e){}return false;})()",
		true
	)
	return bool(sent)


func apply_startup_invite_query(query_string: String, page_protocol: String = "") -> bool:
	if _online_lobby_view == null:
		return false
	var parsed: Dictionary = NetworkManager.parse_invite_query(query_string, page_protocol)
	var has_invite: bool = bool(parsed.get("has_invite", false))
	var wants_private: bool = (str(parsed.get("tab", "")) == "private")
	if not has_invite and not wants_private:
		return false
	_online_lobby_view.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PRIVATE if wants_private else OnlineLobbyView.LobbyEntryMode.PUBLIC)
	_online_lobby_view.apply_invite_query(query_string, page_protocol)
	_show_screen(ScreenState.ONLINE_LOBBY)
	return true


func _process(delta: float) -> void:
	if _dedicated_server != null:
		return
	if _screen_state != ScreenState.IN_MATCH:
		return

	if _hud != null:
		_hud.tick_signal_feedback(delta)

	if _fair_play_guard != null and _fair_play_guard.is_question_active() and _fair_play_guard.poll_web_focus_loss():
		_handle_fair_play_focus_loss()

	if _share_copied_feedback_remaining > 0.0:
		_share_copied_feedback_remaining = maxf(0.0, _share_copied_feedback_remaining - maxf(0.0, delta))
		if _share_copied_feedback_remaining <= 0.0:
			_share_copied_feedback_remaining = 0.0
			if _share_result_button != null:
				_share_result_button.text = TranslationServer.translate("UI_BTN_SHARE_RESULT")

	if _is_online_match:
		_process_online_match(delta)
		return

	if _match_manager == null:
		return

	var current_phase: int = _match_manager.get_phase()
	if current_phase == MatchManager.TurnPhase.MATCH_OVER:
		return

	if _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = maxf(0.0, _visual_resolution_remaining - delta)
		var res_total: float = GameTypes.REVEAL_CARD_DURATION_SECONDS if (_turn_reveal_card != null and _turn_reveal_card.visible) else MatchManager.REVEAL_DURATION_SECONDS
		if _turn_reveal_card != null and _turn_reveal_card.visible:
			_turn_reveal_card.update_progress(_visual_resolution_remaining, res_total)
		_refresh_hud(_visual_resolution_remaining, res_total)
		if _visual_resolution_remaining <= 0.0:
			if _turn_reveal_card != null:
				_turn_reveal_card.close_reveal()
			if _hud != null:
				_hud.hide_resolution_summary()
			_match_manager.dismiss_resolution()
			_enter_visual_phase(_match_manager.get_phase())
		return

	_bot_ai.tick(delta, _match_manager)
	_match_manager.tick(delta)

	current_phase = _match_manager.get_phase()
	if current_phase == MatchManager.TurnPhase.MATCH_OVER:
		return

	var remaining: float = _match_manager.get_phase_time_remaining()
	var total_dur: float = _match_manager.get_phase_total_duration()
	_refresh_hud(remaining, total_dur)
	if _question_modal != null and _question_modal.visible:
		var q_rem: float = _match_manager.get_team_duel_time_remaining(_local_team)
		var q_tot: float = _match_manager.get_team_duel_deadline(_local_team)
		_question_modal.update_timer(q_rem, q_tot)
	if _auction_panel != null and _auction_panel.visible:
		_auction_panel.update_timer(remaining, total_dur)
	if _promotion_panel != null and _promotion_panel.visible:
		_promotion_panel.update_timer(float(GameTypes.PROMOTION_PHASE_SECONDS), float(GameTypes.PROMOTION_PHASE_SECONDS))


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


func _build_scene_tree() -> void:
	var bg := ColorRect.new()
	bg.color = UiStyle.BG_CANVAS
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_apply_full_rect(bg)

	_match_container = MarginContainer.new()
	_match_container.add_theme_constant_override("margin_left", 0)
	_match_container.add_theme_constant_override("margin_right", 0)
	_match_container.add_theme_constant_override("margin_top", 0)
	_match_container.add_theme_constant_override("margin_bottom", 0)
	_match_container.visible = false
	add_child(_match_container)
	_apply_full_rect(_match_container)

	_main_vbox = VBoxContainer.new()
	_main_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_main_vbox.add_theme_constant_override("separation", 0)
	_match_container.add_child(_main_vbox)

	_main_vbox.add_child(_hud.create_top_panel())
	_portrait_resolution_slot = VBoxContainer.new()
	_portrait_resolution_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_vbox.add_child(_portrait_resolution_slot)
	var res_banner := _hud.create_resolution_banner()
	_portrait_resolution_slot.add_child(res_banner)

	_content_hbox = HBoxContainer.new()
	_content_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_hbox.add_theme_constant_override("separation", 0)
	_main_vbox.add_child(_content_hbox)

	_board_stage = Control.new()
	_board_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_board_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_board_stage.size_flags_stretch_ratio = 0.70
	_board_stage.clip_contents = true
	_content_hbox.add_child(_board_stage)

	_board_view = BoardView.new()
	_board_stage.add_child(_board_view)
	_apply_full_rect(_board_view)

	_board_view_3d = BoardView3D.new()
	_board_stage.add_child(_board_view_3d)
	_apply_full_rect(_board_view_3d)

	var turn_banner := _hud.create_board_turn_banner()
	_board_stage.add_child(turn_banner)

	_momentum_bar = MomentumBar.new()
	_momentum_bar.anchor_left = 0.0
	_momentum_bar.anchor_right = 0.0
	_momentum_bar.anchor_top = 0.0
	_momentum_bar.anchor_bottom = 1.0
	_momentum_bar.offset_left = 4.0
	_momentum_bar.offset_right = 13.0
	_momentum_bar.offset_top = 44.0
	_momentum_bar.offset_bottom = -10.0
	_momentum_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_momentum_bar.visible = false
	_board_stage.add_child(_momentum_bar)

	set_board_3d_mode(_is_3d_board_mode)

	_side_panel = _hud.create_side_command_panel()
	_side_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content_hbox.add_child(_side_panel)

	_main_vbox.add_child(_hud.create_bottom_panel())

	_question_modal = QuestionModal.new()
	add_child(_question_modal)
	_apply_full_rect(_question_modal)

	_turn_reveal_card = TurnRevealCard.new()
	add_child(_turn_reveal_card)
	_apply_full_rect(_turn_reveal_card)

	_golden_final_panel = GoldenFinalPanel.new()
	add_child(_golden_final_panel)
	_apply_full_rect(_golden_final_panel)

	_auction_panel = AuctionPanel.new()
	add_child(_auction_panel)
	_apply_full_rect(_auction_panel)

	_promotion_panel = PromotionPanel.new()
	add_child(_promotion_panel)
	_apply_full_rect(_promotion_panel)

	_build_surrender_confirm_overlay()
	_build_match_over_overlay()

	_main_menu_view = MainMenuView.new()
	add_child(_main_menu_view)
	_apply_full_rect(_main_menu_view)

	_role_select_view = RoleSelectView.new()
	_role_select_view.visible = false
	add_child(_role_select_view)
	_apply_full_rect(_role_select_view)

	_network_manager = NetworkManager.new()
	_network_manager.name = "NetworkManager"
	add_child(_network_manager)

	_online_bridge = OnlineMatchBridge.new()
	_online_bridge.name = "OnlineMatchBridge"
	add_child(_online_bridge)
	_online_bridge.bind_network_manager(_network_manager)

	_online_lobby_view = OnlineLobbyView.new()
	_online_lobby_view.visible = false
	add_child(_online_lobby_view)
	_apply_full_rect(_online_lobby_view)
	_online_lobby_view.bind_network_manager(_network_manager)

	_rules_modal = RulesModal.new()
	add_child(_rules_modal)


func _build_surrender_confirm_overlay() -> void:
	_surrender_confirm_overlay = Control.new()
	_surrender_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surrender_confirm_overlay.visible = false
	add_child(_surrender_confirm_overlay)
	_apply_full_rect(_surrender_confirm_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.03, 0.04, 0.07, 0.78)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surrender_confirm_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	_surrender_confirm_overlay.add_child(center)
	_apply_full_rect(center)

	_surrender_confirm_panel = PanelContainer.new()
	_surrender_confirm_panel.custom_minimum_size = Vector2(480, 0)
	_surrender_confirm_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE, UiStyle.DANGER, UiStyle.RADIUS_MD, 1, 24, 22))
	center.add_child(_surrender_confirm_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	_surrender_confirm_panel.add_child(vbox)

	_surrender_confirm_label = Label.new()
	_surrender_confirm_label.add_theme_font_size_override("font_size", 20)
	_surrender_confirm_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_surrender_confirm_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_surrender_confirm_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_surrender_confirm_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_row)

	_surrender_confirm_yes_btn = Button.new()
	_surrender_confirm_yes_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surrender_confirm_yes_btn.custom_minimum_size = Vector2(0, 44)
	_surrender_confirm_yes_btn.add_theme_font_size_override("font_size", 16)
	UiStyle.style_danger_button(_surrender_confirm_yes_btn)
	_surrender_confirm_yes_btn.pressed.connect(_on_surrender_confirm_accepted)
	btn_row.add_child(_surrender_confirm_yes_btn)

	_surrender_confirm_no_btn = Button.new()
	_surrender_confirm_no_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surrender_confirm_no_btn.custom_minimum_size = Vector2(0, 44)
	_surrender_confirm_no_btn.add_theme_font_size_override("font_size", 16)
	UiStyle.style_secondary_button(_surrender_confirm_no_btn)
	_surrender_confirm_no_btn.pressed.connect(_on_surrender_confirm_cancelled)
	btn_row.add_child(_surrender_confirm_no_btn)


func _refresh_surrender_confirm_texts() -> void:
	if _surrender_confirm_label != null:
		_surrender_confirm_label.text = TranslationServer.translate("SURRENDER_CONFIRM_PROMPT")
	if _surrender_confirm_yes_btn != null:
		_surrender_confirm_yes_btn.text = TranslationServer.translate("UI_BTN_CONFIRM")
	if _surrender_confirm_no_btn != null:
		_surrender_confirm_no_btn.text = TranslationServer.translate("UI_BTN_CANCEL")


func is_surrender_confirm_visible() -> bool:
	return _surrender_confirm_overlay != null and _surrender_confirm_overlay.visible


func _build_match_over_overlay() -> void:
	_match_over_overlay = Control.new()
	_match_over_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_match_over_overlay.visible = false
	add_child(_match_over_overlay)
	_apply_full_rect(_match_over_overlay)

	var backdrop := ColorRect.new()
	backdrop.color = Color(0.04, 0.04, 0.035, 0.85)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_match_over_overlay.add_child(backdrop)
	_apply_full_rect(backdrop)

	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	_match_over_overlay.add_child(center)
	_apply_full_rect(center)

	_match_over_card = PanelContainer.new()
	_match_over_card.custom_minimum_size = Vector2(540, 380)
	_match_over_card.add_theme_stylebox_override("panel", UiStyle.make_museum_modal_panel(16, 14, UiStyle.ACCENT_GOLD))
	center.add_child(_match_over_card)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 4)
	_match_over_card.add_child(vbox)

	_winner_label = Label.new()
	_winner_label.add_theme_font_size_override("font_size", 19)
	_winner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_winner_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.apply_display_font(_winner_label, false)
	vbox.add_child(_winner_label)

	_match_over_reason_label = Label.new()
	_match_over_reason_label.add_theme_font_size_override("font_size", 12)
	_match_over_reason_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_match_over_reason_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_over_reason_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_over_reason_label.visible = false
	vbox.add_child(_match_over_reason_label)

	_summary_label = Label.new()
	_summary_label.add_theme_font_size_override("font_size", 11)
	_summary_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_summary_label)

	vbox.add_child(UiStyle.make_diamond_divider(UiStyle.ACCENT_GOLD, 8.0))

	_series_score_label = Label.new()
	_series_score_label.add_theme_font_size_override("font_size", 11)
	_series_score_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_series_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_series_score_label.visible = false
	vbox.add_child(_series_score_label)

	_match_over_body_box = VBoxContainer.new()
	_match_over_body_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_over_body_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_match_over_body_box.add_theme_constant_override("separation", 4)
	vbox.add_child(_match_over_body_box)

	var highlights_row := HBoxContainer.new()
	highlights_row.add_theme_constant_override("separation", 6)
	_match_over_body_box.add_child(highlights_row)

	_mvp_panel = PanelContainer.new()
	_mvp_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mvp_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_ELEVATED.lerp(UiStyle.ACCENT_GOLD, 0.14), UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 1, 8, 4)
	)
	_mvp_panel.visible = false
	highlights_row.add_child(_mvp_panel)

	_mvp_label = Label.new()
	_mvp_label.add_theme_font_size_override("font_size", 11)
	_mvp_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_mvp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mvp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mvp_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mvp_panel.add_child(_mvp_label)

	_turning_point_panel = PanelContainer.new()
	_turning_point_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_turning_point_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 8, 4)
	)
	_turning_point_panel.visible = false
	highlights_row.add_child(_turning_point_panel)

	var tp_vbox := VBoxContainer.new()
	tp_vbox.add_theme_constant_override("separation", 1)
	_turning_point_panel.add_child(tp_vbox)

	_turning_point_header_label = Label.new()
	_turning_point_header_label.add_theme_font_size_override("font_size", 10)
	_turning_point_header_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_turning_point_header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turning_point_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tp_vbox.add_child(_turning_point_header_label)

	_turning_point_desc_label = Label.new()
	_turning_point_desc_label.add_theme_font_size_override("font_size", 11)
	_turning_point_desc_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_turning_point_desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turning_point_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tp_vbox.add_child(_turning_point_desc_label)

	_mini_analysis_panel = PanelContainer.new()
	_mini_analysis_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mini_analysis_panel.add_theme_stylebox_override(
		"panel",
		UiStyle.make_panel(Color(0.09, 0.082, 0.068, 0.85), Color(0.82, 0.67, 0.35, 0.32), UiStyle.RADIUS_SM, 1, 8, 3)
	)
	_mini_analysis_panel.visible = false
	_match_over_body_box.add_child(_mini_analysis_panel)

	_mini_analysis_label = Label.new()
	_mini_analysis_label.add_theme_font_size_override("font_size", 10)
	_mini_analysis_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_mini_analysis_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mini_analysis_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mini_analysis_panel.add_child(_mini_analysis_label)

	_match_over_tab_row = HBoxContainer.new()
	_match_over_tab_row.add_theme_constant_override("separation", 8)
	_match_over_tab_row.visible = false
	_match_over_body_box.add_child(_match_over_tab_row)

	_tab_stats_button = Button.new()
	_tab_stats_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_stats_button.custom_minimum_size = Vector2(0, 26)
	_tab_stats_button.clip_text = false
	_tab_stats_button.add_theme_font_size_override("font_size", 12)
	_tab_stats_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tab_stats_button.pressed.connect(func() -> void: _select_match_over_tab(0))
	_match_over_tab_row.add_child(_tab_stats_button)

	_tab_answers_button = Button.new()
	_tab_answers_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_answers_button.custom_minimum_size = Vector2(0, 26)
	_tab_answers_button.clip_text = false
	_tab_answers_button.add_theme_font_size_override("font_size", 12)
	_tab_answers_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tab_answers_button.pressed.connect(func() -> void: _select_match_over_tab(1))
	_match_over_tab_row.add_child(_tab_answers_button)

	_stats_panel = PanelContainer.new()
	var st_style := UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 8, 6)
	_stats_panel.add_theme_stylebox_override("panel", st_style)
	_stats_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_panel.visible = false
	_match_over_body_box.add_child(_stats_panel)

	_stats_scroll = ScrollContainer.new()
	_stats_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stats_scroll.clip_contents = true
	_stats_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_stats_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_stats_panel.add_child(_stats_scroll)

	_stats_container = VBoxContainer.new()
	_stats_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stats_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_stats_container.add_theme_constant_override("separation", 2)
	_stats_scroll.add_child(_stats_container)

	_answers_panel = PanelContainer.new()
	_answers_panel.add_theme_stylebox_override("panel", st_style.duplicate())
	_answers_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_answers_panel.visible = false
	_match_over_body_box.add_child(_answers_panel)

	var answers_vbox := VBoxContainer.new()
	answers_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	answers_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	answers_vbox.add_theme_constant_override("separation", 4)
	_answers_panel.add_child(answers_vbox)

	_wrong_only_toggle = CheckButton.new()
	_wrong_only_toggle.add_theme_font_size_override("font_size", 11)
	_wrong_only_toggle.custom_minimum_size = Vector2(0, 22)
	_wrong_only_toggle.toggled.connect(_on_review_wrong_only_toggled)
	answers_vbox.add_child(_wrong_only_toggle)

	_answers_scroll = ScrollContainer.new()
	_answers_scroll.custom_minimum_size = Vector2(0, 180)
	_answers_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_answers_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_answers_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	answers_vbox.add_child(_answers_scroll)

	_answers_list = VBoxContainer.new()
	_answers_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_answers_list.add_theme_constant_override("separation", 4)
	_answers_scroll.add_child(_answers_list)

	_match_over_waiting_label = Label.new()
	_match_over_waiting_label.add_theme_font_size_override("font_size", 11)
	_match_over_waiting_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_match_over_waiting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_match_over_waiting_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_over_waiting_label.visible = false
	vbox.add_child(_match_over_waiting_label)

	_match_over_actions_row = HBoxContainer.new()
	_match_over_actions_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_over_actions_row.size_flags_vertical = Control.SIZE_SHRINK_END
	_match_over_actions_row.add_theme_constant_override("separation", 6)
	vbox.add_child(_match_over_actions_row)

	_share_result_button = Button.new()
	_share_result_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_share_result_button.custom_minimum_size = Vector2(0, 30)
	_share_result_button.clip_text = false
	_share_result_button.add_theme_font_size_override("font_size", 11)
	_share_result_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_share_result_button, UiStyle.RADIUS_SM, 6, 2)
	_share_result_button.pressed.connect(_on_share_result_pressed)
	_match_over_actions_row.add_child(_share_result_button)

	_play_again_button = Button.new()
	_play_again_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_again_button.custom_minimum_size = Vector2(0, 30)
	_play_again_button.clip_text = false
	_play_again_button.add_theme_font_size_override("font_size", 11)
	_play_again_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_primary_button(_play_again_button, UiStyle.RADIUS_SM, 8, 2)
	_play_again_button.pressed.connect(_on_play_again_pressed)
	_match_over_actions_row.add_child(_play_again_button)

	_return_lobby_button = Button.new()
	_return_lobby_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_return_lobby_button.custom_minimum_size = Vector2(0, 30)
	_return_lobby_button.clip_text = false
	_return_lobby_button.add_theme_font_size_override("font_size", 11)
	_return_lobby_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_return_lobby_button.visible = false
	UiStyle.style_secondary_button(_return_lobby_button, UiStyle.RADIUS_SM, 6, 2)
	_return_lobby_button.pressed.connect(_on_return_lobby_pressed)
	_match_over_actions_row.add_child(_return_lobby_button)

	_main_menu_button = Button.new()
	_main_menu_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_menu_button.custom_minimum_size = Vector2(0, 30)
	_main_menu_button.clip_text = false
	_main_menu_button.add_theme_font_size_override("font_size", 11)
	_main_menu_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UiStyle.style_secondary_button(_main_menu_button, UiStyle.RADIUS_SM, 6, 2)
	_main_menu_button.pressed.connect(_on_menu_requested)
	_match_over_actions_row.add_child(_main_menu_button)

	_update_match_over_card_width()


func is_landscape_layout() -> bool:
	var vp_size: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	return vp_size.x >= vp_size.y


func apply_responsive_layout() -> void:
	var vp_size: Vector2 = size if (size.x > 0.0 and size.y > 0.0) else Vector2(1280.0, 720.0)
	var is_landscape: bool = vp_size.x >= vp_size.y

	if _match_container != null:
		var m_val: int = 0 if is_landscape else 8
		_match_container.add_theme_constant_override("margin_left", m_val)
		_match_container.add_theme_constant_override("margin_right", m_val)
		_match_container.add_theme_constant_override("margin_top", m_val)
		_match_container.add_theme_constant_override("margin_bottom", m_val)
	if _main_vbox != null:
		_main_vbox.add_theme_constant_override("separation", 0 if is_landscape else 6)
	if _content_hbox != null:
		_content_hbox.add_theme_constant_override("separation", 0 if is_landscape else 6)

	if _hud != null:
		_hud.set_layout_mode(is_landscape)
		if _hud._resolution_banner != null:
			var target_res_parent: Node = _hud._side_resolution_slot if (is_landscape and _hud._side_resolution_slot != null) else _portrait_resolution_slot
			if target_res_parent != null and _hud._resolution_banner.get_parent() != target_res_parent:
				if _hud._resolution_banner.get_parent() != null:
					_hud._resolution_banner.get_parent().remove_child(_hud._resolution_banner)
				target_res_parent.add_child(_hud._resolution_banner)
		if _portrait_resolution_slot != null:
			_portrait_resolution_slot.visible = not is_landscape

	if _side_panel != null:
		_side_panel.visible = is_landscape
		if is_landscape:
			_side_panel.custom_minimum_size = Vector2(clampf(floorf(vp_size.x * 0.26), 310.0, 350.0), 0.0)
		else:
			_side_panel.custom_minimum_size = Vector2.ZERO

	_update_match_over_card_width()


func _update_match_over_card_width() -> void:
	var vp_w: float = size.x if size.x > 0.0 else 1280.0
	var vp_h: float = size.y if size.y > 0.0 else 720.0
	if _match_over_card != null:
		var target_w: float = minf(560.0, maxf(300.0, floorf(vp_w * 0.88)))
		var cap_h: float = minf(430.0, floorf(vp_h * 0.62)) if vp_h <= 768.0 else minf(520.0, floorf(vp_h * 0.62))
		var seat_cnt: int = maxi(1, (_cached_match_over_stats.get("seats", {}) as Dictionary).size())
		var est_h: float = clampf(320.0 + float(seat_cnt) * 16.0, 380.0, maxf(380.0, cap_h))
		_match_over_card.custom_minimum_size = Vector2(target_w, est_h)
		_match_over_card.size = Vector2(target_w, est_h)
	if _surrender_confirm_panel != null:
		var surr_w: float = minf(480.0, maxf(280.0, floorf(vp_w * 0.86))) if size.x > 0.0 else 480.0
		_surrender_confirm_panel.custom_minimum_size = Vector2(surr_w, 0.0)


func _connect_signals() -> void:
	_match_manager.phase_changed.connect(_on_match_phase_changed)
	_match_manager.turn_resolved.connect(_on_turn_resolved)
	_match_manager.match_ended.connect(_on_match_ended)
	_match_manager.auction_started.connect(_on_local_auction_started)
	_match_manager.auction_resolved.connect(_on_auction_resolved)
	_match_manager.duel_started.connect(_on_local_duel_started)
	_match_manager.duel_question_updated.connect(_on_duel_question_updated)
	_match_manager.promotion_requested.connect(_on_local_promotion_requested)
	_match_manager.piece_promoted.connect(_on_piece_promoted)
	_match_manager.quiet_move_executed.connect(_on_local_quiet_move_executed)
	_match_manager.draw_offer_received.connect(_on_draw_offer_received)
	_match_manager.draw_offer_cleared.connect(_on_draw_offer_cleared)
	_match_manager.team_signal_emitted.connect(_on_local_team_signal_emitted)

	_board_view.chess_move_selected.connect(_on_board_chess_move_selected)
	_board_view.piece_selection_changed.connect(_on_piece_selection_changed)
	if _board_view_3d != null:
		_board_view_3d.chess_move_selected.connect(_on_board_chess_move_selected)
		_board_view_3d.piece_selection_changed.connect(_on_piece_selection_changed)

	_hud.offer_draw_requested.connect(_on_offer_draw_requested)
	_hud.draw_response_submitted.connect(_on_draw_response_submitted)
	_hud.surrender_requested.connect(_on_surrender_requested)
	_hud.language_cycle_requested.connect(_on_language_cycle_requested)
	_hud.menu_requested.connect(_on_menu_requested)
	_hud.restart_requested.connect(_on_restart_requested)
	_hud.mute_toggle_requested.connect(_on_mute_toggle_requested)
	_hud.rules_requested.connect(_open_rules_modal)
	_hud.view_mode_toggle_requested.connect(_on_view_mode_toggle_requested)
	_hud.theme_cycle_requested.connect(_on_theme_cycle_requested)
	_hud.settings_requested.connect(_on_hud_settings_requested)
	_hud.tactical_tool_requested.connect(_on_tactical_tool_requested)
	_hud.team_signal_requested.connect(_on_team_signal_requested)

	_turn_reveal_card.continue_requested.connect(_on_reveal_continue_requested)
	_auction_panel.bid_selected.connect(_on_auction_bid_selected)
	_promotion_panel.promotion_selected.connect(_on_promotion_selected)

	_main_menu_view.local_match_requested.connect(_on_main_menu_local_match)
	_main_menu_view.online_match_requested.connect(_on_main_menu_online_match)
	_main_menu_view.private_room_requested.connect(_on_main_menu_private_room)
	_main_menu_view.quick_play_requested.connect(_on_quick_play_requested)
	_main_menu_view.settings_requested.connect(_on_menu_settings_requested)
	_mount_v304_overlays()
	_role_select_view.back_requested.connect(_on_role_select_back)
	_role_select_view.role_confirmed.connect(_on_role_confirmed)
	_online_lobby_view.back_requested.connect(_on_online_lobby_back)
	_online_lobby_view.start_online_match_requested.connect(_on_online_start_requested)
	_online_lobby_view.rules_requested.connect(_open_rules_modal)
	if _online_lobby_view.has_signal("settings_requested"):
		_online_lobby_view.settings_requested.connect(_on_menu_settings_requested)

	_online_bridge.online_match_started.connect(_on_online_match_started)
	_online_bridge.state_synced.connect(_on_online_state_synced)
	_online_bridge.question_received.connect(_on_online_question_received)
	_online_bridge.duel_question_updated.connect(_on_duel_question_updated)
	_online_bridge.auction_started.connect(_on_online_auction_started)
	_online_bridge.auction_resolved.connect(_on_auction_resolved)
	_online_bridge.promotion_requested.connect(_on_online_promotion_requested)
	_online_bridge.piece_promoted.connect(_on_piece_promoted)
	_online_bridge.quiet_move_received.connect(_on_online_quiet_move_received)
	_online_bridge.turn_resolution_received.connect(_on_online_turn_resolution)
	_online_bridge.online_match_ended.connect(_on_online_match_ended)
	_online_bridge.tactical_tool_applied.connect(_on_online_tactical_tool_applied)
	_online_bridge.draw_offer_received.connect(_on_draw_offer_received)
	_online_bridge.draw_offer_cleared.connect(_on_draw_offer_cleared)
	_online_bridge.team_signal_received.connect(_on_local_team_signal_emitted)
	_online_bridge.server_compatibility_warning.connect(_on_online_server_warning)
	_online_bridge.returned_to_lobby.connect(_on_online_returned_to_lobby)

	_network_manager.lobby_state_changed.connect(_on_network_lobby_state_changed)
	_network_manager.connection_lost.connect(_on_network_connection_lost)

	_question_modal.answer_submitted.connect(_on_modal_answer_submitted)
	_question_modal.tactical_tool_requested.connect(_on_tactical_tool_requested)
	_question_modal.tactical_tool_with_param_requested.connect(_on_tactical_tool_with_param_requested)

	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))


func _force_close_all_match_popups() -> void:
	if _question_modal != null:
		_question_modal.close_modal()
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _golden_final_panel != null:
		_golden_final_panel.close_panel()
	if _auction_panel != null:
		_auction_panel.close_panel()
	if _promotion_panel != null:
		_promotion_panel.close_panel()
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
		_surrender_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _match_over_overlay != null:
		_match_over_overlay.visible = false
		_match_over_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _rules_modal != null:
		_rules_modal.close_modal()
	if _hud != null:
		_hud.hide_surrender_vote_bar()
		_hud.hide_leader_vote_bar()
		_hud.hide_draw_offer_bar()
		_hud.hide_resolution_summary()


func _show_screen(target_screen: int) -> void:
	_screen_state = target_screen
	_main_menu_view.visible = (target_screen == ScreenState.MAIN_MENU)
	_role_select_view.visible = (target_screen == ScreenState.ROLE_SELECT)
	_online_lobby_view.visible = (target_screen == ScreenState.ONLINE_LOBBY)
	_match_container.visible = (target_screen == ScreenState.IN_MATCH)
	if _rules_modal != null:
		_rules_modal.close_modal()
	if target_screen != ScreenState.IN_MATCH:
		_force_close_all_match_popups()
		_hud.hide_team_signal_toast()
		_hud.hide_onboarding_tip()
		if _board_view != null:
			_board_view.clear_resolution_highlights()
			_board_view.clear_team_vote_pins()
		if _board_view_3d != null:
			_board_view_3d.clear_resolution_highlights()
			_board_view_3d.clear_team_vote_pins()


func _on_main_menu_local_match() -> void:
	_local_series_wins = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	_role_select_view.refresh_texts()
	_show_screen(ScreenState.ROLE_SELECT)


func _on_main_menu_online_match() -> void:
	_online_lobby_view.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PUBLIC)
	_show_screen(ScreenState.ONLINE_LOBBY)


func _on_main_menu_private_room() -> void:
	_online_lobby_view.reset_to_idle(OnlineLobbyView.LobbyEntryMode.PRIVATE)
	_show_screen(ScreenState.ONLINE_LOBBY)


func _on_online_lobby_back() -> void:
	_main_menu_view.refresh_texts()
	_show_screen(ScreenState.MAIN_MENU)
	_notify_portal_exit()


func _on_online_start_requested() -> void:
	if _network_manager == null:
		return
	if not bool(_network_manager.can_start_match_with_current_roster().get("ok", false)):
		return
	if _network_manager.is_host() and not _network_manager.is_dedicated_server():
		var roster: Dictionary = _network_manager.build_final_match_roster()
		_online_bridge.host_start_match(roster, _get_active_locale())
	elif _network_manager.can_local_start_match():
		_network_manager.request_start_match()


func _on_role_select_back() -> void:
	_main_menu_view.refresh_texts()
	_show_screen(ScreenState.MAIN_MENU)
	_notify_portal_exit()


func _on_role_confirmed(selected_role: int) -> void:
	_selected_human_role = selected_role
	if _role_select_view != null:
		_selected_match_settings = _role_select_view.get_selected_match_settings()
	_start_new_match(selected_role)


func _on_menu_requested() -> void:
	_visual_resolution_remaining = 0.0
	_local_series_wins = {
		GameTypes.Team.ALPHA: 0,
		GameTypes.Team.BRAVO: 0,
	}
	if _is_online_match:
		_is_online_match = false
		_online_bridge.stop_match()
		_network_manager.leave_game()
	_hud.set_online_mode(false)
	_force_close_all_match_popups()
	_main_menu_view.refresh_texts()
	_show_screen(ScreenState.MAIN_MENU)
	_notify_portal_exit()


func _on_restart_requested() -> void:
	_start_new_match(_selected_human_role)


func _build_balanced_teams(human_role: int, team_size: int = 1) -> Dictionary:
	var clamped_size: int = clampi(team_size, 1, GameTypes.MAX_TEAM_SIZE)
	var alpha_roles: Array[int] = [human_role]
	var candidate_allies: Array[int] = [
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.PAWN,
	]
	for role_id: int in candidate_allies:
		if alpha_roles.size() >= clamped_size:
			break
		if role_id == human_role:
			continue
		alpha_roles.append(role_id)
	while alpha_roles.size() < clamped_size:
		alpha_roles.append(candidate_allies[alpha_roles.size() % candidate_allies.size()])

	var bravo_roles: Array[int] = []
	for i: int in range(clamped_size):
		bravo_roles.append(candidate_allies[i % candidate_allies.size()])
	return {"alpha": alpha_roles, "bravo": bravo_roles}


func _start_new_match(human_role: int = _selected_human_role) -> void:
	_is_online_match = false
	_local_piece_id = HUMAN_PIECE_ID
	_local_team = GameTypes.Team.ALPHA
	_selected_human_role = human_role
	_match_over_reason = ""
	_visual_resolution_remaining = 0.0
	_human_acted_this_phase = false
	_status_key = "BOARD_SELECT_TARGET"

	_hud.set_online_mode(false)
	_play_again_button.visible = true
	if _return_lobby_button != null:
		_return_lobby_button.visible = false
	if _match_over_waiting_label != null:
		_match_over_waiting_label.visible = false
	_force_close_all_match_popups()
	_reset_match_over_review_state(true)
	_fair_play_guard.configure_match_mode(false, false)
	_fair_play_guard.reset_match()
	_hud.reset_match_feed()
	_hud.hide_team_signal_toast()
	_hud.hide_onboarding_tip()

	var locale_code: String = _get_active_locale()
	var local_team_size: int = clampi(int(_selected_match_settings.get("team_size", 1)), 1, GameTypes.MAX_TEAM_SIZE)
	var teams: Dictionary = _build_balanced_teams(human_role, local_team_size)
	var alpha_roles: Array[int] = teams["alpha"]
	var bravo_roles: Array[int] = teams["bravo"]

	var bot_acc: float = GameTypes.get_bot_accuracy_for_difficulty(int(_selected_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM)))
	_bot_ai.configure(HUMAN_PIECE_ID, bot_acc)
	_bot_ai.apply_bot_difficulty(int(_selected_match_settings.get("bot_difficulty", GameTypes.BotDifficulty.MEDIUM)))
	_match_manager.apply_match_settings(_selected_match_settings)

	var err: Error = _match_manager.start_match(alpha_roles, bravo_roles, QuestionBank.DEFAULT_QUESTIONS_PATH, locale_code)
	if err != OK:
		push_error("MainScene: Failed to start match (error %d)" % err)
		return

	_match_manager.set_human_pieces([HUMAN_PIECE_ID])
	_bot_ai.on_phase_changed(_match_manager.get_phase(), _match_manager)

	_show_screen(ScreenState.IN_MATCH)
	_question_modal.set_question_bank(_match_manager.get_question_bank())
	var fresh_ts: Dictionary = _match_manager.get_piece_tactical_tools_state(HUMAN_PIECE_ID)
	_question_modal.set_tactical_tools_state(fresh_ts)
	if _hud != null:
		_hud.update_tactical_tools(fresh_ts)
	_sync_boards_with_state(_match_manager.get_board(), HUMAN_PIECE_ID, _local_team)
	if _board_view_3d != null:
		_board_view_3d.clear_last_move_coords()
	_enter_visual_phase(MatchManager.TurnPhase.SELECTION)


func _sync_boards_with_state(board: BoardState, piece_id: String, team: int) -> void:
	if board == null:
		return
	if _board_view != null:
		_board_view.set_board_state(board, piece_id)
		_board_view.set_controlled_team(team)
		_board_view.set_perspective_for_team(team)
	if _board_view_3d != null:
		_board_view_3d.set_board_state(board, piece_id)
		_board_view_3d.set_controlled_team(team)
		_board_view_3d.set_perspective_for_team(team)
		_board_view_3d.ensure_center_gold_ticks()
		var checked_coord := Vector2i(-1, -1)
		if ChessEngine.is_in_check(board, GameTypes.Team.ALPHA):
			checked_coord = ChessEngine.find_king_coord(board, GameTypes.Team.ALPHA)
		elif ChessEngine.is_in_check(board, GameTypes.Team.BRAVO):
			checked_coord = ChessEngine.find_king_coord(board, GameTypes.Team.BRAVO)
		_board_view_3d.set_checked_king_coord(checked_coord)


func _set_boards_interactive(enabled: bool) -> void:
	if _board_view != null:
		_board_view.set_interactive(enabled)
		if not enabled:
			_board_view.clear_piece_selection()
	if _board_view_3d != null:
		_board_view_3d.set_interactive(enabled)
		if not enabled:
			_board_view_3d.cancel_active_drag()
			_board_view_3d.clear_piece_selection()


func _is_local_turn_local_match() -> bool:
	if _match_manager == null:
		return false
	if _match_manager.get_phase() != MatchManager.TurnPhase.SELECTION:
		return false
	return _match_manager.get_active_team() == _local_team and _match_manager.get_active_seat_id() == HUMAN_PIECE_ID


func _on_match_phase_changed(new_phase: int, _duration: float) -> void:
	if _visual_resolution_remaining > 0.0 and new_phase == MatchManager.TurnPhase.SELECTION:
		_post_resolution_phase = new_phase
		return
	if new_phase == MatchManager.TurnPhase.RESOLUTION:
		return
	_enter_visual_phase(new_phase)


func _enter_visual_phase(phase: int) -> void:
	var board: BoardState = _match_manager.get_board()
	_sync_boards_with_state(board, HUMAN_PIECE_ID, _local_team)

	if phase == MatchManager.TurnPhase.SELECTION:
		if _question_modal != null:
			_question_modal.close_modal()
		if _auction_panel != null:
			_auction_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		_human_acted_this_phase = false
		var can_move: bool = _is_local_turn_local_match()
		_status_key = "BOARD_SELECT_TARGET" if can_move else "STAGE_WAIT_TURN"
		_set_boards_interactive(can_move)
	elif phase == MatchManager.TurnPhase.AUCTION:
		_set_boards_interactive(false)
		_status_key = "PHASE_AUCTION"
	elif phase == MatchManager.TurnPhase.QUESTION:
		_set_boards_interactive(false)
		_status_key = "PHASE_QUESTION"
	elif phase == MatchManager.TurnPhase.PROMOTION:
		_set_boards_interactive(false)
		_status_key = "PHASE_PROMOTION"
	elif phase == MatchManager.TurnPhase.RESOLUTION:
		_set_boards_interactive(false)
		_status_key = "PHASE_RESOLUTION"
	elif phase == MatchManager.TurnPhase.MATCH_OVER:
		_set_boards_interactive(false)
		_status_key = "PHASE_MATCH_OVER"

	_refresh_hud(_match_manager.get_phase_time_remaining(), _match_manager.get_phase_total_duration())


func _on_board_chess_move_selected(from_coord: Vector2i, to_coord: Vector2i) -> void:
	if _is_online_match:
		_online_bridge.request_chess_move(from_coord, to_coord)
		return
	var seat_id: String = _match_manager.get_active_seat_id()
	var res: Dictionary = _match_manager.submit_chess_move(seat_id, from_coord, to_coord)
	if bool(res.get("ok", false)):
		_play_sfx("play_tile_select")
		_sync_boards_with_state(_match_manager.get_board(), HUMAN_PIECE_ID, _local_team)
		_set_boards_interactive(_is_local_turn_local_match())
		_refresh_hud(_match_manager.get_phase_time_remaining(), _match_manager.get_phase_total_duration())


func _on_piece_selection_changed(selected: bool) -> void:
	if _is_online_match:
		if not _online_bridge.is_local_turn_to_move():
			return
	elif not _is_local_turn_local_match():
		return
	_status_key = "BOARD_PIECE_SELECTED_HINT" if selected else "BOARD_SELECT_TARGET"
	if _hud != null:
		_hud.set_status_key(_status_key)


func _build_clash_summary(from_coord: Vector2i, atk_role: int, to_coord: Vector2i, cap_role: int) -> String:
	var from_sq: String = GameTypes.coord_to_algebraic(from_coord)
	var to_sq: String = GameTypes.coord_to_algebraic(to_coord)
	var atk_name: String = _get_role_localized_name(atk_role)
	var cap_name: String = _get_role_localized_name(cap_role)
	var left: String = ("%s %s" % [from_sq, atk_name]).strip_edges()
	var right: String = ("%s %s" % [to_sq, cap_name]).strip_edges()
	return "%s × %s" % [left, right]


func _open_duel_reveal_card(summary: Dictionary) -> void:
	if _turn_reveal_card == null:
		return
	var bank: QuestionBank = _match_manager.get_question_bank() if not _is_online_match else null
	var seats_meta: Dictionary = _online_bridge.get_seats_metadata() if _is_online_match else _match_manager.seats
	_turn_reveal_card.open_reveal(summary, bank, seats_meta, _local_piece_id, not _is_online_match)
	_turn_reveal_card.update_progress(MatchManager.REVEAL_DURATION_SECONDS, MatchManager.REVEAL_DURATION_SECONDS)


func _on_local_quiet_move_executed(move_info: Dictionary) -> void:
	_play_sfx("play_piece_place")
	_sync_boards_with_state(_match_manager.get_board(), HUMAN_PIECE_ID, _local_team)
	if _board_view_3d != null and move_info.has("from") and move_info.has("to"):
		_board_view_3d.set_last_move_coords(move_info["from"] as Vector2i, move_info["to"] as Vector2i)
	var note: String = str(move_info.get("notation", ""))
	if _hud != null and not note.is_empty():
		var mv_team: int = int(move_info.get("team", GameTypes.Team.ALPHA))
		var b: BoardState = _match_manager.get_board()
		var mv_num: int = b.fullmove_number - (1 if mv_team == GameTypes.Team.BRAVO else 0)
		_hud.append_chess_move_log(maxi(1, mv_num), mv_team, note, false, false)
	_set_boards_interactive(_is_local_turn_local_match())
	_refresh_hud(_match_manager.get_phase_time_remaining(), _match_manager.get_phase_total_duration())


func _on_local_auction_started(auc_snap: Dictionary) -> void:
	_set_boards_interactive(false)
	_human_acted_this_phase = false
	var target_c: Vector2i = auc_snap.get("target_coord", Vector2i(-1, -1))
	var from_c: Vector2i = auc_snap.get("from_coord", Vector2i(-1, -1))
	var atk_role: int = int(auc_snap.get("attacker_role", GameTypes.PieceRole.PAWN))
	var cap_role: int = int(auc_snap.get("captured_role", GameTypes.PieceRole.PAWN))
	var coord_txt: String = GameTypes.coord_to_algebraic(target_c)
	var clash_txt: String = _build_clash_summary(from_c, atk_role, target_c, cap_role)
	var my_clk: float = _match_manager.get_team_clock(_local_team)
	var reason_key: String = str(auc_snap.get("reason_key", "AUCTION_REASON_CENTER"))
	if _auction_panel != null:
		_auction_panel.open_panel(coord_txt, my_clk, false, reason_key, clash_txt)
	_play_sfx("play_auction_start")
	_refresh_hud(_match_manager.get_phase_time_remaining(), _match_manager.get_phase_total_duration())


func _on_auction_bid_selected(amount: int) -> void:
	if _is_online_match:
		_online_bridge.request_auction_bid(amount)
		_human_acted_this_phase = true
		return
	var res: Dictionary = _match_manager.submit_auction_bid(_local_team, amount)
	if bool(res.get("ok", false)):
		_human_acted_this_phase = true


func _on_auction_resolved(result: Dictionary) -> void:
	if _auction_panel != null:
		_auction_panel.close_panel()
	var win_team: int = int(result.get("winner_team", GameTypes.Team.NONE))
	var win_bid: int = int(result.get("winning_bid", 0))
	if win_team == GameTypes.Team.NONE:
		_hud.show_info_toast(TranslationServer.translate("AUCTION_RESULT_NONE"))
	else:
		_play_sfx("play_auction_win")
		var t_name: String = TranslationServer.translate("TEAM_ALPHA" if win_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		_hud.show_info_toast(TranslationServer.translate("AUCTION_RESULT_WINNER") % [t_name, win_bid])


func _on_local_duel_started(duel_state: Dictionary) -> void:
	if _auction_panel != null:
		_auction_panel.close_panel()
	if _promotion_panel != null:
		_promotion_panel.close_panel()
	_set_boards_interactive(false)
	_human_acted_this_phase = false
	var q_payload: Dictionary = _match_manager.get_duel_question_for_team(_local_team)
	if q_payload.is_empty():
		return
	_fair_play_guard.configure_match_mode(false, false)
	_fair_play_guard.begin_question()
	_question_modal.set_tactical_tools_state(_match_manager.get_piece_tactical_tools_state(HUMAN_PIECE_ID))
	_question_modal.open_question(q_payload, bool(duel_state.get("is_last_breath", false)), false, duel_state.get("auction_result", {}))
	_question_modal.update_timer(_match_manager.get_team_duel_time_remaining(_local_team), _match_manager.get_team_duel_deadline(_local_team))
	_play_sfx("play_question_open")
	_refresh_hud(_match_manager.get_phase_time_remaining(), _match_manager.get_phase_total_duration())


func _on_modal_answer_submitted(answer: Variant, response_time_ms: int) -> void:
	var fp_flags: Dictionary = _fair_play_guard.get_fair_play_flags()
	_fair_play_guard.mark_answer_submitted()
	if _is_online_match:
		_online_bridge.request_duel_answer(answer, response_time_ms, fp_flags)
		_human_acted_this_phase = true
		return
	var res: Dictionary = _match_manager.submit_answer(HUMAN_PIECE_ID, answer, response_time_ms, fp_flags)
	if bool(res.get("ok", false)):
		_human_acted_this_phase = true


func _on_local_promotion_requested(_piece_id: String, team: int) -> void:
	if _auction_panel != null:
		_auction_panel.close_panel()
	_set_boards_interactive(false)
	var is_mine: bool = (team == _local_team)
	if is_mine and _auto_queen_enabled:
		_match_manager.submit_promotion_choice(HUMAN_PIECE_ID, GameTypes.PieceRole.QUEEN)
		return
	if _promotion_panel != null:
		_promotion_panel.open_panel(is_mine)


func _on_promotion_selected(chosen_role: int) -> void:
	if _is_online_match:
		_online_bridge.request_promotion_choice(chosen_role)
		return
	_match_manager.submit_promotion_choice(HUMAN_PIECE_ID, chosen_role)


func _on_piece_promoted(piece_id: String, new_role: int) -> void:
	if _promotion_panel != null:
		_promotion_panel.close_panel()
	_play_sfx("play_promotion")
	var sq_str: String = ""
	var board: BoardState = _online_bridge.get_display_board() if _is_online_match else _match_manager.get_board()
	_sync_boards_with_state(board, _local_piece_id if _is_online_match else HUMAN_PIECE_ID, _local_team)
	if board != null:
		var piece: BoardState.PieceState = board.get_piece(piece_id)
		if piece != null:
			sq_str = GameTypes.coord_to_algebraic(piece.coord)
			if _board_view != null:
				_board_view.trigger_promotion_glow(piece.coord)
			if _board_view_3d != null:
				_board_view_3d.trigger_promotion_glow(piece.coord)
	var promo_key: String = "PROMOTION_TOAST_QUEEN"
	match new_role:
		GameTypes.PieceRole.ROOK:
			promo_key = "PROMOTION_TOAST_ROOK"
		GameTypes.PieceRole.BISHOP:
			promo_key = "PROMOTION_TOAST_BISHOP"
		GameTypes.PieceRole.KNIGHT:
			promo_key = "PROMOTION_TOAST_KNIGHT"
	var promo_txt: String = TranslationServer.translate(promo_key)
	if promo_txt == promo_key:
		var pawn_lbl: String = GameTypes.translate_piece_role(GameTypes.PieceRole.PAWN)
		var target_lbl: String = GameTypes.translate_piece_role(new_role)
		promo_txt = "%s -> %s!" % [pawn_lbl, target_lbl]
	var toast_msg: String = ("%s (%s)" % [promo_txt, sq_str]) if not sq_str.is_empty() else promo_txt
	_hud.show_info_toast(toast_msg)


func _on_turn_resolved(summary: Dictionary) -> void:
	if _question_modal != null:
		_question_modal.close_modal()
	if _auction_panel != null:
		_auction_panel.close_panel()
	_set_boards_interactive(false)
	_sync_boards_with_state(_match_manager.get_board(), HUMAN_PIECE_ID, _local_team)

	var parried: bool = bool(summary.get("parried", false))
	var mv: Dictionary = summary.get("move", {})
	if _board_view_3d != null and not parried and mv.has("from") and mv.has("to"):
		_board_view_3d.set_last_move_coords(mv["from"] as Vector2i, mv["to"] as Vector2i)
	var note: String = str(mv.get("notation", "")).replace(" (BLOK)", "").strip_edges()
	var mv_team: int = int(summary.get("attacker_team", mv.get("team", GameTypes.Team.ALPHA)))
	var mv_num: int = int(summary.get("move_number", _match_manager.get_board().fullmove_number))
	if parried:
		_play_sfx("play_defense_block")
		var parry_fmt: String = TranslationServer.translate("HUD_TOAST_PARRY_FMT")
		_hud.show_info_toast((parry_fmt % note) if parry_fmt != "HUD_TOAST_PARRY_FMT" else ("%s %s" % [TranslationServer.translate("DUEL_PARRY_BANG"), note]))
		if _board_view_3d != null and mv.has("piece_id") and mv.has("from") and mv.has("to"):
			_board_view_3d.trigger_parry_recoil_animation(str(mv["piece_id"]), mv["from"], mv["to"])
	else:
		_play_sfx("play_tile_capture")
		var cap_fmt: String = TranslationServer.translate("HUD_TOAST_CAPTURE_FMT")
		if cap_fmt != "HUD_TOAST_CAPTURE_FMT" and not note.is_empty():
			_hud.show_info_toast(cap_fmt % note)
		if _board_view_3d != null and mv.has("to"):
			_board_view_3d.trigger_tile_capture_sparkle(mv["to"], mv_team)

	if _hud != null and not note.is_empty():
		_hud.append_chess_move_log(maxi(1, mv_num), mv_team, note, not parried, parried)

	if _match_manager.get_phase() == MatchManager.TurnPhase.MATCH_OVER:
		return
	if bool(summary.get("needs_promotion", false)):
		return

	_visual_resolution_remaining = MatchManager.REVEAL_DURATION_SECONDS
	_post_resolution_phase = _match_manager.get_phase()
	_open_duel_reveal_card(summary)
	_refresh_hud(_visual_resolution_remaining, MatchManager.REVEAL_DURATION_SECONDS)


func _on_reveal_continue_requested() -> void:
	if _turn_reveal_card != null:
		_turn_reveal_card.close_reveal()
	if _hud != null:
		_hud.hide_resolution_summary()
	_visual_resolution_remaining = 0.0
	if _is_online_match:
		_online_bridge.request_dismiss_resolution()
		_enter_online_visual_phase(_online_bridge.get_current_phase())
	else:
		_match_manager.dismiss_resolution()
		_enter_visual_phase(_match_manager.get_phase())


func _on_offer_draw_requested() -> void:
	if _is_online_match:
		_online_bridge.request_draw_offer()
		_hud.show_info_toast(TranslationServer.translate("DRAW_OFFER_SENT"))
		return
	_match_manager.offer_draw(HUMAN_PIECE_ID)
	var accepts: bool = _bot_ai.evaluate_draw_offer(_match_manager.get_board(), GameTypes.Team.BRAVO)
	_match_manager.respond_draw("bravo_0", accepts)
	if not accepts:
		_hud.show_info_toast(TranslationServer.translate("DRAW_OFFER_DECLINED"))


func _on_draw_response_submitted(accept: bool) -> void:
	_hud.hide_draw_offer_bar()
	if _is_online_match:
		_online_bridge.request_draw_response(accept)
		return
	_match_manager.respond_draw(HUMAN_PIECE_ID, accept)


func _on_draw_offer_received(from_team: int, from_seat_id: String) -> void:
	if _hud == null:
		return
	if from_team != _local_team:
		var sender_lbl: String = TranslationServer.translate("TEAM_ALPHA" if from_team == GameTypes.Team.ALPHA else "TEAM_BRAVO")
		if not from_seat_id.is_empty():
			sender_lbl = "%s (%s)" % [sender_lbl, from_seat_id]
		_hud.show_draw_offer_bar(sender_lbl, true)


func _on_draw_offer_cleared() -> void:
	if _hud != null:
		_hud.hide_draw_offer_bar()


func _on_team_signal_requested(signal_id: int) -> void:
	if _is_online_match:
		_online_bridge.request_team_signal(signal_id)
		return
	_match_manager.send_team_signal(HUMAN_PIECE_ID, signal_id)


func _on_local_team_signal_emitted(team: int, piece_id: String, signal_id: int) -> void:
	if team == _local_team and _hud != null:
		_hud.show_team_signal_toast(piece_id, signal_id)
		_play_sfx("play_team_signal")


func _on_surrender_requested() -> void:
	if _surrender_confirm_overlay != null:
		_refresh_surrender_confirm_texts()
		_surrender_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
		_surrender_confirm_overlay.visible = true
		return
	_on_surrender_confirm_accepted()


func _on_surrender_confirm_accepted() -> void:
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
		_surrender_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _is_online_match:
		_online_bridge.request_resign()
		return
	_match_manager.request_surrender(HUMAN_PIECE_ID)


func _on_surrender_confirm_cancelled() -> void:
	if _surrender_confirm_overlay != null:
		_surrender_confirm_overlay.visible = false
		_surrender_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_duel_question_updated(duel_state: Dictionary) -> void:
	if _question_modal != null and _question_modal.visible:
		_question_modal.replace_question_payload(duel_state)
	if not _is_online_match and _match_manager != null:
		var ts: Dictionary = _match_manager.get_piece_tactical_tools_state(HUMAN_PIECE_ID)
		if _hud != null:
			_hud.update_tactical_tools(ts)
		if _question_modal != null:
			_question_modal.set_tactical_tools_state(ts)


func _on_tactical_tool_requested(slot_idx: int) -> void:
	_on_tactical_tool_with_param_requested(slot_idx, "")


func _on_tactical_tool_with_param_requested(slot_idx: int, extra_param: String) -> void:
	if _is_online_match:
		_online_bridge.request_tactical_tool(slot_idx, extra_param)
		return
	var res: Dictionary = _match_manager.use_tactical_tool(HUMAN_PIECE_ID, slot_idx, extra_param)
	if bool(res.get("ok", false)):
		_apply_tactical_tool_feedback(res)
		_refresh_hud(_match_manager.get_phase_time_remaining(), _match_manager.get_phase_total_duration())


func _on_online_tactical_tool_applied(piece_id: String, result: Dictionary) -> void:
	if piece_id != _local_piece_id:
		return
	if bool(result.get("ok", false)):
		_apply_tactical_tool_feedback(result)


func _apply_tactical_tool_feedback(res: Dictionary) -> void:
	if res.has("tools_state") and res["tools_state"] is Dictionary:
		var ts: Dictionary = res["tools_state"] as Dictionary
		if _hud != null:
			_hud.update_tactical_tools(ts)
		if _question_modal != null:
			_question_modal.set_tactical_tools_state(ts)
	if _question_modal == null or not _question_modal.visible:
		return
	var eff: String = str(res.get("seal_id", res.get("effect", "")))
	if res.has("eliminated_indices"):
		_question_modal.apply_bishop_elimination(res["eliminated_indices"])
	elif res.has("numeric_range") and res["numeric_range"] is Dictionary:
		var nr: Dictionary = res["numeric_range"] as Dictionary
		var rng_msg: String = "%s–%s %s" % [str(nr.get("min_val", "")), str(nr.get("max_val", "")), str(nr.get("unit", ""))]
		_question_modal.set_hint_text(rng_msg)
	elif res.has("double_answer_active") and bool(res.get("double_answer_active", false)):
		_question_modal.set_double_answer_active(true)
		var da_msg: String = TranslationServer.translate("SEAL_OPP_Q_NAME")
		_question_modal.set_hint_text(da_msg if da_msg != "SEAL_OPP_Q_NAME" else "Çift Tercih aktif!")
	elif res.has("hint_text"):
		_question_modal.set_hint_text(str(res["hint_text"]))
	elif eff == "strategist_time" or eff == "extra_time":
		var t_msg: String = TranslationServer.translate("SEAL_STR_Q_NAME")
		_question_modal.set_hint_text((t_msg if t_msg != "SEAL_STR_Q_NAME" else "+6 sn") + "!")
	elif not bool(res.get("replace_question", false)):
		var nk: String = str(res.get("name_key", ""))
		if not nk.is_empty():
			var tr_n: String = TranslationServer.translate(nk)
			_question_modal.set_hint_text((tr_n if tr_n != nk else nk) + " [OK]")
	_play_sfx("play_shield_gain")


func _on_match_ended(winner_team: int, reason: String) -> void:
	_visual_resolution_remaining = 0.0
	_match_over_reason = reason
	if winner_team == GameTypes.Team.ALPHA or winner_team == GameTypes.Team.BRAVO:
		_local_series_wins[winner_team] = int(_local_series_wins.get(winner_team, 0)) + 1
	_force_close_all_match_popups()
	_set_boards_interactive(false)
	_fair_play_guard.end_question()
	_reset_match_over_review_state(false)
	_update_match_over_texts(winner_team)
	_refresh_match_over_online_controls()
	_update_match_over_card_width()
	_match_over_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_match_over_overlay.visible = true
	UiStyle.animate_modal_open(_match_over_card, 0.18)
	_refresh_hud(0.0, 0.0)
	_play_sfx("play_victory" if winner_team == _local_team else "play_defeat")


func _refresh_hud(time_remaining: float, phase_duration: float) -> void:
	if _hud == null or _match_manager == null:
		return
	var snap: Dictionary = _match_manager.get_stage_snapshot()
	var mats: Dictionary = snap.get("material", {})
	_hud.update_v3_match_hud(snap, _local_team, time_remaining, phase_duration, _status_key)
	_hud.update_grandmaster_clocks(
		float(snap.get("alpha_clock", 600.0)),
		float(snap.get("bravo_clock", 600.0)),
		int(snap.get("active_team", GameTypes.Team.ALPHA)),
		bool(snap.get("alpha_in_check", false)),
		bool(snap.get("bravo_in_check", false)),
		_match_manager.get_board().captured_pieces,
		int(mats.get("diff", 0))
	)
	_hud.update_tactical_tools(_match_manager.get_piece_tactical_tools_state(HUMAN_PIECE_ID))
	if _momentum_bar != null:
		_momentum_bar.update_from_chess_eval(int(snap.get("eval_cp", 0)))


# --- Online Match Handlers ---

func _process_online_match(delta: float) -> void:
	if _online_bridge.is_host_authoritative():
		_online_bridge.process_host_tick(delta)
	else:
		_online_bridge.process_client_tick(delta)

	if _visual_resolution_remaining > 0.0:
		_visual_resolution_remaining = maxf(0.0, _visual_resolution_remaining - delta)
		if _turn_reveal_card != null and _turn_reveal_card.visible:
			_turn_reveal_card.update_progress(_visual_resolution_remaining, MatchManager.REVEAL_DURATION_SECONDS)
		_refresh_online_hud(_visual_resolution_remaining, MatchManager.REVEAL_DURATION_SECONDS)
		if _visual_resolution_remaining <= 0.0:
			if _turn_reveal_card != null:
				_turn_reveal_card.close_reveal()
			if _hud != null:
				_hud.hide_resolution_summary()
			_enter_online_visual_phase(_online_bridge.get_current_phase())
		return

	var phase: int = _online_bridge.get_current_phase()
	if phase == MatchManager.TurnPhase.MATCH_OVER:
		return

	var remaining: float = _online_bridge.get_phase_time_remaining()
	var total_dur: float = _online_bridge.get_phase_duration()
	_refresh_online_hud(remaining, total_dur)
	if _question_modal != null and _question_modal.visible:
		_question_modal.update_timer(remaining, total_dur)
	if _auction_panel != null and _auction_panel.visible:
		_auction_panel.update_timer(remaining, total_dur)


func _on_online_match_started(_roster: Dictionary, my_piece_id: String, my_team: int) -> void:
	_is_online_match = true
	_local_piece_id = my_piece_id if not my_piece_id.is_empty() else "alpha_0"
	_local_team = my_team if my_team != GameTypes.Team.NONE else GameTypes.Team.ALPHA
	_online_last_visual_phase = -1
	_match_over_reason = ""
	_visual_resolution_remaining = 0.0
	_human_acted_this_phase = false

	_force_close_all_match_popups()
	_reset_match_over_review_state(true)
	_fair_play_guard.configure_match_mode(true, _online_bridge != null and _online_bridge.has_human_opponent())
	_fair_play_guard.reset_match()
	_play_again_button.visible = false
	if _return_lobby_button != null:
		_return_lobby_button.visible = false
	if _match_over_waiting_label != null:
		_match_over_waiting_label.visible = false
	_hud.hide_team_signal_toast()
	_hud.reset_match_feed()
	_hud.set_online_mode(true)

	_show_screen(ScreenState.IN_MATCH)
	var initial_phase: int = _online_bridge.get_current_phase()
	if initial_phase < 0 or initial_phase > MatchManager.TurnPhase.MATCH_OVER:
		initial_phase = MatchManager.TurnPhase.SELECTION
	_enter_online_visual_phase(initial_phase)


func _on_online_state_synced(phase: int, remaining: float, dur: float, _turn_num: int) -> void:
	if not _is_online_match:
		return
	if phase == MatchManager.TurnPhase.MATCH_OVER:
		_visual_resolution_remaining = 0.0
		if _online_last_visual_phase != MatchManager.TurnPhase.MATCH_OVER or not _match_over_overlay.visible:
			_enter_online_visual_phase(MatchManager.TurnPhase.MATCH_OVER)
		_refresh_online_hud(0.0, dur)
		return
	if _visual_resolution_remaining > 0.0:
		return
	var board: BoardState = _online_bridge.get_display_board()
	_sync_boards_with_state(board, _local_piece_id, _local_team)
	if phase != _online_last_visual_phase:
		_enter_online_visual_phase(phase)
	else:
		_set_boards_interactive(_online_bridge.is_local_turn_to_move())
	_refresh_online_hud(remaining, dur)


func _enter_online_visual_phase(phase: int) -> void:
	_online_last_visual_phase = phase
	var board: BoardState = _online_bridge.get_display_board()
	_sync_boards_with_state(board, _local_piece_id, _local_team)

	if phase == MatchManager.TurnPhase.MATCH_OVER:
		_force_close_all_match_popups()
		_set_boards_interactive(false)
		return
	if phase == MatchManager.TurnPhase.SELECTION:
		if _question_modal != null:
			_question_modal.close_modal()
		if _auction_panel != null:
			_auction_panel.close_panel()
		if _promotion_panel != null:
			_promotion_panel.close_panel()
		_human_acted_this_phase = false
		var can_move: bool = _online_bridge.is_local_turn_to_move()
		_status_key = "BOARD_SELECT_TARGET" if can_move else "STAGE_WAIT_TURN"
		_set_boards_interactive(can_move)
	else:
		_set_boards_interactive(false)
	_refresh_online_hud(_online_bridge.get_phase_time_remaining(), _online_bridge.get_phase_duration())


func _on_online_quiet_move_received(move_info: Dictionary) -> void:
	if not _is_online_match:
		return
	_play_sfx("play_piece_place")
	var board: BoardState = _online_bridge.get_display_board()
	_sync_boards_with_state(board, _local_piece_id, _local_team)
	var note: String = str(move_info.get("notation", ""))
	if _hud != null and not note.is_empty():
		var mv_team: int = int(move_info.get("team", GameTypes.Team.ALPHA))
		var mv_num: int = (board.fullmove_number - (1 if mv_team == GameTypes.Team.BRAVO else 0)) if board != null else 1
		_hud.append_chess_move_log(maxi(1, mv_num), mv_team, note, false, false)
	_set_boards_interactive(_online_bridge.is_local_turn_to_move())


func _on_online_auction_started(auc_snap: Dictionary) -> void:
	if not _is_online_match:
		return
	_set_boards_interactive(false)
	var target_c: Vector2i = auc_snap.get("target_coord", Vector2i(-1, -1))
	var from_c: Vector2i = auc_snap.get("from_coord", Vector2i(-1, -1))
	var atk_role: int = int(auc_snap.get("attacker_role", GameTypes.PieceRole.PAWN))
	var cap_role: int = int(auc_snap.get("captured_role", GameTypes.PieceRole.PAWN))
	var coord_txt: String = GameTypes.coord_to_algebraic(target_c)
	var clash_txt: String = _build_clash_summary(from_c, atk_role, target_c, cap_role)
	var snap: Dictionary = _online_bridge.get_stage_snapshot()
	var my_clk: float = float(snap.get("alpha_clock" if _local_team == GameTypes.Team.ALPHA else "bravo_clock", 600.0))
	var reason_key: String = str(auc_snap.get("reason_key", "AUCTION_REASON_CENTER"))
	if _auction_panel != null:
		_auction_panel.open_panel(coord_txt, my_clk, false, reason_key, clash_txt)
	_play_sfx("play_auction_start")


func _on_online_question_received(payload: Dictionary, is_final: bool, can_bishop_support: bool) -> void:
	if not _is_online_match:
		return
	if _auction_panel != null:
		_auction_panel.close_panel()
	_set_boards_interactive(false)
	if payload.is_empty():
		_question_modal.close_modal()
		return
	_fair_play_guard.configure_match_mode(true, _online_bridge.has_human_opponent())
	_fair_play_guard.begin_question()
	var snap: Dictionary = _online_bridge.get_stage_snapshot()
	var tt_all: Dictionary = snap.get("tactical_tools", {}) as Dictionary
	if tt_all.has(_local_piece_id):
		_question_modal.set_tactical_tools_state(DoctrineManager.normalize_tactical_tools_state(tt_all[_local_piece_id] as Dictionary, _selected_human_role))
	else:
		_question_modal.set_tactical_tools_state(DoctrineManager.build_default_tactical_tools_state(_selected_human_role, _local_piece_id))
	_question_modal.open_question(payload, is_final, can_bishop_support, _online_bridge.get_last_auction_summary())
	_play_sfx("play_question_open")


func _on_online_promotion_requested(_piece_id: String, team: int) -> void:
	if not _is_online_match:
		return
	_set_boards_interactive(false)
	var is_mine: bool = (team == _local_team)
	if is_mine and _auto_queen_enabled:
		_online_bridge.request_promotion_choice(GameTypes.PieceRole.QUEEN)
		return
	if _promotion_panel != null:
		_promotion_panel.open_panel(is_mine)


func _on_online_turn_resolution(summary: Dictionary, next_phase: int) -> void:
	if not _is_online_match:
		return
	if _question_modal != null:
		_question_modal.close_modal()
	if _auction_panel != null:
		_auction_panel.close_panel()
	_set_boards_interactive(false)
	var board: BoardState = _online_bridge.get_display_board()
	_sync_boards_with_state(board, _local_piece_id, _local_team)
	var parried: bool = bool(summary.get("parried", false))
	var mv: Dictionary = summary.get("move", {})
	if _board_view_3d != null and not parried and mv.has("from") and mv.has("to"):
		_board_view_3d.set_last_move_coords(mv["from"] as Vector2i, mv["to"] as Vector2i)
	var note: String = str(mv.get("notation", "")).replace(" (BLOK)", "").strip_edges()
	var mv_team: int = int(summary.get("attacker_team", mv.get("team", GameTypes.Team.ALPHA)))
	var mv_num: int = int(summary.get("move_number", board.fullmove_number if board != null else 1))
	if parried:
		_play_sfx("play_defense_block")
		var parry_fmt: String = TranslationServer.translate("HUD_TOAST_PARRY_FMT")
		_hud.show_info_toast((parry_fmt % note) if parry_fmt != "HUD_TOAST_PARRY_FMT" else ("%s %s" % [TranslationServer.translate("DUEL_PARRY_BANG"), note]))
	else:
		_play_sfx("play_tile_capture")
		var cap_fmt: String = TranslationServer.translate("HUD_TOAST_CAPTURE_FMT")
		if cap_fmt != "HUD_TOAST_CAPTURE_FMT" and not note.is_empty():
			_hud.show_info_toast(cap_fmt % note)
	if _hud != null and not note.is_empty():
		_hud.append_chess_move_log(maxi(1, mv_num), mv_team, note, not parried, parried)
	if next_phase == MatchManager.TurnPhase.MATCH_OVER or bool(summary.get("needs_promotion", false)):
		return
	_visual_resolution_remaining = MatchManager.REVEAL_DURATION_SECONDS
	_open_duel_reveal_card(summary)


func _on_online_match_ended(winner_team: int, reason: String, final_turn: int) -> void:
	if not _is_online_match:
		return
	_online_final_turn = final_turn
	_match_over_reason = reason
	_online_last_visual_phase = MatchManager.TurnPhase.MATCH_OVER
	_visual_resolution_remaining = 0.0
	_force_close_all_match_popups()
	_set_boards_interactive(false)
	_fair_play_guard.end_question()
	_reset_match_over_review_state(false)
	_update_match_over_texts(winner_team)
	_update_match_over_card_width()
	_refresh_match_over_online_controls()
	_match_over_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_match_over_overlay.visible = true
	UiStyle.animate_modal_open(_match_over_card, 0.18)
	_refresh_online_hud(0.0, 0.0)
	_play_sfx("play_victory" if winner_team == _local_team else "play_defeat")


func _on_online_server_warning(reason_key: String) -> void:
	if _hud != null:
		var msg: String = TranslationServer.translate(reason_key)
		_hud.show_info_toast(msg if msg != reason_key else reason_key)


func _refresh_online_hud(time_remaining: float, phase_duration: float) -> void:
	if _hud == null or _online_bridge == null:
		return
	var snap: Dictionary = _online_bridge.get_stage_snapshot()
	var board: BoardState = _online_bridge.get_display_board()
	var mats: Dictionary = snap.get("material", {})
	_hud.update_v3_match_hud(snap, _local_team, time_remaining, phase_duration, _status_key)
	_hud.update_grandmaster_clocks(
		float(snap.get("alpha_clock", 600.0)),
		float(snap.get("bravo_clock", 600.0)),
		int(snap.get("active_team", GameTypes.Team.ALPHA)),
		bool(snap.get("alpha_in_check", false)),
		bool(snap.get("bravo_in_check", false)),
		board.captured_pieces if board != null else {},
		int(mats.get("diff", 0))
	)
	var tt_all: Dictionary = snap.get("tactical_tools", {}) as Dictionary
	var ts_local: Dictionary = (
		DoctrineManager.normalize_tactical_tools_state(tt_all[_local_piece_id] as Dictionary, _selected_human_role)
		if tt_all.has(_local_piece_id)
		else DoctrineManager.build_default_tactical_tools_state(_selected_human_role, _local_piece_id)
	)
	_hud.update_tactical_tools(ts_local)
	if _question_modal != null and _question_modal.visible:
		_question_modal.set_tactical_tools_state(ts_local)
	if _momentum_bar != null:
		_momentum_bar.update_from_chess_eval(int(snap.get("eval_cp", 0)))


func _refresh_match_over_online_controls() -> void:
	if not _is_online_match:
		_play_again_button.visible = true
		_play_again_button.disabled = false
		if _return_lobby_button != null:
			_return_lobby_button.visible = false
		if _match_over_waiting_label != null:
			_match_over_waiting_label.visible = false
		return

	var can_rematch: bool = _network_manager != null and _network_manager.can_local_start_match()
	_play_again_button.visible = can_rematch
	_play_again_button.disabled = not can_rematch
	if _return_lobby_button != null:
		_return_lobby_button.visible = can_rematch
		_return_lobby_button.disabled = not can_rematch
	if _match_over_waiting_label != null:
		_match_over_waiting_label.text = TranslationServer.translate("MATCH_OVER_WAITING_HOST")
		_match_over_waiting_label.visible = not can_rematch


func _on_network_lobby_state_changed(_snapshot: Dictionary) -> void:
	if _is_online_match and _match_over_overlay != null and _match_over_overlay.visible:
		_refresh_match_over_online_controls()


func _on_play_again_pressed() -> void:
	if _is_online_match:
		_online_bridge.request_rematch()
		return
	_start_new_match(_selected_human_role)


func _on_return_lobby_pressed() -> void:
	if _is_online_match:
		_online_bridge.request_return_to_lobby()


func _on_online_returned_to_lobby() -> void:
	_is_online_match = false
	_visual_resolution_remaining = 0.0
	_force_close_all_match_popups()
	_hud.set_online_mode(false)
	_online_lobby_view.show_connected_room()
	_show_screen(ScreenState.ONLINE_LOBBY)


func _on_network_connection_lost(_reason_key: String) -> void:
	if _is_online_match:
		_is_online_match = false
		_online_bridge.stop_match()
		_hud.set_online_mode(false)
		_show_screen(ScreenState.ONLINE_LOBBY)


# --- Match Over, Stats & Share ---

func _update_match_over_texts(winner_team: int) -> void:
	_match_over_winner_team = winner_team
	if winner_team == GameTypes.Team.NONE:
		_winner_label.text = TranslationServer.translate("MATCH_OVER_DRAW_TITLE")
		_winner_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	elif winner_team == GameTypes.Team.ALPHA:
		_winner_label.text = TranslationServer.translate("GAME_WIN_ALPHA")
		_winner_label.add_theme_color_override("font_color", UiStyle.TEAM_ALPHA)
	else:
		_winner_label.text = TranslationServer.translate("GAME_WIN_BRAVO")
		_winner_label.add_theme_color_override("font_color", UiStyle.TEAM_BRAVO)

	if _match_over_reason_label != null:
		var reason_key: String = ""
		match _match_over_reason:
			"checkmate": reason_key = "MATCH_END_CHECKMATE"
			"stalemate": reason_key = "MATCH_END_STALEMATE"
			"timeout": reason_key = "MATCH_END_TIMEOUT"
			"resign", "surrender": reason_key = "MATCH_END_RESIGN"
			"draw_agreement", "insufficient_material", "threefold_repetition", "fifty_move_rule": reason_key = "MATCH_END_DRAW"
		if not reason_key.is_empty():
			_match_over_reason_label.text = TranslationServer.translate(reason_key)
			_match_over_reason_label.visible = true
		else:
			_match_over_reason_label.visible = false

	var move_count: int = _online_final_turn if _is_online_match else _match_manager.get_board().fullmove_number
	var sum_fmt: String = TranslationServer.translate("GAME_FINAL_SUMMARY_V3")
	_summary_label.text = (sum_fmt % move_count) if sum_fmt != "GAME_FINAL_SUMMARY_V3" else (TranslationServer.translate("GAME_FINAL_SUMMARY") % move_count)

	var stats_dict: Dictionary = (
		_online_bridge.get_final_stats_dict()
		if _is_online_match
		else _match_manager.get_match_stats().to_dict()
	)
	_cached_match_over_stats = stats_dict
	_render_match_over_stats(stats_dict)
	_render_match_over_answers(stats_dict)
	_update_match_over_tabs(stats_dict)
	if _share_result_button != null:
		_share_result_button.text = TranslationServer.translate("UI_BTN_SHARE_RESULT")
	_play_again_button.text = TranslationServer.translate("UI_BTN_REMATCH" if _is_online_match else "UI_BTN_PLAY_AGAIN")
	if _return_lobby_button != null:
		_return_lobby_button.text = TranslationServer.translate("UI_BTN_RETURN_LOBBY")
	if _main_menu_button != null:
		_main_menu_button.text = TranslationServer.translate("UI_BTN_MAIN_MENU")


func _render_match_over_stats(stats_dict: Dictionary) -> void:
	if _stats_container == null or _stats_panel == null:
		return
	for child: Node in _stats_container.get_children():
		_stats_container.remove_child(child)
		child.queue_free()
	var seats: Dictionary = stats_dict.get("seats", {})
	if seats.is_empty():
		_stats_panel.visible = false
		return

	var team_totals: Dictionary = {
		GameTypes.Team.ALPHA: {"moves": 0, "ok": 0, "all": 0, "parries": 0, "auctions": 0, "ms": 0, "timed": 0, "name": ""},
		GameTypes.Team.BRAVO: {"moves": 0, "ok": 0, "all": 0, "parries": 0, "auctions": 0, "ms": 0, "timed": 0, "name": ""},
	}
	for seat_id: String in seats.keys():
		var entry: Dictionary = seats[seat_id] as Dictionary
		var team_id: int = int(entry.get("team", GameTypes.Team.BRAVO if seat_id.begins_with("bravo") else GameTypes.Team.ALPHA))
		if not team_totals.has(team_id):
			team_id = GameTypes.Team.ALPHA
		var agg: Dictionary = team_totals[team_id]
		agg["moves"] = int(agg["moves"]) + int(entry.get("moves_played", 0))
		agg["ok"] = int(agg["ok"]) + int(entry.get("questions_correct", 0))
		agg["all"] = int(agg["all"]) + int(entry.get("questions_answered", 0))
		agg["parries"] = int(agg["parries"]) + int(entry.get("parries_won", 0))
		agg["auctions"] = int(agg["auctions"]) + int(entry.get("auctions_won", 0))
		agg["ms"] = int(agg["ms"]) + int(entry.get("total_response_time_ms", 0))
		agg["timed"] = int(agg["timed"]) + int(entry.get("timed_answers_count", 0))
		if str(agg["name"]).is_empty():
			var d_name: String = str(entry.get("display_name", "")).strip_edges()
			if not d_name.is_empty():
				agg["name"] = d_name
		team_totals[team_id] = agg

	var cards_row := HBoxContainer.new()
	cards_row.name = "TeamStatsSideBySide"
	cards_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 10)
	_stats_container.add_child(cards_row)

	var speed_lbl: String = TranslationServer.translate("STAT_AVG_SPEED")
	if speed_lbl == "STAT_AVG_SPEED":
		speed_lbl = "Ort. Hız"

	for team_id: int in [GameTypes.Team.ALPHA, GameTypes.Team.BRAVO]:
		var agg: Dictionary = team_totals[team_id]
		var is_alpha: bool = (team_id == GameTypes.Team.ALPHA)
		var accent_col: Color = UiStyle.ACCENT_GOLD if is_alpha else UiStyle.TEAM_BRAVO
		var hdr_col: Color = UiStyle.TEAM_ALPHA if is_alpha else Color("#D8828B")
		var card := PanelContainer.new()
		card.name = "StatsCard_Alpha" if is_alpha else "StatsCard_Bravo"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var card_sb := UiStyle.make_museum_modal_panel(12, 10, accent_col)
		card_sb.bg_color = UiStyle.BG_ELEVATED
		card_sb.shadow_size = 0
		card.add_theme_stylebox_override("panel", card_sb)

		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var t_lbl: String = TranslationServer.translate("HUD_WHITE_ALPHA" if is_alpha else "HUD_BLACK_BRAVO")
		var disp_name: String = str(agg["name"]).strip_edges()
		var hdr := Label.new()
		hdr.text = ("%s" % t_lbl) if disp_name.is_empty() else ("%s — %s" % [t_lbl, disp_name])
		hdr.add_theme_font_size_override("font_size", 12)
		hdr.add_theme_color_override("font_color", hdr_col)
		hdr.clip_text = true
		hdr.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		UiStyle.apply_display_font(hdr, true)
		cv.add_child(hdr)

		var div := ColorRect.new()
		div.custom_minimum_size = Vector2(0, 1)
		div.color = UiStyle.BORDER_SUBTLE
		cv.add_child(div)

		var q_ok: int = int(agg["ok"])
		var q_all: int = int(agg["all"])
		var acc_pct: int = MatchStats.compute_accuracy_percent(q_ok, q_all)
		var timed_cnt: int = int(agg["timed"])
		var avg_str: String = ("%.1f sn" % (float(agg["ms"]) / float(timed_cnt) / 1000.0)) if timed_cnt > 0 else "—"

		var rows_data: Array[Array] = [
			[TranslationServer.translate("STAT_MOVES"), str(int(agg["moves"]))],
			[TranslationServer.translate("STAT_ACCURACY"), "%d%% (%d/%d)" % [acc_pct, q_ok, q_all]],
			[TranslationServer.translate("STAT_PARRIES"), str(int(agg["parries"]))],
			[TranslationServer.translate("STAT_AUCTIONS"), str(int(agg["auctions"]))],
			[speed_lbl, avg_str],
		]
		for row_pair: Array in rows_data:
			var r_hbox := HBoxContainer.new()
			var k_lbl := Label.new()
			k_lbl.text = str(row_pair[0])
			k_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			k_lbl.add_theme_font_size_override("font_size", 11)
			k_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
			r_hbox.add_child(k_lbl)
			var v_lbl := Label.new()
			v_lbl.text = str(row_pair[1])
			v_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			v_lbl.add_theme_font_size_override("font_size", 11)
			v_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
			UiStyle.apply_tabular_nums(v_lbl)
			r_hbox.add_child(v_lbl)
			cv.add_child(r_hbox)

		cards_row.add_child(card)
	_stats_panel.visible = true


func _render_match_over_answers(stats_dict: Dictionary) -> void:
	if _answers_list == null:
		return
	for child: Node in _answers_list.get_children():
		child.queue_free()
	var seats: Dictionary = stats_dict.get("seats", {})
	var entry: Dictionary = seats.get(_local_piece_id, {}) as Dictionary
	var history: Array = entry.get("answer_history", []) as Array
	var bank: QuestionBank = _match_manager.get_question_bank()
	if bank.get_question_count() == 0:
		bank.load_from_file()
	var loc: String = _get_active_locale()
	var shown_count: int = 0
	for item_v: Variant in history:
		if not (item_v is Dictionary):
			continue
		var item: Dictionary = item_v as Dictionary
		var is_ok: bool = bool(item.get("is_correct", false))
		if _review_wrong_only and is_ok:
			continue
		shown_count += 1
		var mv_num: int = int(item.get("move_number", item.get("turn", 1)))
		var q_id: String = str(item.get("question_id", ""))
		var cat: String = str(item.get("category", ""))
		var q_text: String = str(item.get("question_text", "")).strip_edges()
		var p_ans_text: String = str(item.get("player_answer_text", "")).strip_edges()
		var opp_ans_text: String = str(item.get("opponent_answer_text", "")).strip_edges()
		var c_ans_text: String = str(item.get("correct_answer_text", "")).strip_edges()
		var resp_sec: float = float(item.get("response_time", float(item.get("response_time_ms", 0)) / 1000.0))

		if not q_id.is_empty() and (q_text.is_empty() or p_ans_text.is_empty() or c_ans_text.is_empty() or cat.is_empty()):
			var raw_q: Dictionary = bank.get_question_raw(q_id)
			var loc_q: Dictionary = bank.get_localized_question(q_id, loc)
			if cat.is_empty():
				cat = str(raw_q.get("category", ""))
			if q_text.is_empty():
				q_text = str(loc_q.get("prompt", ""))
			if p_ans_text.is_empty():
				p_ans_text = QuestionBank.format_answer_text(raw_q, loc_q, item.get("player_answer", null))
			if c_ans_text.is_empty():
				c_ans_text = QuestionBank.format_answer_text(raw_q, loc_q, item.get("correct_answer", null))

		var cat_lbl: String = TranslationServer.translate(QuestionBank.get_category_localization_key(cat))
		var accent: Color = UiStyle.SUCCESS if is_ok else UiStyle.DANGER
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_ELEVATED, Color(accent.r, accent.g, accent.b, 0.50), UiStyle.RADIUS_SM, 1, 9, 6))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 3)
		card.add_child(cv)

		var top_row := HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 6)
		cv.add_child(top_row)

		var meta_fmt: String = TranslationServer.translate("REVIEW_MOVE_CAT_FMT")
		var meta_lbl := Label.new()
		meta_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_lbl.text = (meta_fmt % [mv_num, cat_lbl]) if meta_fmt != "REVIEW_MOVE_CAT_FMT" else ("Hamle %d • %s" % [mv_num, cat_lbl])
		meta_lbl.add_theme_font_size_override("font_size", 11)
		meta_lbl.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		top_row.add_child(meta_lbl)

		var badge_panel := PanelContainer.new()
		badge_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE_INSET.lerp(accent, 0.22), Color(accent.r, accent.g, accent.b, 0.72), UiStyle.RADIUS_SM, 1, 6, 1))
		top_row.add_child(badge_panel)

		var badge_lbl := Label.new()
		badge_lbl.text = TranslationServer.translate("REVIEW_STATUS_CORRECT" if is_ok else "REVIEW_STATUS_WRONG")
		badge_lbl.add_theme_font_size_override("font_size", 10)
		badge_lbl.add_theme_color_override("font_color", accent.lightened(0.28))
		badge_panel.add_child(badge_lbl)

		var q_lbl := Label.new()
		q_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		q_lbl.text = q_text if not q_text.is_empty() else "—"
		q_lbl.add_theme_font_size_override("font_size", 12)
		q_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
		cv.add_child(q_lbl)

		var p_part: String = p_ans_text if not p_ans_text.is_empty() else TranslationServer.translate("REVEAL_NO_ANSWER")
		if resp_sec > 0.0 and item.get("player_answer", null) != null:
			p_part += " (%.1f sn)" % resp_sec
		var ans_line: String = TranslationServer.translate("REVIEW_YOUR_ANSWER") % p_part
		if not opp_ans_text.is_empty():
			var opp_fmt: String = TranslationServer.translate("REVIEW_OPPONENT_ANSWER")
			ans_line += "  |  " + ((opp_fmt % opp_ans_text) if opp_fmt != "REVIEW_OPPONENT_ANSWER" else ("Rakip: %s" % opp_ans_text))
		var ans_lbl := Label.new()
		ans_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ans_lbl.text = ans_line
		ans_lbl.add_theme_font_size_override("font_size", 11)
		ans_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
		cv.add_child(ans_lbl)

		if not is_ok and not c_ans_text.is_empty():
			var cor_lbl := Label.new()
			cor_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			cor_lbl.text = TranslationServer.translate("REVIEW_CORRECT_ANSWER") % c_ans_text
			cor_lbl.add_theme_font_size_override("font_size", 11)
			cor_lbl.add_theme_color_override("font_color", UiStyle.SUCCESS.lightened(0.2))
			cv.add_child(cor_lbl)

		_answers_list.add_child(card)

	if shown_count == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = TranslationServer.translate("REVIEW_NO_WRONG" if (_review_wrong_only and not history.is_empty()) else "REVIEW_EMPTY")
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_answers_list.add_child(empty_lbl)


func _reset_match_over_review_state(clear_cache: bool = false) -> void:
	_match_over_active_tab = 0
	_review_wrong_only = false
	if _wrong_only_toggle != null:
		_wrong_only_toggle.set_pressed_no_signal(false)
	if clear_cache:
		_cached_match_over_stats.clear()


func _select_match_over_tab(tab_idx: int) -> void:
	_match_over_active_tab = clampi(tab_idx, 0, 1)
	_update_match_over_tabs(_cached_match_over_stats)


func _on_review_wrong_only_toggled(toggled_on: bool) -> void:
	_review_wrong_only = toggled_on
	_render_match_over_answers(_cached_match_over_stats)


func _update_match_over_tabs(stats_dict: Dictionary) -> void:
	var has_seats: bool = not (stats_dict.get("seats", {}) as Dictionary).is_empty()
	if _match_over_tab_row != null:
		_match_over_tab_row.visible = has_seats
	if _stats_panel != null:
		_stats_panel.visible = has_seats and _match_over_active_tab == 0
	if _answers_panel != null:
		_answers_panel.visible = has_seats and _match_over_active_tab == 1
	if _tab_stats_button != null:
		_tab_stats_button.text = TranslationServer.translate("REVIEW_TAB_STATS")
		UiStyle.style_chip_button(_tab_stats_button, _match_over_active_tab == 0, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 12, 6)
	if _tab_answers_button != null:
		var seats_d: Dictionary = stats_dict.get("seats", {}) as Dictionary
		var my_entry: Dictionary = seats_d.get(_local_piece_id, {}) as Dictionary
		var q_all_t: int = int(my_entry.get("questions_answered", 0))
		var q_ok_t: int = int(my_entry.get("questions_correct", 0))
		_tab_answers_button.text = (TranslationServer.translate("REVIEW_TAB_ANSWERS") % [q_ok_t, q_all_t]) if q_all_t > 0 else TranslationServer.translate("STAT_MY_ANSWERS")
		UiStyle.style_chip_button(_tab_answers_button, _match_over_active_tab == 1, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 12, 6)
	if _wrong_only_toggle != null:
		_wrong_only_toggle.text = TranslationServer.translate("REVIEW_FILTER_WRONG_ONLY")


func get_match_over_share_text() -> String:
	var win_str: String = TranslationServer.translate("MATCH_OVER_DRAW_TITLE")
	if _match_over_winner_team == GameTypes.Team.ALPHA:
		win_str = TranslationServer.translate("GAME_WIN_ALPHA")
	elif _match_over_winner_team == GameTypes.Team.BRAVO:
		win_str = TranslationServer.translate("GAME_WIN_BRAVO")
	return "%s — %s" % [TranslationServer.translate("GAME_TITLE"), win_str]


static func build_match_share_summary(
	winner_team: int,
	alpha_score: int,
	bravo_score: int,
	alpha_king_hp: int,
	bravo_king_hp: int,
	mvp_text: String,
	turning_point_text: String,
	series_wins: Dictionary = {},
	share_url: String = OnlineLobbyView.DEFAULT_WEB_INVITE_BASE_URL
) -> String:
	var lines: Array[String] = []
	var title: String = TranslationServer.translate("GAME_TITLE")
	var win_str: String = TranslationServer.translate("GAME_WIN_ALPHA" if winner_team == GameTypes.Team.ALPHA else "GAME_WIN_BRAVO")
	lines.append("%s — %s" % [title, win_str])
	lines.append(TranslationServer.translate("SHARE_SCORE_LINE_FMT") % [alpha_score, bravo_score, alpha_king_hp, bravo_king_hp])
	if not mvp_text.strip_edges().is_empty():
		lines.append(mvp_text.strip_edges())
	if not turning_point_text.strip_edges().is_empty():
		lines.append(turning_point_text.strip_edges())
	var a_w: int = int(series_wins.get(GameTypes.Team.ALPHA, series_wins.get(str(GameTypes.Team.ALPHA), 0)))
	var b_w: int = int(series_wins.get(GameTypes.Team.BRAVO, series_wins.get(str(GameTypes.Team.BRAVO), 0)))
	if (a_w + b_w) > 0:
		lines.append(TranslationServer.translate("MATCH_OVER_SERIES_FMT") % [a_w, b_w])
	if not share_url.strip_edges().is_empty():
		lines.append(TranslationServer.translate("SHARE_PLAY_LINK_FMT") % share_url.strip_edges())
	return "\n".join(lines)


func _on_share_result_pressed() -> void:
	var text: String = get_match_over_share_text()
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"(function(t){try{if(navigator.clipboard&&navigator.clipboard.writeText){navigator.clipboard.writeText(t);}}catch(e){}})(%s)" % JSON.stringify(text),
			true
		)
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(text)
	_share_copied_feedback_remaining = 1.5
	if _share_result_button != null:
		_share_result_button.text = TranslationServer.translate("LOBBY_BTN_COPIED")


# --- Utilities, Theme, Locale, View Mode & Hotkeys ---

func _on_language_cycle_requested() -> void:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("cycle_locale"):
		locale_mgr.call("cycle_locale")


func _on_mute_toggle_requested() -> void:
	var sfx: Node = get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method("toggle_mute"):
		sfx.call("toggle_mute")
		if sfx.has_method("play_tile_select"):
			sfx.call("play_tile_select")


func _play_sfx(method_name: String) -> void:
	var sfx: Node = get_node_or_null("/root/SfxManager")
	if sfx != null and sfx.has_method(method_name):
		sfx.call(method_name)


func _on_locale_changed(new_locale: String) -> void:
	_match_manager.active_locale = _match_manager.get_question_bank().resolve_locale(new_locale)
	if _board_view != null:
		_board_view.refresh_view()
	if _board_view_3d != null and _board_view_3d._overlay_2d != null:
		_board_view_3d._overlay_2d.queue_redraw()
	if _match_over_overlay != null and _match_over_overlay.visible:
		_update_match_over_texts(_match_over_winner_team)
	if _surrender_confirm_overlay != null and _surrender_confirm_overlay.visible:
		_refresh_surrender_confirm_texts()


func _get_role_localized_name(role_id: int) -> String:
	return GameTypes.translate_piece_role(role_id)


func _get_active_locale() -> String:
	var locale_mgr: Node = get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_method("get_locale"):
		return str(locale_mgr.call("get_locale"))
	return TranslationServer.get_locale()


func _open_rules_modal() -> void:
	if _rules_modal != null:
		_rules_modal.open_modal(0)


func _on_view_mode_toggle_requested() -> void:
	set_board_3d_mode(not _is_3d_board_mode)
	_play_sfx("play_tile_select")


func _on_theme_cycle_requested() -> void:
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_method("cycle_theme"):
		theme_mgr.call("cycle_theme")
	_play_sfx("play_tile_select")


func set_board_3d_mode(enabled: bool) -> void:
	_is_3d_board_mode = enabled
	if _board_view_3d != null:
		_board_view_3d.visible = enabled
	if _board_view != null:
		_board_view.visible = not enabled
	if _hud != null:
		_hud.set_view_3d_visual(enabled)


func is_board_3d_mode() -> bool:
	return _is_3d_board_mode


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_handle_fair_play_focus_loss()


func is_fair_play_strict_mode() -> bool:
	return _is_online_match and _online_bridge != null and _online_bridge.has_human_opponent()


func _handle_fair_play_focus_loss() -> void:
	if _screen_state != ScreenState.IN_MATCH or _fair_play_guard == null:
		return
	if not is_fair_play_strict_mode():
		return
	_fair_play_guard.configure_match_mode(true, true)
	var res: Dictionary = _fair_play_guard.on_focus_lost()
	if not bool(res.get("triggered", false)):
		return
	var msg_key: String = str(res.get("message_key", "FAIR_PLAY_WARN_1"))
	var msg_text: String = TranslationServer.translate(msg_key)
	if bool(res.get("answer_invalidated", false)):
		if _question_modal != null and _question_modal.visible:
			_question_modal.lock_for_fair_play(msg_text)
		var fp_flags: Dictionary = _fair_play_guard.get_fair_play_flags()
		_online_bridge.request_duel_answer(null, 99999, fp_flags)
		_human_acted_this_phase = true
	if _hud != null:
		_hud.show_info_toast(msg_text)


func _is_text_input_focused() -> bool:
	var vp := get_viewport()
	if vp == null:
		return false
	var focus_owner := vp.gui_get_focus_owner()
	return (focus_owner is LineEdit) or (focus_owner is TextEdit)


func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		var esc_ev := event as InputEventKey
		if esc_ev.pressed and not esc_ev.echo and esc_ev.keycode == KEY_ESCAPE and _settings_drawer != null and _settings_drawer.is_open():
			_settings_drawer.close_drawer()
			get_viewport().set_input_as_handled()
			return
	if _screen_state != ScreenState.IN_MATCH:
		return
	if not (event is InputEventKey):
		return
	var key_ev := event as InputEventKey
	if not key_ev.pressed or key_ev.echo or key_ev.ctrl_pressed or key_ev.alt_pressed or key_ev.meta_pressed:
		return
	if _is_text_input_focused():
		return

	if _turn_reveal_card != null and _turn_reveal_card.visible:
		if key_ev.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
			_on_reveal_continue_requested()
			get_viewport().set_input_as_handled()
		return

	if _question_modal != null and _question_modal.visible:
		match key_ev.keycode:
			KEY_1, KEY_A:
				if _question_modal.trigger_mc_hotkey(0):
					get_viewport().set_input_as_handled()
			KEY_2, KEY_B:
				if _question_modal.trigger_mc_hotkey(1):
					get_viewport().set_input_as_handled()
			KEY_3, KEY_C:
				if _question_modal.trigger_mc_hotkey(2):
					get_viewport().set_input_as_handled()
			KEY_4, KEY_D:
				if _question_modal.trigger_mc_hotkey(3):
					get_viewport().set_input_as_handled()
			KEY_Q:
				_on_tactical_tool_requested(0)
				get_viewport().set_input_as_handled()
			KEY_W:
				_on_tactical_tool_requested(1)
				get_viewport().set_input_as_handled()
			KEY_E:
				_on_tactical_tool_requested(2)
				get_viewport().set_input_as_handled()
		return

	if key_ev.keycode == KEY_ESCAPE and _settings_drawer != null:
		if _settings_drawer.is_open():
			_settings_drawer.close_drawer()
		elif _screen_state == ScreenState.IN_MATCH:
			_sync_settings_drawer_state()
			_settings_drawer.open_drawer(true)
		get_viewport().set_input_as_handled()


func _mount_v304_overlays() -> void:
	if _settings_drawer != null:
		return
	_user_prefs = UserPrefs.load_prefs()
	_auto_queen_enabled = bool(_user_prefs.get("auto_queen", false))
	var show_c: bool = bool(_user_prefs.get("show_coordinates", true))
	var flipped: bool = bool(_user_prefs.get("board_flipped", false))
	if _board_view != null:
		_board_view.set_show_coordinates(show_c)
		_board_view.set_manual_flip(flipped)
	if _board_view_3d != null:
		_board_view_3d.set_show_coordinates(show_c)
		_board_view_3d.set_manual_flip(flipped)
	var sfx_mgr: Node = get_node_or_null("/root/SfxManager")
	if sfx_mgr != null and sfx_mgr.has_method("set_volume_linear"):
		sfx_mgr.call("set_volume_linear", float(_user_prefs.get("master_volume", 0.85)), false)

	_settings_drawer = SettingsDrawer.new()
	_settings_drawer.name = "SettingsDrawer"
	_settings_drawer.flip_board_toggled.connect(_on_setting_flip_board)
	_settings_drawer.auto_queen_toggled.connect(_on_setting_auto_queen)
	_settings_drawer.coordinates_toggled.connect(_on_setting_coordinates)
	_settings_drawer.view_mode_selected.connect(func(is_3d: bool) -> void:
		set_board_3d_mode(is_3d)
		_user_prefs["view_mode_3d"] = is_3d
		UserPrefs.save_prefs(_user_prefs)
	)
	_settings_drawer.theme_selected.connect(func(theme_id: String) -> void:
		var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
		if theme_mgr != null and theme_mgr.has_method("set_theme"):
			theme_mgr.call("set_theme", theme_id)
		if _board_view_3d != null:
			_board_view_3d.set_board_theme(theme_id)
	)
	_settings_drawer.volume_changed.connect(func(vol: float) -> void:
		_user_prefs["master_volume"] = vol
		UserPrefs.save_prefs(_user_prefs)
		var sm: Node = get_node_or_null("/root/SfxManager")
		if sm != null and sm.has_method("set_volume_linear"):
			sm.call("set_volume_linear", vol, true)
	)
	_settings_drawer.locale_selected.connect(func(code: String) -> void:
		var lm: Node = get_node_or_null("/root/LocaleManager")
		if lm != null and lm.has_method("set_locale"):
			lm.call("set_locale", code)
		else:
			TranslationServer.set_locale(code)
	)
	_settings_drawer.fullscreen_toggled.connect(_on_setting_fullscreen)
	_settings_drawer.rules_requested.connect(_open_rules_modal)
	_settings_drawer.return_to_menu_requested.connect(_on_menu_requested)
	add_child(_settings_drawer)

	_cinematic_overlay = UiStyle.create_cinematic_overlay()
	add_child(_cinematic_overlay)
	_sync_settings_drawer_state()


func _sync_settings_drawer_state() -> void:
	if _settings_drawer == null:
		return
	var theme_mgr: Node = get_node_or_null("/root/ThemeManager")
	var t_id: String = str(theme_mgr.call("get_theme")) if (theme_mgr != null and theme_mgr.has_method("get_theme")) else "royal_gold"
	_settings_drawer.sync_state({
		"board_flipped": _board_view_3d.is_manual_flip() if _board_view_3d != null else bool(_user_prefs.get("board_flipped", false)),
		"auto_queen": _auto_queen_enabled,
		"show_coordinates": _board_view_3d.are_coordinates_visible() if _board_view_3d != null else bool(_user_prefs.get("show_coordinates", true)),
		"view_mode_3d": _is_3d_board_mode,
		"master_volume": float(_user_prefs.get("master_volume", 0.85)),
		"theme_id": t_id,
		"locale": _get_active_locale().substr(0, 2).to_lower(),
	})


func _on_quick_play_requested(time_control_preset: int) -> void:
	var st: Dictionary = GameTypes.get_default_match_settings()
	st["time_control"] = time_control_preset
	st["team_size"] = 1
	_role_select_view.set_selected_match_settings(st)
	_on_role_confirmed(_role_select_view.get_selected_role())
	if _board_view_3d != null:
		_board_view_3d.transition_to_match_camera()


func _on_menu_settings_requested() -> void:
	if _settings_drawer != null:
		_sync_settings_drawer_state()
		_settings_drawer.open_drawer(false)


func _on_hud_settings_requested() -> void:
	if _settings_drawer != null:
		_sync_settings_drawer_state()
		_settings_drawer.open_drawer(true)


func _on_setting_flip_board(flipped: bool) -> void:
	_user_prefs["board_flipped"] = flipped
	UserPrefs.save_prefs(_user_prefs)
	if _board_view != null:
		_board_view.set_manual_flip(flipped)
	if _board_view_3d != null:
		_board_view_3d.set_manual_flip(flipped)


func _on_setting_auto_queen(enabled: bool) -> void:
	_auto_queen_enabled = enabled
	_user_prefs["auto_queen"] = enabled
	UserPrefs.save_prefs(_user_prefs)


func _on_setting_coordinates(enabled: bool) -> void:
	_user_prefs["show_coordinates"] = enabled
	UserPrefs.save_prefs(_user_prefs)
	if _board_view != null:
		_board_view.set_show_coordinates(enabled)
	if _board_view_3d != null:
		_board_view_3d.set_show_coordinates(enabled)


func _on_setting_fullscreen() -> void:
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
