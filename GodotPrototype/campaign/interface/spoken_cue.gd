extends Node

const LanguageSettings := preload("res://campaign/interface/language_settings.gd")

var audio: AudioStreamPlayer
var caption: Label
var speaker_label: Label
var cue_id := ""
var source_text := ""
var source_name := ""
var _path := ""
var _elapsed := 0.0

func bind(parent: Node, player: AudioStreamPlayer, body: Label, who: Label) -> void:
	audio = player
	caption = body
	speaker_label = who
	parent.add_child(self)
	add_to_group("spoken_language_observers")
	clear()

func play(id: String, words: Array, path: String, offset: float) -> void:
	cue_id = id
	source_text = str(words[0]) if not words.is_empty() else ""
	source_name = str(words[1]) if words.size()>1 else ""
	_path = path
	_elapsed = maxf(0.0,offset)
	_draw_caption()
	_load_voice()
	set_process(true)

func clear() -> void:
	cue_id = ""
	source_text = ""
	source_name = ""
	_path = ""
	audio.stop()
	audio.stream = null
	_draw_caption()
	set_process(false)

func _process(delta: float) -> void:
	_elapsed += delta

func _load_voice() -> void:
	var path := LanguageSettings.voice_path(_path)
	audio.stop()
	if ResourceLoader.exists(path):
		audio.stream = load(path)
	elif FileAccess.file_exists(path):
		audio.stream = AudioStreamOggVorbis.load_from_file(path)
	else:
		audio.stream = null
	if audio.stream and _elapsed < audio.stream.get_length():
		audio.play(_elapsed)

func _draw_caption() -> void:
	caption.text = LanguageSettings.subtitle(source_text,cue_id)
	speaker_label.text = LanguageSettings.speaker(source_name)
	caption.visible = LanguageSettings.subtitles_enabled()
	speaker_label.visible = caption.visible and not caption.text.is_empty()

func refresh_spoken_language() -> void:
	_draw_caption()
	if _path.is_empty() or not audio.stream:return
	var preferred := LanguageSettings.voice_path(_path)
	if preferred != audio.stream.resource_path:_load_voice()

# Cutscene clocks are shared between players. Preserve the local offset when
# changing tracks, even if the two editions have different recording lengths.
static func switch_track(player: AudioStreamPlayer, active_offset := -1.0) -> void:
	if not player.stream:
		return
	var current := player.stream.resource_path
	if not current.begins_with("res://"):
		return
	var original := current.replace(LanguageSettings.ENGLISH_ROOT,"res://")
	var preferred := LanguageSettings.voice_path(original)
	if current == preferred or not ResourceLoader.exists(preferred):
		return
	var was_playing := player.playing or player.stream_paused or active_offset >= 0.0
	var paused := player.stream_paused
	var offset := active_offset if active_offset >= 0.0 else player.get_playback_position()
	player.stream = load(preferred)
	if was_playing and offset < player.stream.get_length():
		player.play(offset)
		player.stream_paused = paused
