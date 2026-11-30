extends SceneTree
## Build the local Balin animation library after importing the two original GLBs.
## Run with Godot --headless --path GodotPrototype --script <absolute path to this file>.
const BALIN = preload("res://ch01_actors/party_balin.glb")
const WARRIOR = preload("res://campaign/ch00/actors/wardwarf_bind.glb")
const DEST = "res://party_arms/balin_moves.res"
# Anatomical counterparts reflected to Balin's axe hand. Both PC skeletons use
# model-aligned bind axes. Sampling global orientations also collapses Bone_hip,
# which does not exist as a second pelvis in Balin's hierarchy.
const MIRROR = {
	"HipDummy":"Bone01","SpineBone":"Bone_spine1","ChestBone":"Bone_spine2",
	"NeckBone":"Bone_neck","HeadBone":"Bone_head","MouthBone":"MouthBone",
	"LBrowBone":"RBrowBone","RBrowBone":"LBrowBone",
	"LftThighBone":"Bone_Rthigh","LftShinBone":"Bone_Rshin","LftAnkleBone":"Bone_Rfoot","LftToeBone":"Bone_Rtoe","LftNodeBone":"Nub_Rfoot",
	"RtThighBone":"Bone_Lthigh","RtShinBone":"Bone_Lshin","RtAnkleBone":"Bone_Lfoot","RtToeBone":"Bone_Ltoe","RtNodeBone":"Nub_Lfoot",
	"LftCollarBone":"Bone_Rcollar","LftBicepBone":"Bone_Ruarm","LftFotArmBone":"Bone_Rlarm","LftHandBone":"Bone_Rhand",
	"LftFingerBone":"Bone_RtFinger","LftThumbBone":"Bone_RtThumb",
	"RtCollarBone":"Bone_Lcollar","RtBicepBone":"Bone_Luarm","RtForArmBone":"Bone_Llarm","RtHandBone":"Bone_Lhand",
	"RtFingerBone":"Bone_LtFinger","RtThumbBone":"Bone_LtThumb",
	"CapeBone1":"CapeBone1","CapeBone2":"CapeBone2","CapeBone3":"CapeBone3","BeardBone01":"BeardBone01","BeardBone02":"BeardBone02"
}
var rig:Skeleton3D
var player:AnimationPlayer
var source:Skeleton3D
var original:AnimationPlayer
func _initialize(): build.call_deferred()

func set_global_rotation(bone:int,rot:Quaternion):
	var parent:=rig.get_bone_parent(bone)
	var relative:=rot if parent<0 else rig.get_bone_global_pose(parent).basis.get_rotation_quaternion().inverse()*rot
	rig.set_bone_pose_rotation(bone,relative.normalized())

func turn(bone:int,rotation:Quaternion):
	set_global_rotation(bone,rotation*rig.get_bone_global_pose(bone).basis.get_rotation_quaternion())

func solve_leg(prefix:String,target:Transform3D):
	var thigh:=rig.find_bone(prefix+"ThighBone")
	var shin:=rig.find_bone(prefix+"ShinBone")
	var ankle:=rig.find_bone(prefix+"AnkleBone")
	var hip:=rig.get_bone_global_pose(thigh).origin
	var knee:=rig.get_bone_global_pose(shin).origin
	var foot:=rig.get_bone_global_pose(ankle).origin
	var upper:=knee.distance_to(hip)
	var lower:=foot.distance_to(knee)
	var axis:=hip.direction_to(target.origin)
	var distance:=clampf(hip.distance_to(target.origin),absf(upper-lower)+.001,upper+lower-.001)
	var knee_advance:=(upper*upper-lower*lower+distance*distance)/(2.*distance)
	var outward:=-.15 if prefix=="Lft" else .15
	var pole:=Vector3(outward,0,-1).slide(axis).normalized()
	var goal:=hip+axis*knee_advance+pole*sqrt(maxf(0.,upper*upper-knee_advance*knee_advance))
	turn(thigh,Quaternion(hip.direction_to(knee),hip.direction_to(goal)))
	knee=rig.get_bone_global_pose(shin).origin
	turn(shin,Quaternion(knee.direction_to(rig.get_bone_global_pose(ankle).origin),knee.direction_to(target.origin)))
	set_global_rotation(ankle,target.basis.get_rotation_quaternion())

func lower_stance(walking:bool):
	var left:=rig.get_bone_global_pose(rig.find_bone("LftAnkleBone"))
	var right:=rig.get_bone_global_pose(rig.find_bone("RtAnkleBone"))
	# Lower the pelvis by flexing the legs, retaining the native soles and stride.
	rig.set_bone_pose_position(0,rig.get_bone_pose_position(0)+Vector3(0,-.285,.060))
	turn(rig.find_bone("SpineBone"),Quaternion(Vector3.RIGHT,deg_to_rad(-12.)))
	turn(rig.find_bone("ChestBone"),Quaternion(Vector3.RIGHT,deg_to_rad(-4.)))
	turn(rig.find_bone("NeckBone"),Quaternion(Vector3.RIGHT,deg_to_rad(11.)))
	# Keep the cloak hanging behind the hips throughout the short stride.
	# Its original broad walking swing is appropriate at a much faster gait.
	var top:=rig.find_bone("CapeBone1")
	var mid:=rig.find_bone("CapeBone2")
	var end:=rig.find_bone("CapeBone3")
	var chest:=rig.get_bone_parent(top)
	var offset:=rig.get_bone_global_pose(chest).basis.inverse()*Vector3(0,0,.063)
	rig.set_bone_pose_position(top,rig.get_bone_pose_position(top)+offset)
	for pair in [[top,mid],[mid,end]]:
		var tangent:=rig.get_bone_global_pose(pair[1]).origin-rig.get_bone_global_pose(pair[0]).origin
		var hanging:=Vector3(clampf(tangent.x,-.075,.075),-.90,.51 if pair[0]==top else .32).normalized()
		turn(pair[0],Quaternion(tangent.normalized(),hanging))
	turn(rig.find_bone("RtBicepBone"),Quaternion(Vector3.BACK,deg_to_rad(13.)))
	if walking:
		left.origin.y=.14+(left.origin.y-.14)*.48
		right.origin.y=.14+(right.origin.y-.14)*.48
		left.origin.z*=.65;right.origin.z*=.65
	left.origin.x-=.025;right.origin.x+=.025
	solve_leg("Lft",left);solve_leg("Rt",right)

func mirror_warrior(frame:int):
	original.seek(frame/30.,true)
	for i in rig.get_bone_count():
		var other:=source.find_bone(MIRROR[str(rig.get_bone_name(i))])
		var q:=source.get_bone_global_pose(other).basis.get_rotation_quaternion()
		set_global_rotation(i,Quaternion(q.x,-q.y,-q.z,q.w))
	# Keep the visual centered on the actor/capsule. Match knee compression to
	# the two supporting feet rather than inheriting the taller warrior's hips.
	var floor_y:=INF
	for foot in ["LftAnkleBone","RtAnkleBone"]:
		floor_y=minf(floor_y,rig.get_bone_global_pose(rig.find_bone(foot)).origin.y)
	rig.set_bone_pose_position(0,rig.get_bone_pose_position(0)+Vector3.UP*(.139-floor_y))

func sample(clip:String,t:float):
	rig.reset_bone_poses()
	player.play(clip,0.);player.seek(t,true)

func bake(pose:String,start:int,end:int,crouch:bool)->Animation:
	var clip:=Animation.new()
	clip.length=(end-start)/30.
	clip.loop_mode=Animation.LOOP_LINEAR if crouch else Animation.LOOP_NONE
	var animation_root:=player.get_node(player.root_node)
	var prefix:=str(animation_root.get_path_to(rig))+":"
	for bone in rig.get_bone_count():
		var track:=clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track,NodePath(prefix+str(rig.get_bone_name(bone))))
	var hips:=clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(hips,NodePath(prefix+str(rig.get_bone_name(0))))
	var cape_track:=-1
	var cape:=rig.find_bone("CapeBone1")
	if crouch:
		cape_track=clip.add_track(Animation.TYPE_POSITION_3D)
		clip.track_set_path(cape_track,NodePath(prefix+"CapeBone1"))
	for frame in range(start,end+1):
		var t:=(frame-start)/30.
		if crouch:
			var guard:={}
			if pose=="Walk":
				sample("IdleWithAxe",t)
				for joint in ["RtCollarBone","RtBicepBone","RtForArmBone","RtHandBone","RtFingerBone","RtThumbBone"]:
					var bone:=rig.find_bone(joint);guard[bone]=rig.get_bone_pose_rotation(bone)
			sample(pose,t)
			for bone in guard:rig.set_bone_pose_rotation(bone,rig.get_bone_pose_rotation(bone).slerp(guard[bone],.92))
			lower_stance(pose=="Walk")
		else:
			sample("SwingAxe",0.)
			var opening:=PackedVector4Array()
			for i in rig.get_bone_count():
				var q:=rig.get_bone_pose_rotation(i)
				opening.append(Vector4(q.x,q.y,q.z,q.w))
			var opening_hip:=rig.get_bone_pose_position(0)
			mirror_warrior(frame)
			var mix_weight:=smoothstep(0.,5.,frame)*(1.-smoothstep(60.,74.,frame))
			if mix_weight<1.:
				for i in rig.get_bone_count():
					var a:=opening[i]
					rig.set_bone_pose_rotation(i,Quaternion(a.x,a.y,a.z,a.w).slerp(rig.get_bone_pose_rotation(i),mix_weight))
				rig.set_bone_pose_position(0,opening_hip.lerp(rig.get_bone_pose_position(0),mix_weight))
		for i in rig.get_bone_count():clip.rotation_track_insert_key(i,t,rig.get_bone_pose_rotation(i))
		clip.position_track_insert_key(hips,t,rig.get_bone_pose_position(0))
		if crouch:clip.position_track_insert_key(cape_track,t,rig.get_bone_pose_position(cape))
	return clip

func build():
	var native:Node3D=BALIN.instantiate()
	var warrior:Node3D=WARRIOR.instantiate()
	root.add_child(native);root.add_child(warrior)
	rig=native.find_child("Skeleton3D",true,false);player=native.find_child("AnimationPlayer",true,false)
	source=warrior.find_child("Skeleton3D",true,false);original=warrior.find_child("AnimationPlayer",true,false)
	original.play("Attack",0.)
	var library:=AnimationLibrary.new()
	for row in [["Crouch","IdleWithAxe"],["CrouchUnarmed","StandIdle3"],["CrouchWalk","Walk"]]:
		var duration:=player.get_animation(row[1]).length
		library.add_animation(row[0],bake(row[1],0,roundi(duration*30.),true))
	library.add_animation("Crosscut",bake("Attack",0,25,false))
	library.add_animation("Overhead",bake("Attack",25,74,false))
	var error:=ResourceSaver.save(library,DEST)
	print("Balin animation library ",library.get_animation_list()," ",error_string(error))
	quit(error)
