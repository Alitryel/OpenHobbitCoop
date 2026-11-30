extends Node3D
class_name HobbitSkeletonAnimator

## Runtime bridge from the recovered CH01 .ANIM streams to Godot Skeleton3D.
##
## The community FBX meshes are static geometry, so this component builds a
## compatible skeleton from the original joint table and creates a skinned
## ArrayMesh with automatic nearest-bone weights.  The source animation
## rotations remain local to each joint; actor root motion is still handled by
## main.gd so the camera and character stay in the recovered scene.

var skeleton: Skeleton3D
var rigged_mesh: MeshInstance3D
var clips: Dictionary = {}
var active_clip := ""
var active_normalized_time := 0.0

var _rest_rotations: Array[Quaternion] = []
var _bind_translations: Array[Vector3] = []
var _bone_positions: Array[Vector3] = []
var _rest_global_poses: Array[Transform3D] = []


func setup(actor: Node3D, clip_manifest: Dictionary, preferred_clip: String) -> bool:
	if not is_instance_valid(actor):
		return false
	var source_mesh := _find_mesh(actor)
	if source_mesh == null or source_mesh.mesh == null:
		return false
	var clip: Dictionary = clip_manifest.get(preferred_clip, {})
	if clip.is_empty():
		return false
	var tracks: Array = clip.get("tracks", [])
	if tracks.is_empty():
		return false
	clips = clip_manifest.duplicate(true)

	# Keep the imported mesh transform (the FBX uses a 100x local mesh scale)
	# on a shared rig parent.  The actor's cinematic scale remains untouched.
	var parent := source_mesh.get_parent()
	if parent == null:
		return false
	var rig_parent := Node3D.new()
	rig_parent.name = "RecoveredSkeletonRig"
	rig_parent.transform = source_mesh.transform
	parent.add_child(rig_parent)
	source_mesh.visible = false

	skeleton = Skeleton3D.new()
	skeleton.name = "RecoveredSkeleton"
	rig_parent.add_child(skeleton)
	_build_skeleton(tracks)
	if skeleton.get_bone_count() != tracks.size():
		rig_parent.queue_free()
		skeleton = null
		return false

	_build_rigged_mesh(source_mesh, rig_parent)
	if rigged_mesh == null:
		rig_parent.queue_free()
		skeleton = null
		return false

	set_clip(preferred_clip, 0.0)
	return true


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _build_skeleton(tracks: Array) -> void:
	_rest_rotations.clear()
	_bind_translations.clear()
	_bone_positions.clear()
	_rest_global_poses.clear()
	var local_rest_poses: Array[Transform3D] = []
	var parent_indices: Array[int] = []
	for track_value in tracks:
		var track: Dictionary = track_value
		var bone_name := str(track.get("name", "Bone%d" % _rest_rotations.size()))
		var bone_index := skeleton.add_bone(bone_name)
		var parent_index := int(track.get("parent", -1))
		if parent_index >= 0 and parent_index < bone_index:
			skeleton.set_bone_parent(bone_index, parent_index)
		var bind_data: Array = track.get("bind_translation", [0.0, 0.0, 0.0])
		var bind_translation := _vector_from_array(bind_data)
		var rotation_frames: Array = track.get("rotations", [])
		var rest_rotation := Quaternion.IDENTITY
		if not rotation_frames.is_empty():
			rest_rotation = _quaternion_from_array(rotation_frames[0])
		_rest_rotations.append(rest_rotation)
		_bind_translations.append(bind_translation)
		var local_rest := Transform3D(Basis(rest_rotation), bind_translation)
		local_rest_poses.append(local_rest)
		parent_indices.append(parent_index)
		skeleton.set_bone_rest(bone_index, local_rest)
	for bone_index in skeleton.get_bone_count():
		var parent_index: int = parent_indices[bone_index]
		var global_rest := local_rest_poses[bone_index]
		if parent_index >= 0 and parent_index < bone_index:
			global_rest = _rest_global_poses[parent_index] * local_rest_poses[bone_index]
		_rest_global_poses.append(global_rest)
		_bone_positions.append(global_rest.origin)
	skeleton.force_update_all_bone_transforms()


func _build_rigged_mesh(source_mesh: MeshInstance3D, rig_parent: Node3D) -> void:
	var source := source_mesh.mesh
	if source == null or source.get_surface_count() == 0:
		return
	var array_mesh := ArrayMesh.new()
	for surface_index in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface_index).duplicate()
		if arrays.size() < Mesh.ARRAY_MAX:
			arrays.resize(Mesh.ARRAY_MAX)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():
			continue
		var weights_result := _make_weights(vertices)
		arrays[Mesh.ARRAY_BONES] = weights_result[0]
		arrays[Mesh.ARRAY_WEIGHTS] = weights_result[1]
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var material := source.surface_get_material(surface_index)
		if material != null:
			array_mesh.surface_set_material(array_mesh.get_surface_count() - 1, material)
	if array_mesh.get_surface_count() == 0:
		return

	rigged_mesh = MeshInstance3D.new()
	rigged_mesh.name = "RecoveredSkinnedMesh"
	rigged_mesh.mesh = array_mesh
	rigged_mesh.material_override = source_mesh.material_override
	rigged_mesh.cast_shadow = source_mesh.cast_shadow
	rigged_mesh.gi_mode = source_mesh.gi_mode
	rigged_mesh.visibility_range_begin = source_mesh.visibility_range_begin
	rigged_mesh.visibility_range_end = source_mesh.visibility_range_end
	rig_parent.add_child(rigged_mesh)

	var skin := Skin.new()
	for bone_index in skeleton.get_bone_count():
		skin.add_bind(bone_index, _rest_global_poses[bone_index].affine_inverse())
	rigged_mesh.skeleton = rigged_mesh.get_path_to(skeleton)
	rigged_mesh.skin = skin


func _make_weights(vertices: PackedVector3Array) -> Array:
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for vertex in vertices:
		var nearest: Array[Dictionary] = []
		for bone_index in _bone_positions.size():
			var distance_squared := vertex.distance_squared_to(_bone_positions[bone_index])
			nearest.append({"index": bone_index, "distance": distance_squared})
		nearest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["distance"]) < float(b["distance"]))
		var total := 0.0
		var selected_count := mini(4, nearest.size())
		for slot in 4:
			if slot < selected_count:
				var distance_squared: float = nearest[slot]["distance"]
				var influence := 1.0 / maxf(sqrt(distance_squared), 0.02)
				total += influence
				bones.append(int(nearest[slot]["index"]))
				weights.append(influence)
			else:
				bones.append(0)
				weights.append(0.0)
		var base := bones.size() - 4
		if total > 0.0:
			for slot in 4:
				weights[base + slot] = weights[base + slot] / total
	return [bones, weights]


func set_clip(clip_name: String, normalized_time: float) -> bool:
	if skeleton == null:
		return false
	var clip: Dictionary = clips.get(clip_name, {})
	if clip.is_empty():
		return false
	var tracks: Array = clip.get("tracks", [])
	if tracks.size() != skeleton.get_bone_count():
		return false
	active_clip = clip_name
	active_normalized_time = clampf(normalized_time, 0.0, 1.0)
	for bone_index in skeleton.get_bone_count():
		var track: Dictionary = tracks[bone_index]
		var rotation_frames: Array = track.get("rotations", [])
		var translation_frames: Array = track.get("translations", [])
		var sampled_rotation := _sample_quaternion(rotation_frames, active_normalized_time, _rest_rotations[bone_index])
		# Skeleton3D pose setters take the joint's local pose directly.  The
		# recovered tracks are already local, so using a rest-relative delta here
		# would strip the bind orientation a second time and collapse the mesh.
		skeleton.set_bone_pose_rotation(bone_index, sampled_rotation)
		var sampled_translation := _sample_vector(translation_frames, active_normalized_time, _bind_translations[bone_index])
		# Stream 0 carries cinematic world motion.  main.gd applies that track to
		# the actor root; keeping the skeleton root at its bind offset avoids
		# moving the skinned mesh several metres inside its own rig.
		if bone_index == 0:
			sampled_translation = _bind_translations[bone_index]
		skeleton.set_bone_pose_position(bone_index, sampled_translation)
		skeleton.set_bone_pose_scale(bone_index, Vector3.ONE)
	skeleton.force_update_all_bone_transforms()
	return true


func _sample_quaternion(frames: Array, normalized_time: float, fallback: Quaternion) -> Quaternion:
	if frames.is_empty():
		return fallback
	var scaled := normalized_time * float(frames.size() - 1)
	var lower := clampi(int(floor(scaled)), 0, frames.size() - 1)
	var upper := clampi(lower + 1, 0, frames.size() - 1)
	var blend := scaled - float(lower)
	return _quaternion_from_array(frames[lower]).slerp(_quaternion_from_array(frames[upper]), blend).normalized()


func _sample_vector(frames: Array, normalized_time: float, fallback: Vector3) -> Vector3:
	if frames.is_empty():
		return fallback
	var scaled := normalized_time * float(frames.size() - 1)
	var lower := clampi(int(floor(scaled)), 0, frames.size() - 1)
	var upper := clampi(lower + 1, 0, frames.size() - 1)
	var blend := scaled - float(lower)
	return _vector_from_array(frames[lower]).lerp(_vector_from_array(frames[upper]), blend)


func _vector_from_array(values: Array) -> Vector3:
	if values.size() < 3:
		return Vector3.ZERO
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _quaternion_from_array(values: Array) -> Quaternion:
	if values.size() < 4:
		return Quaternion.IDENTITY
	return Quaternion(float(values[0]), float(values[1]), float(values[2]), float(values[3])).normalized()


func get_pose_signature(bone_index: int = 0) -> float:
	if skeleton == null or bone_index < 0 or bone_index >= skeleton.get_bone_count():
		return 0.0
	return skeleton.get_bone_pose_rotation(bone_index).angle_to(Quaternion.IDENTITY)
