extends Node3D
## Climbable mill planes from NAVWALLS. Ledge exits require actual supporting geometry.
const SCALE := 0.017
const PLAYER_CLEARANCE := 0.49
const CLIMB_SPEED := 2.35
var faces: Dictionary = {}
var riders: Dictionary = {}

func _ready() -> void:
	for row: Dictionary in get_parent().manifest.get("climb_faces", []):
		var p: Array = row.p
		var half: Array = row.half
		var angle := deg_to_rad(float(row.r[1]))
		var plane := Transform3D(Basis(Vector3.UP, angle),Vector3(p[0],p[1],p[2]) * SCALE)
		faces[str(row.guid)] = {"plane":plane,"width":float(half[0])*SCALE,
			"height":float(half[1])*SCALE,"offset":float(half[2])*SCALE + PLAYER_CLEARANCE}

func nearest(world_position: Vector3) -> String:
	var chest := to_local(world_position + Vector3.UP * 0.82)
	var nearest_id := ""
	var best := 1.30
	for id: String in faces:
		var row: Dictionary = faces[id]
		var point: Vector3 = row.plane.affine_inverse() * chest
		if absf(point.y) > row.height + 0.52 or absf(point.x) > row.width + 0.34:
			continue
		var distance := absf(point.z)
		if distance < best:
			best = distance
			nearest_id = id
	return nearest_id

func grab(id: String, peer: int, p: CharacterBody3D) -> void:
	if riders.has(peer) or id.is_empty() or nearest(p.global_position) != id:
		return
	var row: Dictionary = faces[id]
	var feet: Vector3 = row.plane.affine_inverse() * to_local(p.global_position)
	var along := clampf(feet.x,-row.width,row.width)
	var side := -1.0 if feet.z < 0 else 1.0
	var contact_distance := clampf(absf(feet.z),float(row.offset),1.16)
	var desired := to_global(row.plane * Vector3(along,feet.y,side * contact_distance))
	var delta := desired - p.global_position
	if delta.length_squared() > 0.0001 and p.test_move(p.global_transform,delta):
		return
	p.global_position = desired
	p.velocity = Vector3.ZERO
	var facing: Vector3 = global_basis * row.plane.basis.z * side
	p.rotation.y = atan2(facing.x,facing.z)
	riders[peer] = {"id":id,"x":along,"side":side,"start_y":feet.y,"ledge_tick":0.0}

func release(peer: int) -> void:
	riders.erase(peer)

func _try_ledge(row: Dictionary, rider: Dictionary, p: CharacterBody3D, top: float) -> bool:
	var ahead := -float(rider.side)
	var space := get_world_3d().direct_space_state
	# At the mill the facade opens onto beams only at some points. Also try
	# the nearby side ledges; each path must clear the full character capsule.
	var options := [Vector2(0,0.72),Vector2(0,1.10),Vector2(0.70,0.75),Vector2(-0.70,0.75),
		Vector2(0.95,-0.65),Vector2(-0.95,-0.65),Vector2(0,-1.22)]
	for delta: Vector2 in options:
		var point := to_global(row.plane * Vector3(float(rider.x)+delta.x,top,ahead*delta.y))
		var ray := PhysicsRayQueryParameters3D.create(point+Vector3.UP*0.7,point-Vector3.UP*0.65,1,[p.get_rid()])
		var hit := space.intersect_ray(ray)
		if hit.is_empty() or Vector3(hit.normal).y < 0.65:
			continue
		var destination := Vector3(hit.position) + Vector3.UP * 0.035
		var above := p.global_transform
		above.origin.y = maxf(destination.y + 0.14,p.global_position.y)
		if p.test_move(p.global_transform,above.origin - p.global_position):
			continue
		var across := destination - above.origin
		across.y = 0.0
		if p.test_move(above,across):
			continue
		p.global_position = above.origin + across
		p.move_and_collide(destination - p.global_position)
		p.velocity = Vector3.ZERO
		return true
	return false

func advance(peer: int, p: Node, delta: float) -> bool:
	if not riders.has(peer):
		return false
	var rider: Dictionary = riders[peer]
	var row: Dictionary = faces[rider.id]
	if p.jump_pending:
		var away: Vector3 = global_basis * row.plane.basis.z * float(rider.side)
		p.velocity = away * 3.8 + Vector3.UP * 5.7
		p.jump_pending = false
		release(peer)
		p.move_and_slide()
		p.grounded = p.is_on_floor()
		p.sampled_speed = Vector2(p.velocity.x,p.velocity.z).length()
		return true
	var prior: Vector3=p.global_position
	var feet: Vector3 = row.plane.affine_inverse() * to_local(p.global_position)
	var climb := -float(p.climb_axis)
	# W/S controls height; the remaining horizontal input moves along the face.
	var tangent: Vector3 = global_basis * row.plane.basis.x
	var direction: Vector2 = p.direction
	var lateral := sqrt(maxf(0.0,direction.length_squared()-climb*climb))
	var along := signf(direction.dot(Vector2(tangent.x,tangent.z))) * lateral
	if absf(along) > 0.05:
		var step := clampf(feet.x + along * 1.9 * delta,-row.width,row.width)-feet.x
		p.move_and_collide(tangent*step)
		feet = row.plane.affine_inverse() * to_local(p.global_position)
		rider.x = feet.x
	var next_y := clampf(feet.y + climb * CLIMB_SPEED * delta,-row.height-0.62,row.height+0.28)
	var shift := Vector3.UP * (next_y-feet.y)
	if shift.length_squared() > 0.0000001:
		var hit: KinematicCollision3D = p.move_and_collide(shift)
		if climb < 0 and hit and hit.get_normal().y >= 0.65:
			release(peer)
			return false
	rider.ledge_tick = maxf(0.0,float(rider.get("ledge_tick",0.0)) - delta)
	if climb > 0 and rider.ledge_tick <= 0.0 and next_y > float(rider.get("start_y",feet.y)) + 0.68:
		rider.ledge_tick = 0.12
		if _try_ledge(row,rider,p,minf(next_y,float(row.height))):
			release(peer)
			return false
	if climb < 0 and next_y <= -row.height-0.61:
		release(peer)
		return false
	p.velocity = Vector3.ZERO
	p.grounded = false
	var travel: Vector3=(p.global_position-prior)/maxf(delta,.0001)
	p.climb_side=travel.dot(p.global_basis.x)
	p.sampled_speed=travel.length()
	return true

func frame() -> Dictionary:
	var state := {}
	for peer in riders:
		var rider: Dictionary = riders[peer]
		state[peer] = [rider.id, rider.x, rider.side]
	return state

func apply_frame(state: Dictionary) -> void:
	riders.clear()
	for peer in state:
		var values: Array = state[peer]
		if values.size() == 3 and faces.has(values[0]):
			riders[peer] = {"id":values[0],"x":float(values[1]),"side":float(values[2])}
