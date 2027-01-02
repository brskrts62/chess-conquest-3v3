extends SceneTree
## Headless verification for LoreConquest v3.1.3 Museum Unity & Live-Test Bug Fixes:
##   1) Portal local launch starts with 3/3 unlocked doctrines (never 0/3 Mühürlü), both HUD and QuestionModal
##   2) Match Over İstatistikler renders strictly 2 side-by-side cards (Beyaz / Siyah) — zero 5x ghost rows
##   3) embedded=1 sets safe top-left HUD margin (>= 124px) for non-overlapping ← Portal button
##   4) 3D board hides 64-square L-corner / 2Star / 3Star / King inlays, removes AccentMesh / SelectionRing /
##      GuardRing LED rings & contact-shadow discs, and renders a slim CenterGoldTicks frame (<= 8 meshes)

const MainSceneRes: PackedScene = preload("res://scenes/main.tscn")
const MainScene = preload("res://scripts/ui/main_scene.gd")
const DoctrineManager = preload("res://scripts/core/doctrine_manager.gd")
const GameTypes = preload("res://scripts/core/game_types.gd")
const MatchManager = preload("res://scripts/core/match_manager.gd")

var _failed: int = 0


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		printerr("[FAIL] %s" % msg)
		_failed += 1
	else:
		print("[PASS] %s" % msg)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== LoreConquest v3.1.3 Museum Unity & Fixes Tests ===")
	_test_doctrine_normalize_legacy_dict()
	await _test_portal_local_match_fixes()
	if _failed > 0:
		printerr("FAILED_TESTS=%d" % _failed)
		quit(1)
	else:
		print("ALL_V31_3_TESTS_PASSED")
		quit(0)


func _test_doctrine_normalize_legacy_dict() -> void:
	var legacy: Dictionary = {
		"role": GameTypes.PieceRole.KNIGHT,
		"slots": [
			{"hotkey": "Q", "name_key": "SEAL_TAC_Q_NAME", "used": false},
			{"hotkey": "W", "name_key": "SEAL_TAC_W_NAME", "used": false},
			{"hotkey": "E", "name_key": "SEAL_TAC_E_NAME", "used": false},
		],
	}
	var norm: Dictionary = DoctrineManager.normalize_tactical_tools_state(legacy, GameTypes.PieceRole.KNIGHT)
	_assert(int(norm.get("remaining_charges", -1)) == 3, "Legacy dict without charges normalizes to remaining_charges=3")
	_assert(int(norm.get("max_charges", -1)) == 3, "Legacy dict without max_charges normalizes to max_charges=3")
	var slots: Array = norm.get("slots", [])
	_assert(slots.size() == 3, "Normalized legacy dict keeps 3 slots")
	for i: int in range(slots.size()):
		var td: Dictionary = slots[i] as Dictionary
		_assert(int(td.get("charges", 0)) == 1 and not bool(td.get("used", true)), "Normalized slot %d is unlocked (charges=1)" % i)


func _count_matching_nodes(node: Node, substr: String, only_visible: bool = false) -> int:
	if node == null:
		return 0
	var total: int = 0
	if String(node.name).contains(substr):
		if not only_visible:
			total += 1
		elif node is Node3D and (node as Node3D).visible:
			total += 1
	for c: Node in node.get_children():
		total += _count_matching_nodes(c, substr, only_visible)
	return total


func _test_portal_local_match_fixes() -> void:
	var locale_mgr: Node = root.get_node_or_null("LocaleManager")
	var prev_locale: String = TranslationServer.get_locale()

	var scene: Node = MainSceneRes.instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame

	var ok_launch: bool = bool(scene.call(
		"apply_web_launch_query",
		"?launch=1&mode=local&tc=rapid&doctrine=knight&lang=tr&theme=verdigris&salon=verdigris&embedded=1",
		"https:"
	))
	await process_frame
	await process_frame

	_assert(ok_launch, "Portal local launch returns true")
	_assert(int(scene.get("_screen_state")) == MainScene.ScreenState.IN_MATCH, "Portal local launch enters IN_MATCH")
	_assert(str(scene.call("get_active_salon_theme")) == "verdigris", "Verdigris theme applied")

	# 3. embedded=1 safe top-left HUD margin
	_assert(bool(scene.call("is_embedded_portal")), "is_embedded_portal() is true when embedded=1")
	var hud: RefCounted = scene.get("_hud")
	_assert(hud != null and int(hud.call("get_top_left_safe_margin")) >= 124, "HUD top-left safe margin >= 124px when embedded=1")

	# 1. Doctrines 3/3 unlocked on match start (HUD)
	var mm: MatchManager = scene.get("_match_manager")
	_assert(mm.seats.size() == 2, "Portal local 1v1 match registers exactly 2 seats (alpha_0, bravo_0), got %d" % mm.seats.size())
	var charges_lbl: Label = hud.get("_tactical_charges_label")
	_assert(charges_lbl != null and charges_lbl.text == "3/3", "HUD doctrine charges label shows '3/3' (got '%s')" % (charges_lbl.text if charges_lbl != null else "null"))
	var hud_btns: Array = hud.call("get_tactical_tool_buttons")
	for btn_v: Variant in hud_btns:
		var b: Button = btn_v as Button
		_assert(not b.text.contains("Mühürlü") and not b.text.contains("Sealed"), "HUD seal button does not show Mühürlü on match start ('%s')" % b.text)

	# Trigger a real capture duel (e4, d5, exd5) and verify QuestionModal shows 3/3 unlocked
	mm.submit_chess_move("alpha_0", Vector2i(4, 1), Vector2i(4, 3)) # e4
	mm.submit_chess_move("bravo_0", Vector2i(3, 6), Vector2i(3, 4)) # d5
	mm.submit_chess_move("alpha_0", Vector2i(4, 3), Vector2i(3, 4)) # exd5 (capture -> auction/duel)
	if mm.get_phase() == MatchManager.TurnPhase.AUCTION:
		mm.submit_auction_bid("alpha_0", 0)
		mm.submit_auction_bid("bravo_0", 0)
	await process_frame

	var qm: Control = scene.get("_question_modal")
	if qm != null:
		var qm_count_lbl: Label = qm.get("_tactical_tools_count_lbl")
		_assert(qm_count_lbl != null and qm_count_lbl.text == "3/3", "QuestionModal shows '3/3' on first duel (got '%s')" % (qm_count_lbl.text if qm_count_lbl != null else "null"))
		var qm_btns: Array = qm.get("_tactical_tool_buttons")
		for qb_v: Variant in qm_btns:
			var qb: Button = qb_v as Button
			_assert(not qb.text.contains("Mühürlü") and not qb.text.contains("Sealed"), "QuestionModal seal button unlocked on first duel ('%s')" % qb.text)

	# 4. 3D board cleanup assertions
	var b3d: Node = scene.get("_board_view_3d")
	_assert(b3d != null, "BoardView3D exists")
	_assert(_count_matching_nodes(b3d, "Inlays_2Star", true) == 0, "No visible Inlays_2Star mesh on 3D board")
	_assert(_count_matching_nodes(b3d, "Inlay_2Star", true) == 0, "No visible Inlay_2Star meshes on 3D board")
	_assert(_count_matching_nodes(b3d, "Inlay_3Star", true) == 0, "No visible Inlay_3Star meshes on 3D board")
	_assert(_count_matching_nodes(b3d, "Inlay_King", true) == 0, "No visible Inlay_King meshes on 3D board")
	_assert(_count_matching_nodes(b3d, "AccentMesh", false) == 0, "No LED AccentMesh nodes spawned on 3D pieces")
	_assert(_count_matching_nodes(b3d, "SelectionRing", false) == 0, "No cyan SelectionRing torus spawned on 3D pieces")
	_assert(_count_matching_nodes(b3d, "GuardRing", false) == 0, "No GuardRing torus spawned on 3D board")
	var ticks: Node = b3d.find_child("CenterGoldTicks", true, false)
	_assert(ticks != null and ticks.get_child_count() <= 8, "CenterGoldTicks uses slim frame (<= 8 meshes, got %d)" % (ticks.get_child_count() if ticks != null else -1))

	# 2. Match Over İstatistikler renders strictly 2 side-by-side cards (no 5x ghost rows)
	mm.request_surrender("alpha_0")
	await process_frame
	var stats_container: VBoxContainer = scene.get("_stats_container")
	_assert(stats_container != null and stats_container.get_child_count() == 1, "Stats container holds single side-by-side row")
	var side_row: Node = stats_container.find_child("TeamStatsSideBySide", false, false)
	_assert(side_row != null and side_row.get_child_count() == 2, "Stats row has strictly 2 cards (Alpha & Bravo), got %d" % (side_row.get_child_count() if side_row != null else -1))
	_assert(side_row != null and side_row.find_child("StatsCard_Alpha", false, false) != null, "StatsCard_Alpha exists")
	_assert(side_row != null and side_row.find_child("StatsCard_Bravo", false, false) != null, "StatsCard_Bravo exists")

	if locale_mgr != null and locale_mgr.has_method("set_locale"):
		locale_mgr.call("set_locale", prev_locale if not prev_locale.is_empty() else "tr", false)
	else:
		TranslationServer.set_locale("tr")

	root.remove_child(scene)
	scene.free()
