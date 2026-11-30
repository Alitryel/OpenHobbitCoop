extends Node3D
## Balin keeps his original skin, proportions and weapon hand. The gameplay
## rig still owns the action timeline, traversal and cinematic blocking.
const SCENE := preload("res://ch01_actors/party_balin.glb")
const AXE_PROPS := preload("res://ch01_actors/props.json")
const Arms := preload("res://party_arms/weapons.gd")
const AXE_SWING := Arms.AXE_SWING
const PAIRS := {
	"HipDummy":"Bilbo_Dummy_Root","SpineBone":"Bilbo_Bone_Spine_Middle","ChestBone":"Bilbo_Bone_Spine_Top",
	"NeckBone":"Bilbo_Bone_Neck","HeadBone":"Bilbo_Bone_Head","MouthBone":"face_jaw",
	"RBrowBone":"face_brow_right_root","LBrowBone":"face_brow_left_root",
	"CapeBone1":"Bilbo_Bone_Cape_Top","CapeBone2":"Bilbo_Bone_Cape_MidTop","CapeBone3":"Bilbo_Bone_Cape_Bottom",
	"LftThighBone":"Bilbo_Bone_Leg_Thigh_L","LftShinBone":"Bilbo_Bone_Leg_Shin_L",
	"LftAnkleBone":"Bilbo_Bone_Leg_Foot_L","LftToeBone":"Bilbo_Bone_Leg_Toe_L","LftNodeBone":"Bilbo_Bone_Leg_ToeTip_L",
	"RtThighBone":"Bilbo_Bone_Leg_Thigh_R","RtShinBone":"Bilbo_Bone_Leg_Shin_R",
	"RtAnkleBone":"Bilbo_Bone_Leg_Foot_R","RtToeBone":"Bilbo_Bone_Leg_Toe_R","RtNodeBone":"Bilbo_Bone_Leg_ToeTip_R",
	"LftCollarBone":"Bilbo_Bone_Arm_Clav_L","LftBicepBone":"Bilbo_Bone_Arm_Upper_L","LftFotArmBone":"Bilbo_Bone_Arm_Lower_L",
	"LftHandBone":"Bilbo_Bone_Arm_Wrist_L","LftFingerBone":"Bilbo_Bone_Fingers_Base_L","LftThumbBone":"Bilbo_Bone_Thumb_Base_L",
	"RtCollarBone":"Bilbo_Bone_Arm_Clav_R","RtBicepBone":"Bilbo_Bone_Arm_Upper_R","RtForArmBone":"Bilbo_Bone_Arm_Lower_R",
	"RtHandBone":"Bilbo_Bone_Arm_Wrist_R","RtFingerBone":"Bilbo_Bone_Fingers_Base_R","RtThumbBone":"Bilbo_Bone_Thumb_Base_R"
}
var model:Node3D
var rig:Skeleton3D
var animator:AnimationPlayer
var driver:Skeleton3D
var clock:AnimationPlayer
var native_clip:=""
var crouch_blend:=0.
var previous_pose:Array[Quaternion]=[]
var previous_hip:=Vector3.ZERO
var previous_cape:=Vector3.ZERO
const CROUCH_EASE:=.16
var axe:=false
var source_ids:=PackedInt32Array()
var rest_alignment:Array[Quaternion]=[]
var global_orientations:Array[Quaternion]=[]
var activity_modifier:SkeletonModifier3D

func original_scene()->PackedScene:
	return SCENE

func install(visual:Node3D)->void:
	driver=visual.find_child("Skeleton3D",true,false) as Skeleton3D
	clock=visual.find_child("AnimationPlayer",true,false) as AnimationPlayer
	model=original_scene().instantiate()
	model.name="Balin"
	add_child(model)
	rig=model.find_child("Skeleton3D",true,false) as Skeleton3D
	animator=model.find_child("AnimationPlayer",true,false) as AnimationPlayer
	animator.add_animation_library("moves",Arms.BALIN_MOVES)
	animator.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	process_priority=100
	for i in rig.get_bone_count():
		var source:=driver.find_bone(PAIRS.get(str(rig.get_bone_name(i)),""))
		source_ids.append(source)
		var bind_basis:=rig.get_bone_global_rest(i).basis.get_rotation_quaternion()
		var source_basis:=driver.get_bone_global_rest(source).basis.get_rotation_quaternion() if source>=0 else Quaternion.IDENTITY
		rest_alignment.append(source_basis.inverse()*bind_basis)
		global_orientations.append(Quaternion.IDENTITY)
	driver.child_entered_tree.connect(_check_modifier)
	driver.child_exiting_tree.connect(_remove_modifier)
	for child in driver.get_children():_check_modifier(child)
	sample("idle_no_weapon",0.)

func _check_modifier(node:Node)->void:
	if node is SkeletonModifier3D and node.get_script():
		var filename:String=node.get_script().resource_path.get_file()
		if filename in ["ch01_golf_swing.gd","ch01_pony_pose.gd"]:
			activity_modifier=node
			node.modification_processed.connect(_sample_activity)

func _remove_modifier(node:Node)->void:
	if node==activity_modifier:
		node.modification_processed.disconnect(_sample_activity)
		activity_modifier=null

func _sample_activity()->void:
	# Godot restores the driver bones after applying a SkeletonModifier3D.
	# Read the final grip and riding pose while the modification is active.
	if is_visible_in_tree():
		_follow_driver()
		if activity_modifier.has_method("fit_balin_hands"):activity_modifier.fit_balin_hands(rig)

func release()->void:
	var grip:=rig.get_node_or_null("StaffGrip") as BoneAttachment3D
	if grip:
		grip.reparent(driver,false)
		grip.bone_name="Bilbo_Bone_Arm_Wrist_R"
	get_parent().remove_child(self)
	queue_free()

func _process(dt:float)->void:
	crouch_blend=maxf(0.,crouch_blend-dt)
	if not is_visible_in_tree() or not clock:return
	var clip:=str(clock.assigned_animation)
	if not clip.is_empty():sample(clip,clock.current_animation_position)

func _authored(clip:String)->String:
	# A club swing overrides the driver's locomotion bones after animation.
	# Its stance is part of the interaction and must reach Balin too.
	if is_instance_valid(activity_modifier):return ""
	match clip:
		AXE_SWING:return "SwingAxe"
		Arms.AXE_FOLLOW:return "moves/Crosscut"
		Arms.AXE_FINISH:return "moves/Overhead"
		"idle_sneak": return "moves/Crouch" if axe else "moves/CrouchUnarmed"
		"sneak_weapon","sneak_no_weapon":return "moves/CrouchWalk"
		"idle_weapon","idle_no_weapon":return "IdleWithAxe" if axe else "StandIdle3"
		"walk_weapon","walk_no_weapon":return "Walk"
		"run_weapon","run_no_weapon":return "Run"
	return ""

func sample(clip:String,seconds:float)->void:
	var original:=_authored(clip)
	if original.is_empty():
		crouch_blend=0.
		if not native_clip.is_empty():
			animator.stop()
			rig.reset_bone_poses()
		native_clip=""
		if not is_instance_valid(activity_modifier):_follow_driver()
		return
	if native_clip!=original:
		var low:=native_clip.begins_with("moves/Crouch") or original.begins_with("moves/Crouch")
		crouch_blend=CROUCH_EASE if low and not native_clip.is_empty() and not Arms.is_axe_clip(clip) else 0.
		if crouch_blend>0.:
			previous_pose.clear()
			for i in rig.get_bone_count():previous_pose.append(rig.get_bone_pose_rotation(i))
			previous_hip=rig.get_bone_pose_position(0)
			previous_cape=rig.get_bone_pose_position(rig.find_bone("CapeBone1"))
		rig.reset_bone_poses()
		animator.play(original,0.)
		native_clip=original
	var duration:=animator.get_animation(original).length
	var time:=seconds
	var looping:=original in ["Walk","Run","StandIdle3","IdleWithAxe"] or original.begins_with("moves/Crouch")
	if looping and clock.has_animation(clip):
		time=seconds*duration/maxf(.001,clock.get_animation(clip).length)
	if looping:
		time=fposmod(time,duration)
	animator.seek(clampf(time,0.,duration),true)
	if crouch_blend>0.:
		var amount:=1.-smoothstep(0.,CROUCH_EASE,crouch_blend)
		for i in previous_pose.size():rig.set_bone_pose_rotation(i,previous_pose[i].slerp(rig.get_bone_pose_rotation(i),amount))
		rig.set_bone_pose_position(0,previous_hip.lerp(rig.get_bone_pose_position(0),amount))
		var cape:=rig.find_bone("CapeBone1")
		rig.set_bone_pose_position(cape,previous_cape.lerp(rig.get_bone_pose_position(cape),amount))

func _follow_driver()->void:
	# Copy rotations in global rest space. Local offsets remain Balin's own,
	# including his longer limbs, broad shoulders and articulated beard.
	for i in source_ids.size():
		var source:=source_ids[i]
		var parent:=rig.get_bone_parent(i)
		var parent_rot:=global_orientations[parent] if parent>=0 else Quaternion.IDENTITY
		if source>=0:
			var orientation:=driver.get_bone_global_pose(source).basis.get_rotation_quaternion()*rest_alignment[i]
			rig.set_bone_pose_rotation(i,(parent_rot.inverse()*orientation).normalized())
			global_orientations[i]=orientation
		else:
			global_orientations[i]=parent_rot*rig.get_bone_pose_rotation(i)
	var src:=source_ids[0]
	if src>=0:
		# Scale pelvis compression to the original hip height; the motion's
		# horizontal displacement and cinematic marks are already world metres.
		var offset:=driver.get_bone_global_pose(src).origin-driver.get_bone_global_rest(src).origin
		offset.y*=rig.get_bone_global_rest(0).origin.y/maxf(.01,driver.get_bone_global_rest(src).origin.y)
		rig.set_bone_pose_position(0,rig.get_bone_rest(0).origin+offset)

func attach_grip(grip:BoneAttachment3D, bone:String)->void:
	if grip.get_parent()!=rig:grip.reparent(rig,false)
	if grip.bone_name!=bone:grip.bone_name=bone
	if grip.bone_idx>=0:grip.transform=rig.get_bone_global_pose(grip.bone_idx)

func axe_socket()->Dictionary:
	var source:Dictionary=AXE_PROPS.data.dwarf
	if native_clip in ["moves/Crosscut","moves/Overhead"]:return source.SwingAxe
	return source.get(native_clip,source.IdleWithAxe)

