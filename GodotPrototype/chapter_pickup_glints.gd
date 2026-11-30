extends RefCounted

const DISTANCE_SQUARED := 144.
const LIMIT := 8
var active:Dictionary={}
var quad:=QuadMesh.new()

func _init()->void:
	quad.size=Vector2(.46,.46)
	var material:=ShaderMaterial.new()
	material.shader=preload("res://ch01_world/item_glint.gdshader")
	material.set_shader_parameter("star",preload("res://ch01_world/textures/pickupstar01.png"))
	quad.material=material

func update(candidates:Array,feet:Vector3)->void:
	var nearby:Array[Node3D]=[]
	for node in candidates:
		if is_instance_valid(node) and node.is_visible_in_tree() and feet.distance_squared_to(node.global_position)<DISTANCE_SQUARED:
			nearby.append(node)
	nearby.sort_custom(func(a:Node3D,b:Node3D):return feet.distance_squared_to(a.global_position)<feet.distance_squared_to(b.global_position))
	if nearby.size()>LIMIT:nearby.resize(LIMIT)
	for node in active.keys():
		if not nearby.has(node):
			if is_instance_valid(active[node]):active[node].queue_free()
			active.erase(node)
	for node in nearby:
		if active.has(node):continue
		var mesh:=node as MeshInstance3D
		if not mesh:
			var surfaces:=node.find_children("*","MeshInstance3D",true,false)
			if not surfaces.is_empty():mesh=surfaces[0]
		var mark:=MeshInstance3D.new()
		mark.name="PickupGlint"
		mark.mesh=quad
		mark.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mark)
		if mesh and mesh.mesh:
			var bounds:=mesh.get_aabb()
			mark.global_position=mesh.to_global(bounds.get_center())+Vector3.UP*.095
		else:mark.global_position=node.global_position+Vector3.UP*.17
		active[node]=mark
