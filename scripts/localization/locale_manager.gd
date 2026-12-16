extends Node
## Manages runtime language selection (tr, en, ru), device locale detection,
## and persistent user language preferences for Chess Conquest 3v3.

signal locale_changed(new_locale: String)

const SUPPORTED_LOCALES: PackedStringArray = ["tr", "en", "ru"]
const DEFAULT_LOCALE: String = "en"
const SETTINGS_PATH: String = "user://settings.cfg"
const SETTINGS_SECTION: String = "localization"
const SETTINGS_KEY: String = "locale"

const LOCALE_DISPLAY_NAMES: Dictionary = {
	"tr": "Türkçe",
	"en": "English",
	"ru": "Русский",
}

var _current_locale: String = DEFAULT_LOCALE


func _ready() -> void:
	var saved_locale: String = load_saved_locale()
	if not saved_locale.is_empty():
		set_locale(saved_locale, false)
	else:
		var detected_locale: String = detect_device_locale()
		set_locale(detected_locale, false)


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
