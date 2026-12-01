extends Node3D
## Runtime events whose original CH02_GLOBALS links start enabled.
const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const SOURCE := preload("res://campaign/ch02_data/events.json")
const STORY := preload("res://campaign/ch02_data/story.json")
const SCALE := 0.017
const LIGHTNING_FILM := "Lightning Cinema - NEW"
const LIGHT_TIME := 0.25
var seen := {}
var _clock := 0.0
var _visual_clock := 0.0
var _timers := {}
var _stopped := false
var _previous := {}
var _lights := {}
var _notice := {}
var _shown := ""
var _rendered := {}
var _sounds := {}
var _panel := PanelContainer.new()
var _label := Label.new()
var _voice := AudioStreamPlayer.new()
var _light_material := StandardMaterial3D.new()
var _flash := DirectionalLight3D.new()

func _ready() -> void:
	add_to_group("spoken_language_observers")
	for key: String in SOURCE.data.timers:
		_timers[key]=float(SOURCE.data.timers[key])
	var overlay:=CanvasLayer.new()
	overlay.layer=13
	add_child(overlay)
	overlay.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.anchor_left=0.19
	_panel.anchor_right=0.81
	_panel.offset_top=-172
	_panel.offset_bottom=-82
	_panel.offset_left=0
	_panel.offset_right=0
	_panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	_panel.add_child(_label)
	_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	_label.add_theme_font_override("font",preload("res://campaign/interface/hobbit.fnt"))
	_label.add_theme_font_size_override("font_size",18)
	_label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_panel.hide()
	add_child(_voice)
	_light_material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_light_material.albedo_color=Color(0.76,0.86,1)
	_light_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	_flash.rotation_degrees=Vector3(-68,-34,0)
	_flash.light_color=Color(0.74,0.82,1)
	_flash.light_energy=0.0
	_flash.shadow_enabled=false
	add_child(_flash)

func _point(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2])*SCALE

func _entered(key: String, a: Vector3, b: Vector3) -> bool:
	var row: Dictionary=SOURCE.data.regions[key]
	var half:=_point(row.half)+Vector3(0.34,0.70,0.34)
	var delta:=Basis.from_euler(_point(row.r)/SCALE*PI/180.0).inverse()
	var end:=delta*(b+Vector3.UP*.7-_point(row.p))
	if absf(end.x)<=half.x and absf(end.y)<=half.y and absf(end.z)<=half.z:return true
	# FallingRocks is a 1.07-source-unit plane. Test the capsule's swept segment.
	if a.distance_squared_to(b)>25.0 or a==b:return false
	var start:=delta*(a+Vector3.UP*.7-_point(row.p))
	return AABB(-half,2.0*half).intersects_segment(start,end)!=null

func advance(delta: float, members: Dictionary, cinema: String, film_time: float) -> Dictionary:
	_clock+=maxf(delta,0.0)
	_visual_clock=_clock
	if cinema==LIGHTNING_FILM:
		_stopped=true
		if not seen.has("cinema_bolt") and film_time>=float(SOURCE.data.cinema_delay):
			seen.cinema_bolt=true
			_strike(SOURCE.data.cinema_light)
	elif not _stopped:
		for key: String in _timers:
			if _clock>=float(_timers[key]):
				_strike(key)
				var period:=float(SOURCE.data.timers[key])
				_timers[key]+=period*maxi(1,floori((_clock-float(_timers[key]))/period)+1)
	var result: Dictionary={}
	var next_positions: Dictionary={}
	for peer in members:
		var p:Node3D=members[peer]
		if not is_instance_valid(p):continue
		var end:=to_local(p.global_position)
		next_positions[peer]=end
		if not cinema.is_empty():continue
		var start:Vector3=_previous.get(peer,end)
		for key: String in SOURCE.data.regions:
			if seen.has(key) or not _entered(key,start,end):continue
			if key=="falling_rocks" and get_parent().has_method("_available") and not get_parent().call("_available","camp"):continue
			_fire(key)
			if key=="falling_rocks":result={"camp":true,"peer":peer}
	_previous=next_positions
	return result

func inventory(taken: Dictionary) -> void:
	if taken.has(SOURCE.data.key_item) and not seen.has("skeleton_key"):
		seen.skeleton_key=true
		_show_notice("INFO_SKELETON_KEY")
	if taken.has("plant") and not seen.has("burberry"):
		seen.burberry=true
		_show_notice("INFO_BURBERRY_ACQUIRED")

func wolf_released(id: String) -> bool:
	return not SOURCE.data.wolves.has(id) or seen.has(SOURCE.data.wolves[id])

func hit_enemy(id: String) -> void:
	if SOURCE.data.wolves.get(id,"")=="first_wolf" and not seen.has("first_wolf"):
		_fire("first_wolf")

func _fire(key: String) -> void:
	seen[key]=true
	var row: Dictionary=SOURCE.data.regions[key]
	if row.has("light"):_strike(row.light)
	if row.has("voice"):_show_notice(row.voice)
	if row.has("overlay"):_show_notice(row.overlay)

func _sound(id: String) -> AudioStream:
	var path:=LanguageSettings.voice_path("res://campaign/ch02_data/voice/"+id+".ogg")
	if not _sounds.has(path):
		if ResourceLoader.exists(path):_sounds[path]=load(path)
		elif FileAccess.file_exists(path):_sounds[path]=AudioStreamOggVorbis.load_from_file(path)
		else:_sounds[path]=null
	return _sounds[path]

func _show_notice(id: String) -> void:
	var seconds:=5.0
	if SOURCE.data.overlays.has(id):
		seconds=SOURCE.data.overlays[id].seconds
	elif STORY.data.subtitles.has(id):
		var length := LanguageSettings.shared_voice_duration("res://campaign/ch02_data/voice/"+id+".ogg")
		if length>0.:seconds=length
	else:return
	_notice={"id":id,"from":_clock,"until":_clock+seconds}
	_present_notice()

func _present_notice() -> void:
	if not is_inside_tree():return
	if _notice.is_empty() or _visual_clock>=float(_notice.until):
		if not _shown.is_empty():_voice.stop()
		_panel.hide()
		_shown=""
		return
	var id:String=_notice.id
	if _shown==id:return
	_shown=id
	_voice.stop()
	_paint_notice(id)
	if not SOURCE.data.overlays.has(id):
		_play_notice(id)

func _play_notice(id: String) -> void:
	_voice.stream=_sound(id)
	var offset := maxf(0.0,_visual_clock-float(_notice.from))
	if _voice.stream and offset<_voice.stream.get_length():_voice.play(offset)

func refresh_spoken_language() -> void:
	if _shown.is_empty() or SOURCE.data.overlays.has(_shown):return
	_paint_notice(_shown)
	if _voice.stream!=_sound(_shown):_play_notice(_shown)

func _paint_notice(id: String) -> void:
	if SOURCE.data.overlays.has(id):
		var text: String=SOURCE.data.overlays[id].message
		# The console glyphs in the localized string map to the actual PC input actions.
		if id=="INFO_POLE_JUMP":
			text="Прыжок с посохом. Наберите скорость, зажмите Ctrl или Shift и нажмите пробел."
		_label.text=text
	else:
		var line: Array=STORY.data.subtitles[id]
		var body:=LanguageSettings.subtitle(str(line[0]),id)
		_label.text=(LanguageSettings.speaker(str(line[1]))+": " if line[1] and not body.is_empty() else "")+body
	_panel.visible = not _label.text.is_empty()

func _strike(id: String) -> void:
	_lights[id]=_clock
	_present_lights()

func _present_lights() -> void:
	if not is_inside_tree():return
	var power:=0.0
	for id: String in _lights:
		var age:=_visual_clock-float(_lights[id])
		if age<0 or age>=LIGHT_TIME:continue
		power=maxf(power,1.0-age/LIGHT_TIME)
		var item:Dictionary=_rendered.get(id,{})
		if not item.is_empty() and is_equal_approx(item.at,_lights[id]):continue
		if not item.is_empty():item.node.queue_free()
		var bolt:=_arc(id)
		add_child(bolt)
		_rendered[id]={"at":_lights[id],"node":bolt}
	for id: String in _rendered.keys():
		if not _lights.has(id) or _visual_clock<float(_rendered[id].at) or _visual_clock-float(_rendered[id].at)>=LIGHT_TIME:
			_rendered[id].node.queue_free()
			_rendered.erase(id)
	_flash.light_energy=power*1.8
	_flash.visible=power>0

func _arc(id: String) -> MeshInstance3D:
	var row: Array=SOURCE.data.lights[id]
	var from:=_point(row[0])
	var to:=_point(row[1])
	var length:=from.distance_to(to)
	var count:=clampi(ceili(length/2.2),5,42)
	var rng:=RandomNumberGenerator.new()
	rng.seed=hash(id)+int(float(_lights[id])*30.0)
	var mesh:=ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_light_material)
	var last:=from
	for j in range(1,count+1):
		var next:=from.lerp(to,float(j)/count)
		if j<count:next+=Vector3(rng.randf_range(-.7,.7),rng.randf_range(-.4,.4),rng.randf_range(-.7,.7))
		for axis:Vector3 in [Vector3.RIGHT,Vector3.FORWARD]:
			var edge:=axis*clampf(length*.0025,.055,.21)
			for v:Vector3 in [last-edge,last+edge,next+edge,last-edge,next+edge,next-edge]:
				mesh.surface_add_vertex(v)
		last=next
	mesh.surface_end()
	var node:=MeshInstance3D.new()
	node.mesh=mesh
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _process(delta: float) -> void:
	_visual_clock+=maxf(delta,0.0)
	_present_notice()
	_present_lights()

func snapshot() -> Dictionary:
	return {"seen":seen.duplicate(),"clock":snappedf(_clock,.05),"timers":_timers.duplicate(),"stopped":_stopped,
		"lights":_lights.duplicate(),"notice":_notice.duplicate()}

func restore(data: Dictionary) -> void:
	if not data.has("seen"):return
	seen=data.seen.duplicate()
	_clock=float(data.clock)
	_visual_clock=_clock
	_timers=data.timers.duplicate()
	_stopped=data.stopped
	_lights=data.lights.duplicate()
	_notice=data.notice.duplicate()
	_previous.clear()
	_present_notice()
	_present_lights()


func _exit_tree() -> void:
	_voice.stop()
	_voice.stream=null
	_sounds.clear()
