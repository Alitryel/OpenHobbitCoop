extends "res://campaign/ch00_powder_fx.gd"
## FX02 named by CREATURELIST. Runs beside the actor so the particles can
## finish after its death animation, including on a peer joining mid-effect.
const DEFINITIONS := {
	"DeathGoblin":preload("res://campaign/creature_death/deathgoblin/effect.json"),
	"DeathWolf":preload("res://campaign/creature_death/deathwolf/effect.json"),
	"DeathLeaper":preload("res://campaign/creature_death/deathleaper/effect.json"),
	"DeathPods":preload("res://campaign/creature_death/deathpods/effect.json"),
	"DeathEffect":preload("res://campaign/creature_death/deatheffect/effect.json")}
const AUDIO := {
	"DeathGoblin":preload("res://campaign/creature_death/deathgoblin/voice.ogg"),
	"DeathWolf":preload("res://campaign/creature_death/deathwolf/voice.ogg"),
	"DeathLeaper":preload("res://campaign/creature_death/deathleaper/voice.ogg"),
	"DeathPods":preload("res://campaign/ch02_data/sound/poddeath.ogg")}
var victim: Node3D
var age := 0.0
var body_end := 0.0
var end := 0.0

static func duration(cue:String) -> float:
	return DEFINITIONS[cue].data.duration

static func clear(mark:Node3D) -> void:
	if not mark.has_meta("defeat"):return
	var burst=mark.get_parent().get_node_or_null("Defeat_" + str(mark.get_instance_id()))
	if burst:
		mark.get_parent().remove_child(burst)
		burst.queue_free()
	mark.remove_meta("defeat")

static func show_at(mark:Node3D, guid:String, cue:String, elapsed:float, clip_length:float) -> void:
	var id:="Defeat_" + str(mark.get_instance_id())
	var prior=mark.get_parent().get_node_or_null(id)
	if prior and prior.is_queued_for_deletion():
		mark.get_parent().remove_child(prior)
		prior=null
	mark.set_meta("defeat",true)
	mark.visible=elapsed<clip_length
	if elapsed>=maxf(clip_length,duration(cue)):
		if prior:
			mark.get_parent().remove_child(prior)
			prior.queue_free()
		return
	if prior:
		if absf(prior.age-elapsed)>.24:prior.age=elapsed
		return
	var burst=load("res://campaign/creature_death_fx.gd").new()
	burst.name=id
	mark.get_parent().add_child(burst)
	burst.transform=mark.transform
	burst.victim=mark
	burst.body_end=clip_length
	burst.age=elapsed
	burst.configure(guid.hash(),DEFINITIONS[cue])
	burst.end=maxf(duration(cue),clip_length)
	if AUDIO.has(cue):
		var stream:AudioStream=AUDIO[cue]
		if elapsed < stream.get_length():
			var voice:=AudioStreamPlayer3D.new()
			voice.stream=stream
			voice.unit_size=5.0
			voice.max_distance=38.0
			burst.add_child(voice)
			voice.play(elapsed)
			burst.end=maxf(burst.end,stream.get_length())
	burst._process(0.0)

func _process(delta:float) -> void:
	age+=delta
	if is_instance_valid(victim) and age>=body_end:victim.hide()
	var camera:=get_viewport().get_camera_3d()
	if camera:seek(age,camera)
	if age>=end:queue_free()
