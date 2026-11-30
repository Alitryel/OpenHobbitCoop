extends RefCounted

var skeleton: Skeleton3D
var level := 0.0
var before := {}

func clear() -> void:
	# Restore before sampling the next body pose, including constant mouth
	# tracks that the animation importer omitted.
	if is_instance_valid(skeleton):
		for bone in before: skeleton.set_bone_pose_rotation(bone,before[bone])
	before.clear()
	skeleton = null
	level = 0.0

func apply(rig: Skeleton3D, poses: Dictionary, envelope: Array, frame: int) -> void:
	if not is_instance_valid(rig) or frame < 0 or frame >= envelope.size(): return
	skeleton = rig
	level = clampf(float(envelope[frame]) * 2.0 / 255.0, 0.0, 1.0)
	if level <= 0.0: return
	for bone_name: String in poses:
		var bone := rig.find_bone(bone_name)
		if bone < 0: continue
		var shapes: Array = poses[bone_name]
		var at := level * (shapes.size()-1)
		var mouth := _q(shapes[floori(at)]).slerp(_q(shapes[ceili(at)]), at-floorf(at))
		var base := rig.get_bone_pose_rotation(bone)
		before[bone] = base
		rig.set_bone_pose_rotation(bone,(base * _q(shapes[0]).inverse() * mouth).normalized())

func _q(a: Array) -> Quaternion:
	return Quaternion(a[0],a[1],a[2],a[3]).normalized()

