extends "res://campaign/ch02_mission.gd"
## The mountain pass shares campaign supplies, lock mechanisms, traversal and camera voting.
const CHAPTER := preload("res://campaign/ch04_data/story.json")
const TERRAIN := preload("res://campaign/ch04_data/world.json")
const MOVIES := preload("res://campaign/ch04_data/cinemas.json")
const SUBS := preload("res://campaign/ch04_data/subtitles.json")
const GROUPS := {"gold":"CDEFGH","copper":"IJKLMN","metallic":"OPQRST"}
const REPAIR := {"gold":"Area06 Gold PuzzSolve","copper":"Area07 TechPuzzle 001","metallic":"Area07 TechPuzzle 002"}
const TOUCH_FILMS := {"wood_slide":"Cine Wood","wolf":"Area04 Wolf Cine 001","interlude":"Cine02_FIrstInterlude","second_interlude":"Cine03 Second Interlude","lightning":"Light003Cin","gold_show":"Area06 Gold Puzzle Cin","copper_show":"Area07 Copper Puzzle Cine","troll_begin":"Cine05 Troll Intro","gandalf_bridge":"Cine10 Bilbo Finds Gandalf 002","gandalf_fight":"Cine11 Gandalf and Bilbo Reunited","gandalf_seals":"Cine12 Gandalf Seals the Goblin Gate","exit":"Cine13_IntotheCave"}
const ACTOR_CONVERSATIONS := {"Dwarf, Bombur 001":"Area01 Bombur-Bilbo Conv 001","Dwarf, Oin 001":"Area01 Oin-Bilbo Conv 001","Dwarf, Thorin 001":"Thorin Hello","Dwarf, Gloin 001":"Gloin Hello"}
var _actor_dialogue := {}
var _base_doors := {}
var _motions := {}
var _bridge_frame := {}
var _speaker_peer := 1
var _passage := ""
var _peers_now := {}
var _interest := {}
var _cell_loot := {}
var encounters := preload("res://campaign/ch04_encounters.gd").new()

func _ready() -> void:
	manifest=TERRAIN.data
	_sky_center=Vector3.ZERO
	_sky_offset=Vector3.ZERO
	_motions=CHAPTER.data.doors.duplicate()
	for guid in CHAPTER.data.prop_motion:
		var entry:Dictionary=CHAPTER.data.prop_motion[guid].duplicate()
		entry.id=guid
		_motions[guid]=entry
	var moving_guids:={}
	for entry in _motions.values():moving_guids[entry.id]=true
	for placement in manifest.objects:
		var row:Dictionary=placement
		if moving_guids.has(row.guid):
			row=row.duplicate()
			row.motion="scripted"
		_add_object(row)
	for row in manifest.walls: _add_barrier(row)
	if _skybox:_skybox.scale=Vector3.ONE*30.
	for label in _motions:
		var door:=get_object(_motions[label].id)
		if door: _base_doors[label]=door.transform
	cast=preload("res://campaign/ch04_cast.gd").new()
	vines=preload("res://campaign/ch04_ropes.gd").new()
	ladders=preload("res://campaign/ch04_climbing.gd").new()
	director=preload("res://campaign/ch04_cinema.gd").new()
	for child in [cast,vines,ladders,director,voice]:add_child(child)
	director.camera.far=2400.
	director.hold_final_frame=true
	director.cue.connect(_cue)
	director.resume_cue.connect(_cue)
	director.finished.connect(_clear_voice)
	var overlay:=CanvasLayer.new()
	overlay.layer=12
	add_child(overlay)
	speaker_name=preload("res://campaign/interface/folio.gd").speaker_label(overlay)
	overlay.add_child(subtitle)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle.offset_top=-85
	subtitle.offset_bottom=-20
	subtitle.offset_left=50
	subtitle.offset_right=-50
	subtitle.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_override("font",preload("res://campaign/interface/hobbit.fnt"))
	subtitle.add_theme_constant_override("outline_size",5)
	subtitle.visible=bool(preload("res://campaign/interface/folio.gd").preferences().get_value("display","subtitles",true))
	speaker_name.visible=subtitle.visible
	_climate.background_mode=Environment.BG_COLOR
	_climate.background_color=Color("171925")
	_climate.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_climate.ambient_light_color=Color("b6bfd4")
	_climate.ambient_light_energy=.95
	_climate.fog_enabled=true
	_climate.fog_light_color=Color("464652")
	_climate.fog_density=.010
	director.camera.environment=_climate
	_index_actions()
	combat.world=self
	combat.cast=cast
	encounters.setup(self,cast)
	sound=preload("res://campaign/ch04_sound.gd").new()
	add_child(sound)
	add_child(preload("res://campaign/ch04_weather.gd").new())
	_world_state()

func _index_actions() -> void:
	for key in CHAPTER.data.markers:
		if key=="troll" or key=="troll_key_drop" or str(key).begins_with("pillar"):continue
		_tracked[key]=CHAPTER.data.markers[key]
	for id in CHAPTER.data.portals:_tracked[id]=CHAPTER.data.zones[id]
	for id in CHAPTER.data.switches:
		if not CHAPTER.data.switches[id].rock:_tracked[id]=CHAPTER.data.switches[id]
	for id in cast.records:
		var npc:Dictionary=cast.records[id]
		if ACTOR_CONVERSATIONS.has(npc.name):
			_actor_dialogue[id]=ACTOR_CONVERSATIONS[npc.name]
			_tracked[id]=npc
	for id in CHAPTER.data.chests:
		if not _chest_motion.has(id):continue
		var r:Dictionary=CHAPTER.data.chests[id].duplicate()
		r.merge({"item":"chest","id":id,"damage":int(r.get("damage",0)),"amount":0})
		for item in r.contents:
			if str(item).begins_with("CoinBag"):r.amount+=int(str(item).trim_prefix("CoinBag"))*int(r.contents[item])
		_tracked[id]=r
		_item_nodes[id]=r
	for id in CHAPTER.data.items:
		var row:Dictionary=CHAPTER.data.items[id]
		if not row.shown:continue
		var item:=str(row.type)
		if item.ends_with(" Gear") or item.contains("Piston") or item in ["Wood Quest","Troll Key"]:continue
		var pos:=_v3(row.p)*SOURCE_SCALE
		var cell:=Vector2i(floori(pos.x/8.),floori(pos.z/8.))
		if not _cell_loot.has(cell):_cell_loot[cell]=[]
		_cell_loot[cell].append(id)
		var amount:=int(row.amount)
		if item.begins_with("Courage"):amount=int(item.trim_prefix("Courage"))
		if item.begins_with("CoinBag"):amount=int(item.trim_prefix("CoinBag"))
		_item_nodes[id]={"id":id,"p":row.p,"amount":amount,"item":item}
	for id in CHAPTER.data.zones:
		var z:Dictionary=CHAPTER.data.zones[id]
		if not z.p:continue
		var axes:=Basis.from_euler(_v3(z.r)*PI/180.).scaled_local(_v3(z.half)*SOURCE_SCALE)
		if absf(axes.determinant())>.0000001:_action_zones[id]=Transform3D(axes,_v3(z.p)*SOURCE_SCALE).affine_inverse()

func spawn_point()->Vector3:return source_to_world(_v3(CHAPTER.data.spawn))+Vector3.UP*.05
func marker_point(key:String)->Vector3:
	var row:Dictionary=CHAPTER.data.markers[key]
	return source_to_world(_v3(row.p))

func _point(key:String)->Vector3:
	if key=="key":return marker_point("troll_key_drop")
	if key=="gandalf" and _visit.has("gandalf_seals"):return source_to_world(_v3(CHAPTER.data.zones["0D8AD28C_D87B8801"].p))
	return source_to_world(_v3(_tracked[key].p))

func objective_text()->String:
	if _finished:return "Отряд добрался до укрытия."
	if _visit.has("gandalf_seals"):return "Вернитесь к Гэндальфу у входа в пещеру."
	if _visit.has("gandalf_fight"):return "Защитите Гэндальфа у ворот гоблинов."
	if _visit.has("troll_lock"):return "Найдите Гэндальфа на другой стороне перевала."
	if _visit.has("troll_defeated"):return "Подберите ключ тролля и откройте запертую дверь."
	if _visit.has("troll_begin"):return "Встаньте у треснувшей колонны и уклонитесь от разгона тролля."
	for group in GROUPS:
		var k:String=GROUPS[group][0]
		if _active.has(k):return CHAPTER.data.quests[k].title
	if _active.has("A"):return CHAPTER.data.quests.A.title
	if _active.has("B") and not _visit.has("wood_slide"):return CHAPTER.data.quests.B.title
	return "Следуйте через перевал к гномам."

func journal()->Array:
	var out:=[]
	for key in "ABCDEFGHIJKLMNOPQRST":
		if _done.has(key) or _active.has(key):
			var row:Dictionary=CHAPTER.data.quests[key].duplicate()
			row.status="completed" if _done.has(key) else "active"
			out.append(row)
	return out

func _group(key:String)->String:
	for group in GROUPS:
		if key.begins_with(group):return group
	return ""

func _show_group(group:String)->void:
	for key in GROUPS[group]:_activate(key)

func _available(key:String)->bool:
	if _taken.has(key):return false
	if key=="key":return _visit.has("troll_defeated")
	if key=="troll_lock":return _taken.has("key") and not _visit.has(key)
	if GROUPS.has(key):return not _done.has(GROUPS[key][0])
	if _item_nodes.has(key) and _item_nodes[key].item=="chest":
		var chest:=get_object(key)
		return chest!=null and chest.visible
	if CHAPTER.data.switches.has(key):return CHAPTER.data.switches[key].toggle or not _visit.has(key)
	return true

func nearest_action(p:Node3D)->String:
	if cinematic_active():return "skip"
	if _finished:return ""
	var peer:=int(p.get("peer_id")) if p.get("peer_id")!=null else 1
	if vines.riders.has(peer):return "drop_rope"
	if ladders.riders.has(peer):return "drop_climb"
	var best:=""
	var nearest:=INF
	for id in _tracked:
		if not _available(id):continue
		var d:=p.global_position.distance_to(_point(id))
		var radius:=3.4 if GROUPS.has(id) or id=="troll_lock" else 2.65
		if CHAPTER.data.portals.has(id) and _in_zone(p.global_position,id):d=minf(d,2.6)
		if d<=radius and d<nearest:
			nearest=d
			best=id
	var save:=nearest_pedestal(p.global_position,minf(nearest,2.4))
	if save!="":return "save_"+save
	if best!="":return best
	var rope:String=vines.nearest(p.global_position)
	if rope!="":return "rope/"+rope
	var face:String=ladders.nearest(p.global_position)
	return "climb/"+face if face!="" else ""

func hint(key:String)->String:
	if GROUPS.has(key):return "Установить детали механизма"
	var group:=_group(key)
	if group!="":return str(CHAPTER.data.quests[_tracked[key].letter].title).replace("Найдите","Поднять").trim_suffix(".")
	if key in ["opening_gandalf","gandalf"]:return "Поговорить с Гэндальфом"
	if key in ["camp_bofur","bofur"]:return "Поговорить с Бофуром"
	if key=="wood":return "Подобрать сухие дрова"
	if key=="key":return "Взять ключ тролля"
	if key=="troll_lock":return "Отпереть дверь ключом тролля"
	if CHAPTER.data.portals.has(key):return "Пройти в соседний зал"
	if CHAPTER.data.switches.has(key):return "Потянуть рычаг"
	if _actor_dialogue.has(key):return "Поговорить с гномом"
	return super(key)

func _film(title:String,queue:Array=[],speaker:Node=null)->Dictionary:
	if not MOVIES.data.scenes.has(title):return {}
	_cinema=title
	_elapsed=0
	_queued=queue.duplicate()
	_scene_number+=1
	if speaker:_film_role=preload("res://campaign/interface/wardrobe.gd").player_role(speaker)
	_chest_attempts.clear()
	_present()
	return {"cinematic":title}

func _present()->void:
	if not director or not is_instance_valid(_local) or _shown==_scene_number:return
	_shown=_scene_number
	if director.is_playing():director.stop()
	if _cinema.is_empty():return
	sound.scene_start(_cinema)
	var parent:=get_parent()
	var actors_now:Dictionary=parent.players if parent and parent.get("players") is Dictionary else _peers_now
	var lead:Node3D=actors_now.get(_speaker_peer,_local)
	director.play({"cinema":_cinema,"speaker_role":_film_role},self,cast,lead,_elapsed)

func _cue(key:String,offset:=0.)->void:
	var row:Array=SUBS.data.get(key,[])
	subtitle.text=str(row[0]) if not row.is_empty() else ""
	speaker_name.text=str(row[1]) if row.size()>1 else ""
	var path:="res://campaign/ch04_data/voice/"+key+".ogg"
	voice.stop()
	if ResourceLoader.exists(path):
		voice.stream=load(path)
		if offset<voice.stream.get_length():voice.play(offset)

func _close_film(_members:Dictionary={})->Dictionary:
	var title:=_cinema
	_cinema=""
	_elapsed=0.
	_scene_number+=1
	_present()
	if title=="Cine01 Intro":_activate("A")
	if title=="Bofur Quest Give":_complete("A")
	if title=="Bofur Quest Complete" and not _done.has("B"):
		_complete("B")
		_reward(200)
	if title=="Cine Wood":
		_take_wood()
		return {"respawn":{_speaker_peer:_slide_end()}}
	if not _passage.is_empty():
		var portal:Dictionary=CHAPTER.data.portals[_passage]
		_passage=""
		return {"respawn":{_speaker_peer:source_to_world(_v3(portal.to))}}
	if title=="Area04 Wolf Cine 001":encounters.ambush_wolves()
	if title=="Cine05 Troll Intro":encounters.start_troll()
	if title.begins_with("BT Hits Pillar "):
		encounters.after_column(int(title.right(1)))
		if encounters.columns.size()==3:return _film("Cine09_CaveTrollDefeat")
	if title=="Cine09_CaveTrollDefeat":
		encounters.units[encounters.TROLL].hp=0
		_visit.troll_defeated=true
		_world_state()
	if title=="Cine11 Gandalf and Bilbo Reunited":encounters.start_goblins()
	if title=="Cine12 Gandalf Seals the Goblin Gate":_world_state()
	if title=="Cine13_IntotheCave":
		_finished=true
		return {"finished":true,"party_notice":true,"text":"Отряд нашёл приют в горах."}
	if not _queued.is_empty():
		var next:=str(_queued.pop_front())
		return _film(next,_queued)
	return {"text":objective_text()}

func _slide_end()->Vector3:
	var track:Array=MOVIES.data.roots["bilbo.anim/Cine Wood Bilbo"]
	return source_to_world(_v3(track.back()))+Vector3.UP*.1

func _take_wood()->void:
	_taken.wood=true
	set_object_active(CHAPTER.data.markers.wood.id,false)

func interact(peer:int,p:Node3D,action:String)->Dictionary:
	if _finished:return {}
	if cinematic_active():return _close_film() if action=="skip" else {}
	if action=="swing":return encounters.swing(p)
	if action in ["lock_key","lock_cancel","drop_rope","drop_climb"] or action.begins_with("rope/") or action.begins_with("climb/"):
		if action.begins_with("rope/"):
			if nearest_action(p)==action:vines.grab(action.trim_prefix("rope/"),peer,p)
			return {}
		return super(peer,p,action)
	if action=="" or action!=nearest_action(p):return {}
	_speaker_peer=peer
	if _actor_dialogue.has(action):return _film(_actor_dialogue[action],[],p)
	if CHAPTER.data.portals.has(action):
		_passage=action
		return _film(CHAPTER.data.portals[action].title,[],p)
	if CHAPTER.data.switches.has(action):
		return _trigger_switch(action,p)
	if _item_nodes.has(action):return _try_chest(_item_nodes[action],peer)
	if action=="bofur":
		_activate("B")
		return _film("Bofur Quest Remind" if _done.has("A") else "Bofur Quest Give",[],p)
	if action=="opening_gandalf":return _film("Gandalf Hello 002" if _done.has("A") else "Gandalf Hello",[],p)
	if action=="camp_bofur":return _film("Bofur End 001" if _done.has("B") else ("Bofur Quest Complete" if _taken.has("wood") else "Bofur Quest Fail"),[],p)
	if action=="gandalf":return _film("Cine13_IntotheCave" if _visit.has("gandalf_seals") else "Gandalf Bridge Convo",[],p)
	if action=="wood":
		_take_wood()
		return {"text":"Сухие дрова для Бофура"}
	if action=="key":
		_taken.key=true
		_world_state()
		return {"text":"Ключ тролля найден"}
	if action=="troll_lock":
		_visit.troll_lock=true
		_world_state()
		return _film("BT Troll Door 002 Opens",[],p)
	var group:=_group(action)
	if group.is_empty():return {}
	_show_group(group)
	if action!=group:return _take_piece(action)
	var missing:=0
	for child in GROUPS[group].substr(1):
		if not _done.has(child):missing+=1
	if missing:return {"text":"Для ремонта не хватает деталей: %d"%missing}
	_complete(GROUPS[group][0])
	_reward(125)
	return _film(REPAIR[group],[],p)

func _trigger_switch(id:String,p:Node3D)->Dictionary:
	var control:Dictionary=CHAPTER.data.switches[id]
	if _visit.has(id) and not control.toggle:return {}
	var on:=not bool(_visit.get(id,false))
	_visit[id]=on
	for target in control.targets:_visit["motion/"+str(target)]=on
	return _film(control.film,[],p)

func _take_piece(key:String)->Dictionary:
	if _taken.has(key):return {}
	var group:=_group(key)
	_show_group(group)
	_taken[key]=true
	var marker:Dictionary=CHAPTER.data.markers[key]
	_complete(marker.letter)
	set_object_active(marker.id,false)
	if group=="gold":
		var ready:=true
		for i in range(1,6):ready=ready and _taken.has("gold"+str(i))
		if ready:
			_visit["C4CD7D10_A839E000"]=true
			_visit["motion/C4CD7CD2_12974000"]=true
	return {"text":hint(key)}

func _world_state()->void:
	for key in _taken:
		if CHAPTER.data.markers.has(key):set_object_active(CHAPTER.data.markers[key].id,false)
		elif _chest_motion.has(key):_chest_motion[key].set_open(true,true)
		elif get_object(key):set_object_active(key,false)
	var drop:=get_object(CHAPTER.data.markers.key.id)
	if drop:
		drop.global_position=marker_point("troll_key_drop")
		set_object_active(CHAPTER.data.markers.key.id,_visit.has("troll_defeated") and not _taken.has("key"))
	_visit["motion/CD5883CD_02B26804"]=_visit.has("troll_lock")
	set_object_active("C4CD7C12_18AB1000",not _visit.has("troll_lock"))
	set_object_active("C4CD7C12_1922C001",_visit.has("troll_lock"))
	if _visit.has("gandalf_seals"):
		cast.actor_by_guid(CHAPTER.data.markers.gandalf.id).global_position=_point("gandalf")

func _travel_allowed(key:String)->bool:
	match key:
		"troll_begin":return _done.has("I") and _done.has("O")
		"gandalf_bridge","gandalf_fight":return _visit.has("troll_lock")
		"gandalf_seals":return encounters.cleared()
		"exit":return _visit.has("gandalf_seals")
	return true

func _collect_nearby(peer:int,p:Node3D)->void:
	var pos:=to_local(p.global_position)
	var cell:=Vector2i(floori(pos.x/8.),floori(pos.z/8.))
	for x in range(-1,2):
		for z in range(-1,2):
			for id in _cell_loot.get(cell+Vector2i(x,z),[]):
				if _taken.has(id):continue
				var item:Dictionary=_item_nodes[id]
				var at:=source_to_world(_v3(item.p))
				if str(item.item).begins_with("Courage") or str(item.item).begins_with("Coin"):
					pickup_flight.consider(id,at,peer,p.global_position,false)
				elif at.distance_squared_to(p.global_position)<1.65*1.65:_award_loot(item,peer)
	for group in GROUPS:
		for i in range(1,6):
			var key:=str(group)+str(i)
			if not _taken.has(key) and p.global_position.distance_squared_to(marker_point(key))<1.35*1.35:_take_piece(key)

func tick_party(delta:float,members:Dictionary)->Dictionary:
	_clock+=delta
	_peers_now=members
	if _finished or members.is_empty():return {}
	if not is_instance_valid(_local) and members.has(multiplayer.get_unique_id()):set_local_player(members[multiplayer.get_unique_id()])
	if not _visit.has("intro"):
		_visit.intro=true
		return _film("Cine01 Intro",[],members.values()[0])
	if cinematic_active():
		_elapsed+=delta
		if _elapsed>=float(MOVIES.data.scenes[_cinema].duration):return _close_film(members)
		return {}
	if encounters.cleared() and not _visit.has("gandalf_seals"):
		_visit.gandalf_seals=true
		return _film(TOUCH_FILMS.gandalf_seals,[],members.values()[0])
	var expired:=_update_locks(members)
	if not expired.is_empty():return {"chest_results":expired}
	for peer in members:
		var player:Node3D=members[peer]
		_collect_nearby(peer,player)
		for key in CHAPTER.data.touch:
			var id:String=CHAPTER.data.touch[key]
			if not _in_zone(player.global_position,id) or not _travel_allowed(key):continue
			if _visit.has(key):
				if key=="wood_slide" and not _interest.has(peer):
					_interest[peer]=true
					return {"respawn":{peer:_slide_end()}}
				continue
			_visit[key]=true
			if key=="wood_slide":_interest[peer]=true
			if key=="metallic_show":
				_show_group("metallic")
				return {"text":CHAPTER.data.quests.O.title}
			if key=="gold_show":_show_group("gold")
			if key=="copper_show":_show_group("copper")
			_speaker_peer=peer
			return _film(TOUCH_FILMS[key],[],player)
	pickup_flight.claim()
	var arrived:=pickup_flight.advance(delta,members,get_object,true)
	for id in arrived:_award_loot(_item_nodes[id],arrived[id])
	return encounters.advance(delta,members)

func _update_doors(delta:float)->void:
	for k in _base_doors:
		var row:Dictionary=_motions[k]
		var frame:=float(_bridge_frame.get(k,0.0))
		var open:bool=_done.has(GROUPS[k][0]) if GROUPS.has(k) else _visit.get("motion/"+str(k),false)
		var limit:=float(row.q.size()-1) if open else 0.
		var next:=move_toward(frame,limit,delta*30.)
		if is_equal_approx(next,frame):continue
		_bridge_frame[k]=next
		_place_door(k,next)

func _place_door(k:String,f:float)->void:
	var row:Dictionary=_motions[k]
	var i:=clampi(floori(f),0,row.q.size()-1)
	var j:=mini(i+1,row.q.size()-1)
	var q:=_quat(row.q[i]).slerp(_quat(row.q[j]),f-i)*_quat(row.q[0]).inverse()
	var rot:=Basis(q)
	var pivot:=_v3(row.pivot)*SOURCE_SCALE
	var shift:=(_v3(row.p[i]).lerp(_v3(row.p[j]),f-i)-_v3(row.p[0]))*(100.*SOURCE_SCALE)
	get_object(row.id).transform=_base_doors[k]*Transform3D(rot,pivot+shift-rot*pivot)

func advance_member(peer:int,p:Node3D,delta:float)->bool:
	if not ladders.riders.has(peer) and not vines.riders.has(peer):vines.catch_jump(peer,p)
	return vines.advance(peer,p,delta) or ladders.advance(peer,p,delta)

func _physics_process(delta:float)->void:
	_animation_seconds+=delta
	_update_doors(delta)
	if not multiplayer.is_server() and is_instance_valid(_local):
		var scene:=get_parent()
		if scene.get("players") is Dictionary:pickup_flight.advance(delta,scene.players,get_object,false)

func ground_melee_hit(_peer:int,p:Node3D,id:String)->Dictionary:return encounters.contact(p,id,15)
func stone_contact(p:Node3D,id:String)->Dictionary:
	if cinematic_active():return {}
	if CHAPTER.data.switches.has(id) and CHAPTER.data.switches[id].rock:
		if p.global_position.distance_to(source_to_world(_v3(CHAPTER.data.switches[id].p)))>80:return {}
		return _trigger_switch(id,p)
	return encounters.contact(p,id,24,true)
func enemy_status(id:String)->Dictionary:return encounters.enemy_status(id)
func sting_threat_distance(at:Vector3)->float:return encounters.goblin_distance(at)
func inventory_summary()->String:return "Смелость %d     Серебряные пенни %d     Детали механизмов %d / 15"%[courage_points(),silver_pennies(),_piece_count()]
func _piece_count()->int:
	var count:=0
	for group in GROUPS:
		for key in GROUPS[group].substr(1):
			if _done.has(key):count+=1
	return count

func snapshot()->Dictionary:
	return {"active":_active.duplicate(),"done":_done.duplicate(),"taken":_taken.duplicate(),"visited":_visit.duplicate(),"loot":_loot.duplicate(),"doors":_bridge_frame.duplicate(),"encounters":encounters.pack(),"health":combat.vitals.duplicate(),"vigour":combat.vigorous.duplicate(),"film":_cinema,"elapsed":_elapsed,"sequence":_scene_number,"role":_film_role,"lead":_speaker_peer,"passage":_passage,"queue":_queued.duplicate(),"finished":_finished,"slides":_interest.duplicate(),"locks":_public_locks(),"ropes":vines.save_riders(),"climbers":ladders.riders.duplicate(true),"flights":pickup_flight.active.duplicate(true)}

func restore(data:Dictionary)->void:
	if not data.has("encounters"):return
	var taken_before:=_taken
	var visit_before:=_visit
	_active=data.active.duplicate()
	_done=data.done.duplicate()
	_taken=data.taken.duplicate()
	_visit=data.visited.duplicate()
	_loot=data.loot.duplicate()
	_cinema=str(data.film)
	_elapsed=float(data.elapsed)
	_scene_number=int(data.sequence)
	_film_role=str(data.role)
	_speaker_peer=int(data.lead)
	_passage=str(data.passage)
	_queued=data.queue.duplicate()
	_finished=bool(data.finished)
	_interest.clear()
	for id in data.slides:_interest[int(id)]=true
	for entry in [[combat.vitals,data.health],[combat.vigorous,data.vigour]]:
		entry[0].clear()
		for id in entry[1]:entry[0][int(id)]=int(entry[1][id])
	_chest_attempts.clear()
	_guest_chests=data.locks.duplicate(true) if not multiplayer.is_server() else {}
	encounters.unpack(data.encounters)
	if taken_before!=_taken or visit_before!=_visit or not _received_snapshot:
		for id in taken_before:
			if _taken.has(id):continue
			if _chest_motion.has(id):_chest_motion[id].set_open(false,true)
			elif CHAPTER.data.markers.has(id):set_object_active(CHAPTER.data.markers[id].id,true)
			else:set_object_active(id,true)
		_world_state()
	for k in _base_doors:
		var f:float=data.doors.get(k,0.)
		if absf(f-float(_bridge_frame.get(k,0.)))>3.0 or not _received_snapshot:
			_bridge_frame[k]=f
			_place_door(k,f)
	_received_snapshot=true
	pickup_flight.restore({} if multiplayer.is_server() else data.flights,get_object)
	vines.restore_riders(data.ropes)
	ladders.restore(data.climbers)
	_present()


func stone_targets()->Dictionary:
	var found:={}
	for id in CHAPTER.data.switches:
		var r:Dictionary=CHAPTER.data.switches[id]
		if r.rock and not _visit.has(id):
			found[id]={"at":source_to_world(_v3(r.p)),"r":.43,"body":null}
	for id in encounters.units:
		var state:Dictionary=encounters.units[id]
		if not state.on or state.hp<=0 or id==encounters.TROLL:continue
		var mark:Node3D=cast.actor_by_guid(id)
		var height:=1.0 if id in cast.goblins else .75
		found[id]={"at":mark.global_position+Vector3.UP*height,"r":height*.8,"body":cast.bodies[id]}
	return found

func spend_stone()->bool:
	if supply_count("Stones")<=0:return false
	_spend_supply("Stones")
	return true
