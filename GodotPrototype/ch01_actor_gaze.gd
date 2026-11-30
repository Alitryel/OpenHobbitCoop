extends SkeletonModifier3D
## Layer a small world-up head turn over the currently sampled original animation.
var neck := -1
var yaw := 0.0

func _process_modification_with_delta(_delta: float) -> void:
	if neck < 0 or absf(yaw) < 0.001:
		return
	var skeleton := get_skeleton()
	if not skeleton:
		return
	var parent := skeleton.get_bone_parent(neck)
	var basis := skeleton.global_basis
	if parent >= 0:
		basis *= skeleton.get_bone_global_pose(parent).basis
	var axis := (basis.inverse() * Vector3.UP).normalized()
	var pose := skeleton.get_bone_pose_rotation(neck)
	skeleton.set_bone_pose_rotation(neck, Quaternion(axis,yaw) * pose)
