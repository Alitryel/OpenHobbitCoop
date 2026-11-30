extends SkeletonModifier3D
## The original pack ponies have four grazing clips. The mounted walk and trot use
## their original joints. Diagonal pairs share a beat at the trot.
var horse := true
var stride := 0.0
var speed := 0.0
var in_air := 0.0
var bones := {}
var rider:Node3D

func _bone(rig:Skeleton3D, joint:String)->int:
	if not bones.has(joint):bones[joint]=rig.find_bone(joint)
	return bones[joint]

func _rotate(rig:Skeleton3D,joint:String,x:float,y:=0.,z:=0.)->void:
	var i:=_bone(rig,joint)
	if i>=0:rig.set_bone_pose_rotation(i,rig.get_bone_rest(i).basis.get_rotation_quaternion()*Quaternion.from_euler(Vector3(x,y,z)))

func _point(rig:Skeleton3D,joint:String,child:String,goal:Vector3)->void:
	var i:=_bone(rig,joint);var end:=_bone(rig,child)
	if i<0 or end<0:return
	var pose:=rig.get_bone_global_pose(i)
	var axis:=(rig.get_bone_global_pose(end).origin-pose.origin).normalized()
	var target:=(rig.global_basis.inverse()*rider.global_basis*goal).normalized()
	var turn:=Basis(Quaternion(axis,target))*pose.basis.orthonormalized()
	var parent:=rig.get_bone_global_pose(rig.get_bone_parent(i)).basis.orthonormalized()
	rig.set_bone_pose_rotation(i,(parent.inverse()*turn).get_rotation_quaternion())

func _process_modification()->void:
	var rig:=get_skeleton()
	if not rig:return
	var amount:=clampf(speed/4.,0.,1.)
	var lift:=amount*sin(stride*2.)
	if not horse:
		if not is_instance_valid(rider):return
		_rotate(rig,"Bilbo_Bone_Spine_Bottom",-.09+.04*lift-.18*in_air)
		for side:String in ["L","R"]:
			var x:float=-1. if side=="L" else 1.
			_point(rig,"Bilbo_Bone_Leg_Thigh_"+side,"Bilbo_Bone_Leg_Shin_"+side,Vector3(.86*x,-.30,-.42))
			_point(rig,"Bilbo_Bone_Leg_Shin_"+side,"Bilbo_Bone_Leg_Foot_"+side,Vector3(.36*x,-.89,.23))
			_point(rig,"Bilbo_Bone_Arm_Upper_"+side,"Bilbo_Bone_Arm_Lower_"+side,Vector3(.32*x,-.8,-.38))
			_point(rig,"Bilbo_Bone_Arm_Lower_"+side,"Bilbo_Bone_Arm_Wrist_"+side,Vector3(-.28*x,.08,-.92))
		return
	var trot:=smoothstep(3.1,5.5,speed)
	var gallop:=smoothstep(6.0,8.4,speed)
	for side in ["L","R"]:
		var half:=0. if side=="L" else lerpf(PI,.88,gallop)
		var front:=stride+half
		var rear:=stride+half+lerpf(lerpf(PI*.54,PI,trot),2.55,gallop)
		_rotate(rig,"Bone_"+side+"FrontULeg",lerpf(sin(front)*amount*(.56+.24*gallop),.77,in_air))
		_rotate(rig,"Bone_"+side+"FrontLLeg",lerpf(-maxf(0.,cos(front))*amount*.82,-1.08,in_air))
		_rotate(rig,"Bone_"+side+"FrontHoof",maxf(0.,cos(front))*amount*.31)
		_rotate(rig,"Bone_"+side+"RearCalf",lerpf(sin(rear)*amount*(.53+.23*gallop),-.47,in_air))
		_rotate(rig,"Bone_"+side+"RearULeg",maxf(0.,cos(rear))*amount*.49)
		_rotate(rig,"Bone_"+side+"RearLLeg",lerpf(-maxf(0.,cos(rear))*amount*.85,-.55,in_air))
	_rotate(rig,"Bone_Neck",.16+.064*lift)
	_rotate(rig,"Bone_Head",-.08+.04*lift)
	_rotate(rig,"Bone_UTail",-.04,amount*.08*sin(stride))
	_rotate(rig,"Bone_Pan",amount*.10*cos(stride))
	_rotate(rig,"Bone_Pot01",amount*.075*cos(stride+.5))
