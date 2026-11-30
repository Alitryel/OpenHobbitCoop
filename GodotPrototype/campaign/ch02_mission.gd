extends "res://ch01_world.gd"

const STORY := preload("res://campaign/ch02_data/story.json")
const MAP := preload("res://campaign/ch02_data/world.json")
const FILMS := preload("res://campaign/ch02_data/cinemas.json")
const HERO := "ABCABCAB_CABCABC0"
const LABELS := {"thorin":"Поговорить с Торином","kili":"Поговорить с Кили","plant":"Собрать барбарис",
	"lower":"Открыть малый шлюз","raise":"Открыть большой шлюз","camp":"Подкрасться к огню","wallet":"Стащить кошелёк"}

var cast:Node3D
var director:Node3D
var ladders:Node3D
var vines:Node3D
var patrol:=preload("res://campaign/ch02_trolls.gd").new()
var sound:Node
var combat:=preload("res://campaign/ch02_combat.gd").new()
var voice:=AudioStreamPlayer.new()
var warning_subtitle:=false
var subtitle:=Label.new()
var speaker_name: Label
var events:Node3D
var _local:Node3D
var _done:Dictionary={}
var _active:Dictionary={"A":true}
var _taken:Dictionary={}
var _visit:Dictionary={}
var _loot:Dictionary={}
var _tracked:Dictionary={}
var _action_zones: Dictionary[String, Transform3D] = {}
var _enemies:Dictionary={}
var _item_nodes:Dictionary={}
var pickup_glints:=preload("res://chapter_pickup_glints.gd").new()
var glint_clock:=0.
var pickup_flight := preload("res://chapter_pickup_flight.gd").new()
const ChestMotion := preload("res://opening_chest.gd")
var _chest_motion: Dictionary = {}
var _received_snapshot := false
var _chest_attempts:Dictionary={}
var _guest_chests:Dictionary={}
const LockPins := preload("res://ch01_quest_lock.gd")
var _water_nodes:Dictionary={}
var _waters:Array=[]
var _sluice_decks:Dictionary={}
var _clock:=0.0
var _cinema:=""
var _film_role:=""
var _scene_number:=0
var _shown:=-1
var _elapsed:=0.0
var _queued:Array=[]
var _finished:=false
var _after_film_respawn:Dictionary={}
var _climate:=Environment.new()
var _local_camera:Camera3D
var _previous_environment:Environment

func _ready() -> void:
	manifest=MAP.data
	for rec in manifest.objects: _add_object(rec)
	for rec in manifest.walls:
		if rec.layer!="CH02_FALLENROCKS_INVISOWALL": _add_barrier(rec)
	for id in ["CA3DDF90_98F7C004","CA3DDF90_98F7C007"]:
		var deck := get_object(id)
		var planks := deck.get_child(0) as MeshInstance3D
		_sluice_decks[deck] = (deck.transform * planks.get_aabb()).grow(0.35)
	_setup_whirlpool()
	_setup_sluice_water("18B5C892_D20A7000",Vector2(-30.0/29.0,-0.75))
	_setup_sluice_water("18B5C612_77306C08",Vector2(-30.0/21.0,-30.0/29.0))
	_setup_sky()
	cast=preload("res://campaign/ch02_cast.gd").new()
	add_child(cast)
	vines=preload("res://campaign/ch02_ropes.gd").new()
	add_child(vines)
	ladders=preload("res://campaign/ch02_climbing.gd").new()
	add_child(ladders)
	director=preload("res://campaign/ch02_cinema.gd").new()
	add_child(director)
	director.camera.far=3000.0
	director.hold_final_frame=true
	director.cue.connect(_cue)
	director.resume_cue.connect(_cue)
	director.finished.connect(_clear_voice)
	add_child(voice)
	var overlay:=CanvasLayer.new()
	overlay.layer=12
	add_child(overlay)
	speaker_name = preload("res://campaign/interface/folio.gd").speaker_label(overlay)
	overlay.add_child(subtitle)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle.offset_left=45
	subtitle.offset_right=-45
	subtitle.offset_top=-78
	subtitle.offset_bottom=-19
	subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_override("font",preload("res://campaign/interface/hobbit.fnt"))
	subtitle.visible=bool(preload("res://campaign/interface/folio.gd").preferences().get_value("display","subtitles",true))
	speaker_name.visible = subtitle.visible
	subtitle.add_theme_font_size_override("font_size",18)
	subtitle.add_theme_constant_override("outline_size",6)
	_climate.background_mode=Environment.BG_COLOR
	_climate.background_color=Color("292537")
	_climate.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_climate.ambient_light_color=Color("c4c1c9")
	_climate.ambient_light_energy=1
	_climate.fog_enabled=true
	_climate.fog_light_color=Color("585366")
	_climate.fog_density=0.006
	director.camera.environment=_climate
	for key in STORY.data.actions:
		var action: Dictionary = STORY.data.actions[key]
		if LABELS.has(key): _tracked[key] = action
		if action.has("half"):
			var orientation := Basis.from_euler(_v3(action.r) * (PI / 180.0))
			var half_axes := orientation.scaled_local(_v3(action.half) * SOURCE_SCALE)
			# Map the original oriented volume to a unit cube, including its roll.
			_action_zones[key] = Transform3D(half_axes, _v3(action.p) * SOURCE_SCALE).affine_inverse()
	for npc in STORY.data.npcs:
		if npc.kind=="Dwarf" and npc.name not in ["Thorin","Kili"]: _tracked[npc.id]=npc
		if npc.kind in ["Wolf","BasicWaterLeaper","ThornPod"]: _enemies[npc.id]=npc
	events=preload("res://campaign/ch02_events.gd").new()
	add_child(events)
	combat.setup(self,cast,_enemies)
	patrol.setup(self)
	sound=preload("res://campaign/ch02_sound.gd").new()
	add_child(sound)
	for item in STORY.data.pickups:
		_item_nodes[item.id]=item
		if item.item=="chest": _tracked[item.id]=item
	for water in STORY.data.water: _add_water(water)
	_world_state()

func _add_object(row: Dictionary) -> void:
	if row.kind != "TreasureChest":
		super(row)
		return
	var anchor := Node3D.new()
	_register(anchor, row)
	anchor.scale = _v3(row.s)
	var motion := ChestMotion.new()
	var model := ChestMotion.BLACK_MODEL if row.asset == "chest_black.rgeom" else ChestMotion.MODEL
	motion.setup(anchor, null, model)
	_chest_motion[row.guid] = motion
	set_object_active(row.guid, row.active)

func _setup_sky() -> void:
	if not _skybox: return
	_sky_center=_v3(STORY.data.sky.center)*SOURCE_SCALE
	_sky_offset=_v3(STORY.data.sky.offset)
	# A separate sky pass in the original kept its distant shell within the camera frustum.
	_skybox.scale=Vector3.ONE*15.0
	var visual:MeshInstance3D=_skybox.find_children("*","MeshInstance3D",true,false)[0]
	for i in visual.mesh.get_surface_count():
		var source:=visual.mesh.surface_get_material(i) as StandardMaterial3D
		if not source or not source.albedo_texture: continue
		var mat:=ShaderMaterial.new()
		mat.shader=preload("res://campaign/ch02_data/sky_backdrop.gdshader")
		mat.set_shader_parameter("backdrop",source.albedo_texture)
		var file:=source.albedo_texture.resource_path.get_file().to_lower()
		if "rgba" in file:
			mat.set_shader_parameter("transparent_layer",true)
			mat.render_priority=-114 if "treeline" in file else -119
		else: mat.render_priority=-125
		visual.set_surface_override_material(i,mat)

func _setup_whirlpool() -> void:
	var funnel := get_object("CA3DD650_9DF49800")
	var visual := funnel.get_child(0) as MeshInstance3D
	for i in visual.mesh.get_surface_count():
		var source := visual.mesh.surface_get_material(i) as StandardMaterial3D
		if source == null or not "waterchurned" in source.resource_name:
			continue
		var water := ShaderMaterial.new()
		water.shader = preload("res://campaign/ch02_data/whirlpool.gdshader")
		water.set_shader_parameter("churn",source.albedo_texture)
		water.set_shader_parameter("gloss",preload("res://campaign/ch02_data/textures/glossmap2_rgba.png"))
		water.set_shader_parameter("bank_reflection",preload("res://campaign/ch02_data/textures/lvl_roastmutton_waterref_rgb.png"))
		# Keep the original solid body/hull used around the dock independently
		# from the one visible funnel. The two gloss shells duplicate its extent.
		var sheet := ArrayMesh.new()
		sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, visual.mesh.surface_get_arrays(i))
		sheet.surface_set_material(0,water)
		visual.mesh = sheet
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		break

func _setup_sluice_water(id:String, speeds:Vector2) -> void:
	var visual := get_object(id).get_child(0) as MeshInstance3D
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in visual.mesh.get_surface_count():
		var source := visual.mesh.surface_get_material(i) as StandardMaterial3D
		if not source or not source.albedo_texture: continue
		var file := source.albedo_texture.resource_path.get_file()
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://ch01_world/stream.gdshader")
		mat.set_shader_parameter("foam",source.albedo_texture)
		# Orders, opacity and UV travel rates are from the two RGEOM material tables.
		if "waterfallin" in file or "waterfallout" in file:
			var entering := "waterfallin" in file
			mat.set_shader_parameter("edge",preload("res://ch01_world/textures/lvl_htown_waterfallopa_m.png"))
			mat.set_shader_parameter("scroll",Vector2(0,speeds.x if entering else speeds.y))
			mat.render_priority = 6 if entering else 7
		elif "water-churned" in file:
			mat.set_shader_parameter("edge",preload("res://ch01_world/textures/lvl_htown_waterchurnopa_m.png"))
			mat.set_shader_parameter("scroll",Vector2(0,-0.5))
			mat.render_priority = 5
		elif "glossmap" in file:
			mat.set_shader_parameter("opacity",0.25)
			mat.render_priority = 3
		else:
			mat.render_priority = 4
		visual.set_surface_override_material(i,mat)

func spawn_point() -> Vector3:
	return source_to_world(_v3(STORY.data.spawn))+Vector3.UP*0.05

func objective_text() -> String:
	if _finished: return "Кошелёк тролля найден. Глава завершена."
	for key in ["A","C","D","E","B","M","L","K"]:
		if _active.has(key): return str(STORY.data.quests[key].title)
	return ""

func journal() -> Array:
	var result:=[]
	for key in ["A","B","C","D","E","K","L","M"]:
		if not _done.has(key) and not _active.has(key): continue
		var entry:Dictionary=STORY.data.quests[key].duplicate()
		entry.status="completed" if _done.has(key) else "active"
		result.append(entry)
	return result

func _activate(key:String) -> void:
	if not _done.has(key): _active[key]=true

func _complete(key:String) -> void:
	_done[key]=true
	_active.erase(key)

func hint(action:String) -> String:
	if action.begins_with("save_"): return "Сохранить у постамента"
	if action=="skip":return "Пропустить сцену"
	if action=="drop_climb":return "Спуститься"
	if action.begins_with("climb/"):return "Начать подъём"
	if action=="drop_rope":return "Отпустить верёвку"
	if action.begins_with("rope/"):return "Ухватиться за верёвку"
	if LABELS.has(action):return LABELS[action]
	if _item_nodes.has(action):return _chest_hint(action)
	if _tracked.has(action):return "Поговорить с гномом"
	return ""

func _available(key:String) -> bool:
	if _taken.has(key):return false
	match key:
		"start","lower_area","raise_area":return false
		"lower":return _done.has("A") and not _done.has("C")
		"raise":return _done.has("C") and not _done.has("D")
		"camp":return _done.has("C") and _done.has("D") and not _done.has("B")
		"wallet":return _done.has("B") and not _done.has("E")
		"plant":return not _done.has("L")
	return true

func _point(action:String) -> Vector3:
	var rec:Dictionary=_tracked[action]
	return source_to_world(_v3(rec.p))

func nearest_action(player:Node3D) -> String:
	if cinematic_active():return "skip"
	if _finished:return ""
	var peer=int(player.get("peer_id")) if player.get("peer_id")!=null else 1
	if vines.riders.has(peer):return "drop_rope"
	if ladders.riders.has(peer):return "drop_climb"
	var best:=""
	var distance:=INF
	for key in _tracked:
		if not _available(key):continue
		var d:=player.global_position.distance_to(_point(key))
		var radius:=4.0 if key in ["lower","raise","wallet","camp"] else 2.6
		if d<=radius and d<distance:
			distance=d
			best=key
	var save_guid := nearest_pedestal(player.global_position,minf(distance,2.4))
	if not save_guid.is_empty(): return "save_" + save_guid
	if best=="":
		var rope:String=vines.nearest(player.global_position)
		if not rope.is_empty():return "rope/"+rope
		var climb:String=ladders.nearest(player.global_position)
		if not climb.is_empty():return "climb/"+climb
	return best

func _film(title:String, queue:Array=[], speaker:Node=null) -> Dictionary:
	if not FILMS.data.scenes.has(title):return {}
	if title=="Troll intro Cin":patrol.reset_camp()
	if title=="Bilbo Grabs Wallet NEW":patrol.hostile=false # Link74 / neutral team at the end.
	if speaker:_film_role=preload("res://campaign/interface/wardrobe.gd").player_role(speaker)
	_chest_attempts.clear()
	_cinema=title
	_elapsed=0
	_queued=queue.duplicate()
	_scene_number+=1
	_present()
	return {"cinematic":title}

func cinematic_active() -> bool:
	return not _cinema.is_empty()

func set_local_player(player:Node3D) -> void:
	_local=player
	if player:
		var scene_cam:=get_viewport().get_camera_3d()
		if scene_cam and scene_cam!=director.camera and scene_cam!=_local_camera:
			_local_camera=scene_cam
			_previous_environment=scene_cam.environment
			scene_cam.environment=_climate
	_present()

func _present() -> void:
	if not is_inside_tree() or not director or not is_instance_valid(_local) or _shown==_scene_number:return
	_shown=_scene_number
	if director.is_playing():director.stop()
	if _cinema.is_empty():return
	sound.scene_start(_cinema)
	var chapter=get_parent()
	var lead:Node3D=chapter.players.get(1,_local) if chapter and chapter.get("players")!=null else _local
	director.play({"cinema":_cinema,"speaker_role":_film_role if not _film_role.is_empty() else preload("res://campaign/interface/wardrobe.gd").player_role(lead)},self,cast,lead,_elapsed)

func troll_warning(id:String) -> void:
	if cinematic_active() or not patrol.records.has(id):return
	var key:String=patrol.ALERT_VOICE[patrol.records[id].name]
	_cue(key)
	warning_subtitle=true
	troll_music(true)

func troll_music(alerted:bool) -> void:
	if not sound or cinematic_active():return
	if alerted:sound._score("MUSIC_TROLLCHASETHEME")
	elif sound.music_key=="MUSIC_TROLLCHASETHEME":sound._score("MUSIC_TROLLSNEAKTHEME")

func _cue(key:String,offset:=0.) -> void:
	warning_subtitle=false
	var dialogue:Array=STORY.data.subtitles.get(key,[])
	subtitle.text = "" if dialogue.is_empty() else str(dialogue[0])
	speaker_name.text = "" if dialogue.is_empty() else str(dialogue[1])
	var path:="res://campaign/ch02_data/voice/"+key+".ogg"
	voice.stop()
	if ResourceLoader.exists(path): voice.stream=load(path)
	elif FileAccess.file_exists(path):voice.stream=AudioStreamOggVorbis.load_from_file(path)
	else:return
	if offset<voice.stream.get_length(): voice.play(offset)
	else: _clear_voice()

func _clear_voice() -> void:
	warning_subtitle=false
	voice.stop()
	subtitle.text=""
	speaker_name.text=""

func _close_film(members:Dictionary={}) -> Dictionary:
	if not _queued.is_empty():
		var title:=str(_queued.pop_front())
		return _film(title,_queued)
	var title:=_cinema
	_cinema=""
	_elapsed=0
	_scene_number+=1
	_present()
	if title=="Bilbo Grabs Wallet NEW":
		_finished=true
		_complete("E")
		return {"finished":true,"party_notice":true,"text":"Кошелёк Уильяма добыт."}
	var captured: bool = title in patrol.CAUGHT.values() or not _after_film_respawn.is_empty()
	if title=="Troll intro Cin" or captured:
		var parent:=get_parent()
		if members.is_empty() and parent and parent.get("players") is Dictionary:members=parent.players
		if members.is_empty():members=_after_film_respawn
		var event:={"respawn":patrol.rally(members)}
		if captured:
			patrol.reset_camp()
			var whom:String={"dwarf":"Балина","miller":"Фили","gardener":"Кили"}.get(_film_role,"Бильбо")
			event.text="Тролль заметил %s. Попробуйте подкрасться ещё раз." % whom
			event.party_notice=true
		_after_film_respawn.clear()
		return event
	return {"text":objective_text()}

func enemy_status(id:String) -> Dictionary:
	if not combat.enemies.has(id) or combat.sleeping.has(id):return {}
	return {"body":combat.bodies[id],"hp":int(combat.enemies[id].hp),"maximum":int(combat.records[id].hp)}

func ground_melee_hit(_peer:int,player:Node3D,id:String) -> Dictionary:
	if not combat.enemies.has(id) or not combat._can_reach(cast.actor_by_guid(id),player):return {}
	var result:Dictionary=combat.hit(id,15,false)
	if result.has("hit_id"):events.hit_enemy(id)
	return result

func interact(peer:int, player:Node3D, action:String) -> Dictionary:
	if _finished:return {}
	if cinematic_active():return _close_film() if action=="skip" else {}
	if action in ["lock_key","lock_cancel"]:
		if not valid_lock_action(peer,player,action):return {}
		var a:Dictionary=_chest_attempts.get(_owned_chest(peer),{})
		if a.is_empty():return {}
		return operate_lock(peer,player,"key" if action=="lock_key" else "cancel",a.serial,a.revision,-1)
	if action in ["swing","stone"]:
		if action=="stone":
			if int(_loot.get("Stones",0))<=0:return {"text":"Камни закончились"}
			_loot.Stones-=1
		var result:Dictionary=combat.attack(peer,player,action=="stone")
		if result.has("hit_id"): events.hit_enemy(result.hit_id)
		return result
	if action.is_empty() or nearest_action(player)!=action:return {}
	if action=="drop_climb":
		ladders.release(peer)
		return {}
	if action.begins_with("climb/") and player is CharacterBody3D:
		ladders.grab(action.trim_prefix("climb/"),peer,player)
		return {}
	if action=="drop_rope":
		vines.release(peer)
		return {}
	if action.begins_with("rope/"):
		vines.grab(action.trim_prefix("rope/"),peer,player)
		if action.trim_prefix("rope/")==STORY.data.zipline.chain:vines.start_carriage()
		return {}
	match action:
		"thorin":
			if _done.has("A"):return _film("Thorin Main Quest Remind",[],player)
			_complete("A")
			_activate("B")
			return _film("Cin01_Shelter",[],player)
		"kili":
			if _done.has("M"):return _film("Kili Quest Complete",[],player)
			if _done.has("L"):
				_complete("M")
				_complete("K")
				_reward(125)
				return _film("Kili Quest Complete",[],player)
			_activate("K")
			_activate("L")
			return _film("Cin03_Burberry",[],player)
		"plant":
			_complete("L")
			_activate("K")
			_activate("M")
			_taken[action]=true
			_taken[STORY.data.actions.plant.id]=true
			_world_state()
			return {"text":"Барбарис найден. Отнесите растение Кили."}
		"lower","raise":
			_complete("C" if action=="lower" else "D")
			if action=="lower": _activate("D")
			_reward(100)
			_world_state()
			return _film("Small_Sluice_Water" if action=="lower" else "Large_Sluice_Water",[],player)
		"camp":return _camp(player)
		"wallet":return _film("Bilbo Grabs Wallet NEW",[],player)
	var rec:Dictionary=_tracked[action]
	if rec.get("item")=="chest":return _try_chest(rec,peer)
	return _film(str(rec.get("convo","")),[],player)

func _owned_chest(peer:int) -> String:
	var statuses:Dictionary=_chest_attempts if multiplayer.is_server() else _guest_chests
	for id in statuses:
		if int(statuses[id].peer)==peer:return id
	return ""

func _chest_hint(id:String) -> String:
	var row: Dictionary = _item_nodes[id]
	if int(row.pins)==0:return "Открыть сундук"
	var statuses: Dictionary = _chest_attempts if multiplayer.is_server() else _guest_chests
	if statuses.has(id) and int(statuses[id].peer)!=multiplayer.get_unique_id():return "Сундук взламывает спутник"
	return "Начать взлом"

func valid_lock_action(peer:int,player:Node3D,action:String) -> bool:
	var chest := _owned_chest(peer)
	if chest.is_empty() or not is_instance_valid(player) or cinematic_active() or _finished:return false
	if action=="lock_cancel":return true
	return action=="lock_key" and supply_count("Skeleton Key")>0 and nearest_action(player)==chest

func _try_chest(row:Dictionary,peer:int) -> Dictionary:
	if int(row.pins)==0:return _claim_chest(row)
	var id: String = row.id
	if _chest_attempts.has(id):
		return {"text":"Этот сундук уже взламывает спутник." if _chest_attempts[id].peer!=peer else "Совместите указатель с зелёным."}
	var own := _owned_chest(peer)
	if not own.is_empty(): _chest_attempts.erase(own)
	var attempt := LockPins.begin(row, roundi(_clock*1000))
	attempt.peer=peer
	_chest_attempts[id]=attempt
	return {"text":LockPins.instructions(int(row.pins))}

func lock_view(peer: int) -> Dictionary:
	var id := _owned_chest(peer)
	if id.is_empty():return {}
	return LockPins.view(_chest_attempts[id],roundi(_clock*1000)) if multiplayer.is_server() else _guest_chests[id]

func operate_lock(peer: int, player: Node3D, cmd: String, serial: int, revision: int, age: int) -> Dictionary:
	var id := _owned_chest(peer)
	if id.is_empty() or not _chest_attempts.has(id) or cinematic_active() or _finished:return {}
	var a: Dictionary = _chest_attempts[id]
	if int(a.serial)!=serial or int(a.revision)!=revision:return {}
	if cmd=="cancel":
		_chest_attempts.erase(id)
		return {"lock_outcome":"cancel","text":"Вы отошли от замка."}
	if not is_instance_valid(player) or nearest_action(player)!=id:return {}
	var row: Dictionary = _item_nodes[id]
	var spent_carried_key:=false
	if cmd=="key":
		if not valid_lock_action(peer,player,"lock_key"):return {}
		if _clock*1000>=int(a.deadline):
			_chest_attempts.erase(id)
			return _trap(peer,row,player.global_position)
		spent_carried_key=_spend_supply("Skeleton Key")
	elif cmd=="press":
		var outcome := LockPins.press(a, roundi(_clock*1000), age)
		if outcome=="ignore":return {}
		if outcome in ["next","miss"]:return {"lock_outcome":outcome}
		if outcome=="failed":
			_chest_attempts.erase(id)
			return _trap(peer,row,player.global_position)
	else:return {}
	_chest_attempts.erase(id)
	var result:=_claim_chest(row)
	result.lock_outcome="opened"
	if spent_carried_key:result.shared_supply=true
	return result

func _trap(peer:int, row:Dictionary, opener:Vector3) -> Dictionary:
	var result:={"lock_outcome":"failed","text":"Ловушка сработала. Сундук остался закрыт."}
	if int(row.damage)==4:
		# Meridian's EXPLOD_1 is ExplosionSmall at scale .2 and four quarter-bubble damage.
		var origin:=_point(row.id)
		result.lock_explosion=origin+origin.direction_to(opener)*(.017*30.)+Vector3.UP*(.017*85.)
		var before:=combat.health(peer)
		combat.damage(peer,1)
		var hp:=combat.health(peer)
		if hp<=0:combat.vitals[peer]=combat.capacity
		if hp<=0:result.respawn={peer:spawn_point()}
		result.text="Взрывная ловушка · потеряна ягода здоровья. Сундук остался закрыт." if hp<before else "Живая вода поглотила удар ловушки."
	return result

func _claim_chest(row:Dictionary) -> Dictionary:
	if _taken.has(row.id):return {}
	_taken[row.id]=true
	_chest_motion[row.id].set_open(true)
	_loot["silver"]=int(_loot.get("silver",0))+int(row.amount)
	for item in row.contents:
		if not str(item).begins_with("CoinBag"):
			_loot[item]=int(_loot.get(item,0))+mini(_supply_space(item),int(row.contents[item]))
	return {"text":"Сундук открыт · серебро +%d" % int(row.amount)}

func _update_locks(members:Dictionary) -> Dictionary:
	var results:={}
	for chest in _chest_attempts.keys():
		var a:Dictionary=_chest_attempts[chest]
		var peer:=int(a.peer)
		var p:Node3D=members.get(peer)
		if not is_instance_valid(p) or p.global_position.distance_to(_point(chest))>2.6:
			_chest_attempts.erase(chest)
			if p:results[peer]={"lock_outcome":"cancel","text":"Вы отошли от замка."}
		elif _clock*1000>=int(a.deadline):
			_chest_attempts.erase(chest)
			results[peer]=_trap(peer,_item_nodes[chest],p.global_position)
	return results

func _public_locks() -> Dictionary:
	var out:={}
	for id in _chest_attempts:
		out[id]=LockPins.view(_chest_attempts[id],roundi(_clock*1000))
	return out

func _camp(speaker:Node=null) -> Dictionary:
	_complete("B")
	_activate("E")
	_reward(125)
	return _film("Lightning Cinema - NEW",["Cine04_TrollConversation","Troll intro Cin"],speaker)

func _reward(amount:int) -> void:
	_loot["courage"]=int(_loot.get("courage",0))+amount
	var campaign := get_parent()
	if campaign and campaign.has_method("courage_total"):
		var points: int = campaign.courage_total()
		var progression := preload("res://campaign/courage.gd")
		var rank:int=campaign.health_capacity() if campaign.has_method("health_capacity") else progression.level(points)
		combat.set_capacity(rank,rank>combat.capacity)

func inventory_summary() -> String:
	var open_count:=0
	var chest_count:=0
	var silver_total:=0
	for item in STORY.data.pickups:
		if item.item=="chest":
			chest_count+=1
			if _taken.has(item.id): open_count+=1
		if item.item=="chest" or str(item.item).begins_with("Coin"): silver_total+=int(item.amount)
	return ("Смелость  %d     Пенни  %d / %d     Сундуки  %d / %d\nКамни  %d     Ключи  %d"
		% [int(_loot.get("courage",0)),int(_loot.get("silver",0)),silver_total,open_count,chest_count,
			supply_count("Stones"),supply_count("Skeleton Key")])

func courage_points() -> int:
	return int(_loot.get("courage",0))

func silver_pennies() -> int:
	return int(_loot.get("silver",0))

func supply_count(item:String) -> int:
	var game=get_parent()
	var carried:int=game.quests.item_count(item.to_upper()) if game and game.has_method("staff_is_selected") else 0
	return int(_loot.get(item,0))+carried

func pack_supplies(party) -> void:
	for item in ["Stones","Health Potion","Water of Vigor","Skeleton Key"]:
		var count:=int(_loot.get(item,0))
		if count>0:
			party._give(item.to_upper(),count)
			_loot.erase(item)

func _spend_supply(item:String) -> bool:
	if int(_loot.get(item,0))>0:
		_loot[item]=int(_loot[item])-1
		return false
	get_parent().quests._give(item.to_upper(),-1)
	return true

func _supply_space(item:String)->int:
	var game=get_parent()
	var rank:=0
	if game and game.has_method("staff_is_selected"):rank=game.quests.medicine_rank()
	var cap:int={"Skeleton Key":9,"Health Potion":5*(rank+1),"Water of Vigor":rank+1}.get(item,2147483647)
	return maxi(0,cap-supply_count(item))

func drink_supply(peer:int,action:String) -> Dictionary:
	var potion:=action=="drink_health"
	var item:="Health Potion" if potion else "Water of Vigor"
	if supply_count(item)<=0:return {"text":"В аптечке нет этого зелья."}
	if potion and combat.health(peer)>=combat.capacity:return {"text":"Здоровье уже полное."}
	_spend_supply(item)
	if potion:combat.heal(peer,6)
	else:combat.drink_vigour(peer)
	return {"used":true,"text":"Бильбо выпил лечебное зелье." if potion else "Живая вода восстановила здоровье и защитила от урона."}

func health_for(peer:int) -> int:
	return combat.health(peer)

func release_member(peer:int) -> void:
	_chest_attempts.erase(_owned_chest(peer))
	vines.release(peer)
	ladders.release(peer)

func advance_member(peer:int,player:Node3D,delta:float) -> bool:
	if not ladders.riders.has(peer) and not vines.riders.has(peer):
		vines.catch_jump(peer,player)
		if vines.riders.get(peer,{}).get("id","")==STORY.data.zipline.chain:
			vines.start_carriage()
	return vines.advance(peer,player,delta) or ladders.advance(peer,player,delta)

func _process(delta:float) -> void:
	super(delta)
	if sound and is_instance_valid(_local):sound.update_listener(delta,_local.global_position)
	if warning_subtitle and not voice.playing:_clear_voice()
	glint_clock+=delta
	if glint_clock>=.18 and is_instance_valid(_local):
		glint_clock=0.
		var candidates:Array=[]
		if _cinema.is_empty():
			for id in _item_nodes:
				if _taken.has(id) or _item_nodes[id].item=="chest":continue
				var object:=get_object(id)
				if object and object.global_position.distance_squared_to(_local.global_position)<pickup_glints.DISTANCE_SQUARED:candidates.append(object)
		pickup_glints.update(candidates,_local.global_position)

func _world_state() -> void:
	set_layer_active("AREA3_WATERFALL",not _done.has("C"))
	set_layer_active("AREA4_WATERFALL",_done.has("D"))
	vines.set_lengths("flooded",_done.has("D"))
	combat.set_leapers_active(_done.has("C"))
	set_layer_active("AREA4_PLATFORMS_FLOAT",_done.has("D"))
	set_layer_active("AREA4_PLATFORMS",not _done.has("D"))
	for entry in _moving:
		var body:Node3D=entry.node
		if "Water_Platform_00" in body.name:
			if not entry.has("base"):entry.base=entry.start
			entry.start=entry.base
			if _done.has("D"):
				var raised:Transform3D=entry.base
				raised.origin.y+=9.15
				entry.start=raised
	for item in STORY.data.pickups:
		if item.item!="chest":set_object_active(item.id,not _taken.has(item.id))
	for rec in _waters:
		if _water_nodes.has(rec.id): _water_nodes[rec.id].position.y=_surface(rec)*SOURCE_SCALE

func _add_water(data:Dictionary) -> void:
	_waters.append(data)
	if not data.render:return
	var plane:=MeshInstance3D.new()
	var shape:=PlaneMesh.new()
	shape.size=Vector2(data.half[0],data.half[2])*2*SOURCE_SCALE
	shape.subdivide_width=maxi(1,roundi(shape.size.x/(data.quad*SOURCE_SCALE)))
	shape.subdivide_depth=maxi(1,roundi(shape.size.y/(data.quad*SOURCE_SCALE)))
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://campaign/ch02_data/water.gdshader")
	mat.set_shader_parameter("base_map",load("res://campaign/ch02_data/textures/water.png"))
	mat.set_shader_parameter("reflected_sky",load("res://campaign/ch02_data/textures/lvl_roastmutton_waterref_rgb.png"))
	mat.set_shader_parameter("gloss_map",load("res://campaign/ch02_data/textures/watergloss.png"))
	mat.set_shader_parameter("normal_strength",data.normal)
	mat.set_shader_parameter("opacity",Vector2(data.alpha[0],data.alpha[1])/255.0)
	mat.set_shader_parameter("tile_size",data.density*SOURCE_SCALE)
	var waves:=PackedVector4Array()
	for row in data.waves:
		waves.append(Vector4(row[0]*SOURCE_SCALE,deg_to_rad(row[1]),maxf(0.01,row[2]*SOURCE_SCALE),maxf(0.01,row[3])))
	mat.set_shader_parameter("waves",waves)
	shape.material=mat
	plane.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plane.mesh=shape
	plane.position=_v3(data.p)*SOURCE_SCALE
	plane.rotation.y=deg_to_rad(data.r[1])
	add_child(plane)
	_water_nodes[data.id]=plane

func _surface(data:Dictionary) -> float:
	var level:=0
	if (data.id=="0D8ADA4B_7B7E1001" and _done.has("C")) or (data.id=="CA3DDA90_97C3E801" and _done.has("D")):level=1
	return float(data.p[1])-float(data.half[1])+float(data.levels[level])

func water_at(p:Vector3) -> Dictionary:
	var original:=to_local(p)/SOURCE_SCALE
	for data in _waters:
		var here:Vector3=(original-_v3(data.p)).rotated(Vector3.UP,-deg_to_rad(data.r[1]))
		var h:=_v3(data.half)
		var surface:=_surface(data)
		if absf(here.x)>h.x or absf(here.z)>h.z or here.y < -h.y or original.y>surface:continue
		return {"surface":to_global(Vector3.UP*surface*SOURCE_SCALE).y,"flow":_v3(data.flow)*SOURCE_SCALE,
			"drown":bool(data.drown),"seconds":float(data.seconds)}
	return {}

func standing_on_sluice(player:CharacterBody3D) -> bool:
	var feet := player.global_position
	var point := to_local(feet)
	for deck in _sluice_decks:
		var bounds:AABB=_sluice_decks[deck]
		if not bounds.has_point(point):continue
		# Guests interpolate their bodies and have no move_and_slide contacts.
		var ray := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.27,feet-Vector3.UP*0.16,1)
		var support := get_world_3d().direct_space_state.intersect_ray(ray)
		return support.get("collider") == deck and support.normal.y > 0.65
	return false

func _in_zone(pos:Vector3, key:String) -> bool:
	var local: Vector3 = _action_zones[key] * to_local(pos)
	return absf(local.x) <= 1.0 and absf(local.y) <= 1.0 and absf(local.z) <= 1.0

func _award_loot(item: Dictionary, peer: int) -> void:
	if _taken.has(item.id) or _supply_space(item.item)==0:return
	_taken[item.id] = true
	set_object_active(item.id, false)
	if str(item.item) == "Health": combat.heal(peer, int(item.amount))
	elif str(item.item).begins_with("Courage"): _reward(int(item.amount))
	elif item.item=="Stones":
		var parent=get_parent()
		var carried:int=parent.quests.item_count("STONES") if parent.has_method("staff_is_selected") else 0
		var cap:int=parent.quests.stone_capacity() if parent.has_method("staff_is_selected") else 10
		_loot.Stones=mini(cap-carried,int(_loot.get("Stones",0))+int(item.amount))
	elif str(item.item).begins_with("Coin"): _loot["silver"] = int(_loot.get("silver", 0)) + int(item.amount)
	else: _loot[item.item] = int(_loot.get(item.item, 0)) + mini(_supply_space(item.item),int(item.amount))

func _nearby_loot(peer: int, player: Node3D) -> bool:
	var changed := false
	for item in STORY.data.pickups:
		if _taken.has(item.id) or item.item in ["chest","Burberry Leaves"]: continue
		var at := source_to_world(_v3(item.p))
		if str(item.item).begins_with("Courage") or str(item.item).begins_with("Coin"):
			pickup_flight.consider(item.id, at, peer, player.global_position, item.get("vacuum",false))
			continue
		if player.global_position.distance_to(at) > 1.65: continue
		_award_loot(item, peer)
		changed = true
	return changed

func tick_party(delta:float, members:Dictionary) -> Dictionary:
	_clock+=delta
	var expired := _update_locks(members)
	if not expired.is_empty():return {"chest_results":expired}
	if not is_instance_valid(_local) and members.has(multiplayer.get_unique_id()): set_local_player(members[multiplayer.get_unique_id()])
	if _finished:return {}
	events.inventory(_taken)
	var event:Dictionary=events.advance(delta,members,_cinema,_elapsed+delta)
	if event.get("camp",false) and _available("camp"): return _camp(members.get(event.get("peer",1)))
	if cinematic_active():
		if _cinema=="Troll intro Cin":patrol.show_camp(delta)
		_elapsed+=delta
		if _elapsed>=float(FILMS.data.scenes[_cinema].duration):return _close_film(members)
		return {}
	for peer in members: _nearby_loot(peer, members[peer])
	pickup_flight.claim()
	var arrived := pickup_flight.advance(delta, members, get_object, true)
	for id in arrived: _award_loot(_item_nodes[id], arrived[id])
	for peer in members:
		var p:Node3D=members[peer]
		if not _visit.has("return_rope") and _in_zone(p.global_position,"return_rope"):
			_visit.return_rope=true
			vines.set_lengths("return_rope",true)
		if not _done.has("A") and _in_zone(p.global_position,"start"):
			_complete("A")
			_activate("B")
			return _film("Cin01_Shelter",[],p)
		if _done.has("A") and not _done.has("C") and not _visit.has("lower") and _in_zone(p.global_position,"lower_area"):
			_visit.lower=true
			_activate("C")
			return _film("Small_Sluice",[],p)
		if _done.has("C") and not _done.has("D") and not _visit.has("raise") and _in_zone(p.global_position,"raise_area"):
			_visit.raise=true
			return _film("Large_Sluice",[],p)
		if _available("camp") and _in_zone(p.global_position,"camp"):return _camp(p)
		if not _done.has("B"):continue
		if _in_zone(p.global_position,"wallet"):return _film("Bilbo Grabs Wallet NEW",[],p)
	vines.advance_carriage(delta)
	if _done.has("B"):
		var alert:Dictionary=patrol.advance(delta,members)
		if not alert.is_empty():return alert
	return combat.advance(delta,members)

func snapshot() -> Dictionary:
	return {"done":_done.duplicate(),"active":_active.duplicate(),"taken":_taken.duplicate(),"visited":_visit.duplicate(),
		"loot":_loot.duplicate(),"flights":pickup_flight.active.duplicate(true),"film":_cinema,"film_role":_film_role,"sequence":_scene_number,"elapsed":snappedf(_elapsed,0.25),
		"locks":_public_locks(),"ropes":vines.save_riders(),"climbers":ladders.riders.duplicate(true),"carriage":snappedf(vines.carriage_time,.0333),"combat":combat.snapshot(),"events":events.snapshot(),"patrol":patrol.snapshot(),"queue":_queued.duplicate(),"finished":_finished,"after_film":_after_film_respawn.duplicate()}

func restore(data:Dictionary) -> void:
	if not data.has("done") or not data.has("active"):return
	_chest_attempts.clear()
	_guest_chests=data.get("locks",{}).duplicate(true) if not multiplayer.is_server() else {}
	var changed:bool=(_done!=data.done or _taken!=data.taken)
	_done=data.done.duplicate()
	_active=data.active.duplicate()
	_taken=data.taken.duplicate()
	_visit=data.visited.duplicate()
	vines.set_lengths("return_rope",_visit.has("return_rope"))
	_loot=data.loot.duplicate()
	pickup_flight.restore({} if multiplayer.is_server() else data.get("flights",{}), get_object)
	if _film_role!=str(data.get("film_role","")):_shown=-1
	_film_role=str(data.get("film_role",""))
	_cinema=str(data.film)
	_scene_number=int(data.sequence)
	_elapsed=float(data.elapsed)
	_queued=data.queue.duplicate()
	_finished=bool(data.finished)
	_after_film_respawn.clear()
	for key in data.get("after_film",{}):
		_after_film_respawn[int(key)]=_point("camp")
	ladders.restore(data.get("climbers",{}))
	if changed:
		_world_state()
		var instant:bool = not _received_snapshot or multiplayer.is_server() or get_parent().get("joining_snapshot") == true
		for id in _chest_motion:
			_chest_motion[id].set_open(_taken.has(id), instant)
	_received_snapshot = true
	vines.set_carriage(float(data.get("carriage",-1)))
	vines.restore_riders(data.get("ropes",{}))
	combat.restore(data.get("combat",{}))
	events.restore(data.get("events",{}))
	patrol.restore(data.get("patrol",{}))
	if not is_instance_valid(_local):
		var root:=get_tree().current_scene
		if root and root.get("players") is Dictionary: set_local_player(root.players.get(multiplayer.get_unique_id()))
	_present()

func _exit_tree() -> void:
	if director and director.is_playing(): director.stop()
	if is_instance_valid(_local_camera): _local_camera.environment=_previous_environment
	_clear_voice()


func _physics_process(delta:float) -> void:
	super(delta)
	if not cast or cinematic_active():return
	var owner:=get_parent()
	if owner and owner.get("players") is Dictionary:
		cast.look_at_party(delta,owner.players)
		if not multiplayer.is_server(): pickup_flight.advance(delta, owner.players, get_object, false)
	elif is_instance_valid(_local):cast.look_at_party(delta,{1:_local})
