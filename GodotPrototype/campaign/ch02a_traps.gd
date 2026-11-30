extends RefCounted
var world:Node3D
var slots:={}
var active:={}
var occupied:={}
var struck:={}
var shape_id:={}
var since:=0.
var sampled:=0
func setup(stage:Node3D)->void:
	world=stage
	for group:String in stage.STORY.data.traps:
		var nodes:=[]
		for id:String in stage.STORY.data.traps[group]:
			var node:Node3D=stage.get_object(id)
			if node: nodes.append({"node":node,"rest":node.transform});shape_id[node]=group
		slots[group]=nodes
func update(delta:float,members:Dictionary)->Dictionary:
	since+=delta
	if since<.045:return {}
	since=0.
	for group:String in slots:
		var inside:=false
		for player:Node3D in members.values():
			if world._inside_zone(group,player.global_position):inside=true;break
		if inside and not occupied.has(group) and not active.has(group):
			active[group]=0.
			struck[group]={}
			world.sound.effect("WOODSPIKEEJECT")
		if inside:occupied[group]=true
		else:occupied.erase(group)
	if active.is_empty():return {}
	for peer:int in members:
		var p:CharacterBody3D=members[peer]
		if not p or p.get_child_count()==0:continue
		var shape:CollisionShape3D
		for child in p.get_children():
			if child is CollisionShape3D:shape=child;break
		if not shape or not shape.shape:continue
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=shape.shape;query.transform=shape.global_transform;query.collision_mask=1;query.margin=.095
		for h in world.get_world_3d().direct_space_state.intersect_shape(query,20):
			var key:String=shape_id.get(h.collider,"")
			if not active.has(key) or struck[key].has(peer) or active[key]>.95:continue
			struck[key][peer]=true
			world.combat.damage(peer,1)
			if world.combat.health(peer)<=0:
				world.combat.vitals[peer]=world.combat.capacity
				return {"respawn":{peer:world.checkpoint()},"text":"Ловушка с шипами"}
			return {"text":"Ловушка с шипами"}
	return {}

func sample(delta:float)->void:
	var clip:Dictionary=world.STORY.data.trap_clip
	for key in active.keys():
		active[key]=float(active[key])+delta
		var frame:=minf(float(active[key])*30.,clip.rotations.size()-1)
		var i:=floori(frame);var j:=mini(i+1,clip.rotations.size()-1)
		var q:Quaternion=world._quat(clip.rotations[i]).slerp(world._quat(clip.rotations[j]),frame-i)
		var pivot:Vector3=world._v3(clip.pivot)*(100.*world.SOURCE_SCALE)
		var turn:=Basis(q*world._quat(clip.rotations[0]).inverse())
		var displacement:Vector3=(world._v3(clip.translations[i]).lerp(world._v3(clip.translations[j]),frame-i)-world._v3(clip.translations[0]))*(100.*world.SOURCE_SCALE)
		for r:Dictionary in slots[key]:r.node.transform=r.rest*Transform3D(turn,pivot+displacement-turn*pivot)
		if frame>=clip.rotations.size()-1:
			active.erase(key);struck.erase(key)
func state()->Dictionary:
	var result:={}
	for key in active:result[key]=snappedf(active[key],.05)
	return result
func restore(frame:Dictionary)->void:
	for key in active.keys():
		if not frame.has(key):
			for r:Dictionary in slots[key]:r.node.transform=r.rest
			active.erase(key);struck.erase(key)
	for key in frame:
		if not slots.has(key):continue
		if not active.has(key) or absf(float(active[key])-float(frame[key]))>.15:active[key]=float(frame[key])
		if not struck.has(key):struck[key]={}
