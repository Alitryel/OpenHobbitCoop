extends Node
## Listener-local playback. All source distances are expressed in PC units.
const SOURCE := preload("res://campaign/ch02_data/sound.json")
const BASE := "res://campaign/ch02_data/sound/"
var music:=AudioStreamPlayer.new()
var bed:=AudioStreamPlayer.new()
var sfx:=AudioStreamPlayer.new()
var emitters: Array=[]
var previous:=Vector3.INF
var elapsed:=0.0
var cache:={}
var last_film:=""
var music_key:=""
var bed_key:=""
var world:Node3D

func _chapter_sound() -> Dictionary: return SOURCE.data
func _sound_root() -> String: return BASE
func _opening_audio() -> void:
	_background("CH02_RAIN_LOOP")
	_score("MUSIC_DWARFSONG")

func _ready() -> void:
	world=get_parent()
	add_child(music)
	add_child(bed)
	add_child(sfx)
	music.volume_db=-13
	bed.volume_db=-18
	sfx.volume_db=-10
	for r in _chapter_sound().emitters:
		var source:=AudioStreamPlayer3D.new()
		add_child(source)
		source.global_position=world.source_to_world(world._v3(r.pos))
		source.max_distance=maxf(1,r.far*.017)
		source.unit_size=clampf(r.near*.017,.1,source.max_distance)
		source.volume_db=-11
		emitters.append({"data":r,"player":source,"next":0.0})
	_opening_audio()

func _stream(key:String,looped:bool) -> AudioStream:
	var choices:Array=_chapter_sound().clips.get(key,[])
	if choices.is_empty():return null
	var file:String=choices.pick_random()
	var tag:=file+str(looped)
	if not cache.has(tag):
		var path:=_sound_root()+file
		var stream:AudioStreamOggVorbis
		if ResourceLoader.exists(path):stream=load(path).duplicate()
		else:stream=AudioStreamOggVorbis.load_from_file(path)
		if not stream:return null
		stream.loop=looped
		cache[tag]=stream
	return cache[tag]

func _score(key:String) -> void:
	if music_key==key:return
	if key=="MUSIC_SILENCE":
		music.stop()
		music_key=key
		return
	var stream:=_stream(key,key in ["MUSIC_TROLLSNEAKTHEME","MUSIC_TROLLCHASETHEME"])
	if stream:
		music.stream=stream
		music.play()
		music_key=key

func _background(key:String) -> void:
	if key==bed_key:return
	bed.stream=_stream(key,true)
	if bed.stream:
		bed.play()
		bed_key=key

func effect(key:String) -> void:
	var stream:=_stream(key,false)
	if stream:
		sfx.stream=stream
		sfx.play()

func scene_start(key:String) -> void:
	match key:
		"Small_Sluice_Water","Large_Sluice_Water":
			effect("LEVERDAM")
			_score("MUSIC_CH02_PUZZLESUCCESS")
		"Lightning Cinema - NEW":
			effect("LIGHTNINGSTRIKEROCK")
			_score("MUSIC_ROCKSLIDE")
		"Cine04_TrollConversation","Troll intro Cin":
			_background("CH02_OUTDOORNIGHT_LOOP")
			_score("MUSIC_TROLLSNEAKTHEME")
		"Bilbo Grabs Wallet NEW":_score("MUSIC_TROLLSNEAKSUCCESS")
		"Bert Caught Cin","Tom Caught Cin","Bill Caught Cin":_score("MUSIC_TROLLCHASEBILBOCAUGHT")
		"Kili Quest Complete":_score("MUSIC_CH02_QUESTSUCCESS")

func update_listener(delta:float,at:Vector3) -> void:
	elapsed+=delta
	var here:Vector3=world.to_local(at)/.017
	for row in emitters:
		var data:Dictionary=row.data
		var player:AudioStreamPlayer3D=row.player
		if here.distance_squared_to(world._v3(data.pos))>data.radius*data.radius:
			if player.playing:player.stop()
			continue
		if player.playing or elapsed<row.next:continue
		player.stream=_stream(data.clips.pick_random(),data.loop)
		if player.stream:
			player.play()
			row.next=elapsed+player.stream.get_length()+randf_range(data.min_delay,data.max_delay)
	if previous.is_finite() and previous.distance_squared_to(here)<250*250 and not world.cinematic_active():
		for r in _chapter_sound().cues:
			# AI trigger cards are invoked by scripts, not by player crossings.
			if str(r.name).begins_with("Set_") or str(r.name).begins_with("AITrig_"):continue
			var origin:Vector3=world._v3(r.pos)
			var a:Vector3=(previous-origin).rotated(Vector3.UP,-deg_to_rad(r.yaw))
			var b:Vector3=(here-origin).rotated(Vector3.UP,-deg_to_rad(r.yaw))
			if (a.z<0)==(b.z<0):continue
			var plane:=a.lerp(b,-a.z/(b.z-a.z))
			if absf(plane.x)>r.half[0] or absf(plane.y)>r.half[1]:continue
			var side:Dictionary=r.forward if b.z>=0 else r.back
			if side.mode==0:_score(side.track)
	previous=here

func _exit_tree() -> void:
	for player in get_children():
		if player is AudioStreamPlayer or player is AudioStreamPlayer3D:
			player.stop()
			player.stream=null
	cache.clear()
