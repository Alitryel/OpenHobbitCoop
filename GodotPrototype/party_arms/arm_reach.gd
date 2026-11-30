extends RefCounted

static func _turn(rig:Skeleton3D,b:int,child:int,target:Vector3):
	var pose:=rig.get_bone_global_pose(b)
	var span:Vector3=rig.get_bone_global_pose(child).origin-pose.origin
	var desired:=target-pose.origin
	if span.length_squared()<.00001 or desired.length_squared()<.00001:return
	var rot:=Basis(Quaternion(span.normalized(),desired.normalized()))*pose.basis.orthonormalized()
	var parent:=rig.get_bone_global_pose(rig.get_bone_parent(b)).basis.orthonormalized()
	rig.set_bone_pose_rotation(b,(parent.inverse()*rot).get_rotation_quaternion())
static func pose(rig:Skeleton3D,side:String,goal:Vector3,elbow_out:Vector3,dwarf:=false):
	var a:=rig.find_bone("Bilbo_Bone_Arm_Upper_"+side);var b:=rig.find_bone("Bilbo_Bone_Arm_Lower_"+side);var c:=rig.find_bone("Bilbo_Bone_Arm_Wrist_"+side)
	if dwarf:
		a=rig.find_bone("LftBicepBone" if side=="L" else "RtBicepBone")
		b=rig.find_bone("LftFotArmBone" if side=="L" else "RtForArmBone")
		c=rig.find_bone("LftHandBone" if side=="L" else "RtHandBone")
	if a<0 or b<0 or c<0:return
	var origin:=rig.get_bone_global_pose(a).origin;var elbow:=rig.get_bone_global_pose(b).origin;var end:=rig.get_bone_global_pose(c).origin
	var l:=origin.distance_to(elbow);var h:=elbow.distance_to(end)
	var goal_local:=rig.to_local(goal)
	if dwarf and origin.distance_to(goal_local)>l+h:
		# Balin can reach across his beard with his shoulder as well as his elbow.
		var collar:=rig.get_bone_parent(a)
		var base:=rig.get_bone_global_pose(collar).origin
		var span:=base.distance_to(origin)
		var distance:=maxf(.001,base.distance_to(goal_local))
		var toward:=base.direction_to(goal_local)
		var across:=(origin-base).slide(toward).normalized()
		var advance:=clampf((span*span+distance*distance-(l+h)*(l+h))/(2.*distance),-span,span)
		_turn(rig,collar,a,base+toward*advance+across*sqrt(maxf(0.,span*span-advance*advance)))
		origin=rig.get_bone_global_pose(a).origin
	var line:=origin.direction_to(goal_local)
	var reach:=clampf(origin.distance_to(goal_local),absf(l-h)+.001,maxf(absf(l-h)+.001,l+h-.001))
	var along:float=(l*l-h*h+reach*reach)/(2.*reach)
	var bend:Vector3=(rig.global_basis.inverse()*elbow_out).slide(line).normalized()
	_turn(rig,a,b,origin+line*along+bend*sqrt(maxf(0.,l*l-along*along)))
	_turn(rig,b,c,goal_local)

