extends Node3D

const ACTORS := preload("res://campaign/ch02_data/actors.json")
const Motion := preload("res://ch01_actor_motion.gd")
var inhabitants := {}
var motions := {}
var dwarves:={}
const Gaze := preload("res://ch01_actor_gaze.gd")
var firefly_material := ShaderMaterial.new()
var jumping_bodies := {}

func _ready() -> void:
	firefly_material.shader=preload("res://campaign/ch02_data/fireflies.gdshader")
	for row in ACTORS.data:
		var mark:=Node3D.new()
		mark.name=row.id
		mark.position=Vector3(row.p[0],row.p[1],row.p[2])*0.017
		mark.rotation_degrees=Vector3(row.r[0],row.r[1],row.r[2])
		mark.rotation.y+=PI
		add_child(mark)
		mark.visible=row.active
		inhabitants[row.id]=mark
		if row.type=="FireFlies":
			_add_fireflies(mark,row.id)
			continue
		var scene:=load(row.model) as PackedScene
		if scene:
			var visual:Node3D=scene.instantiate()
			visual.scale *= float(row.get("scale",1.0))
			mark.add_child(visual)
			var motion:=Motion.new()
			if motion.bind(visual):
				motions[row.id]=motion
				motion.play_clip(row.idle,true)
				if row.type=="Dwarf":
					var gaze:=Gaze.new()
					gaze.neck=motion.skeleton.find_bone("Neck")
					motion.skeleton.add_child(gaze)
					dwarves[row.id]={"idle":row.idle,"home":mark.rotation.y,"gaze":gaze,"target":0}

func _add_fireflies(mark:Node3D, id:String) -> void:
	# The FireFlies NPC records reference a LittleRockBadger stand-in. Their
	# actual swarm bounds in FIREFLIESSTATES are +/-200 horizontally, 0..100 high.
	var random := RandomNumberGenerator.new()
	random.seed=hash(id)
	var quad := QuadMesh.new()
	quad.size=Vector2(.18,.18)
	quad.material=firefly_material
	var swarm := MultiMesh.new()
	swarm.transform_format=MultiMesh.TRANSFORM_3D
	swarm.use_custom_data=true
	swarm.mesh=quad
	swarm.instance_count=14
	for i in swarm.instance_count:
		var position_m := Vector3(random.randf_range(-2.7,2.7),random.randf_range(.27,1.4),random.randf_range(-2.7,2.7))
		swarm.set_instance_transform(i,Transform3D(Basis.IDENTITY,position_m))
		swarm.set_instance_custom_data(i,Color(random.randf(),random.randf(),0,1))
	var light_points := MultiMeshInstance3D.new()
	light_points.name="FireflySwarm"
	light_points.multimesh=swarm
	light_points.custom_aabb=AABB(Vector3(-3.5,-.1,-3.5),Vector3(7,1.95,7))
	light_points.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.add_child(light_points)

func _process(_delta:float) -> void:
	# The chapter event clock is restored on late join and advances between packets.
	firefly_material.set_shader_parameter("flight_time",get_parent().events._visual_clock)

func follow_leaper(id:String, body:StaticBody3D) -> void:
	var motion=motions[id]
	var idle:Animation=motion.animation_player.get_animation("idle")
	var hip:String=motion.skeleton.get_bone_name(0)
	for i in idle.get_track_count():
		if idle.track_get_type(i)!=Animation.TYPE_POSITION_3D or idle.track_get_path(i).get_concatenated_subnames()!=hip:continue
		var rest:Vector3=idle.track_get_key_value(i,0)
		jumping_bodies[id]={"body":body,"skeleton":motion.skeleton,"rest":rest.y,"scale":motion.skeleton.global_basis.get_scale().y}
		return

func _physics_process(_delta:float) -> void:
	for row in jumping_bodies.values():
		var body:StaticBody3D=row.body
		if body.collision_layer==0:continue
		var skeleton:Skeleton3D=row.skeleton
		body.position.y=maxf(0,(skeleton.get_bone_global_pose(0).origin.y-float(row.rest))*float(row.scale))

func actor_by_guid(guid: String) -> Node3D:
	return inhabitants.get(guid)

func clip(id:String, key:String, looping:=false) -> void:
	if motions.has(id): motions[id].play_clip(key,looping)


func look_at_party(delta:float,party:Dictionary) -> void:
	for id in dwarves:
		var dwarf:Dictionary=dwarves[id]
		var mark:Node3D=inhabitants[id]
		var goal:float=dwarf.home
		var neck:=0.0
		var best:=4.5
		var other:Node3D=null
		for peer in party:
			var player:Node3D=party[peer]
			if not is_instance_valid(player):continue
			var dist:=mark.global_position.distance_to(player.global_position)
			if dist>=best or dist<.12:continue
			best=dist
			other=player
		if other:
			var ray:=PhysicsRayQueryParameters3D.create(mark.global_position+Vector3.UP*1.45,other.global_position+Vector3.UP,1)
			if other is CollisionObject3D:ray.exclude=[other.get_rid()]
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():other=null
		if other:
			var dir:=other.global_position-mark.global_position
			var angle:=atan2(-dir.x,-dir.z)
			if str(dwarf.idle).to_lower().begins_with("stand"):goal=angle
			neck=clampf(wrapf(angle-mark.rotation.y,-PI,PI),-.9,.9)
		mark.rotation.y=rotate_toward(mark.rotation.y,goal,delta*3.2)
		dwarf.gaze.yaw=rotate_toward(dwarf.gaze.yaw,neck,delta*4.2)
