extends Node3D
## Storm volumes toggle the listener's weather independently on opposite sides of a cave mouth.
var world:Node3D
var emission:GPUParticles3D
var inside:={}
var storm:=true
var check_in:=0.
func _ready()->void:
	world=get_parent()
	if DisplayServer.get_name()=="headless":return
	emission=GPUParticles3D.new()
	emission.amount=400
	emission.lifetime=1.05
	emission.preprocess=1.05
	emission.visibility_aabb=AABB(Vector3(-13,-13,-13),Vector3(26,26,26))
	var process_material:=ParticleProcessMaterial.new()
	process_material.emission_shape=ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process_material.emission_box_extents=Vector3(9,.4,9)
	process_material.direction=Vector3(.12,-1,.04)
	process_material.spread=3.
	process_material.initial_velocity_min=10.8
	process_material.initial_velocity_max=12.5
	process_material.gravity=Vector3(1.,-3.,.6)
	emission.process_material=process_material
	var mesh:=BoxMesh.new()
	mesh.size=Vector3(.009,.22,.009)
	var surface:=StandardMaterial3D.new()
	surface.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	surface.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	surface.albedo_color=Color(.68,.74,.83,.32)
	mesh.material=surface
	emission.draw_pass_1=mesh
	emission.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emission)

func _process(delta:float)->void:
	if not emission or not is_instance_valid(world._local):return
	var camera:=get_viewport().get_camera_3d()
	if not camera:return
	emission.global_position=camera.global_position+Vector3.UP*5.5
	check_in-=delta
	if check_in>0:return
	check_in=.15
	var p:Vector3=world._local.global_position
	for id in world.CHAPTER.data.storm:
		var touched:bool=world._in_zone(p,id)
		if touched and not inside.has(id):
			storm=bool(world.CHAPTER.data.storm[id])
			inside[id]=true
		elif not touched:inside.erase(id)
	# A resumed save may begin under a roof without crossing its weather volume.
	var origin:=camera.global_position
	var ray:=PhysicsRayQueryParameters3D.create(origin+Vector3.UP*.12,origin+Vector3.UP*28.,1)
	var cover:=get_world_3d().direct_space_state.intersect_ray(ray)
	emission.emitting=storm and cover.is_empty()

