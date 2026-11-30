extends CharacterBody3D
class_name HobbitPlayer

const WALK_SPEED := 1.379
const RUN_SPEED := 5.09
const JUMP_VELOCITY := 7.5
const GRAVITY := 22.0

var peer_id: int = 1
var player_color := Color("#d9b36c")
var remote_target := Vector3.ZERO
var remote_yaw := 0.0
var _send_clock := 0.0
var _camera: Camera3D
var _pivot: Node3D
var _camera_yaw := 0.0
var _camera_pitch := 0.0
var _camera_distance := 6.5
var _camera_distance_target := 6.5
var _camera_height := 2.8
var _camera_height_target := 2.8
var _camera_eye_height := 2.8
var _camera_aim_height := 1.1
var _travel_camera := Vector3.ZERO # Arm length, elevation and aim height while travelling.
var _travel_camera_weight := 0.0
var _camera_collision_distance := 6.5
var _camera_clearance := SphereShape3D.new()
var controls_enabled := true
var _label: Label3D
var _last_jump := false

func _ready() -> void:
	add_to_group("players")
	remote_target = global_position
	_build_body()
	if is_multiplayer_authority():
		add_to_group("local_player")
		_build_camera()
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _build_body() -> void:
	var collider := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.42
	capsule.height = 1.5
	collider.shape = capsule
	collider.position.y = 0.85
	add_child(collider)

	var body := MeshInstance3D.new()
	body.name = "BilboPlaceholderBody"
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.42
	mesh.height = 1.5
	var material := StandardMaterial3D.new()
	material.albedo_color = player_color
	material.roughness = 0.82
	body.mesh = mesh
	body.material_override = material
	body.position.y = 0.85
	add_child(body)
	var original_bilbo_scene := load(_bilbo_asset())
	var original_bilbo := load("res://legacy_import/bilbo.obj")
	var bilbo_imported := false
	if original_bilbo_scene is PackedScene:
		body.visible = false
		var bilbo_scene: Node3D = original_bilbo_scene.instantiate()
		bilbo_scene.name = "BilboOriginalMesh"
		bilbo_scene.position.y = 0.01
		bilbo_scene.scale = Vector3.ONE * _bilbo_scale()
		add_child(bilbo_scene)
		bilbo_imported = true
	elif original_bilbo is Mesh:
		body.visible = false
		var bilbo_mesh := MeshInstance3D.new()
		bilbo_mesh.name = "BilboOriginalMesh"
		bilbo_mesh.mesh = original_bilbo
		bilbo_mesh.position.y = 0.02
		bilbo_mesh.scale = Vector3.ONE * 0.017
		add_child(bilbo_mesh)
		bilbo_imported = true

	var hat := MeshInstance3D.new()
	hat.name = "BilboPlaceholderHat"
	var hat_mesh := CylinderMesh.new()
	hat_mesh.top_radius = 0.24
	hat_mesh.bottom_radius = 0.5
	hat_mesh.height = 0.48
	var hat_material := StandardMaterial3D.new()
	hat_material.albedo_color = Color("#3b2416")
	hat.material_override = hat_material
	hat.mesh = hat_mesh
	hat.position.y = 1.78
	add_child(hat)
	hat.visible = not bilbo_imported

	_label = Label3D.new()
	_label.text = "Bilbo" if peer_id == 1 else "Player %d" % peer_id
	_label.font_size = 28
	_label.outline_size = 6
	_label.modulate = Color("#fff3cf")
	_label.position.y = 2.35
	add_child(_label)

func _bilbo_asset() -> String:
	return "res://legacy_import/modern_bilbo/BILBO.fbx"

func _bilbo_scale() -> float:
	return 0.017

func _build_camera() -> void:
	_pivot = Node3D.new()
	_pivot.name = "CameraPivot"
	_pivot.position = Vector3(0, 1.25, 0)
	add_child(_pivot)
	_camera_yaw = global_rotation.y
	_camera_pitch = 0.0
	_camera_clearance.radius = 0.18
	_camera = Camera3D.new()
	_camera.near = 0.06
	_camera.name = "PlayerCamera"
	_camera.position = Vector3(0, _camera_height, _camera_distance)
	_camera.current = true
	_camera.fov = 62.0
	_pivot.add_child(_camera)
	_sync_camera_pivot()
	_camera.look_at_from_position(_camera.global_position, global_position + Vector3.UP * 1.1)

func set_indoor_camera(indoor: bool, dream := false, hobbiton := false) -> void:
	_camera_distance_target = 2.7 if dream else (2.2 if indoor else (3.4 if hobbiton else 6.5))
	_camera_height_target = 0.83 if dream else (0.82 if indoor else (1.02 if hobbiton else 2.8))
	_camera_aim_height = 1.46 if dream else (1.62 if indoor else (1.50 if hobbiton else 1.1))
	_travel_camera = Vector3(4.55, 2.20, 1.02) if dream else (Vector3(3.95, 1.80, 1.12) if hobbiton and not indoor else Vector3.ZERO)
	_travel_camera_weight = 0.0
	_camera_collision_distance = minf(_camera_collision_distance, _camera_distance_target)

func align_follow_camera(yaw: float) -> void:
	if not _camera: return
	_camera_yaw = yaw
	_camera_pitch = 0.0
	_sync_camera_pivot()

func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not enabled:
		velocity = Vector3.ZERO

func _update_camera_distance(delta: float) -> void:
	if not _camera:
		return
	var framing := Vector3(_camera_distance_target, _camera_height_target, _camera_aim_height)
	if _travel_camera != Vector3.ZERO:
		var moving := _camera_horizontal_speed() > 0.25
		_travel_camera_weight = move_toward(_travel_camera_weight, 1.0 if moving else 0.0, delta * (3.5 if moving else 1.1))
		framing = framing.lerp(_travel_camera, _travel_camera_weight)
	_camera_distance = lerpf(_camera_distance, framing.x, minf(delta * 8.0, 1.0))
	_camera_height = lerpf(_camera_height, framing.y, minf(delta * 8.0, 1.0))
	var vertical_follow := _camera_air_follow(delta)
	_camera_eye_height = _camera_height + vertical_follow.x
	_camera.position = Vector3(0, _camera_eye_height, _camera_distance)
	_camera.rotation.x = -atan2(_camera_height + _pivot.position.y - framing.z,_camera_distance) + vertical_follow.y

func _camera_air_follow(_delta: float) -> Vector2:
	return Vector2.ZERO

func _camera_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()

func _resolve_camera_collision(delta: float) -> void:
	if not _camera or not _pivot:
		return
	var target := _pivot.global_position + Vector3.UP * 0.55
	var desired := _pivot.to_global(Vector3(0, _camera_eye_height, _camera_distance))
	var offset := desired - target
	var length := maxf(offset.length(), 0.001)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _camera_clearance
	query.transform = Transform3D(Basis.IDENTITY, target)
	query.motion = offset
	query.exclude = [get_rid()]
	query.collision_mask = 1
	var space := get_world_3d().direct_space_state
	var cast := space.cast_motion(query)
	var fraction := float(cast[0]) if cast.size() > 0 else 1.0
	var ray := PhysicsRayQueryParameters3D.create(target, desired, 1, [get_rid()])
	ray.hit_back_faces = true
	var hit := space.intersect_ray(ray)
	if not hit.is_empty():
		fraction = minf(fraction, target.distance_to(hit.position) / length)
	var clearance := maxf(0.0, length * fraction - 0.04)
	_camera_collision_distance = minf(clearance, lerpf(_camera_collision_distance, clearance, 1.0 - exp(-10.0 * delta)))
	_camera.global_position = target + offset * (_camera_collision_distance / length)

func _sync_camera_pivot() -> void:
	if not _pivot:
		return
	# The pivot follows the player position but keeps a stable world yaw.
	# Without this counter-rotation, player yaw feeds back into the child pivot
	# and the camera starts spinning while WASD movement is held.
	_pivot.rotation = Vector3(_camera_pitch, wrapf(_camera_yaw - global_rotation.y, -PI, PI), 0.0)

func _unhandled_input(event: InputEvent) -> void:
	if not is_multiplayer_authority():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_camera_yaw = wrapf(_camera_yaw - event.relative.x * 0.003, -PI, PI)
		_camera_pitch = clampf(_camera_pitch - event.relative.y * 0.0025, -0.7, 0.55)
		_sync_camera_pivot()
	if event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED)

func _physics_process(delta: float) -> void:
	if not is_multiplayer_authority():
		global_position = global_position.lerp(remote_target, minf(delta * 12.0, 1.0))
		rotation.y = lerp_angle(rotation.y, remote_yaw, minf(delta * 12.0, 1.0))
		return
	if not controls_enabled:
		velocity = Vector3.ZERO
		_sync_camera_pivot()
		_update_camera_distance(delta)
		_resolve_camera_collision(delta)
		return

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := Vector3(input_dir.x, 0, input_dir.y)
	if direction.length_squared() > 0.01:
		direction = direction.rotated(Vector3.UP, _camera_yaw).normalized()
	var speed := WALK_SPEED if Input.is_action_pressed("sneak") or Input.is_action_pressed("walk") else RUN_SPEED
	velocity.x = move_toward(velocity.x, direction.x * speed, delta * 20.0)
	velocity.z = move_toward(velocity.z, direction.z * speed, delta * 20.0)
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY
	else:
		velocity.y = -0.2
	if direction.length_squared() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), minf(delta * 12.0, 1.0))
	move_and_slide()
	_sync_camera_pivot()
	_update_camera_distance(delta)
	_resolve_camera_collision(delta)

	_send_clock += delta
	if _send_clock >= 0.05 and multiplayer.multiplayer_peer:
		_send_clock = 0.0
		if multiplayer.is_server():
			for connected_id in multiplayer.get_peers():
				sync_state.rpc_id(connected_id, global_position, rotation.y)
		else:
			sync_state.rpc(global_position, rotation.y)

@rpc("any_peer", "unreliable_ordered")
func sync_state(position: Vector3, yaw: float) -> void:
	if multiplayer.is_server():
		var sender := multiplayer.get_remote_sender_id()
		for connected_id in multiplayer.get_peers():
			if connected_id != sender:
				sync_state.rpc_id(connected_id, position, yaw)
		if sender == 0:
			return
	if is_multiplayer_authority():
		return
	remote_target = position
	remote_yaw = yaw
