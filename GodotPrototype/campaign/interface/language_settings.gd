extends RefCounted

const FOLIO_SCRIPT := "res://campaign/interface/folio.gd"
const ENTRY_SCRIPT := "res://campaign/interface/entry.gd"
const CAPTIONS_PATH := "res://localization/en_subtitles.json"
const ENGLISH_ROOT := "res://localization/en/"
static var _voice := ""
static var _subtitles := ""
static var _confirmed := false
static var _catalog: Dictionary
static var _catalog_loaded := false
static var _durations: Dictionary

static func _read() -> void:
	if not _voice.is_empty():
		return
	var folio := load(FOLIO_SCRIPT)
	var cfg: ConfigFile = folio.preferences()
	var initial := "en" if OS.get_locale_language() == "en" else "ru"
	# Returning players keep the language and subtitle visibility of their old build.
	if FileAccess.file_exists(folio.PREFS) or FileAccess.file_exists(load(ENTRY_SCRIPT).SAVE_PATH):
		initial = "ru"
	var voice := str(cfg.get_value("language", "voice", initial))
	var subs := str(cfg.get_value("language", "subtitles", initial if cfg.get_value("display", "subtitles", true) else "off"))
	_confirmed = voice in ["en", "ru"] and subs in ["en", "ru", "off"] and cfg.has_section_key("language", "voice") and cfg.has_section_key("language", "subtitles")
	_voice = voice if voice in ["en", "ru"] else initial
	_subtitles = subs if subs in ["en", "ru", "off"] else initial

static func needs_selection() -> bool:
	_read()
	return not _confirmed

static func voice_language() -> String:
	_read()
	return _voice

static func subtitle_language() -> String:
	_read()
	return _subtitles

static func subtitles_enabled() -> bool:
	return subtitle_language() != "off"

static func choose(voice: String, subs: String) -> Error:
	if voice not in ["ru", "en"] or subs not in ["ru", "en", "off"]:
		return ERR_INVALID_PARAMETER
	var folio := load(FOLIO_SCRIPT)
	var cfg: ConfigFile = folio.preferences()
	cfg.set_value("language", "voice", voice)
	cfg.set_value("language", "subtitles", subs)
	cfg.set_value("display", "subtitles", subs != "off")
	var result := cfg.save(folio.PREFS)
	if result == OK:
		var changed := voice != _voice or subs != _subtitles
		_voice = voice
		_subtitles = subs
		_confirmed = true
		if changed:
			var tree := Engine.get_main_loop() as SceneTree
			if tree:
				tree.call_group("spoken_language_observers", "refresh_spoken_language")
	return result

static func _exists(path: String) -> bool:
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)

static func _english_path(path: String) -> String:
	return ENGLISH_ROOT + path.trim_prefix("res://")

static func voice_path(path: String) -> String:
	if voice_language() == "en" and path.begins_with("res://") and not path.begins_with(ENGLISH_ROOT):
		var candidate := _english_path(path)
		if _exists(candidate):
			return candidate
	return path

static func shared_voice_duration(path: String) -> float:
	if path.is_empty():
		return 0.0
	if _durations.has(path):
		return _durations[path]
	var longest := 0.0
	for candidate: String in [path, _english_path(path)]:
		var stream: AudioStream
		if ResourceLoader.exists(candidate):
			stream = load(candidate) as AudioStream
		elif candidate.ends_with(".ogg") and FileAccess.file_exists(candidate):
			stream = AudioStreamOggVorbis.load_from_file(candidate)
		if stream:
			longest = maxf(longest, stream.get_length())
	_durations[path] = longest
	return longest

static func _english() -> Dictionary:
	if not _catalog_loaded:
		_catalog_loaded = true
		if ResourceLoader.exists(CAPTIONS_PATH):
			var data := load(CAPTIONS_PATH) as JSON
			if data and data.data is Dictionary:
				_catalog = data.data
	return _catalog

static func subtitle(text: String, id: String = "") -> String:
	match subtitle_language():
		"off":
			return ""
		"en":
			var catalog := _english()
			var ids: Dictionary = catalog.get("ids", {})
			if not id.is_empty() and ids.has(id.to_upper()):
				return ids[id.to_upper()]
			return catalog.get("texts", {}).get(text.strip_edges(), text)
	return text

static func speaker(name: String) -> String:
	match subtitle_language():
		"off": return ""
		"en": return _english().get("speakers", {}).get(name.strip_edges(), name)
	return name

static var _envelopes: Dictionary
static var _envelopes_loaded := false

static func voice_envelope(id: String, original: Array) -> Array:
	if voice_language() != "en":
		return original
	if not _envelopes_loaded:
		_envelopes_loaded = true
		var path := ENGLISH_ROOT + "voice_envelopes.json"
		if ResourceLoader.exists(path):
			var data := load(path) as JSON
			if data and data.data is Dictionary:
				_envelopes = data.data
	return _envelopes.get(id.to_upper(), original)
