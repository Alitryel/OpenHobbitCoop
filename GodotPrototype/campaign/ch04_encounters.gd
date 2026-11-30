extends RefCounted
## Links 16–18 react to the charging monster, never to Bilbo inside a column.
var world:Node3D
var cast:Node3D
var units:Dictionary={}
var columns:Dictionary={}
var timing:=0.
var troll_mode:=""
var troll_time:=0.
var direction:=Vector3.ZERO
var target_peer:=0
var wave:=false
var invulnerability:={}
const TROLL:="0D8AD40C_C9071800"
const SPAWN_WOLVES:=["C4CD79CD_27E49000","C4CD79CD_27E4FC01","C4CD7290_E16CD801","C4CD7290_E16CF801"]
const WOLF_MARKS:=["C4CD7791_15D17C00","C4CD7791_15D1E401","C4CD7791_15D21401","C4CD7791_15D23401"]
const TROLL_RESTART:=["C0CFA88D_37974C01","C0CFA88D_37992801","C0CFA88D_379C6001"]
func setup(level:Node3D,actors:Node3D)->void:
	world=level
	cast=actors
	for id in cast.bodies:
		var row:Dictionary=cast.records[id]
		var p:Node3D=cast.actor_by_guid(id)
		units[id]={"hp":int(row.hp),"on":bool(p.visible and id!=TROLL),"p":p.position,"yaw":p.rotation.y,"clip":"","cool":0.0}
		cast.set_active(id,units[id].on)
func _place(id:String,p:Vector3)->void:
	var node:Node3D=cast.actor_by_guid(id)
	node.position=p
	units[id].p=p
func _active(id:String,on:bool)->void:
	units[id].on=on
	cast.set_active(id,on)
func _clip(id:String,key:String,fallback:String="",loop:=true)->void:
	var r:Dictionary=units[id]
	if r.clip==key:return
	r.clip=key
	cast.play(id,[key,fallback],loop)
func start_troll()->void:
	troll_mode="watch"
	troll_time=1.
	_active(TROLL,true)
func ambush_wolves()->void:
	for i in SPAWN_WOLVES.size():
		var id:String=SPAWN_WOLVES[i]
		if units.has(id):
			_place(id,world._v3(world.CHAPTER.data.zones[WOLF_MARKS[i]].p)*.017)
			_active(id,true)
func start_goblins()->void:
	if wave:return
	wave=true
	var last_marks:={}
	var cinema:Dictionary=world.MOVIES.data.scenes["Cine11 Gandalf and Bilbo Reunited"]
	for event in cinema.events:
		if event.get("track","")!="" and event.who in cast.goblins:
			var track:Array=world.MOVIES.data.roots[event.track]
			last_marks[event.who]=world._v3(track.back())*.017
	for i in mini(4,cast.goblins.size()):
		var id:String=cast.goblins[i]
		if last_marks.has(id):_place(id,last_marks[id])
		_active(id,true)
func cleared()->bool:
	if not wave:return false
	for id in cast.goblins:
		if units[id].hp>0:return false
	return true
func after_column(number:int)->void:
	if columns.size()==3:
		_active(TROLL,false)
		troll_mode=""
		return
	_place(TROLL,world._v3(world.CHAPTER.data.zones[TROLL_RESTART[number-1]].p)*.017)
	troll_mode="watch"
	troll_time=1.3
func _nearest(members:Dictionary,node:Node3D,limit:float)->int:
	var result:=0
	for id in members:
		var p:Node3D=members[id]
		var d:=node.global_position.distance_to(p.global_position)
		if d<limit:
			limit=d
			result=int(id)
	return result
func _walk(id:String,heading:Vector3,shift:float)->bool:
	if heading.length_squared()<.001:return false
	var node:Node3D=cast.actor_by_guid(id)
	var pos:=node.global_position
	var origin:=pos+Vector3.UP*.85
	var nose:=pos+heading*(shift+.2)
	var state:=world.get_world_3d().direct_space_state
	if state.intersect_ray(PhysicsRayQueryParameters3D.create(origin,nose+Vector3.UP*.85,1)):return false
	var next:=pos+heading*shift
	var floor_hit:=state.intersect_ray(PhysicsRayQueryParameters3D.create(next+Vector3.UP*1.3,next-Vector3.UP*2.5,1))
	if floor_hit.is_empty() or floor_hit.normal.y<.42:return false
	_place(id,world.to_local(floor_hit.position))
	node.rotation.y=atan2(-heading.x,-heading.z)
	units[id].yaw=node.rotation.y
	return true
func _damage(peer:int)->Dictionary:
	if float(invulnerability.get(peer,0))>0:return {}
	invulnerability[peer]=1.15
	world.combat.damage(peer,1)
	if world.combat.health(peer)>0:return {"text":"Удар противника"}
	world.combat.vitals[peer]=world.combat.capacity
	var game:=world.get_parent()
	var safe:Vector3=world.spawn_point()
	if game.get("checkpoints") is Dictionary:safe=game.checkpoints.get(peer,safe)
	return {"respawn":{peer:safe},"text":"Возвращение к последнему постаменту"}
func _troll(delta:float,members:Dictionary)->Dictionary:
	if troll_mode=="":return {}
	var actor:Node3D=cast.actor_by_guid(TROLL)
	troll_time=maxf(0,troll_time-delta)
	if troll_mode=="watch":
		target_peer=_nearest(members,actor,45.)
		if target_peer==0 or troll_time>0:return {}
		var d:Vector3=members[target_peer].global_position-actor.global_position
		d.y=0
		direction=d.normalized()
		actor.rotation.y=atan2(-direction.x,-direction.z)
		units[TROLL].yaw=actor.rotation.y
		troll_mode="windup"
		troll_time=.85
		_clip(TROLL,"Roar","Alert",false)
		return {}
	if troll_mode=="windup":
		if troll_time>0:return {}
		troll_mode="charge"
		troll_time=3.8
		_clip(TROLL,"ChargeAttack","Run",false)
	var next:=actor.global_position+direction*(delta*9.)
	for i in range(1,4):
		var key:="pillar"+str(i)
		if columns.has(key):continue
		var guid:String=world.CHAPTER.data.markers[key].id
		if world._in_zone(next+Vector3.UP*2.0,guid):
			columns[key]=true
			units[TROLL].hp=maxi(0,int(units[TROLL].hp)-1000)
			world.set_object_active(world.CHAPTER.data.pillars[i-1],false)
			troll_mode="impact"
			_clip(TROLL,"Flinch","Idle",false)
			world._speaker_peer=target_peer
			return world._film("BT Hits Pillar "+str(i),[],members.get(target_peer))
	if troll_time<=0 or not _walk(TROLL,direction,delta*9.):
		troll_mode="watch"
		troll_time=1.35
		_clip(TROLL,"Idle")
		return {}
	for peer in members:
		if actor.global_position.distance_squared_to(members[peer].global_position)<3.1*3.1:return _damage(peer)
	return {}
func advance(delta:float,members:Dictionary)->Dictionary:
	for peer in invulnerability.keys():
		invulnerability[peer]=maxf(0,float(invulnerability[peer])-delta)
	var result:=_troll(delta,members)
	if not result.is_empty():return result
	timing+=delta
	if timing<.1:return {}
	var dt:=minf(timing,.22)
	timing=0
	for id in units:
		var u:Dictionary=units[id]
		if not u.on or id==TROLL:continue
		u.cool=maxf(0,u.cool-dt)
		if u.hp<=0:
			if u.cool<=0:_active(id,false)
			continue
		var node:Node3D=cast.actor_by_guid(id)
		var peer:=_nearest(members,node,21.)
		if peer==0:continue
		var p:Node3D=members[peer]
		var flat:=p.global_position-node.global_position
		if absf(flat.y)>6.:continue
		flat.y=0
		var goblin:bool=id in cast.goblins or str(cast.records[id].kind).begins_with("Imp ")
		if flat.length()<1.9 and absf(p.global_position.y-node.global_position.y)<2.:
			if u.cool<=0:
				_clip(id,"s_left" if goblin else "bite","attack",false)
				u.cool=1.55
				result=_damage(peer)
		elif _walk(id,flat.normalized(),dt*(3.5 if goblin else 4.7)):_clip(id,"run","walk")
		else:_clip(id,"idle","standidle")
	return result
func contact(p:Node3D,id:String,damage:int,ranged:=false)->Dictionary:
	if not units.has(id) or not units[id].on or int(units[id].hp)<=0 or id==TROLL:return {}
	var actor:Node3D=cast.actor_by_guid(id)
	if actor.global_position.distance_to(p.global_position)>(75.0 if ranged else 3.15):return {}
	if not ranged and not world.combat._can_reach(actor,p):return {}
	var before:=int(units[id].hp)
	units[id].hp=maxi(0,before-damage)
	if units[id].hp<=0:
		_clip(id,"death","die",false)
		cast.bodies[id].collision_layer=0
		units[id].cool=1.25
		var kind:String=cast.records[id].kind
		if kind.begins_with("Imp "):world._reward(3)
		else:world._reward(int({"Bat":10,"Wolf":9,"StormWolf":50,"Goblin Guard":30}.get(kind,0)))
		if id in cast.goblins:
			var i:int=cast.goblins.find(id)
			if i<4:
				var next:String=cast.goblins[[7,4,5,6][i]]
				var zone:String="Goblin Slave Spawn Loc 002" if i%2==0 else "Goblin Slave Spawn Loc 001"
				for row in world.CHAPTER.data.zones.values():
					if row.name==zone:
						_place(next,world._v3(row.p)*.017)
						break
				_active(next,true)
	else:_clip(id,"flinch","flinchleft",false)
	return {"hit_id":id,"previous_hp":before}
func swing(p:Node3D)->Dictionary:
	var best:=""
	var dist:=3.15
	for id in units:
		if not units[id].on or units[id].hp<=0 or id==TROLL:continue
		var d:float=cast.actor_by_guid(id).global_position.distance_to(p.global_position)
		if d<dist:
			dist=d
			best=id
	return contact(p,best,15) if best!="" else {}
func enemy_status(id:String)->Dictionary:
	if not units.has(id):return {}
	return {"body":cast.bodies[id],"hp":int(units[id].hp),"maximum":int(cast.records[id].hp)}
func goblin_distance(at:Vector3)->float:
	var d:=INF
	for id in units:
		if id not in cast.goblins and not str(cast.records[id].kind).begins_with("Imp "):continue
		if units[id].on and units[id].hp>0:d=minf(d,cast.actor_by_guid(id).global_position.distance_to(at))
	return d
func pack()->Dictionary:
	var data:={}
	for id in units:
		var u:Dictionary=units[id]
		var p:Vector3=u.p
		data[id]=[[p.x,p.y,p.z],u.yaw,u.hp,u.on,u.clip,snappedf(u.cool,.05)]
	return {"units":data,"wave":wave,"columns":columns.duplicate(),"mode":troll_mode,"time":troll_time,"dir":[direction.x,0,direction.z],"target":target_peer}
func unpack(data:Dictionary)->void:
	for id in data.get("units",{}):
		if not units.has(id):continue
		var row:Array=data.units[id]
		_place(id,world._v3(row[0]))
		cast.actor_by_guid(id).rotation.y=row[1]
		units[id].yaw=row[1]
		units[id].hp=int(row[2])
		_active(id,bool(row[3]))
		if units[id].hp<=0:cast.bodies[id].collision_layer=0
		if str(row[4])!="":_clip(id,str(row[4]),"idle",row[4] not in ["death","bite","s_left","ChargeAttack"])
		units[id].cool=float(row[5])
	columns=data.get("columns",{}).duplicate()
	for i in range(1,4):world.set_object_active(world.CHAPTER.data.pillars[i-1],not columns.has("pillar"+str(i)))
	wave=bool(data.get("wave",false))
	troll_mode=str(data.get("mode",""))
	troll_time=float(data.get("time",0))
	direction=world._v3(data.get("dir",[0,0,0]))
	target_peer=int(data.get("target",0))

