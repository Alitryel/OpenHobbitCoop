extends Node

func _ready() -> void:
	var instance = load("res://main.tscn").instantiate()
	add_child(instance)
	await get_tree().process_frame
	print("SMOKE_PLAYER=", instance.players.has(1))
	print("SMOKE_ENEMY=", is_instance_valid(instance._enemy))
	print("SMOKE_MOD=", instance._loaded_mod_names.has("Hobbiton Garden Sample"))
	print("SMOKE_LEGACY=", instance.get_node_or_null("LegacyAppleTree") != null)
	print("SMOKE_LEGACY_PROP=", instance.get_node_or_null("LegacyStonepile") != null)
	print("SMOKE_APPLE_ORCHARD_BLOCK=", instance._legacy_block_instances.size() == 3)
	var imported_well = instance.get_node_or_null("PaulsWellThatEndsWell")
	print("SMOKE_WELL_UPRIGHT=", imported_well != null and absf(imported_well.rotation.x) < 0.01 and absf(imported_well.position.y) < 0.01)
	var local_player = instance.players[1]
	print("SMOKE_BILBO_ORIGINAL=", local_player.get_node_or_null("BilboOriginalMesh") != null)
	print("SMOKE_BAG_END=", instance._bag_end_ready and instance.get_node_or_null("BagEndInterior") != null)
	print("SMOKE_ORIGINAL_GANDALF=", instance.get_node_or_null("Gandalf") != null)
	print("SMOKE_ORIGINAL_CHEST=", instance.get_node_or_null("StaffChest") != null)
	print("SMOKE_ORIGINAL_STICK=", instance.get_node_or_null("WalkingStick") != null)
	var animation_clips: Dictionary = instance._opening_animation_source.get("clips", {})
	print("SMOKE_OPENING_ANIMATION_SOURCE=", animation_clips.get("intro_gandalf", {}).get("frames", 0) == 865 and animation_clips.get("intro_bilbo", {}).get("frames", 0) == 857 and animation_clips.get("stick_gandalf", {}).get("frames", 0) == 210)
	print("SMOKE_ROOT_TRACKS=", instance._intro_gandalf_root_track.size() == 865 and instance._intro_bilbo_root_track.size() == 857 and instance._stick_gandalf_root_track.size() == 210)
	var skeleton_clips: Dictionary = instance._opening_skeleton_source.get("clips", {})
	print("SMOKE_SKELETON_SOURCE=", skeleton_clips.get("intro_gandalf", {}).get("num_joints", 0) == 74 and skeleton_clips.get("intro_bilbo", {}).get("num_joints", 0) == 81 and skeleton_clips.get("stick_gandalf", {}).get("num_joints", 0) == 74)
	instance._begin_intro_sequence()
	print("SMOKE_INTRO_OBJECTIVE=", instance._objective.text == "Задача: взять посох из сундука")
	print("SMOKE_GANDALF_SKELETON=", instance._gandalf_skeleton_animator != null and instance._gandalf_skeleton_animator.skeleton != null and instance._gandalf_skeleton_animator.skeleton.get_bone_count() == 74)
	print("SMOKE_BILBO_SKELETON=", instance._bilbo_skeleton_animator != null and instance._bilbo_skeleton_animator.skeleton != null and instance._bilbo_skeleton_animator.skeleton.get_bone_count() == 81)
	print("SMOKE_INTRO_CAMERA_SOURCE=", instance._intro_camera_path.size() == 857 and instance._intro_camera.global_position.z < 25.0)
	var intro_player: Node3D = instance.players[1]
	var intro_start_distance := Vector2(instance._gandalf.global_position.x - intro_player.global_position.x, instance._gandalf.global_position.z - intro_player.global_position.z).length()
	instance._intro_elapsed = 1.5
	instance._intro_total_elapsed = 1.5
	instance._update_intro_gandalf(0.0)
	instance._update_intro_bilbo_root()
	var intro_mid_distance := Vector2(instance._gandalf.global_position.x - intro_player.global_position.x, instance._gandalf.global_position.z - intro_player.global_position.z).length()
	instance._intro_elapsed = 3.0
	instance._update_intro_gandalf(0.0)
	instance._update_intro_bilbo_root()
	var intro_end_distance := Vector2(instance._gandalf.global_position.x - intro_player.global_position.x, instance._gandalf.global_position.z - intro_player.global_position.z).length()
	print("SMOKE_INTRO_ACTOR_SEPARATION=", intro_start_distance >= 3.0 and intro_mid_distance >= 3.0 and intro_end_distance >= 3.0)
	instance._intro_elapsed = 0.0
	instance._intro_total_elapsed = 0.0
	instance._update_intro_gandalf(0.0)
	instance._update_intro_bilbo_root()
	var intro_base_quaternion: Quaternion = instance._gandalf.quaternion
	instance._intro_total_elapsed = instance._intro_source_duration * 0.5
	instance._update_intro_gandalf(0.0)
	print("SMOKE_INTRO_ROOT_ROTATION=", intro_base_quaternion.angle_to(instance._gandalf.quaternion) > 0.0001)
	var gandalf_pose_mid: float = instance._gandalf_skeleton_animator.get_pose_signature(16) if instance._gandalf_skeleton_animator else 0.0
	print("SMOKE_GANDALF_SKELETON_POSE=", gandalf_pose_mid > 0.0001)
	var bilbo_visual: Node3D = intro_player.get_node_or_null("BilboOriginalMesh")
	var bilbo_base_quaternion: Quaternion = bilbo_visual.quaternion if bilbo_visual else Quaternion.IDENTITY
	instance._update_intro_bilbo_root()
	print("SMOKE_BILBO_ROOT_ROTATION=", bilbo_visual != null and bilbo_base_quaternion.angle_to(bilbo_visual.quaternion) > 0.0001)
	var bilbo_pose_mid: float = instance._bilbo_skeleton_animator.get_pose_signature(53) if instance._bilbo_skeleton_animator else 0.0
	print("SMOKE_BILBO_SKELETON_POSE=", bilbo_pose_mid > 0.0001)
	instance._intro_total_elapsed = 0.0
	instance._update_intro_gandalf(0.0)
	instance._advance_intro_phase()
	instance._advance_intro_phase()
	instance._advance_intro_phase()
	instance._advance_intro_phase()
	print("SMOKE_INTRO_FLOW=", not instance._intro_active and instance._staff_available and local_player.controls_enabled)
	print("SMOKE_BAG_END_EXIT=", is_instance_valid(instance._bag_end_exit_area))
	var bag_end_xz := Vector2(instance._bag_end_spawn.x, instance._bag_end_spawn.z)
	print("SMOKE_START_IN_BAG_END=", instance._in_bag_end and Vector2(local_player.global_position.x, local_player.global_position.z).distance_to(bag_end_xz) < 0.05)
	instance._move_to_garden()
	print("SMOKE_GARDEN_TRANSITION=", not instance._in_bag_end and local_player.global_position.distance_to(instance.GARDEN_SPAWN) < 0.01)
	instance._move_to_bag_end()
	print("SMOKE_BAG_END_TRANSITION=", instance._in_bag_end and local_player.global_position.distance_to(instance._bag_end_spawn) < 0.01)
	instance._staff_available = true
	instance._staff_nearby = true
	var staff_event := InputEventKey.new()
	staff_event.keycode = KEY_E
	staff_event.pressed = true
	instance._unhandled_input(staff_event)
	print("SMOKE_STAFF_PICKUP=", instance._staff_taken and not instance.get_node("WalkingStick").visible and instance._carried_staff != null)
	instance._gandalf_nearby = true
	instance._unhandled_input(staff_event)
	print("SMOKE_CONVERSATION_SKELETON=", instance._gandalf_skeleton_animator != null and instance._gandalf_skeleton_animator.active_clip == "stick_gandalf")
	var conversation_base_quaternion: Quaternion = instance._gandalf.quaternion
	instance._conversation_elapsed = instance._conversation_line_duration * 0.5
	instance._update_stick_gandalf_root()
	print("SMOKE_CONVERSATION_ROOT_ROTATION=", conversation_base_quaternion.angle_to(instance._gandalf.quaternion) > 0.0001)
	instance._finish_conversation()
	print("SMOKE_GANDALF_TALK=", instance._gandalf_talked and not instance._conversation_active)
	instance._gandalf_nearby = false
	instance._staff_nearby = false
	instance._bag_end_exit_available = true
	var exit_event := InputEventKey.new()
	exit_event.keycode = KEY_E
	exit_event.pressed = true
	instance._unhandled_input(exit_event)
	print("SMOKE_E_EXIT=", not instance._in_bag_end)
	instance._move_to_bag_end()
	var camera_yaw_before: float = float(local_player.get_node("CameraPivot").global_rotation.y)
	local_player.rotation.y += PI * 0.5
	local_player._sync_camera_pivot()
	var camera_yaw_after: float = float(local_player.get_node("CameraPivot").global_rotation.y)
	print("SMOKE_CAMERA_STABLE=", absf(wrapf(camera_yaw_after - camera_yaw_before, -PI, PI)) < 0.01)
	local_player.global_position = Vector3(8.0, 0.15, 22.0)
	local_player._camera_yaw = PI * 0.5
	local_player._camera_distance = 4.8
	local_player._camera_height = 2.45
	local_player._sync_camera_pivot()
	local_player._resolve_camera_collision(1.0)
	var camera_node: Camera3D = local_player.get_node("CameraPivot/PlayerCamera")
	print("SMOKE_CAMERA_COLLISION=", local_player._camera_collision_distance < 4.0 and camera_node.position.z < 4.0)
	instance._move_to_bag_end()
	instance._host_game()
	await get_tree().process_frame
	print("SMOKE_HOST=", instance.multiplayer.is_server() and instance.players.has(1))
	var original_position: Vector3 = instance.players[1].global_position
	instance._save_game()
	instance.players[1].global_position += Vector3(4, 0, 4)
	instance._load_game()
	print("SMOKE_SAVE_LOAD=", instance.players[1].global_position.distance_to(original_position) < 0.01)
	instance.multiplayer.multiplayer_peer = null
	get_tree().quit()
