extends AudioStreamPlayer
## The PC audio package stores an independent 30 Hz mouth envelope per voice.
const SOURCE := preload("res://campaign/ch00/cinema_voice.json")
const CAPTIONS := preload("res://campaign/ch00/captions.json")
var caption := ""
var sample := ""
var face := preload("res://original_voice_pose.gd").new()
var _clock := -1.0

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
		stop()
		stream = load("res://campaign/ch00/audio/"+id.to_lower()+".ogg")
		if offset < stream.get_length(): play(offset)
	caption = str(CAPTIONS.data.get(id,"")) if offset < stream.get_length() else ""
	_clock = seconds
	if playing and offset >= stream.get_length(): stop()
	var rig: Skeleton3D = bilbo if cue.rig == "bilbo" else units.get(cue.actor,{}).get("rig")
	face.apply(rig,SOURCE.data.poses[cue.rig],SOURCE.data.voices[id],frame - int(cue.frame))
