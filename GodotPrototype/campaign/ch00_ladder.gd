extends RefCounted
## The real ladder mesh is lowered into the floor by the native 61-frame clip.
const GRIP_Z := .58
const SPEED := 2.35
var stage:Node3D
var body:Node3D
var x_limit:=.8
var top:=8.31
var released:={}

func bind(world:Node3D) -> void:
	stage=world
	body=stage.objects[stage.LADDER]
	var mesh:MeshInstance3D=body.get_child(0)
	var box:=mesh.get_aabb()
	top=box.end.y
	x_limit=maxf(.3,box.size.x*.5-.18)

func advance(peer:int,p:CharacterBody3D,dt:float,riders:Dictionary) -> bool:
	var local:=body.to_local(p.global_position)
	var move:Vector2=p.direction
	var into:float=-Vector3(move.x,0,move.y).dot(body.global_basis.z)
	var pressure:float=-p.climb_axis
	if not riders.has(peer):
		if released.has(peer):
			if absf(pressure)<.1 or signf(pressure)!=float(released[peer]):released.erase(peer)
			else:return false
		if absf(local.x)>x_limit+.4 or absf(pressure)<.24:return false
		var from_ground:=pressure>0 and into>.30 and local.z>=-.1 and local.z<=GRIP_Z+.65 and local.y<top-.2
		var from_deck:=pressure<0 and into<-.22 and local.y>=top-.5 and local.y<=top+.55 and local.z>=-1.20 and local.z<=GRIP_Z+.5
		if not from_ground and not from_deck:return false
		var x:=clampf(local.x,-x_limit,x_limit)
		var start:=body.to_global(Vector3(x,minf(local.y,top+.05),GRIP_Z))
		# From the deck the character has to clear the lip before descending.
		if from_deck:start.y=maxf(start.y,p.global_position.y+.10)
		var shift:=start-p.global_position
		if p.test_move(p.global_transform,shift):return false
		p.global_position=start
		local=body.to_local(start)
		riders[peer]={"x":x}
	if p.jump_pending:
		p.jump_pending=false
		riders.erase(peer)
		released[peer]=signf(pressure)
		p.velocity=body.global_basis.z*3.4+Vector3.UP*5.5
		p.move_and_slide()
		return true
	var row:Dictionary=riders[peer]
	var next:=clampf(local.y+pressure*SPEED*dt,.03,top+.18)
	var goal:=body.to_global(Vector3(float(row.x),next,GRIP_Z))
	var hit:=p.move_and_collide(goal-p.global_position)
	p.velocity=Vector3.ZERO
	p.grounded=false
	p.rotation.y=atan2(body.global_basis.z.x,body.global_basis.z.z)
	p.sampled_speed=absf(pressure)*SPEED
	if pressure<0 and ((hit and hit.get_normal().y>.5) or next<=.031):
		riders.erase(peer)
		released[peer]=-1
		p.grounded=true
	elif pressure>0 and next>=top+.12:
		var landing:=body.to_global(Vector3(float(row.x),top+.5,-.78))
		var query:=PhysicsRayQueryParameters3D.create(landing,landing-Vector3.UP*1.15,1,[p.get_rid()])
		var floor_hit:=p.get_world_3d().direct_space_state.intersect_ray(query)
		if not floor_hit.is_empty() and floor_hit.normal.y>.55:
			var pos:Vector3=floor_hit.position+Vector3.UP*.06
			var horizontal:=Vector3(pos.x,p.global_position.y,pos.z)-p.global_position
			if not p.test_move(p.global_transform,horizontal):
				p.global_position+=horizontal
				p.move_and_collide(Vector3.UP*(pos.y-p.global_position.y))
				riders.erase(peer)
				released[peer]=1
				p.grounded=true
	return true
