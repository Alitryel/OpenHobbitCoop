extends "res://party_arms/balin_rig.gd"

const KILI := preload("res://campaign/ch02a_data/actors/char_kili_bind.glb")
const FILI := preload("res://campaign/ch02a_data/actors/char_fili_bind.glb")
const ArmReach := preload("res://party_arms/arm_reach.gd")
const Bow := preload("res://party_arms/field_bow.gd")
static var shared_dwarf_clips:AnimationLibrary
var role:String
var bow:Bow
var aim_pitch:=0.

func original_scene()->PackedScene:
	return KILI if role=="gardener" else FILI

func install(visual:Node3D)->void:
	super.install(visual)
	model.name="Kili" if role=="gardener" else "Fili"
	# The three PC actors have identical joint names, bind matrices and animation paths.
	# Each brother keeps his own mesh and skin. Use the complete shared dwarf bank.
	if not shared_dwarf_clips:
		var actor:=SCENE.instantiate()
		var library_player:=actor.find_child("AnimationPlayer",true,false) as AnimationPlayer
		shared_dwarf_clips=library_player.get_animation_library("")
		actor.free()
	animator.remove_animation_library("")
	animator.add_animation_library("",shared_dwarf_clips)
	native_clip=""
	sample("idle_no_weapon",0.)

func _authored(clip:String)->String:
	if is_instance_valid(bow) and clip in ["stone_attack","idle_weapon","idle_no_weapon"]:return "IdleWithAxe"
	return super._authored(clip)

func sample(clip:String,seconds:float)->void:
	super.sample(clip,seconds)
	if not is_instance_valid(bow) or not is_instance_valid(bow.get_parent()):return
	var shot:=clip=="stone_attack"
	var lift:=smoothstep(0.,.20,seconds)*(1.-smoothstep(.53,.73,seconds)) if shot else 0.
	var pull:=smoothstep(.13,Bow.RELEASE,seconds) if shot else 0.
	if lift>0.:
		var hip:=rig.find_bone("SpineBone")
		rig.set_bone_pose_rotation(hip,Quaternion(Vector3.UP,-.83*lift)*rig.get_bone_pose_rotation(hip))
		var head:=rig.find_bone("HeadBone")
		rig.set_bone_pose_rotation(head,rig.get_bone_pose_rotation(head)*Quaternion(Vector3.UP,.64*lift))
	var torso:=rig.get_bone_global_pose(rig.find_bone("ChestBone")).origin
	var left:=rig.get_bone_global_pose(rig.find_bone("LftHandBone")).origin
	var hold:=torso+Vector3(.17,.33,-.65).rotated(Vector3.RIGHT,aim_pitch)
	if lift>0.:
		var grip:=left.lerp(hold,lift)
		ArmReach.pose(rig,"L",rig.to_global(grip),rig.global_basis*Vector3(-1.,-.7,-.1),true)
		left=rig.get_bone_global_pose(rig.find_bone("LftHandBone")).origin
		var forward:=Vector3.FORWARD.rotated(Vector3.RIGHT,aim_pitch)
		var right:=left-forward*lerpf(.22,.58,pull)+Vector3(.19,.035,-.025)
		if seconds>Bow.RELEASE:right+=Vector3(.06,.018,.075)*smoothstep(Bow.RELEASE,.54,seconds)
		var hand:=rig.get_bone_global_pose(rig.find_bone("RtHandBone")).origin
		ArmReach.pose(rig,"R",rig.to_global(hand.lerp(right,lift)),rig.global_basis*Vector3(.9,.08,.56),true)
	var grip_node:=bow.get_parent() as Node3D
	if not bow.is_inside_tree() or not grip_node:return
	var axes:=Basis(Vector3.FORWARD,lerpf(-.78,.11,lift)).rotated(Vector3.RIGHT,aim_pitch*lift)
	# The PC hand joint sits behind the palm. Put the stave inside the curled fingers.
	var left_palm:=left.lerp(rig.get_bone_global_pose(rig.find_bone("LftFingerBone")).origin,.56)
	var transform_in_rig:=Transform3D(axes,left_palm)
	bow.global_transform=rig.global_transform*transform_in_rig
	var fingers:=rig.get_bone_global_pose(rig.find_bone("RtHandBone")).origin
	fingers=fingers.lerp(rig.get_bone_global_pose(rig.find_bone("RtFingerBone")).origin,.52)
	var nock:=transform_in_rig.affine_inverse()*fingers
	bow.draw(nock,shot and seconds<Bow.RELEASE,lift)

