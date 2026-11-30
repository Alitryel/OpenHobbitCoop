extends RefCounted
## Execute the movement, turn-to and action goals attached to the three camp NPCs.
const START := {"Troll_Tom":"LeafSit","Troll_Bill":"Sitting Down","Troll_Bert":"Mutton"}
const CAUGHT := {"Troll_Bert":"Bert Caught Cin","Troll_Bill":"Bill Caught Cin","Troll_Tom":"Tom Caught Cin"}
# Vertical midpoints of the native local bounds (all three trolls 0..325, Bilbo 0..100).
const TROLL_SIGHT_HEIGHT := 162.5 * 0.017
const PARTY_SIGHT_HEIGHT := 50.0 * 0.017
var world:Node3D
var sight := preload("res://campaign/ch02_sight.gd").new()
var records:={}
var home_yaw:={}
var states:={}
var inside:={}
# A heard location is only a best guess. Only an identified enemy enters Attack.
const SENSE_INTERVAL := 0.5
const BEST_GUESS_LIMIT := 1000.0 * .017
const ALERT_VOICE := {"Troll_Bert":"VOICE_BERT_02_01","Troll_Bill":"VOICE_WILLIAM_02_01","Troll_Tom":"VOICE_TOM_02_17"}
var noticed:={}
var warnings:={}
var hostile:=false
var legacy_camp:=false
var sense_in:=0.0
var alert_number:=0
var alert_speaker:=""
var received_state:=false
var arrivals:={}
var clock:=0.0

func setup(level:Node3D) -> void:
	world=level
	sight.setup(level)
	for row in world.STORY.data.npcs:
		if START.has(row.name):
			records[row.id]=row
			home_yaw[row.id]=world.cast.actor_by_guid(row.id).rotation.y

func _select(id:String,goal:String) -> void:
	_calm(id)
	var node:Node3D=world.cast.actor_by_guid(id)
	states[id]={"goal":goal,"index":0,"wait":0.0,"entered":false,"clip":"","clip_time":0.,"loop":false,"p":node.position,"yaw":node.rotation.y}

func reset_camp() -> void:
	hostile=false
	legacy_camp=false
	warnings.clear()
	sense_in=0.0
	alert_speaker=""
	noticed.clear()
	inside.clear()
	for key in ["NEW Tom Path Switch Cin","NEW Bert Path Switch Cin"]:world._visit.erase(key)
	for id:String in records:
		var mark:Node3D=world.cast.actor_by_guid(id)
		var placement:Dictionary=world.FILMS.data.camp_marks.get(id,{})
		mark.position=world._v3(records[id].p)*world.SOURCE_SCALE
		mark.rotation.y=home_yaw[id]
		if not placement.is_empty():
			mark.global_position=world.source_to_world(world._v3(placement.p))
			var d:Vector3=world.source_to_world(world._v3(placement.face))-mark.global_position
			mark.rotation.y=atan2(-d.x,-d.z)
		_select(id,START[records[id].name])
		_animate(id,"SeatedIdle",true)

func rally(members:Dictionary) -> Dictionary:
	var hero:Dictionary=world.FILMS.data.scenes["Troll intro Cin"].events.back()
	var start:Vector3=world.source_to_world(world._v3(hero.pos))
	var ahead:Vector3=(world._v3(hero.face_pos)-world._v3(hero.pos)).slide(Vector3.UP).normalized()
	var side:=ahead.cross(Vector3.UP)
	var places:={}
	var peers:Array=members.keys()
	peers.sort()
	arrivals.clear()
	for i in peers.size():
		var p:=start
		if i>0:p+=side*(1.25 if i%2 else -1.25)-ahead*(.65+float((i-1)/2)*1.25)
		var ray:=PhysicsRayQueryParameters3D.create(p+Vector3.UP*1.2,p-Vector3.UP*4.,1)
		var exclude:Array[RID]=[]
		for body in members.values():
			if body is CollisionObject3D:exclude.append(body.get_rid())
		ray.exclude=exclude
		var ground:=world.get_world_3d().direct_space_state.intersect_ray(ray)
		if not ground.is_empty() and ground.normal.y>.55:p=ground.position
		places[peers[i]]=p+Vector3.UP*.025
		arrivals[peers[i]]=p
	return places

func _animate(id:String,name:String,looped:bool=false) -> float:
	var motion:RefCounted=world.cast.motions.get(id)
	if not motion:return 1
	for native in motion.animation_player.get_animation_list():
		if str(native).nocasecmp_to(name)!=0:continue
		if states[id].clip!=native or states[id].get("loop",false)!=looped:
			states[id].clip=native
			states[id].loop=looped
			states[id].clip_time=0.
			motion.play_clip(native,looped)
		return motion.animation_player.get_animation(native).length
	return 1

func _goals(id:String,dt:float) -> String:
	var state:Dictionary=states[id]
	state.clip_time=float(state.get("clip_time",0.))+dt
	var steps:Array=world.STORY.data.patrols[id][state.goal]
	var mark:Node3D=world.cast.actor_by_guid(id)
	var loop_start:=int(world.STORY.data.patrol_loops[id].get(state.goal,-1))
	if int(state.index)>=steps.size():
		if loop_start>=0 and loop_start<steps.size():
			state.index=loop_start
		else:
			if state.goal in ["Sitting Down","LeafSit"]:_animate(id,"SeatedIdle",true)
			return ""
	var goal:Dictionary=steps[int(state.index)]
	var kind:=int(goal.type)
	if kind in [0,1] and goal.pos.size()==3:
		var target:Vector3=world.source_to_world(world._v3(goal.pos))
		var diff:=target-mark.global_position
		if Vector2(diff.x,diff.z).length_squared()>.01:mark.rotation.y=atan2(-diff.x,-diff.z)
		state.yaw=mark.rotation.y
		if kind==1 and diff.length_squared()>.3*.3:
			_animate(id,"walk",true)
			mark.global_position=mark.global_position.move_toward(target,dt*3.6)
			state.p=mark.position
			return ""
	elif kind==2:
		if not state.entered:
			var repeat_clip:=loop_start==steps.size()-1 and int(state.index)==loop_start
			var len:=_animate(id,goal.clip,repeat_clip or float(goal.seconds)>0)
			state.wait=float(goal.seconds) if float(goal.seconds)>0 else len
			state.entered=true
		state.wait-=dt
		if state.wait>0:return ""
	state.index+=1
	state.entered=false
	if kind==1 and state.index==1 and state.goal=="GoTo Yawn":return "NEW Tom Path Switch Cin"
	if kind==1 and state.index==1 and state.goal=="Backscratch":return "NEW Bert Path Switch Cin"
	return ""

func show_camp(delta:float) -> void:
	for id in records:
		if states.has(id):_goals(id,delta)

func _visible(id:String,player:Node3D,offset:Vector3) -> bool:
	var node:Node3D=world.cast.actor_by_guid(id)
	var direction:=offset+Vector3.UP*(PARTY_SIGHT_HEIGHT-TROLL_SIGHT_HEIGHT)
	# The 120-degree native field of view is a cone in three dimensions.
	if not direction.is_zero_approx() and -node.global_basis.z.normalized().dot(direction.normalized()) < 0.5:
		return false
	return sight.clear_line(node.global_position+Vector3.UP*TROLL_SIGHT_HEIGHT,player.global_position+Vector3.UP*PARTY_SIGHT_HEIGHT,player)

func _hear(id:String,peer:int,point:Vector3) -> void:
	var times:Array=records[id].alert_times
	var state:Dictionary=states[id]
	if not warnings.has(id):
		warnings[id]={"age":0.,"quiet":0.,"phase":1,"point":world.to_local(point),
			"clip":state.clip,"time":state.clip_time,"loop":state.get("loop",false),"yaw":state.yaw}
		alert_number+=1
		alert_speaker=id
		world.troll_warning(id)
	warnings[id].point=world.to_local(point)
	warnings[id].quiet=0.
	noticed["%s/%s"%[peer,id]]=float(times[int(warnings[id].phase)-1])

func _calm(id:String) -> void:
	if not warnings.erase(id):return
	for key:String in noticed.keys():
		if key.ends_with("/"+id):noticed.erase(key)
	if warnings.is_empty():world.troll_music(false)

func _watch(id:String,dt:float) -> void:
	var warn:Dictionary=warnings[id]
	var times:Array=records[id].alert_times
	warn.age=float(warn.age)+dt
	warn.quiet=float(warn.quiet)+dt
	var mark:Node3D=world.cast.actor_by_guid(id)
	if int(warn.get("phase",1))==1 and float(warn.age)>=float(times[0]) and float(warn.quiet)<float(times[0]):
		warn.phase=2
	if warn.quiet>=float(times[int(warn.get("phase",1))-1]):
		mark.rotation.y=float(warn.yaw)
		states[id].yaw=mark.rotation.y
		if not str(warn.clip).is_empty():
			_animate(id,str(warn.clip),bool(warn.loop))
			states[id].clip_time=warn.time
			var anim:AnimationPlayer=world.cast.motions[id].animation_player
			if anim.is_playing():anim.seek(float(warn.time),true)
		_calm(id)
		return
	# GotoSound is off for the three trolls. They can turn to look without
	# walking to the guessed location or identifying somebody behind a wall.
	var relative:Vector3=world.to_global(warn.point)-mark.global_position
	if relative.length_squared()>.01 and (float(warn.age)>=SENSE_INTERVAL or int(warn.get("phase",1))==2):
		mark.rotation.y=rotate_toward(mark.rotation.y,atan2(-relative.x,-relative.z),dt*1.8)
		states[id].yaw=mark.rotation.y
	var sitting:bool="sit" in str(warn.clip).to_lower() or str(warn.clip).to_lower() in ["eatmutton","burp"]
	var listen_clip:="SeatedAlert" if sitting and records[id].name!="Troll_Tom" else "HalfAlert"
	_animate(id,listen_clip,true)
	states[id].clip_time=warn.age

func _senses(dt:float,members:Dictionary) -> Dictionary:
	if not hostile:return {}
	for key in noticed.keys():
		noticed[key]=maxf(0.,float(noticed[key])-dt)
		if noticed[key]<=0:noticed.erase(key)
	sense_in-=dt
	if sense_in>0.:return {}
	sense_in=SENSE_INTERVAL
	for peer in members:
		var player:Node3D=members[peer]
		if arrivals.has(peer):
			if player.global_position.distance_squared_to(arrivals[peer])<1.25*1.25:continue
			arrivals.erase(peer)
		var moving:bool=player.get("sampled_speed")!=null and float(player.sampled_speed)>.15
		var quiet:bool=player.get("sneaking")==true
		for id:String in records:
			var npc:Dictionary=records[id]
			var mark:Node3D=world.cast.actor_by_guid(id)
			var offset:=player.global_position-mark.global_position
			var distance:=offset.length()
			var smelled:=float(npc.smell)>0. and distance<=float(npc.smell)*.017
			if smelled or (distance<=float(npc.sight)*.017 and _visible(id,player,offset)):
				noticed.clear()
				hostile=false # Links 20, 89 and 119 neutralise all trolls on capture.
				world._after_film_respawn[peer]=world._point("camp")
				return world._film(CAUGHT[npc.name],[],player)
			var hearing:float=float(npc.loud if player.get("running")==true else npc.hearing)*.017
			if not quiet and moving and distance<=minf(hearing,BEST_GUESS_LIMIT):
				_hear(id,peer,player.global_position)
	return {}

func advance(dt:float,members:Dictionary) -> Dictionary:
	clock+=dt
	if legacy_camp:
		# Old slots omitted Team. Recover a party saved beside a downstream
		# patrol from the nearest authored switch, using the camp's sight range.
		for member:Node3D in members.values():
			var nearest:=""
			var distance:float=float(records["0D8AD6CA_996C8C00"].sight)*world.SOURCE_SCALE
			for trigger in world.STORY.data.switches:
				var aim:Vector3=world.source_to_world(world._v3(world.STORY.data.actions[trigger.zone].p))
				var d:=member.global_position.distance_to(aim)
				if d<distance:
					nearest=trigger.zone
					distance=d
			if nearest in ["goal_132","goal_53","goal_54","goal_24","goal_130"]:
				hostile=true
				break
		legacy_camp=false
	var switch_keys:={}
	for peer in members:
		var p:Node3D=members[peer]
		for trigger in world.STORY.data.switches:
			if not world._in_zone(p.global_position,trigger.zone):continue
			switch_keys[trigger.zone]=true
			if not inside.has(trigger.zone):
				_select(trigger.who,trigger.goal)
				if trigger.zone=="goal_112":hostile=true # Link109 switches all three to Team 2.
	inside=switch_keys
	for id in records:
		if not states.has(id):_select(id,START[records[id].name])
		if warnings.has(id):
			_watch(id,dt)
			continue
		var title:=_goals(id,dt)
		if title!="" and not world._visit.has(title):
			world._visit[title]=true
			return world._film(title,["NEW Tom Path Switch Cin Pt 2"] if title=="NEW Tom Path Switch Cin" else [])
	var caught:=_senses(dt,members)
	if not caught.is_empty():return caught
	for peer in members:
		var player:Node3D=members[peer]
		for zone in ["bert_cam1","bert_cam2"]:
			if not world._visit.has("NEW Bert Path Switch Cin") and world._in_zone(player.global_position,zone):
				world._visit["NEW Bert Path Switch Cin"]=true
				return world._film("NEW Bert Path Switch Cin")
	return {}

func snapshot() -> Dictionary:
	var out:={}
	for id in states:
		var r:Dictionary=states[id].duplicate()
		var pos:Vector3=r.p
		r.p=[snappedf(pos.x,.01),snappedf(pos.y,.01),snappedf(pos.z,.01)]
		r.yaw=snappedf(r.yaw,.01)
		r.wait=snappedf(r.wait,.1)
		r.clip_time=snappedf(float(r.get("clip_time",0.)),.05)
		out[id]=r
	var warn:Dictionary=warnings.duplicate(true)
	for id in warn:
		var point:Vector3=warn[id].point
		warn[id].point=[point.x,point.y,point.z]
	var waiting:={}
	for peer in arrivals:
		var p:Vector3=arrivals[peer]
		waiting[peer]=[p.x,p.y,p.z]
	return {"actors":out,"inside":inside.duplicate(),"noticed":noticed.duplicate(),"arrivals":waiting,
		"warnings":warn,"hostile":hostile,"sense_in":sense_in,"alert_number":alert_number,"speaker":alert_speaker}

func restore(data:Dictionary) -> void:
	inside=data.get("inside",{}).duplicate()
	# Old saves held a scalar capture meter. It represented no confirmed target.
	noticed=data.get("noticed",{}).duplicate() if data.has("warnings") else {}
	warnings=data.get("warnings",{}).duplicate(true)
	for id in warnings:
		var point=warnings[id].point
		if point is Array:warnings[id].point=world._v3(point)
	var old_route:Dictionary=data.get("actors",{}).get("0D8AD6CA_996C8C00",{})
	var passed_gate:bool=str(old_route.get("goal","")) in ["Initial Mutton","Backscratch","Bert Plant Patrol"] or inside.has("goal_112") or inside.has("goal_132") or world._visit.has("NEW Bert Path Switch Cin") or world._visit.has("NEW Tom Path Switch Cin")
	hostile=bool(data.get("hostile",passed_gate))
	legacy_camp=not data.has("hostile") and not hostile and old_route.get("goal","")=="Mutton" and data.get("arrivals",{}).is_empty()
	sense_in=float(data.get("sense_in",0.))
	var sequence:int=int(data.get("alert_number",0))
	alert_speaker=str(data.get("speaker",""))
	if received_state and sequence>alert_number and warnings.has(alert_speaker) and not world.cinematic_active():
		world.troll_warning(alert_speaker)
	else:world.troll_music(not warnings.is_empty())
	alert_number=sequence
	received_state=true
	arrivals.clear()
	for peer in data.get("arrivals",{}):
		var pos=data.arrivals[peer]
		if pos is Vector3:arrivals[int(peer)]=pos
		elif pos is Array and pos.size()==3:arrivals[int(peer)]=world._v3(pos)
	for id in records:
		var mark:Node3D=world.cast.actor_by_guid(id)
		if not data.get("actors",{}).has(id):
			if states.has(id):
				states.erase(id)
				mark.position=world._v3(records[id].p)*.017
			continue
		var r:Dictionary=data.actors[id].duplicate()
		var before:Dictionary=states.get(id,{})
		mark.position=world._v3(r.p)
		mark.rotation.y=float(r.yaw)
		r.p=mark.position
		states[id]=r
		if str(r.clip).is_empty():continue
		var repeat:bool=r.get("loop",str(r.clip).to_lower() in ["walk","seatedidle","yawncycle"])
		var switched:bool=before.get("clip","")!=r.clip or before.get("loop",false)!=repeat
		if switched:world.cast.clip(id,str(r.clip),repeat)
		var anim:AnimationPlayer=world.cast.motions[id].animation_player
		if r.has("clip_time") and anim.is_playing() and anim.current_animation_length>.001:
			var time:=fmod(float(r.clip_time),anim.current_animation_length) if repeat else minf(float(r.clip_time),anim.current_animation_length)
			if switched or absf(time-anim.current_animation_position)>.28:anim.seek(time,true)
