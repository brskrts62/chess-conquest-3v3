extends Node
## Manages runtime language selection (tr, en, ru), device locale detection,
## and persistent user language preferences for Chess Conquest 3v3.

signal locale_changed(new_locale: String)

const LocalizationEmbedded = preload("res://scripts/core/localization_embedded.gd")
const SUPPORTED_LOCALES: PackedStringArray = ["tr", "en", "ru"]
const DEFAULT_LOCALE: String = "tr"
const LOCALIZATION_CSV_PATH: String = "res://data/localization.csv"
const PROBE_KEYS: PackedStringArray = [
	"GAME_TITLE",
	"MENU_BTN_ONLINE_3V3",
	"MENU_BTN_PRIVATE_ROOM",
	"QUIZ_WHITE_TITLE",
	"LOBBY_TITLE",
	"LOBBY_TITLE_PUBLIC",
	"LOBBY_SEAT_OPEN",
	"LOBBY_SEAT_BTN_INVITE",
	"BOARD_BADGE_YOU",
]
const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_SECTION: String = "localization"
const SETTINGS_KEY: String = "locale"

const LOCALE_DISPLAY_NAMES: Dictionary = {
	"tr": "Türkçe",
	"en": "English",
	"ru": "Русский",
}

var _current_locale: String = DEFAULT_LOCALE
var _embedded_registered: bool = false


func _init() -> void:
	register_embedded_translations()
	TranslationServer.set_locale(DEFAULT_LOCALE)


func _enter_tree() -> void:
	if not _embedded_registered or not are_core_translations_loaded():
		register_embedded_translations()
	if TranslationServer.get_locale().is_empty():
		TranslationServer.set_locale(DEFAULT_LOCALE)


func _ready() -> void:
	ensure_translations_loaded()
	var saved_locale: String = load_saved_locale()
	if not saved_locale.is_empty():
		set_locale(saved_locale, false)
	else:
		set_locale(DEFAULT_LOCALE, false)


## Returns the currently active two-letter locale code ("tr", "en", or "ru").
func get_locale() -> String:
	return _current_locale


## Returns all supported locale codes.
func get_supported_locales() -> PackedStringArray:
	return SUPPORTED_LOCALES.duplicate()


## Returns true if the given locale (or its base language subtag) is supported.
func is_supported_locale(locale: String) -> bool:
	var normalized: String = _normalize_locale(locale)
	return normalized in SUPPORTED_LOCALES


## Returns the native display name for a supported locale code.
func get_locale_display_name(locale: String) -> String:
	var normalized: String = _normalize_locale(locale)
	return LOCALE_DISPLAY_NAMES.get(normalized, normalized)


## Detects the OS/device locale and maps it to a supported locale, falling back to DEFAULT_LOCALE.
func detect_device_locale() -> String:
	var os_locale: String = OS.get_locale()
	var normalized: String = _normalize_locale(os_locale)
	if normalized in SUPPORTED_LOCALES:
		return normalized
	return DEFAULT_LOCALE


## Applies a supported locale via TranslationServer and optionally persists it to disk.
## Returns false if the locale is not supported.
func set_locale(locale: String, save_preference: bool = true) -> bool:
	var normalized: String = _normalize_locale(locale)
	if not (normalized in SUPPORTED_LOCALES):
		push_warning("LocaleManager: Unsupported locale '%s'. Supported: %s" % [locale, ", ".join(SUPPORTED_LOCALES)])
		return false

	var changed: bool = _current_locale != normalized or TranslationServer.get_locale() != normalized
	_current_locale = normalized
	TranslationServer.set_locale(normalized)

	if save_preference:
		var err: Error = save_locale(normalized)
		if err != OK:
			push_warning("LocaleManager: Failed to save locale preference (error %d)." % err)

	if changed:
		locale_changed.emit(normalized)

	return true


## Cycles to the next supported locale and saves the preference.
func cycle_locale() -> String:
	var current_index: int = SUPPORTED_LOCALES.find(_current_locale)
	var next_index: int = (current_index + 1) % SUPPORTED_LOCALES.size()
	var next_locale: String = SUPPORTED_LOCALES[next_index]
	set_locale(next_locale, true)
	return next_locale


## Persists the given (or current) locale to SETTINGS_PATH while preserving other settings sections.
func save_locale(locale: String = "") -> Error:
	var target_locale: String = _current_locale if locale.is_empty() else _normalize_locale(locale)
	if not (target_locale in SUPPORTED_LOCALES):
		return ERR_INVALID_PARAMETER

	var config := ConfigFile.new()
	if FileAccess.file_exists(SETTINGS_PATH):
		var load_err: Error = config.load(SETTINGS_PATH)
		if load_err != OK:
			push_warning("LocaleManager: Could not load existing settings at '%s' (error %d); overwriting." % [SETTINGS_PATH, load_err])

	config.set_value(SETTINGS_SECTION, SETTINGS_KEY, target_locale)
	return config.save(SETTINGS_PATH)


## Loads a previously saved supported locale from SETTINGS_PATH, or returns "" if none exists.
func load_saved_locale() -> String:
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

	var normalized: String = _normalize_locale(raw_value as String)
	if normalized in SUPPORTED_LOCALES:
		return normalized
	return ""


## Removes the saved locale preference so future launches fall back to device detection.
func clear_saved_locale() -> Error:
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


func _normalize_locale(raw_locale: String) -> String:
	var cleaned: String = raw_locale.strip_edges().to_lower()
	if cleaned.is_empty():
		return ""
	# Strip encoding/variant suffixes (e.g. "ru_ru.utf-8" -> "ru_ru") and extract base language.
	var without_encoding: String = cleaned.split(".")[0]
	var normalized_sep: String = without_encoding.replace("-", "_")
	return normalized_sep.split("_")[0]


func register_embedded_translations() -> int:
	var prev_locale: String = TranslationServer.get_locale()
	var registered: int = 0
	for loc: String in SUPPORTED_LOCALES:
		var entries: Variant = LocalizationEmbedded.TRANSLATIONS.get(loc, {})
		if typeof(entries) != TYPE_DICTIONARY:
			continue
		var dict: Dictionary = entries as Dictionary
		if dict.is_empty():
			continue
		var t := Translation.new()
		t.locale = loc
		for k: Variant in dict.keys():
			t.add_message(str(k), str(dict[k]))
		TranslationServer.add_translation(t)
		registered += 1
	_embedded_registered = registered == SUPPORTED_LOCALES.size()
	if not prev_locale.is_empty():
		TranslationServer.set_locale(prev_locale)
	return registered


func ensure_translations_loaded(force_csv_reload: bool = false) -> bool:
	if not force_csv_reload and are_core_translations_loaded():
		return true
	register_embedded_translations()
	if not force_csv_reload and are_core_translations_loaded():
		return true
	load_translations_from_csv(LOCALIZATION_CSV_PATH)
	return are_core_translations_loaded()


func are_core_translations_loaded() -> bool:
	var prev_locale: String = TranslationServer.get_locale()
	var all_ok: bool = true
	for loc: String in SUPPORTED_LOCALES:
		TranslationServer.set_locale(loc)
		for key: String in PROBE_KEYS:
			var val: String = TranslationServer.translate(key)
			if val.is_empty() or val == key:
				all_ok = false
				break
		if not all_ok:
			break
	if not prev_locale.is_empty():
		TranslationServer.set_locale(prev_locale)
	return all_ok


func load_translations_from_csv(csv_path: String = LOCALIZATION_CSV_PATH) -> int:
	var file: FileAccess = FileAccess.open(csv_path, FileAccess.READ)
	if file == null:
		return 0
	var header: PackedStringArray = file.get_csv_line(",")
	if header.is_empty():
		return 0
	header[0] = header[0].replace("\ufeff", "").strip_edges()
	var col_by_locale: Dictionary = {}
	var translations_by_locale: Dictionary = {}
	for col_idx: int in range(1, header.size()):
		var loc: String = _normalize_locale(header[col_idx])
		if loc in SUPPORTED_LOCALES and not col_by_locale.has(loc):
			col_by_locale[loc] = col_idx
			var t := Translation.new()
			t.locale = loc
			translations_by_locale[loc] = t

	while not file.eof_reached():
		var row: PackedStringArray = file.get_csv_line(",")
		if row.is_empty():
			continue
		var key: String = row[0].strip_edges()
		if key.is_empty():
			continue
		for loc: String in col_by_locale.keys():
			var idx: int = int(col_by_locale[loc])
			if idx >= row.size():
				continue
			var val: String = row[idx].replace("\\n", "\n").replace("\\t", "\t")
			var t_obj: Translation = translations_by_locale[loc]
			t_obj.add_message(key, val)

	var registered: int = 0
	for loc: String in SUPPORTED_LOCALES:
		if translations_by_locale.has(loc):
			TranslationServer.add_translation(translations_by_locale[loc] as Translation)
			registered += 1
	return registered
