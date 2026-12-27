extends Node
## Manages 3D arena themes, calibrated studio lighting profiles, and persistent
## theme preferences (user://settings.cfg + Web localStorage) for Chess Conquest 3v3.

signal theme_changed(new_theme_id: String)

const THEME_ROYAL_GOLD: String = "royal_gold"
const THEME_VEINED_MARBLE: String = "veined_marble"
const THEME_CLASSIC_WALNUT: String = "classic_walnut"
const THEME_CRYSTAL_GLASS: String = "crystal_glass"
const THEME_SCULPTED_BAROQUE: String = "sculpted_baroque"

const DEFAULT_THEME: String = THEME_ROYAL_GOLD
const SUPPORTED_THEMES: PackedStringArray = [
	THEME_ROYAL_GOLD,
	THEME_VEINED_MARBLE,
	THEME_CLASSIC_WALNUT,
	THEME_CRYSTAL_GLASS,
	THEME_SCULPTED_BAROQUE,
]

const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_SECTION: String = "visual"
const SETTINGS_KEY: String = "theme_3d"
const WEB_STORAGE_KEY: String = "chess_conquest_theme_3d"

# Explicit preloads guarantee all 5 theme GLBs are packed into WebGL .pck exports.
const THEME_BOARD_SCENES: Dictionary = {
	THEME_ROYAL_GOLD: preload("res://assets/3d/themes/royal_gold_board.glb"),
	THEME_VEINED_MARBLE: preload("res://assets/3d/themes/veined_marble_board.glb"),
	THEME_CLASSIC_WALNUT: preload("res://assets/3d/themes/classic_walnut_board.glb"),
	THEME_CRYSTAL_GLASS: preload("res://assets/3d/themes/crystal_glass_board.glb"),
	THEME_SCULPTED_BAROQUE: preload("res://assets/3d/themes/sculpted_baroque/sculpted_baroque_board.glb"),
}

const THEME_NAME_KEYS: Dictionary = {
	THEME_ROYAL_GOLD: "THEME_NAME_ROYAL_GOLD",
	THEME_VEINED_MARBLE: "THEME_NAME_VEINED_MARBLE",
	THEME_CLASSIC_WALNUT: "THEME_NAME_CLASSIC_WALNUT",
	THEME_CRYSTAL_GLASS: "THEME_NAME_CRYSTAL_GLASS",
	THEME_SCULPTED_BAROQUE: "THEME_NAME_SCULPTED_BAROQUE",
}

const THEME_SWATCHES: Dictionary = {
	THEME_ROYAL_GOLD: [Color("#3B1C16"), Color("#E0D5C2"), Color("#D8B35E")],
	THEME_VEINED_MARBLE: [Color("#242832"), Color("#D5C7B0"), Color("#A68E68")],
	THEME_CLASSIC_WALNUT: [Color("#4B2E1E"), Color("#D6A76C"), Color("#C8A45C")],
	THEME_CRYSTAL_GLASS: [Color("#1B2536"), Color("#C6D8EB"), Color("#E4BE64")],
	THEME_SCULPTED_BAROQUE: [Color("#361E12"), Color("#E6D9C3"), Color("#E2BA5E")],
}

const LIGHTING_PROFILES: Dictionary = {
	THEME_ROYAL_GOLD: {
		"bg_color": Color("#11100F"),
		"sky_top": Color("#2A2622"),
		"sky_horizon": Color("#42382D"),
		"sky_ground": Color("#141210"),
		"ambient_color": Color("#949CAE"),
		"ambient_energy_web": 0.48,
		"ambient_energy_hdri": 0.50,
		"exposure": 0.88,
		"tonemap_white": 1.60,
		"key_color": Color("#FFF1DC"),
		"key_energy": 0.96,
		"rim_color": Color("#E2C688"),
		"rim_energy": 0.52,
		"fill_color": Color("#DDE7F5"),
		"fill_energy": 0.28,
		"act3_ambient_color": Color("#A29680"),
		"act3_key_color": Color("#FFE2A8"),
		"act3_key_energy": 1.02,
		"act3_rim_color": Color("#FFBD5C"),
		"act3_rim_energy": 0.58,
		"act3_fill_color": Color("#F2DFC0"),
		"act3_fill_energy": 0.30,
	},
	THEME_VEINED_MARBLE: {
		"bg_color": Color("#121316"),
		"sky_top": Color("#262B34"),
		"sky_horizon": Color("#3C424E"),
		"sky_ground": Color("#121418"),
		"ambient_color": Color("#9097A4"),
		"ambient_energy_web": 0.46,
		"ambient_energy_hdri": 0.48,
		"exposure": 0.88,
		"tonemap_white": 1.60,
		"key_color": Color("#F8F4EC"),
		"key_energy": 0.94,
		"rim_color": Color("#C6DCFF"),
		"rim_energy": 0.52,
		"fill_color": Color("#E2E8F2"),
		"fill_energy": 0.28,
		"act3_ambient_color": Color("#9E9484"),
		"act3_key_color": Color("#FFE6B6"),
		"act3_key_energy": 0.98,
		"act3_rim_color": Color("#FFC266"),
		"act3_rim_energy": 0.56,
		"act3_fill_color": Color("#F0E1C6"),
		"act3_fill_energy": 0.29,
	},
	THEME_CLASSIC_WALNUT: {
		"bg_color": Color("#13100E"),
		"sky_top": Color("#2C221B"),
		"sky_horizon": Color("#463529"),
		"sky_ground": Color("#15110E"),
		"ambient_color": Color("#9A8E82"),
		"ambient_energy_web": 0.48,
		"ambient_energy_hdri": 0.50,
		"exposure": 0.88,
		"tonemap_white": 1.62,
		"key_color": Color("#FFEFD4"),
		"key_energy": 0.96,
		"rim_color": Color("#DFC498"),
		"rim_energy": 0.48,
		"fill_color": Color("#EDE0CE"),
		"fill_energy": 0.28,
		"act3_ambient_color": Color("#AA967B"),
		"act3_key_color": Color("#FFE0A0"),
		"act3_key_energy": 1.00,
		"act3_rim_color": Color("#FFBB55"),
		"act3_rim_energy": 0.56,
		"act3_fill_color": Color("#F5DFBC"),
		"act3_fill_energy": 0.30,
	},
	THEME_CRYSTAL_GLASS: {
		"bg_color": Color("#0C1018"),
		"sky_top": Color("#1A263C"),
		"sky_horizon": Color("#2E4468"),
		"sky_ground": Color("#0E141E"),
		"ambient_color": Color("#7F94B8"),
		"ambient_energy_web": 0.50,
		"ambient_energy_hdri": 0.52,
		"exposure": 0.90,
		"tonemap_white": 1.65,
		"key_color": Color("#F2F7FF"),
		"key_energy": 0.98,
		"rim_color": Color("#9AD0FF"),
		"rim_energy": 0.66,
		"fill_color": Color("#CFE0F8"),
		"fill_energy": 0.30,
		"act3_ambient_color": Color("#8B98B4"),
		"act3_key_color": Color("#FFE8BE"),
		"act3_key_energy": 1.02,
		"act3_rim_color": Color("#FFC96E"),
		"act3_rim_energy": 0.68,
		"act3_fill_color": Color("#EAE0D0"),
		"act3_fill_energy": 0.32,
	},
	THEME_SCULPTED_BAROQUE: {
		"bg_color": Color("#110F10"),
		"sky_top": Color("#2A221E"),
		"sky_horizon": Color("#443628"),
		"sky_ground": Color("#131010"),
		"ambient_color": Color("#9B8F86"),
		"ambient_energy_web": 0.48,
		"ambient_energy_hdri": 0.50,
		"exposure": 0.89,
		"tonemap_white": 1.62,
		"key_color": Color("#FFF0D8"),
		"key_energy": 0.96,
		"rim_color": Color("#FFD9A0"),
		"rim_energy": 0.60,
		"fill_color": Color("#E6DFD6"),
		"fill_energy": 0.28,
		"act3_ambient_color": Color("#A8957E"),
		"act3_key_color": Color("#FFE2A6"),
		"act3_key_energy": 1.02,
		"act3_rim_color": Color("#FFBE5E"),
		"act3_rim_energy": 0.64,
		"act3_fill_color": Color("#F4E2C4"),
		"act3_fill_energy": 0.30,
	},
}

var _current_theme: String = DEFAULT_THEME


func _ready() -> void:
	var saved: String = load_saved_theme()
	if not saved.is_empty():
		_current_theme = saved
	else:
		_current_theme = DEFAULT_THEME


func get_theme() -> String:
	return _current_theme


func get_supported_themes() -> PackedStringArray:
	return SUPPORTED_THEMES.duplicate()


func is_supported_theme(theme_id: String) -> bool:
	return _normalize_theme_id(theme_id) in SUPPORTED_THEMES


func set_theme(theme_id: String, save_preference: bool = true) -> bool:
	var normalized: String = _normalize_theme_id(theme_id)
	if not (normalized in SUPPORTED_THEMES):
		push_warning("ThemeManager: Unsupported theme '%s'." % theme_id)
		return false

	var changed: bool = (_current_theme != normalized)
	_current_theme = normalized

	if save_preference:
		var err: Error = save_theme(normalized)
		if err != OK:
			push_warning("ThemeManager: Failed to save theme preference (error %d)." % err)

	if changed:
		theme_changed.emit(normalized)
	return true


func cycle_theme() -> String:
	var idx: int = SUPPORTED_THEMES.find(_current_theme)
	var next_idx: int = (idx + 1) % SUPPORTED_THEMES.size()
	var next_id: String = SUPPORTED_THEMES[next_idx]
	set_theme(next_id, true)
	return next_id


func get_board_scene(theme_id: String = "") -> PackedScene:
	var target: String = _current_theme if theme_id.is_empty() else _normalize_theme_id(theme_id)
	if THEME_BOARD_SCENES.has(target):
		return THEME_BOARD_SCENES[target] as PackedScene
	return THEME_BOARD_SCENES[DEFAULT_THEME] as PackedScene


func get_theme_name_key(theme_id: String = "") -> String:
	var target: String = _current_theme if theme_id.is_empty() else _normalize_theme_id(theme_id)
	return str(THEME_NAME_KEYS.get(target, THEME_NAME_KEYS[DEFAULT_THEME]))


func get_theme_display_name(theme_id: String = "") -> String:
	var key: String = get_theme_name_key(theme_id)
	var translated: String = TranslationServer.translate(key)
	if not translated.is_empty() and translated != key:
		return translated
	return key


func get_theme_swatch_colors(theme_id: String = "") -> Array[Color]:
	var target: String = _current_theme if theme_id.is_empty() else _normalize_theme_id(theme_id)
	var raw: Array = THEME_SWATCHES.get(target, THEME_SWATCHES[DEFAULT_THEME])
	var out: Array[Color] = []
	for c in raw:
		if c is Color:
			out.append(c as Color)
	return out


func get_lighting_profile(theme_id: String = "") -> Dictionary:
	var target: String = _current_theme if theme_id.is_empty() else _normalize_theme_id(theme_id)
	var prof: Dictionary = LIGHTING_PROFILES.get(target, LIGHTING_PROFILES[DEFAULT_THEME])
	return prof.duplicate()


func save_theme(theme_id: String = "") -> Error:
	var target: String = _current_theme if theme_id.is_empty() else _normalize_theme_id(theme_id)
	if not (target in SUPPORTED_THEMES):
		return ERR_INVALID_PARAMETER

	_save_web_local_storage(target)

	var config := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_PATH):
		var load_err: Error = config.load(SETTINGS_PATH)
		if load_err != OK:
			push_warning("ThemeManager: Could not load existing settings at '%s' (error %d); overwriting." % [SETTINGS_PATH, load_err])

	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, target)
	return config.save(SETTINGS_PATH)


func load_saved_theme() -> String:
	var web_saved: String = _load_web_local_storage()
	if not web_saved.is_empty():
		return web_saved

	if not FileAccess.file_exists(SETTINGS_PATH):
		return ""

	var config := ConfigFile.new()
	var err: Error = config.load(SETTINGS_PATH)
	if err != OK:
		return ""

	if not config.has_section_key(SETTINGS_SECTION, SETTINGS_KEY):
		return ""

	var raw_value: Variant = config.get_value(SETTINGS_SECTION, SETTINGS_KEY, "")
	if typeof(raw_value) != TYPE_STRING:
		return ""

	var normalized: String = _normalize_theme_id(raw_value as String)
	if normalized in SUPPORTED_THEMES:
		return normalized
	return ""


func clear_saved_theme() -> Error:
	_clear_web_local_storage()
	if not FileAccess.file_exists(SETTINGS_PATH):
		return OK

	var config := ConfigFile.new()
	var err: Error = config.load(SETTINGS_PATH)
	if err != OK:
		return err

	if config.has_section_key(SETTINGS_SECTION, SETTINGS_KEY):
		config.erase_section_key(SETTINGS_SECTION, SETTINGS_KEY)
		return config.save(SETTINGS_PATH)
	return OK


func _normalize_theme_id(raw_id: String) -> String:
	return raw_id.strip_edges().to_lower()


func _save_web_local_storage(theme_id: String) -> void:
	if not OS.has_feature("web"):
		return
	var safe_id: String = theme_id.replace("'", "")
	JavaScriptBridge.eval("try { window.localStorage.setItem('%s', '%s'); } catch(e) {}" % [WEB_STORAGE_KEY, safe_id])


func _load_web_local_storage() -> String:
	if not OS.has_feature("web"):
		return ""
	var res: Variant = JavaScriptBridge.eval("try { window.localStorage.getItem('%s') || ''; } catch(e) { ''; }" % WEB_STORAGE_KEY)
	if typeof(res) == TYPE_STRING:
		var normalized: String = _normalize_theme_id(res as String)
		if normalized in SUPPORTED_THEMES:
			return normalized
	return ""


func _clear_web_local_storage() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("try { window.localStorage.removeItem('%s'); } catch(e) {}" % WEB_STORAGE_KEY)
