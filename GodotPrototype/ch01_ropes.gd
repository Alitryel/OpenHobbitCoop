extends Node3D

const DATA := preload("res://ch01_world/ropes.json")
const SCALE := 0.017
var ropes := {}
var riders := {}
var last_released := {}

func _ready() -> void:
	for id in DATA.data:
		var row: Dictionary = DATA.data[id]
		var origin := Vector3(row.anchor[0],row.anchor[1],row.anchor[2]) * SCALE
		var length: float = row.length * SCALE
		var pivot := Node3D.new()
		pivot.position = origin
		add_child(pivot)
		var mesh := CylinderMesh.new()
		mesh.top_radius = row.radius * SCALE
		mesh.bottom_radius = mesh.top_radius
		mesh.height = length
		mesh.radial_segments = 8
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://ch01_world/textures/%s.png" % row.texture)
		mat.uv1_scale = Vector3(1, row.length / row.tiling, 1)
		mesh.material = mat
		var visual := MeshInstance3D.new()
		visual.mesh = mesh
		visual.position.y = -length * 0.5
		pivot.add_child(visual)
		ropes[id] = {"pivot":pivot, "length":length, "owner":0}

func nearest(at: Vector3) -> String:
	var chest := at + Vector3.UP * 0.9
	for id in ropes:
		var row: Dictionary = ropes[id]
		if row.owner != 0: continue
		var pivot: Node3D = row.pivot
		var along := clampf(pivot.global_position.y - chest.y, 0, row.length)
		var grab := pivot.to_global(Vector3.DOWN * along)
		if grab.distance_squared_to(chest) < 1.15: return id
	return ""

func grab(id: String, peer: int, player: Node3D) -> void:
	if nearest(player.global_position) != id or riders.has(peer): return
	var row: Dictionary = ropes[id]
	row.owner = peer
	var pivot: Node3D = row.pivot
	var height := clampf(pivot.global_position.y-player.global_position.y-0.9, 0.25, row.length)
	riders[peer] = {"id":id, "height":height, "lean":Vector2.ZERO, "velocity":Vector2.ZERO}

func release(peer: int) -> void:
	if not riders.has(peer): return
	last_released[peer]=riders[peer].id
	var row: Dictionary = ropes[riders[peer].id]
	row.owner = 0
	row.pivot.rotation = Vector3.ZERO
	riders.erase(peer)

func catch_jump(peer:int, p:CharacterBody3D) -> void:
	if p.grounded:
		last_released.erase(peer)
		return
	if riders.has(peer) or p.traversal.mode not in ["","pole_plant"] or p.traversal.wet: return
	var id:=nearest(p.global_position)
	if not id.is_empty() and last_released.get(peer,"")!=id:
		grab(id,peer,p)
		p.traversal.reset()
		p.jump_pending=false

func advance(peer: int, p: Node, delta: float) -> bool:
	if not riders.has(peer): return false
	var rider: Dictionary = riders[peer]
	var row: Dictionary = ropes[rider.id]
	if p.jump_pending:
		var swing: Vector2 = rider.velocity
		release(peer)
		p.velocity = Vector3(p.direction.x*5.0 + swing.x, 6.1, p.direction.y*5.0 + swing.y)
		p.jump_pending = false
		p.grounded = false
		p.move_and_slide()
		return true
	var old_height:float=rider.height
	rider.height = clampf(rider.height + p.climb_axis * 2.7 * delta, 0.25, row.length)
	var lean: Vector2 = rider.lean
	var vel: Vector2 = rider.velocity
	# W/S moves the hands along the rope. At full climb input a long vine
	# should not also push the body several metres under the next ledge.
	var sway_input:Vector2=p.direction*(1.-.78*absf(p.climb_axis))
	vel += (sway_input * 1.8 - lean * 3.4 - vel * 0.78) * delta
	rider.lean = (lean + vel * delta).limit_length(0.49)
	rider.velocity = vel
	row.pivot.rotation = Vector3(-rider.lean.y, 0, rider.lean.x)
	var desired:Vector3=row.pivot.to_global(Vector3.DOWN*rider.height)-Vector3.UP*.9
	var travel:Vector3=desired-p.global_position
	if travel.length_squared()>.0000001:
		var hit:KinematicCollision3D=p.move_and_collide(travel)
		if hit:
			var part:=clampf(hit.get_travel().length()/travel.length(),0.,1.)
			rider.height=lerpf(old_height,rider.height,part)
			rider.lean=lean.lerp(rider.lean,part)
			rider.velocity=Vector2.ZERO
			row.pivot.rotation=Vector3(-rider.lean.y,0,rider.lean.x)
	p.velocity = Vector3.ZERO
	p.sampled_speed = absf(p.climb_axis)*2.7
	p.grounded = false
	return true

func frame() -> Dictionary:
	var snapshot := {}
	for peer in riders:
		var row: Dictionary = ropes[riders[peer].id]
		var rider:Dictionary=riders[peer]
		snapshot[peer] = [rider.id,row.pivot.rotation,rider.height,rider.lean,rider.velocity]
	return snapshot

func apply_frame(snapshot: Dictionary) -> void:
	for peer in riders.keys():
		if not snapshot.has(peer) or riders[peer].id!=snapshot[peer][0]: release(peer)
	for peer in snapshot:
		var id: String = snapshot[peer][0]
		if not ropes.has(id): continue
		var pose:Array=snapshot[peer]
		riders[peer] = {"id":id,"height":float(pose[2]) if pose.size()>2 else float(ropes[id].length)*.5,"lean":pose[3] if pose.size()>3 else Vector2.ZERO,"velocity":pose[4] if pose.size()>4 else Vector2.ZERO}
		ropes[id].owner = peer
		ropes[id].pivot.rotation = snapshot[peer][1]

