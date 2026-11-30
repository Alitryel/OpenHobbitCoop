extends "res://ch01_climbing.gd"

func _climbing_data()->Dictionary: return get_parent().STORY.data

func _ready() -> void:
	var world:=get_parent()
	for row in _climbing_data().climb_faces:
		var rotation:=Basis(Vector3.UP,deg_to_rad(row.r[1]))
		faces[row.guid]={"plane":Transform3D(rotation,world._v3(row.p)*SCALE),"width":row.half[0]*SCALE,
			"height":row.half[1]*SCALE,"offset":row.half[2]*SCALE+PLAYER_CLEARANCE}
	for r in _climbing_data().ladders:
		var placed:Node3D=world.get_object(r.guid)
		if not placed:continue
		var low:Vector3=world._v3(r.lo)
		var high:Vector3=world._v3(r.hi)
		var mid:=(low+high)*.5
		var bottom:=to_local(placed.to_global(Vector3(mid.x,mid.y,low.z)))
		var top:=to_local(placed.to_global(Vector3(mid.x,mid.y,high.z)))
		var up:=bottom.direction_to(top)
		var tangent:=placed.transform.basis.x.normalized()
		var normal:=tangent.cross(up).normalized()
		var frame:=Transform3D(Basis(tangent,up,normal).orthonormalized(),(bottom+top)*.5)
		faces[r.guid]={"plane":frame,"width":(high.x-low.x)*.5,"height":bottom.distance_to(top)*.5,"offset":PLAYER_CLEARANCE+.1,"ladder":true}

func advance(peer:int,p:Node,delta:float) -> bool:
	if not riders.has(peer):return false
	var rider:Dictionary=riders[peer]
	var face:Dictionary=faces[rider.id]
	if not face.get("ladder"):return super(peer,p,delta)
	var pose:Transform3D=face.plane
	if p.jump_pending:
		p.jump_pending=false
		p.velocity=global_basis*pose.basis.z*float(rider.side)*2.8+Vector3.UP*5.5
		release(peer)
		p.move_and_slide()
		return true
	var here:Vector3=pose.affine_inverse()*to_local(p.global_position)
	var climb:float=-p.climb_axis
	var height:=clampf(here.y+climb*CLIMB_SPEED*delta,-float(face.height)-.3,float(face.height)+.1)
	if absf(height-here.y)>.00001:
		p.move_and_collide(global_basis*pose.basis.y*(height-here.y))
	if climb>0 and height>=float(face.height)-.1:
		# Step forward beyond the ladder's top only if the environment supports it.
		if _try_ledge(face,rider,p,float(face.height)):release(peer)
	elif climb<0 and height<=-float(face.height)-.29:release(peer)
	p.grounded=false
	p.sampled_speed=absf(climb)*CLIMB_SPEED
	p.velocity=Vector3.ZERO
	return true

func restore(state:Dictionary) -> void:
	riders.clear()
	for key in state:
		var row:Dictionary=state[key]
		if faces.has(row.id):riders[int(key)]=row.duplicate()
