extends AudioStreamPlayer
## The PC audio package stores an independent 30 Hz mouth envelope per voice.
const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const SOURCE := preload("res://campaign/ch00/cinema_voice.json")
const CAPTIONS := preload("res://campaign/ch00/captions.json")
var caption := ""
var sample := ""
var face := preload("res://original_voice_pose.gd").new()
var _clock := -1.0
var _offset := 0.0

func _ready() -> void:
	add_to_group("spoken_language_observers")

func refresh_spoken_language() -> void:
	if sample.is_empty() or not stream:return
	var path:=LanguageSettings.voice_path("res://campaign/ch00/audio/"+sample.to_lower()+".ogg")
	if path!=stream.resource_path:
		_start_recording(path,_offset)

func clear_pose() -> void:
	face.clear()

func reset() -> void:
	clear_pose()
	stop()
	sample = ""
	caption = ""
	_clock = -1.0

func sample_at(scene_id: String, seconds: float, bilbo: Skeleton3D, units: Dictionary) -> void:
	var frame := floori(seconds * 30.0 + 0.00001)
	var cue: Dictionary = {}
	for item in SOURCE.data.cues.get(scene_id,[]):
		if int(item.frame) > frame: break
		cue = item
	if cue.is_empty():
		if not sample.is_empty(): reset()
		return
	var id: String = cue.sample
	var offset := maxf(0.0, seconds - int(cue.frame) / 30.0)
	if sample != id or _clock < 0.0 or seconds < _clock - .02 or seconds - _clock > .14:
		sample = id
		_start_recording(LanguageSettings.voice_path("res://campaign/ch00/audio/"+id.to_lower()+".ogg"),offset)
	_offset = offset
	caption = str(CAPTIONS.data.get(id,"")) if offset < stream.get_length() else ""
	_clock = seconds
	if playing and offset >= stream.get_length(): stop()
	var rig: Skeleton3D = bilbo if cue.rig == "bilbo" else units.get(cue.actor,{}).get("rig")
	face.apply(rig,SOURCE.data.poses[cue.rig],LanguageSettings.voice_envelope(id,SOURCE.data.voices[id]),frame - int(cue.frame))

func _start_recording(path: String, offset: float) -> void:
	stop()
	stream = load(path)
	caption = str(CAPTIONS.data.get(sample,"")) if offset < stream.get_length() else ""
	if offset < stream.get_length():
		play(offset)
