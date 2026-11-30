extends Node3D

const Gaze := preload("res://ch01_actor_gaze.gd")
const AWARENESS := "res://ch01_actors/attention.json"
const Motion := preload("res://ch01_actor_motion.gd")
const PLACEMENTS := preload("res://ch01_actors/placements.json")
const ROUTES := preload("res://ch01_actors/routes.json")
const HOLMAN := "CA3DDD8E_6F198C01"
const HOLMAN_PATROL := preload("res://ch01_actors/holman_patrol.json")
const SOURCE_SCALE := 0.017
# In Bell's exported Idle the lowest planted toes are 2.5 cm above the model origin.
const BELL_SOLE_HEIGHT := 0.025

var actors: Dictionary = {}
var motions: Dictionary = {}
var _model_scenes: Dictionary = {}
var _hidden_saw := StandardMaterial3D.new()
var _paths: Dictionary = {}
var _scheduled_actors: Array = []
var residents := preload("res://ch01_resident_routines.gd").new()
var _yard_brooms := {}
var _attention: Dictionary = {}
var _rules: Dictionary = {}
var _observers: Array = []
var _conversation_guid := ""
var _speaker: Node3D
var _seek_started := false
var heard_alert := {}
var holman_asleep := false
var _attention_clock := 0.0
var _world_time := 0.0
var _offscreen_since := {}

var streamed_build := false

func _ready() -> void:
	if streamed_build: return
	_prepare_actors()
	for record in PLACEMENTS.data:
		_build_actor(record)
	_finish_actors()

func prepare_streamed() -> void:
	_prepare_actors()
	var until := Time.get_ticks_usec() + 9000
	for record in PLACEMENTS.data:
		_build_actor(record)
		if Time.get_ticks_usec() >= until:
			await get_tree().process_frame
			until = Time.get_ticks_usec() + 9000
	_finish_actors()

func _prepare_actors() -> void:
	_hidden_saw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_hidden_saw.albedo_color.a = 0.0
	_rules = JSON.parse_string(FileAccess.get_file_as_string(AWARENESS))

func _build_actor(record: Dictionary) -> void:
	if record.scope not in ["exterior", "cinematic"]:
		return
	var guid: String = record.guid
	var actor := Node3D.new()
	actor.name = guid
	actor.set_meta("source_name", record.name)
	actor.set_meta("source_guid", guid)
	actor.set_meta("source_creature", record.creature)
	actor.position = _vector(record.position) * SOURCE_SCALE
	actor.rotation_degrees = _vector(record.rotation)
	# The four children face the centre of their circle in source +Z. Native
	# skin faces and walk cycles in this scene use Godot -Z.
	actor.rotation.y += PI
	add_child(actor)
	actors[guid] = actor
	var model: String = record.model
	if not _model_scenes.has(model):
		_model_scenes[model] = load("res://ch01_actors/" + model + ".glb")
	var scene: PackedScene = _model_scenes[model]
	if scene == null:
		push_error("Missing CH01 actor " + model)
		return
	var visual: Node3D = scene.instantiate()
	actor.add_child(visual)
	visual.scale*=float(record.get("scale",1.0))
	if model == "hobbit_kid_female2_bind_geom":
		visual.position.y -= BELL_SOLE_HEIGHT * visual.scale.y
	if model == "hobbit_male_bind_geom" and record.name != "Hobbit_Sandyman":
		set_saw_visible(visual,false)
	var motion := Motion.new()
	if motion.bind(visual):
		motions[guid] = motion
		if guid in residents.activities.SWEEPERS:
			var broom:=preload("res://ch01_yard_broom.gd").new()
			motion.skeleton.add_child(broom)
			_yard_brooms[guid]=broom
		motion.play_clip(record.idle, true, 0.0)
		if record.scope == "exterior" and DisplayServer.get_name() != "headless":
			var view := VisibleOnScreenNotifier3D.new()
			# Allow for long shadows, gestures and the edge of a moving camera.
			view.aabb = AABB(Vector3(-4,-1,-4),Vector3(8,8,8))
			actor.add_child(view)
			view.screen_entered.connect(_set_skin_visible.bind(guid,true))
			view.screen_exited.connect(_set_skin_visible.bind(guid,false))
			_set_skin_visible(guid,false)
		if record.weapon == "Weapon_Balin_ Axe":
			motion.equip_dwarf_axe()
	if record.collision and record.creature in ["Hobbit", "HobbitPatrolling", "Dwarf", "Pony", "HobbitKid", "Scarecrow"]:
		var obstacle := StaticBody3D.new()
		obstacle.add_to_group("character_obstacle")
		var collider := CollisionShape3D.new()
		var body := CapsuleShape3D.new()
		body.radius = (0.31 if record.creature == "HobbitKid" else 0.4)*float(record.get("scale",1.0))
		body.height = (1.05 if record.creature == "HobbitKid" else 1.55)*float(record.get("scale",1.0))
		collider.shape = body
		collider.position.y = body.height * 0.5
		obstacle.add_child(collider)
		actor.add_child(obstacle)
	if record.creature=="Scarecrow":
		# Scarecrow's native damage bounds are separate from its narrow solid post.
		var target:=Area3D.new()
		target.name="ScarecrowHitbox"
		target.collision_layer=16
		target.collision_mask=0
		target.monitoring=false
		target.set_meta("melee_target",guid)
		var box:=BoxShape3D.new()
		box.size=Vector3(150,125,150)*.017
		var shape:=CollisionShape3D.new()
		shape.shape=box
		shape.position.y=box.size.y*.5
		target.add_child(shape)
		actor.add_child(target)
	if record.creature in ["Hobbit","HobbitPatrolling","HobbitKid","Dwarf"] and record.scope=="exterior" and motions.has(guid):
		var skeleton: Skeleton3D = motion.skeleton
		var gaze := Gaze.new()
		gaze.neck = skeleton.find_bone("Neck")
		skeleton.add_child(gaze)
		var exclusions: Array[RID] = []
		for body in actor.find_children("*","CollisionObject3D",true,false):
			exclusions.append(body.get_rid())
		var rule: Dictionary = _rules.get(guid,{})
		_attention[guid] = {"visual":visual,"gaze":gaze,"home_yaw":actor.rotation.y,
			"sense":rule.get("sense",false),"los":rule.get("los",true),"range":minf(float(rule.get("range",250))*SOURCE_SCALE,4.5),
			"eyes":1.00 if record.creature=="HobbitKid" else 1.4,"exclude":exclusions,"target":null}
	set_actor_active(guid, bool(record.render) and record.scope == "exterior")

func _finish_actors() -> void:
	for guid in ROUTES.data:
		_paths[guid] = _make_path(ROUTES.data[guid])
	residents.setup(actors)
	_scheduled_actors = _paths.keys()+residents.routes.keys()+[residents.MILLER]+residents.activities.participants()
	visibility_changed.connect(_sync_processing)
	_sync_processing()

func _sync_processing() -> void:
	process_mode = Node.PROCESS_MODE_INHERIT if is_visible_in_tree() else Node.PROCESS_MODE_DISABLED

func actor_by_guid(guid: String) -> Node3D:
	return actors.get(guid.to_upper())

func set_actor_active(guid: String, on: bool) -> void:
	var actor := actor_by_guid(guid)
	if actor:
		actor.visible = on
		actor.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED

func _set_skin_visible(guid:String, on:bool) -> void:
	var player:AnimationPlayer = motions[guid].animation_player
	if on:
		if not _offscreen_since.has(guid): return
		var elapsed := maxf(0., _world_time - float(_offscreen_since[guid]))
		_offscreen_since.erase(guid)
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
		if player.is_playing() and player.current_animation_length > 0.0:
			var clip := player.get_animation(player.current_animation)
			if clip.loop_mode != Animation.LOOP_NONE:
				player.seek(fposmod(player.current_animation_position + elapsed * player.speed_scale, clip.length),true)
	elif not _offscreen_since.has(guid) and guid != _conversation_guid:
		if player.is_playing() and player.get_animation(player.current_animation).loop_mode == Animation.LOOP_NONE: return
		_offscreen_since[guid] = _world_time
		player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

func play_actor_clip(guid: String, clip: String, loop := false) -> bool:
	guid = guid.to_upper()
	if _offscreen_since.has(guid): _set_skin_visible(guid,true)
	var motion = motions.get(guid)
	return motion != null and motion.play_clip(clip, loop)

func _vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))

func set_saw_visible(visual: Node3D, on:bool) -> void:
	if visual.get_meta("saw_visible",true)==on: return
	visual.set_meta("saw_visible",on)
	for instance: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		for index in instance.mesh.get_surface_count():
			var mat := instance.mesh.surface_get_material(index)
			if mat and mat.resource_name == "2_-_Default":
					instance.set_surface_override_material(index, null if on else _hidden_saw)

func _make_path(route: Dictionary) -> Dictionary:
	var segments: Array = []
	var first := _vector(route.steps[0].p)
	var initial := _vector(route.start)
	var approach := initial.distance_to(first) / float(route.speed)
	var elapsed := 0.0
	for index in route.steps.size():
		var step: Dictionary = route.steps[index]
		var point := _vector(step.p)
		var next := _vector(route.steps[(index + 1) % route.steps.size()].p)
		if step.has("hold"):
			var facing := _vector(step.face) if step.has("face") else next
			segments.append([elapsed, elapsed + step.hold, point, point, facing - point, step.clip])
			elapsed += step.hold
		var travel := point.distance_to(next) / float(route.speed)
		segments.append([elapsed, elapsed + travel, point, next, next - point, route.move])
		elapsed += travel
	return {"initial": [0.0, approach, initial, first, first - initial, route.move],
		"segments": segments, "duration": elapsed, "approach": approach}

## Supply the shared chapter clock. Sampling is independent of frame rate,
## prior visit order and time spent outside the active level.
func set_world_time(seconds: float, guard_phase := -1.0, guard_asleep := false) -> void:
	_world_time = seconds
	holman_asleep = guard_asleep
	if not is_visible_in_tree():
		return
	for guid: String in _scheduled_actors:
		var actor := actor_by_guid(guid)
		if not actor.visible:
			continue
		var track:Array
		var villager := residents.includes(guid) or residents.activities.home.has(guid)
		if villager:
			track = residents.sample(actor,guid,seconds)
		elif guid==HOLMAN:
			track = _sample_holman(actor,guard_phase if guard_phase >= 0.0 else seconds)
		else:
			track = _sample_route(actor,_paths[guid],seconds)
		# Routes, collisions and the guard's sight cone are authoritative even
		# while this viewer can skip sampling the actor's bone transforms.
		if not guard_asleep and heard_alert.get("guard") == guid and seconds < float(heard_alert.until):
			var turn_fraction := clampf((seconds - float(heard_alert.start)) / 0.35, 0.0, 1.0)
			actor.rotation.y = lerp_angle(actor.rotation.y, float(heard_alert.yaw), turn_fraction)
		if _offscreen_since.has(guid): continue
		var motion = motions[guid]
		if _yard_brooms.has(guid): _yard_brooms[guid].visible=track[0]=="Sweep"
		if guid == residents.MILLER: set_saw_visible(actor.get_child(0),track[0]=="SandymanSaws")
		if motion.active_clip != track[0]:
			motion.play_clip(track[0], true, 0.12 if villager else 0.0)
		var player: AnimationPlayer = motion.animation_player
		if villager: player.speed_scale = track[2]
		if guid == HOLMAN: player.speed_scale = 0.0 if guard_asleep else 1.0
		if player.current_animation_length > 0.0:
			var frame_time := fposmod(float(track[1]), player.current_animation_length)
			if absf(frame_time - player.current_animation_position) > 0.14:
				player.seek(frame_time, true)

func _sample_route(actor:Node3D,path:Dictionary,seconds:float)->Array:
	var t:=maxf(seconds,0.)
	var segment:Array=path.initial
	if t>=float(path.approach):
		t=fposmod(t-float(path.approach),float(path.duration))
		for candidate:Array in path.segments:
			if t<float(candidate[1]):
				segment=candidate
				break
	var elapsed:=t-float(segment[0])
	var fraction:=elapsed/maxf(float(segment[1])-float(segment[0]),.001)
	var start:Vector3=segment[2]
	actor.position=start.lerp(segment[3],clampf(fraction,0.,1.))
	var direction:Vector3=segment[4]
	if absf(direction.x)+absf(direction.z)>.001:actor.rotation.y=atan2(-direction.x,-direction.z)
	return [segment[5],elapsed]

func _sample_holman(actor:Node3D,seconds:float)->Array:
	# His facing changes while he turns on the spot. The angle also governs his sight cone.
	var route:Dictionary=HOLMAN_PATROL.data
	var duration:float=route.duration
	var t:=fposmod(maxf(0.,seconds)+float(route.start_phase),duration)
	var poses:Array=route.poses
	var cursor:=t/duration*poses.size()
	var index:=floori(cursor)
	var a:Array=poses[index]
	var b:Array=poses[(index+1)%poses.size()]
	actor.position=_vector(a).lerp(_vector(b),cursor-index)
	actor.rotation.y=PI+lerp_angle(deg_to_rad(float(a[3])),deg_to_rad(float(b[3])),cursor-index)
	var cuts:Array=route.shears
	var walk_start:=float(cuts.back()[1])-duration
	for cut:Array in cuts:
		if t<float(cut[0]):break
		if t<float(cut[1]):return ["HobartShears",t-float(cut[0])]
		walk_start=float(cut[1])
	return ["Walk",t-walk_start]

func listen_to_step(guid: String, yaw: float, clock: float, duration: float) -> void:
	if heard_alert.get("guard") != guid or clock > float(heard_alert.get("until", 0.0)):
		heard_alert = {"guard":guid, "start":clock}
	heard_alert["yaw"] = yaw
	heard_alert["until"] = clock + duration


## The chapter supplies only players present in the exterior; cinema copies keep
## the blocking and rotations from their own scene timelines.
func set_observers(players_outside: Array) -> void:
	_observers = players_outside.duplicate()

func focus_conversation(guid: String, player: Node3D) -> void:
	_conversation_guid = guid.to_upper()
	if _offscreen_since.has(_conversation_guid): _set_skin_visible(_conversation_guid,true)
	_speaker = player
	_attention_clock = 0.0

func set_resident_conversation(guid:String, seconds:float, duration:float) -> bool:
	return residents.set_conversation(guid,seconds,duration)

func set_hide_seek_started(on: bool) -> void:
	if _seek_started == on: return
	_seek_started = on
	residents.seeking = on
	for guid in _attention:
		var rule: Dictionary = _rules.get(guid,{})
		if not rule.has("hide_yaw_target"): continue
		var actor: Node3D = actors[guid]
		var heading := _vector(rule.hide_yaw_target)
		actor.rotation.y = atan2(-heading.x,-heading.z) if on else float(_attention[guid].home_yaw)

func _select_witness(guid: String, record: Dictionary) -> Node3D:
	var actor: Node3D = actors[guid]
	if guid == _conversation_guid and is_instance_valid(_speaker) and _speaker.is_inside_tree():
		return _speaker
	if not record.sense:return null
	var best: Node3D
	var best_distance := float(record.range) * float(record.range)
	var space := get_world_3d().direct_space_state
	for value in _observers:
		if not is_instance_valid(value) or not value is Node3D or not value.is_inside_tree(): continue
		var target := value as Node3D
		var distance := actor.global_position.distance_squared_to(target.global_position)
		if distance >= best_distance: continue
		if record.los:
			var query := PhysicsRayQueryParameters3D.create(actor.global_position+Vector3.UP*float(record.eyes),
				target.global_position+Vector3.UP*1.05,1,record.exclude)
			var hit := space.intersect_ray(query)
			if not hit.is_empty() and hit.collider != target and not target.is_ancestor_of(hit.collider): continue
		best_distance = distance
		best = target
	return best

func _physics_process(delta: float) -> void:
	_attention_clock -= delta
	var sample := _attention_clock <= 0.0
	if sample: _attention_clock = 0.14
	for guid in _attention:
		var actor: Node3D = actors[guid]
		if not actor.is_visible_in_tree(): continue
		var entry: Dictionary = _attention[guid]
		if sample: entry.target = _select_witness(guid,entry)
		var gaze: SkeletonModifier3D = entry.gaze
		var visual: Node3D = entry.visual
		var turn := 0.0
		var neck_turn := 0.0
		if is_instance_valid(entry.target) and entry.target.is_inside_tree():
			var local_target := actor.to_local(entry.target.global_position)
			var angle := atan2(-local_target.x,-local_target.z)
			var holding_still := str(motions[guid].active_clip).to_lower().begins_with("idle")
			# Seated children, workers and walkers keep their feet on the original
			# marks. Free-standing speakers can turn their whole body.
			if holding_still or guid == _conversation_guid:
				turn = angle
			neck_turn = clampf(wrapf(angle - visual.rotation.y,-PI,PI),-0.9,0.9)
		if visual.rotation.y != turn:
			visual.rotation.y = rotate_toward(visual.rotation.y,turn,delta*3.2)
		if gaze.yaw != neck_turn:
			gaze.yaw = rotate_toward(gaze.yaw,neck_turn,delta*4.2)

