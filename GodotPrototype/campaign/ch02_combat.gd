extends RefCounted
## The server owns combat, including root travel, attack timing and damage.
const Body := preload("res://campaign/creature_body.gd")
var bodies := {}
const SCALE := 0.017
const MAX_HEALTH := 5
var capacity := MAX_HEALTH
const Death := preload("res://campaign/creature_death_fx.gd")
const DEATH_CUES := {"Wolf":"DeathWolf","BasicWaterLeaper":"DeathLeaper","ThornPod":"DeathPods"}
const CLIPS := {
	"Wolf":{"idle":"idle","travel":"run","strike":"bite","hurt":"flinchleft","dead":"death","speed":5.3},
	"BasicWaterLeaper":{"idle":"idle","travel":"run_med","strike":"leapattack","hurt":"flinch","dead":"death","speed":3.8},
	"ThornPod":{"idle":"Sleep","travel":"CombatIdle","strike":"Flingbig","hurt":"Flinch","dead":"Death","speed":0.0}}
var world:Node3D
var cast:Node3D
var enemies := {}
var records := {}
var vitals := {}
var vigorous := {}
var timers := {}
var windup := {}
var cooldown := {}
var recovery := {}
var swing_lock := {}
var sleeping:={}
var ground_homes := {}
var needs_support := true
var clock := 0.0
var step := 0.0

func setup(level:Node3D,actors:Node3D,rows:Dictionary) -> void:
	world=level
	cast=actors
	records=rows
	for id in rows:
		var mark:Node3D=cast.actor_by_guid(id)
		var size:float={"Wolf":2.78,"BasicWaterLeaper":2.22,"ThornPod":1.36}[rows[id].kind]
		bodies[id]=Body.attach(mark,id,rows[id].kind,size,Body.BODY_LAYER)
		if rows[id].kind=="BasicWaterLeaper":cast.follow_leaper(id,bodies[id])
		enemies[id]={"p":mark.position,"yaw":mark.rotation.y,"hp":int(rows[id].hp),"clip":CLIPS[rows[id].kind].idle,"serial":0,"hidden":false}
	world.get_tree().physics_frame.connect(_settle_spawns,CONNECT_ONE_SHOT)

func _settle_spawns() -> void:
	if not needs_support or not is_instance_valid(world):return
	needs_support=false
	for id in enemies:
		if records[id].kind=="ThornPod":continue
		var source:Vector3=world.source_to_world(world._v3(records[id].p))
		var floor_hit:=_ray(source+Vector3.UP*.5,source-Vector3.UP*18.)
		if floor_hit.is_empty():
			needs_support=true
			continue
		# Both Leaper groups have MinGroundDist = MaxGroundDist = 10.
		# The sluice raises the rafts and water, while their floor stays in the basin.
		ground_homes[id]=world.to_local(floor_hit.position)
		var row:Dictionary=enemies[id]
		if row.hp<=0:continue
		var mark:Node3D=cast.actor_by_guid(id)
		if row.serial==0:mark.position=ground_homes[id]
		else:
			var floor_now:=_ray(mark.global_position+Vector3.UP*.5,mark.global_position-Vector3.UP*18.)
			if not floor_now.is_empty():mark.global_position=floor_now.position
		row.p=mark.position

func set_capacity(value: int, level_up: bool) -> void:
	capacity = value
	for peer in vitals:
		vitals[peer] = capacity if level_up else mini(int(vitals[peer]), capacity)

func health(peer:int) -> int:
	return int(vitals.get(peer,capacity))

func heal(peer:int,amount:int) -> void:
	vitals[peer]=mini(capacity,health(peer)+amount)

func damage(peer:int,amount:int) -> void:
	var bonus:=int(vigorous.get(peer,0))
	var absorbed:=mini(amount,bonus)
	if absorbed>0:vigorous[peer]=bonus-absorbed
	vitals[peer]=maxi(0,health(peer)-amount+absorbed)

func drink_vigour(peer:int) -> void:
	# Inventory item 6, Vigor Health. Meridian adds 40 quarter-bubbles,
	# capped at the current maximum, then fills ordinary health.
	vigorous[peer]=mini(capacity,int(vigorous.get(peer,0))+10)
	vitals[peer]=capacity

func _clip(id:String,key:String,force:=false) -> void:
	var row:Dictionary=enemies[id]
	var clip:String=CLIPS[records[id].kind][key]
	if not force and row.clip==clip:return
	row.clip=clip
	row.serial+=1
	cast.clip(id,clip,key in ["travel","idle"])

func _death_length(id:String) -> float:
	var clip:String=CLIPS[records[id].kind].dead
	return cast.motions[id].animation_player.get_animation(clip).length

func _show_death(id:String,age:float,seek_clip:=false) -> void:
	bodies[id].collision_layer=0
	var duration:=_death_length(id)
	if seek_clip and age<duration:
		var player:AnimationPlayer=cast.motions[id].animation_player
		if not player.is_playing():player.play(CLIPS[records[id].kind].dead)
		player.seek(age,true)
	Death.show_at(cast.actor_by_guid(id),id,DEATH_CUES[records[id].kind],age,duration)

func _ray(a:Vector3,b:Vector3,player:Node3D=null) -> Dictionary:
	if a.is_equal_approx(b):return {}
	var query:=PhysicsRayQueryParameters3D.create(a,b,1)
	if player is CollisionObject3D:query.exclude=[player.get_rid()]
	return world.get_world_3d().direct_space_state.intersect_ray(query)

func _can_reach(mark:Node3D,player:Node3D) -> bool:
	return _ray(mark.global_position+Vector3.UP*0.75,player.global_position+Vector3.UP*0.75,player).is_empty()

func _pursue(id:String,goal:Vector3,motion:float,members:Dictionary) -> void:
	var row:Dictionary=enemies[id]
	var mark:Node3D=cast.actor_by_guid(id)
	var here:=mark.global_position
	var flat:=Vector3(goal.x-here.x,0,goal.z-here.z)
	if flat.length_squared()<0.001:return
	var heading:=flat.normalized()
	for turn in [0.0,0.65,-0.65,1.15,-1.15]:
		var direction:Vector3=heading.rotated(Vector3.UP,turn)
		var next:=here+direction*minf(flat.length(),motion)
		if not Body.clears_party(bodies[id],next,members):continue
		if not _ray(here+Vector3.UP*.65,next+direction*.25+Vector3.UP*.65).is_empty():continue
		var floor_hit:=_ray(next+Vector3.UP*.85,next-Vector3.UP*1.8)
		if floor_hit.is_empty() or floor_hit.normal.y<0.50:continue
		next=floor_hit.position
		mark.global_position=next
		mark.rotation.y=atan2(-direction.x,-direction.z)
		row.p=mark.position
		row.yaw=mark.rotation.y
		_clip(id,"travel")
		return
	_clip(id,"idle")

func advance(delta:float,members:Dictionary) -> Dictionary:
	if needs_support:_settle_spawns()
	clock+=delta
	step+=delta
	if step<0.10:return {}
	var dt:=minf(step,0.22)
	step=0.0
	var respawns:={}
	var event:={}
	for id in enemies:
		var row:Dictionary=enemies[id]
		var npc:Dictionary=records[id]
		var mark:Node3D=cast.actor_by_guid(id)
		if sleeping.has(id):continue
		if row.hp<=0:
			if not row.hidden and clock>=float(timers.get(id,0)):
				row.hidden=true
				mark.hide()
			continue
		if float(timers.get(id,0))>clock:continue
		if npc.kind=="Wolf" and not world.events.wolf_released(id): continue
		var near:=INF
		var target:=0
		for peer in members:
			var player:Node3D=members[peer]
			var dist:=player.global_position.distance_to(mark.global_position)
			if dist>=near or dist>float(npc.sight)*SCALE:continue
			if not _can_reach(mark,player):continue
			near=dist
			target=int(peer)
		if windup.has(id):
			var pending:Dictionary=windup[id]
			if clock<pending.at:continue
			windup.erase(id)
			var victim:int=pending.peer
			if not members.has(victim):continue
			var player:Node3D=members[victim]
			if player.global_position.distance_to(mark.global_position)>float(pending.radius) or not _can_reach(mark,player):continue
			if float(recovery.get(victim,0))>clock:continue
			recovery[victim]=clock+1.1
			damage(victim,1)
			if health(victim)<=0:
				vitals[victim]=capacity
				var owner:=world.get_parent()
				var safe:Vector3=world.spawn_point()
				if owner and owner.get("checkpoints") is Dictionary:safe=owner.checkpoints.get(victim,safe)
				respawns[victim]=safe
				recovery[victim]=clock+3
			event.text="Удар противника"
			continue
		var delay:=maxf(1.4,float(npc.delay))
		if row.clip==CLIPS[npc.kind].strike and cooldown.has(id):
			var strike:Animation=cast.motions[id].animation_player.get_animation(row.clip)
			if clock<float(cooldown[id])-delay+strike.length:continue
		if target==0:
			var home:Vector3=world.to_global(ground_homes.get(id,world._v3(npc.p)*SCALE))
			if npc.kind!="ThornPod" and mark.global_position.distance_squared_to(home)>1.5*1.5:
				_pursue(id,home,dt*float(CLIPS[npc.kind].speed)*.55,members)
			else:_clip(id,"idle")
			continue
		var target_node:Node3D=members[target]
		var radius:=float(npc.range)*SCALE
		if npc.kind=="ThornPod":radius=float(npc.sight)*SCALE
		if near<=radius and absf(target_node.global_position.y-mark.global_position.y)<=float(npc.reach)*SCALE:
			if float(cooldown.get(id,0))<=clock:
				var dir:=target_node.global_position-mark.global_position
				mark.rotation.y=atan2(-dir.x,-dir.z)
				row.yaw=mark.rotation.y
				_clip(id,"strike",true)
				# First Pain event in WATERLEAPER/leapattack and WOLF/bite.
				var contact:=20./30. if npc.kind=="BasicWaterLeaper" else (5./30. if npc.kind=="Wolf" else .48)
				windup[id]={"peer":target,"at":clock+contact,"radius":radius+.15}
				cooldown[id]=clock+delay
			else:
				_clip(id,"idle")
		elif npc.kind!="ThornPod": _pursue(id,target_node.global_position,dt*float(CLIPS[npc.kind].speed),members)
	for deadlines:Dictionary in [timers,cooldown,recovery,swing_lock]:
		for key in deadlines.keys():
			if float(deadlines[key])<=clock:deadlines.erase(key)
	if not respawns.is_empty():event.respawn=respawns
	return event

func attack(peer:int,player:Node3D,ranged:bool) -> Dictionary:
	if float(swing_lock.get(peer,0))>clock:return {}
	swing_lock[peer]=clock+(0.55 if ranged else 0.38)
	var reach:=16.0 if ranged else 3.0
	var best:=""
	var last:=reach
	for id in enemies:
		var mark:Node3D=cast.actor_by_guid(id)
		var dist:=mark.global_position.distance_to(player.global_position)
		if sleeping.has(id) or int(enemies[id].hp)<=0 or dist>last or not _can_reach(mark,player):continue
		if ranged and dist>2:
			var toward:=player.global_position.direction_to(mark.global_position)
			if -player.global_basis.z.dot(toward)<0.45:continue
		best=id
		last=dist
	if best.is_empty():return {}
	return hit(best,24 if ranged else 15,ranged)

func hit(best:String,damage:int,ranged:bool) -> Dictionary:
	if not enemies.has(best) or int(enemies[best].hp)<=0 or sleeping.has(best):return {}
	var row:Dictionary=enemies[best]
	var before:=int(row.hp)
	row.hp=maxi(0,before-damage)
	windup.erase(best)
	timers[best]=clock+(_death_length(best) if row.hp==0 else .45)
	_clip(best,"dead" if row.hp==0 else "hurt",true)
	if row.hp==0:
		row.death_at=clock
		_show_death(best,0)
		world._reward(int(records[best].courage))
	return {"hit_id":best,"previous_hp":before,"text":"Попадание камнем" if ranged else "Удар посохом"}

func snapshot() -> Dictionary:
	var actors:={}
	for id in enemies:
		var row:Dictionary=enemies[id]
		if row.serial==0:continue
		var pos:Vector3=row.p
		actors[id]=[[snappedf(pos.x,.01),snappedf(pos.y,.01),snappedf(pos.z,.01)],snappedf(row.yaw,.01),row.hp,row.clip,row.serial,row.hidden]
		if row.hp>0:
			var player:AnimationPlayer=cast.motions[id].animation_player
			var phase:=player.current_animation_position if player.is_playing() else player.get_animation(row.clip).length
			actors[id].append(snappedf(phase,1./30.))
		else:
			var limit:=maxf(_death_length(id),Death.duration(DEATH_CUES[records[id].kind]))
			actors[id].append(minf(limit+.01,snappedf(clock-float(row.get("death_at",clock-limit-.01)),.05)))
	return {"actors":actors,"level":capacity,"health":vitals.duplicate(),"vigour":vigorous.duplicate(),"clock":snappedf(clock,.1) if not (windup.is_empty() and timers.is_empty() and cooldown.is_empty() and recovery.is_empty()) else 0,
		"windup":windup.duplicate(true),"cooldown":cooldown.duplicate(),"recovery":recovery.duplicate(),"timers":timers.duplicate()}

func restore(state:Dictionary) -> void:
	if needs_support:_settle_spawns()
	capacity = int(state.get("level", capacity))
	vitals.clear()
	vigorous.clear()
	for key in state.get("vigour",{}):vigorous[int(key)]=int(state.vigour[key])
	for key in state.get("health",{}):vitals[int(key)]=int(state.health[key])
	clock=float(state.get("clock",0))
	swing_lock.clear()
	windup=state.get("windup",{}).duplicate(true)
	cooldown=state.get("cooldown",{}).duplicate()
	timers=state.get("timers",{}).duplicate()
	recovery.clear()
	for key in state.get("recovery",{}):recovery[int(key)]=state.recovery[key]
	for id in enemies:
		var row:Dictionary=enemies[id]
		var mark:Node3D=cast.actor_by_guid(id)
		var frame:Array=state.get("actors",{}).get(id,[])
		if frame.is_empty():
			if row.serial==0:continue
			Death.clear(mark)
			row.erase("death_at")
			row.hp=int(records[id].hp)
			row.serial=-1
			_clip(id,"idle",true)
			mark.position=ground_homes.get(id,world._v3(records[id].p)*SCALE)
			row.p=mark.position
			row.hidden=false
			mark.visible=not sleeping.has(id)
			bodies[id].collision_layer=Body.BODY_LAYER if mark.visible else 0
			continue
		mark.position=world._v3(frame[0])
		if frame.size()==6 and int(frame[2])>0 and records[id].kind!="ThornPod":
			# Older saves retained raw elevated spawn marks, with no grounded playhead.
			var floor_hit:=_ray(mark.global_position+Vector3.UP*.5,mark.global_position-Vector3.UP*18.)
			if not floor_hit.is_empty():mark.global_position=floor_hit.position
		mark.rotation.y=float(frame[1])
		if int(frame[2])>0 and mark.has_meta("defeat"):
			Death.clear(mark)
			row.erase("death_at")
		mark.visible=not bool(frame[5]) and not sleeping.has(id)
		bodies[id].collision_layer=Body.BODY_LAYER if mark.visible and int(frame[2])>0 else 0
		var new_clip:bool=row.serial!=int(frame[4]) or row.clip!=frame[3]
		var looping:bool=frame[3] in [CLIPS[records[id].kind].idle,CLIPS[records[id].kind].travel]
		if new_clip:cast.clip(id,frame[3],looping)
		if frame.size()>6 and int(frame[2])>0:
			var ap:AnimationPlayer=cast.motions[id].animation_player
			var phase:=float(frame[6])
			if ap.is_playing():
				var drift:=phase-ap.current_animation_position
				if looping:drift=wrapf(drift,-ap.current_animation_length*.5,ap.current_animation_length*.5)
				if new_clip or absf(drift)>.19:ap.seek(phase,true)
		row.merge({"p":mark.position,"yaw":mark.rotation.y,"hp":int(frame[2]),"clip":str(frame[3]),"serial":int(frame[4]),"hidden":bool(frame[5])},true)
		if row.hp<=0:
			var age:float=frame[6] if frame.size()>6 else (10.0 if row.hidden else maxf(0,1.25-float(timers.get(id,clock+1.25))+clock))
			row.death_at=clock-age
			_show_death(id,age,true)
			if sleeping.has(id) or row.hidden:mark.hide()

func set_leapers_active(active:bool) -> void:
	for id in records:
		if records[id].get("layer")!="AREA2_LEAPERLOAD":continue
		var mark:Node3D=cast.actor_by_guid(id)
		if active:sleeping.erase(id)
		else:sleeping[id]=true
		mark.visible=active and not enemies[id].hidden
		bodies[id].collision_layer=Body.BODY_LAYER if mark.visible and enemies[id].hp>0 else 0
