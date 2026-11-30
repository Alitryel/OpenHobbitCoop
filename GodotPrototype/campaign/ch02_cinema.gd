extends "res://ch01_side_cinema.gd"

const CHAPTER := preload("res://campaign/ch02_data/cinemas.json")
var _leg:Node3D
var _leg_start:Transform3D

func _catalog() -> Dictionary:
	return CHAPTER.data

func _hero_scene(_visual:Node3D)->PackedScene:
	return preload("res://campaign/ch02_data/actors/bilbo.glb")

func _start_scene(title:String,offset:=0.0) -> void:
	if title=="Cine04_TrollConversation":
		_leg=_world.get_object(CHAPTER.data.mutton.id)
		if _leg:_leg_start=_leg.transform
	super(title,offset)

func _sample() -> void:
	super()
	if not is_instance_valid(_leg):return
	var motion:Dictionary=CHAPTER.data.mutton
	var time:=elapsed*30.
	var last:int=motion.rotations.size()-1
	_leg.visible=time<=last
	if not _leg.visible:return
	var i:=mini(floori(time),last)
	var other:=mini(i+1,last)
	var t:=time-i
	var q:Quaternion=_world._quat(motion.rotations[i]).slerp(_world._quat(motion.rotations[other]),t)
	var turn:=Basis(q)
	var pivot:Vector3=_vector(motion.mesh_bind)*_world.SOURCE_SCALE
	var pos:=_vector(motion.translations[i]).lerp(_vector(motion.translations[other]),t)
	_leg.transform=_leg_start*Transform3D(turn,pos*(100.*_world.SOURCE_SCALE)-turn*pivot)

func _release_cast() -> void:
	if is_instance_valid(_leg):
		_leg.hide()
		_leg.transform=_leg_start
		_leg=null
	super()

func seek_presentation(seconds:float) -> void:
	elapsed=seconds
	while _voice_at+1<_scene.voices.size() and float(_scene.voices[_voice_at+1][0])<=elapsed:
		_voice_at+=1
	_sample()
	var voice:AudioStreamPlayer=_world.voice
	if voice.playing and _voice_at>0:
		var offset:=maxf(0,seconds-float(_scene.voices[_voice_at-1][0]))
		if offset<voice.stream.get_length():voice.seek(offset)
		else:_world._clear_voice()
	for entry in _cast.values():
		var motion:RefCounted=entry.motion
		if motion.animation_player.is_playing():
			var last:=0.0
			for event in _scene.events:
				if event.at>elapsed:break
				if event.kind=="clip" and _cast.get(event.who,{})==entry:last=event.at
			motion.animation_player.seek(minf(elapsed-last,motion.animation_player.current_animation_length),true)
