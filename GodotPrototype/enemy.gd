extends CharacterBody3D
class_name PrototypeGoblin

var target: Node3D
var home := Vector3.ZERO
var health := 3
var _attack_clock := 0.0

func _ready() -> void:
	add_to_group("enemies")
	_build_body()
	home = global_position

func _build_body() -> void:
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.46
	shape.height = 1.4
	collider.shape = shape
	collider.position.y = 0.75
	add_child(collider)
	var mesh_instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.46
	mesh.height = 1.4
	mesh_instance.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#6d3946")
	mat.roughness = 0.9
	mesh_instance.material_override = mat
	mesh_instance.position.y = 0.75
	add_child(mesh_instance)
	var label := Label3D.new()
	label.text = "Goblin"
	label.font_size = 22
	label.outline_size = 5
	label.modulate = Color("#ffb7a7")
	label.position.y = 1.85
	add_child(label)

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		return
	if not is_instance_valid(target):
		return
	var distance := global_position.distance_to(target.global_position)
	if distance < 10.0 and distance > 2.1:
		var direction := (target.global_position - global_position).normalized()
		velocity.x = direction.x * 2.3
		velocity.z = direction.z * 2.3
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), delta * 5.0)
	else:
		velocity.x = move_toward(velocity.x, 0.0, delta * 8.0)
		velocity.z = move_toward(velocity.z, 0.0, delta * 8.0)
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	else:
		velocity.y = -0.2
	move_and_slide()
	_attack_clock = maxf(0.0, _attack_clock - delta)
	if distance < 2.1 and _attack_clock <= 0.0:
		_attack_clock = 1.0
		if target.has_method("take_damage"):
			target.take_damage(1)

func take_damage(amount: int) -> void:
	health -= amount
	if health <= 0:
		queue_free()

