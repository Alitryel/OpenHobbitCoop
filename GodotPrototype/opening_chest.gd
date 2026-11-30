extends RefCounted

## The installed Stick_Chest stores Walking_Stick in its contents. The room's
## existing interaction anchor and source-space chest transform stay in place.
const BLACK_MODEL := preload("res://ch01_actors/opening_chest.glb")
const MODEL := preload("res://ch01_actors/staff_chest.glb")
const CLIP := "Open"

var visual: Node3D
var animation_player: AnimationPlayer
var is_open := false

func setup(original_chest: Node3D, original_item: Node3D = null, model: PackedScene = MODEL) -> bool:
	if not is_instance_valid(original_chest):
		return false
	if original_item is GeometryInstance3D:
		# The gameplay script still toggles the anchor when the pickup is enabled.
		# Keep the world mesh inside the inventory until the player receives it.
		original_item.layers = 0
	if visual and visual.get_parent() == original_chest:
		return true
	if is_instance_valid(visual):
		visual.queue_free()
	if original_chest is GeometryInstance3D:
		original_chest.layers = 0
	visual = model.instantiate()
	visual.name = "AnimatedChest"
	original_chest.add_child(visual)
	# The old OBJ used source-space vertices. The imported GLB uses metres.
	visual.scale = Vector3.ONE / original_chest.scale
	animation_player = visual.find_children("*", "AnimationPlayer", true, false)[0]
	# Both pieces are solid. Parenting the lid collider to its animated mesh
	# also moves it out of the opening when the original Open clip plays.
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var body: StaticBody3D = AnimatableBody3D.new() if part.name in [&"Mesh03", &"Mesh04"] else StaticBody3D.new()
		if body is AnimatableBody3D: body.sync_to_physics = false
		part.add_child(body)
		var collider := CollisionShape3D.new()
		collider.shape = part.mesh.create_convex_shape(true, true)
		body.add_child(collider)
	set_open(false, true)
	return true

func set_open(value: bool, instant := false) -> void:
	if not is_instance_valid(animation_player) or (is_open == value and not instant):
		return
	is_open = value
	var clip := animation_player.get_animation(CLIP)
	if instant:
		animation_player.play(CLIP, 0.0)
		animation_player.seek(clip.length if value else 0.0, true)
		animation_player.pause()
		return
	if value:
		animation_player.play(CLIP, 0.0, 1.0)
	else:
		animation_player.play_backwards(CLIP, 0.0)

