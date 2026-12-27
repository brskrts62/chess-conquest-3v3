extends SceneTree

const ThemeManagerScript = preload("res://scripts/core/theme_manager.gd")
const MainMenuView = preload("res://scripts/ui/main_menu_view.gd")
const OnlineLobbyView = preload("res://scripts/ui/online_lobby_view.gd")
const RulesModal = preload("res://scripts/ui/rules_modal.gd")
const BoardView3D = preload("res://scripts/ui/board_view_3d.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failed += 1
		printerr("[FAIL] ", msg)
	else:
		print("[PASS] ", msg)


func _init() -> void:
	print("=== LoreConquest v1.9 Web-First Lobby & Blender Studio 3D Tests ===")
	call_deferred("_run_all")


func _run_all() -> void:
	await process_frame
	_test_invariants()
	await _test_main_menu_safe_margins()
	await _test_online_lobby_desktop_2col_and_no_clutter()
	await _test_rules_modal_fits_1280x720()
	await _test_3d_studio_tabletop_and_lighting()

	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
		return
	print("ALL_V19_TESTS_PASSED")
	quit(0)


func _collect_visible_buttons(node: Node, out: Array[Button]) -> void:
	if node is Control and not (node as Control).visible:
		return
	if node is Button:
		out.append(node as Button)
	for child in node.get_children():
		_collect_visible_buttons(child, out)


func _collect_visible_labels(node: Node, out: Array[Label]) -> void:
	if node is Control and not (node as Control).visible:
		return
	if node is Label:
		out.append(node as Label)
	for child in node.get_children():
		_collect_visible_labels(child, out)


func _collect_visible_line_edits(node: Node, out: Array[LineEdit]) -> void:
	if node is Control and not (node as Control).visible:
		return
	if node is LineEdit:
		out.append(node as LineEdit)
	for child in node.get_children():
		_collect_visible_line_edits(child, out)


func _rect_inside_with_margin(rect: Rect2, vp: Vector2, min_right_margin: float = 0.0, min_bottom_margin: float = 0.0) -> bool:
	return (
		rect.position.x >= -1.0
		and rect.position.y >= -1.0
		and rect.end.x <= vp.x - min_right_margin + 1.0
		and rect.end.y <= vp.y - min_bottom_margin + 1.0
	)


func _find_mesh_name_recursive(node: Node, prefix: String) -> bool:
	if node is MeshInstance3D and node.name.begins_with(prefix):
		return true
	for child in node.get_children():
		if _find_mesh_name_recursive(child, prefix):
			return true
	return false


func _test_invariants() -> void:
	var proj_cfg := ConfigFile.new()
	_assert(proj_cfg.load("res://project.godot") == OK, "project.godot loads cleanly")
	_assert(str(proj_cfg.get_value("rendering", "renderer/rendering_method.web", "")) == "gl_compatibility", "web renderer remains gl_compatibility")

	var exp_cfg := ConfigFile.new()
	_assert(exp_cfg.load("res://export_presets.cfg") == OK, "export_presets.cfg loads cleanly")
	_assert(exp_cfg.get_value("preset.0.options", "variant/thread_support", true) == false, "Web export thread_support remains false")


func _test_main_menu_safe_margins() -> void:
	var menu := MainMenuView.new()
	root.add_child(menu)
	menu.set_anchors_preset(Control.PRESET_TOP_LEFT)

	for vp: Vector2 in [Vector2(1280, 720), Vector2(1366, 768), Vector2(1920, 1080)]:
		menu.size = vp
		menu._update_card_widths()
		await process_frame
		await process_frame

		var top_bar_rect: Rect2 = menu._top_right_bar.get_global_rect()
		var mute_rect: Rect2 = menu._mute_button.get_global_rect()
		var ver_rect: Rect2 = menu._version_label.get_global_rect()
		_assert(_rect_inside_with_margin(top_bar_rect, vp, 18.0, 0.0), "MainMenu top-right bar has >=18px right margin at %s (end_x=%.1f)" % [str(vp), top_bar_rect.end.x])
		_assert(_rect_inside_with_margin(mute_rect, vp, 18.0, 0.0), "MainMenu mute button has >=18px right margin at %s (end_x=%.1f)" % [str(vp), mute_rect.end.x])
		_assert(_rect_inside_with_margin(ver_rect, vp, 18.0, 16.0), "MainMenu v1.9 label has safe right & bottom margin at %s (end=%s)" % [str(vp), str(ver_rect.end)])

	root.remove_child(menu)
	menu.free()


func _test_online_lobby_desktop_2col_and_no_clutter() -> void:
	var prev_locale: String = TranslationServer.get_locale()
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	if locale_mgr != null:
		locale_mgr.call("set_locale", "tr", false)
	else:
		TranslationServer.set_locale("tr")

	var lobby := OnlineLobbyView.new()
	root.add_child(lobby)
	lobby.set_anchors_preset(Control.PRESET_TOP_LEFT)
	lobby.size = Vector2(1280, 720)
	lobby._apply_responsive_layout()

	for mode: int in [OnlineLobbyView.LobbyEntryMode.PUBLIC, OnlineLobbyView.LobbyEntryMode.PRIVATE]:
		lobby.reset_to_idle(mode)
		await process_frame
		await process_frame

		_assert(not lobby._lobby_columns.vertical, "OnlineLobbyView uses 2-column horizontal layout at 1280x720 (mode=%d)" % mode)
		var left_rect: Rect2 = lobby._connect_card.get_global_rect()
		var right_rect: Rect2 = lobby._roster_card.get_global_rect()
		_assert(left_rect.position.x < right_rect.position.x, "Left Room card is strictly left of Right Roster card (mode=%d)" % mode)
		_assert(_rect_inside_with_margin(left_rect, Vector2(1280, 720)), "Left Room card fits inside 1280x720 (mode=%d)" % mode)
		_assert(_rect_inside_with_margin(right_rect, Vector2(1280, 720)), "Right Roster card fits inside 1280x720 (mode=%d)" % mode)
		_assert(not lobby.is_server_settings_open(), "Server Settings modal is hidden by default (mode=%d)" % mode)

		var btns: Array[Button] = []
		_collect_visible_buttons(lobby, btns)
		for b: Button in btns:
			_assert(not b.text.strip_edges() in ["Düzenle", "Edit", "Изм."], "No mobile 'Düzenle' button visible in OnlineLobbyView")
			_assert(_rect_inside_with_margin(b.get_global_rect(), Vector2(1280, 720)), "Lobby button '%s' fits inside 1280x720" % b.text)

		var labels: Array[Label] = []
		_collect_visible_labels(lobby, labels)
		for lbl: Label in labels:
			_assert(not lbl.text.contains("ws://") and not lbl.text.contains("wss://"), "No raw ws:// or wss:// visible in default lobby labels")

		var edits: Array[LineEdit] = []
		_collect_visible_line_edits(lobby, edits)
		for ed: LineEdit in edits:
			_assert(not ed.text.contains("ws://") and not ed.text.contains("wss://"), "No raw ws:// or wss:// LineEdit visible in default lobby view")

	if locale_mgr != null:
		locale_mgr.call("set_locale", prev_locale, false)
	else:
		TranslationServer.set_locale(prev_locale)
	root.remove_child(lobby)
	lobby.free()


func _test_rules_modal_fits_1280x720() -> void:
	var rules := RulesModal.new()
	root.add_child(rules)
	rules.set_anchors_preset(Control.PRESET_TOP_LEFT)
	rules.size = Vector2(1280, 720)
	rules.open_modal(0)
	await process_frame
	await process_frame

	var card_rect: Rect2 = rules._card_panel.get_global_rect()
	_assert(_rect_inside_with_margin(card_rect, Vector2(1280, 720)), "RulesModal fits inside 1280x720 without overflow (rect=%s)" % str(card_rect))

	root.remove_child(rules)
	rules.free()


func _test_3d_studio_tabletop_and_lighting() -> void:
	var bv := BoardView3D.new()
	root.add_child(bv)
	bv.size = Vector2(900, 660)
	await process_frame

	var env: Environment = bv._env_node.environment if bv._env_node != null else null
	_assert(env != null and env.tonemap_mode == Environment.TONE_MAPPER_ACES, "BoardView3D uses ACES tonemapping")
	_assert(env != null and env.glow_enabled and env.glow_intensity <= 0.35, "BoardView3D enables subtle controlled glow")
	_assert(env != null and env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY, "BoardView3D enables sky reflections")

	for theme_id: String in ThemeManagerScript.SUPPORTED_THEMES:
		bv.set_board_theme(theme_id)
		await process_frame
		_assert(bv.get_board_theme() == theme_id, "BoardView3D loads theme %s" % theme_id)
		var has_tabletop: bool = _find_mesh_name_recursive(bv._board_root, "Tabletop_")
		_assert(has_tabletop, "Theme %s includes studio Tabletop mesh" % theme_id)

	bv.queue_free()
	await process_frame
