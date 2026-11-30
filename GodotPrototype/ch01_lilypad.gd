extends AnimatableBody3D
## Implements the placements whose TargetSetGuids use LILYPADSCRIPT.XSC.
var animator: AnimationPlayer
var leaf: MeshInstance3D
var art: Node3D
var origin := Transform3D.IDENTITY
var trigger_to_local := Transform3D.IDENTITY
var half := Vector3.ZERO
var occupied := false
var clip := "idle_closed"
var released_for := 0.0
var elapsed := 0.0

func configure(scene: PackedScene, trigger: Dictionary, scale_factor: float) -> void:
	sync_to_physics = false
	origin = transform
	var pos: Array = trigger.p
	var angles: Array = trigger.r
	var dimensions: Array = trigger.half
	var basis := Basis.from_euler(Vector3(angles[0],angles[1],angles[2]) * (PI/180.0))
	trigger_to_local = Transform3D(basis, Vector3(pos[0],pos[1],pos[2])*scale_factor).affine_inverse()
	half = Vector3(dimensions[0],dimensions[1],dimensions[2])*scale_factor
	art = scene.instantiate()
	add_child(art)
	leaf = art.find_child("LilyPad",true,false)
	animator = art.find_child("AnimationPlayer",true,false)
	animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var collision := CollisionShape3D.new()
	var surface := leaf.mesh.create_trimesh_shape()
	surface.backface_collision = true
	collision.shape = surface
	add_child(collision)
	_play("idle_closed")

func _play(name_of_clip: String) -> void:
	clip = name_of_clip
	elapsed = 0.0
	animator.play(clip)
	animator.advance(0.0)

func sample(delta: float, players: Array) -> void:
	var inside := false
	for body: Node3D in players:
		if not is_instance_valid(body): continue
		var at: Vector3 = trigger_to_local * get_parent().to_local(body.global_position)
		if absf(at.x)<=half.x and absf(at.y)<=half.y and absf(at.z)<=half.z:
			inside = true
			break
	if inside and not occupied:
		_play("impact_open" if clip=="idle_open" or clip=="impact" else "impact")
	if inside != occupied:
		released_for = 0.0
	occupied = inside
	elapsed += delta
	if not occupied: released_for += delta
	var length := animator.get_animation(clip).length
	if clip in ["impact","impact_open"] and elapsed >= length: _play("idle_open")
	elif clip=="idle_open" and not occupied and released_for>=3.0: _play("closing")
	elif clip=="closing" and elapsed>=length: _play("idle_closed")
	elif clip.begins_with("idle_") and elapsed>=length: _play(clip)
	animator.advance(delta)
	# The collision joint is an identity child of LilyPad in all five source clips.
	transform = origin * leaf.transform
	art.transform = leaf.transform.affine_inverse()
