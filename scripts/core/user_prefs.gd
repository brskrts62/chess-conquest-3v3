class_name UserPrefs
extends RefCounted
## Persistent client-side chess & visual preferences for LoreConquest v3.0.4.
## Stores settings in user://user_prefs.cfg and mirrors them to Web localStorage (lc_user_prefs_v304).

const PREFS_PATH: String = "user://user_prefs.cfg"
const SECTION: String = "prefs"
const WEB_STORAGE_KEY: String = "lc_user_prefs_v304"

const DEFAULTS: Dictionary = {
	"auto_queen": false,
	"show_coordinates": true,
	"master_volume": 0.85,
	"board_flipped": false,
	"view_mode_3d": true,
}


static func load_prefs() -> Dictionary:
	var out: Dictionary = DEFAULTS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(PREFS_PATH) == OK:
		for k: String in DEFAULTS.keys():
			out[k] = cfg.get_value(SECTION, k, DEFAULTS[k])
	if OS.has_feature("web"):
		var raw: Variant = JavaScriptBridge.eval("window.localStorage.getItem('" + WEB_STORAGE_KEY + "') || ''", true)
		if raw != null and str(raw).length() > 2:
			var parsed: Variant = JSON.parse_string(str(raw))
			if typeof(parsed) == TYPE_DICTIONARY:
				var pd: Dictionary = parsed as Dictionary
				for k: String in DEFAULTS.keys():
					if pd.has(k):
						out[k] = pd[k]
	out["master_volume"] = clampf(float(out.get("master_volume", 0.85)), 0.0, 1.0)
	return out


static func save_prefs(prefs: Dictionary) -> void:
	var merged: Dictionary = DEFAULTS.duplicate(true)
	for k: String in DEFAULTS.keys():
		if prefs.has(k):
			merged[k] = prefs[k]
	merged["master_volume"] = clampf(float(merged.get("master_volume", 0.85)), 0.0, 1.0)

	var cfg := ConfigFile.new()
	for k: String in DEFAULTS.keys():
		cfg.set_value(SECTION, k, merged[k])
	cfg.save(PREFS_PATH)

	if OS.has_feature("web"):
		var js_str: String = JSON.stringify(merged).replace("\\", "\\\\").replace("'", "\\'")
		JavaScriptBridge.eval("try { window.localStorage.setItem('" + WEB_STORAGE_KEY + "', '" + js_str + "'); } catch(e) {}", true)
