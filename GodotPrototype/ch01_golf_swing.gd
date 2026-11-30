extends SkeletonModifier3D
const ArmReach := preload("res://party_arms/arm_reach.gd")
const WOOD:=preload("res://ch01_world/textures/butterchurnwood_d.png")
const CONTACT:=.43
const END:=.94
var actor:Node3D
var ball:=Vector3.ZERO
var direction:=Vector3.FORWARD
var outward:=Vector3.RIGHT
var kind:=0
var power:=.5
var elapsed:=-1.
var club:=Node3D.new()
var heads:Array[MeshInstance3D]=[]
var club_head:=Vector3.ZERO
var handle_center:=Vector3.ZERO

func material(c:Color,metal:=0.,texture:Texture2D=null)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new();mat.albedo_color=c;mat.metallic=metal;mat.roughness=.52;mat.albedo_texture=texture;return mat
func part(mesh:Mesh,mat:Material,p:Vector3)->MeshInstance3D:
	var obj:=MeshInstance3D.new();obj.mesh=mesh;obj.material_override=mat;obj.position=p;club.add_child(obj);return obj
func cane(height:float,lo:float,hi:float,at:float,mat:Material):
	var rod:=CylinderMesh.new();rod.height=height;rod.bottom_radius=lo;rod.top_radius=hi;rod.radial_segments=10;rod.rings=0
	part(rod,mat,Vector3.UP*at)
func _ready():
	club.name="GreenfieldsClub";add_child(club);club.top_level=true
	cane(.87,.013,.020,.46,material(Color("ba8a50"),0.,WOOD))
	cane(.21,.021,.024,.81,material(Color("503223")))
	var wood:=SphereMesh.new();wood.radius=.105;wood.height=.125;wood.radial_segments=16;wood.rings=7
	var head:=part(wood,material(Color("744b28"),0.,WOOD),Vector3.ZERO);head.scale=Vector3(1.35,1.,.9);heads.append(head)
	for i in 2:
		var blade:=BoxMesh.new();blade.size=Vector3(.20,.09 if i==0 else .067,.052 if i==0 else .075)
		head=part(blade,material(Color("969383") if i==0 else Color("aa8647"),.52),Vector3.ZERO)
		head.rotation.x=-.52 if i==0 else 0.;heads.append(head)

func swing_angle()->float:
	if elapsed<0.:return -.045
	var back:float=(.50 if kind==2 else 1.55)*(.40+.60*power)
	var follow:float=(.43 if kind==2 else 1.43)*(.50+.50*power)
	if elapsed<.28:return lerpf(-.045,-back,smoothstep(0.,.28,elapsed))
	if elapsed<CONTACT:return lerpf(-back,0.,pow(clampf((elapsed-.28)/(CONTACT-.28),0.,1.),1.55))
	return lerpf(0.,follow,1.-pow(1.-clampf((elapsed-CONTACT)/(END-CONTACT),0.,1.),2.4))

func _process_modification():
	if not is_instance_valid(actor) or not is_instance_valid(club) or not club.is_inside_tree():return
	var rig:=get_skeleton()
	var axis:=direction.cross(Vector3.UP).normalized()
	var height:=1.38 if actor.get("companion") in ["dwarf","gardener","miller"] else 1.0
	var hip:=ball+outward*.47+Vector3.UP*1.13
	var ang:=swing_angle()
	var grip:=hip+(ball+outward*.24+Vector3.UP*.72*height-hip).rotated(axis,ang)
	handle_center=grip
	club_head=hip+(ball-hip).rotated(axis,ang)
	var shaft:=club_head.direction_to(grip)
	var x:=direction.slide(shaft).normalized()
	var handle_scale:=club_head.distance_to(grip)/Vector2(.24,.72).length()
	club.global_transform=Transform3D(Basis(x,shaft*handle_scale,x.cross(shaft)),club_head)
	for i in heads.size():heads[i].visible=i==kind
	var spine:=rig.find_bone("Bilbo_Bone_Spine_Bottom")
	if spine>=0:
		var rest:=rig.get_bone_rest(spine).basis.get_rotation_quaternion()
		rig.set_bone_pose_rotation(spine,rest*Quaternion.from_euler(Vector3(.13,-ang*.28,ang*.07)))
	ArmReach.pose(rig,"L",grip+shaft*.045,outward-direction*.72)
	ArmReach.pose(rig,"R",grip-shaft*.045,outward+direction*.72)

func fit_balin_hands(rig:Skeleton3D)->void:
	if not club.is_inside_tree():return
	# Keep the striking head on its physical path and the shaft at its actual
	# length. During the follow-through the handle can swivel towards Balin's
	# shoulders, so the far hand is not pulled out of its socket.
	var length:=club_head.distance_to(handle_center)
	for i in 6:
		var along:=club_head.direction_to(handle_center)
		for side in ["L","R"]:
			var upper:=rig.find_bone("LftBicepBone" if side=="L" else "RtBicepBone")
			var elbow:=rig.find_bone("LftFotArmBone" if side=="L" else "RtForArmBone")
			var wrist:=rig.find_bone("LftHandBone" if side=="L" else "RtHandBone")
			var shoulder:=rig.to_global(rig.get_bone_global_pose(upper).origin)
			var forearm:=rig.to_global(rig.get_bone_global_pose(elbow).origin)
			var hand:=rig.to_global(rig.get_bone_global_pose(wrist).origin)
			var reach:=shoulder.distance_to(forearm)+forearm.distance_to(hand)-.005
			var offset:=along*(.045 if side=="L" else -.045)
			handle_center=shoulder+(handle_center+offset-shoulder).limit_length(reach)-offset
		handle_center=club_head+club_head.direction_to(handle_center)*length
	var shaft:=club_head.direction_to(handle_center)
	var x:=direction.slide(shaft).normalized()
	club.global_transform=Transform3D(Basis(x,shaft*(length/Vector2(.24,.72).length()),x.cross(shaft)),club_head)
	ArmReach.pose(rig,"L",handle_center+shaft*.045,outward-direction*.72,true)
	ArmReach.pose(rig,"R",handle_center-shaft*.045,outward+direction*.72,true)
