extends Node3D

const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const Stage := preload("res://campaign/ch00_stage.gd")
const Cinema := preload("res://campaign/ch00_cinema.gd")
const Melee := preload("res://campaign/ch00_melee.gd")
const DATA := Stage.DATA
const INTRO := "0D8AD3D1_55B5B000"
const BATTLE := "0D8AD910_E7C1B400"
const DROP := "0D8AD910_E7C05800"
const BOLG := "0D8AD211_5AB5F000"
const BOLG2 := "0D8ADAD1_AFBF5000"
const GOBLIN_ATTACKS := ["s_left","s_right","s_double"]
const WAKE := "0D8AD3D1_55B6B000"
const POWDER_SHOTS := {"0D8ADD11_16FB6C00":10,"0D8ADD11_16FC2C01":36,"0D8ADD11_16FC4801":37}
const GATE := "0D8AD910_E7C36000"
const TOP := "0D8AD9D0_E2DBF800"
const EOL := "0D8AD390_5E7B9800"
const QUEST_IDS := ["AA_ID_DREAM_MAIN_QUEST","BB_ID_DREAM_AREA_1","CC_ID_DREAM_AREA_2","DD_ID_DREAM_LADDER"]
const JOURNAL := preload("res://campaign/labels.json")
var stage: Node3D
var film: Node3D
var phase := "opening"
var scene_id := INTRO
var scene_time := 0.0
var elapsed := 0.0
var combat := {}
var required := []
var _broken: Dictionary = {}
var _friendly := {}
var _hostile := {}
var _members := {}
var _local_player: Node3D
var _swings := {}
var _climbing := {}
var lookout:=preload("res://campaign/ch00_ladder.gd").new()
var _replica_moves := {}
var _replica_time := 0.0
var _replica_interval := 0.15
var _local_time := 0.0
var _terminal_reported := false
var _ambience := AudioStreamPlayer.new()
var _music := AudioStreamPlayer.new()
var _voice := AudioStreamPlayer.new()
var _sounds := {}
var _sound_events: Array = []
var _sound_sequence := 0
var _combat_updates:Dictionary={}
var _last_full_clock:=0.0
var _effects_epoch:=hash([OS.get_process_id(),Time.get_ticks_usec()])
var _player_hurt:Dictionary={}
var _reaction_updates:Dictionary={}
var _received_snapshot := false
var _bow_fired := false
var _music_cue := ""
var _battle_voice := false

func refresh_spoken_language() -> void:
	preload("res://campaign/interface/spoken_cue.gd").switch_track(_voice)

func _ready() -> void:
	add_to_group("spoken_language_observers")
	stage = Stage.new()
	add_child(stage)
	lookout.bind(stage)
	film = Cinema.new()
	add_child(film)
	film.bind(stage)
	for player: AudioStreamPlayer in [_ambience,_music,_voice]:
		add_child(player)
	_ambience.stream = preload("res://campaign/ch00/audio/battleamb_loop.ogg")
	_ambience.stream.loop = true
	_ambience.volume_db = -10.0
	_music.volume_db = -7.0
	_voice.stream = load(LanguageSettings.voice_path("res://campaign/ch00/audio/goblin_08_05.ogg"))
	var link: Dictionary = DATA.data.rules.Link4
	for index in int(link["LinkTriggerCount4:d"]):
		var trigger := int(link["LinkTriggerIndex4-%d:d" % index])
		required.append(DATA.data.rules["Trigger%d"%trigger]["Trigger%dNPC0:g"%trigger])
	for r: Dictionary in DATA.data.npcs:
		var motion: String = r.idle
		combat[r.id] = {"p":stage.point(r.p),"yaw":stage.units[r.id].node.rotation.y,"hp":int(r.hp),"clip":motion,"swing":0.0,"hurt":0.0}
	for raw: Dictionary in DATA.data.npcs:
		var side: Dictionary = _hostile if str(raw.type).contains("Goblin") else _friendly
		if not side.has(raw.layer):side[raw.layer]=[]
		side[raw.layer].append(raw.id)
		var record: Dictionary=DATA.data.routes.get(raw.id,{})
		_set_route(raw.id,record.get("initial",""),elapsed)
	visibility_changed.connect(_change_visibility)
	_change_visibility()

func _change_visibility() -> void:
	process_mode = Node.PROCESS_MODE_INHERIT if is_visible_in_tree() else Node.PROCESS_MODE_DISABLED
	if is_instance_valid(film) and not is_visible_in_tree(): film.close()
	if not is_visible_in_tree():
		_ambience.stop()
		_music.stop()
		_voice.stop()

func spawn_point() -> Vector3:
	return to_global(stage.point(DATA.data.globals["BilboStartPos:fff"])) + Vector3.UP*0.16

func sting_threat_distance(at:Vector3) -> float:
	var nearest:=INF
	for layer in _hostile:
		for id in _hostile[layer]:
			var unit:Dictionary=combat[id]
			if float(unit.hp)<=0 or int(unit.get("team",2))!=2:continue
			var actor:Node3D=stage.units[id].node
			if actor.is_visible_in_tree():
				nearest=minf(nearest,at.distance_to(actor.global_position))
	return nearest

func set_local_player(player: Node3D) -> void:
	_local_player = player

func _align_camera(cut: String) -> void:
	if not is_instance_valid(_local_player) or not _local_player.has_method("_sync_camera_pivot"): return
	for action: Dictionary in DATA.data.cinema.scenes[cut].actions:
		if int(action.Type)!=6 or action.Object!=Stage.HERO:continue
		var forward: Vector3 = stage.native_pos(action.Facing)-stage.native_pos(action.Location)
		_local_player.set("_camera_yaw",atan2(-forward.x,-forward.z))
		_local_player.set("_camera_pitch",0.0)
		_local_player.call("_sync_camera_pivot")

func checkpoint() -> Vector3:
	if phase in ["fight","ladder"]: return to_global(stage.native_pos("0D8AD611_171BD001"))+Vector3.UP*0.15
	return spawn_point()

func cinematic_active() -> bool:
	return not scene_id.is_empty() and phase!="done"

func objective_text() -> String:
	match phase:
		"opening","approach","battle_intro": return JOURNAL.data.dream[QUEST_IDS[1]].title
		"fight": return "%s · %d/%d" % [JOURNAL.data.dream[QUEST_IDS[2]].title,_defeated(),required.size()]
		"ladder","ladder_film": return JOURNAL.data.dream[QUEST_IDS[3]].title
		"done": return "Сон окончен"
	return "Проснитесь в Бэг-Энде"

func journal() -> Array:
	var result := []
	var index := 1
	if phase in ["fight","ladder_film"]: index = 2
	elif phase not in ["opening","approach","battle_intro"]: index = 3
	for j in range(index+1):
		var done := phase=="done" or (j>0 and j<index)
		result.append({"id":QUEST_IDS[j],"title":JOURNAL.data.dream[QUEST_IDS[j]].title,"description":JOURNAL.data.dream[QUEST_IDS[j]].description,"status":"completed" if done else "active","required":true})
	return result

func _defeated() -> int:
	var total := 0
	for guid in required:
		if float(combat[guid].hp)<=0: total+=1
	return total

func enemy_status(id:String) -> Dictionary:
	if not combat.has(id):return {}
	var actor:Dictionary=stage.units[id]
	if id==Stage.BOLG or not str(actor.record.type).contains("Goblin"):return {}
	return {"body":actor.body,"hp":ceili(float(combat[id].hp)),"maximum":int(actor.record.hp)}

func _target(player: Node3D, radius: float, only: String = "") -> String:
	var answer := ""
	var position_local := to_local(player.global_position)
	for id in combat:
		if not only.is_empty() and id!=only:continue
		var r: Dictionary = stage.units[id].record
		if not str(r.type).contains("Goblin") or id==Stage.BOLG or float(combat[id].hp)<=0: continue
		if phase=="approach" and r.layer!="CH00_NPC_RAV" and not required.has(id):continue
		if phase=="fight" and not required.has(id):continue
		if r.layer=="CH00_NPC_BOLG":continue
		var distance := position_local.distance_to(combat[id].p)
		if distance<=radius and _can_reach(player,id):
			radius = distance
			answer = id
	return answer

func can_strike_keg(id: String) -> bool:
	return phase in ["approach","fight","ladder"] and not cinematic_active() and not _broken.has(id) and DATA.data.breakables.has(id) and bool(DATA.data.breakables[id].explodes)

func _breakable_target(player: Node3D, limit: float) -> String:
	var nearest := ""
	var from:=player.global_position+Vector3.UP*.8
	var ignore: Array[RID]=[]
	if player is CollisionObject3D: ignore.append(player.get_rid())
	for id: String in DATA.data.breakables:
		if not can_strike_keg(id): continue
		var object: StaticBody3D=stage.objects[id]
		var target:=object.global_position+Vector3.UP*.75
		var distance:=target.distance_to(from)
		if distance>=limit:continue
		var ray:=PhysicsRayQueryParameters3D.create(from,target,1,ignore)
		var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty() or hit.collider==object:
			limit=distance
			nearest=id
	return nearest

func _shatter(id: String) -> void:
	if _broken.has(id):return
	_broken[id]=elapsed
	stage.set_broken(id,true,true)
	if not DATA.data.breakables[id].explodes:return
	var at: Vector3=stage.objects[id].position
	_sound("barrelexplode",at)
	for guid in combat:
		if combat[guid].hp<=0 or guid==Stage.BOLG or not str(stage.units[guid].record.type).contains("Goblin"):continue
		if at.distance_to(combat[guid].p)<5.0:_hit(guid,90)
	for guid: String in DATA.data.breakables:
		if _broken.has(guid):continue
		var prop:Dictionary=DATA.data.breakables[guid]
		# The three cinematic kegs each drive specific spike barricades.
		# Hitting one before the archer must still clear its original passage.
		if prop.get("blast_source","")==id or (prop.explodes and at.distance_to(stage.objects[guid].position)<3.6):
			_shatter(guid)

func _can_reach(player: Node3D, id: String) -> bool:
	var from := player.global_position+Vector3.UP*0.78
	var to := to_global(combat[id].p)+Vector3.UP*0.78
	if from.distance_squared_to(to)<0.05:return true
	var ray := PhysicsRayQueryParameters3D.create(from,to,1)
	var ignore: Array[RID] = [stage.units[id].body.get_rid()]
	if player is CollisionObject3D:ignore.append(player.get_rid())
	ray.exclude = ignore
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func on_ladder(peer:int) -> bool:
	return _climbing.has(peer)

func advance_member(peer:int,player:CharacterBody3D,delta:float) -> bool:
	if phase!="ladder" or cinematic_active():return false
	return lookout.advance(peer,player,delta,_climbing)

func release_member(peer:int) -> void:
	_climbing.erase(peer)
	_player_hurt.erase(peer)
	lookout.released.erase(peer)

func nearest_action(player: Node3D) -> String:
	if cinematic_active(): return "skip"
	if (phase in ["approach","fight"] and _target(player,4.0)!="") or _breakable_target(player,3.4)!="": return "swing"
	return ""

func hint(action: String) -> String:
	match action:
		"skip": return "Пропустить сцену"
		"swing": return "Ударить Жалом"
		"stone": return "Бросить камень"
	return ""

func interact(peer: int, player: Node3D, action: String) -> Dictionary:
	if not player: return {}
	if cinematic_active():
		if action=="skip":
			_members[peer]=player
			return _end_scene()
		return {}
	if action not in ["swing","stone"] or phase not in ["approach","fight","ladder"]:return {}
	if elapsed < float(_swings.get(peer,0.0)): return {}
	_swings[peer] = elapsed + (0.55 if action=="stone" else 0.4)
	_sound("stoneswoosh_00" if action=="stone" else "stingswoosh_00",to_local(player.global_position))
	var limit := 16.0 if action=="stone" else 4.0
	var id := _target(player,limit) if phase!="ladder" else ""
	var prop := _breakable_target(player,limit if id=="" else to_local(player.global_position).distance_to(combat[id].p))
	if prop!="":
		_shatter(prop)
		return {"changed":true}
	if id=="": return {}
	return _weapon_hit(player,id,action=="stone")

func swing_sound(player:Node3D) -> void:
	_sound("stingswoosh_00",to_local(player.global_position))
	var enemy:=_target(player,3.4)
	if not enemy.is_empty():Melee.defend(self,enemy,"bilbo",elapsed+.5)

func ground_melee_hit(_peer:int,player:Node3D,id:String) -> Dictionary:
	if cinematic_active():return {}
	if DATA.data.breakables.has(id):
		if not can_strike_keg(id):return {}
		_shatter(id)
		return {"changed":true}
	if phase not in ["approach","fight"] or not combat.has(id) or _target(player,INF,id).is_empty():return {}
	return _weapon_hit(player,id,false)

func _weapon_hit(player:Node3D,id:String,stone:bool) -> Dictionary:
	if phase=="approach" and required.has(id):
		film.role=preload("res://campaign/interface/wardrobe.gd").player_role(player)
		_start("battle_intro",BATTLE)
		return {"text":"Гоблины заметили Бильбо"}
	_sound("throwingstoneimpactflesh_00" if stone else "stingimpactflesh_00",combat[id].p)
	if float(combat[id].hp)>0:_sound("goblinflinchvox_00",combat[id].p)
	var before:=ceili(float(combat[id].hp))
	_hit(id,32 if stone else 56,to_local(player.global_position),not stone)
	if phase=="fight" and _defeated()==required.size():
		film.role=preload("res://campaign/interface/wardrobe.gd").player_role(player)
		_start("ladder_film",DROP)
	return {"text":objective_text(),"changed":true,"hit_id":id,"previous_hp":before}

func _hit(id:String, amount:float, from:=Vector3.INF, can_block:=true) -> void:
	var unit:Dictionary=combat[id]
	if float(unit.hp)<=0:return
	var actor:Dictionary=stage.units[id]
	var cfg:=Melee.native_settings(id)
	var defended:bool=can_block and cfg.has("guard") and unit.clip==cfg.guard and float(unit.get("guard_until",0))>elapsed
	var damage:=amount*float(cfg.guard_factor) if defended else amount
	unit.hp=maxf(float(unit.hp)-damage,0.0)
	if defended and float(unit.hp)>0:
		unit.guard_hit_at=elapsed
		unit.clip=cfg.guard+"_hit"
		unit.guard_hit_until=elapsed+actor.player.get_animation(unit.clip).length
		stage.play_actor(id,unit,elapsed)
		return
	unit.erase("guard_until")
	unit.erase("guard_hit_until")
	Melee.cancel(unit)
	if float(unit.hp) <= 0:
		unit.clip = "death"
		unit.death_at = elapsed
	else:
		# WarHuman/WarElf/WarDwarf_Swing and ordinary Sting strikes have Knockback=0.
		var facing := Vector3.FORWARD.rotated(Vector3.UP, float(unit.yaw))
		unit.clip = "forwardflinch" if from.is_finite() and facing.dot(from - unit.p) < 0 else "backflinch"
		unit.clip=actor.names.get(unit.clip,actor.names.get("flinch",""))
		if unit.clip.is_empty():return
		unit.hurt_at=elapsed
		unit.hurt=elapsed+actor.player.get_animation(unit.clip).length
	stage.units[id].body.collision_layer = 0 if float(unit.hp)<=0 else 1
	stage.play_actor(id,unit,elapsed)

func _set_route(id: String, name_in_source: String, at: float) -> void:
	var unit: Dictionary = combat[id]
	unit.route = name_in_source.to_lower()
	unit.goal = 0
	unit.start = at

func _trigger_routes(link_index: int, at: float) -> void:
	var link: Dictionary = DATA.data.rules["Link%d"%link_index]
	for index in int(link["LinkActionCount%d:d"%link_index]):
		var action_index := int(link["LinkActionIndex%d-%d:d"%[link_index,index]])
		var record: Dictionary = DATA.data.rules["Action%d"%action_index]
		if int(record["ActionType%d:d"%action_index])==2 and record.has("Action%dTeam:d"%action_index):
			var target:String=record["Action%dCharacterGuid:g"%action_index]
			if combat.has(target):combat[target].team=int(record["Action%dTeam:d"%action_index])
		if int(record["ActionType%d:d"%action_index])!=4: continue
		var name_in_source: String = record["Action%dGoalListName:s"%action_index]
		var id: String = record["Action%dCharacterGuid:g"%action_index]
		if combat.has(id) and not name_in_source.is_empty():
			_set_route(id,name_in_source,at+float(record["Action%dExecuteDelay:f"%action_index]))

func _step_toward(id: String, dest: Vector3, delta: float, stop: float) -> bool:
	var unit: Dictionary = combat[id]
	var actor: Dictionary = stage.units[id]
	var offset: Vector3 = dest - unit.p
	offset.y = 0.0
	var distance := offset.length()
	if distance <= stop + 0.02:
		if distance > 0.02:
			unit.yaw = rotate_toward(float(unit.yaw), atan2(-offset.x, -offset.z), delta * 12.0)
		unit.stride_speed = 0.0
		return true
	var forward := offset / distance
	var start := to_global(unit.p)
	var space := get_world_3d().direct_space_state
	var ignore_self: Array[RID] = [actor.body.get_rid()]
	var floor_exclusions: Array[RID] = stage.actor_bodies.duplicate()
	for member in _members.values():
		if member is CollisionObject3D: floor_exclusions.append(member.get_rid())
	var step_length := minf(distance - stop, delta * float(Stage.RUN_SPEED[actor.group]))
	for turn: float in [0.0, 0.65, -0.65, 1.1, -1.1]:
		var direction := forward.rotated(Vector3.UP, turn)
		var target := start + direction * step_length
		if scene_id==BOLG2 and actor.record.layer=="CH00_NPC_BOLG" and not _clear_cinema_step(id,to_local(target)):continue
		if not cinematic_active() and not preload("res://campaign/creature_body.gd").clears_party(actor.body,target,_members):continue
		var wall := PhysicsRayQueryParameters3D.create(start + Vector3.UP * .77, target + direction * .30 + Vector3.UP * .77, 1, ignore_self)
		if not space.intersect_ray(wall).is_empty(): continue
		var floor_ray := PhysicsRayQueryParameters3D.create(target + Vector3.UP * .52, target - Vector3.UP * .95, 1, floor_exclusions)
		var ground := space.intersect_ray(floor_ray)
		if ground.is_empty() or ground.normal.y < .55: continue
		unit.p = to_local(ground.position)
		unit.yaw = rotate_toward(float(unit.yaw), atan2(-direction.x, -direction.z), delta * 12.0)
		unit.clip = "RunSword" if actor.record.type in ["WarElf","WarHuman"] else "Run"
		unit.stride_speed = step_length / delta
		return false
	unit.clip = actor.record.idle
	unit.stride_speed = 0.0
	return false

func _clear_cinema_step(id:String, next:Vector3) -> bool:
	var at:=Vector2(next.x,next.z)
	var hero:Vector3=film._hero_pc.position
	if at.distance_to(Vector2(hero.x,hero.z))<1.68:return false
	for other:String in _hostile.get("CH00_NPC_BOLG",[]):
		if other==id:continue
		var pos:Vector3=combat[other].p
		if at.distance_squared_to(Vector2(pos.x,pos.z))<1.70*1.70:return false
	return true

func _move_route(id: String, delta: float) -> bool:
	var unit: Dictionary=combat[id]
	var record: Dictionary=DATA.data.routes.get(id,{})
	var goals: Array = record.get(unit.get("route",""),[])
	if unit.get("goal",0)>=goals.size():return false
	if elapsed < float(unit.get("start",0)):
		unit.clip = stage.units[id].record.idle
		unit.stride_speed = 0.0
		return true
	var action: Array=goals[unit.goal]
	var destination: Vector3=stage.native_pos(action[1])
	if int(action[0])==1:
		var surround:bool=scene_id==BOLG2 and stage.units[id].record.type=="Goblin Bolg Guard"
		var stop:=.45
		if surround and destination.distance_squared_to(film._hero_pc.position)<.15:
			# These two native marks coincide with Bilbo. Leave space for the
			# guard and his forward shield in the foreground of the authored shot.
			stop=3.10
		if not _step_toward(id,destination,delta,stop):
			if surround and is_zero_approx(float(unit.stride_speed)):
				var facing:Vector3=film._hero_pc.position-unit.p
				unit.yaw=rotate_toward(float(unit.yaw),atan2(-facing.x,-facing.z),8.0*delta)
				unit.clip=stage.units[id].names.get("combat_idle",stage.units[id].record.idle)
			return true
		if surround:
			var toward:Vector3=film._hero_pc.position-unit.p
			unit.yaw=atan2(-toward.x,-toward.z)
	else:
		var face: Vector3=destination-unit.p
		unit.yaw=atan2(-face.x,-face.z)
	unit.goal+=1
	unit.clip=stage.units[id].record.idle
	if scene_id==BOLG2 and stage.units[id].record.type=="Goblin Bolg Guard":
		unit.clip=stage.units[id].names.get("combat_idle",unit.clip)
	return unit.goal<goals.size()

func _step_cinematic_routes(delta: float) -> void:
	if scene_id not in [BATTLE,DROP,BOLG2]:return
	var layer: String = "CH00_NPC_BOLG" if scene_id==BOLG2 else "CH00_NPC_BAL1"
	for id in combat:
		var actor: Dictionary=stage.units[id]
		var unit: Dictionary=combat[id]
		if actor.record.layer!=layer or unit.hp<=0 or unit.get("route","")=="":continue
		_move_route(id,delta)
		actor.node.position=unit.p
		actor.node.rotation.y=unit.yaw
		stage.play_actor(id,unit,elapsed)

func _start(state: String, cut: String) -> void:
	if state != phase:
		for id in combat:
			var unit:Dictionary = combat[id]
			if unit.clip in ["Run","RunSword"] or float(unit.get("attack_until",0))>elapsed:
				Melee.cancel(unit)
				unit.clip = stage.units[id].record.idle
				unit.stride_speed = 0.0
				stage.play_actor(id,unit,elapsed)
	phase = state
	if state=="ladder":stage.ladder(2.0)
	if state!="ladder":
		_climbing.clear()
		lookout.released.clear()
	if cut in [BATTLE,BOLG]:
		for act:Dictionary in DATA.data.cinema.scenes[cut].actions:
			if act.Type!=6 or not combat.has(act.Object):continue
			var unit:Dictionary=combat[act.Object]
			if act.Object==Stage.BOLG and DATA.data.cinema.scenes[cut].pop_at_end:
				var placed:Dictionary=stage.units[act.Object].record
				unit.p=stage.point(placed.p)
				unit.yaw=deg_to_rad(placed.r[1])+PI
				continue
			unit.p=stage.native_pos(act.Location)
			if DATA.data.volumes.has(act.Facing):
				var face:Vector3=stage.native_pos(act.Facing)-unit.p
				unit.yaw=atan2(-face.x,-face.z)
	if cut==BATTLE:
		film.archer.set_spent(_broken,elapsed)
		_trigger_routes(9,elapsed+3.133333)
	elif cut==DROP:_trigger_routes(4,elapsed)
	elif cut==BOLG2:_trigger_routes(11,elapsed)
	scene_id = cut
	scene_time = 0.0
	_local_time = 0.0
	if not cut.is_empty() and is_visible_in_tree(): film.seek(cut,0.0)
	elif is_instance_valid(film): film.close()

func _fire_scripted_kegs(time:float,show_effect:bool) -> void:
	for id in POWDER_SHOTS:
		if _broken.has(id):continue
		var index:int=POWDER_SHOTS[id]
		var delay:float=DATA.data.rules["Action%d"%index]["Action%dExecuteDelay:f"%index]
		var contact: float = DATA.data.breakables[id].spike_contact_frame / 30.0
		if time < 3.133333 + delay + contact: continue
		for wall: String in DATA.data.breakables:
			if DATA.data.breakables[wall].get("blast_source","") == id:
				_broken[wall] = elapsed
				stage.set_broken(wall,true,show_effect)
		_broken[id]=elapsed
		# The film samples its original powder effects on the cutscene clock.
		stage.set_broken(id,true,show_effect,-1.)
		if show_effect:_sound("barrelexplode",stage.objects[id].position)

func _end_scene() -> Dictionary:
	var previous := scene_id
	if previous==BATTLE:_fire_scripted_kegs(INF,false)
	if previous in [INTRO,BATTLE,DROP]:
		_align_camera(previous)
		var count := 0
		for act: Dictionary in DATA.data.cinema.scenes[previous].actions:
			if int(act.Type)!=6 or act.Object!=Stage.HERO:continue
			var base: Vector3 = stage.native_pos(act.Location)
			var forward: Vector3 = stage.native_pos(act.Facing)-base
			for peer in _members.keys():
				var p: Node3D = _members[peer]
				if not is_instance_valid(p):continue
				p.global_position=to_global(base+Vector3.UP*0.12+Vector3.RIGHT*0.85*count)
				p.rotation.y=atan2(-forward.x,-forward.z)
				if p is CharacterBody3D:p.velocity=Vector3.ZERO
				count+=1
	match previous:
		INTRO: _start("approach","")
		BATTLE: _start("fight","")
		DROP: _start("ladder","")
		BOLG:
			for act:Dictionary in DATA.data.cinema.scenes[BOLG].actions:
				if act.Type!=6 or act.Object!=Stage.BOLG:continue
				var unit:Dictionary=combat[Stage.BOLG]
				unit.p=stage.native_pos(act.Location)
				var toward:Vector3=stage.native_pos(act.Facing)-unit.p
				unit.yaw=atan2(-toward.x,-toward.z)
				stage.units[Stage.BOLG].node.position=unit.p
				stage.units[Stage.BOLG].node.rotation.y=unit.yaw
			_start("bolg_second",BOLG2)
		BOLG2: _start("waking",WAKE)
		WAKE:
			_start("done","")
			_terminal_reported = true
			return {"finished":true,"text":"Сон окончился. Бильбо проснулся в Бэг-Энде."}
	return {"changed":true,"text":objective_text()}

func tick_party(delta: float, members: Dictionary) -> Dictionary:
	_members = members
	if phase=="done":
		if not _terminal_reported:
			_terminal_reported = true
			return {"finished":true}
		return {}
	if members.is_empty():return {}
	elapsed += maxf(delta,0)
	if cinematic_active():
		scene_time += delta
		if scene_id==BATTLE:_fire_scripted_kegs(scene_time,true)
		# Cine01 stages Bilbo and the camera. The Ravenhill armies retain their
		# ordinary AI and fight each other while Bilbo is under cinematic control.
		if scene_id==INTRO: _battle_step(minf(delta,.1),{})
		else: _step_cinematic_routes(delta)
		_local_time = scene_time
		if scene_time >= float(DATA.data.cinema.scenes[scene_id].duration):
			return _end_scene()
		return {}
	for peer in members:
		var player: Node3D = members[peer]
		if not is_instance_valid(player):continue
		var local := to_local(player.global_position)
		if local.y < -19:
			player.global_position = checkpoint()
			return {"respawn":{peer:player.global_position}}
		if phase=="approach" and stage.inside_volume(GATE,local):
			film.role=preload("res://campaign/interface/wardrobe.gd").player_role(player)
			_start("battle_intro",BATTLE)
			return {"changed":true,"text":JOURNAL.data.dream[QUEST_IDS[2]].title}
		if phase=="ladder":
			if stage.inside_volume(TOP,to_local(player.global_position)) or stage.inside_volume(EOL,local):
				_climbing.clear()
				film.role=preload("res://campaign/interface/wardrobe.gd").player_role(player)
				_start("bolg",BOLG)
				return {"changed":true}
	# Combat cooldowns use elapsed time; authored root travel advances each physics frame.
	_battle_step(minf(delta,0.1),members)
	return {}

func _battle_step(delta: float,members: Dictionary) -> void:
	for id in combat:
		var unit: Dictionary = combat[id]
		var actor: Dictionary = stage.units[id]
		var r: Dictionary = actor.record
		if float(unit.hp)<=0 or unit.hurt>elapsed:continue
		var hostile: bool = str(r.type).contains("Goblin")
		var active: bool = (phase=="fight" and r.layer=="CH00_NPC_BAL1") or (phase in ["opening","approach"] and r.layer=="CH00_NPC_RAV")
		if active and Melee.guarding(unit,actor,elapsed):
			stage.play_actor(id,unit,elapsed)
			continue
		if active and unit.get("attack_until",0)>0:
			Melee.advance(self,id,members,elapsed)
			if elapsed>=float(unit.attack_until):unit.attack_until=0.0
		if active and float(unit.get("attack_until",0))<=0.0:
			var attack_range := 24.0 if r.layer=="CH00_NPC_BAL1" else 12.0
			var distance := INF
			var destination: Vector3 = unit.p
			var enemy := ""
			var peer := 0
			if hostile:
				for member:int in members:
					var player:Node3D=members[member]
					if not is_instance_valid(player):continue
					var target:=to_local(player.global_position)
					var d:float=unit.p.distance_to(target)
					if d<distance:
						distance=d
						destination=target
						peer=member
			var opponents:Array=(_friendly if hostile else _hostile).get(r.layer,[])
			for guid:String in opponents:
				var other:Dictionary=combat[guid]
				if other.hp<=0:continue
				var d:float=unit.p.distance_to(other.p)
				if d<distance:
					distance=d
					destination=other.p
					enemy=guid
					peer=0
			if distance<=attack_range:
				var settings:=Melee.native_settings(id)
				var jump_attack:=Melee.jump_opportunity(id,unit,settings,distance,elapsed)
				var stop:=distance if jump_attack else float(settings.attack_radius)
				if _step_toward(id,destination,delta,stop):
					var facing:Vector3=Vector3.FORWARD.rotated(Vector3.UP,unit.yaw)
					var to_target:Vector3=(destination-Vector3(unit.p)).slide(Vector3.UP)
					var focus := enemy if not enemy.is_empty() else str(peer)
					if unit.get("melee_focus","")!=focus:
						unit.melee_focus=focus
						# Each fighter sizes up a new opponent before committing to a swing.
						var reaction := float(hash([id,focus])%607)/1000.
						unit.swing=maxf(unit.swing,elapsed+.08+reaction)
					if unit.swing<=elapsed and facing.dot(to_target.normalized())>.80:
						var variation:int=(id.hash()+int(unit.get("swings",0)))%GOBLIN_ATTACKS.size()
						var clip:String=GOBLIN_ATTACKS[variation] if hostile else "Attack"
						if jump_attack:
							clip="s_jump"
							unit.erase("jump_wanted")
						Melee.start(unit,clip,elapsed,actor,settings,enemy,peer)
						unit.swing+=float(hash([id,unit.swings])%291)/1000.
						_combat_updates[id]=true
						Melee.defend(self,enemy,id,unit.attack_until)
					else:unit.clip=actor.names.get("combat_idle",r.idle)
			elif not _move_route(id,delta):
				unit.clip=r.idle
		elif phase=="ladder" and r.layer=="CH00_NPC_BAL1":
			_move_route(id,delta)
		if r.layer=="CH00_NPC_BAL1" or r.layer=="CH00_NPC_RAV":
			actor.node.position=unit.p
			actor.node.rotation.y=unit.yaw
			stage.play_actor(id,unit,elapsed)
	if phase=="fight" and _defeated()==required.size(): _start("ladder_film",DROP)

func take_combat_update() -> Dictionary:
	if _combat_updates.is_empty():return {}
	var units:Dictionary={}
	for id:String in _combat_updates:
		units[id]=combat[id].duplicate(true)
	_combat_updates.clear()
	var reactions:=_reaction_updates.duplicate()
	_reaction_updates.clear()
	return {"phase":phase,"scene":scene_id,"epoch":_effects_epoch,"clock":elapsed,"units":units,"sounds":_sound_events,"reactions":reactions}

func receive_combat_update(data:Dictionary) -> void:
	if not _received_snapshot or int(data.epoch)!=_effects_epoch or data.phase!=phase or data.scene!=scene_id or float(data.clock)<elapsed:return
	elapsed=float(data.clock)
	for id:String in data.units:
		if not combat.has(id):continue
		_replica_moves.erase(id)
		var u:Dictionary=data.units[id]
		var actor:Dictionary=stage.units[id]
		combat[id]=u
		actor.node.position=u.p
		actor.node.rotation.y=u.yaw
		actor.body.collision_layer=1 if float(u.hp)>0 and actor.node.visible else 0
		stage.play_actor(id,u,elapsed)
	for peer in data.reactions:
		var cue:Dictionary=data.reactions[peer]
		_player_hurt[peer]=cue.at
		_show_dream_reaction(int(peer),cue,elapsed)
	_receive_sounds(data.sounds)

func _receive_sounds(sounds:Array) -> void:
	for event:Array in sounds:
		if int(event[0])<=_sound_sequence:continue
		if _received_snapshot and elapsed-float(event[3])<.8:_play_at(event[1],event[2])
		_sound_sequence=int(event[0])
	_sound_events=sounds.duplicate(true)

func _apply_swing_root(id:String,delta_root:Vector3) -> void:
	var unit:Dictionary=combat[id]
	var actor:Dictionary=stage.units[id]
	var start:=to_global(unit.p)
	var motion:=delta_root.rotated(Vector3.UP,float(unit.yaw))*float(actor.record.scale)
	var next:=start+motion
	if not preload("res://campaign/creature_body.gd").clears_party(actor.body,next,_members):return
	var self_shape:CapsuleShape3D=actor.body.get_child(0).shape
	for other_id:String in combat:
		if id==other_id or combat[other_id].hp<=0:continue
		var opponent:Dictionary=stage.units[other_id]
		if opponent.record.layer!=actor.record.layer:continue
		var offset:Vector3=to_global(combat[other_id].p)-start
		if absf(offset.y)>1.8:continue
		offset.y=0
		var body:CapsuleShape3D=opponent.body.get_child(0).shape
		var gap:=(self_shape.radius+body.radius)**2
		var after:=(offset-motion).length_squared()
		if after<gap and after<offset.length_squared():return
	var excluded:Array[RID]=stage.actor_bodies.duplicate()
	for member in _members.values():
		if member is CollisionObject3D:excluded.append(member.get_rid())
	var space:=get_world_3d().direct_space_state
	var floor_ray:=PhysicsRayQueryParameters3D.create(next+Vector3.UP*.55,next-Vector3.UP*.85,1,excluded)
	var ground:=space.intersect_ray(floor_ray)
	if ground.is_empty() or ground.normal.y<.55:return
	# Cast the actual upright body along the slope, slightly above its supporting
	# plane. A waist-high ray would let the shoulders move through a wall.
	var shape:CollisionShape3D=actor.body.get_child(0)
	var sweep:=PhysicsShapeQueryParameters3D.new()
	sweep.shape=shape.shape
	sweep.transform=shape.global_transform
	sweep.transform.origin=start+(shape.global_position-actor.node.global_position)+Vector3.UP*.035
	sweep.motion=ground.position-start
	sweep.exclude=excluded
	sweep.collision_mask=1
	sweep.margin=.004
	var fractions:=space.cast_motion(sweep)
	if fractions.is_empty():return
	var safe:=float(fractions[0])
	if safe<1.0:safe=maxf(0.0,safe-.025/maxf(.001,sweep.motion.length()))
	if safe<.001:return
	unit.p=to_local(start+sweep.motion*safe)
	actor.node.position=unit.p

func _strike_path_clear(id:String,target:CollisionObject3D) -> bool:
	var from:Vector3=stage.units[id].node.global_position+Vector3.UP*.85
	var to:=target.global_position+Vector3.UP*.78
	if from.distance_squared_to(to)<.01:return true
	var skipped:Array[RID]=stage.actor_bodies.duplicate()
	for p in _members.values():
		if p is CollisionObject3D:skipped.append(p.get_rid())
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,1,skipped)).is_empty()

func _dream_player_contact(peer:int,centre:Vector3,from:Vector3) -> bool:
	if elapsed-float(_player_hurt.get(peer,-1.0))<.5 or not _members.has(peer):return false
	var p:Node3D=_members[peer]
	var behind:bool=(-p.global_basis.z).dot(from-p.global_position)<0
	var cue:Dictionary={"at":elapsed,"back":not behind}
	_player_hurt[peer]=elapsed
	_reaction_updates[peer]=cue
	_show_dream_reaction(peer,cue,elapsed)
	# Meridian's chapter-zero Pain handler enters Knockback but bypasses base health loss.
	_sound("enemybladeimpactenemyblade_00",to_local(centre))
	return true

func _show_dream_reaction(peer:int,cue:Dictionary,now:float) -> void:
	var game:=get_parent()
	if game and game.has_method("dream_reaction"):
		game.dream_reaction(peer,bool(cue.back),maxf(0.0,now-float(cue.at)))

func _process(delta: float) -> void:
	if not is_visible_in_tree() or not stage: return
	_sync_audio()
	if not _replica_moves.is_empty():
		_replica_time += delta
		var u := clampf(_replica_time / _replica_interval, 0.0, 1.0)
		for id in _replica_moves:
			var node: Node3D = stage.units[id].node
			var prior: Array = _replica_moves[id]
			node.position = Vector3(prior[0]).lerp(combat[id].p, u)
			node.rotation.y = lerp_angle(prior[1], combat[id].yaw, u)
		if u >= 1.0: _replica_moves.clear()
	if cinematic_active():
		_local_time = minf(_local_time+delta,float(DATA.data.cinema.scenes[scene_id].duration))
		film.seek(scene_id,_local_time)
	if phase=="ladder_film": stage.ladder(_local_time)
	elif phase in ["ladder","bolg","bolg_second","waking","done"]: stage.ladder(2.0)
	else: stage.ladder(0.0)
	if phase=="battle_intro":stage.spikes(maxf(_local_time-3.13,0.0))
	else:stage.spikes(2.0 if phase not in ["opening","approach"] else 0.0)

func _sound(cue: String, local: Vector3) -> void:
	_sound_sequence+=1
	_sound_events.append([_sound_sequence,cue,local,elapsed])
	if _sound_events.size()>24:_sound_events.pop_front()
	_play_at(cue,local)

func _play_at(cue: String, local: Vector3) -> void:
	var blades:=cue in ["enemybladeimpactenemyblade_00","enemybladeimpactenemyblade_01","enemybladeimpactenemyblade_02"]
	if not is_visible_in_tree() or not (blades or cue in ["stoneswoosh_00","stingswoosh_00","throwingstoneimpactflesh_00","stingimpactflesh_00","goblinflinchvox_00","bowfire","barrelexplode"]):return
	if not _sounds.has(cue):
		var path := "res://campaign/ch00/audio/"+cue+".ogg"
		_sounds[cue] = load(path) if ResourceLoader.exists(path) else AudioStreamOggVorbis.load_from_file(path)
	if not _sounds[cue]:return
	var effect:=AudioStreamPlayer3D.new()
	effect.stream=_sounds[cue]
	effect.max_distance=39.0
	effect.unit_size=5.0
	effect.volume_db=-13.0 if blades else -6.0
	effect.position=local+Vector3.UP*.85
	add_child(effect)
	effect.finished.connect(effect.queue_free)
	effect.play()

func _sync_audio() -> void:
	if phase in ["done","waking"]:
		if _ambience.playing:_ambience.stop()
		if _music.playing:_music.stop()
		return
	if not _ambience.playing:_ambience.play()
	var cue := "opening" if phase in ["opening","approach","battle_intro","fight","ladder_film","ladder"] else "bolg"
	if _music_cue!=cue:
		_music_cue=cue
		_music.stream = preload("res://campaign/ch00/audio/music_beornbolglvl1.ogg") if cue=="opening" else preload("res://campaign/ch00/audio/music_beornbolgsuccess.ogg")
		_music.play()
	if phase=="battle_intro" and _local_time>=film.archer.RELEASE and not _bow_fired:
		_bow_fired=true
		_play_at("bowfire",stage.units["0D8AD590_E29A0400"].node.position)
	elif phase in ["opening","approach"]:_bow_fired=false
	if phase=="battle_intro" and _local_time>=3.63 and not _battle_voice:
		_battle_voice=true
		_voice.play()
	elif phase=="opening" or phase=="approach":_battle_voice=false

func snapshot() -> Dictionary:
	return {"v":1,"native_facing":true,"effects_epoch":_effects_epoch,"member_hurt":_player_hurt.duplicate(),"phase":phase,"film":scene_id,"film_role":film.role,"t":scene_time,"clock":elapsed,"units":combat.duplicate(true),
		"broken":_broken.duplicate(),"sounds":_sound_events.duplicate(true),"climbers":_climbing.duplicate(true),"cooldown":_swings.duplicate(true)}

func restore(data: Dictionary) -> void:
	if int(data.get("v",0))!=1 or not data.get("units") is Dictionary:return
	var next_scene := str(data.get("film",""))
	var t := float(data.get("t",0))
	if next_scene!=scene_id or absf(_local_time-t)>0.35:_local_time=t
	var changed := next_scene!=scene_id
	var source_epoch:=int(data.get("effects_epoch",0))
	if multiplayer.is_server() or source_epoch!=_effects_epoch or float(data.clock)<elapsed-.001:
		# Loading resets the sequence, also when loading a pre-epoch save in-place.
		_effects_epoch=hash([OS.get_process_id(),Time.get_ticks_usec()]) if multiplayer.is_server() else source_epoch
		_received_snapshot=false
		_sound_sequence=0
		_reaction_updates.clear()
	_player_hurt=data.get("member_hurt",{}).duplicate()
	if next_scene.is_empty() and scene_id in [INTRO,BATTLE,DROP]:_align_camera(scene_id)
	scene_id=next_scene
	film.role=str(data.get("film_role",""))
	phase=str(data.phase)
	scene_time=t
	var previous_clock:=_last_full_clock
	elapsed=float(data.clock)
	_last_full_clock=elapsed
	_combat_updates.clear()
	var smooth := _received_snapshot and not changed and elapsed > previous_clock and elapsed - previous_clock < .4 and not multiplayer.is_server()
	_replica_moves.clear()
	_replica_time = 0.0
	_replica_interval = clampf(elapsed - previous_clock, 1.0/60.0, .25)
	var broken: Dictionary=data.get("broken",{}).duplicate()
	# Existing saves may predate explosion damage to scenery.
	for wall: String in DATA.data.breakables:
		var keg: String = DATA.data.breakables[wall].get("blast_source","")
		if not keg.is_empty() and broken.has(keg): broken[wall] = broken[keg]
	for id: String in _broken:
		if not broken.has(id):stage.set_broken(id,false)
	for id: String in broken:
		if not _broken.has(id):
			var age:=maxf(0.,elapsed-float(broken[id]))
			stage.set_broken(id,true,_received_snapshot and age<.8,-1. if scene_id==BATTLE else age)
	_broken=broken.duplicate()
	if scene_id==BATTLE:film.archer.set_spent(_broken,elapsed-scene_time)
	_receive_sounds(data.get("sounds",[]))
	_received_snapshot=true
	_climbing.clear()
	for key in data.get("climbers",{}):
		var climb:Dictionary=data.climbers[key]
		if climb.has("x"):_climbing[int(key)]=climb.duplicate()

	_swings=data.get("cooldown",{}).duplicate(true)
	for id in data.units:
		if not combat.has(id):continue
		var u: Dictionary = data.units[id].duplicate(true)
		var actor: Dictionary = stage.units[id]
		if not data.get("native_facing",false) and Vector3(u.p).distance_to(stage.point(actor.record.p)) < .02 and absf(angle_difference(u.yaw, deg_to_rad(float(actor.record.r[1])))) < .001:
			u.yaw = wrapf(float(u.yaw) + PI,-PI,PI)
		# Legacy saves did not store the nine native Link9 team assignments.
		if not u.has("team") and actor.record.layer=="CH00_NPC_BAL1" and not str(actor.record.type).contains("Goblin") and phase in ["fight","ladder_film","ladder","bolg","bolg_second","waking","done"]:
			u.team=1
		Melee.restore(u,actor,elapsed)
		combat[id]=u
		stage.units[id].body.collision_layer = 1 if float(u.hp)>0 and stage.units[id].node.visible else 0
		var node: Node3D = stage.units[id].node
		if smooth and node.position.distance_squared_to(u.p) < 9.0 and not node.position.is_equal_approx(u.p):
			_replica_moves[id] = [node.position, node.rotation.y]
		else:
			node.position=u.p
			node.rotation.y=u.yaw
		stage.play_actor(id,u,elapsed)
	if changed and scene_id.is_empty():film.close()
	if cinematic_active() and is_visible_in_tree():film.seek(scene_id,_local_time)

