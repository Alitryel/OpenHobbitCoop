extends "res://ch01_ropes.gd"

const SOURCE := preload("res://campaign/ch02_data/story.json")

func _ready() -> void:
	for guid in SOURCE.data.ropes:
		var data:Dictionary=SOURCE.data.ropes[guid]
		var pivot:=Node3D.new()
		pivot.position=Vector3(data.anchor[0],data.anchor[1],data.anchor[2])*SCALE
		add_child(pivot)
		var length:float=data.length*SCALE
		var mesh:=CylinderMesh.new()
		mesh.top_radius=data.radius*SCALE
		mesh.bottom_radius=mesh.top_radius
		mesh.height=length
		mesh.radial_segments=8
		var visual:=MeshInstance3D.new()
		visual.mesh=mesh
		visual.position.y=-length*0.5
		var mat:=StandardMaterial3D.new()
		mat.albedo_color=Color("806945")
		var material_path:="res://ch01_world/textures/rope_climbable_rgb.png"
		if ResourceLoader.exists(material_path): mat.albedo_texture=load(material_path)
		mat.uv1_scale=Vector3(1,5,1)
		mesh.material=mat
		pivot.add_child(visual)
		ropes[guid]={"pivot":pivot,"length":length,"owner":0}

func save_riders() -> Dictionary:
	var data:={}
	for peer in riders:
		var row:Dictionary=riders[peer]
		var lean:Vector2=row.lean
		var velocity:Vector2=row.velocity
		data[peer]=[row.id,row.height,[lean.x,lean.y],[velocity.x,velocity.y]]
	return data

func restore_riders(data:Dictionary) -> void:
	for peer in riders.keys():
		if not data.has(peer) and not data.has(str(peer)):release(peer)
	for key in data:
		var peer:=int(key)
		var value:Array=data[key]
		if value.size()!=4 or not ropes.has(value[0]):continue
		if riders.has(peer) and riders[peer].id!=value[0]:release(peer)
		var lean:=Vector2(value[2][0],value[2][1])
		riders[peer]={"id":str(value[0]),"height":float(value[1]),"lean":lean,"velocity":Vector2(value[3][0],value[3][1])}
		ropes[value[0]].owner=peer
		ropes[value[0]].pivot.rotation=Vector3(-lean.y,0,lean.x)

# Use the same source action for authoritative play and restored/replicated state.
func set_lengths(action:String,enabled:bool) -> void:
	var lengths:Dictionary=SOURCE.data.rope_lengths[action]
	for id in lengths:
		var row:Dictionary=ropes[id]
		var length:float=float(lengths[id] if enabled else SOURCE.data.ropes[id].length)*SCALE
		if is_equal_approx(length,row.length):continue
		row.length=length
		var visual:MeshInstance3D=row.pivot.get_child(0)
		visual.mesh.height=length
		visual.position.y=-length*.5

var carriage_time:=-1.0

func start_carriage() -> void:
	if carriage_time>=0:return
	set_carriage(0)
	get_parent().sound.effect("ZIPLINE_LOOP")

func advance_carriage(delta:float) -> void:
	if carriage_time<0:return
	var duration:float=(SOURCE.data.zipline.keys.size()-1)/30.0
	set_carriage(-1.0 if carriage_time+delta>=duration else carriage_time+delta)

func set_carriage(seconds:float) -> void:
	if carriage_time==seconds:return
	carriage_time=seconds
	var info:Dictionary=SOURCE.data.zipline
	var keys:Array=info["keys"]
	var frame:=clampf(maxf(0,seconds)*30,0,keys.size()-1)
	var i:=floori(frame)
	var world:=get_parent()
	var first:Vector3=world._v3(keys[0])
	var now:Vector3=world._v3(keys[i]).lerp(world._v3(keys[mini(i+1,keys.size()-1)]),frame-i)
	var offset:Vector3=(now-first)*100.0*SCALE
	ropes[info.chain].pivot.position=world._v3(SOURCE.data.ropes[info.chain].anchor)*SCALE+offset
	var car:Node3D=world.get_object(info.carriage)
	if car:car.position=offset
