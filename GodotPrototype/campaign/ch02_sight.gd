extends RefCounted
## Native Walls have independent movement and line-of-sight flags.

const WALLS := preload("res://campaign/ch02_data/sight_walls.json")
const SIGHT_LAYER := 1 << 28

var level: Node3D
var movement_only: Array[RID] = []

func setup(world: Node3D) -> void:
	level = world
	var sight_body := StaticBody3D.new()
	sight_body.name = "TrollSightWalls"
	sight_body.collision_layer = SIGHT_LAYER
	sight_body.collision_mask = 0
	for row: Dictionary in WALLS.data.sight_only:
		var box := BoxShape3D.new()
		box.size = level._v3(row.half).abs() * (2.0 * level.SOURCE_SCALE)
		var wall := CollisionShape3D.new()
		wall.shape = box
		wall.position = level._v3(row.p) * level.SOURCE_SCALE
		wall.rotation_degrees = level._v3(row.r)
		sight_body.add_child(wall)
	level.add_child(sight_body)
	for guid: String in WALLS.data.movement_only:
		var wall := level.get_object(guid) as CollisionObject3D
		if wall:
			movement_only.append(wall.get_rid())

func clear_line(eye: Vector3, target: Vector3, player: Node3D) -> bool:
	if eye.is_equal_approx(target):
		return true
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1 | SIGHT_LAYER)
	var exclude := movement_only.duplicate()
	if player is CollisionObject3D:
		exclude.append(player.get_rid())
	query.exclude = exclude
	return level.get_world_3d().direct_space_state.intersect_ray(query).is_empty()
