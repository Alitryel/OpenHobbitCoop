extends RefCounted

const Melee := preload("res://chapter_melee.gd")
const Arms := preload("res://party_arms/weapons.gd")
const Brother := preload("res://party_arms/brother_rig.gd")
const Balin := preload("res://party_arms/balin_rig.gd")
const GAITS := preload("res://ch01_actors/bilbo_gaits.json")
const PROPS := preload("res://ch01_actors/props.json")
## A controller for one original PC character scene. AnimationPlayer lives under
## the visual so its animation tracks stay relative to the imported skeleton.
var _visual: Node3D
var _rest_position := Vector3.ZERO
var _hanging := false
var _align_tween: Tween
var skeleton: Skeleton3D
var animation_player: AnimationPlayer
var active_clip := ""
var has_staff := false
var _grip: BoneAttachment3D
var _held_mesh: Node3D
var _prop_tracks := {}
var _neutral_grip := ""
var _was_airborne := false
var _prop_axis := Quaternion.IDENTITY
var _uses_bilbo_grip := false
var signature_role := ""
var blade_material: ShaderMaterial
var _threat := 0.
var _glow := 0.
var _sense_delay := 0.

func bind(visual: Node3D) -> bool:
	if not is_instance_valid(visual):
		return false
	if _visual==visual and is_instance_valid(skeleton):return true
	if is_instance_valid(_grip):unequip_staff()
	_visual=visual
	# A reused actor can outlive its previous motion controller (e.g. a staged
	# party portrait). The new controller takes sole ownership of its weapon.
	_grip=visual.find_child("StaffGrip",true,false) as BoneAttachment3D
	if _grip:unequip_staff()
	_rest_position=visual.position
	skeleton = visual.find_child("Skeleton3D", true, false) as Skeleton3D
	var players := visual.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return false
	animation_player = players[0]
	if not skeleton:
		var rigs := visual.find_children("*", "Skeleton3D", true, false)
		if not rigs.is_empty():
			skeleton = rigs[0]
	return skeleton != null

func play_clip(clip_name: String, loop := false, blend := 0.12) -> bool:
	if not is_instance_valid(animation_player) or not animation_player.has_animation(clip_name):
		return false
	var clip := animation_player.get_animation(clip_name)
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	active_clip = clip_name
	var hanging := clip_name in ["edge_idle", "edge_right", "edge_left"]
	if _hanging!=hanging:
		_hanging=hanging
		if _align_tween: _align_tween.kill()
		# The capsule stays outside the wall. Align the palms of the native rig with its lip.
		var offset := Vector3(0,-0.225,-0.2) if hanging else Vector3.ZERO
		_align_tween=_visual.create_tween()
		_align_tween.tween_property(_visual,"position",_rest_position+offset,0.12)
	animation_player.speed_scale=1.0
	animation_player.play(clip_name, blend)
	_update_grip(0.0)
	return true

func set_motion(speed: float, grounded := true, sneak := false) -> void:
	var state := "idle" if speed < 0.12 else ("walk" if speed < 2.65 else "run")
	var suffix := "_weapon" if has_staff else "_no_weapon"
	var clip_name := state + suffix
	if sneak:
		clip_name = "idle_sneak" if speed < 0.12 else "sneak" + suffix
	if not grounded:
		clip_name = "jump_begin" + suffix
		if _was_airborne and (active_clip == "fall" or not animation_player.is_playing()):
			clip_name = "fall"
	elif _was_airborne or (active_clip.begins_with("jump_end") and animation_player.is_playing()):
		clip_name = "jump_end" + suffix
	_was_airborne = not grounded
	if active_clip != clip_name:
		play_clip(clip_name, grounded and not clip_name.begins_with("jump_end"))
	if GAITS.data.has(clip_name):_match_stride(clip_name,speed)
	sync_grip()

func _match_stride(clip_name: String, speed: float) -> void:
	var nominal:=float(GAITS.data.get(clip_name,0.0))
	if nominal>0:
		animation_player.speed_scale=clampf(speed/nominal,0.0,4.0)

func traverse(clip_name: String, speed: float, elapsed := 0.0) -> void:
	if Arms.is_axe_clip(clip_name):
		Arms.attach_axe_animation(animation_player,skeleton)
		if active_clip!=clip_name:play_clip(clip_name,false,0.)
		animation_player.speed_scale=0.
		animation_player.seek(minf(elapsed,animation_player.current_animation_length),true)
		_update_grip(elapsed)
		return
	if clip_name=="pole_ready" and speed<0.12:clip_name="pole_ready_stand"
	if clip_name.begins_with("trudge_water"):
		var start_wading := .24 if active_clip.begins_with("idle_water") else .12
		if speed < start_wading:
			clip_name = clip_name.replace("trudge_water","idle_water")
	if Melee.TRACKS.data.has(clip_name):
		if active_clip!=clip_name:
			_bind_melee_root(clip_name)
			play_clip(clip_name,false,0.)
		var time:=elapsed*Melee.rate(clip_name)
		animation_player.speed_scale=0.
		animation_player.seek(minf(time,animation_player.current_animation_length),true)
		_update_grip(time)
		return
	var timed := clip_name in ["pole_plant","R2L_swing_start"] or clip_name.contains("_jump_strike")
	if active_clip!=clip_name:
		var loop := not timed and clip_name not in ["edge_pullup","death_water"]
		play_clip(clip_name,loop,0.045 if timed else 0.12)
	if clip_name.ends_with("_jump_strike"):
		animation_player.speed_scale=0
		animation_player.seek(minf(elapsed*4.,28.0/30.),true)
	elif timed and animation_player.is_playing():
		var time:=minf(elapsed,animation_player.current_animation_length)
		if absf(time-animation_player.current_animation_position)>.065:
			animation_player.seek(time,true)
	if GAITS.data.has(clip_name):
		_match_stride(clip_name,speed)
	sync_grip()

func _bind_melee_root(clip_name:String) -> void:
	# The shared locomotion GLB suppresses root travel. Restore the original
	# pelvis track in the Animation so the mixer and attached weapon agree.
	var clip:=animation_player.get_animation(clip_name)
	var base:=animation_player.get_node(animation_player.root_node)
	var path:=NodePath(str(base.get_path_to(skeleton))+":"+str(skeleton.get_bone_name(0)))
	if clip.has_meta("native_melee_root"):return
	clip.set_meta("native_melee_root",true)
	var track:=clip.find_track(path,Animation.TYPE_POSITION_3D)
	if track<0:
		track=clip.add_track(Animation.TYPE_POSITION_3D)
		clip.track_set_path(track,path)
	else:
		for i in range(clip.track_get_key_count(track)-1,-1,-1):
			clip.track_remove_key(track,i)
	var root:Array=Melee.TRACKS.data[clip_name].root
	for i in root.size():
		clip.position_track_insert_key(track,i/30.,Melee.vector(root[i]))

func sync_grip() -> void:
	if is_instance_valid(_grip) and is_instance_valid(animation_player):
		_update_grip(animation_player.current_animation_position if animation_player.is_playing() else 0.0)

func seek_clip(clip_name: String, normalized_time: float) -> bool:
	if active_clip != clip_name and not play_clip(clip_name, false, 0.0):
		return false
	if not is_instance_valid(animation_player):
		return false
	animation_player.pause()
	var t := animation_player.get_animation(clip_name).length * clampf(normalized_time, 0.0, 1.0)
	animation_player.seek(t, true)
	_update_grip(t)
	return true

func equip_staff() -> void:
	has_staff = true
	_equip("bilbo", "idle_weapon", "equipped_staff", "BilboCarriedStaff")

func equip_stone(hobbiton:=false) -> void:
	_equip("bilbo","combat_ready_stone_idle","res://ranged/hobbiton_throwing_stone.glb" if hobbiton else "res://ranged/throwing_stone.glb","BilboThrowingStoneHobbiton" if hobbiton else "BilboThrowingStone")
	has_staff=false

func equip_sting() -> void:
	has_staff = true
	_equip("bilbo","idle_weapon","equipped_sting","BilboSting")
	if not blade_material and _held_mesh:
		blade_material=Arms.install_glow(_held_mesh)

func equip_personal(role:String) -> void:
	if not Arms.MODELS.has(role):
		equip_sting()
		return
	if signature_role==role and is_instance_valid(_held_mesh):return
	_equip("bilbo","idle_weapon",Arms.MODELS[role],Arms.NODES[role])
	signature_role=role
	if role in ["dwarf","miller"]:
		Arms.attach_axe_animation(animation_player,skeleton)
	else:
		_prop_axis=Quaternion(Vector3.UP,PI/2.)
	_update_grip(0.)

func update_sting(level:Node3D,at:Vector3,dt:float) -> void:
	if not blade_material:return
	_sense_delay-=dt
	if _sense_delay<=0.:
		_sense_delay=.15
		var dist:float=level.sting_threat_distance(at) if is_instance_valid(level) and level.has_method("sting_threat_distance") else INF
		_threat=1.-smoothstep(4.,18.,dist)
	_glow=move_toward(_glow,_threat,dt*2.4)
	blade_material.set_shader_parameter("threat",_glow)

func role_strike_segment(clip:String,seconds:float) -> PackedVector3Array:
	if signature_role.is_empty() or not is_instance_valid(_held_mesh):return []
	traverse(clip,0.,seconds)
	if signature_role in ["dwarf","miller"]:return Arms.hit_segment(signature_role,_held_mesh.global_transform)
	var grip_world:=skeleton.global_transform*skeleton.get_bone_global_pose(_grip.bone_idx)
	return Arms.hit_segment(signature_role,grip_world*_held_mesh.transform)

func equip_wizard_staff() -> void:
	_equip("gandalf", "Idle", "wizard_staff", "GandalfCarriedStaff")

func equip_dwarf_axe() -> void:
	_equip("dwarf", "", "dwarf_axe", "DwarfAxe")

func unequip_staff() -> void:
	var balin:=_visual.get_node_or_null("BalinRig") as Balin if is_instance_valid(_visual) else null
	if balin:
		balin.axe=false
		if balin is Brother:balin.bow=null
	has_staff = false
	signature_role=""
	blade_material=null
	_threat=0.
	_glow=0.
	_sense_delay=0.
	if is_instance_valid(_grip):
		if _grip.get_parent():_grip.get_parent().remove_child(_grip)
		_grip.queue_free()
	_grip = null
	_held_mesh = null
	_prop_tracks = {}

func _equip(actor: String, neutral: String, source: String, title: String) -> void:
	if not skeleton: return
	if is_instance_valid(_held_mesh) and _held_mesh.name == title: return
	if is_instance_valid(_grip): unequip_staff()
	if actor=="bilbo": has_staff=true
	_prop_tracks = PROPS.data[actor]
	_neutral_grip = neutral
	_prop_axis = Quaternion(Vector3.UP,PI/2.0) if title=="BilboSting" else Quaternion.IDENTITY
	_uses_bilbo_grip = actor == "bilbo"
	_grip = BoneAttachment3D.new()
	_grip.name = "StaffGrip"
	skeleton.add_child(_grip)
	_held_mesh = load(source if source.begins_with("res://") else "res://ch01_actors/" + source + ".glb").instantiate()
	_held_mesh.name = title
	_grip.add_child(_held_mesh)
	_update_grip(animation_player.current_animation_position if animation_player.is_playing() else 0.0)

func _update_grip(seconds: float, sample_release:=false) -> void:
	var balin:=_visual.get_node_or_null("BalinRig") as Balin
	if balin:
		balin.axe=signature_role in ["dwarf","miller"]
		if balin is Brother and signature_role=="gardener" and is_instance_valid(_grip):
			balin.bow=_held_mesh
			balin.attach_grip(_grip,"LftHandBone")
			var climbing:=active_clip.begins_with("edge_") or active_clip.begins_with("rope_") or active_clip.contains("cliff") or active_clip.contains("ladder")
			_grip.visible=not climbing and active_clip not in ["carry_idle","carry_walk","drop"]
			balin.sample(active_clip if not active_clip.is_empty() else "idle_no_weapon",seconds)
			return
		if not active_clip.is_empty():balin.sample(active_clip,seconds)
	if not is_instance_valid(_grip):
		return
	var grip_clip := "pole_ready" if active_clip=="pole_ready_stand" else active_clip
	var stone:bool=is_instance_valid(_held_mesh) and str(_held_mesh.name).begins_with("BilboThrowingStone")
	var source: Dictionary = _prop_tracks.get(_neutral_grip,{}) if stone else _prop_tracks.get(grip_clip, _prop_tracks.get(_neutral_grip, {}))
	if balin and balin.axe:source=balin.axe_socket()
	var carrying := active_clip in ["carry_idle", "carry_walk", "drop"]
	var climbing := active_clip.begins_with("edge_") or active_clip.begins_with("rope_") or active_clip.contains("cliff") or active_clip.contains("ladder")
	var hands_occupied := _uses_bilbo_grip and (carrying or (climbing and not _prop_tracks.has(grip_clip)))
	_grip.visible = not source.is_empty() and not hands_occupied and not (stone and active_clip=="stone_attack" and seconds>=3./30.)
	if source.is_empty() or (not _grip.visible and not sample_release):
		return
	if balin:
		balin.attach_grip(_grip,source.bone if balin.axe else "RtHandBone")
	else:
		if _grip.bone_name != source.bone:_grip.bone_name = source.bone
		_grip.transform = skeleton.get_bone_global_pose(_grip.bone_idx)
	var at := clampf(seconds * 30.0, 0.0, source.keys.size() - 1)
	var a: Array = source.keys[floori(at)]
	var b: Array = source.keys[ceili(at)]
	var fraction := at - floorf(at)
	_held_mesh.position = Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),fraction)
	_held_mesh.quaternion = Quaternion(a[3],a[4],a[5],a[6]).normalized().slerp(Quaternion(b[3],b[4],b[5],b[6]).normalized(),fraction)*_prop_axis
	if balin and not balin.axe and source.bone=="Bilbo_Bone_Hand_R":
		# Bilbo has a separate palm joint below his wrist; Balin has one hand.
		# Preserve the palm twist that the PC staff and stone tracks use.
		var wrist:=skeleton.get_bone_global_pose(skeleton.find_bone("Bilbo_Bone_Arm_Wrist_R"))
		var palm:=skeleton.get_bone_global_pose(skeleton.find_bone(source.bone))
		_held_mesh.transform=wrist.affine_inverse()*palm*_held_mesh.transform

func get_pose_signature(bone_index: int) -> float:
	if skeleton == null or bone_index < 0 or bone_index >= skeleton.get_bone_count():
		return 0.0
	return skeleton.get_bone_pose_rotation(bone_index).angle_to(Quaternion.IDENTITY)

