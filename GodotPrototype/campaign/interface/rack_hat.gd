extends RefCounted

const GARMENT:=preload("res://campaign/interface/satchel/rack_hat.res")
const MATERIAL:="11_-_Default"
const CENTER:=Vector3(330.4393,-1628.0913,-302.7448)
const HEAD:="Bilbo_Bone_Head"
const FIT:={"bilbo":[Vector3(.0,.259,-.06),Vector3(1.42,1.10,1.40)],
	"dwarf":[Vector3(0,.312,-.015),Vector3(1.47,1.12,1.44)],
	"miller":[Vector3(.01,.339,-.166),Vector3(1.65,1.15,1.58)],
	"gardener":[Vector3(.01,.339,-.166),Vector3(1.65,1.15,1.58)]}
var rack:MeshInstance3D
var surface:=-1
var held:=false
var owner:=""
var whole_shape:ConcavePolygonShape3D
var empty_shape:ConcavePolygonShape3D
var collider:CollisionShape3D

func bind(game)->void:
	var interior=game.get_node_or_null("BagEndInterior")
	if not interior:return
	for part:MeshInstance3D in interior.find_children("*","MeshInstance3D",true,false):
		for n in part.mesh.get_surface_count():
			if part.mesh.surface_get_material(n).resource_name==MATERIAL:
				rack=part;surface=n;break
		if rack:break
	var body=game.get_node_or_null("BagEndInteriorCollisionCollisionMesh")
	if body:
		collider=body.get_child(0)
		whole_shape=collider.shape

func point(game)->Vector3:return game.ROOM_OFFSET+CENTER*.017
func distance(game,peer:int)->float:
	if held or not is_instance_valid(rack) or not game.players.has(peer):return INF
	var at:Vector3=game.players[peer].global_position
	var hat:=point(game)
	var offset:=at-hat
	var flat:=Vector2(offset.x,offset.z).length()
	if flat>1.48 or absf(offset.y)>1.8:return INF
	# The coat hooks project toward the room; reaching from behind the wall is impossible.
	if Vector2(offset.x,offset.z).dot(Vector2(-.837,.547)) < -.10:return INF
	return flat

func restore(data:Dictionary)->void:
	var new_held:bool=data.get("taken",false)==true
	owner=str(data.get("owner","")) if new_held else ""
	if held==new_held:return
	held=new_held
	if not rack:return
	rack.set_surface_override_material(surface,preload("res://campaign/interface/hood.gd").transparent() if held else null)
	if not whole_shape:return
	if held and not empty_shape:
		# OBJ and FBX contain the same room triangles. Match the vertices on
		# the hat rather than an AABB, which would also catch a hook behind it.
		var verts:PackedVector3Array=rack.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		var source:=collider.get_parent_node_3d().global_transform.affine_inverse()*rack.global_transform
		var points:Dictionary={}
		for v:Vector3 in verts:points[Vector3i((source*v*10.).round())]=true
		var all:=whole_shape.get_faces();var cleaned:=PackedVector3Array()
		for i in range(0,all.size(),3):
			if points.has(Vector3i((all[i]*10.).round())) and points.has(Vector3i((all[i+1]*10.).round())) and points.has(Vector3i((all[i+2]*10.).round())):continue
			cleaned.append(all[i]);cleaned.append(all[i+1]);cleaned.append(all[i+2])
		empty_shape=ConcavePolygonShape3D.new();empty_shape.set_faces(cleaned)
		empty_shape.backface_collision=whole_shape.backface_collision
	collider.set_deferred("shape",empty_shape if held else whole_shape)

static func wear(visual:Node3D,role:String,worn:bool)->void:
	var skel:=visual.find_child("Skeleton3D",true,false) as Skeleton3D
	if not skel:return
	var hook:=skel.get_node_or_null("RackHat") as BoneAttachment3D
	if not hook:
		if not worn:return
		hook=BoneAttachment3D.new();hook.name="RackHat";hook.bone_name="HeadBone" if skel.find_bone("HeadBone")>=0 else HEAD;skel.add_child(hook)
		var hat:=MeshInstance3D.new();hat.mesh=GARMENT;hook.add_child(hat)
	if worn:
		var model:MeshInstance3D=hook.get_child(0)
		var fit:Array=FIT.get(role,FIT.bilbo)
		model.position=fit[0];model.scale=fit[1];model.rotation_degrees=Vector3(1,-22,-4)
	hook.visible=worn
