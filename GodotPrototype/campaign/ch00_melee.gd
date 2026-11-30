extends RefCounted
## Metre-space weapon volumes from the original wrist joints. Only the host resolves them.
const SOURCE := preload("res://campaign/ch00/melee.json")

static func clip_for(actor:Dictionary, name:String) -> Dictionary:
	return SOURCE.data.clips.get(actor.group,{}).get(name,{})

static func native_settings(id:String) -> Dictionary:
	return SOURCE.data.actors.get(id,{})

static func xyz(key:Array) -> Vector3:
	return Vector3(key[0],key[1],key[2])

static func sample(keys:Array, frame:float) -> Vector3:
	var at:=clampf(frame,0,keys.size()-1)
	return xyz(keys[floori(at)]).lerp(xyz(keys[ceili(at)]),at-floorf(at))

static func overlaps(shape:CollisionShape3D,centre:Vector3,radius:float) -> bool:
	if not shape or shape.disabled:return false
	var capsule:=shape.shape as CapsuleShape3D
	if not capsule:return false
	var axis:=shape.global_basis.y.normalized()*maxf(0,capsule.height*.5-capsule.radius)
	var mid:=shape.global_position
	var nearest:=Geometry3D.get_closest_point_to_segment(centre,mid-axis,mid+axis) if axis.length_squared()>.00001 else mid
	return nearest.distance_squared_to(centre)<=(radius+capsule.radius)**2

static func jump_opportunity(id:String,unit:Dictionary,settings:Dictionary,distance:float,now:float) -> bool:
	if not settings.has("jump_min") or distance<float(settings.jump_min) or distance>float(settings.jump_max):
		unit.erase("jump_wanted")
		return false
	if float(unit.swing)>now:return false
	if not unit.has("jump_wanted"):
		var count:=int(unit.get("jump_checks",0))+1
		unit.jump_checks=count
		unit.jump_wanted=hash([id,count])%100<int(settings.jump_percent)
	return unit.jump_wanted

static func defend(mission:Node3D, defender:String, attacker:String, until:float) -> void:
	if defender.is_empty() or not mission.combat.has(defender):return
	var settings:=native_settings(defender)
	if not settings.has("guard"):return
	var unit:Dictionary=mission.combat[defender]
	var now:float=mission.elapsed
	if unit.hp<=0 or unit.hurt>now or float(unit.get("attack_until",0))>now or float(unit.get("guard_until",0))>now:return
	var attempt:=int(unit.get("guard_checks",0))+1
	unit.guard_checks=attempt
	if hash([defender,attacker,attempt])%100>=int(settings.block_percent):return
	unit.guard_until=until
	unit.guard_hit_until=0.0
	unit.clip=settings.guard
	unit.stride_speed=0.0
	mission._combat_updates[defender]=true

static func guarding(unit:Dictionary,actor:Dictionary,now:float) -> bool:
	if not unit.has("guard_until"):return false
	if now<float(unit.get("guard_hit_until",0)):
		unit.clip=native_settings(actor.record.id).guard+"_hit"
		return true
	if now<float(unit.guard_until):
		unit.clip=native_settings(actor.record.id).guard
		return true
	unit.erase("guard_until")
	unit.erase("guard_hit_until")
	return false

static func start(unit:Dictionary,clip:String,now:float,actor:Dictionary,settings:Dictionary,enemy:String,peer:int) -> void:
	var source:=clip_for(actor,clip)
	unit.swings=int(unit.get("swings",0))+1
	unit.attack_clip=clip
	unit.attack_at=now
	unit.attack_until=now+(float(source.frames)-1)/float(source.fps)
	unit.swing=now+maxf(float(settings.attack_delay),unit.attack_until-now)
	unit.aimed_enemy=enemy
	unit.aimed_peer=peer
	unit.contact_index=0
	unit.strike_hits={}
	unit.strike_frame=-.001
	unit.erase("resume_after")
	unit.stride_speed=0.
	unit.clip=clip

static func restore(unit:Dictionary, actor:Dictionary, now:float) -> void:
	if not unit.has("attack_at"):
		if not clip_for(actor,str(unit.clip)).is_empty():unit.clip=actor.record.idle
		return
	if unit.has("strike_frame"):return
	var source:=clip_for(actor,str(unit.get("attack_clip","")))
	if source.is_empty():return
	# Legacy saves used distance-only damage and had no per-victim ledger.
	# Resume motion at the saved pose. Older open windows have already been processed.
	var at:=clampf((now-float(unit.attack_at))*float(source.fps),0,int(source.frames)-1)
	unit.strike_frame=at
	unit.strike_hits={}
	unit.resume_after=at

static func cancel(unit:Dictionary) -> void:
	unit.attack_until=0.0
	unit.erase("resume_after")
	unit.erase("strike_hits")

static func advance(mission:Node3D, id:String, members:Dictionary, now:float) -> void:
	var unit:Dictionary=mission.combat[id]
	var actor:Dictionary=mission.stage.units[id]
	var source:=clip_for(actor,unit.attack_clip)
	if source.is_empty():return
	restore(unit,actor,now)
	var from:=float(unit.strike_frame)
	var to:=clampf((now-float(unit.attack_at))*float(source.fps),0,int(source.frames)-1)
	if to<=from:return
	var enemies:Array=(mission._friendly if str(actor.record.type).contains("Goblin") else mission._hostile).get(actor.record.layer,[])
	var sample_at:=from
	# A slow tick can cross a whole short window. Advance through each authored
	# half-frame, including the final end-frame, without duplicating a victim.
	while sample_at<to-.00001:
		var next:=minf(to,(floorf(sample_at*2.+.00001)+1.)*.5)
		var delta_root:=sample(source.root,next)-sample(source.root,sample_at)
		if delta_root.length_squared()>.0000001:
			mission._apply_swing_root(id,delta_root)
		for i in source.windows.size():
			var window:Dictionary=source.windows[i]
			if next<float(window.first)-.00001 or next>float(window.last)+.00001 or window.first<=unit.get("resume_after",-1.):continue
			unit.contact_index=i+1
			for sphere:Dictionary in window.spheres:
				var offset:=sample(sphere.points,next-float(window.first))
				var centre:Vector3=actor.node.to_global(offset*float(actor.record.scale))
				_contact(mission,id,i,centre,float(sphere.r),enemies,members)
		sample_at=next
	unit.strike_frame=to

static func _contact(mission:Node3D,id:String,window:int,centre:Vector3,radius:float,enemies:Array,members:Dictionary) -> void:
	var attacker:Dictionary=mission.combat[id]
	var settings:=native_settings(id)
	var touched:Dictionary=attacker.strike_hits
	for victim:String in enemies:
		var target:Dictionary=mission.combat[victim]
		if float(target.hp)<=0 or touched.get(victim,-1)==window or Vector3(target.p).distance_squared_to(attacker.p)>121.:continue
		var other:=native_settings(victim)
		if other.is_empty() or other.invulnerable:continue
		var team:int=attacker.get("team",settings.team)
		var opposing:int=target.get("team",other.team)
		if team==0 or opposing==0 or opposing==team:continue
		var body:StaticBody3D=mission.stage.units[victim].body
		if not body.is_visible_in_tree() or not overlaps(body.get_child(0),centre,radius):continue
		if not mission._strike_path_clear(id,body):continue
		touched[victim]=window
		mission._combat_updates[id]=true
		mission._combat_updates[victim]=true
		mission._hit(victim,int(settings.damage_npc),attacker.p)
		mission._sound("enemybladeimpactenemyblade_0%d"%(window%3),mission.to_local(centre))
	if not str(mission.stage.units[id].record.type).contains("Goblin"):return
	for peer:int in members:
		var player=members[peer]
		if not is_instance_valid(player) or touched.get(peer,-1)==window or player.global_position.distance_squared_to(centre)>25.:continue
		var shapes:Array=player.find_children("*","CollisionShape3D",false,false)
		if shapes.is_empty():continue
		var shape:=shapes[0] as CollisionShape3D
		if overlaps(shape,centre,radius) and mission._strike_path_clear(id,player):
			if mission._dream_player_contact(peer,centre,mission.to_global(attacker.p)):
				touched[peer]=window
				mission._combat_updates[id]=true

