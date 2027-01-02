class_name HudPanel
extends RefCounted
## Pure GDScript HUD builder and updater for LoreConquest (Responsive Widescreen Desktop & Portrait Mobile).
## Supports slim single-row top bar + right command panel in landscape, and classic top+bottom in portrait.

signal castle_requested
signal bishop_support_requested
signal knight_shield_pierce_requested
signal queen_critical_pressure_requested
signal pass_requested
signal language_cycle_requested
signal menu_requested
signal restart_requested
signal mute_toggle_requested
signal team_signal_requested(signal_id: int)
signal surrender_requested
signal offer_draw_requested
signal draw_response_submitted(accept: bool)
signal surrender_vote_submitted(agree: bool)
signal captain_transfer_requested
signal captain_transfer_vote_submitted(agree: bool)
signal onboarding_tip_dismissed
signal lock_move_requested
signal rules_requested
signal view_mode_toggle_requested
signal theme_cycle_requested
signal settings_requested
signal tactical_tool_requested(slot_idx: int)

const GameTypes = preload("res://scripts/core/game_types.gd")
const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")
const TurnResolver = preload("res://scripts/core/turn_resolver.gd")
const MatchStats = preload("res://scripts/core/match_stats.gd")
const ChessPieceIcons = preload("res://scripts/ui/chess_piece_icons.gd")
const DiamondHpControl = preload("res://scripts/ui/diamond_hp_control.gd")
const UiStyle = preload("res://scripts/ui/ui_style.gd")

var _top_panel: PanelContainer
var _bottom_panel: PanelContainer
var _side_panel: PanelContainer
var _is_landscape: bool = true

var _top_vbox: VBoxContainer
var _top_landscape_row: HBoxContainer
var _top_portrait_vbox: VBoxContainer
var _header_row: HBoxContainer
var _util_btn_row: HBoxContainer
var _timer_row: HBoxContainer
var _hp_container: BoxContainer
var _stage_info_section: VBoxContainer
var _toast_slot: VBoxContainer
var _side_vbox: VBoxContainer
var _side_hp_slot: VBoxContainer
var _side_stage_slot: VBoxContainer
var _side_toast_slot: VBoxContainer
var _side_resolution_slot: VBoxContainer
var _side_actions_slot: VBoxContainer
var _match_feed_panel: PanelContainer
var _match_feed_title: Label
var _match_feed_scroll: ScrollContainer
var _match_feed_list: VBoxContainer
var _match_feed_has_turns: bool = false
var _bottom_vbox: VBoxContainer
var _role_status_box: BoxContainer
var _actions_grid: GridContainer

var _turn_label: Label
var _sudden_death_label: Label
var _mute_button: Button
var _mute_icon: ChessPieceIcons.SpeakerIconControl
var _is_muted: bool = false
var _lang_button: Button
var _restart_button: Button
var _rules_button: Button
var _view_mode_button: Button
var _theme_button: Button
var _is_3d_view: bool = false
var _menu_button: Button
var _settings_button: Button
var _phase_label: Label
var _timer_label: Label
var _timer_bar: ProgressBar
var _alpha_hp_card: PanelContainer
var _alpha_hp_label: Label
var _alpha_hp_bar: ProgressBar
var _alpha_hp_diamonds: DiamondHpControl
var _alpha_score_label: Label
var _alpha_clock_label: Label
var _alpha_captured_label: Label
var _alpha_captured_tray: HBoxContainer
var _bravo_hp_card: PanelContainer
var _bravo_hp_label: Label
var _bravo_hp_bar: ProgressBar
var _bravo_hp_diamonds: DiamondHpControl
var _bravo_score_label: Label
var _bravo_clock_label: Label
var _bravo_captured_label: Label
var _bravo_captured_tray: HBoxContainer
var _chess_log_rows: Dictionary = {}
var _offer_draw_button: Button
var _draw_offer_bar: PanelContainer
var _draw_offer_label: Label
var _draw_accept_btn: Button
var _draw_decline_btn: Button
var _check_badge_label: Label
var _v3_mode: bool = false
var _v3_time_control: int = GameTypes.TimeControlPreset.RAPID_10_0
var _v3_fullmove: int = 1
var _v3_active_team: int = GameTypes.Team.ALPHA
var _v3_phase: int = 0
var _clock_pulse_time: float = 0.0
var _turn_banner_panel: PanelContainer
var _turn_banner_label: Label
var _tactical_bar_panel: PanelContainer
var _tactical_header_icon: TextureRect
var _tactical_header_label: Label
var _tactical_charges_label: Label
var _tactical_tool_buttons: Array[Button] = []
var _last_tactical_state: Dictionary = {}

var _stage_info_row: HBoxContainer
var _stage_actor_label: Label
var _series_badge_label: Label
var _captain_transfer_button: Button
var _surrender_button: Button

var _signal_row: GridContainer
var _signal_buttons: Dictionary = {}
var _signal_toast_panel: PanelContainer
var _signal_toast_label: Label
var _signal_toast_base_style: StyleBoxFlat
var _signal_toast_flash_remaining: float = 0.0
var _signal_toast_accent: Color = UiStyle.ACCENT_GOLD
var _embedded_portal: bool = false


func set_embedded_portal(enabled: bool) -> void:
	_embedded_portal = enabled
	_apply_top_panel_style(true)


func get_top_left_safe_margin() -> int:
	return 124 if _embedded_portal else 18


func _apply_top_panel_style(use_landscape: bool) -> void:
	if _top_panel == null:
		return
	var left_pad: int = get_top_left_safe_margin()
	if use_landscape:
		_top_panel.custom_minimum_size = Vector2(0, 46)
		var top_sb := UiStyle.make_docked_bar(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, 18, 6)
		top_sb.content_margin_left = left_pad
		top_sb.content_margin_right = 14
		_top_panel.add_theme_stylebox_override("panel", top_sb)
	else:
		_top_panel.custom_minimum_size = Vector2(0, 0)
		var p_sb := UiStyle.make_panel(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_MD, 1, 12, 8)
		p_sb.content_margin_left = left_pad
		_top_panel.add_theme_stylebox_override("panel", p_sb)
const SIGNAL_TOAST_FLASH_DURATION: float = 0.65
var _surrender_vote_bar: PanelContainer
var _surrender_vote_label: Label
var _surrender_agree_btn: Button
var _surrender_decline_btn: Button
var _leader_vote_bar: PanelContainer
var _leader_vote_label: Label
var _leader_vote_yes_btn: Button
var _leader_vote_no_btn: Button
var _leader_vote_auto_hide_remaining: float = 0.0
var _tip_panel: PanelContainer
var _tip_label: Label
var _tip_close_btn: Button

var _stage_info: Dictionary = {}
var _is_online_mode: bool = false

var _role_label: Label
var _streak_badge_label: Label
var _joker_status_label: Label
var _status_label: Label
var _castle_button: Button
var _bishop_button: Button
var _knight_button: Button
var _queen_button: Button
var _pass_button: Button
var _lock_move_button: Button

var _resolution_banner: PanelContainer
var _resolution_title_label: Label
var _resolution_summary_label: Label
var _resolution_items: Array[Dictionary] = []

var _last_turn: int = 1
var _last_phase: int = TurnResolver.TurnPhase.IDLE
var _last_time_remaining: float = 0.0
var _last_phase_duration: float = float(GameTypes.SELECTION_PHASE_SECONDS)
var _last_alpha_hp: int = GameTypes.KING_INITIAL_HP
var _last_bravo_hp: int = GameTypes.KING_INITIAL_HP
var _last_human_role: int = GameTypes.PieceRole.KNIGHT
var _last_human_team: int = GameTypes.Team.ALPHA
var _last_can_castle: bool = false
var _last_castle_used: bool = false
var _last_can_bishop: bool = false
var _last_bishop_cd: int = 0
var _last_can_knight: bool = false
var _last_knight_active: bool = false
var _last_knight_cd: int = 0
var _last_can_queen: bool = false
var _last_queen_active: bool = false
var _last_queen_cd: int = 0
var _last_status_key: String = "BOARD_SELECT_TARGET"
var _signal_cooldown_remaining: float = 0.0
var _active_signal_id: int = 0


func bind_locale_manager(owner_node: Node) -> void:
	var locale_mgr: Node = owner_node.get_node_or_null("/root/LocaleManager")
	if locale_mgr != null and locale_mgr.has_signal("locale_changed"):
		if not locale_mgr.is_connected("locale_changed", Callable(self, "_on_locale_changed")):
			locale_mgr.connect("locale_changed", Callable(self, "_on_locale_changed"))
	var theme_mgr: Node = owner_node.get_node_or_null("/root/ThemeManager")
	if theme_mgr != null and theme_mgr.has_signal("theme_changed"):
		if not theme_mgr.is_connected("theme_changed", Callable(self, "_on_theme_changed")):
			theme_mgr.connect("theme_changed", Callable(self, "_on_theme_changed"))
	_refresh_localized_texts()


func bind_sfx_manager(owner_node: Node) -> void:
	var sfx_mgr: Node = owner_node.get_node_or_null("/root/SfxManager")
	if sfx_mgr != null:
		if sfx_mgr.has_signal("mute_changed") and not sfx_mgr.is_connected("mute_changed", Callable(self, "set_muted_visual")):
			sfx_mgr.connect("mute_changed", Callable(self, "set_muted_visual"))
		if sfx_mgr.has_method("is_muted"):
			set_muted_visual(bool(sfx_mgr.call("is_muted")))


func set_muted_visual(muted: bool) -> void:
	_is_muted = muted
	if _mute_icon != null:
		_mute_icon.set_muted(muted)
	if _mute_button != null:
		_mute_button.tooltip_text = TranslationServer.translate("UI_BTN_SOUND_OFF" if muted else "UI_BTN_SOUND_ON")


func _make_studio_panel_style(corner_radius: int = 6, pad_h: int = 14, pad_v: int = 10) -> StyleBoxFlat:
	return UiStyle.make_panel(UiStyle.BG_SURFACE, UiStyle.BORDER_SUBTLE, corner_radius, 1, pad_h, pad_v)


func create_top_panel() -> PanelContainer:
	_top_panel = PanelContainer.new()
	_top_panel.theme = UiStyle.create_app_theme()
	_top_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top_panel.custom_minimum_size = Vector2(0, 44)
	_top_panel.add_theme_stylebox_override("panel", UiStyle.make_docked_bar(UiStyle.BG_SURFACE, UiStyle.BORDER_GOLD, 14, 5))

	_top_vbox = VBoxContainer.new()
	_top_vbox.add_theme_constant_override("separation", 6)
	_top_panel.add_child(_top_vbox)

	_top_landscape_row = HBoxContainer.new()
	_top_landscape_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_landscape_row.add_theme_constant_override("separation", 10)
	_top_landscape_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_top_vbox.add_child(_top_landscape_row)

	_top_portrait_vbox = VBoxContainer.new()
	_top_portrait_vbox.add_theme_constant_override("separation", 8)
	_top_portrait_vbox.visible = false
	_top_vbox.add_child(_top_portrait_vbox)

	# Turn + Sudden Death
	_header_row = HBoxContainer.new()
	_header_row.add_theme_constant_override("separation", 8)
	_header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_portrait_vbox.add_child(_header_row)

	_turn_label = Label.new()
	_turn_label.add_theme_font_size_override("font_size", 15)
	_turn_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_turn_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_turn_label.custom_minimum_size = Vector2(0, 0)
	_turn_label.clip_text = false
	_header_row.add_child(_turn_label)

	_sudden_death_label = Label.new()
	_sudden_death_label.add_theme_font_size_override("font_size", 13)
	_sudden_death_label.add_theme_color_override("font_color", UiStyle.DANGER)
	_sudden_death_label.visible = false
	_header_row.add_child(_sudden_death_label)

	# Compact utility buttons
	_util_btn_row = HBoxContainer.new()
	_util_btn_row.add_theme_constant_override("separation", 6)
	_util_btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_top_portrait_vbox.add_child(_util_btn_row)

	_mute_button = Button.new()
	_mute_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_mute_button.custom_minimum_size = Vector2(36, 32)
	UiStyle.style_ghost_button(_mute_button, UiStyle.RADIUS_SM, 6, 4)
	_mute_button.pressed.connect(func() -> void: mute_toggle_requested.emit())
	_util_btn_row.add_child(_mute_button)

	_mute_icon = ChessPieceIcons.SpeakerIconControl.new()
	_mute_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mute_icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_mute_icon.set_muted(_is_muted)
	_mute_button.add_child(_mute_icon)

	_settings_button = Button.new()
	_settings_button.name = "SettingsButton"
	_settings_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	_settings_button.custom_minimum_size = Vector2(36, 32)
	_settings_button.clip_text = false
	_settings_button.icon = UiStyle.get_icon("settings")
	_settings_button.expand_icon = true
	UiStyle.style_ghost_button(_settings_button, UiStyle.RADIUS_SM, 6, 4)
	_settings_button.pressed.connect(func() -> void: settings_requested.emit())
	_util_btn_row.add_child(_settings_button)

	# Legacy utility controls kept hidden (accessible via SettingsDrawer)
	_lang_button = Button.new()
	_lang_button.visible = false
	_lang_button.pressed.connect(func() -> void: language_cycle_requested.emit())
	_util_btn_row.add_child(_lang_button)

	_theme_button = Button.new()
	_theme_button.visible = false
	_theme_button.pressed.connect(func() -> void: theme_cycle_requested.emit())
	_util_btn_row.add_child(_theme_button)

	_view_mode_button = Button.new()
	_view_mode_button.visible = false
	_view_mode_button.pressed.connect(func() -> void: view_mode_toggle_requested.emit())
	_util_btn_row.add_child(_view_mode_button)

	_rules_button = Button.new()
	_rules_button.visible = false
	_rules_button.pressed.connect(func() -> void: rules_requested.emit())
	_util_btn_row.add_child(_rules_button)

	_restart_button = Button.new()
	_restart_button.visible = false
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_util_btn_row.add_child(_restart_button)

	_menu_button = Button.new()
	_menu_button.visible = false
	_menu_button.pressed.connect(func() -> void: menu_requested.emit())
	_util_btn_row.add_child(_menu_button)

	# Phase + Countdown Timer
	_timer_row = HBoxContainer.new()
	_timer_row.add_theme_constant_override("separation", 8)
	_top_portrait_vbox.add_child(_timer_row)

	_phase_label = Label.new()
	_phase_label.add_theme_font_size_override("font_size", 13)
	_phase_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_phase_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_phase_label.clip_text = false
	_timer_row.add_child(_phase_label)

	_timer_label = Label.new()
	_timer_label.add_theme_font_size_override("font_size", 14)
	_timer_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_timer_label.clip_text = false
	_timer_row.add_child(_timer_label)

	_timer_bar = _make_progress_bar(6, 100.0, UiStyle.ACCENT_GOLD)
	_top_portrait_vbox.add_child(_timer_bar)

	# Alpha vs Bravo King HP Bars + Live Team Scores
	_hp_container = BoxContainer.new()
	_hp_container.vertical = false
	_hp_container.add_theme_constant_override("separation", 12)
	_top_portrait_vbox.add_child(_hp_container)

	_alpha_hp_card = PanelContainer.new()
	_alpha_hp_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var alpha_card_sb := UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 12, 6)
	alpha_card_sb.content_margin_right = 14
	_alpha_hp_card.add_theme_stylebox_override("panel", alpha_card_sb)
	_hp_container.add_child(_alpha_hp_card)

	var alpha_box := VBoxContainer.new()
	alpha_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alpha_box.add_theme_constant_override("separation", 4)
	_alpha_hp_card.add_child(alpha_box)

	var alpha_hdr := HBoxContainer.new()
	alpha_hdr.add_theme_constant_override("separation", 8)
	alpha_box.add_child(alpha_hdr)

	_alpha_hp_label = Label.new()
	_alpha_hp_label.add_theme_font_size_override("font_size", 14)
	_alpha_hp_label.add_theme_color_override("font_color", UiStyle.TEAM_ALPHA)
	_alpha_hp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_alpha_hp_label.clip_text = false
	alpha_hdr.add_child(_alpha_hp_label)

	_alpha_score_label = Label.new()
	_alpha_score_label.add_theme_font_size_override("font_size", 14)
	_alpha_score_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_alpha_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_alpha_score_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_alpha_score_label.custom_minimum_size = Vector2(28, 0)
	alpha_hdr.add_child(_alpha_score_label)

	_alpha_hp_bar = _make_progress_bar(6, float(GameTypes.KING_INITIAL_HP), UiStyle.TEAM_ALPHA)
	_alpha_hp_bar.visible = false
	alpha_box.add_child(_alpha_hp_bar)
	_alpha_hp_diamonds = DiamondHpControl.new(GameTypes.Team.ALPHA)
	_alpha_hp_diamonds.visible = false
	_alpha_hp_diamonds.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	alpha_box.add_child(_alpha_hp_diamonds)

	_alpha_clock_label = Label.new()
	_alpha_clock_label.add_theme_font_size_override("font_size", 22)
	_alpha_clock_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_alpha_clock_label.text = "10:00"
	UiStyle.apply_tabular_nums(_alpha_clock_label)
	alpha_box.add_child(_alpha_clock_label)

	_alpha_captured_label = Label.new()
	_alpha_captured_label.add_theme_font_size_override("font_size", 11)
	_alpha_captured_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_alpha_captured_label.text = ""
	_alpha_captured_label.visible = false
	alpha_box.add_child(_alpha_captured_label)

	_alpha_captured_tray = HBoxContainer.new()
	_alpha_captured_tray.add_theme_constant_override("separation", 3)
	_alpha_captured_tray.custom_minimum_size = Vector2(0, 18)
	alpha_box.add_child(_alpha_captured_tray)

	_bravo_hp_card = PanelContainer.new()
	_bravo_hp_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bravo_card_sb := UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 12, 6)
	bravo_card_sb.content_margin_right = 14
	_bravo_hp_card.add_theme_stylebox_override("panel", bravo_card_sb)
	_hp_container.add_child(_bravo_hp_card)

	var bravo_box := VBoxContainer.new()
	bravo_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bravo_box.add_theme_constant_override("separation", 4)
	_bravo_hp_card.add_child(bravo_box)

	var bravo_hdr := HBoxContainer.new()
	bravo_hdr.add_theme_constant_override("separation", 8)
	bravo_box.add_child(bravo_hdr)

	_bravo_hp_label = Label.new()
	_bravo_hp_label.add_theme_font_size_override("font_size", 14)
	_bravo_hp_label.add_theme_color_override("font_color", UiStyle.TEAM_BRAVO)
	_bravo_hp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bravo_hp_label.clip_text = false
	bravo_hdr.add_child(_bravo_hp_label)

	_bravo_score_label = Label.new()
	_bravo_score_label.add_theme_font_size_override("font_size", 14)
	_bravo_score_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_bravo_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_bravo_score_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	_bravo_score_label.custom_minimum_size = Vector2(28, 0)
	bravo_hdr.add_child(_bravo_score_label)

	_bravo_hp_bar = _make_progress_bar(6, float(GameTypes.KING_INITIAL_HP), UiStyle.TEAM_BRAVO)
	_bravo_hp_bar.visible = false
	bravo_box.add_child(_bravo_hp_bar)
	_bravo_hp_diamonds = DiamondHpControl.new(GameTypes.Team.BRAVO)
	_bravo_hp_diamonds.visible = false
	_bravo_hp_diamonds.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	bravo_box.add_child(_bravo_hp_diamonds)

	_bravo_clock_label = Label.new()
	_bravo_clock_label.add_theme_font_size_override("font_size", 22)
	_bravo_clock_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_bravo_clock_label.text = "10:00"
	UiStyle.apply_tabular_nums(_bravo_clock_label)
	bravo_box.add_child(_bravo_clock_label)

	_bravo_captured_label = Label.new()
	_bravo_captured_label.add_theme_font_size_override("font_size", 11)
	_bravo_captured_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_bravo_captured_label.text = ""
	_bravo_captured_label.visible = false
	bravo_box.add_child(_bravo_captured_label)

	_bravo_captured_tray = HBoxContainer.new()
	_bravo_captured_tray.add_theme_constant_override("separation", 3)
	_bravo_captured_tray.custom_minimum_size = Vector2(0, 18)
	bravo_box.add_child(_bravo_captured_tray)

	# Stage Actor / Captain + Quiet Corner Controls (Captain Transfer & Surrender)
	_stage_info_section = VBoxContainer.new()
	_stage_info_section.add_theme_constant_override("separation", 6)
	_top_portrait_vbox.add_child(_stage_info_section)

	_stage_info_row = HBoxContainer.new()
	_stage_info_row.add_theme_constant_override("separation", 8)
	_stage_info_section.add_child(_stage_info_row)

	_stage_actor_label = Label.new()
	_stage_actor_label.add_theme_font_size_override("font_size", 14)
	_stage_actor_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_stage_actor_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_actor_label.clip_text = true
	_stage_actor_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stage_info_row.add_child(_stage_actor_label)

	_series_badge_label = Label.new()
	_series_badge_label.add_theme_font_size_override("font_size", 13)
	_series_badge_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	_series_badge_label.visible = false
	_stage_info_row.add_child(_series_badge_label)

	_captain_transfer_button = Button.new()
	_captain_transfer_button.custom_minimum_size = Vector2(0, 30)
	_captain_transfer_button.clip_text = false
	_captain_transfer_button.add_theme_font_size_override("font_size", 13)
	UiStyle.style_secondary_button(_captain_transfer_button, UiStyle.RADIUS_SM, 8, 4)
	_captain_transfer_button.visible = false
	_captain_transfer_button.pressed.connect(func() -> void: captain_transfer_requested.emit())
	_stage_info_row.add_child(_captain_transfer_button)

	_surrender_button = null
	_stage_info_row.visible = false
	_stage_info_section.visible = false

	# Unified Toast / Notification Slot (mutually exclusive banners, never stacking over board)
	_toast_slot = VBoxContainer.new()
	_toast_slot.add_theme_constant_override("separation", 4)
	_top_portrait_vbox.add_child(_toast_slot)

	_signal_toast_panel = _make_compact_banner(UiStyle.BG_ELEVATED, UiStyle.ACCENT_GOLD)
	_signal_toast_base_style = UiStyle.make_team_accent_panel(UiStyle.ACCENT_GOLD, UiStyle.BG_ELEVATED, UiStyle.RADIUS_SM, 12, 7)
	_signal_toast_panel.add_theme_stylebox_override("panel", _signal_toast_base_style.duplicate())
	_signal_toast_label = Label.new()
	_signal_toast_label.add_theme_font_size_override("font_size", 13)
	_signal_toast_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_signal_toast_label.clip_text = true
	_signal_toast_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_signal_toast_panel.add_child(_signal_toast_label)
	_toast_slot.add_child(_signal_toast_panel)

	_surrender_vote_bar = _make_compact_banner(Color(0.24, 0.12, 0.12, 0.96), Color(0.94, 0.42, 0.42, 0.95))
	var sv_row := HBoxContainer.new()
	sv_row.add_theme_constant_override("separation", 6)
	_surrender_vote_bar.add_child(sv_row)
	_surrender_vote_label = Label.new()
	_surrender_vote_label.add_theme_font_size_override("font_size", 15)
	_surrender_vote_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surrender_vote_label.clip_text = true
	_surrender_vote_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sv_row.add_child(_surrender_vote_label)
	_surrender_agree_btn = Button.new()
	_surrender_agree_btn.custom_minimum_size = Vector2(72, 34)
	_surrender_agree_btn.add_theme_font_size_override("font_size", 14)
	_surrender_agree_btn.pressed.connect(func() -> void: surrender_vote_submitted.emit(true))
	sv_row.add_child(_surrender_agree_btn)
	_surrender_decline_btn = Button.new()
	_surrender_decline_btn.custom_minimum_size = Vector2(72, 34)
	_surrender_decline_btn.add_theme_font_size_override("font_size", 14)
	_surrender_decline_btn.pressed.connect(func() -> void: surrender_vote_submitted.emit(false))
	sv_row.add_child(_surrender_decline_btn)
	_toast_slot.add_child(_surrender_vote_bar)

	_leader_vote_bar = _make_compact_banner(Color(0.14, 0.19, 0.28, 0.96), Color(0.95, 0.78, 0.30, 0.95))
	var lv_row := HBoxContainer.new()
	lv_row.add_theme_constant_override("separation", 6)
	_leader_vote_bar.add_child(lv_row)
	_leader_vote_label = Label.new()
	_leader_vote_label.add_theme_font_size_override("font_size", 15)
	_leader_vote_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65, 1.0))
	_leader_vote_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_leader_vote_label.clip_text = true
	_leader_vote_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lv_row.add_child(_leader_vote_label)
	_leader_vote_yes_btn = Button.new()
	_leader_vote_yes_btn.custom_minimum_size = Vector2(72, 34)
	_leader_vote_yes_btn.add_theme_font_size_override("font_size", 14)
	_leader_vote_yes_btn.visible = false
	_leader_vote_yes_btn.pressed.connect(func() -> void: captain_transfer_vote_submitted.emit(true))
	lv_row.add_child(_leader_vote_yes_btn)
	_leader_vote_no_btn = Button.new()
	_leader_vote_no_btn.custom_minimum_size = Vector2(72, 34)
	_leader_vote_no_btn.add_theme_font_size_override("font_size", 14)
	_leader_vote_no_btn.visible = false
	_leader_vote_no_btn.pressed.connect(func() -> void: captain_transfer_vote_submitted.emit(false))
	lv_row.add_child(_leader_vote_no_btn)
	_toast_slot.add_child(_leader_vote_bar)

	_tip_panel = _make_compact_banner(Color(0.16, 0.19, 0.12, 0.96), Color(0.84, 0.78, 0.34, 0.90))
	var tip_row := HBoxContainer.new()
	tip_row.add_theme_constant_override("separation", 6)
	_tip_panel.add_child(tip_row)
	_tip_label = Label.new()
	_tip_label.add_theme_font_size_override("font_size", 15)
	_tip_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.84, 1.0))
	_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip_label.clip_text = true
	_tip_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tip_row.add_child(_tip_label)
	_tip_close_btn = Button.new()
	_tip_close_btn.text = "OK"
	_tip_close_btn.custom_minimum_size = Vector2(44, 30)
	_tip_close_btn.add_theme_font_size_override("font_size", 13)
	_tip_close_btn.pressed.connect(func() -> void:
		hide_onboarding_tip()
		onboarding_tip_dismissed.emit()
	)
	tip_row.add_child(_tip_close_btn)
	_toast_slot.add_child(_tip_panel)

	_draw_offer_bar = _make_compact_banner(Color(0.14, 0.19, 0.28, 0.96), UiStyle.BORDER_GOLD)
	var do_row := HBoxContainer.new()
	do_row.add_theme_constant_override("separation", 6)
	_draw_offer_bar.add_child(do_row)
	_draw_offer_label = Label.new()
	_draw_offer_label.add_theme_font_size_override("font_size", 13)
	_draw_offer_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_draw_offer_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_draw_offer_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	do_row.add_child(_draw_offer_label)
	_draw_accept_btn = Button.new()
	_draw_accept_btn.custom_minimum_size = Vector2(64, 30)
	_draw_accept_btn.add_theme_font_size_override("font_size", 12)
	UiStyle.style_primary_button(_draw_accept_btn, UiStyle.RADIUS_SM, 8, 2)
	_draw_accept_btn.pressed.connect(func() -> void: draw_response_submitted.emit(true))
	do_row.add_child(_draw_accept_btn)
	_draw_decline_btn = Button.new()
	_draw_decline_btn.custom_minimum_size = Vector2(64, 30)
	_draw_decline_btn.add_theme_font_size_override("font_size", 12)
	UiStyle.style_secondary_button(_draw_decline_btn, UiStyle.RADIUS_SM, 8, 2)
	_draw_decline_btn.pressed.connect(func() -> void: draw_response_submitted.emit(false))
	do_row.add_child(_draw_decline_btn)
	_toast_slot.add_child(_draw_offer_bar)

	return _top_panel


func create_side_command_panel() -> PanelContainer:
	_side_panel = PanelContainer.new()
	_side_panel.theme = UiStyle.create_app_theme()
	_side_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_side_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_panel.add_theme_stylebox_override("panel", UiStyle.make_docked_side(UiStyle.BG_SURFACE, UiStyle.BORDER_GOLD, 12, 10))

	_side_vbox = VBoxContainer.new()
	_side_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side_vbox.add_theme_constant_override("separation", 10)
	_side_panel.add_child(_side_vbox)

	_side_hp_slot = VBoxContainer.new()
	_side_hp_slot.add_theme_constant_override("separation", 6)
	_side_vbox.add_child(_side_hp_slot)

	_side_stage_slot = VBoxContainer.new()
	_side_stage_slot.add_theme_constant_override("separation", 6)
	_side_vbox.add_child(_side_stage_slot)

	_side_toast_slot = VBoxContainer.new()
	_side_toast_slot.add_theme_constant_override("separation", 4)
	_side_vbox.add_child(_side_toast_slot)

	_side_resolution_slot = VBoxContainer.new()
	_side_resolution_slot.add_theme_constant_override("separation", 4)
	_side_vbox.add_child(_side_resolution_slot)

	# Scrollable Match Feed (fills middle area cleanly, never an empty void)
	_match_feed_panel = PanelContainer.new()
	_match_feed_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_feed_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_match_feed_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_SUBTLE, UiStyle.RADIUS_SM, 1, 10, 8))
	_side_vbox.add_child(_match_feed_panel)

	var feed_vbox := VBoxContainer.new()
	feed_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	feed_vbox.add_theme_constant_override("separation", 6)
	_match_feed_panel.add_child(feed_vbox)

	_match_feed_title = Label.new()
	_match_feed_title.add_theme_font_size_override("font_size", 11)
	_match_feed_title.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
	_match_feed_title.text = TranslationServer.translate("HUD_MATCH_FEED_TITLE")
	feed_vbox.add_child(_match_feed_title)

	_match_feed_scroll = ScrollContainer.new()
	_match_feed_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_feed_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_match_feed_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_match_feed_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	feed_vbox.add_child(_match_feed_scroll)

	_match_feed_list = VBoxContainer.new()
	_match_feed_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_match_feed_list.add_theme_constant_override("separation", 6)
	_match_feed_scroll.add_child(_match_feed_list)

	reset_match_feed()

	_side_actions_slot = VBoxContainer.new()
	_side_actions_slot.add_theme_constant_override("separation", 6)
	_side_vbox.add_child(_side_actions_slot)

	_build_tactical_tools_bar()
	if _tactical_bar_panel != null:
		_side_actions_slot.add_child(_tactical_bar_panel)

	return _side_panel


func _build_tactical_tools_bar() -> void:
	_tactical_bar_panel = PanelContainer.new()
	_tactical_bar_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tactical_bar_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, Color(0.82, 0.67, 0.35, 0.32), UiStyle.RADIUS_SM, 1, 8, 6))

	var bar_vbox := VBoxContainer.new()
	bar_vbox.add_theme_constant_override("separation", 5)
	_tactical_bar_panel.add_child(bar_vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	bar_vbox.add_child(hdr)

	_tactical_header_icon = TextureRect.new()
	_tactical_header_icon.custom_minimum_size = Vector2(16, 16)
	_tactical_header_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tactical_header_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_tactical_header_icon.texture = UiStyle.get_piece_icon(_last_human_role)
	_tactical_header_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(_tactical_header_icon)

	_tactical_header_label = Label.new()
	_tactical_header_label.add_theme_font_size_override("font_size", 11)
	_tactical_header_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_tactical_header_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tactical_header_label.clip_text = true
	UiStyle.apply_display_font(_tactical_header_label, true)
	hdr.add_child(_tactical_header_label)

	_tactical_charges_label = Label.new()
	_tactical_charges_label.add_theme_font_size_override("font_size", 11)
	_tactical_charges_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	_tactical_charges_label.text = "3/3"
	hdr.add_child(_tactical_charges_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	bar_vbox.add_child(row)

	_tactical_tool_buttons.clear()
	var hotkeys: Array[String] = ["Q", "W", "E"]
	for i: int in range(3):
		var slot_idx: int = i
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 62)
		btn.icon = UiStyle.get_tool_icon(i)
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 18)
		btn.add_theme_font_size_override("font_size", 11)
		btn.clip_text = false
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = "[%s]" % hotkeys[i]
		UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 4, 4)
		btn.pressed.connect(func() -> void: tactical_tool_requested.emit(slot_idx))
		row.add_child(btn)
		_tactical_tool_buttons.append(btn)


func update_tactical_tools(tools_state: Dictionary) -> void:
	var norm_state: Dictionary = DoctrineManager.normalize_tactical_tools_state(tools_state, _last_human_role)
	_last_tactical_state = norm_state.duplicate(true)
	if _tactical_bar_panel == null or _tactical_tool_buttons.size() < 3:
		return
	var tools: Array = norm_state.get("slots", norm_state.get("tools", []))
	var role_id: int = int(norm_state.get("role", _last_human_role))
	var rem: int = int(norm_state.get("remaining_charges", GameTypes.TACTICAL_TOOL_MAX_CHARGES))
	var max_c: int = int(norm_state.get("max_charges", GameTypes.TACTICAL_TOOL_MAX_CHARGES))
	if _tactical_header_icon != null:
		_tactical_header_icon.texture = UiStyle.get_piece_icon(role_id)
	if _tactical_header_label != null:
		var doc_name_key: String = str(norm_state.get("doctrine_name_key", ""))
		if not doc_name_key.is_empty():
			var d_title: String = TranslationServer.translate(doc_name_key)
			_tactical_header_label.text = d_title if d_title != doc_name_key else _get_piece_name(role_id)
		elif _v3_mode:
			var t_title: String = TranslationServer.translate("HUD_TACTICAL_TOOLS_TITLE")
			_tactical_header_label.text = t_title if t_title != "HUD_TACTICAL_TOOLS_TITLE" else "Komutan Mühürleri"
		else:
			_tactical_header_label.text = _get_piece_name(role_id)
	if _tactical_charges_label != null:
		_tactical_charges_label.text = "%d/%d" % [rem, max_c]
		_tactical_charges_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD if rem > 0 else UiStyle.TEXT_MUTED)

	for i: int in range(3):
		var btn: Button = _tactical_tool_buttons[i]
		if i >= tools.size():
			btn.disabled = true
			continue
		var td: Dictionary = tools[i] as Dictionary
		var hotkey: String = str(td.get("hotkey", ["Q", "W", "E"][i]))
		var name_key: String = str(td.get("name_key", ""))
		var desc_key: String = str(td.get("desc_key", ""))
		var t_name: String = TranslationServer.translate(name_key)
		if t_name == name_key or t_name.is_empty():
			t_name = str(td.get("id", hotkey))
		var t_desc: String = TranslationServer.translate(desc_key)
		if t_desc == desc_key or t_desc.is_empty():
			t_desc = t_name
		var has_charges_field: bool = td.has("charges")
		var charges_val: int = int(td.get("charges", 0))
		var is_used: bool = (charges_val <= 0) if has_charges_field else bool(td.get("used", false))
		var is_active: bool = bool(td.get("active_now", false))
		var can_now: bool = bool(td.get("usable", td.get("can_use_now", false)))

		var sealed_tag: String = TranslationServer.translate("TACTICAL_SEALED")
		if sealed_tag == "TACTICAL_SEALED":
			sealed_tag = "Mühürlü"
		var max_slot_c: int = int(td.get("max_charges", GameTypes.TACTICAL_TOOL_CHARGES_PER_SLOT))
		if has_charges_field and max_slot_c > 1:
			btn.text = "%s\n[%s] · %d" % [t_name, hotkey, charges_val]
		else:
			btn.text = "%s\n%s" % [t_name, sealed_tag if is_used else ("[%s]" % hotkey)]
		btn.tooltip_text = "%s [%s]\n%s" % [t_name, hotkey, t_desc]
		btn.disabled = is_used or (not can_now and not is_active)
		if is_active:
			UiStyle.style_chip_button(btn, true, UiStyle.SUCCESS, UiStyle.RADIUS_SM, 3, 4)
			btn.modulate = Color.WHITE
		elif is_used:
			UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 3, 4)
			btn.modulate = Color(0.55, 0.52, 0.48, 0.62)
		elif can_now:
			UiStyle.style_chip_button(btn, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 3, 4)
			btn.modulate = Color.WHITE
		else:
			UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 3, 4)
			btn.modulate = Color(0.88, 0.84, 0.78, 0.82)


func get_tactical_tool_buttons() -> Array[Button]:
	return _tactical_tool_buttons.duplicate()


func create_bottom_panel() -> PanelContainer:
	_bottom_panel = PanelContainer.new()
	_bottom_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bottom_panel.size_flags_vertical = Control.SIZE_SHRINK_END
	_bottom_panel.add_theme_stylebox_override("panel", _make_studio_panel_style(14, 16, 12))

	_bottom_vbox = VBoxContainer.new()
	_bottom_vbox.add_theme_constant_override("separation", 10)
	_bottom_panel.add_child(_bottom_vbox)

	_role_status_box = BoxContainer.new()
	_role_status_box.vertical = false
	_role_status_box.add_theme_constant_override("separation", 8)
	_bottom_vbox.add_child(_role_status_box)

	_role_label = Label.new()
	_role_label.add_theme_font_size_override("font_size", 20)
	_role_label.add_theme_color_override("font_color", Color(0.95, 0.88, 0.68, 1.0))
	_role_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_label.clip_text = true
	_role_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_role_status_box.add_child(_role_label)

	_streak_badge_label = Label.new()
	_streak_badge_label.add_theme_font_size_override("font_size", 12)
	_streak_badge_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	_streak_badge_label.visible = false
	_role_status_box.add_child(_streak_badge_label)

	_joker_status_label = null

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 15)
	_status_label.add_theme_color_override("font_color", Color(0.85, 0.92, 0.98, 1.0))
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.clip_text = false
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_role_status_box.add_child(_status_label)

	# v3.0: Legacy Castle / Bishop / Knight / Queen / Pass / Lock buttons completely removed.
	# Only Draw Offer & Resign remain neatly below the 3 gold tactical medallions.
	_actions_grid = GridContainer.new()
	_actions_grid.columns = 2
	_actions_grid.add_theme_constant_override("h_separation", 8)
	_actions_grid.add_theme_constant_override("v_separation", 6)
	_bottom_vbox.add_child(_actions_grid)

	_castle_button = null
	_bishop_button = null
	_knight_button = null
	_queen_button = null
	_pass_button = null
	_lock_move_button = null

	_offer_draw_button = Button.new()
	_offer_draw_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_offer_draw_button.custom_minimum_size = Vector2(0, 34)
	_offer_draw_button.add_theme_font_size_override("font_size", 12)
	_offer_draw_button.clip_text = false
	_offer_draw_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_offer_draw_button.text = TranslationServer.translate("UI_BTN_OFFER_DRAW")
	UiStyle.style_secondary_button(_offer_draw_button, UiStyle.RADIUS_SM, 8, 4)
	_offer_draw_button.pressed.connect(func() -> void: offer_draw_requested.emit())
	_actions_grid.add_child(_offer_draw_button)

	_surrender_button = Button.new()
	_surrender_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_surrender_button.custom_minimum_size = Vector2(0, 34)
	_surrender_button.add_theme_font_size_override("font_size", 12)
	_surrender_button.clip_text = false
	_surrender_button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_surrender_button.text = TranslationServer.translate("UI_BTN_SURRENDER")
	UiStyle.style_danger_button(_surrender_button, UiStyle.RADIUS_SM, 8, 4)
	_surrender_button.pressed.connect(func() -> void: surrender_requested.emit())
	_actions_grid.add_child(_surrender_button)

	# 4 Noble Tactical Team Signals (Act 2 Selection)
	_signal_row = GridContainer.new()
	_signal_row.columns = 4
	_signal_row.add_theme_constant_override("h_separation", 8)
	_signal_row.add_theme_constant_override("v_separation", 6)
	_signal_row.visible = false
	_bottom_vbox.add_child(_signal_row)

	for sig_id: int in [
		GameTypes.TeamSignal.GOT_THIS,
		GameTypes.TeamSignal.PUSH_KING,
		GameTypes.TeamSignal.HOLD_CENTER,
		GameTypes.TeamSignal.PLAY_SAFE,
	]:
		var captured_sig_id: int = sig_id
		var sig_btn := Button.new()
		sig_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sig_btn.custom_minimum_size = Vector2(0, 44)
		sig_btn.add_theme_font_size_override("font_size", 16)
		sig_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sig_btn.pressed.connect(func() -> void:
			trigger_signal_feedback(captured_sig_id)
			team_signal_requested.emit(captured_sig_id)
		)
		_signal_row.add_child(sig_btn)
		_signal_buttons[captured_sig_id] = sig_btn

	return _bottom_panel


func _reparent_node(node: Node, target_parent: Node) -> void:
	if node == null or target_parent == null:
		return
	var cur := node.get_parent()
	if cur == target_parent:
		return
	if cur != null:
		cur.remove_child(node)
	target_parent.add_child(node)


func is_landscape_mode() -> bool:
	return _is_landscape


func get_side_panel() -> PanelContainer:
	return _side_panel


func get_action_buttons_parent() -> Node:
	return _actions_grid.get_parent() if _actions_grid != null else null


func set_layout_mode(is_landscape: bool) -> void:
	_is_landscape = is_landscape
	var has_side: bool = (_side_panel != null and _side_hp_slot != null and _side_actions_slot != null)
	var use_landscape: bool = is_landscape and has_side

	if _top_landscape_row != null:
		_top_landscape_row.visible = use_landscape
	if _top_portrait_vbox != null:
		_top_portrait_vbox.visible = not use_landscape
	if _side_panel != null:
		_side_panel.visible = use_landscape
	if _bottom_panel != null:
		_bottom_panel.visible = not use_landscape

	if use_landscape:
		# Single slim top row (44-48px): Turn | Phase + Timer + Bar | Utility Buttons
		_apply_top_panel_style(true)
		_reparent_node(_header_row, _top_landscape_row)
		_reparent_node(_timer_row, _top_landscape_row)
		_reparent_node(_timer_bar, _top_landscape_row)
		_reparent_node(_util_btn_row, _top_landscape_row)
		if _header_row != null:
			_header_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if _turn_label != null:
			_turn_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_turn_label.clip_text = false
			_turn_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			_turn_label.add_theme_font_size_override("font_size", 13)
		if _timer_row != null:
			_timer_row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		if _phase_label != null:
			_phase_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_phase_label.clip_text = false
			_phase_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			_phase_label.add_theme_font_size_override("font_size", 13)
		if _timer_label != null:
			_timer_label.clip_text = false
			_timer_label.add_theme_font_size_override("font_size", 13)
		if _timer_bar != null:
			_timer_bar.custom_minimum_size = Vector2(68, 6)
			_timer_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_timer_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if _util_btn_row != null:
			_util_btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_util_btn_row.alignment = BoxContainer.ALIGNMENT_END
		for ub: Button in [_mute_button, _lang_button, _theme_button, _view_mode_button, _rules_button, _restart_button, _menu_button]:
			if ub != null:
				ub.size_flags_horizontal = Control.SIZE_SHRINK_END
				ub.clip_text = false
				ub.custom_minimum_size = Vector2(32 if (ub == _mute_button or ub == _rules_button) else 0, 30)
				ub.add_theme_font_size_override("font_size", 12)

		# Right command panel sections
		_reparent_node(_hp_container, _side_hp_slot)
		_reparent_node(_stage_info_section, _side_stage_slot)
		_reparent_node(_toast_slot, _side_toast_slot)
		_reparent_node(_role_status_box, _side_actions_slot)
		_reparent_node(_actions_grid, _side_actions_slot)
		_reparent_node(_signal_row, _side_actions_slot)
		if _hp_container != null:
			_hp_container.vertical = true
			_hp_container.add_theme_constant_override("separation", 8)
		if _role_status_box != null:
			_role_status_box.vertical = true
		if _status_label != null:
			_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_status_label.add_theme_font_size_override("font_size", 13)
			_status_label.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
		if _role_label != null:
			_role_label.clip_text = false
			_role_label.add_theme_font_size_override("font_size", 15)
			_role_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		if _actions_grid != null:
			_actions_grid.columns = 2
		for ab: Button in [_castle_button, _bishop_button, _knight_button, _queen_button, _pass_button, _lock_move_button]:
			if ab != null:
				ab.clip_text = false
				ab.custom_minimum_size = Vector2(0, 40)
				ab.add_theme_font_size_override("font_size", 13)
		if _signal_row != null:
			_signal_row.columns = 2
		if _resolution_title_label != null:
			_resolution_title_label.add_theme_font_size_override("font_size", 14)
		if _resolution_summary_label != null:
			_resolution_summary_label.add_theme_font_size_override("font_size", 13)
	else:
		# Portrait layout
		_apply_top_panel_style(false)
		_reparent_node(_header_row, _top_portrait_vbox)
		_reparent_node(_util_btn_row, _top_portrait_vbox)
		_reparent_node(_timer_row, _top_portrait_vbox)
		_reparent_node(_timer_bar, _top_portrait_vbox)
		_reparent_node(_hp_container, _top_portrait_vbox)
		_reparent_node(_stage_info_section, _top_portrait_vbox)
		_reparent_node(_toast_slot, _top_portrait_vbox)
		if _header_row != null:
			_header_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _turn_label != null:
			_turn_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_turn_label.add_theme_font_size_override("font_size", 18)
		if _timer_row != null:
			_timer_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _phase_label != null:
			_phase_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_phase_label.add_theme_font_size_override("font_size", 16)
		if _timer_label != null:
			_timer_label.add_theme_font_size_override("font_size", 18)
		if _timer_bar != null:
			_timer_bar.custom_minimum_size = Vector2(0, 10)
			_timer_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if _util_btn_row != null:
			_util_btn_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_util_btn_row.alignment = BoxContainer.ALIGNMENT_BEGIN
		for ub: Button in [_mute_button, _lang_button, _theme_button, _view_mode_button, _rules_button, _restart_button, _menu_button]:
			if ub != null:
				ub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				ub.clip_text = true
				ub.custom_minimum_size = Vector2(0, 36)
				ub.add_theme_font_size_override("font_size", 13)
		if _hp_container != null:
			_hp_container.vertical = false
			_hp_container.add_theme_constant_override("separation", 12)

		_reparent_node(_role_status_box, _bottom_vbox)
		_reparent_node(_actions_grid, _bottom_vbox)
		_reparent_node(_signal_row, _bottom_vbox)
		if _role_status_box != null:
			_role_status_box.vertical = false
		if _status_label != null:
			_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			_status_label.add_theme_font_size_override("font_size", 15)
		if _role_label != null:
			_role_label.add_theme_font_size_override("font_size", 16)
		if _actions_grid != null:
			_actions_grid.columns = 5
		for ab: Button in [_castle_button, _bishop_button, _knight_button, _queen_button, _pass_button, _lock_move_button]:
			if ab != null:
				ab.custom_minimum_size = Vector2(0, 48)
				ab.add_theme_font_size_override("font_size", 14)
		if _signal_row != null:
			_signal_row.columns = 4
		if _resolution_title_label != null:
			_resolution_title_label.add_theme_font_size_override("font_size", 22)
		if _resolution_summary_label != null:
			_resolution_summary_label.add_theme_font_size_override("font_size", 20)


func create_resolution_banner() -> PanelContainer:
	_resolution_banner = PanelContainer.new()
	_resolution_banner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_resolution_banner.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_resolution_banner.visible = false

	var style := UiStyle.make_panel(UiStyle.BG_ELEVATED, UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 1, 12, 8)
	_resolution_banner.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	_resolution_banner.add_child(vbox)

	_resolution_title_label = Label.new()
	_resolution_title_label.add_theme_font_size_override("font_size", 24)
	_resolution_title_label.add_theme_color_override("font_color", Color(1.0, 0.84, 0.28, 1.0))
	vbox.add_child(_resolution_title_label)

	_resolution_summary_label = Label.new()
	_resolution_summary_label.add_theme_font_size_override("font_size", 22)
	_resolution_summary_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98, 1.0))
	_resolution_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_resolution_summary_label)

	return _resolution_banner


func show_resolution_summary(items: Array[Dictionary]) -> void:
	_resolution_items = items.duplicate(true)
	if _resolution_banner != null:
		_resolution_banner.visible = true
		_refresh_resolution_banner_texts()


func hide_resolution_summary() -> void:
	_resolution_items.clear()
	if _resolution_banner != null:
		_resolution_banner.visible = false


func set_online_mode(is_online: bool) -> void:
	_is_online_mode = is_online
	if _restart_button != null:
		_restart_button.visible = false


func set_status_key(status_key: String) -> void:
	_last_status_key = status_key
	if _status_label != null:
		_status_label.text = _format_status_text(status_key, _get_piece_name(_last_human_role))
		_status_label.add_theme_color_override("font_color", _get_status_color(status_key))


func get_status_text() -> String:
	return _status_label.text if _status_label != null else ""


func _format_status_text(status_key: String, role_name: String) -> String:
	if status_key == "BOARD_HINT_OWN_PIECE_ONLY":
		return TranslationServer.translate(status_key) % role_name
	return TranslationServer.translate(status_key)


func _get_status_color(status_key: String) -> Color:
	if status_key == "BOARD_HINT_OWN_PIECE_ONLY":
		return Color(1.0, 0.86, 0.42, 1.0)
	return Color(0.85, 0.92, 0.98, 1.0)


func create_board_turn_banner() -> PanelContainer:
	_turn_banner_panel = PanelContainer.new()
	_turn_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner_panel.anchor_left = 0.5
	_turn_banner_panel.anchor_right = 0.5
	_turn_banner_panel.anchor_top = 0.0
	_turn_banner_panel.anchor_bottom = 0.0
	_turn_banner_panel.offset_left = -215.0
	_turn_banner_panel.offset_right = 215.0
	_turn_banner_panel.offset_top = 8.0
	_turn_banner_panel.offset_bottom = 38.0
	_turn_banner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	UiStyle.apply_crafted_panel(_turn_banner_panel, UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 16, 4, true)

	_turn_banner_label = Label.new()
	_turn_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn_banner_label.add_theme_font_size_override("font_size", 13)
	_turn_banner_label.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	UiStyle.apply_display_font(_turn_banner_label, true)
	_turn_banner_panel.add_child(_turn_banner_label)
	return _turn_banner_panel


func get_turn_banner_text() -> String:
	return _turn_banner_label.text if _turn_banner_label != null else ""


func set_active_turn_banner(
	active_team: int,
	is_local_turn: bool,
	actor_name: String = "",
	match_act: int = GameTypes.MatchAct.ACT_1_OPENING
) -> void:
	var is_golden_final: bool = (match_act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL)
	var is_overtime: bool = (match_act == GameTypes.MatchAct.OVERTIME)
	if _alpha_hp_card != null and _bravo_hp_card != null:
		if is_golden_final or is_overtime:
			_alpha_hp_card.modulate = Color.WHITE
			_bravo_hp_card.modulate = Color.WHITE
			_alpha_hp_card.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 1, 8, 5)
			)
			_bravo_hp_card.add_theme_stylebox_override(
				"panel",
				UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, UiStyle.BORDER_GOLD, UiStyle.RADIUS_SM, 1, 8, 5)
			)
		else:
			var a_active: bool = (active_team == GameTypes.Team.ALPHA)
			var b_active: bool = (active_team == GameTypes.Team.BRAVO)
			_alpha_hp_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if (a_active or active_team == GameTypes.Team.NONE) else Color(1.0, 1.0, 1.0, 0.60)
			_bravo_hp_card.modulate = Color(1.0, 1.0, 1.0, 1.0) if (b_active or active_team == GameTypes.Team.NONE) else Color(1.0, 1.0, 1.0, 0.60)
			var a_sb := UiStyle.make_team_accent_panel(
				UiStyle.TEAM_ALPHA,
				UiStyle.BG_SURFACE_INSET.lerp(UiStyle.TEAM_ALPHA, 0.10 if a_active else 0.0),
				UiStyle.RADIUS_SM,
				10,
				6
			)
			if a_active:
				a_sb.border_width_top = 2
			_alpha_hp_card.add_theme_stylebox_override("panel", a_sb)
			var b_sb := UiStyle.make_team_accent_panel(
				UiStyle.TEAM_BRAVO,
				UiStyle.BG_SURFACE_INSET.lerp(UiStyle.TEAM_BRAVO, 0.10 if b_active else 0.0),
				UiStyle.RADIUS_SM,
				10,
				6
			)
			if b_active:
				b_sb.border_width_top = 2
			_bravo_hp_card.add_theme_stylebox_override("panel", b_sb)

	if _turn_banner_panel == null or _turn_banner_label == null:
		return

	var banner_text: String = ""
	var border_col: Color = UiStyle.BORDER_GOLD
	var bg_col: Color = Color(0.067, 0.063, 0.059, 0.88)
	var text_col: Color = UiStyle.TEXT_PRIMARY

	if is_golden_final:
		banner_text = TranslationServer.translate("TURN_BANNER_GOLDEN_FINAL")
		border_col = UiStyle.BORDER_GOLD
		bg_col = Color(0.11, 0.088, 0.045, 0.94)
		text_col = UiStyle.ACCENT_GOLD
		_turn_banner_panel.offset_left = -270.0
		_turn_banner_panel.offset_right = 270.0
	elif is_overtime:
		banner_text = TranslationServer.translate("TURN_BANNER_OVERTIME")
		border_col = UiStyle.BORDER_GOLD
		bg_col = Color(0.11, 0.088, 0.045, 0.94)
		text_col = UiStyle.ACCENT_GOLD
		_turn_banner_panel.offset_left = -250.0
		_turn_banner_panel.offset_right = 250.0
	else:
		_turn_banner_panel.offset_left = -210.0
		_turn_banner_panel.offset_right = 210.0
		if is_local_turn:
			if active_team == GameTypes.Team.BRAVO:
				banner_text = TranslationServer.translate("TURN_BANNER_YOUR_TURN_BRAVO")
				border_col = UiStyle.TEAM_BRAVO.lerp(UiStyle.ACCENT_GOLD, 0.35)
				bg_col = Color(0.14, 0.07, 0.07, 0.90)
			else:
				banner_text = TranslationServer.translate("TURN_BANNER_YOUR_TURN_ALPHA")
				border_col = UiStyle.TEAM_ALPHA.lerp(UiStyle.ACCENT_GOLD, 0.35)
				bg_col = Color(0.07, 0.10, 0.15, 0.90)
			text_col = UiStyle.ACCENT_GOLD
		elif active_team == GameTypes.Team.ALPHA:
			var actor_disp: String = actor_name if not actor_name.is_empty() else TranslationServer.translate("TEAM_ALPHA")
			banner_text = TranslationServer.translate("TURN_BANNER_ALPHA_PLAYING") % actor_disp
			border_col = UiStyle.TEAM_ALPHA
			bg_col = Color(0.07, 0.10, 0.15, 0.88)
		elif active_team == GameTypes.Team.BRAVO:
			var actor_disp_b: String = actor_name if not actor_name.is_empty() else TranslationServer.translate("TEAM_BRAVO")
			banner_text = TranslationServer.translate("TURN_BANNER_BRAVO_PLAYING") % actor_disp_b
			border_col = UiStyle.TEAM_BRAVO
			bg_col = Color(0.14, 0.07, 0.07, 0.88)
		else:
			_turn_banner_panel.visible = false
			return

	_turn_banner_label.text = banner_text
	_turn_banner_label.add_theme_color_override("font_color", text_col)
	_turn_banner_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(bg_col, border_col, 999, 2, 16, 6))
	_turn_banner_panel.visible = true


func update_stage_hud(stage_info: Dictionary) -> void:
	_stage_info = stage_info.duplicate(true)
	_refresh_stage_hud_texts()


func show_team_signal_toast(sender_label: String, signal_id: int) -> void:
	if _signal_toast_panel == null or _signal_toast_label == null:
		return
	hide_onboarding_tip()
	if _leader_vote_bar != null and _leader_vote_bar.visible and _leader_vote_auto_hide_remaining > 0.0:
		hide_leader_vote_bar()
	var sig_text: String = TranslationServer.translate(GameTypes.get_team_signal_key(signal_id))
	_signal_toast_label.text = "%s: \"%s\"" % [sender_label, sig_text]
	_signal_toast_panel.visible = true
	_signal_toast_flash_remaining = SIGNAL_TOAST_FLASH_DURATION
	_apply_signal_toast_flash_visual()


func show_info_toast(message: String) -> void:
	if _signal_toast_panel == null or _signal_toast_label == null or message.strip_edges().is_empty():
		return
	hide_onboarding_tip()
	var upper_msg: String = message.to_upper()
	var is_block: bool = upper_msg.contains("BLOK") or upper_msg.contains("BLOCK") or upper_msg.contains("PARRY") or upper_msg.contains("БЛОК")
	_signal_toast_accent = UiStyle.DANGER if is_block else UiStyle.ACCENT_GOLD
	_apply_signal_toast_flash_visual()
	_signal_toast_label.text = message
	_signal_toast_panel.visible = true


func is_info_toast_visible() -> bool:
	return _signal_toast_panel != null and _signal_toast_panel.visible


func is_signal_toast_flashing() -> bool:
	return _signal_toast_flash_remaining > 0.0


func _apply_signal_toast_flash_visual() -> void:
	if _signal_toast_panel == null:
		return
	var ratio: float = clampf(_signal_toast_flash_remaining / SIGNAL_TOAST_FLASH_DURATION, 0.0, 1.0)
	var bg_col: Color = Color(0.075, 0.086, 0.114, 0.96).lerp(Color(0.115, 0.105, 0.095, 0.98), ratio)
	var strip_col: Color = _signal_toast_accent.lerp(UiStyle.ACCENT_GOLD_BRIGHT, ratio * 0.45)
	var style: StyleBoxFlat = UiStyle.make_team_accent_panel(strip_col, bg_col, UiStyle.RADIUS_SM, 12, 7)
	style.border_width_left = 3
	style.border_width_top = 0
	style.border_width_right = 0
	style.border_width_bottom = 0
	_signal_toast_panel.add_theme_stylebox_override("panel", style)


func hide_team_signal_toast() -> void:
	_signal_toast_flash_remaining = 0.0
	_apply_signal_toast_flash_visual()
	if _signal_toast_panel != null:
		_signal_toast_panel.visible = false
	reset_signal_feedback()


func trigger_signal_feedback(signal_id: int, cooldown_sec: float = 1.2) -> void:
	_active_signal_id = signal_id
	_signal_cooldown_remaining = maxf(0.1, cooldown_sec)
	_refresh_signal_buttons_state()


func tick_signal_feedback(delta: float) -> void:
	var dt: float = maxf(0.0, delta)
	if _leader_vote_auto_hide_remaining > 0.0:
		_leader_vote_auto_hide_remaining = maxf(0.0, _leader_vote_auto_hide_remaining - dt)
		if _leader_vote_auto_hide_remaining <= 0.0:
			hide_leader_vote_bar()
	if _signal_toast_flash_remaining > 0.0:
		_signal_toast_flash_remaining = maxf(0.0, _signal_toast_flash_remaining - dt)
		_apply_signal_toast_flash_visual()
	if _signal_cooldown_remaining <= 0.0:
		return
	_signal_cooldown_remaining = maxf(0.0, _signal_cooldown_remaining - dt)
	if _signal_cooldown_remaining <= 0.0:
		_active_signal_id = 0
		_refresh_signal_buttons_state()


func reset_signal_feedback() -> void:
	_signal_cooldown_remaining = 0.0
	_active_signal_id = 0
	_refresh_signal_buttons_state()


func _refresh_signal_buttons_state() -> void:
	var on_cooldown: bool = _signal_cooldown_remaining > 0.0
	for sig_id: Variant in _signal_buttons.keys():
		var btn: Button = _signal_buttons[sig_id] as Button
		if btn == null:
			continue
		var s_id: int = int(sig_id)
		btn.disabled = on_cooldown
		if on_cooldown and s_id == _active_signal_id:
			btn.text = TranslationServer.translate("SIGNAL_BTN_SENT")
			UiStyle.style_chip_button(btn, true, UiStyle.ACCENT_GOLD, UiStyle.RADIUS_SM, 8, 4)
			btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
		elif on_cooldown:
			btn.text = TranslationServer.translate(GameTypes.get_team_signal_key(s_id))
			UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 8, 4)
			btn.modulate = Color(0.72, 0.72, 0.72, 0.75)
		else:
			btn.text = TranslationServer.translate(GameTypes.get_team_signal_key(s_id))
			UiStyle.style_secondary_button(btn, UiStyle.RADIUS_SM, 8, 4)
			btn.modulate = Color(1.0, 1.0, 1.0, 1.0)


func show_surrender_vote_bar(initiator_label: String, can_vote: bool = true) -> void:
	if _surrender_vote_bar == null or _surrender_vote_label == null:
		return
	hide_onboarding_tip()
	if _signal_toast_panel != null:
		_signal_toast_panel.visible = false
	_surrender_vote_label.text = TranslationServer.translate("SURRENDER_VOTE_BANNER") % initiator_label
	if _surrender_agree_btn != null:
		_surrender_agree_btn.text = TranslationServer.translate("UI_BTN_AGREE")
		_surrender_agree_btn.disabled = not can_vote
	if _surrender_decline_btn != null:
		_surrender_decline_btn.text = TranslationServer.translate("UI_BTN_DECLINE")
		_surrender_decline_btn.disabled = not can_vote
	_surrender_vote_bar.visible = true


func hide_surrender_vote_bar() -> void:
	if _surrender_vote_bar != null:
		_surrender_vote_bar.visible = false


func show_draw_offer_bar(sender_label: String, can_respond: bool = true) -> void:
	if _draw_offer_bar == null or _draw_offer_label == null:
		return
	hide_onboarding_tip()
	if _signal_toast_panel != null:
		_signal_toast_panel.visible = false
	var fmt: String = TranslationServer.translate("DRAW_OFFER_RECEIVED_FMT")
	_draw_offer_label.text = (fmt % sender_label) if fmt != "DRAW_OFFER_RECEIVED_FMT" else ("%s beraberlik teklif etti." % sender_label)
	if _draw_accept_btn != null:
		_draw_accept_btn.text = TranslationServer.translate("UI_BTN_AGREE")
		_draw_accept_btn.visible = can_respond
		_draw_accept_btn.disabled = not can_respond
	if _draw_decline_btn != null:
		_draw_decline_btn.text = TranslationServer.translate("UI_BTN_DECLINE")
		_draw_decline_btn.visible = can_respond
		_draw_decline_btn.disabled = not can_respond
	_draw_offer_bar.visible = true


func hide_draw_offer_bar() -> void:
	if _draw_offer_bar != null:
		_draw_offer_bar.visible = false


func show_leader_vote_bar(message: String, can_vote: bool = false, auto_hide_sec: float = 0.0) -> void:
	if _leader_vote_bar == null or _leader_vote_label == null:
		return
	hide_onboarding_tip()
	if _signal_toast_panel != null:
		_signal_toast_panel.visible = false
	_leader_vote_label.text = message
	_leader_vote_auto_hide_remaining = maxf(0.0, auto_hide_sec)
	if _leader_vote_yes_btn != null:
		_leader_vote_yes_btn.text = TranslationServer.translate("UI_BTN_AGREE")
		_leader_vote_yes_btn.visible = can_vote
		_leader_vote_yes_btn.disabled = not can_vote
	if _leader_vote_no_btn != null:
		_leader_vote_no_btn.text = TranslationServer.translate("UI_BTN_DECLINE")
		_leader_vote_no_btn.visible = can_vote
		_leader_vote_no_btn.disabled = not can_vote
	_leader_vote_bar.visible = true


func hide_leader_vote_bar() -> void:
	_leader_vote_auto_hide_remaining = 0.0
	if _leader_vote_bar != null:
		_leader_vote_bar.visible = false


func is_leader_vote_bar_visible() -> bool:
	return _leader_vote_bar != null and _leader_vote_bar.visible


func get_leader_vote_bar_text() -> String:
	return _leader_vote_label.text if _leader_vote_label != null else ""


func are_leader_vote_buttons_visible() -> bool:
	return _leader_vote_yes_btn != null and _leader_vote_yes_btn.visible and _leader_vote_no_btn != null and _leader_vote_no_btn.visible


func show_onboarding_tip(tip_key: String) -> void:
	if _tip_panel == null or _tip_label == null or tip_key.is_empty():
		return
	if _signal_toast_panel != null:
		_signal_toast_panel.visible = false
	_tip_label.text = TranslationServer.translate(tip_key)
	_tip_panel.visible = true


func hide_onboarding_tip() -> void:
	if _tip_panel != null:
		_tip_panel.visible = false


func get_alpha_score_text() -> String:
	return _alpha_score_label.text if _alpha_score_label != null else ""


func get_bravo_score_text() -> String:
	return _bravo_score_label.text if _bravo_score_label != null else ""


func is_surrender_button_enabled() -> bool:
	return _surrender_button != null and not _surrender_button.disabled


func is_captain_transfer_visible() -> bool:
	return _captain_transfer_button != null and _captain_transfer_button.visible


func get_captain_transfer_button_text() -> String:
	return _captain_transfer_button.text if _captain_transfer_button != null else ""


func is_pass_button_enabled() -> bool:
	return _pass_button != null and not _pass_button.disabled


func is_surrender_button_visible() -> bool:
	return _surrender_button != null and _surrender_button.visible


func get_surrender_tooltip_text() -> String:
	return _surrender_button.tooltip_text if _surrender_button != null else ""


func are_team_signals_visible() -> bool:
	return _signal_row != null and _signal_row.visible


func get_turn_label_text() -> String:
	return _turn_label.text if _turn_label != null else ""


func get_stage_actor_text() -> String:
	return _stage_actor_label.text if _stage_actor_label != null else ""


func get_signal_toast_text() -> String:
	return _signal_toast_label.text if _signal_toast_label != null else ""


func get_phase_label_text() -> String:
	return _phase_label.text if _phase_label != null else ""


func get_alpha_hp_text() -> String:
	return _alpha_hp_label.text if _alpha_hp_label != null else ""


func get_bravo_hp_text() -> String:
	return _bravo_hp_label.text if _bravo_hp_label != null else ""


func is_lock_move_button_visible() -> bool:
	return _lock_move_button != null and _lock_move_button.visible


func is_lock_move_button_enabled() -> bool:
	return _lock_move_button != null and _lock_move_button.visible and not _lock_move_button.disabled


func update_ability_buttons(
	can_knight_pierce: bool,
	knight_pierce_active: bool,
	knight_cd: int,
	can_queen_pressure: bool,
	queen_pressure_active: bool,
	queen_cd: int
) -> void:
	_last_can_knight = can_knight_pierce
	_last_knight_active = knight_pierce_active
	_last_knight_cd = knight_cd
	_last_can_queen = can_queen_pressure
	_last_queen_active = queen_pressure_active
	_last_queen_cd = queen_cd
	_refresh_ability_buttons()


func update_joker_and_streak_hud(human_role: int, joker_cd: int, joker_active: bool, local_streak: int) -> void:
	if _streak_badge_label != null:
		if local_streak >= GameTypes.HOT_STREAK_THRESHOLD:
			_streak_badge_label.text = TranslationServer.translate("HUD_STREAK_BADGE_FMT") % local_streak
			_streak_badge_label.visible = true
		else:
			_streak_badge_label.visible = false
	if _joker_status_label != null:
		var joker_key: String = _get_joker_name_key(human_role)
		var j_name: String = TranslationServer.translate(joker_key)
		if joker_active:
			_joker_status_label.text = TranslationServer.translate("JOKER_BTN_ACTIVE_FMT") % j_name
			_joker_status_label.add_theme_color_override("font_color", UiStyle.SUCCESS)
		elif joker_cd > 0:
			_joker_status_label.text = TranslationServer.translate("JOKER_BTN_CD_FMT") % [j_name, joker_cd]
			_joker_status_label.add_theme_color_override("font_color", UiStyle.TEXT_MUTED)
		else:
			_joker_status_label.text = TranslationServer.translate("JOKER_BTN_READY_FMT") % j_name
			_joker_status_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		_joker_status_label.visible = true


static func _get_joker_name_key(role_id: int) -> String:
	match role_id:
		GameTypes.PieceRole.BISHOP:
			return "JOKER_BISHOP_NAME"
		GameTypes.PieceRole.KNIGHT:
			return "JOKER_KNIGHT_NAME"
		GameTypes.PieceRole.PAWN:
			return "JOKER_PAWN_NAME"
		GameTypes.PieceRole.ROOK:
			return "JOKER_ROOK_NAME"
		GameTypes.PieceRole.QUEEN:
			return "JOKER_QUEEN_NAME"
	return "JOKER_KNIGHT_NAME"


func is_knight_button_visible() -> bool:
	return _knight_button != null and _knight_button.visible


func is_knight_button_enabled() -> bool:
	return _knight_button != null and _knight_button.visible and not _knight_button.disabled


func get_knight_button_text() -> String:
	return _knight_button.text if _knight_button != null else ""


func is_queen_button_visible() -> bool:
	return _queen_button != null and _queen_button.visible


func is_queen_button_enabled() -> bool:
	return _queen_button != null and _queen_button.visible and not _queen_button.disabled


func get_series_badge_text() -> String:
	return _series_badge_label.text if _series_badge_label != null else ""


func is_series_badge_visible() -> bool:
	return _series_badge_label != null and _series_badge_label.visible


func set_view_3d_visual(is_3d: bool) -> void:
	_is_3d_view = is_3d
	if _view_mode_button != null:
		_view_mode_button.text = TranslationServer.translate("HUD_VIEW_3D" if _is_3d_view else "HUD_VIEW_2D")
	if _theme_button != null:
		_theme_button.text = TranslationServer.translate("HUD_BTN_THEME_SHORT")
		var theme_mgr: Node = _top_panel.get_node_or_null("/root/ThemeManager") if _top_panel != null else null
		if theme_mgr != null and theme_mgr.has_method("get_theme_display_name"):
			_theme_button.tooltip_text = TranslationServer.translate("HUD_BTN_THEME_FMT") % str(theme_mgr.call("get_theme_display_name"))
		else:
			_theme_button.tooltip_text = TranslationServer.translate("HUD_BTN_THEME_SHORT")


func get_view_mode_button_text() -> String:
	return _view_mode_button.text if _view_mode_button != null else ""


func get_queen_button_text() -> String:
	return _queen_button.text if _queen_button != null else ""


func _refresh_ability_buttons() -> void:
	if _knight_button != null:
		var show_knight: bool = (_last_human_role == GameTypes.PieceRole.KNIGHT)
		_knight_button.visible = show_knight
		if _last_knight_active:
			_knight_button.text = TranslationServer.translate("UI_BTN_SHIELD_PIERCE_ACTIVE")
		elif _last_knight_cd > 0:
			_knight_button.text = TranslationServer.translate("UI_BTN_SHIELD_PIERCE_COOLDOWN") % _last_knight_cd
		else:
			_knight_button.text = TranslationServer.translate("UI_BTN_SHIELD_PIERCE")
		_knight_button.disabled = not (show_knight and _last_can_knight and not _last_knight_active and _last_knight_cd == 0)

	if _queen_button != null:
		var show_queen: bool = (_last_human_role == GameTypes.PieceRole.QUEEN)
		_queen_button.visible = show_queen
		if _last_queen_active:
			_queen_button.text = TranslationServer.translate("UI_BTN_CRITICAL_PRESSURE_ACTIVE")
		elif _last_queen_cd > 0:
			_queen_button.text = TranslationServer.translate("UI_BTN_CRITICAL_PRESSURE_COOLDOWN") % _last_queen_cd
		else:
			_queen_button.text = TranslationServer.translate("UI_BTN_CRITICAL_PRESSURE")
		_queen_button.disabled = not (show_queen and _last_can_queen and not _last_queen_active and _last_queen_cd == 0)


func format_seat_label(piece_id: String, stage_info: Dictionary = _stage_info) -> String:
	if piece_id.is_empty():
		return "-"
	var seats: Dictionary = stage_info.get("seats", {})
	var entry: Dictionary = seats.get(piece_id, {})
	var local_pid: String = str(stage_info.get("local_piece_id", "alpha_0"))
	var role_id: int = int(entry.get("role", _last_human_role if piece_id == local_pid else GameTypes.PieceRole.KNIGHT))
	if entry.is_empty():
		entry = {"is_bot": piece_id != local_pid, "display_name": ""}
	return MatchStats.format_seat_display_name(
		piece_id,
		entry,
		_get_piece_name(role_id),
		local_pid,
		not _is_online_mode
	)


func _make_compact_banner(bg_col: Color, border_col: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.visible = false
	var sb := UiStyle.make_panel(bg_col, border_col, UiStyle.RADIUS_SM, 1, 10, 6)
	panel.add_theme_stylebox_override("panel", sb)
	return panel


func reset_match_feed() -> void:
	_match_feed_has_turns = false
	_chess_log_rows.clear()
	if _match_feed_list == null:
		return
	for child in _match_feed_list.get_children():
		_match_feed_list.remove_child(child)
		child.queue_free()
	var start_lbl := Label.new()
	start_lbl.text = TranslationServer.translate("HUD_MATCH_FEED_START")
	start_lbl.add_theme_font_size_override("font_size", 12)
	start_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
	start_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_match_feed_list.add_child(start_lbl)


func append_chess_move_log(
	fullmove: int,
	team: int,
	notation: String,
	is_capture: bool = false,
	parried: bool = false
) -> void:
	if _match_feed_list == null or notation.strip_edges().is_empty():
		return
	if not _match_feed_has_turns:
		_match_feed_has_turns = true
		for child in _match_feed_list.get_children():
			_match_feed_list.remove_child(child)
			child.queue_free()

	var mv_num: int = maxi(1, fullmove)
	var row_panel: PanelContainer = _chess_log_rows.get(mv_num, null) as PanelContainer
	if row_panel == null or not is_instance_valid(row_panel):
		row_panel = PanelContainer.new()
		row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row_bg := Color(0.095, 0.088, 0.078, 0.42 if (mv_num % 2 == 1) else 0.18)
		row_panel.add_theme_stylebox_override("panel", UiStyle.make_panel(row_bg, Color(0, 0, 0, 0), 2, 0, 6, 3))
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 6)
		row_panel.add_child(hbox)

		var num_lbl := Label.new()
		num_lbl.name = "MoveNum"
		num_lbl.custom_minimum_size = Vector2(28, 0)
		num_lbl.text = "%d." % mv_num
		num_lbl.add_theme_font_size_override("font_size", 12)
		num_lbl.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
		hbox.add_child(num_lbl)

		var w_lbl := Label.new()
		w_lbl.name = "WhiteMove"
		w_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w_lbl.text = ""
		w_lbl.add_theme_font_size_override("font_size", 12)
		w_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
		hbox.add_child(w_lbl)

		var b_lbl := Label.new()
		b_lbl.name = "BlackMove"
		b_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_lbl.text = ""
		b_lbl.add_theme_font_size_override("font_size", 12)
		b_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
		hbox.add_child(b_lbl)

		_match_feed_list.add_child(row_panel)
		_chess_log_rows[mv_num] = row_panel

	var hbox_cur: HBoxContainer = row_panel.get_child(0) as HBoxContainer
	var target_lbl: Label = hbox_cur.get_node("WhiteMove" if team == GameTypes.Team.ALPHA else "BlackMove") as Label
	if target_lbl != null:
		var clean_note: String = notation.strip_edges()
		if parried:
			target_lbl.text = "%s ×" % clean_note
			target_lbl.add_theme_color_override("font_color", UiStyle.DANGER.lightened(0.25))
		elif is_capture:
			target_lbl.text = "%s ✓" % clean_note
			target_lbl.add_theme_color_override("font_color", UiStyle.SUCCESS.lightened(0.22))
		else:
			target_lbl.text = clean_note
			target_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)

	while _match_feed_list.get_child_count() > 40:
		var oldest: Node = _match_feed_list.get_child(0)
		_match_feed_list.remove_child(oldest)
		oldest.queue_free()

	if _match_feed_scroll != null:
		call_deferred("_scroll_feed_to_bottom")


func append_match_feed_turn(turn_num: int, items: Array[Dictionary], extra_note: String = "") -> void:
	if _match_feed_list == null:
		return
	if not _match_feed_has_turns:
		_match_feed_has_turns = true
		for child in _match_feed_list.get_children():
			_match_feed_list.remove_child(child)
			child.queue_free()

	var lines: Array[String] = []
	for item: Dictionary in items:
		var formatted: String = _format_resolution_item(item)
		if not formatted.is_empty():
			lines.append(formatted)
	if not extra_note.strip_edges().is_empty():
		lines.append(extra_note.strip_edges())
	if lines.is_empty():
		lines.append(TranslationServer.translate("RES_SUMMARY_QUIET"))

	var primary_team: int = GameTypes.Team.NONE
	for item_t: Dictionary in items:
		var t_val: int = int(item_t.get("team", GameTypes.Team.NONE))
		if t_val == GameTypes.Team.ALPHA or t_val == GameTypes.Team.BRAVO:
			primary_team = t_val
			break
	var accent_bar: Color = UiStyle.ACCENT_GOLD
	if primary_team == GameTypes.Team.ALPHA:
		accent_bar = UiStyle.TEAM_ALPHA
	elif primary_team == GameTypes.Team.BRAVO:
		accent_bar = UiStyle.TEAM_BRAVO

	var entry := PanelContainer.new()
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var strip_sb := StyleBoxFlat.new()
	strip_sb.bg_color = Color(0.095, 0.088, 0.078, 0.52)
	strip_sb.border_color = accent_bar
	strip_sb.border_width_left = 3
	strip_sb.border_width_top = 0
	strip_sb.border_width_right = 0
	strip_sb.border_width_bottom = 0
	strip_sb.content_margin_left = 8
	strip_sb.content_margin_right = 6
	strip_sb.content_margin_top = 4
	strip_sb.content_margin_bottom = 4
	entry.add_theme_stylebox_override("panel", strip_sb)
	var entry_vbox := VBoxContainer.new()
	entry_vbox.add_theme_constant_override("separation", 1)
	entry.add_child(entry_vbox)

	var turn_hdr := Label.new()
	turn_hdr.text = TranslationServer.translate("HUD_MATCH_FEED_TURN_FMT") % turn_num
	turn_hdr.add_theme_font_size_override("font_size", 11)
	turn_hdr.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	entry_vbox.add_child(turn_hdr)

	var body_lbl := Label.new()
	body_lbl.text = "\n".join(lines)
	body_lbl.add_theme_font_size_override("font_size", 12)
	body_lbl.add_theme_color_override("font_color", UiStyle.TEXT_PRIMARY)
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	entry_vbox.add_child(body_lbl)

	_match_feed_list.add_child(entry)
	while _match_feed_list.get_child_count() > 30:
		var oldest: Node = _match_feed_list.get_child(0)
		_match_feed_list.remove_child(oldest)
		oldest.queue_free()

	if _match_feed_scroll != null:
		call_deferred("_scroll_feed_to_bottom")


func _scroll_feed_to_bottom() -> void:
	if _match_feed_scroll != null:
		var vbar: VScrollBar = _match_feed_scroll.get_v_scroll_bar()
		if vbar != null:
			_match_feed_scroll.scroll_vertical = int(vbar.max_value)


func get_match_feed_count() -> int:
	return _match_feed_list.get_child_count() if _match_feed_list != null else 0


func get_match_feed_texts() -> Array[String]:
	var out: Array[String] = []
	if _match_feed_list == null:
		return out
	for child: Node in _match_feed_list.get_children():
		var parts: Array[String] = []
		_collect_label_texts(child, parts)
		out.append(" | ".join(parts))
	return out


func _collect_label_texts(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for c: Node in node.get_children():
		_collect_label_texts(c, out)


func _refresh_stage_hud_texts() -> void:
	if _stage_info.is_empty() or _turn_label == null:
		return
	var turn_num: int = int(_stage_info.get("turn", _last_turn))
	var act: int = int(_stage_info.get("act", GameTypes.get_match_act(turn_num)))
	var act_key: String = "ACT_1_OPENING"
	if act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		act_key = "ACT_2_TEAM_WAR"
	elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
		act_key = "ACT_3_GOLDEN_FINAL"
	elif act == GameTypes.MatchAct.OVERTIME:
		act_key = "ACT_OVERTIME"

	var total_turns: int = int(_stage_info.get("total_turns", GameTypes.GOLDEN_FINAL_TURN))
	var ot_start: int = int(_stage_info.get("overtime_start_turn", GameTypes.OVERTIME_START_TURN))
	var min_surr_turn: int = int(_stage_info.get("surrender_min_turn", GameTypes.SURRENDER_MIN_TURN))
	if turn_num >= ot_start:
		_turn_label.text = "%s • %s" % [TranslationServer.translate(act_key), TranslationServer.translate("HUD_TURN") % turn_num]
	elif total_turns == GameTypes.GOLDEN_FINAL_TURN:
		_turn_label.text = "%s • %s" % [TranslationServer.translate(act_key), TranslationServer.translate("HUD_TURN_OF_19") % turn_num]
	else:
		_turn_label.text = "%s • %s" % [TranslationServer.translate(act_key), TranslationServer.translate("HUD_TURN_OF_N") % [turn_num, total_turns]]

	var scores: Dictionary = _stage_info.get("team_scores", {})
	var a_score: int = int(scores.get(GameTypes.Team.ALPHA, scores.get(str(GameTypes.Team.ALPHA), 0)))
	var b_score: int = int(scores.get(GameTypes.Team.BRAVO, scores.get(str(GameTypes.Team.BRAVO), 0)))
	var center_owner: int = int(_stage_info.get("center_owner", GameTypes.Team.NONE))

	if _alpha_score_label != null:
		var a_txt: String = TranslationServer.translate("HUD_SCORE_PTS") % a_score
		if center_owner == GameTypes.Team.ALPHA:
			a_txt += " " + TranslationServer.translate("HUD_CENTER_BONUS_BADGE")
		_alpha_score_label.text = a_txt
	if _bravo_score_label != null:
		var b_txt: String = TranslationServer.translate("HUD_SCORE_PTS") % b_score
		if center_owner == GameTypes.Team.BRAVO:
			b_txt += " " + TranslationServer.translate("HUD_CENTER_BONUS_BADGE")
		_bravo_score_label.text = b_txt

	var local_pid: String = str(_stage_info.get("local_piece_id", "alpha_0"))
	var local_team: int = int(_stage_info.get("local_team", _last_human_team))
	var captains: Dictionary = _stage_info.get("team_captains", {})
	var my_cap: String = str(captains.get(local_team, captains.get(str(local_team), "")))
	var active_pid: String = str(_stage_info.get("active_piece_id", ""))
	var atk_team: int = int(_stage_info.get("attacking_team", GameTypes.Team.NONE))
	var atk_cap: String = str(captains.get(atk_team, captains.get(str(atk_team), "")))

	var banner_team: int = atk_team
	if banner_team == GameTypes.Team.NONE and not active_pid.is_empty():
		banner_team = GameTypes.Team.ALPHA if active_pid.begins_with("alpha") else GameTypes.Team.BRAVO
	var is_local_turn: bool = false
	var actor_label: String = ""
	if act == GameTypes.MatchAct.ACT_1_OPENING:
		is_local_turn = (not active_pid.is_empty() and active_pid == local_pid)
		actor_label = format_seat_label(active_pid, _stage_info) if not active_pid.is_empty() else ""
	elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
		var act2_actor_pid: String = active_pid if not active_pid.is_empty() else atk_cap
		is_local_turn = (not active_pid.is_empty() and active_pid == local_pid)
		actor_label = format_seat_label(act2_actor_pid, _stage_info) if not act2_actor_pid.is_empty() else ""
	elif act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL or act == GameTypes.MatchAct.OVERTIME:
		is_local_turn = false
		banner_team = GameTypes.Team.NONE
	set_active_turn_banner(banner_team, is_local_turn, actor_label, act)

	var team_sizes: Dictionary = _stage_info.get("team_sizes", {})
	var my_team_size: int = int(team_sizes.get(local_team, team_sizes.get(str(local_team), GameTypes.TEAM_SIZE)))
	var atk_team_size: int = int(team_sizes.get(atk_team, team_sizes.get(str(atk_team), GameTypes.TEAM_SIZE)))
	var is_solo_team: bool = (my_team_size <= 1)

	if _stage_actor_label != null:
		if act == GameTypes.MatchAct.ACT_1_OPENING and not active_pid.is_empty():
			_stage_actor_label.text = TranslationServer.translate("HUD_ACTIVE_PLAYER_LABEL") % format_seat_label(active_pid, _stage_info)
		elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			var atk_str: String = _get_team_short(atk_team)
			var act2_disp_pid: String = active_pid if not active_pid.is_empty() else atk_cap
			if atk_team_size <= 1 or not active_pid.is_empty():
				_stage_actor_label.text = "%s  •  %s" % [atk_str, format_seat_label(act2_disp_pid, _stage_info)]
			else:
				var cap_str: String = TranslationServer.translate("HUD_CAPTAIN_LABEL") % format_seat_label(atk_cap, _stage_info)
				_stage_actor_label.text = "%s  •  [K] %s" % [atk_str, cap_str]
		else:
			_stage_actor_label.text = TranslationServer.translate(act_key)

	if _captain_transfer_button != null:
		_captain_transfer_button.text = TranslationServer.translate("UI_BTN_CAPTAIN_TRANSFER")
		var is_act2_my_turn: bool = (
			_last_phase != TurnResolver.TurnPhase.MATCH_OVER
			and act == GameTypes.MatchAct.ACT_2_TEAM_WAR
			and atk_team == local_team
		)
		_captain_transfer_button.visible = (not is_solo_team and is_act2_my_turn and not my_cap.is_empty() and local_pid != my_cap)
		_captain_transfer_button.disabled = not _captain_transfer_button.visible

	var can_local_act_selection: bool = false
	if _last_phase == TurnResolver.TurnPhase.SELECTION and _last_status_key != "STAGE_WAIT_TURN" and _last_status_key != "STAGE_WAIT_OPPONENT_TEAM" and not bool(_stage_info.get("human_lock_confirmed", false)):
		if act == GameTypes.MatchAct.ACT_1_OPENING:
			can_local_act_selection = (not active_pid.is_empty() and active_pid == local_pid)
		elif act == GameTypes.MatchAct.ACT_2_TEAM_WAR:
			can_local_act_selection = (not active_pid.is_empty() and active_pid == local_pid)
	_apply_pass_button_visual_state(can_local_act_selection)
	if _castle_button != null:
		_castle_button.disabled = not (can_local_act_selection and _last_can_castle and not _last_castle_used)

	if _surrender_button != null:
		_surrender_button.text = TranslationServer.translate("UI_BTN_SURRENDER")
		if _last_phase == TurnResolver.TurnPhase.MATCH_OVER:
			_surrender_button.visible = false
			_surrender_button.disabled = true
			_surrender_button.tooltip_text = ""
		else:
			_surrender_button.visible = true
			var can_surr: bool = (turn_num >= min_surr_turn and not bool(_stage_info.get("surrender_used", false)))
			_surrender_button.disabled = not can_surr
			_surrender_button.tooltip_text = TranslationServer.translate("SURRENDER_TOO_EARLY") if turn_num < min_surr_turn else ""

	if _signal_row != null:
		_signal_row.visible = (not is_solo_team and act == GameTypes.MatchAct.ACT_2_TEAM_WAR and _last_phase == TurnResolver.TurnPhase.SELECTION)
		_refresh_signal_buttons_state()

	if _lock_move_button != null:
		var is_my_act2_slot: bool = (active_pid == local_pid) if not active_pid.is_empty() else (atk_team == local_team)
		var show_lock: bool = (not is_solo_team and act == GameTypes.MatchAct.ACT_2_TEAM_WAR and _last_phase == TurnResolver.TurnPhase.SELECTION and is_my_act2_slot)
		_lock_move_button.visible = show_lock
		_lock_move_button.text = TranslationServer.translate("UI_BTN_LOCK_MOVE")
		var voted: bool = bool(_stage_info.get("human_has_voted", false))
		var confirmed: bool = bool(_stage_info.get("human_lock_confirmed", false))
		_lock_move_button.disabled = not (show_lock and voted and not confirmed)

	if _phase_label != null:
		_phase_label.text = _get_phase_text(_last_phase)

	if _series_badge_label != null:
		var raw_series: Variant = _stage_info.get("series_wins", {})
		if typeof(raw_series) == TYPE_DICTIONARY:
			var s_dict: Dictionary = raw_series as Dictionary
			var a_wins: int = int(s_dict.get(GameTypes.Team.ALPHA, s_dict.get(str(GameTypes.Team.ALPHA), 0)))
			var b_wins: int = int(s_dict.get(GameTypes.Team.BRAVO, s_dict.get(str(GameTypes.Team.BRAVO), 0)))
			if (a_wins + b_wins) > 0:
				_series_badge_label.text = TranslationServer.translate("HUD_SERIES_SHORT_FMT") % [a_wins, b_wins]
				_series_badge_label.visible = true
			else:
				_series_badge_label.visible = false
		else:
			_series_badge_label.visible = false


func update_hud(
	turn: int,
	phase: int,
	time_remaining: float,
	phase_duration: float,
	alpha_king_hp: int,
	bravo_king_hp: int,
	human_role: int,
	can_castle: bool,
	castle_used: bool,
	can_bishop_support: bool,
	bishop_cooldown: int,
	status_key: String = "",
	human_team: int = GameTypes.Team.ALPHA
) -> void:
	_last_turn = turn
	_last_phase = phase
	_last_time_remaining = time_remaining
	_last_phase_duration = maxf(0.01, phase_duration)
	_last_alpha_hp = alpha_king_hp
	_last_bravo_hp = bravo_king_hp
	_last_human_role = human_role
	_last_human_team = human_team
	_last_can_castle = can_castle
	_last_castle_used = castle_used
	_last_can_bishop = can_bishop_support
	_last_bishop_cd = bishop_cooldown
	if not status_key.is_empty():
		_last_status_key = status_key
	_last_status_key = _normalize_status_key_for_phase(phase, _last_status_key)

	_refresh_localized_texts()


func _normalize_status_key_for_phase(phase: int, status_key: String) -> String:
	if phase == TurnResolver.TurnPhase.QUESTION:
		if status_key in ["BOARD_NO_QUESTION", "BOARD_BISHOP_APPLIED"]:
			return status_key
		return "PHASE_QUESTION"
	if phase == TurnResolver.TurnPhase.FINAL_QUESTION:
		if status_key in ["BOARD_NO_QUESTION", "BOARD_BISHOP_APPLIED"]:
			return status_key
		return "PHASE_FINAL_QUESTION"
	if phase == TurnResolver.TurnPhase.RESOLUTION:
		return "PHASE_RESOLUTION"
	if phase == TurnResolver.TurnPhase.MATCH_OVER:
		return "PHASE_MATCH_OVER"
	return status_key


func _make_progress_bar(min_h: int, max_val: float, fill_color: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.max_value = max_val
	bar.value = max_val
	UiStyle.style_progress_bar(bar, min_h, fill_color, 3)
	return bar


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_texts()


func _on_theme_changed(_new_theme_id: String) -> void:
	_refresh_localized_texts()


func _refresh_localized_texts() -> void:
	if _turn_label == null:
		return

	if _v3_mode:
		_refresh_v3_topbar_texts()
	else:
		_turn_label.text = TranslationServer.translate("HUD_TURN") % _last_turn
	if _match_feed_title != null:
		_match_feed_title.text = TranslationServer.translate("HUD_MATCH_FEED_TITLE")
	_sudden_death_label.text = TranslationServer.translate("HUD_SUDDEN_DEATH")
	_sudden_death_label.visible = (not _v3_mode) and (_last_turn > GameTypes.SUDDEN_DEATH_TURN)
	_lang_button.text = TranslationServer.translate("UI_BTN_LANG")
	if _mute_button != null:
		_mute_button.tooltip_text = TranslationServer.translate("UI_BTN_SOUND_OFF" if _is_muted else "UI_BTN_SOUND_ON")
	if _restart_button != null:
		_restart_button.text = TranslationServer.translate("UI_BTN_RESTART")
	if _menu_button != null:
		_menu_button.text = TranslationServer.translate("UI_BTN_MENU")
	if _rules_button != null:
		_rules_button.text = TranslationServer.translate("UI_BTN_RULES_SHORT")
		_rules_button.tooltip_text = TranslationServer.translate("MENU_BTN_HOW_TO_PLAY")
	if _view_mode_button != null:
		_view_mode_button.text = TranslationServer.translate("HUD_VIEW_3D" if _is_3d_view else "HUD_VIEW_2D")
	if _theme_button != null:
		_theme_button.text = TranslationServer.translate("HUD_BTN_THEME_SHORT")
		var theme_mgr: Node = _top_panel.get_node_or_null("/root/ThemeManager") if _top_panel != null else null
		if theme_mgr != null and theme_mgr.has_method("get_theme_display_name"):
			_theme_button.tooltip_text = TranslationServer.translate("HUD_BTN_THEME_FMT") % str(theme_mgr.call("get_theme_display_name"))
		else:
			_theme_button.tooltip_text = TranslationServer.translate("HUD_BTN_THEME_SHORT")
	if _resolution_banner != null and _resolution_banner.visible:
		_refresh_resolution_banner_texts()

	if _v3_mode:
		var show_sub_timer: bool = _v3_phase in [1, 2, 4] # AUCTION, QUESTION, RESOLUTION
		# v3.0.2: Keep _phase_label and _timer_label hidden in v3 mode so phase text is NEVER duplicated!
		# _turn_label renders the single clean line: "Rapid (10+0) • Hamle 6 • Bilgi Düellosu • 10 sn"
		_phase_label.visible = false
		_timer_label.visible = false
		_timer_bar.visible = show_sub_timer
		if show_sub_timer:
			_timer_bar.value = clampf((_last_time_remaining / _last_phase_duration) * 100.0, 0.0, 100.0)
		_alpha_hp_label.text = TranslationServer.translate("HUD_WHITE_ALPHA")
		_bravo_hp_label.text = TranslationServer.translate("HUD_BLACK_BRAVO")
		if _alpha_hp_bar != null:
			_alpha_hp_bar.visible = false
		if _bravo_hp_bar != null:
			_bravo_hp_bar.visible = false
		if _alpha_hp_diamonds != null:
			_alpha_hp_diamonds.visible = false
		if _bravo_hp_diamonds != null:
			_bravo_hp_diamonds.visible = false
		if _role_label != null:
			_role_label.visible = false
		if _stage_info_section != null:
			_stage_info_section.visible = false
		if _signal_row != null:
			_signal_row.visible = false
		if not _last_tactical_state.is_empty():
			update_tactical_tools(_last_tactical_state)
		if _status_label != null:
			_status_label.text = _format_status_text(_last_status_key, "")
			_status_label.add_theme_color_override("font_color", _get_status_color(_last_status_key))
		if _offer_draw_button != null:
			_offer_draw_button.text = TranslationServer.translate("UI_BTN_OFFER_DRAW")
		if _surrender_button != null:
			_surrender_button.text = TranslationServer.translate("UI_BTN_SURRENDER")
			_surrender_button.visible = (_v3_phase != 5)
			_surrender_button.disabled = (_v3_phase == 5)
			_surrender_button.tooltip_text = ""
		return

	_phase_label.text = _get_phase_text(_last_phase)
	_timer_label.text = TranslationServer.translate("HUD_TIMER_SEC") % int(ceilf(_last_time_remaining))
	_timer_bar.value = clampf((_last_time_remaining / _last_phase_duration) * 100.0, 0.0, 100.0)

	_alpha_hp_label.text = TranslationServer.translate("HUD_ALPHA_KING") % [_last_alpha_hp, GameTypes.KING_MAX_HP]
	_alpha_hp_bar.value = float(_last_alpha_hp)
	if _alpha_hp_diamonds != null:
		_alpha_hp_diamonds.set_hp(_last_alpha_hp, GameTypes.KING_MAX_HP)
	_bravo_hp_label.text = TranslationServer.translate("HUD_BRAVO_KING") % [_last_bravo_hp, GameTypes.KING_MAX_HP]
	_bravo_hp_bar.value = float(_last_bravo_hp)
	if _bravo_hp_diamonds != null:
		_bravo_hp_diamonds.set_hp(_last_bravo_hp, GameTypes.KING_MAX_HP)
	if not _last_tactical_state.is_empty():
		update_tactical_tools(_last_tactical_state)

	var role_name: String = _get_piece_name(_last_human_role)
	_role_label.text = TranslationServer.translate("HUD_YOU_LABEL") % [role_name, _get_team_short(_last_human_team)]
	_status_label.text = _format_status_text(_last_status_key, role_name)
	_status_label.add_theme_color_override("font_color", _get_status_color(_last_status_key))

	if _castle_button != null:
		if _last_castle_used:
			_castle_button.text = TranslationServer.translate("UI_BTN_CASTLE_USED")
		else:
			_castle_button.text = TranslationServer.translate("UI_BTN_CASTLE")
		_castle_button.disabled = not (_last_phase == TurnResolver.TurnPhase.SELECTION and _last_can_castle and not _last_castle_used)

	if _bishop_button != null:
		if _last_bishop_cd > 0:
			_bishop_button.text = TranslationServer.translate("UI_BTN_BISHOP_COOLDOWN") % _last_bishop_cd
		else:
			_bishop_button.text = TranslationServer.translate("UI_BTN_BISHOP_SUPPORT")
		_bishop_button.disabled = not (_last_phase == TurnResolver.TurnPhase.QUESTION and _last_can_bishop and _last_bishop_cd == 0)

	_refresh_ability_buttons()

	if _pass_button != null:
		_pass_button.text = TranslationServer.translate("UI_BTN_PASS")
		var allow_pass: bool = (_last_phase == TurnResolver.TurnPhase.SELECTION and _last_status_key != "STAGE_WAIT_TURN" and _last_status_key != "STAGE_WAIT_OPPONENT_TEAM")
		_apply_pass_button_visual_state(allow_pass)
	if _offer_draw_button != null:
		_offer_draw_button.text = TranslationServer.translate("UI_BTN_OFFER_DRAW")
	if _surrender_button != null and _last_phase != TurnResolver.TurnPhase.MATCH_OVER:
		_surrender_button.text = TranslationServer.translate("UI_BTN_SURRENDER")
		_surrender_button.tooltip_text = ""
	_refresh_stage_hud_texts()


func has_legacy_action_buttons() -> bool:
	return _castle_button != null or _bishop_button != null or _knight_button != null or _queen_button != null or _joker_status_label != null


func _get_v3_phase_short(phase: int) -> String:
	match phase:
		1:
			return TranslationServer.translate("PHASE_AUCTION")
		2:
			var d_lbl: String = TranslationServer.translate("HUD_PHASE_DUEL_SHORT")
			return d_lbl if d_lbl != "HUD_PHASE_DUEL_SHORT" else "Bilgi Düellosu"
		3:
			return TranslationServer.translate("PHASE_PROMOTION")
		4:
			var r_lbl: String = TranslationServer.translate("HUD_PHASE_REVEAL_SHORT")
			return r_lbl if r_lbl != "HUD_PHASE_REVEAL_SHORT" else TranslationServer.translate("PHASE_RESOLUTION")
		5:
			return TranslationServer.translate("PHASE_MATCH_OVER")
	var t_key: String = "HUD_WHITE_TURN" if _v3_active_team == GameTypes.Team.ALPHA else "HUD_BLACK_TURN"
	return TranslationServer.translate(t_key)


func _refresh_v3_topbar_texts() -> void:
	if _turn_label == null:
		return
	var tc_str: String = TranslationServer.translate(GameTypes.get_time_control_label_key(_v3_time_control))
	var mv_fmt: String = TranslationServer.translate("HUD_MOVE_NUM_FMT")
	var mv_str: String = (mv_fmt % maxi(1, _v3_fullmove)) if mv_fmt != "HUD_MOVE_NUM_FMT" else ("Hamle %d" % maxi(1, _v3_fullmove))
	var ph_str: String = _get_v3_phase_short(_v3_phase)
	if _v3_phase in [1, 2, 4]:
		var timer_str: String = TranslationServer.translate("HUD_TIMER_SEC") % maxi(0, int(ceilf(_last_time_remaining)))
		_turn_label.text = "%s • %s • %s • %s" % [tc_str, mv_str, ph_str, timer_str]
	else:
		_turn_label.text = "%s • %s • %s" % [tc_str, mv_str, ph_str]


func update_v3_match_hud(
	snapshot: Dictionary,
	local_team: int,
	phase_remaining: float,
	phase_duration: float,
	status_key: String = ""
) -> void:
	_v3_mode = true
	_v3_time_control = int(snapshot.get("time_control", GameTypes.TimeControlPreset.RAPID_10_0))
	_v3_fullmove = maxi(1, int(snapshot.get("fullmove_number", 1)))
	_v3_active_team = int(snapshot.get("active_team", GameTypes.Team.ALPHA))
	_v3_phase = int(snapshot.get("phase", 0))
	_last_human_team = local_team
	_last_time_remaining = maxf(0.0, phase_remaining)
	_last_phase_duration = maxf(0.01, phase_duration)
	if not status_key.is_empty():
		_last_status_key = status_key
	_refresh_localized_texts()


func update_grandmaster_clocks(
	alpha_sec: float,
	bravo_sec: float,
	active_team: int,
	alpha_in_check: bool = false,
	bravo_in_check: bool = false,
	captured_pieces: Dictionary = {},
	material_diff: int = 0
) -> void:
	if _alpha_clock_label != null:
		_alpha_clock_label.text = GameTypes.format_clock_mmss(alpha_sec)
		var a_low: bool = alpha_sec < GameTypes.CLOCK_LOW_TIME_THRESHOLD_SECONDS
		_alpha_clock_label.add_theme_color_override("font_color", UiStyle.DANGER if a_low else UiStyle.TEXT_PRIMARY)
	if _bravo_clock_label != null:
		_bravo_clock_label.text = GameTypes.format_clock_mmss(bravo_sec)
		var b_low: bool = bravo_sec < GameTypes.CLOCK_LOW_TIME_THRESHOLD_SECONDS
		_bravo_clock_label.add_theme_color_override("font_color", UiStyle.DANGER if b_low else UiStyle.TEXT_PRIMARY)

	if _alpha_hp_card != null:
		var a_active: bool = (active_team == GameTypes.Team.ALPHA)
		var a_low: bool = alpha_sec < GameTypes.CLOCK_LOW_TIME_THRESHOLD_SECONDS
		var a_border: Color = UiStyle.DANGER if a_low else (UiStyle.ACCENT_GOLD if a_active else UiStyle.BORDER_SUBTLE)
		var a_sb := UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, a_border, UiStyle.RADIUS_SM, 1, 12, 6)
		a_sb.content_margin_right = 14
		a_sb.border_width_left = 2 if a_active else 1
		_alpha_hp_card.add_theme_stylebox_override("panel", a_sb)
	if _bravo_hp_card != null:
		var b_active: bool = (active_team == GameTypes.Team.BRAVO)
		var b_low: bool = bravo_sec < GameTypes.CLOCK_LOW_TIME_THRESHOLD_SECONDS
		var b_border: Color = UiStyle.DANGER if b_low else (UiStyle.ACCENT_GOLD if b_active else UiStyle.BORDER_SUBTLE)
		var b_sb := UiStyle.make_panel(UiStyle.BG_SURFACE_INSET, b_border, UiStyle.RADIUS_SM, 1, 12, 6)
		b_sb.content_margin_right = 14
		b_sb.border_width_left = 2 if b_active else 1
		_bravo_hp_card.add_theme_stylebox_override("panel", b_sb)

	if _alpha_hp_label != null:
		_alpha_hp_label.text = TranslationServer.translate("HUD_WHITE_ALPHA")
	if _bravo_hp_label != null:
		_bravo_hp_label.text = TranslationServer.translate("HUD_BLACK_BRAVO")
	if _alpha_score_label != null:
		_alpha_score_label.text = "+%d" % maxi(0, material_diff)
	if _bravo_score_label != null:
		_bravo_score_label.text = "+%d" % maxi(0, -material_diff)

	if _alpha_captured_label != null:
		_alpha_captured_label.text = ""
	if _bravo_captured_label != null:
		_bravo_captured_label.text = ""
	_populate_captured_tray(_alpha_captured_tray, captured_pieces.get(GameTypes.Team.ALPHA, []), GameTypes.Team.BRAVO)
	_populate_captured_tray(_bravo_captured_tray, captured_pieces.get(GameTypes.Team.BRAVO, []), GameTypes.Team.ALPHA)

	if _turn_banner_label != null:
		if alpha_in_check or bravo_in_check:
			_turn_banner_label.text = TranslationServer.translate("HUD_CHECK_BANG")
			_turn_banner_label.add_theme_color_override("font_color", UiStyle.DANGER)
		else:
			var turn_key: String = "HUD_WHITE_TURN" if active_team == GameTypes.Team.ALPHA else "HUD_BLACK_TURN"
			_turn_banner_label.text = TranslationServer.translate(turn_key)
			_turn_banner_label.add_theme_color_override("font_color", UiStyle.ACCENT_GOLD)
	if _turn_banner_panel != null:
		_turn_banner_panel.visible = true


func _populate_captured_tray(tray: HBoxContainer, arr: Variant, captured_team: int) -> void:
	if tray == null:
		return
	for ch: Node in tray.get_children():
		tray.remove_child(ch)
		ch.queue_free()
	if not (arr is Array) or (arr as Array).is_empty():
		return
	var counts: Dictionary = {}
	for entry: Variant in (arr as Array):
		var role: int = int((entry as Dictionary).get("role", GameTypes.PieceRole.PAWN)) if entry is Dictionary else int(entry)
		counts[role] = int(counts.get(role, 0)) + 1
	var tint: Color = Color("#F4EFE6") if captured_team == GameTypes.Team.ALPHA else Color("#C9756B")
	var role_order: Array[int] = [
		GameTypes.PieceRole.QUEEN,
		GameTypes.PieceRole.ROOK,
		GameTypes.PieceRole.BISHOP,
		GameTypes.PieceRole.KNIGHT,
		GameTypes.PieceRole.PAWN,
	]
	for role: int in role_order:
		var cnt: int = int(counts.get(role, 0))
		if cnt <= 0:
			continue
		var tex: Texture2D = UiStyle.get_piece_icon(role)
		if tex == null:
			continue
		var item_box := HBoxContainer.new()
		item_box.add_theme_constant_override("separation", 1)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(16, 16)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = tex
		icon.modulate = tint
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item_box.add_child(icon)
		if cnt > 1:
			var cnt_lbl := Label.new()
			cnt_lbl.text = "×%d" % cnt
			cnt_lbl.add_theme_font_size_override("font_size", 11)
			cnt_lbl.add_theme_color_override("font_color", UiStyle.TEXT_SECONDARY)
			item_box.add_child(cnt_lbl)
		tray.add_child(item_box)


func get_captured_tray_icon_count(capturing_team: int) -> int:
	var tray: HBoxContainer = _alpha_captured_tray if capturing_team == GameTypes.Team.ALPHA else _bravo_captured_tray
	if tray == null:
		return 0
	var total: int = 0
	for ch: Node in tray.get_children():
		if ch is HBoxContainer:
			for sub: Node in ch.get_children():
				if sub is TextureRect:
					total += 1
	return total


static func _format_captured_tray(arr: Variant) -> String:
	if not (arr is Array) or (arr as Array).is_empty():
		return ""
	var codes: PackedStringArray = []
	for entry: Variant in (arr as Array):
		var role: int = int((entry as Dictionary).get("role", GameTypes.PieceRole.PAWN)) if entry is Dictionary else int(entry)
		codes.append(GameTypes.get_role_short_code(role))
	return "".join(codes)


func _apply_pass_button_visual_state(enabled: bool) -> void:
	if _pass_button == null:
		return
	_pass_button.disabled = not enabled
	_pass_button.modulate = Color(1.0, 1.0, 1.0, 1.0) if enabled else Color(0.55, 0.58, 0.64, 0.65)


func _refresh_resolution_banner_texts() -> void:
	if _resolution_banner == null or _resolution_title_label == null or _resolution_summary_label == null:
		return
	_resolution_title_label.text = TranslationServer.translate("RES_BANNER_TITLE")
	if _resolution_items.is_empty():
		_resolution_summary_label.text = TranslationServer.translate("RES_SUMMARY_QUIET")
		return

	var lines: Array[String] = []
	var max_lines: int = mini(_resolution_items.size(), 4)
	for i: int in range(max_lines):
		lines.append(_format_resolution_item(_resolution_items[i]))
	_resolution_summary_label.text = "  •  ".join(lines)


func _format_resolution_item(item: Dictionary) -> String:
	var kind: String = str(item.get("kind", ""))
	var actor_team: int = int(item.get("team", GameTypes.Team.NONE))
	var actor_role: int = int(item.get("role", GameTypes.PieceRole.PAWN))
	var coord_str: String = str(item.get("coord_str", ""))
	var actor_label: String = "%s (%s)" % [_get_piece_name(actor_role), _get_team_short(actor_team)]

	match kind:
		"capture":
			return TranslationServer.translate("RES_SUMMARY_CAPTURE") % [actor_label, coord_str]
		"king_hit":
			var check_lbl: String = TranslationServer.translate("HUD_CHECK_CALL")
			if check_lbl == "HUD_CHECK_CALL":
				check_lbl = "ŞAH!"
			return "%s %s" % [check_lbl, TranslationServer.translate("RES_SUMMARY_KING_HIT") % [actor_label, int(item.get("damage", 1))]]
		"guard_broken":
			var gb_fmt: String = TranslationServer.translate("RES_SUMMARY_GUARD_BROKEN")
			if gb_fmt == "RES_SUMMARY_GUARD_BROKEN":
				gb_fmt = "%s -> %s Muhafız Piyon kırıldı!"
			return gb_fmt % [actor_label, coord_str]
		"repelled":
			var rp_fmt: String = TranslationServer.translate("RES_SUMMARY_REPELLED")
			if rp_fmt == "RES_SUMMARY_REPELLED":
				rp_fmt = "%s -> %s püskürtüldü!"
			return rp_fmt % [actor_label, coord_str]
		"damage":
			return TranslationServer.translate("RES_SUMMARY_DAMAGE") % [actor_label, coord_str, int(item.get("damage", 1))]
		"duel_win":
			return TranslationServer.translate("RES_SUMMARY_DUEL_WIN") % [coord_str, actor_label]
		"duel_draw":
			return TranslationServer.translate("RES_SUMMARY_DUEL_DRAW") % coord_str
		"castle":
			return TranslationServer.translate("RES_SUMMARY_CASTLE") % _get_team_short(actor_team)
		"auction_bid_seized":
			return TranslationServer.translate("AUCTION_BID_SEIZED_FMT") % [_get_team_short(actor_team), int(item.get("bid_seized", 0))]
		"speed_tiebreaker":
			return TranslationServer.translate("REVEAL_SPEED_TIEBREAKER_FMT") % [
				float(item.get("alpha_avg_sec", 0.0)),
				float(item.get("bravo_avg_sec", 0.0)),
			]
		"fail":
			return TranslationServer.translate("RES_SUMMARY_FAIL") % [actor_label, coord_str]
	return ""


func _get_team_short(team: int) -> String:
	if team == GameTypes.Team.ALPHA:
		return TranslationServer.translate("TEAM_ALPHA")
	if team == GameTypes.Team.BRAVO:
		return TranslationServer.translate("TEAM_BRAVO")
	return ""


func _get_phase_text(phase: int) -> String:
	match phase:
		TurnResolver.TurnPhase.IDLE:
			return TranslationServer.translate("PHASE_IDLE")
		TurnResolver.TurnPhase.SELECTION:
			var act: int = int(_stage_info.get("act", GameTypes.get_match_act(_last_turn)))
			if act == GameTypes.MatchAct.ACT_3_GOLDEN_FINAL:
				return TranslationServer.translate("PHASE_RISK_SELECTION")
			return TranslationServer.translate("PHASE_SELECTION")
		TurnResolver.TurnPhase.QUESTION:
			return TranslationServer.translate("PHASE_QUESTION")
		TurnResolver.TurnPhase.RESOLUTION:
			return TranslationServer.translate("PHASE_RESOLUTION")
		TurnResolver.TurnPhase.FINAL_QUESTION:
			return TranslationServer.translate("PHASE_FINAL_QUESTION")
		TurnResolver.TurnPhase.AUCTION:
			return TranslationServer.translate("PHASE_AUCTION")
		TurnResolver.TurnPhase.PROMOTION:
			return TranslationServer.translate("PHASE_PROMOTION")
		TurnResolver.TurnPhase.MATCH_OVER:
			return TranslationServer.translate("PHASE_MATCH_OVER")
	return TranslationServer.translate("PHASE_IDLE")


func _get_piece_name(role: int) -> String:
	match role:
		GameTypes.PieceRole.KNIGHT:
			return TranslationServer.translate("PIECE_KNIGHT_NAME")
		GameTypes.PieceRole.ROOK:
			return TranslationServer.translate("PIECE_ROOK_NAME")
		GameTypes.PieceRole.BISHOP:
			return TranslationServer.translate("PIECE_BISHOP_NAME")
		GameTypes.PieceRole.QUEEN:
			return TranslationServer.translate("PIECE_QUEEN_NAME")
		GameTypes.PieceRole.PAWN:
			return TranslationServer.translate("PIECE_PAWN_NAME")
	return ""
