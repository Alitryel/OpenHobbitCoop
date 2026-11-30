extends RefCounted
## PC pickup::OnAdvanceLogic follows the moving player for 0.5–1 second,
## adding a sine arc 100–200 source units high and aiming 50 units above the feet.
const SOURCE_SCALE := 0.017
const RADIUS := 200.0 * SOURCE_SCALE
const CONTACT_RADIUS := 63.2455532 * SOURCE_SCALE
const AIM := Vector3.UP * (50.0 * SOURCE_SCALE)
var active := {}
var _offers := {}

func consider(id: String, origin: Vector3, peer: int, feet: Vector3, vacuum: bool = true) -> void:
	if active.has(id): return
	var dist := origin.distance_squared_to(feet)
	var radius := RADIUS if vacuum else CONTACT_RADIUS
	if dist >= radius * radius: return
	var prior: Dictionary = _offers.get(id, {})
	if prior.is_empty() or dist < float(prior.d) or (dist == float(prior.d) and peer < int(prior.peer)):
		_offers[id] = {"peer":peer,"from":origin,"d":dist}

func claim() -> void:
	for id in _offers:
		var offer: Dictionary = _offers[id]
		active[id] = {"peer":offer.peer, "from":offer.from, "t":0.0,
			"duration":randf_range(0.5, 1.0), "lift":randf_range(100, 200) * SOURCE_SCALE}
	_offers.clear()

static func arc(from:Vector3, target:Vector3, fraction:float, lift:float)->Vector3:
	return from.lerp(target,fraction)+Vector3.UP*lift*sin(PI*fraction)

func advance(dt: float, members: Dictionary, find_visual: Callable, authority: bool) -> Dictionary:
	var arrived := {}
	for id in active.keys():
		var flight: Dictionary = active[id]
		var node := find_visual.call(id) as Node3D
		var member := members.get(flight.peer) as Node3D
		if not node or not member or member.global_position.distance_to(flight.from) > RADIUS * 2.5:
			if node: node.global_position = flight.from
			active.erase(id)
			continue
		flight.t = minf(1.0, float(flight.t) + dt / float(flight.duration))
		var fraction := float(flight.t)
		var target := member.global_position + AIM
		node.global_position = arc(flight.from,target,fraction,flight.lift)
		if authority and fraction >= 1.0:
			arrived[id] = int(flight.peer)
			node.global_position = flight.from
			active.erase(id)
	return arrived

func restore(incoming: Dictionary, find_visual: Callable) -> void:
	for id in active:
		if incoming.has(id): continue
		var node := find_visual.call(id) as Node3D
		if node: node.global_position = active[id].from
	active = incoming.duplicate(true)
	_offers.clear()
