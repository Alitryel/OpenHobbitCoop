extends MeshInstance3D
## Local contact shadow under a party member. Works in the canopy and practical-lit rooms.
var _member: CharacterBody3D
var _chapter
var _material := ShaderMaterial.new()
var _floor_point := Vector3.ZERO
var _floor_normal := Vector3.UP
var _last_origin := Vector3.INF
var _next_probe := 0
var _has_floor := false

func _ready() -> void:
	_member = get_parent() as CharacterBody3D
	_chapter = _member.get_parent()
	top_level = true
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var patch := PlaneMesh.new()
	patch.size = Vector2(0.96, 1.22)
	_material.shader = preload("res://ch01_world/foot_shadow.gdshader")
	_material.render_priority = -4
	patch.material = _material
	mesh = patch
	hide()
	if DisplayServer.get_name() == "headless": set_physics_process(false)

func _physics_process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var feet := _member.global_position
	var zone: String = _chapter.zones.get(_member.peer_id, "")
	if zone not in [_chapter.INDOORS, _chapter.OUTDOORS] or camera == null or feet.distance_squared_to(camera.global_position) > 25.0 * 25.0:
		if visible: hide()
		return
	var frame := Engine.get_physics_frames()
	if feet.distance_squared_to(_last_origin) > 0.28 * 0.28 or frame >= _next_probe:
		_next_probe = frame + 12
		_last_origin = feet
		var probe := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * 0.31, feet - Vector3.UP * 0.95, 1, [_member.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(probe)
		_has_floor = not hit.is_empty() and hit.normal.y > 0.56
		if _has_floor:
			_floor_point = hit.position
			_floor_normal = hit.normal
	if not _has_floor:
		hide()
		return
	var height := (feet - _floor_point).dot(_floor_normal) / _floor_normal.y
	var strength := 0.40 * (1.0 - smoothstep(0.08, 0.87, height))
	if strength <= 0.02:
		hide()
		return
	var forward := _member.global_basis.z.slide(_floor_normal).normalized()
	var axes := Basis(_floor_normal.cross(forward), _floor_normal, forward)
	global_transform = Transform3D(axes, feet - Vector3.UP * height + _floor_normal * 0.009)
	_material.set_shader_parameter("strength", strength)
	show()
