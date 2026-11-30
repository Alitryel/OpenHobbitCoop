extends Node3D

## Both shots, actor actions, root streams and hinge are sampled from CH01's
## Cine10_NEW_GreenDragonInn. This node belongs under the exterior world root.
const DATA := preload("res://ch01_actors/finale.json")
const Motion := preload("res://ch01_actor_motion.gd")
const BILBO := "ABCABCAB_CABCABC0"
const KILI := "CA3DDC50_040FE800"
const MODELS := {BILBO:"res://ch01_actors/bilbo.glb", KILI:"res://ch01_actors/char_kili_bind.glb"}

var camera: Camera3D
var _previous_camera: Camera3D
var _actors
var _world
var _door: Node3D
var _door_visual: MeshInstance3D
var _door_transform := Transform3D.IDENTITY
var _door_visible := true
var _kili_visible := true
var _doubles := {}
var _motions := {}
var _overlay: CanvasLayer
var _fade: ColorRect
var playing := false

func duration() -> float:
	return float(DATA.data.duration)

func start(world, actors, role:="bilbo") -> void:
	if playing:
		finish()
	_world = world
	_actors = actors
	_previous_camera = get_viewport().get_camera_3d()
	camera = Camera3D.new()
	camera.near = 0.035
	camera.far = 1500
	# The source camera records horizontal FOV.
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(camera)
	for guid: String in MODELS:
		var model: Node3D = load(MODELS[guid]).instantiate()
		model.name = "Bilbo" if guid == BILBO else "Kili"
		add_child(model)
		if guid==BILBO:preload("res://campaign/interface/wardrobe.gd").stage(model,role)
		_doubles[guid] = model
		var motion := Motion.new()
		motion.bind(model)
		_motions[guid] = motion
	var existing_kili: Node3D = actors.actor_by_guid(KILI)
	if existing_kili:
		_kili_visible = existing_kili.visible
		actors.set_actor_active(KILI, false)
	_door = world.get_object(DATA.data.door.guid)
	if _door:
		_door_visible = _door.visible
		# The installed door mesh already has world-space vertex positions.
		# Rotate its visual about the source hinge without moving the entire chapter.
		_door_visual = _door.get_child(0) as MeshInstance3D
		if _door_visual:
			_door_transform = _door_visual.transform
	_overlay = CanvasLayer.new()
	_overlay.layer = 3
	add_child(_overlay)
	_fade = ColorRect.new()
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	playing = true
	camera.make_current()
	seek_time(0.0)

func seek_time(seconds: float) -> void:
	if not playing:
		return
	var t := clampf(seconds, 0.0, duration())
	var shot_index := 1 if t >= float(DATA.data.shots[1].start) else 0
	var shot: Dictionary = DATA.data.shots[shot_index]
	var camera_frame := _frame(shot.keys, t - float(shot.start))
	var a: Array = shot.keys[camera_frame.x]
	var b: Array = shot.keys[camera_frame.y]
	camera.position = _vector(a).lerp(_vector(b), camera_frame.z)
	camera.quaternion = _rotation(a, 3).slerp(_rotation(b, 3), camera_frame.z) * Quaternion(Vector3.UP, PI)
	camera.fov = shot.fov
	for guid: String in _doubles:
		var record: Dictionary = DATA.data.actors[guid]
		var m = _motions[guid]
		var key := _frame(record.root, t)
		_doubles[guid].position = _vector(record.root[key.x]).lerp(_vector(record.root[key.y]), key.z)
		m.seek_clip(record.clip, t / maxf((record.root.size() - 1) / 30.0, 0.001))
	if _door and _door_visual:
		var door: Dictionary = DATA.data.door
		_door_visual.visible = t < float(door.end)
		var key := _frame(door.keys, t)
		var rot := _rotation(door.keys[key.x]).slerp(_rotation(door.keys[key.y]), key.z)
		var hinge := _vector(door.pivot)
		_door_visual.transform = Transform3D(Basis(rot), hinge - Basis(rot) * hinge) * _door_transform
	_fade.color = Color(0.0, 0.0, 0.0, clampf((t - duration() + float(DATA.data.fade)) / float(DATA.data.fade), 0.0, 1.0))

func finish() -> void:
	if not playing:
		return
	playing = false
	if is_instance_valid(_previous_camera):
		_previous_camera.make_current()
	if is_instance_valid(_door) and is_instance_valid(_door_visual):
		_door_visual.transform = _door_transform
		_door_visual.show()
		_door.visible = _door_visible
	if is_instance_valid(_actors):
		_actors.set_actor_active(KILI, _kili_visible)
	for model: Node3D in _doubles.values():
		model.queue_free()
	_doubles.clear()
	_motions.clear()
	camera.queue_free()
	_overlay.queue_free()

func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func _rotation(a: Array, start := 0) -> Quaternion:
	return Quaternion(a[start], a[start + 1], a[start + 2], a[start + 3]).normalized()

## x/y are frame indices and z is the sub-frame fraction.
func _frame(keys: Array, seconds: float) -> Vector3:
	var scaled := clampf(seconds * 30.0, 0.0, keys.size() - 1)
	return Vector3(floorf(scaled), minf(floorf(scaled) + 1, keys.size() - 1), scaled - floorf(scaled))

