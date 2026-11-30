extends Node
## Authoritative outdoor interactions. Multiplayer callers validate the player's
## area and distance before calling interact, then distribute the snapshot.

const CATALOG := preload("res://ch01_quests_data/catalog.json")
const KIDS := ["Hamfast", "Hilda", "Bell", "Sadoc"]
var _targets: Array = []
var _by_id: Dictionary = {}
var _active: Dictionary = {}
var _done: Dictionary = {}
var _taken: Dictionary = {}
var _inventory: Dictionary = {}
var _flags: Dictionary = {}
var _locks: Dictionary = {}
var guest_locks: Dictionary = {}
var lock_clock := 0.0
var _travel: Dictionary = {}
var _provision_voices: Array[String] = []
var _world: Node3D
var _actors: Node3D
var _timing := RegEx.new()
var _creaky_bodies := {}
var _observer_exclusions: Array[RID] = []

func _init() -> void:
	_targets = CATALOG.data.targets.duplicate()
	for t in CATALOG.data.targets:
		_by_id[t.id] = t
		if t.action == "jar":
			var drop := {"id": "nails_" + str(t.id), "jar": t.id, "guid": "", "kind": "pickup",
				"layer": "QUEST_PICK_UPS", "geometry": "nails.rgeom", "pos": t.pos, "action": "pickup",
				"label": "Гвозди", "item": "NAILS", "amount": 1}
			_targets.append(drop)
			_by_id[drop.id] = drop
	_timing.compile("<[0-9.]+>")
	_activate(["GOTO_INN", "WALKING_STICK"])

func targets() -> Array:
	return _targets

func bind_actors(world: Node3D, actors: Node3D) -> void:
	_world=world
	_actors=actors
	for guid in CATALOG.data.squeaky_boards:
		var board: Node3D = world.get_object(guid)
		if board: _creaky_bodies[board] = true
	# Native NAVWALLS can stop Bilbo without blocking an NPC's sightline.
	for row in world.manifest.walls:
		if row.guid not in CATALOG.data.sight_walls:
			var barrier := world.get_object(row.guid) as CollisionObject3D
			if barrier: _observer_exclusions.append(barrier.get_rid())
	for obstacle in world.get_tree().get_nodes_in_group("character_obstacle"):
		if obstacle is CollisionObject3D: _observer_exclusions.append(obstacle.get_rid())

func journal() -> Array:
	var entries := []
	for q in CATALOG.data.quests:
		if not _active.has(q) and not _done.has(q):
			continue
		var entry: Dictionary = CATALOG.data.quests[q].duplicate()
		entry["status"] = "completed" if _done.has(q) else "active"
		entries.append(entry)
	return entries

func objective_text() -> String:
	if is_completed("GOTO_INN"):
		return "Глава завершена · «Нежданная вечеринка»"
	for q in ["WALKING_STICK", "HAMMER", "NAILS", "FIX_BRIDGE", "GOTO_INN"]:
		if _active.has(q) and not is_completed(q):
			return str(CATALOG.data.quests[q].title)
	return ""

func carrier() -> int:
	return int(_flags.get("carrier", 0))

func on_churn_porch(source:Vector3) -> bool:
	var row:Dictionary=_by_id["CA3DD20F_41F8D400"]
	var point:Vector3=(source-_v3(row.pos)).rotated(Vector3.UP,-deg_to_rad(float(row.yaw))).abs()
	var size:=_v3(row.half_size)
	return point.x<=size.x and point.y<=size.y and point.z<=size.z

func put_down_churn(peer:int, source:Vector3) -> Dictionary:
	if carrier()!=peer:return {}
	_flags.erase("carrier")
	_flags["churn_ground"]=[source.x,source.y,source.z]
	return _message("Маслобойка на земле. Её можно снова поднять.")

func is_completed(quest: String) -> bool:
	return _done.has(quest)

func sync_opening(staff: bool, talked: bool) -> void:
	if staff:
		_finish("WALKING_STICK")
	if talked:
		_flags["gandalf"] = true

func leave_bag_end(peer_id: int) -> Dictionary:
	var flag := "left_bag_end_%d" % peer_id
	if _flags.has(flag): return {}
	_flags[flag] = true
	return _cinema("Cine02_BilboLostPennies")

const STONE_CAPACITY:=10
const STONE_REGROW_SECONDS:=30.
func stone_capacity() -> int:
	return STONE_CAPACITY*(1+clampi(item_count("ROCK BAG"),0,2))

func medicine_rank() -> int:
	return clampi(item_count("MEDICINE CHEST"),0,2)

func medicine_capacity() -> int:
	return 5*(1+medicine_rank())

var stone_regrowth:Dictionary={}

func advance_stones(dt:float) -> bool:
	var changed:=false
	for id in stone_regrowth.keys():
		stone_regrowth[id]-=dt
		if stone_regrowth[id]<=0:
			stone_regrowth.erase(id)
			_taken.erase(id)
			changed=true
	return changed

func snapshot() -> Dictionary:
	return {"version":1,"pending_provision_voices":_provision_voices.duplicate(),"regrowing_stones":stone_regrowth.duplicate(),"active":_active.duplicate(),"done":_done.duplicate(),
		"taken":_taken.duplicate(),"inventory":_inventory.duplicate(),"flags":_flags.duplicate()}

func restore(data: Dictionary) -> void:
	if data.get("version") != 1: return
	for key in ["active", "done", "taken", "inventory", "flags"]:
		if not data.get(key) is Dictionary: return
	_active = data.active.duplicate()
	_done = data.done.duplicate()
	_taken = data.taken.duplicate()
	_inventory = data.inventory.duplicate()
	if _inventory.has("STONES"):_inventory.STONES=mini(int(_inventory.STONES),stone_capacity())
	_flags = data.flags.duplicate()
	stone_regrowth=data.get("regrowing_stones",{}).duplicate()
	if not data.has("regrowing_stones"):
		for id in _taken:
			if _by_id.has(id) and _by_id[id].get("item","")=="STONES":stone_regrowth[id]=STONE_REGROW_SECONDS
	_locks.clear()
	_travel.clear()
	_provision_voices.clear()
	for key in data.get("pending_provision_voices",[]):
		if key in ["BILBO_01_16","BILBO_01_19"]:_provision_voices.append(key)

func release_player(peer_id: int) -> void:
	if _flags.get("carrier",0) == peer_id: _flags.erase("carrier")
	_locks.erase(peer_id)
	_travel.erase(peer_id)

func reset_travel(peer_id: int) -> void:
	_travel.erase(peer_id)

func target_visible(id: String) -> bool:
	if not _by_id.has(id) or _taken.has(id): return false
	var t: Dictionary = _by_id[id]
	if t.has("jar"): return _flags.has(id)
	match str(t.action):
		"churn": return not _flags.has("churn_delivered") and not _flags.has("carrier")
		"porch": return _flags.has("carrier")
		"well": return is_completed("HIDEGOSEEK")
		"Hobbit_Gadling": return not is_completed("HIDEGOSEEK")
	if t.get("requires_drop",false): return _flags.has("dropped_" + id)
	if t.layer == "BRIDGE_FINAL": return is_completed("FIX_BRIDGE")
	if t.get("item","") == "WATER OF VIGOR": return _flags.has("well")
	return true

func target_position(id: String) -> Vector3:
	if not _by_id.has(id): return Vector3.ZERO
	var t: Dictionary = _by_id[id]
	if t.action=="churn" and _flags.has("churn_ground"):return _v3(_flags.churn_ground)
	var p: Array = t.hide_pos if t.has("hide_pos") and _flags.has("seek") else t.pos
	return Vector3(p[0],p[1],p[2])

func _activate(quests: Array) -> void:
	for q in quests:
		if not is_completed(q):
			_active[q] = true

func _finish(q: String) -> void:
	_done[q] = true
	_active.erase(q)

func scarecrow_hits(id:String) -> int:
	if _flags.has(id):return 3
	return int(_flags.get("scarecrow_hits",{}).get(id,0))

func struck_scarecrow(id:String) -> Dictionary:
	if not _by_id.has(id) or _by_id[id].action!="scarecrow" or _flags.has(id):return {}
	# ScarecrowIdle cycles its own pain counter 0, 1, 2, then forces
	# the strong reaction. Native Link97 waits for all three actors.
	var hits:=scarecrow_hits(id)+1
	var partial:Dictionary=_flags.get("scarecrow_hits",{}).duplicate()
	if hits<3:
		partial[id]=hits
		_flags["scarecrow_hits"]=partial
		return _message("")
	partial.erase(id)
	_flags["scarecrow_hits"]=partial
	_flags[id]=true
	var cleared:=int(_flags.get("crows",0))+1
	_flags["crows"]=cleared
	var result:=_message("Вороны разлетелись · %d из 3" % cleared)
	if cleared==3:
		_give("WHEAT",1)
		_award_courage(result,50)
	return result

func strike_jar(id: String) -> bool:
	if not is_completed("WALKING_STICK") or not target_visible(id) or _by_id[id].action != "jar": return false
	_taken[id] = true
	_flags["nails_" + id] = true
	return true

func struck_apple(id: String) -> Dictionary:
	if not target_visible(id) or _by_id[id].action!="knock_apple": return {}
	_taken[id]=true
	_flags["dropped_"+str(_by_id[id].drop_id)]=true
	var result:=_message("Яблоко упало. Подберите его под деревом.")
	result["sound"]="APPLEFALL"
	return result

func item_count(item: String) -> int:
	return int(_inventory.get(item,0))

# A native Add Inventory COURAGE action launches a group of pickups.
# Only this authority credits it. Presentation on each peer is disposable.
func _award_courage(result: Dictionary, amount: int) -> void:
	_give("COURAGE",amount)
	if not result.has("courage_awards"):result.courage_awards=[]
	result.courage_awards.append(amount)

func _give(item: String, amount: int) -> void:
	var count := int(_inventory.get(item,0)) + amount
	if count > 0: _inventory[item] = count
	else: _inventory.erase(item)

# Inventory triggers in native Links 26/27 latch, so an earlier partial hand-in
# still counts towards Bilbo's full-provisions observation.
func _provision_observations() -> void:
	var fulfilled:=0
	for q in CATALOG.data.delivery:
		var recipe: Dictionary=CATALOG.data.delivery[q]
		if is_completed(q) or item_count(recipe.item)>=int(recipe.amount):fulfilled+=1
	if fulfilled>0 and not _flags.has("first_provision_voice"):
		_flags["first_provision_voice"]=true
		_provision_voices.append("BILBO_01_16")
	if fulfilled==CATALOG.data.delivery.size() and not _flags.has("all_provisions_voice"):
		_flags["all_provisions_voice"]=true
		_provision_voices.append("BILBO_01_19")

func take_provision_voice() -> Dictionary:
	if _provision_voices.is_empty():return {}
	var key:String=_provision_voices.pop_front()
	var line:=_speech([key])
	return {"ambient_voice":key, "text":line.text}

func _message(text: String) -> Dictionary:
	return {"ok":true, "text":text, "lines":[], "voices":[]}

func _speech(keys: Array, fallback := "") -> Dictionary:
	var ret := _message(fallback)
	for key in keys:
		var line: Array = CATALOG.data.subtitles.get(key,[])
		if line.is_empty(): continue
		var msg := _timing.sub(str(line[0]),"",true).replace("  "," ").strip_edges()
		ret.lines.append(str(line[1]) + ": " + msg if line[1] else msg)
		ret.voices.append(key)
	if not ret.lines.is_empty(): ret.text = ret.lines[0]
	return ret

func _cinema(name: String) -> Dictionary:
	var keys := []
	for cue in CATALOG.data.cinemas.get(name,[]): keys.append(cue.key)
	var ret := _speech(keys)
	ret["cinema"] = name
	return ret

func _v3(value: Array) -> Vector3:
	return Vector3(value[0],value[1],value[2])

func near_coop(peer: int) -> bool:
	return _travel.get(peer, {}).get("zone", "") == "coop"

func creaky_step(member: CharacterBody3D) -> bool:
	var at := member.global_position
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.13, at - Vector3.UP * 0.15, 1, [member.get_rid()])
	var hit := member.get_world_3d().direct_space_state.intersect_ray(query)
	return _creaky_bodies.has(hit.get("collider"))

func _clear_sight(eye: Vector3, target: Vector3, peer: int, prop: CollisionObject3D = null) -> bool:
	var excluded := _observer_exclusions.duplicate()
	if prop: excluded.append(prop.get_rid())
	var player: CollisionObject3D = get_parent().players.get(peer)
	if player: excluded.append(player.get_rid())
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1, excluded)
	return _world.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _detect(guard: Dictionary, peer: int, source: Vector3, noise: int, crouched: bool, creak: bool, clock: float) -> bool:
	var pos := _v3(guard.pos)
	var facing := Vector3.BACK.rotated(Vector3.UP, deg_to_rad(float(guard.yaw)))
	var npc: Node3D
	if is_instance_valid(_actors):
		if guard.zone == "holman" and _actors.holman_asleep: return false
		npc = _actors.actor_by_guid(guard.guid)
		if npc:
			pos = _world.to_local(npc.global_position) / _world.SOURCE_SCALE
			facing = -npc.global_basis.z.normalized()
	var offset := source - pos
	var distance := offset.length()
	if guard.zone == "coop":
		return creak and distance <= float(guard.loud)
	if distance > maxf(float(guard.loud), float(guard.sight)): return false
	var direction := offset.normalized()
	# Native SenseController::CanSee compares the 3D direction against half
	# the default 120-degree cone, then casts between the two body centres.
	if distance <= float(guard.sight) and facing.dot(direction) >= 0.5:
		if not npc or not guard.los: return true
		var eye: Vector3 = npc.global_position + Vector3.UP * float(guard.center_y) * _world.SOURCE_SCALE
		var body: Vector3 = _world.source_to_world(source) + Vector3.UP * (0.68 if crouched else 0.85)
		if _clear_sight(eye, body, peer): return true
	if npc and noise > 0 and distance <= float(guard.loud if noise > 1 else guard.quiet):
		_actors.listen_to_step(guard.guid, atan2(-direction.x, -direction.z), clock, float(guard.alert_time))
	return false

func step_player(peer: int, source: Vector3, noise: int, in_water := true, crouched := false, creak := false, clock := 0.0) -> Dictionary:
	var state: Dictionary = _travel.get(peer,{"previous":source,"inside":{}})
	var previous: Vector3 = state.previous
	state.previous = source
	_travel[peer] = state
	var result := {}
	for volume in CATALOG.data.volumes:
		if volume.action == "lily_failure" and not in_water:
			state.inside[volume.guid] = false
			continue
		var center := _v3(volume.pos)
		var half_size := _v3(volume.size)
		var bounds := AABB(-half_size,2*half_size)
		var yaw := -deg_to_rad(float(volume.yaw))
		var here := (source-center).rotated(Vector3.UP,yaw)
		var there := (previous-center).rotated(Vector3.UP,yaw)
		var inside := bounds.has_point(here)
		var entered: bool = not state.inside.get(volume.guid,false) and (inside or (
			here.distance_to(there)<160 and bounds.intersects_segment(there,here) != null))
		state.inside[volume.guid]=inside
		if entered:
			var event := _enter_volume(str(volume.action),state)
			if not event.is_empty(): result=event
	var zone := str(state.get("zone",""))
	if zone.is_empty(): return result
	for guard in CATALOG.data.guards:
		if zone != guard.zone or not _detect(guard, peer, source, noise, crouched, creak, clock): continue
		state.erase("zone")
		var scene_name := "Cin_Chicken_Coop"
		if zone == "holman":
			var catches := int(_flags.get("holman_catches", 0))
			scene_name = CATALOG.data.holman_scenes[catches % CATALOG.data.holman_scenes.size()]
			_flags["holman_catches"] = catches + 1
		result = _cinema(scene_name)
		result["text"]="Куры проснулись. Обойдите скрипучие доски." if zone=="coop" else "Холман заметил Бильбо. Скройтесь за изгородью."
		result["respawn"]=CATALOG.data.returns[zone]
		result["stealth_zone"]=zone
		return result
	return result

func _enter_volume(action: String, state: Dictionary) -> Dictionary:
	match action:
		"bombur_intro":
			if not _flags.has("bombur"):return _bombur()
		"hide_game":
			if not _flags.has("seek"): return _child("Hamfast")
		"bridge_intro":
			if not _active.has("FIX_BRIDGE") and not is_completed("FIX_BRIDGE"): return _sandyman()
		"orchard_hint":
			if not _flags.has("orchard_hint"):
				_flags["orchard_hint"]=true
				return _cinema("BilboAppleTreeConv")
		"coop_enter": state["zone"]="coop"
		"holman_enter": state["zone"]="holman"
		"coop_exit","holman_exit": state.erase("zone")
		"lily_restart": state["pond"]=true
		"lily_failure": state.erase("pond")
		"lily_success":
			if state.get("pond",false) and not _flags.has("pond_won"):
				_flags["pond_won"]=true
				var result:=_message("Пруд пройден по кувшинкам · 100 очков смелости")
				_award_courage(result,100)
				return result
	return {}

func interact(id: String, peer_id := 1) -> Dictionary:
	if not target_visible(id):
		return {"ok":false,"text":"","lines":[],"voices":[],"completed":[]}
	var previous := _done.duplicate()
	var t: Dictionary = _by_id[id]
	var answer: Dictionary
	if t.kind == "npc": answer = _talk(t)
	else: answer = _use(t,peer_id)
	_provision_observations()
	answer["completed"] = []
	for q in _done:
		if not previous.has(q): answer.completed.append(CATALOG.data.quests[q].title)
	return answer

func return_guarded_pickups(item:String, ids:Array)->void:
	var quest:="BERRIES" if item=="BERRY" else "EGGS"
	if is_completed(quest):return # Bombur may already have accepted the party's produce.
	var returned:=0
	for id in ids:
		if _by_id.get(id,{}).get("item")!=item or not _taken.erase(id):continue
		returned+=1
	if returned==0:return
	_give(item,-returned)
	if item_count(item)<3 and _flags.erase("reward_"+item):_give("COURAGE",-50)

func _use(t: Dictionary, peer_id: int) -> Dictionary:
	match str(t.action):
		"inspect":
			var views:Array=t.cinema_options
			var index:=int(_flags.get(t.id,0))
			if views.size()>1:_flags[t.id]=(index+1)%views.size()
			return _cinema(views[index%views.size()])
		"pickup":
			var received:=int(t.amount)
			if t.item=="STONES":
				received=mini(received,stone_capacity()-item_count("STONES"))
				if received<=0:return {"ok":false,"text":"Сумка для камней полна"}
				stone_regrowth[t.id]=STONE_REGROW_SECONDS
				_flags["had_stones"]=true
			_taken[t.id] = true
			_give(t.item,received)
			if t.has("jar"):
				_flags.erase(t.id)
				if item_count("NAILS") >= 3: _finish("NAILS")
			var result := _message("%s · %d" % [t.label,received])
			var milestones := {"APPLE":3,"BERRY":3,"EGG":3,"SEWING NEEDLE":1}
			if milestones.has(t.item) and _inventory[t.item]>=milestones[t.item] and not _flags.has("reward_"+t.item):
				_flags["reward_"+t.item]=true
				_award_courage(result,100 if t.item=="SEWING NEEDLE" else 50)
			if t.item=="STONES":result.text+=" · 2 — выбрать камни"
			result["item"] = t.item
			result["amount"] = received
			return result
		"knock_apple":
			if not _inventory.has("STONES"): return _message("Подберите камни в яблоневом саду.")
			_give("STONES",-1)
			return struck_apple(t.id)
		"jar":
			return {"ok":false,"text":"","lines":[],"voices":[]}
		"chest": return _open_chest(t,peer_id)
		"scarecrow":
			return {}
		"churn":
			_flags["carrier"] = peer_id
			_activate(["BUTTERCHURN"])
			return _message("W — нести маслобойку, мышь — повернуть. Отнесите её на крыльцо Ханны.")
		"porch":
			if _flags.get("carrier") != peer_id: return _message("Маслобойку несёт ваш спутник.")
			_flags.erase("carrier")
			_flags.erase("churn_ground")
			_flags["churn_delivered"] = true
			return _message("Маслобойка на крыльце. Поговорите с Ханной.")
		"well":
			_flags["well"] = true
			_taken[t.id] = true
			return _message("Ведро поднято. Заберите живую воду.")
		"end":
			if not is_completed("WALKING_STICK"): return _message("Сначала заберите посох в Бэг-Энде.")
			if not is_completed("FIX_BRIDGE"): return _message("Сначала помогите Сэндиману починить мост.")
			if not is_completed("GOTO_INN"):
				_finish("GOTO_INN")
				_taken[t.id] = true
			var result := _message("Бильбо добрался до «Зелёного дракона». Глава завершена.")
			result["cinema"] = "Cine10_NEW_GreenDragonInn"
			return result
	return _message("")

const LockPins := preload("res://ch01_quest_lock.gd")

func lock_views() -> Dictionary:
	var result := {}
	for peer in _locks:
		result[peer] = LockPins.view(_locks[peer], roundi(lock_clock*1000))
	return result

func advance_locks(delta: float, players: Dictionary, out: Dictionary, positions: Dictionary, outdoor_zone: String) -> Dictionary:
	lock_clock += delta
	var events := {}
	for peer in _locks.keys():
		var a: Dictionary = _locks[peer]
		if not players.has(peer) or out.get(peer) != outdoor_zone or not positions.has(a.id) or players[peer].global_position.distance_to(positions[a.id]) > 2.8:
			_locks.erase(peer)
			events[peer] = {"lock_outcome":"cancel","text":"Вы отошли от замка."}
		elif lock_clock*1000 >= int(a.deadline):
			_locks.erase(peer)
			events[peer] = {"lock_outcome":"failed","text":"Время вышло. Замок можно попробовать снова."}
	return events

func _open_chest(t: Dictionary, peer_id: int) -> Dictionary:
	for other in _locks:
		if _locks[other].id == t.id:
			return _message("Этот сундук уже взламывает спутник." if other != peer_id else "Совместите указатель с зелёным.")
	var a := LockPins.begin(t, roundi(lock_clock*1000))
	a.peer = peer_id
	_locks[peer_id] = a
	return _message(LockPins.instructions(int(t.pins)))

func operate_lock(peer: int, cmd: String, serial: int, revision: int, age: int) -> Dictionary:
	var a: Dictionary = _locks.get(peer,{})
	if a.is_empty() or int(a.serial)!=serial or int(a.revision)!=revision or _taken.has(a.id): return {}
	if cmd=="cancel":
		_locks.erase(peer)
		return {"lock_outcome":"cancel","text":"Вы отошли от замка."}
	var now:=roundi(lock_clock*1000)
	var outcome:="failed"
	if cmd=="key":
		if item_count("SKELETON KEY")<=0:return {}
		if now<int(a.deadline):
			_give("SKELETON KEY",-1)
			outcome="opened"
	elif cmd=="press":
		outcome=LockPins.press(a,now,age)
	else:return {}
	if outcome=="ignore":return {}
	if outcome in ["next","miss"]:return {"lock_outcome":outcome}
	_locks.erase(peer)
	if outcome=="failed":return {"lock_outcome":"failed","text":"Ловушка сработала. Сундук остался закрыт."}
	var t: Dictionary = _by_id[a.id]
	_taken[t.id] = true
	_flags["chest_" + str(t.item)] = true
	_give(t.item,1)
	var result:={"ok":true,"lock_outcome":"opened","text":"Замок открыт · %s" % t.label}
	if _flags.has("chest_SUGAR") and _flags.has("chest_SPICE"):
		_finish("CHESTS")
		_award_courage(result,50)
	_provision_observations()
	return result

func _talk(t: Dictionary) -> Dictionary:
	var name := str(t.action)
	if t.has("hide_pos"): return _child(name.trim_prefix("Hobbit_"))
	match name:
		"Hobbit_Sandyman": return _sandyman()
		"Hobbit_Sandymans_Kid":
			if is_completed("HAMMER"): return _cinema("Otho2AfterHam")
			_finish("HAMMER")
			_give("HAMMER",1)
			return _cinema("Otho1Hammer")
		"Hobbit_Gammer":
			if is_completed("NEEDLE_QUEST"): return _cinema("Gammer5AfterNeedle")
			if _inventory.has("SEWING NEEDLE"):
				_give("SEWING NEEDLE",-1)
				_give("QUILT",1)
				_finish("NEEDLE_QUEST")
				return _cinema("Gammer4GetsNeedle")
			if _active.has("NEEDLE_QUEST"): return _cinema("Gammer3NeedNeedle")
			_activate(["NEEDLE_QUEST"])
			return _cinema("Gammer1Greetings*")
		"Hobbit_Hanna":
			if is_completed("BUTTERCHURN"): return _cinema("Hanna4ButterChurn")
			if _flags.has("churn_delivered"):
				_finish("BUTTERCHURN")
				_give("TEA_CAKES",1)
				var result:=_cinema("Hanna3AfterChurn")
				_award_courage(result,25)
				return result
			if _active.has("BUTTERCHURN"): return _cinema("Hanna2NeedChurn")
			_activate(["BUTTERCHURN"])
			return _cinema("Hanna1Greetings")
		"Hobbit_Holbert":
			if is_completed("SCARECROWS"): return _cinema("Holbert4AllDone")
			if _flags.get("crows",0) == 3:
				_finish("SCARECROWS")
				_give("WHEAT_SACK",1)
				return _cinema("Holbert3ScareComplete")
			if _active.has("SCARECROWS"): return _cinema("Holbert2ScareCrow")
			_activate(["SCARECROWS"])
			return _cinema("Holbert1ScareCrow")
		"Hobbit_Lorella":
			if is_completed("CHESTS"): return _cinema("Lorella3Opened")
			if _active.has("CHESTS"): return _cinema("Lorella2NoChest")
			_activate(["CHESTS"])
			return _cinema("Lorella1SugSpice")
		"Dwarf_Bombur": return _bombur()
	return _cinema(t.cinema)

func _child(child: String) -> Dictionary:
	if not _flags.has("seek"):
		if child != "Hamfast": return _message("Хэмфаст хочет с вами поговорить.")
		_flags["seek"] = true
		_activate(["HIDEGOSEEK"])
		for kid in KIDS: _activate(["FIND_"+kid.to_upper()])
		var ret := _speech(["HAMFAST_01_01","BILBO_01_96","HAMFAST_01_02","BILBO_01_08"])
		ret["cinema"]="HideSeek"
		return ret
	var key := "FIND_"+child.to_upper()
	if is_completed(key): return _cinema(child+"AfterFound")
	_finish(key)
	var result:=_cinema(child+"Found")
	_award_courage(result,10)
	var count := int(_flags.get("kids_found",0))+1
	_flags["kids_found"]=count
	if count==KIDS.size():
		_finish("HIDEGOSEEK")
		_award_courage(result,10)
	return result

func _sandyman() -> Dictionary:
	if is_completed("FIX_BRIDGE"):
		if _inventory.has("WHEAT_SACK"):
			_give("WHEAT_SACK",-1)
			_give("FLOUR",1)
			var ret := _cinema("Sandyman4Fixed")
			ret["text"]="Сэндиман смолол зерно. Отнесите муку Бомбуру."
			return ret
		return _cinema("Sandyman4Fixed")
	if _inventory.has("HAMMER") and int(_inventory.get("NAILS",0))>=3:
		var early_tools:=not _active.has("FIX_BRIDGE")
		_give("HAMMER",-1)
		_give("NAILS",-3)
		_finish("FIX_BRIDGE")
		var ret := _cinema("Sandyman_Cine04_Fixing2" if early_tools else "Sandyman3HamNail")
		_award_courage(ret,75)
		ret["cinema_queue"]=["Sandyman3HamNail","SandymanFadeIn"] if early_tools else ["SandymanFadeIn"]
		for film in ret.cinema_queue:
			var after:=_cinema(film)
			ret.lines.append_array(after.lines)
			ret.voices.append_array(after.voices)
		return ret
	if _active.has("FIX_BRIDGE"): return _cinema("Sandyman2StillBroke")
	_activate(["FIX_BRIDGE","HAMMER","NAILS"])
	return _cinema("Sandyman1BrokeBridge")

func _bombur() -> Dictionary:
	if not _flags.has("bombur"):
		_flags["bombur"]=true
		_activate(["PROVISIONS"])
		_activate(CATALOG.data.delivery.keys())
		return _cinema("Bombur1Greetings")
	var awards:={}
	for q in CATALOG.data.delivery:
		if is_completed(q): continue
		var recipe: Dictionary=CATALOG.data.delivery[q]
		if int(_inventory.get(recipe.item,0))<int(recipe.amount):
			continue
		_give(recipe.item,-int(recipe.amount))
		_award_courage(awards,int(recipe.courage))
		_finish(q)
	# PC Link126 observes the nine delivery flags set by this same interaction.
	var fulfilled:bool=is_completed("PROVISIONS") or CATALOG.data.delivery.keys().all(is_completed)
	var result:=_cinema("Bombur3Done" if fulfilled else "Bombur2AfterQuest")
	result.merge(awards)
	return result

func finish_bombur_dialogue() -> bool:
	# Link73 / Trigger72 commits the parent quest only after Bombur3 ends.
	if not _active.has("PROVISIONS") or not CATALOG.data.delivery.keys().all(is_completed):return false
	_finish("PROVISIONS")
	return true
