extends "res://chapter.gd"

const LABELS := preload("res://campaign/labels.json")
var titles:Dictionary=LABELS.data.titles
const SCRIPTS := {"ch00":"res://campaign/ch00_mission.gd", "ch02":"res://campaign/ch02_mission.gd", "ch02a":"res://campaign/ch02a_mission.gd", "ch04":"res://campaign/ch04_mission.gd"}
const OFFSETS := {"ch00":Vector3(3200,0,0), "ch02":Vector3(-3200,0,0), "ch02a":Vector3(0,0,-6400), "ch04":Vector3(0,0,6400)}
const ONWARD := {"ch02":"ch02a","ch02a":"ch04"}
var chapter_id := "ch00"
var mission
var memories := {}
# Finished chapters may be explicitly restarted. Preserve the XP from that run.
var previous_run_courage := 0
var completed := {}
var opening_seen := false
var changing := false
var previous_cinema := false
var prologue_line := ""
var last_replication := 0.0
var last_payload := {}
var joining_snapshot := false
@onready var fitting:=preload("res://campaign/party_fitting.gd").new(self)
var room := preload("res://campaign/expedition_room.gd").new()
var chapter_end := preload("res://campaign/ch01_chapter_end.gd").new()
var continuity := preload("res://campaign/party_continuity.gd").new()
var chapter_connection:=preload("res://campaign/chapter_connection.gd").new()
var party_save_dir := "user://expeditions"
var party_slot := ""
var _day_sun: DirectionalLight3D
var _day_color := Color.WHITE
var _day_energy := 0.0
var _day_ambient := Color.WHITE
var _day_fog := {}

func _ready() -> void:
	await super()
	var mounting:=get_tree().root.has_meta("campaign_entry")
	if mounting:await get_tree().process_frame
	shire_lighting.leave()
	for child in get_children():
		if child is DirectionalLight3D:
			_day_sun = child
			_day_color = _day_sun.light_color
			_day_energy = _day_sun.light_energy
			break
	var initial_env := get_world_3d().environment
	_day_ambient = initial_env.ambient_light_color
	for property in ["fog_enabled", "fog_mode", "fog_light_color", "fog_depth_begin", "fog_depth_end", "fog_depth_curve", "fog_density"]:
		_day_fog[property] = initial_env.get(property)
	hud.setup_campaign()
	continuity.setup(self)
	chapter_connection.name="ChapterConnection"
	add_child(chapter_connection)
	room.setup(self)
	chapter_end.setup(self)
	hud.chapter_selected.connect(_choose_chapter)
	var entry:String=get_tree().root.get_meta("campaign_entry","")
	var starting_save:Dictionary={}
	if get_tree().root.has_meta("campaign_slot_path"):
		save_path=str(get_tree().root.get_meta("campaign_slot_path"))
		get_tree().root.remove_meta("campaign_slot_path")
	if entry=="resume":
		var file:=FileAccess.open(save_path,FileAccess.READ)
		if file:
			var data=file.get_var(false)
			if valid_chapter_save(data):starting_save=data
	if entry == "network":
		world.set_world_active(false)
		ambience.suspend()
		room.open()
	elif starting_save.is_empty():
		_activate("ch00")
		_move_party("ch00",false)
	hud.save_requested.connect(_save_game)
	hud.load_requested.connect(_load_game)
	hud.return_to_title.connect(_return_to_title)
	for window in [hud.pause_menu,hud.lobby,hud.journal,hud.chapter_menu]:
		window.visibility_changed.connect(_sync_pause)
	var root := get_tree().root
	if root.has_meta("campaign_entry"):
		root.remove_meta("campaign_entry")
		if not starting_save.is_empty():_apply_chapter_save(starting_save)
		elif entry == "network": room.refresh()
	if mounting:
		process_mode=Node.PROCESS_MODE_INHERIT
		var loader=get_tree().root.get_node_or_null("ExpeditionTravel")
		if loader:loader.settled()

func _sync_pause() -> void:
	if not is_inside_tree(): return
	get_tree().paused = room.pending or not chapter_end.phase.is_empty() or (not multiplayer.multiplayer_peer is ENetMultiplayerPeer and (satchel.visible or hud.pause_menu.visible or hud.lobby.visible or hud.journal.visible or hud.chapter_menu.visible))

func _launch_expedition(choice:String) -> void:
	if not room.pending or not multiplayer.is_server() or not multiplayer.multiplayer_peer is ENetMultiplayerPeer: return
	var state:Dictionary={}
	if not titles.has(choice):
		state=room.save_data(choice)
		if state.is_empty():
			room.refresh("Сохранение недоступно. Выберите другую главу.")
			return
	room.close()
	_set_party_slot(choice if valid_slot(choice) else continuity.expedition)
	if not state.is_empty(): _apply_chapter_save(state)
	else: _change_chapter(choice)
	_share_story()

func valid_slot(key:String) -> bool:
	return key.length()==32 and key.is_valid_hex_number(false)

func _set_party_slot(key:String) -> void:
	if not valid_slot(key):return
	party_slot=key
	save_path=party_save_dir.path_join(key+".save")

func _write_chapter_save() -> bool:
	if not party_slot.is_empty(): DirAccess.make_dir_recursive_absolute(party_save_dir)
	return super()

@rpc("authority","reliable")
func show_expedition_room(choice:String, caption:String, saved:Dictionary, revision:int) -> void:
	room.open()
	room.mirror(choice,caption,saved)
	room.refresh("Ведущий выбрал: "+caption)
	chapter_connection.loaded(chapter_connection.LOBBY,revision)

func _open_lobby() -> void:
	var p = players.get(multiplayer.get_unique_id())
	if p: p.menu_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.lobby.popup_centered(Vector2i(510,280))

func _return_to_title() -> void:
	continuity.voluntary=true
	await continuity.announce()
	get_tree().paused = false
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().change_scene_to_file("res://campaign/front_end.tscn")

func _begin_intro_sequence() -> void:
	if chapter_id=="ch01" and not opening_seen: super()

func _finish_intro_sequence() -> void:
	opening_seen=true
	super()

func _activate(id: String, resume := true) -> void:
	if hud.journal_lesson.visible:hud.journal_lesson.hide()
	if chapter_end.is_inside_tree() and not chapter_end.phase.is_empty():chapter_end.reset()
	if cinema_party.is_inside_tree():cinema_party.reset()
	if mission:
		memories[chapter_id]=mission.snapshot().duplicate(true)
		remove_child(mission)
		mission.queue_free()
		mission=null
	ranged.reset_scene()
	var local_player=players.get(multiplayer.get_unique_id())
	if local_player and local_player._camera: local_player._camera.make_current()
	hud.enemy_vitals.clear()
	chapter_id=id
	feedback_time=0.0
	feedback=""
	nearest=""
	hud.hint.text=""
	previous_cinema=false
	last_payload={}
	world.set_world_active(id=="ch01")
	if id=="ch01":
		ambience.set_process(true)
	else:
		ambience.suspend()
		mission=load(SCRIPTS[id]).new()
		mission.name="ActiveMission"
		mission.position=OFFSETS[id]
		add_child(mission)
		if resume and memories.has(id): mission.restore(memories[id])
		if mission.has_method("light_saved_pedestal"): mission.light_saved_pedestal(saved_pedestal)
	_update_location()

func _choose_chapter(id: String) -> void:
	if not multiplayer.is_server():
		_notice("Главу выбирает ведущий")
		return
	if not titles.has(id) or id==chapter_id: return
	if id!="ch01" and completed.get(id,false):
		previous_run_courage += int(memories.get(id, {}).get("loot", {}).get("courage", 0))
		memories.erase(id)
		completed.erase(id)
	_change_chapter(id)

func _change_chapter(id: String) -> void:
	if changing or not multiplayer.is_server(): return
	chapter_connection.announce(id,_connected_guests())
	var travel=get_tree().root.get_node_or_null("ExpeditionTravel")
	if travel and not travel.active:
		for peer in _connected_guests():show_party_travel.rpc_id(peer,id)
		changing=true
		travel.request(id,false,func():
			_enter_chapter(id)
			travel.settled())
		return
	_enter_chapter(id)

@rpc("authority","reliable")
func show_party_travel(id:String)->void:
	if not titles.has(id):return
	var loader=get_tree().root.get_node_or_null("ExpeditionTravel")
	if loader:loader.follow_party(id)

func _enter_chapter(id:String)->void:
	chapter_connection.entering(id,_connected_guests())
	if mission and mission.has_method("pack_supplies"):
		mission.pack_supplies(quests)
	stealth_recovery.clear()
	holman_activity.clear()
	changing=true
	if side_cinema.is_playing(): side_cinema.stop()
	if _intro_active: _finish_intro_sequence()
	if _conversation_active: _finish_conversation()
	if finale: super._end_finale()
	voice.stop()
	dialogue_lines.clear()
	_hide_dialogue()
	hud.set_cinematic(false)
	_activate(id)
	_move_party(id,true)
	changing=false
	_share_story()

func _move_party(id: String, allow_intro: bool) -> void:
	if id=="ch04" and multiplayer.is_server(): ranged.grant_sting()
	var index:=0
	for peer in players:
		if id == "ch01":
			super._travel(peer,INDOORS)
			if not opening_seen: players[peer].global_position=_bag_end_spawn + Vector3.RIGHT*index*0.85
		else:
			_travel(peer,id)
			players[peer].global_position+=Vector3.RIGHT*index*0.85
		var p=players[peer]
		action_until.erase(peer)
		p.snapshot_position=p.global_position
		p.velocity=Vector3.ZERO
		p.get_node("BilboOriginalMesh").show()
		if peer==multiplayer.get_unique_id() and p._camera and not _mission_cinema(): p._camera.make_current()
		_equip_for_chapter(peer)
		index+=1
	if id=="ch01" and allow_intro and not opening_seen: _begin_intro_sequence()
	if players.has(multiplayer.get_unique_id()): _set_zone(zones[multiplayer.get_unique_id()])

func _travel(peer: int, zone: String) -> void:
	if not SCRIPTS.has(zone):
		super(peer,zone)
		return
	if not mission or zone!=chapter_id: return
	var p=players[peer]
	zones[peer]=zone
	ropes.release(peer)
	climbing.release(peer)
	checkpoints.erase(peer)
	p.traversal.reset()
	p.position=mission.spawn_point()
	p.snapshot_position=p.position
	p.velocity=Vector3.ZERO
	p.set_controls_enabled(true)
	if peer==multiplayer.get_unique_id(): _set_zone(zone)

func _set_zone(zone: String) -> void:
	if hud: ranged.refresh_hud()
	if not SCRIPTS.has(zone):
		super(zone)
		return
	shire_lighting.leave()
	if _day_sun:
		var night := zone == "ch00"
		_day_sun.light_color = Color8(170,186,214) if night else _day_color
		_day_sun.light_energy = 0.19 if night else _day_energy
		var environment := get_world_3d().environment
		environment.ambient_light_color = Color8(153,165,200) if night else _day_ambient
		if night and mission:
			var settings: Dictionary = mission.DATA.data.globals
			var color: Array = settings["FogColor:dddd"]
			environment.fog_enabled = bool(settings["FogEnabled:d"])
			environment.fog_mode = Environment.FOG_MODE_DEPTH
			environment.fog_light_color = Color8(color[0],color[1],color[2])
			environment.fog_depth_begin = float(settings["FogStart:f"])*0.017
			environment.fog_depth_end = float(settings["FogEnd:f"])*0.017
			environment.fog_depth_curve = 1.0
			environment.fog_density = 1.0
		else:
			for property in _day_fog: environment.set(property, _day_fog[property])
	_in_bag_end=false
	var p=players.get(multiplayer.get_unique_id())
	if p:
		p.set_indoor_camera(false,zone=="ch00")
		if mission and mission.has_method("set_local_player"): mission.set_local_player(p)
	var env:=get_world_3d().environment
	if env:
		env.background_color=Color("#556175") if zone=="ch00" else Color("#687f90")
		env.ambient_light_energy=0.58 if zone=="ch00" else 0.76
		env.tonemap_exposure=0.96
	_update_location()
	_update_zone_objective()

func _set_saved_pedestal(guid: String) -> void:
	super(guid)
	if mission and mission.has_method("light_saved_pedestal"):
		mission.light_saved_pedestal(guid)

func _update_location() -> void:
	super()
	if chapter_id!="ch01":
		var suffix:=location_text.find("   ·   ")
		location_text=titles[chapter_id]+(location_text.substr(suffix) if suffix>=0 else "")
		_mode_label.text=location_text

func courage_total() -> int:
	return super() + _journey_loot("courage","courage_points") + previous_run_courage

func _journey_loot(key:String,accessor:String) -> int:
	var total:=0
	for id in ["ch02","ch02a","ch04"]:
		if id==chapter_id and mission and mission.has_method(accessor):
			total+=int(mission.call(accessor))
		else:
			total+=int(memories.get(id,{}).get("loot",{}).get(key,0))
	return total

func silver_wallet() -> int:
	var later:=_journey_loot("silver","silver_pennies")
	return maxi(0,quests.item_count("SILVER")+later-quests.item_count("SPENT PENNIES"))

func _update_zone_objective() -> void:
	if chapter_id=="ch01":
		super()
	elif mission:
		_objective.text=mission.objective_text()
		if mission.has_method("health_for") and mission.get("combat")!=null:
			var points := courage_total()
			var rank := health_capacity()
			mission.combat.set_capacity(rank, rank > mission.combat.capacity)
			var potions:int=mission.supply_count("Health Potion") if mission.has_method("supply_count") else quests.item_count("HEALTH POTION")
			var bonus:=int(mission.combat.vigorous.get(multiplayer.get_unique_id(),0)) if mission.has_method("drink_supply") else 0
			hud.set_vitals(mission.health_for(multiplayer.get_unique_id()),mission.combat.capacity,points,silver_wallet(),potions,bonus)
		else:
			var health:=health_capacity()
			var current:int=mission.health_for(multiplayer.get_unique_id()) if mission.has_method("health_for") else health
			hud.set_vitals(current,health,courage_total(),silver_wallet(),quests.item_count("HEALTH POTION"),0)

func advance_climb(id:int, player:CharacterBody3D, delta:float) -> bool:
	if mission: return mission.advance_member(id,player,delta) if mission.has_method("advance_member") else false
	return super(id,player,delta)

func _mission_climbs():
	if not mission:return null
	var climbs=mission.get("ladders")
	return climbs if climbs else mission.get("cliffs")

func on_native_ladder(id:int) -> bool:
	if mission and mission.has_method("on_ladder"):return mission.on_ladder(id)
	var climbs=_mission_climbs()
	if climbs and climbs.riders.has(id):
		var rider:Dictionary=climbs.riders[id]
		return climbs.faces[rider.id].get("ladder",false)
	return false

func is_on_cliff(id:int) -> bool:
	var climbs=_mission_climbs()
	return climbs.riders.has(id) if climbs else super(id)

func is_on_rope(id:int) -> bool:
	if mission and mission.get("vines"): return mission.vines.riders.has(id)
	return super(id)

func has_walking_stick(id: int) -> bool:
	return SCRIPTS.has(chapter_id) or (chapter_id=="ch01" and super(id))

func staff_is_selected(id: int) -> bool:
	return has_walking_stick(id) and ranged.selected(id)=="staff"

func has_equipped_weapon(id: int) -> bool:
	return ranged.selected(id)=="sting" or staff_is_selected(id)

func _equip_for_chapter(id: int) -> void:
	if not actor_motion.has(id): return
	_equip_member(id)

func _zone_start(zone:String) -> Vector3:
	return mission.spawn_point() if mission and zone==chapter_id else super(zone)

func _spawn_member(id: int, at: Vector3, zone: String, appearance := "") -> void:
	super(id,at,zone,appearance)
	_equip_for_chapter(id)

func _free_member(id:int) -> void:
	if mission and mission.has_method("release_member"): mission.release_member(id)
	super(id)

func _respawn_at(id:int,at:Vector3) -> void:
	if mission and mission.has_method("release_member"): mission.release_member(id)
	super(id,at)

func water_for(id: int, at: Vector3) -> Dictionary:
	if mission:
		return mission.water_at(at) if mission.has_method("water_at") else {}
	return super(id,at)

func recover_from_water(id: int) -> void:
	if mission:
		var safe:Vector3=mission.checkpoint() if mission.has_method("checkpoint") else mission.spawn_point()
		_respawn_at(id,checkpoints.get(id,safe))
	else: super(id)

func _nearest_action(id: int) -> String:
	if not mission: return super(id)
	if not players.has(id) or _mission_cinema(): return ""
	var action:String=mission.nearest_action(players[id])
	if action.is_empty() and completed.get(chapter_id,false) and ONWARD.has(chapter_id):return "continue_journey"
	return action

func _action_hint(action: String) -> String:
	if not mission: return super(action)
	if action.is_empty(): return ""
	if action=="continue_journey":return "E — Продолжить путь · "+str(titles[ONWARD[chapter_id]])
	var key: String={"swing":"ЛКМ","skip":"Enter"}.get(action,"E")
	return key+" — "+mission.hint(action)

func _mission_cinema() -> bool:
	return mission and mission.has_method("cinematic_active") and mission.cinematic_active()

func _unhandled_input(event: InputEvent) -> void:
	if not hud or connecting or room.pending or not chapter_end.phase.is_empty(): return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F10 and not (satchel.visible or hud.lobby.visible or hud.journal.visible or hud.chapter_menu.visible or hud.pause_menu.visible):
			var local_player = players.get(multiplayer.get_unique_id())
			if local_player:
				local_player.menu_open = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			hud.open_languages(true)
			get_viewport().set_input_as_handled()
			return
		if cinema_party.handle_key(event.keycode):return
		var p=players.get(multiplayer.get_unique_id())
		if event.keycode==KEY_F3:
			if p: p.menu_open=true
			Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			hud.chapter_menu.popup_centered(Vector2i(430,280))
			return
		if mission:
			if event.keycode in [KEY_4,KEY_5] and mission.has_method("drink_supply") and p and not p.menu_open and not _mission_cinema():
				_ask_action("drink_health" if event.keycode==KEY_4 else "drink_vigour")
				get_viewport().set_input_as_handled()
				return
			if _mission_cinema() and event.keycode in [KEY_ESCAPE,KEY_ENTER,KEY_SPACE]:
				_ask_action("skip")
				return
			if p and event.keycode in [KEY_K,KEY_ESCAPE] and mission.has_method("valid_lock_action"):
				var lock_action:="lock_key" if event.keycode==KEY_K else "lock_cancel"
				if mission.valid_lock_action(multiplayer.get_unique_id(),p,lock_action):
					_ask_action(lock_action)
					get_viewport().set_input_as_handled()
					return
			if event.keycode in [KEY_TAB,KEY_Q]:
				if p: p.menu_open=true
				Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
				var inventory:String=mission.inventory_summary() if mission.has_method("inventory_summary") else ""
				hud.open_mission_journal(titles[chapter_id],mission.journal(),mission.objective_text(),inventory)
				return
		if event.keycode == KEY_ESCAPE and not (_mission_cinema() or _intro_active or _conversation_active or side_cinema.is_playing() or finale_started >= 0 or not dialogue_lines.is_empty()):
			if p: p.menu_open = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			hud.pause_menu.popup_centered(Vector2i(550,325))
			get_viewport().set_input_as_handled()
			return
	super(event)

func _act(peer: int, action: String) -> void:
	if not chapter_end.phase.is_empty(): return
	if not mission:
		super(peer,action)
		return
	if not multiplayer.is_server() or not players.has(peer) or zones.get(peer)!=chapter_id: return
	var p=players[peer]
	if action=="select_staff":
		_select_staff(peer)
		return
	if cinema_party.route(action,peer):return
	if not p.controls_enabled: return
	if action=="continue_journey":
		if ONWARD.has(chapter_id) and completed.get(chapter_id,false) and not _mission_cinema():_change_chapter(ONWARD[chapter_id])
		return
	if action in ["drink_health","drink_vigour"] and mission.has_method("drink_supply"):
		if _mission_cinema() or (mission.has_method("_owned_chest") and mission._owned_chest(peer)!=""):return
		var drink:Dictionary=mission.drink_supply(peer,action)
		_handle_result(drink,peer)
		if drink.get("used",false):_share_story()
		return
	elif action=="swing":
		if not has_equipped_weapon(peer): return
		if action_until.get(peer,0.0)<=level_time:_start_melee(peer)
		return
	elif action in ["lock_key","lock_cancel"]:
		if not mission.has_method("valid_lock_action") or not mission.valid_lock_action(peer,p,action): return
	elif action=="" or mission.nearest_action(p)!=action: return
	if action.begins_with("save_"):
		_use_pedestal(peer,action.trim_prefix("save_"))
		return
	var result: Dictionary=mission.interact(peer,p,action)
	_handle_result(result,peer)
	if mission: _publish_mission(true)

func mission_handles_melee() -> bool:
	return is_instance_valid(mission) and mission.has_method("ground_melee_hit")

func ground_swing_sound(peer:int) -> void:
	if mission and mission.has_method("swing_sound"):mission.swing_sound(players[peer])

func ground_melee_contact(peer:int,target:String) -> void:
	if not mission_handles_melee():
		super(peer,target)
		return
	if _mission_cinema():return
	var result:Dictionary=mission.ground_melee_hit(peer,players[peer],target)
	if not result.is_empty():
		_handle_result(result,peer)
		if mission:_publish_mission(true)

func commit_cinema_skip(action:String) -> void:
	if action!="skip" or not mission:
		super(action)
		return
	if _mission_cinema() and players.has(1):
		var result:Dictionary=mission.interact(1,players[1],"skip")
		_handle_result(result,1)
		if mission:_publish_mission(true)

func dream_reaction(peer:int,back:bool,age:float) -> void:
	if age>=.2 or chapter_id!="ch00" or not actor_motion.has(peer):return
	var family:="staff" if ranged.selected(peer)=="staff" else "sting"
	var clip:=family+("_knock_back" if back else "_knock_forward")
	var motion=actor_motion[peer]
	if not motion.play_clip(clip,false,.125):return
	if age>0:motion.animation_player.seek(age,true)
	action_until[peer]=level_time+.2-age
	var traversal=players[peer].traversal
	if traversal.is_striking():
		traversal.mode=""
		traversal.elapsed=0.0

func air_strike_impact(peer:int) -> void:
	if not mission:
		super(peer)
		return
	if not _mission_cinema():
		var result:Dictionary=mission.interact(peer,players[peer],"swing")
		_handle_result(result,peer)
		if mission:_publish_mission(true)

@rpc("authority","reliable")
func show_enemy_hit(chapter:String, guid:String, before:int, after:int, maximum:int) -> void:
	if chapter_id==chapter and mission and not _mission_cinema():
		hud.enemy_vitals.struck(guid,before,after,maximum)

func _handle_result(result: Dictionary, peer: int) -> void:
	if result.is_empty(): return
	if result.get("party_notice",false):peer=0
	if result.has("hit_id") and mission and players.has(peer) and not _mission_cinema():
		var enemy:Dictionary=mission.enemy_status(str(result.hit_id))
		if not enemy.is_empty():
			var before:int=result.get("previous_hp",enemy.hp)
			if peer==multiplayer.get_unique_id():show_enemy_hit(chapter_id,result.hit_id,before,enemy.hp,enemy.maximum)
			else:show_enemy_hit.rpc_id(peer,chapter_id,result.hit_id,before,enemy.hp,enemy.maximum)
	if result.get("grant_sting",false):
		ranged.grant_sting()
		_share_story()
	if result.get("shared_supply",false):_share_story()
	if result.has("lock_explosion"):
		lockpick.trap_for_party(result.lock_explosion,peer)
	for opener in result.get("chest_results",{}):
		_handle_result(result.chest_results[opener],int(opener))
	for id in result.get("respawn",{}):
		if players.has(id): _respawn_at(id,result.respawn[id])
	if result.get("finished",false) and not completed.get(chapter_id,false):
		completed[chapter_id]=true
		if chapter_id=="ch00":
			_change_chapter("ch01")
			return
		_share_story()
	if mission and not result.has("lines") and result.get("text","")==mission.objective_text(): return
	if result.has("text") or result.has("lines") or result.has("lock_outcome"):
		if peer!=0: _deliver(peer,result)
		else:
			for id in players: _deliver(id,result)

func _end_finale() -> void:
	if changing or not multiplayer.is_server() or chapter_id!="ch01" or not finale:
		super()
		return
	changing=true
	super()
	changing=false
	completed.ch01=true
	chapter_end.begin()
	_share_story()

func _process(delta: float) -> void:
	var actor_id := multiplayer.get_unique_id()
	var player=players.get(actor_id)
	if player:hud.meters.recovery(player.traversal.charge_fraction())
	if not mission:
		super(delta)
		return
	level_time+=delta
	if connecting or not players.has(multiplayer.get_unique_id()): return
	var cinematic:=_mission_cinema()
	if cinematic or player.menu_open or connecting:
		hud.enemy_vitals.clear()
	else:
		hud.enemy_vitals.follow(delta,mission,ranged.locked,player,get_viewport().get_camera_3d())
	if chapter_id == "ch00":
		var id: String = mission.film.speech.sample
		var line: String = mission.film.speech.caption if cinematic else ""
		if cinematic and mission.phase=="battle_intro" and mission._voice.playing:
			id="GOBLIN_08_05"
			line=mission.film.speech.CAPTIONS.data[id]
		if line != prologue_line:
			prologue_line = line
			if line.is_empty(): hud.clear_line()
			else: hud.show_line(line,id)
	if cinematic!=previous_cinema:
		previous_cinema=cinematic
		hud.set_cinematic(cinematic)
		if not cinematic:
			var p=players[multiplayer.get_unique_id()]
			if p._camera: p._camera.make_current()
	for p in players.values():
		p.set_controls_enabled(not cinematic)
		p.get_node("BilboOriginalMesh").visible=not cinematic
	if not dialogue_lines.is_empty():
		dialogue_time-=delta
		if dialogue_time<=0: _next_line()
	feedback_time-=delta
	hint_clock+=delta
	if hint_clock>=0.12:
		hint_clock=0
		nearest=_nearest_action(multiplayer.get_unique_id())
		if feedback_time<=0: hud.hint.text=_action_hint(nearest)
		_update_zone_objective()
	_update_motion()

func _physics_process(delta: float) -> void:
	super(delta)
	if not mission or connecting or not multiplayer.is_server(): return
	var result: Dictionary=mission.tick_party(delta,players)
	if mission.has_method("take_combat_update"):
		var update:Dictionary=mission.take_combat_update()
		if not update.is_empty():
			for guest in _connected_guests():combat_update.rpc_id(guest,chapter_id,update)
	_handle_result(result,0)
	if not mission: return
	for id in players:
		var p=players[id]
		if p.global_position.y<mission.global_position.y-320:
			recover_from_water(id)
		elif chapter_id in ["ch02","ch02a","ch04"] and p.grounded and not p.traversal.wet and not _mission_cinema():
			var previous:Vector3=checkpoints.get(id,mission.spawn_point())
			if p.global_position.distance_to(previous)>3.5 and water_for(id,p.global_position-Vector3.UP*0.3).is_empty():
				checkpoints[id]=p.global_position+Vector3.UP*0.15
	last_replication+=delta
	if last_replication>=0.15:
		last_replication=0
		_publish_mission(false)

func _publish_mission(force: bool) -> void:
	var guests:=_connected_guests()
	if guests.is_empty(): return
	var data: Dictionary=mission.snapshot()
	if not force and data==last_payload: return
	last_payload=data.duplicate(true)
	for id in guests: mission_state.rpc_id(id,chapter_id,data)

@rpc("authority","reliable")
func combat_update(id:String,data:Dictionary) -> void:
	if id==chapter_id and mission and mission.has_method("receive_combat_update"):mission.receive_combat_update(data)

@rpc("authority","reliable")
func mission_state(id: String,data: Dictionary) -> void:
	if id==chapter_id and mission: mission.restore(data)

func _share_story() -> void:
	if changing: return
	continuity.share()
	if room.pending:
		if multiplayer.is_server():
			for id in _connected_guests():
				show_expedition_room.rpc_id(id,room.selection(),room.choice.get_item_text(room.choice.selected),room.save_data(room.selection()),chapter_connection.revision)
			room.refresh()
		return
	super()

func _host_game() -> void:
	super()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.is_server(): continuity.hosting()
	if room.pending: room.refresh(feedback)

func _connected() -> void:
	chapter_connection.connected_to_host()
	join_chapter.rpc_id(1,continuity.ticket,continuity.expedition if continuity.migrating else "")

func _admit_member(id:int, ticket:String, expedition:String) -> Dictionary:
	var seat:=continuity.admit(id,ticket,expedition)
	if not seat.get("denied",false):chapter_connection.admit(id,chapter_connection.LOBBY if room.pending else chapter_id)
	return seat

func _restore_returning_member(id:int, data:Dictionary) -> void:
	continuity.restore_member(id,data)
	if not chapter_end.phase.is_empty() and multiplayer.is_server():chapter_end.apply()

func _peer_left(id:int) -> void:
	chapter_connection.waiting.erase(id)
	if multiplayer.is_server():
		continuity.departed(id)
	super(id)
	if not chapter_end.phase.is_empty():chapter_end.members_changed.call_deferred()
	if room.pending: room.refresh.call_deferred()

func _notify_departure(id:int) -> void:
	if not room.pending:
		super(id)
		return
	for peer in _connected_guests(): remove_member.rpc_id(peer,id)
	_share_story()

func _lost_connection() -> void:
	if not is_inside_tree() or closing or continuity.voluntary or not multiplayer.multiplayer_peer is ENetMultiplayerPeer:return
	var travel=get_tree().root.get_node_or_null("ExpeditionTravel")
	if travel:travel.stop_following()
	continuity.recover()

func _leave_session() -> void:
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:return
	if multiplayer.is_server():
		await continuity.announce()
		super()
		continuity.roster.clear()
		continuity.reservations.clear()
		continuity.expedition=""
	else:
		continuity.voluntary=true
		if continuity.local_id>1: continuity.recover()
		else: _return_to_title()

func _close_chapter() -> void:
	if closing:return
	closing=true
	if continuity.is_inside_tree():await continuity.announce()
	super()

func _join_game(address:String) -> void:
	if continuity.migrating and not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		continuity.reconnecting=true
		for id in players.keys(): _free_member(id)
	joining_snapshot=true
	super(address)

func _prepare_loaded_chapter(state:Dictionary) -> void:
	var target:String=state.get("campaign",{}).get("chapter","ch01")
	if not titles.has(target): return
	if multiplayer.is_server():chapter_connection.entering(target,_connected_guests())
	var end_state:Dictionary=state.get("campaign",{}).get("chapter_end",{})
	end_state.erase("ready")
	fitting.restore_save(state)
	_remap_saved_party(state)
	changing=true
	if finale: super._end_finale()
	if _intro_active: super._finish_intro_sequence()
	if _conversation_active: super._finish_conversation()
	if target!=chapter_id or mission or SCRIPTS.has(target): _activate(target,false)
	changing=false

func _remap_saved_party(state:Dictionary) -> void:
	var roles:Dictionary=state.get("party_roles",{})
	if roles.is_empty():return
	var seats:Dictionary={}
	for id in players:
		var old_id=roles.find_key(players[id].companion)
		if old_id!=null: seats[old_id]=id
	for key in ["positions","zones","staff_selection"]:
		var original:Dictionary=state.get(key,{})
		state[key]={}
		for old_id in seats:
			if original.has(old_id):state[key][seats[old_id]]=original[old_id]
	var previous:Dictionary=state.get("weapons",{})
	state.weapons={}
	for key:String in previous:
		if not key.contains("/"):
			state.weapons[key]=previous[key]
			continue
		var old_id:=int(key.get_slice("/",0))
		if seats.has(old_id):state.weapons["%d/%s" % [seats[old_id],key.get_slice("/",1)]]=previous[key]
	var flags:Dictionary=state.quests.flags
	var left_home:Dictionary={}
	for old_id in roles:
		if flags.erase("left_bag_end_%s" % old_id) and seats.has(old_id):
			left_home["left_bag_end_%s" % seats[old_id]]=true
	flags.merge(left_home)
	if flags.has("carrier"):
		if seats.has(flags.carrier): flags.carrier = seats[flags.carrier]
		else: flags.erase("carrier")
	state.listener=seats.get(state.get("listener",1),1)
	if state.has("campaign"):
		state.campaign.at=state.positions.duplicate()
		for data:Dictionary in state.campaign.get("missions",{}).values():
			var record:Dictionary=data.get("combat",data)
			for field in ["health","vigour"]:
				if not record.get(field) is Dictionary:continue
				var values:Dictionary=record[field]
				var remapped:Dictionary={}
				for old_id in seats:
					if values.has(old_id):remapped[seats[old_id]]=values[old_id]
				record[field]=remapped

func _state() -> Dictionary:
	var state:=super()
	state.role_picker_enabled=OS.has_feature(fitting.FEATURE)
	if fitting.customized:state.selected_party_roles=fitting.roles()
	var chapters:=memories.duplicate(true)
	if mission: chapters[chapter_id]=mission.snapshot()
	var at:Dictionary={}
	for peer in players: at[peer]=players[peer].global_position
	state["campaign"]={"previous_run_courage":previous_run_courage,"at":at,"chapter":chapter_id,"missions":chapters,"completed":completed.duplicate(),"opening_seen":opening_seen}
	state.campaign["party_slot"]=party_slot
	state.campaign["scene_revision"]=chapter_connection.revision
	state.campaign["chapter_end"]=chapter_end.snapshot()
	return state

@rpc("authority","reliable")
func story(state: Dictionary) -> void:
	if not players.has(multiplayer.get_unique_id()): return
	fitting.receive(state)
	room.close()
	var saved: Dictionary=state.get("campaign",{"chapter":"ch01","opening_seen":not state.get("intro",false)})
	if not multiplayer.is_server(): _set_party_slot(str(saved.get("party_slot","")))
	var id:=str(saved.get("chapter","ch01"))
	if not titles.has(id): return
	var switched:bool=id!=chapter_id or (SCRIPTS.has(id) and not mission)
	if switched:
		if side_cinema.is_playing(): side_cinema.stop()
		if finale: super._end_finale()
		if _intro_active: super._finish_intro_sequence()
		_activate(id,false)
		if id=="ch01":
			# A roster can arrive while the outgoing mission still owns the
			# bodies. The incoming snapshot stages its actual films below.
			for peer in players:_stage_bag_actor(players[peer],peer,0)
			_hide_dialogue()
			hud.set_cinematic(false)
	previous_run_courage = maxi(0, int(saved.get("previous_run_courage", 0)))
	memories=saved.get("missions",{}).duplicate(true)
	completed=saved.get("completed",{}).duplicate()
	opening_seen=saved.get("opening_seen",false)
	if mission and memories.has(id): mission.restore(memories[id])
	if switched or joining_snapshot:
		for peer in saved.get("at",{}):
			if players.has(peer):
				var player=players[peer]
				player.traversal.reset()
				player.global_position=saved.at[peer]
				player.snapshot_position=player.global_position
				player.velocity=Vector3.ZERO
		joining_snapshot=false
	super(state)
	if switched or mission: _set_zone(zones.get(multiplayer.get_unique_id(),id))
	chapter_end.restore(saved.get("chapter_end",{}))
	var loader=get_tree().root.get_node_or_null("ExpeditionTravel")
	if loader and loader.party_destination==id:loader.settled()
	chapter_connection.loaded(id,int(saved.get("scene_revision",0)))

