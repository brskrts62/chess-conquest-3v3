extends SceneTree
## Headless unit tests for Phase 7:
## - Web-safe MVP badge & stats prefix glyphs (no tofu/emoji in main_scene.gd or STATS_MVP_BADGE)
## - GitHub Pages workflow (.github/workflows/deploy-web.yml)
## - Dedicated server Dockerfile & .dockerignore
## - DEPLOYMENT.md cloud/Pages/cloudflared documentation
## Run: godot --headless --path . --script res://scripts/tests/test_phase7_deploy.gd

var _passed_count: int = 0
var _failed_count: int = 0
var _did_run: bool = false


func _process(_delta: float) -> bool:
	if _did_run:
		return true
	_did_run = true
	print("=== Chess Conquest 3v3 Phase 7 Deploy & Web Glyph Tests ===")
	_test_web_safe_mvp_glyphs()
	_test_github_pages_workflow()
	_test_dockerfile_and_dockerignore()
	_test_deployment_docs()

	print("=== Summary: %d passed, %d failed ===" % [_passed_count, _failed_count])
	quit(0 if _failed_count == 0 else 1)
	return true


func _assert_true(condition: bool, label: String) -> void:
	if condition:
		_passed_count += 1
		print("[PASS] %s" % label)
	else:
		_failed_count += 1
		printerr("[FAIL] %s" % label)


func _test_web_safe_mvp_glyphs() -> void:
	var csv_text: String = FileAccess.get_file_as_string("res://data/localization.csv")
	_assert_true(not csv_text.is_empty(), "data/localization.csv loads cleanly")

	var mvp_line: String = ""
	for line: String in csv_text.split("\n"):
		if line.begins_with("STATS_MVP_BADGE,"):
			mvp_line = line
			break

	_assert_true(not mvp_line.is_empty(), "STATS_MVP_BADGE row exists in localization.csv")
	_assert_true(
		mvp_line.find("🏆") == -1 and mvp_line.find("★") == -1 and mvp_line.find("MVP:") != -1,
		"STATS_MVP_BADGE uses Web-safe 'MVP:' without trophy/star glyphs"
	)

	var prev_locale: String = TranslationServer.get_locale()
	for loc: String in ["tr", "en", "ru"]:
		TranslationServer.set_locale(loc)
		var translated: String = TranslationServer.translate("STATS_MVP_BADGE")
		_assert_true(
			translated.find("🏆") == -1 and translated.find("★") == -1 and translated.find("MVP") != -1,
			"Translated STATS_MVP_BADGE (%s) has no emoji/star tofu glyphs (got '%s')" % [loc, translated]
		)
	TranslationServer.set_locale(prev_locale)

	var main_scene_src: String = FileAccess.get_file_as_string("res://scripts/ui/main_scene.gd")
	_assert_true(not main_scene_src.is_empty(), "scripts/ui/main_scene.gd loads cleanly")
	_assert_true(
		main_scene_src.find("🏆") == -1 and main_scene_src.find("★") == -1,
		"main_scene.gd contains no trophy or star Unicode glyphs"
	)
	_assert_true(
		main_scene_src.find("_mvp_label") != -1 and main_scene_src.find("🏆") == -1 and main_scene_src.find("★") == -1,
		"main_scene.gd uses Web-safe _mvp_label without tofu glyphs"
	)


func _test_github_pages_workflow() -> void:
	var wf_text: String = FileAccess.get_file_as_string("res://.github/workflows/deploy-web.yml")
	_assert_true(not wf_text.is_empty(), ".github/workflows/deploy-web.yml exists")
	_assert_true(
		wf_text.find("4.7.2-stable") != -1
		and wf_text.find("workflow_dispatch") != -1
		and wf_text.find("main") != -1,
		"deploy-web.yml targets Godot 4.7.2-stable, main branch, and workflow_dispatch"
	)
	_assert_true(
		wf_text.find("--export-release \"Web\" build/web/game.html") != -1
		and wf_text.find("assemble_web_build.py") != -1
		and wf_text.find("upload-pages-artifact") != -1
		and wf_text.find("deploy-pages") != -1,
		"deploy-web.yml exports Web preset to game.html, runs assemble_web_build.py, and deploys via official GitHub Pages actions"
	)


func _test_dockerfile_and_dockerignore() -> void:
	var df_text: String = FileAccess.get_file_as_string("res://Dockerfile")
	_assert_true(not df_text.is_empty(), "Dockerfile exists")
	_assert_true(
		df_text.find("4.7.2-stable") != -1
		and df_text.find("--headless") != -1
		and df_text.find("--server") != -1
		and df_text.find("PORT") != -1
		and df_text.find("ROOM_CODE") != -1
		and df_text.find("--port=${PORT:-8765}") != -1
		and df_text.find("--room=${ROOM_CODE:-TEST}") != -1,
		"Dockerfile configures headless Godot 4.7.2-stable server with PORT and ROOM_CODE"
	)

	var di_text: String = FileAccess.get_file_as_string("res://.dockerignore")
	_assert_true(not di_text.is_empty(), ".dockerignore exists")
	_assert_true(
		di_text.find("build/") != -1 and di_text.find(".git/") != -1 and di_text.find(".godot/") != -1,
		".dockerignore excludes build/, .git/, and .godot/"
	)


func _test_deployment_docs() -> void:
	var doc_text: String = FileAccess.get_file_as_string("res://DEPLOYMENT.md")
	_assert_true(not doc_text.is_empty(), "DEPLOYMENT.md exists")
	_assert_true(
		doc_text.find("Settings") != -1
		and doc_text.find("Pages") != -1
		and doc_text.find("GitHub Actions") != -1
		and doc_text.find("Dockerfile") != -1
		and doc_text.find("cloudflared tunnel --url http://localhost:8765") != -1,
		"DEPLOYMENT.md documents GitHub Pages Settings, Dockerfile cloud deploy, and cloudflared wss:// tunnel"
	)
