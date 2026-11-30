extends Node

# Meridian's AdvanceSleep uses the camera and the guard's quiet hearing range.
# RenderGeometry separately wakes him when his bounds enter the view within 4000 units.
const NEAR := 300.0 * 0.017
const DRAW_DISTANCE := 4000.0 * 0.017
const SLEEP_DELAY := 4.0
const MIN_CORNER := Vector3(-.425, 0, -.425)
const MAX_CORNER := Vector3(.425, 1.7, .425)
var phase := 0.0
var unseen := 0.0
var asleep := false
var _send_elapsed := 0.0
var _views := {}

func snapshot() -> Array:
	return [phase, unseen]

func restore(data: Array, fallback: float = 0.0) -> void:
	phase = maxf(0.0, float(data[0]) if data.size() == 2 else fallback)
	unseen = clampf(float(data[1]), 0.0, SLEEP_DELAY + 1.0) if data.size() == 2 else 0.0
	asleep = unseen > SLEEP_DELAY

func clear() -> void:
	restore([])
	_views.clear()
	_send_elapsed = 0.0

func near_or_drawn(at: Transform3D, eye: Vector3, planes: Array) -> bool:
	var separation := eye.distance_squared_to(at.origin)
	if separation <= NEAR * NEAR: return true
	if separation >= DRAW_DISTANCE * DRAW_DISTANCE or planes.size() != 6: return false
	# The original renderer submits bounding boxes. Hedges inside the view can
	# hide pixels without culling the guard's draw, so a ray to his head is wrong.
	for plane: Plane in planes:
		var normal := at.basis.transposed() * plane.normal
		var inside := Vector3(
			MIN_CORNER.x if normal.x >= 0.0 else MAX_CORNER.x,
			MIN_CORNER.y if normal.y >= 0.0 else MAX_CORNER.y,
			MIN_CORNER.z if normal.z >= 0.0 else MAX_CORNER.z)
		if plane.is_point_over(at * inside): return false
	return true

func advance(game: Node, delta: float) -> void:
	var me := multiplayer.get_unique_id()
	var guard: Node3D = game.actors.actor_by_guid(game.actors.HOLMAN)
	if not guard: return
	var outside: bool = game.zones.get(me) == game.OUTDOORS
	var camera := get_viewport().get_camera_3d() if outside else null
	if not multiplayer.is_server():
		if not asleep: phase += delta
		_send_elapsed += delta
		if camera and _send_elapsed >= .1 and game.players.has(me):
			_send_elapsed = 0.0
			var eye := camera.get_camera_transform().origin
			# Outside the maximum drawing distance no view can contribute.
			if eye.distance_to(guard.global_position) < DRAW_DISTANCE + 3.0:
				report_view.rpc_id(1,eye,camera.get_frustum())
		return
	var awake := camera != null and near_or_drawn(guard.global_transform,camera.get_camera_transform().origin,camera.get_frustum())
	for peer: int in _views.keys():
		var view: Dictionary = _views[peer]
		view.age += delta
		if view.age > 0.6 or not game.players.has(peer) or game.zones.get(peer) != game.OUTDOORS:
			_views.erase(peer)
		elif not awake:
			awake = near_or_drawn(guard.global_transform,view.eye,view.planes)
	unseen = 0.0 if awake else minf(unseen + delta,SLEEP_DELAY + 1.0)
	asleep = unseen > SLEEP_DELAY
	if not asleep: phase += delta

@rpc("any_peer","call_remote","unreliable_ordered",1)
func report_view(eye: Vector3, planes: Array) -> void:
	if not multiplayer.is_server() or not eye.is_finite() or planes.size() != 6: return
	var id := multiplayer.get_remote_sender_id()
	var game := get_parent()
	if not game.players.has(id) or game.zones.get(id) != game.OUTDOORS: return
	for value: Variant in planes:
		if typeof(value) != TYPE_PLANE: return
		var plane: Plane = value
		if not plane.normal.is_finite() or not is_finite(plane.d) or not is_equal_approx(plane.normal.length_squared(),1.0): return
	_views[id] = {"eye":eye,"planes":planes,"age":0.0}
