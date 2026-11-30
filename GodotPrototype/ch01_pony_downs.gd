extends Node3D
## The paddock, distant ridges and native set dressing belong to the riding ground.
const GRASS:=preload("res://ch01_world/textures/lvl_htown_grass_d.png")
const SOIL:=preload("res://ch01_world/textures/lvl_htown_soil_d.png")
var world:Node3D
var dressed:=false

func ground(p:Vector3)->Vector3:
	var dist:=Vector2(p.x/46.,p.z/38.).length()
	var ridge:=smoothstep(.94,1.94,dist)*(9.+4.8*sin(p.x*.075)+2.8*cos(p.z*.145)+2.4*sin((p.x+p.z)*.13))
	return Vector3(p.x,ridge,p.z)

func _terrain()->void:
	var turf:=MeshInstance3D.new();turf.name="WillowDowns"
	turf.mesh=preload("res://ch01_world/pony_turf.res");add_child(turf)
	turf.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var floor_body:=StaticBody3D.new();floor_body.name="PaddockGround"
	var collider:=CollisionShape3D.new()
	collider.shape=turf.mesh.create_trimesh_shape()
	floor_body.add_child(collider);add_child(floor_body)

func prop(kind:String,p:Vector3,height:float,yaw:float=0.)->MeshInstance3D:
	var item:MeshInstance3D=world.create_visual(kind)
	if not item:return null
	var aabb:=item.get_aabb()
	var size:=height/maxf(.01,aabb.size.y)
	item.scale=Vector3.ONE*size;item.rotation.y=yaw
	var bottom:=Vector3(aabb.get_center().x,aabb.position.y,aabb.get_center().z)
	item.position=ground(p)-bottom.rotated(Vector3.UP,yaw)*size
	add_child(item)
	return item

func _stable()->void:
	var building:=Node3D.new();building.name="TimberStable";add_child(building)
	var bounds:=AABB()
	for path:String in ["htown01_hannashed","htown01_hannashedroof","htown01_hannashedextcolums"]:
		var mesh:MeshInstance3D=world.create_visual(path);building.add_child(mesh)
		mesh.create_trimesh_collision()
		bounds=mesh.get_aabb() if building.get_child_count()==1 else bounds.merge(mesh.get_aabb())
	var scale_factor:=4.8/maxf(.01,bounds.size.y)
	var foot:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	building.rotation.y=-.32;building.scale=Vector3.ONE*scale_factor
	building.position=Vector3(-12,0,23)-foot.rotated(Vector3.UP,-.32)*scale_factor
	for i in 3:
		prop("haybail",Vector3(-4.+i*1.3,0,20.9+(i%2)),.82,.27*i)
	for side in [-1.,1.]:
		prop("flowerboxlarge",Vector3(-20.+side*1.8,0,25),.58,1.)
	for i in 3:
		prop("htown01_bagendbench",Vector3(-4.+i*3.3,0,16.1),.8,PI).create_trimesh_collision()
		prop("flowerpotpurple" if i%2 else "flowerpotyellow",Vector3(-5.+i*3.3,0,16.),.58,.3*i)

func _fence()->void:
	var slat:=world.create_visual("inst_htown_fencebrn00deg") as MeshInstance3D
	var fence_mesh:=slat.mesh
	var aabb:=fence_mesh.get_aabb();slat.free()
	var x_long:=aabb.size.x>=aabb.size.z
	var half:=Vector3(aabb.get_center().x,aabb.position.y,aabb.get_center().z)
	var inst:=MultiMesh.new();inst.transform_format=MultiMesh.TRANSFORM_3D;inst.mesh=fence_mesh;inst.instance_count=50
	var fences:=MultiMeshInstance3D.new();fences.multimesh=inst;add_child(fences)
	var body:=StaticBody3D.new();body.name="PaddockPerimeter";add_child(body)
	for i in inst.instance_count:
		var a:=TAU*i/inst.instance_count;var b:=TAU*(i+1)/inst.instance_count
		var start:=Vector3(34.*cos(a),0,28.*sin(a));var end:=Vector3(34.*cos(b),0,28.*sin(b))
		var span:=end-start;var mid:=(start+end)*.5
		var along:=span.normalized();var basis:=Basis(along,Vector3.UP,along.cross(Vector3.UP))
		var original:=basis if x_long else basis.rotated(Vector3.UP,PI*.5)
		var size:Vector3=Vector3.ONE*(1.22/aabb.size.y)
		if x_long:size.x=span.length()/aabb.size.x
		else:size.z=span.length()/aabb.size.z
		var transform3:=Transform3D(original.scaled_local(size),mid)
		transform3.origin-=transform3.basis*half
		inst.set_instance_transform(i,transform3)
		var hit:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(span.length()+.10,1.57,.16)
		hit.shape=box;hit.transform=Transform3D(basis,mid+Vector3.UP*.785);body.add_child(hit)

func build(game_world:Node3D)->void:
	world=game_world
	_terrain();_fence();_stable()
	var centre:=Vector3(-5.5,0,-3.)
	var tree:=prop("inst_htown_appletree_lod2",centre,5.5,1.6)
	var flowers=world.get_object("99118BCE_A00A8002")
	if tree and flowers and flowers.get_child_count():tree.add_child(flowers.get_child(0).duplicate())
	# A trunk supports the foliage. Riders can pass under the branches.
	var trunk:=StaticBody3D.new();trunk.name="OrchardTree";add_child(trunk)
	var blocker:=CollisionShape3D.new();var pole:=CylinderShape3D.new()
	pole.radius=.48;pole.height=2.2;blocker.shape=pole;blocker.position=centre+Vector3.UP*1.1
	trunk.add_child(blocker)
	for i in 2:
		prop("htown01_bagendbench",centre+Vector3(2.7,0,-.9+1.95*i),.76,1.4).create_trimesh_collision()

func dress()->void:
	if dressed or DisplayServer.get_name()=="headless":return
	dressed=true
	var foliage:Node3D=world.get_object("9911858F_2BD13404")
	var crown:=foliage.get_child(0) as MeshInstance3D if foliage and foliage.get_child_count() else null
	for i in 46:
		var a:=TAU*i/46.+.018*sin(7.*i)
		var far:=i%3==0
		var radius:=1.43+.12*cos(1.65*i) if far else 1.05+.12*sin(6.3*i)
		var p:=Vector3(cos(a)*39.*radius,0,sin(a)*34.*radius)
		var tree:=prop("inst_htown_treeb_lod2",p,5.8+3.7*absf(sin(i*1.77)),i*.82)
		if tree and crown:tree.add_child(crown.duplicate())
		if not far:
			prop("inst_htown_shrub%d"%(1+i%3),p*.93,1.1+absf(cos(i*.8)),a)
	for i in 5:
		var a:=TAU*i/5.
		prop("flowerpot"+["yellow","purple","red"][i%3],Vector3(-5.5+cos(a)*1.35,0,-3.+sin(a)*1.20),.53,i)
