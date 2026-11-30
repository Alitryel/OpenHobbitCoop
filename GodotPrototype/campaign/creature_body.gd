extends RefCounted
## Horizontal clearance in native EXPORT units. Kept separate from render scale.
const SPACE := {"Wolf":40,"BasicWaterLeaper":45,"ThornPod":40,"Goblin Slave":40,"WarDwarf":45,"Goblin Bolg":200}
const BODY_LAYER := 4

static func attach(mark:Node3D, id:String, kind:String, height:float, layer:int) -> StaticBody3D:
	var body:=StaticBody3D.new()
	body.name="CreatureBody"
	body.add_to_group("character_obstacle")
	body.set_meta("melee_target",id)
	var capsule:=CapsuleShape3D.new()
	var radius:=float(SPACE.get(kind,50))*.017
	capsule.radius=radius
	capsule.height=maxf(2.0*radius,height)
	var hit:=CollisionShape3D.new()
	hit.shape=capsule
	if kind=="Wolf":
		hit.rotation.x=PI/2
		hit.position.y=radius
	else:
		hit.position.y=capsule.height*.5
	body.add_child(hit)
	mark.add_child(body)
	body.collision_layer=layer if mark.visible else 0
	return body

static func clears_party(body:StaticBody3D, destination:Vector3, members:Dictionary) -> bool:
	var hit:=body.get_child(0) as CollisionShape3D
	var capsule:=hit.shape as CapsuleShape3D
	var centre:=hit.global_position
	var axis:=hit.global_basis.y.normalized()*maxf(0,capsule.height*.5-capsule.radius)
	var travel:=destination-body.global_position
	for player in members.values():
		if not player is CharacterBody3D:continue
		var foot:Vector3=player.global_position
		if absf(centre.y-foot.y-.75)>absf(axis.y)+capsule.radius+.75:continue
		var p:=Vector2(foot.x,foot.z)
		var a:=Vector2(centre.x-axis.x,centre.z-axis.z)
		var b:=Vector2(centre.x+axis.x,centre.z+axis.z)
		var shift:=Vector2(travel.x,travel.z)
		var now:=a if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(p,a,b)
		var next:=a+shift if a.is_equal_approx(b) else Geometry2D.get_closest_point_to_segment(p,a+shift,b+shift)
		if next.distance_to(p)<capsule.radius+.42 and next.distance_squared_to(p)<now.distance_squared_to(p):
			return false
	return true

