extends Node3D
## Local presentation. Replicated scene objects and player physics keep their
## authoritative transforms while the cinematic cast uses its source marks.

signal cue(voice_id: String)
signal resume_cue(voice_id:String,offset:float)
signal finished

const DATA := preload("res://ch01_quests_data/side_cinemas.json")
const Motion := preload("res://ch01_actor_motion.gd")
const BILBO := "ABCABCAB_CABCABC0"
const SOURCE_FORWARD := Quaternion(Vector3.UP,PI)
var camera := Camera3D.new()
var previous_camera: Camera3D
var _world: Node3D
var _actors: Node3D
var _player: Node3D
var _scene: Dictionary = {}
var _cast := {}
var _next: Array = []
var hold_final_frame := false
var speaker_role := ""
var elapsed := 0.0
var _event_at := 0
var _voice_at := 0
var _shot_at := 0

func _ready() -> void:
	camera.near=0.055
	camera.far=750
	camera.keep_aspect=Camera3D.KEEP_WIDTH
	add_child(camera)
	camera.current=false
	set_process(false)

func is_playing() -> bool:
	return not _scene.is_empty()

func staged_actor(guid:String,listener:Node3D)->Node3D:
	if is_playing() and _player==listener and _cast.has(guid):
		return _cast[guid].mark
	return null

func _catalog() -> Dictionary:
	return DATA.data

func waiting_mark(title:String, guid:String, scene_world:Node3D, fallback:Vector3) -> Vector3:
	var scene:Dictionary = _catalog().scenes.get(title,{})
	for event:Dictionary in scene.get("events",[]):
		if event.at == 0 and event.kind == "mark" and event.who == guid:
			return _ground_mark(event,scene_world)
	return fallback

func play(result: Dictionary, world: Node3D, actors: Node3D, player: Node3D,offset:=0.0) -> bool:
	var title := str(result.get("cinema",""))
	if not _catalog().scenes.has(title) or not is_instance_valid(player): return false
	if is_playing(): stop()
	_world=world
	_actors=actors
	_player=player
	speaker_role=str(result.get("speaker_role",player.get("companion") if player.get("companion")!=null else ""))
	if speaker_role.is_empty():speaker_role="bilbo"
	previous_camera=get_viewport().get_camera_3d()
	_next=result.get("cinema_queue",[]).duplicate()
	_start_scene(title,offset)
	camera.make_current()
	set_process(true)
	return true

func _start_scene(title: String,offset:=0.0) -> void:
	_scene=_catalog().scenes[title]
	elapsed=offset
	_shot_at=0
	_event_at=0
	_voice_at=0
	for guid in _scene.participants:
		_add_actor(str(guid))
	if offset>.04:
		while _voice_at<_scene.voices.size() and float(_scene.voices[_voice_at][0])<=offset:_voice_at+=1
	_sample()
	if offset>.04:
		if _voice_at>0:
			var cue_data:Array=_scene.voices[_voice_at-1]
			resume_cue.emit(str(cue_data[1]),offset-float(cue_data[0]))
		for guid in _cast:
			var a:Dictionary=_cast[guid]
			if not a.motion.animation_player.is_playing():continue
			var last:=0.
			for event in _scene.events:
				if event.at>offset:break
				if event.who==guid and event.kind=="clip":last=event.at
			a.motion.animation_player.seek(minf(offset-last,a.motion.animation_player.current_animation_length),true)

func _hero_scene(visual:Node3D)->PackedScene:
	return load(visual.scene_file_path) as PackedScene

func _add_actor(guid: String) -> void:
	var live: Node3D
	var visual: Node3D
	if guid==BILBO:
		live=_player
		visual=live.get_node_or_null("BilboOriginalMesh")
	else:
		live=_actors.actor_by_guid(guid)
		if live and live.get_child_count()>0: visual=live.get_child(0) as Node3D
	if not visual or visual.scene_file_path.is_empty(): return
	var packed := _hero_scene(visual) if guid==BILBO else load(visual.scene_file_path) as PackedScene
	if not packed: return
	var mark := Node3D.new()
	add_child(mark)
	mark.global_transform=live.global_transform
	var duplicate_visual := packed.instantiate() as Node3D
	mark.add_child(duplicate_visual)
	if guid==BILBO: preload("res://campaign/interface/wardrobe.gd").stage(duplicate_visual,speaker_role)
	duplicate_visual.position=visual.position
	duplicate_visual.scale=visual.scale
	var motion := Motion.new()
	motion.bind(duplicate_visual)
	_cast[guid]={"mark":mark,"live":visual,"visible":visual.visible,"motion":motion}
	visual.hide()
	if guid==BILBO: motion.play_clip("idle_no_weapon",true)
	else:
		var original = _actors.motions.get(guid)
		if original: motion.play_clip(original.active_clip,true)
		if _actors.has_method("set_saw_visible") and visual.scene_file_path.ends_with("/hobbit_male_bind_geom.glb"):
			_actors.set_saw_visible(duplicate_visual,guid==_actors.residents.MILLER and motion.active_clip=="SandymanSaws")

func _process(delta: float) -> void:
	if not is_playing(): return
	if not is_instance_valid(_world):
		stop()
		return
	elapsed=minf(elapsed+delta,float(_scene.duration))
	_sample()
	if elapsed>=float(_scene.duration) and not hold_final_frame:
		if not _next.is_empty() and _catalog().scenes.has(_next[0]):
			var title := str(_next.pop_front())
			_release_cast()
			_start_scene(title)
		else:
			stop()

func _sample() -> void:
	var facings := []
	while _event_at<_scene.events.size() and float(_scene.events[_event_at].at)<=elapsed:
		var action: Dictionary=_scene.events[_event_at]
		_event_at+=1
		if _cast.has(action.who):
			_action(action,_cast[action.who])
			if action.has("face"): facings.append(action)
	for actor in _cast.values():
		if actor.has("track"):
			var keys: Array=_catalog().roots[actor.track]
			var frame := clampf((elapsed-float(actor.at))*30.0,0.0,keys.size()-1)
			var index := floori(frame)
			var pos := _vector(keys[index]).lerp(_vector(keys[mini(index+1,keys.size()-1)]),frame-index)
			if actor.has("local_origin"):
				actor.mark.global_position=actor.local_origin + actor.mark.global_basis * ((pos-_vector(keys[0])) * _world.SOURCE_SCALE)
			else:
				actor.mark.global_position=_world.source_to_world(pos)
	# A native action can move both speakers on the same tick. Resolve facing
	# only after every participant has reached its final mark for this frame.
	for action: Dictionary in facings:
		var source: Dictionary=_cast[action.who]
		var target: Dictionary=_cast.get(action.face,{})
		var facing: Vector3=source.mark.global_position
		if not target.is_empty(): facing=target.mark.global_position
		elif action.has("face_pos"): facing=_world.source_to_world(_vector(action.face_pos))
		_face(source.mark,facing)
		# An NPC with only a conversation clip has no separate facing command.
		if action.who==BILBO and not target.is_empty() and not target.has("track") and not _scene.events.any(func(e):return e.who==action.face and e.has("face")):
			_face(target.mark,source.mark.global_position)
	while _shot_at+1<_scene.shots.size() and float(_scene.shots[_shot_at+1].at)<=elapsed:
		_shot_at+=1
	_camera_sample(_scene.shots[_shot_at])
	while _voice_at<_scene.voices.size() and float(_scene.voices[_voice_at][0])<=elapsed:
		var key := str(_scene.voices[_voice_at][1])
		_voice_at+=1
		cue.emit(key)

func _action(action: Dictionary, actor: Dictionary) -> void:
	var mark: Node3D=actor.mark
	if action.kind=="clip":
		actor.motion.play_clip(action.clip,action.loop,0.0)
		if _actors.has_method("set_saw_visible") and action.who==_actors.residents.MILLER:
			_actors.set_saw_visible(mark.get_child(0),action.clip=="SandymanSaws")
		if action.has("track"):
			actor.track=action.track
			actor.at=action.at
			if action.clip=="BilboLosesPennies":
				# This solo clip carries model-space motion around the preceding doorway mark.
				actor.local_origin=mark.global_position
				# The clip's local bind forward is opposite the exterior facing marker.
				mark.get_child(0).rotation.y += PI
			else:
				actor.erase("local_origin")
				mark.global_basis=Basis.IDENTITY
		else:
			actor.erase("track")
	else:
		if action.has("pos"):
			actor.erase("track")
			mark.global_position=_ground_mark(action)

# GO TO uses a volume centre. The original walking character settles on the
# floor within that volume, including prop platforms and sloping terrain.
func _ground_mark(action: Dictionary, scene_world:Node3D=null) -> Vector3:
	if not scene_world:scene_world=_world
	var centre: Vector3 = scene_world.source_to_world(_vector(action.pos))
	# Point destinations (and catalogs generated without volume extents) keep
	# their authored height. Only volume destinations have a ground-search range.
	if not action.has("half_height"): return centre
	var half_height: float = float(action.half_height) * scene_world.SOURCE_SCALE
	var query := PhysicsRayQueryParameters3D.create(centre + Vector3.UP * half_height, centre - Vector3.UP * (half_height + .05), 1)
	var excluded: Array[RID] = []
	var space := scene_world.get_world_3d().direct_space_state
	while true:
		query.exclude = excluded
		var hit := space.intersect_ray(query)
		if hit.is_empty(): break
		if hit.collider is CharacterBody3D or hit.collider.is_in_group("character_obstacle"):
			excluded.append(hit.rid)
			continue
		if hit.normal.y > .55: return hit.position
		break
	return centre

func _face(mark: Node3D, target: Vector3) -> void:
	var direction := target-mark.global_position
	if Vector2(direction.x,direction.z).length_squared()>.0001:
		mark.global_rotation.y=atan2(-direction.x,-direction.z)

func _camera_sample(shot: Dictionary) -> void:
	var path: Dictionary=_catalog().paths[shot.path]
	var keys: Array=path.keys
	var tick := maxf(0,(elapsed-float(shot.at))*30.0*float(path.speed))
	if shot.get("fit_time",false):tick=maxf(0.,elapsed-float(shot.at))*(keys.size()-1)/maxf(.001,shot.length)
	if shot.loop and keys.size()>1: tick=fmod(tick,keys.size()-1)
	tick=minf(tick,keys.size()-1)
	var index := floori(tick)
	var a: Array=keys[index]
	var b: Array=keys[mini(index+1,keys.size()-1)]
	var weight := tick-index
	var local := (_vector(a).lerp(_vector(b),weight)/32767.0 - Vector3.ONE*0.5)*_vector(path.span)
	var pos := _vector(path.center)+local.rotated(Vector3.UP,deg_to_rad(float(path.yaw)))
	camera.global_position=_world.source_to_world(pos)
	camera.global_basis=Basis(_rotation(a).slerp(_rotation(b),weight)*SOURCE_FORWARD)
	if path.get("rotate_view",false):
		camera.global_basis=Basis(Vector3.UP,deg_to_rad(float(path.yaw)))*camera.global_basis
	if _cast.has(path.look):
		var aim: Vector3=_cast[path.look].mark.global_position
		var offset: Vector3=_world.to_global(_vector(path.offset)*_world.SOURCE_SCALE)-_world.global_position
		# The stored quaternion was baked against the editor placement. Bell's
		# hide-and-seek mark is in a different street, even with zero LookatOffset.
		var moved := false
		if path.has("look_origin"):
			var authored: Vector3 = _world.source_to_world(_vector(path.look_origin))
			moved = (aim-authored).slide(Vector3.UP).length_squared() > .05 * .05
		if (moved or offset.length_squared()>.0001) and camera.global_position.distance_squared_to(aim+offset)>.02:
			camera.look_at(aim+offset)
	camera.fov=clampf(lerpf(shot.fov,shot.fov_end,clampf((elapsed-shot.at)/maxf(shot.length,0.001),0.0,1.0)),15.0,120.0)

func _rotation(row: Array) -> Quaternion:
	return Quaternion(row[3],row[4],row[5],row[6]).normalized()

func _vector(row: Array) -> Vector3:
	return Vector3(row[0],row[1],row[2])

func _release_cast() -> void:
	for actor in _cast.values():
		if is_instance_valid(actor.live): actor.live.visible=actor.visible
		actor.mark.hide()
		actor.mark.queue_free()
	_cast.clear()

func stop() -> void:
	if not is_playing(): return
	_scene={}
	_next.clear()
	_release_cast()
	camera.current=false
	if is_instance_valid(previous_camera) and previous_camera.is_inside_tree(): previous_camera.make_current()
	set_process(false)
	finished.emit()

func _exit_tree() -> void:
	if is_playing(): stop()
