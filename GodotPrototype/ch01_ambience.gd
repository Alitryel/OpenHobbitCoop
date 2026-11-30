extends Node
## Music and ambience follow the listener on this peer. Source trigger positions
## remain in PC level units and are transformed by the same world as the meshes.

const CATALOG := preload("res://ch01_audio/catalog.json")
const FOLDER := "res://ch01_audio/"
const SCORE_DB := -12.0
const BED_DB := -16.0
var _world: Node3D
var _inside := true
var _started := false
var _intro_done := false
var _ended := false
var _music_key := ""
var _playlist_index := 0
var _rest_until := 0.0
var _after_music := ""
var _music: Array[AudioStreamPlayer]=[]
var _beds: Array[AudioStreamPlayer]=[]
var _music_index := 0
var _bed_index := 0
var _sting := AudioStreamPlayer.new()
var _effect := AudioStreamPlayer.new()
var _emitters: Array=[]
var _last_source := Vector3.INF
var _time := 0.0
var _assets := {}

func setup(world: Node3D) -> void:
	if _world: return
	_world=world
	for i in 2:
		var bgm:=AudioStreamPlayer.new()
		var bed:=AudioStreamPlayer.new()
		add_child(bgm)
		add_child(bed)
		_music.append(bgm)
		_beds.append(bed)
	add_child(_sting)
	add_child(_effect)
	_sting.volume_db=-10.0
	_effect.volume_db=-8.0
	for data in CATALOG.data.emitters:
		var emitter:=AudioStreamPlayer3D.new()
		add_child(emitter)
		emitter.global_position=_world.source_to_world(_v3(data.pos))
		emitter.max_distance=maxf(1,float(data.far)*_world.SOURCE_SCALE)
		emitter.unit_size=clampf(float(data.near)*_world.SOURCE_SCALE,0.1,emitter.max_distance)
		emitter.volume_db=-8
		_emitters.append({"player":emitter,"data":data,"next":0.0,"inside":false})

func _v3(arr: Array) -> Vector3:
	return Vector3(arr[0],arr[1],arr[2])

func _asset(file: String, looped: bool) -> AudioStream:
	var key:=file+str(looped)
	if not _assets.has(key):
		var path:=FOLDER+file
		var clip:AudioStreamOggVorbis
		if ResourceLoader.exists(path):
			var imported:=load(path) as AudioStreamOggVorbis
			if imported: clip=imported.duplicate()
		else:
			clip=AudioStreamOggVorbis.load_from_file(path)
		if not clip: return null
		clip.loop=looped
		_assets[key]=clip
	return _assets[key]

func _files(key: String) -> Array:
	return CATALOG.data.clips.get(key,[])

func _play(player: Node, entry: Dictionary, looped := false) -> void:
	if not entry.has("file"): return
	player.stream=_asset(entry.file,looped)
	if player.stream: player.play()

func _fade(player: AudioStreamPlayer, volume: float, seconds: float) -> void:
	var last: Tween=player.get_meta("volume_tween",null) if player.has_meta("volume_tween") else null
	if last: last.kill()
	if seconds<=0.02:
		player.volume_db=volume
		if volume<=-59: player.stop()
		return
	var tween:=create_tween()
	player.set_meta("volume_tween",tween)
	tween.tween_property(player,"volume_db",volume,seconds)
	if volume<=-59: tween.tween_callback(player.stop)

func set_zone(outdoors: bool) -> void:
	if not _world or (_started and outdoors!=_inside): return
	_started=true
	_inside=not outdoors
	_ended=false
	_last_source=Vector3.INF
	var key: String="CH01_EXTERIOR_LOOP" if outdoors else "CH01_INTERIOR_LOOP"
	var transition: Dictionary=CATALOG.data.backgrounds[key]
	_fade(_beds[_bed_index],-60,transition.fade_out)
	_bed_index=1-_bed_index
	var bed:=_beds[_bed_index]
	bed.volume_db=-60.0
	_play(bed,_files(key)[0],true)
	_fade(bed,BED_DB,transition.fade_in)
	if outdoors: _start_music("MUSIC_CH01_EXITBAGEND",0.25,"MUSIC_CH01_AMB_BAGENDNEW")
	elif _intro_done: _start_music("MUSIC_CH01_BAGENDGUITAR",1.5)
	else: _start_music("MUSIC_CH01_BAGEND",0.25,"MUSIC_CH01_BAGENDGUITAR")
	if _inside:
		for row in _emitters:
			row.player.stop()
			row.inside=false

func finish_opening() -> void:
	_intro_done=true
	if _started and _inside: _start_music("MUSIC_CH01_BAGENDGUITAR",2.0)

func _start_music(key: String, fade: float, after: String="") -> void:
	if _music_key==key or _files(key).is_empty(): return
	_fade(_music[_music_index],-60,fade)
	_music_index=1-_music_index
	_music_key=key
	_playlist_index=0
	_after_music=after
	var player:=_music[_music_index]
	player.stop()
	player.volume_db=-60
	_play_fragment()
	_fade(player,SCORE_DB,fade)

func _play_fragment() -> void:
	var entries:=_files(_music_key)
	var entry: Dictionary=entries[_playlist_index%entries.size()]
	_playlist_index+=1
	_rest_until=_time+float(entry.get("rest",0))
	_play(_music[_music_index],entry)

func _process(delta: float) -> void:
	_time+=delta
	if not _started or _ended or _music_key.is_empty() or _music[_music_index].playing or _time<_rest_until:
		return
	if not _after_music.is_empty() and _playlist_index>=_files(_music_key).size():
		_start_music(_after_music,0.4)
	else:
		_play_fragment()

func _single(player: AudioStreamPlayer, key: String) -> void:
	var samples:=_files(key)
	if not samples.is_empty(): _play(player,samples.pick_random())

func play_board(at: Vector3, variation: int) -> void:
	if not _started or _inside: return
	var clips := _files("BOARDCREAK")
	if clips.is_empty(): return
	var speaker := AudioStreamPlayer3D.new()
	add_child(speaker)
	speaker.global_position = at
	speaker.max_distance = 16.0
	speaker.unit_size = 2.0
	speaker.finished.connect(speaker.queue_free)
	_play(speaker, clips[posmod(variation, clips.size())])
	if not speaker.playing: speaker.queue_free()

func on_action(result: Dictionary) -> void:
	if not _started: return
	if result.has("sound"): _single(_effect,str(result.sound))
	match str(result.get("cinema","")):
		"Cin_Chicken_Coop": _single(_effect,"CHICKENSCINEMA")
		"Sandyman3HamNail": _single(_effect,"BUILDBRIDGE")
		"Gammer4GetsNeedle":
			_single(_sting,"MUSIC_CH01_AVAILABLE2ENDSTING")
			return
	if not result.get("completed",[]).is_empty(): _single(_sting,"MUSIC_CH01_GENQUESTCOMP")
	elif result.get("item","") in ["SUGAR","SPICE","SEWING NEEDLE","TEA_CAKES","WATER OF VIGOR"]:
		_single(_sting,"MUSIC_CH01_GENQUESTITEMFND")

func suspend() -> void:
	if not _world: return
	_started=false
	_music_key=""
	for player in get_children():
		if player is AudioStreamPlayer or player is AudioStreamPlayer3D: player.stop()
	set_process(false)

func finale() -> void:
	if _ended or not _started: return
	_ended=true
	_single(_sting,"MUSIC_CH01_GENQUESTCOMP")
	_fade(_music[_music_index],-60,1.5)

func update_listener(world_position: Vector3) -> void:
	if _inside or not _started: return
	var pos:Vector3=_world.to_local(world_position)/_world.SOURCE_SCALE
	if not _ended and _last_source.is_finite() and pos.distance_squared_to(_last_source)<250*250:
		_crossings(_last_source,pos)
	_last_source=pos
	for row in _emitters:
		var emitter:AudioStreamPlayer3D=row.player
		var data:Dictionary=row.data
		if pos.distance_squared_to(_v3(data.pos))>float(data.radius)*float(data.radius):
			if row.inside: emitter.stop()
			row.inside=false
			continue
		if not row.inside:
			row.next=_time+randf_range(0,float(data.min_delay))
			row.inside=true
		if emitter.playing or _time<row.next: continue
		var choices:=_files(data.clips.pick_random())
		if choices.is_empty(): continue
		_play(emitter,choices.pick_random(),data.loop)
		if emitter.stream: row.next=_time+emitter.stream.get_length()+randf_range(data.min_delay,data.max_delay)

func _exit_tree() -> void:
	for player in get_children():
		if player is AudioStreamPlayer or player is AudioStreamPlayer3D:
			if player.has_meta("volume_tween"):
				var tween: Tween = player.get_meta("volume_tween")
				tween.kill()
				player.remove_meta("volume_tween")
			player.stop()
			player.stream = null
	_assets.clear()

func _crossings(before: Vector3, after: Vector3) -> void:
	for trigger in CATALOG.data.cues:
		var center:=_v3(trigger.pos)
		var yaw:float=-deg_to_rad(trigger.yaw)
		var a:=(before-center).rotated(Vector3.UP,yaw)
		var b:=(after-center).rotated(Vector3.UP,yaw)
		if (a.z<0)==(b.z<0): continue
		var point:=a.lerp(b,-a.z/(b.z-a.z))
		if absf(point.x)>float(trigger.half[0]) or absf(point.y)>float(trigger.half[1]): continue
		var side:Dictionary=trigger.forward if b.z>=0 else trigger.back
		var key:=str(side.track)
		if key=="MUSIC_CH01_EXITBAGENDLOOPFADE": key="MUSIC_CH01_EXITBAGENDLOOP"
		if int(side.mode)==0 and not _files(key).is_empty():
			_start_music(key,maxf(0.15,float(side.fade)))
		elif int(side.mode) in [1,4]:
			if "Mill" in trigger.name: key="MUSIC_CH01_AMB_MILL"
			elif "Bridge" in trigger.name: key="MUSIC_CH01_AMB_BRIDGE"
			else: key="MUSIC_CH01_AMB_BAGENDNEW"
			_start_music(key,maxf(0.15,float(side.fade)))
