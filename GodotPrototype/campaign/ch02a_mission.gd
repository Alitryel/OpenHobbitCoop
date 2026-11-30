extends "res://ch01_world.gd"
## CH02A. Both inventory pedestals and the final lock belong to the party.
const MAP := preload("res://campaign/ch02a_data/world.json")
const STORY := preload("res://campaign/ch02a_data/story.json")
const FILMS := preload("res://campaign/ch02a_data/cinemas.json")
const GUARD := "0D8AD98D_A6188400"
const DOOR_MESH := "0D8AD9CB_4258F400"
const LABELS := {"gandalf":"Поговорить с Гэндальфом","balin":"Поговорить с Балином","thorin":"Поговорить с Торином","bombur":"Поговорить с Бомбуром","gloin":"Поговорить с Глоином","lianna":"Поговорить с Лианной",
	"draught":"Поднять лекарство","key":"Поднять ключ троллей","crystal":"Поднять кристалл","path":"Вставить кристалл в подставку",
	"slides":"Вставить кристалл в подставку","door":"Отпереть вход в сокровищницу","sting":"Взять эльфийский клинок"}
var cast := preload("res://campaign/ch02a_cast.gd").new()
var traps:=preload("res://campaign/ch02a_traps.gd").new()
var treasure:=preload("res://campaign/ch02a_chests.gd").new()
var minions := preload("res://campaign/ch02a_guardian.gd").new()
var cliffs:=preload("res://campaign/ch02_climbing.gd").new()
var vines := preload("res://campaign/ch02a_ropes.gd").new()
var director := preload("res://campaign/ch02a_cinema.gd").new()
var combat := preload("res://campaign/ch02_combat.gd").new()
var events: Node
var sound:=preload("res://campaign/ch02a_sound.gd").new()
var voice:=AudioStreamPlayer.new()
var subtitle:=Label.new()
var speaker_name:Label
var flags := {}
var loot := {"courage":0,"silver":0}
var taken := {}
var _done := {}
var _active := {}
var _cinema:=""
var _elapsed:=0.
var _film_role:=""
var _local:Node3D
var _serial:=0
var _scene_number:int:
	get:return _serial
var _shown:=-1
var _guardian_hp:=2750
var _guardian_action:="idle"
var _guard_time:=0.
var _guard_victim:=0
var _guard_cooldown:=0.
var _guard_hits:=0
var guard_body:StaticBody3D
var _platforms := {}
var _platform_age := {}
var _crystal_nodes := {}
var _item_cells:={}
var _door_rest:Transform3D
var _light_clock:=0.
var _light_pool:Array[OmniLight3D]=[]
var _checkpoint:=""
var _guardian_last:=""
var _age:=0.
var _sky:Environment
var _view:Camera3D
var _previous_environment:Environment

func _ready() -> void:
	manifest=MAP.data
	for row:Dictionary in manifest.objects:
		if row.layer=="MIRK_AREA1_CC_INSTANCES":continue
		if "trap-spike" in str(row.asset):
			row=row.duplicate();row.motion="@trigger"
		_add_object(row)
	for row:Dictionary in manifest.walls:_add_barrier(row)
	events=self
	add_child(cast)
	add_child(vines)
	add_child(cliffs)
	add_child(director)
	director.hold_final_frame=true
	director.camera.far=700.
	director.cue.connect(_cue)
	director.resume_cue.connect(_cue)
	director.finished.connect(_stop_voice)
	add_child(voice)
	add_child(sound)
	var canvas:=CanvasLayer.new()
	canvas.layer=12
	add_child(canvas)
	var folio:=preload("res://campaign/interface/folio.gd")
	speaker_name=folio.speaker_label(canvas)
	canvas.add_child(subtitle)
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	subtitle.offset_left=64
	subtitle.offset_right=-64
	subtitle.offset_top=-82
	subtitle.offset_bottom=-16
	subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	subtitle.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_override("font",preload("res://campaign/interface/hobbit.fnt"))
	subtitle.add_theme_font_size_override("font_size",19)
	subtitle.add_theme_constant_override("outline_size",5)
	subtitle.visible=bool(folio.preferences().get_value("display","subtitles",true))
	speaker_name.visible=subtitle.visible
	_door_rest=get_object(DOOR_MESH).transform
	for code:String in STORY.data.platforms:
		_platforms[code]=[]
		for entry:Dictionary in _moving.duplicate():
			if entry.node.get_meta("source_guid") in STORY.data.platforms[code]:
				_platforms[code].append(entry)
				_moving.erase(entry)
		var pedestal:=get_object("CD588051_84A46000" if code=="path" else "CD588051_84A62C01")
		var visual:MeshInstance3D=pedestal.get_child(0)
		var bare:=ArrayMesh.new()
		for idx in visual.mesh.get_surface_count():
			var mat:=visual.mesh.surface_get_material(idx)
			if "holder" in mat.resource_name.to_lower():
				bare.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,visual.mesh.surface_get_arrays(idx))
				bare.surface_set_material(bare.get_surface_count()-1,mat)
		_crystal_nodes[code]={"visual":visual,"full":visual.mesh,"empty":bare}
	for id:String in STORY.data.pickups:
		var at:=_v3(STORY.data.pickups[id].p)*SOURCE_SCALE
		var cell:=Vector2i(floori(at.x/4.),floori(at.z/4.))
		if not _item_cells.has(cell):_item_cells[cell]=[]
		_item_cells[cell].append(id)
	var foes:Dictionary=STORY.data.foes.duplicate()
	foes.erase(GUARD)
	combat.setup(self,cast,foes)
	guard_body=preload("res://campaign/creature_body.gd").attach(cast.actor_by_guid(GUARD),GUARD,"BigRockBadger",2.3,17)
	minions.setup(self)
	treasure.setup(self)
	traps.setup(self)
	for r:Dictionary in STORY.data.water:_make_water(r)
	_setup_environment()
	_setup_native_sky()
	_sync_world()

func wolf_released(_id:String) -> bool: return true

func _setup_environment() -> void:
	_sky=Environment.new()
	var sky:=Sky.new()
	var material:=ProceduralSkyMaterial.new()
	material.sky_top_color=Color("7491be")
	material.sky_horizon_color=Color("d5c4a6")
	material.ground_horizon_color=Color("ad9476")
	material.ground_bottom_color=Color("615046")
	sky.sky_material=material
	_sky.sky=sky
	_sky.background_mode=Environment.BG_SKY
	_sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	_sky.ambient_light_color=Color("b6a991")
	_sky.ambient_light_energy=.78
	director.camera.environment=_sky
	for i in 6:
		var light:=OmniLight3D.new()
		light.hide()
		light.shadow_enabled=false
		add_child(light)
		_light_pool.append(light)

func _setup_native_sky() -> void:
	if not _skybox:return
	_sky_center=_v3(STORY.data.sky.center)*SOURCE_SCALE
	_sky_offset=_v3(STORY.data.sky.offset)
	_skybox.scale=Vector3.ONE*5.
	var visual:MeshInstance3D=_skybox.get_child(0)
	for i in visual.mesh.get_surface_count():
		var base:=visual.mesh.surface_get_material(i) as StandardMaterial3D
		if not base or not base.albedo_texture:continue
		var material:=ShaderMaterial.new()
		material.shader=preload("res://campaign/ch02_data/sky_backdrop.gdshader")
		material.set_shader_parameter("backdrop",base.albedo_texture)
		var file:=base.albedo_texture.resource_path.get_file().to_lower()
		material.set_shader_parameter("transparent_layer","rgba" in file)
		material.render_priority=-114 if "treeline" in file else (-115 if "sunbeam" in file else (-119 if "cloud" in file else -125))
		visual.set_surface_override_material(i,material)

func _process(delta:float) -> void:
	super(delta)
	if is_instance_valid(_local):sound.update_listener(delta,_local.global_position)
	_light_clock-=delta
	var camera:=get_viewport().get_camera_3d()
	if _light_clock>0 or not camera:return
	_light_clock=.35
	var near:=to_local(camera.global_position)
	var candidates:=[]
	for source:Dictionary in STORY.data.lights:
		var pos:=_v3(source.p)*SOURCE_SCALE
		var ds:=pos.distance_squared_to(near)
		if ds<625.:candidates.append([ds,source,pos])
	candidates.sort_custom(func(a,b):return a[0]<b[0])
	for i in _light_pool.size():
		var light:=_light_pool[i]
		light.visible=i<candidates.size()
		if not light.visible:continue
		var r:Dictionary=candidates[i][1]
		light.position=candidates[i][2]
		light.light_color=Color8(int(r.color[0]),int(r.color[1]),int(r.color[2]))
		light.omni_range=clampf(float(r.radius)*SOURCE_SCALE,1.5,19.)
		light.light_energy=clampf(float(r.energy)*.55,.06,1.4)

func _make_water(r:Dictionary) -> void:
	if not r.render:return
	var mat:=StandardMaterial3D.new()
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color=Color8(r.tint[0],r.tint[1],r.tint[2],160)
	mat.roughness=.23
	var plane:=PlaneMesh.new()
	plane.size=Vector2(r.half[0],r.half[2])*2.*SOURCE_SCALE
	plane.material=mat
	var node:=MeshInstance3D.new()
	node.mesh=plane
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position=_v3(r.p)*SOURCE_SCALE+Vector3.UP*(float(r.levels[0])-float(r.half[1]))*SOURCE_SCALE
	node.rotation.y=deg_to_rad(r.r[1])
	add_child(node)

func water_at(at:Vector3) -> Dictionary:
	var source:=to_local(at)/SOURCE_SCALE
	for r:Dictionary in STORY.data.water:
		var rel:Vector3=(source-_v3(r.p)).rotated(Vector3.UP,-deg_to_rad(r.r[1]))
		var top:=float(r.levels[0])-float(r.half[1])
		if absf(rel.x)<=r.half[0] and absf(rel.z)<=r.half[2] and rel.y>=-float(r.half[1]) and rel.y<=top:
			return {"surface":global_position.y+(float(r.p[1])+top)*SOURCE_SCALE,"drown":r.drown,"seconds":r.seconds,"flow":_v3(r.force)*SOURCE_SCALE}
	return {}

func point(key:String) -> Vector3:
	return source_to_world(_v3(STORY.data.anchors[key].p))

func spawn_point() -> Vector3:
	return source_to_world(_v3(STORY.data.spawn))+Vector3.UP*.08

func checkpoint() -> Vector3:
	return spawn_point() if _checkpoint.is_empty() else point(_checkpoint)+Vector3.UP*.13

func _set_active(key:String) -> void:
	if not _done.has(key):_active[key]=true

func _complete(key:String) -> void:
	_active.erase(key)
	_done[key]=true

func journal() -> Array:
	var rows:=[]
	for key in ["A","B","C","D"]:
		if _active.has(key) or _done.has(key):
			var row:Dictionary=STORY.data.quests[key].duplicate()
			row.status="completed" if _done.has(key) else "active"
			rows.append(row)
	return rows

func objective_text() -> String:
	if has_sting():return "Эльфийский клинок получил имя Жало."
	if flags.has("door"):return "Осмотрите клинок в сокровищнице."
	if flags.has("key"):return "Отоприте дверь пещеры ключом троллей."
	if _active.has("D"):return STORY.data.quests.D.title
	if _active.has("C"):return STORY.data.quests.C.title
	if flags.has("lianna_return") and not flags.has("path"):return "Вставьте кристалл Лианны в каменную подставку."
	if _active.has("B"):return STORY.data.quests.B.title
	return STORY.data.quests.A.title

func inventory_summary() -> String:
	var items:=PackedStringArray()
	if flags.has("draught") and not flags.has("lianna_return"):items.append("Лекарство Лианны")
	if _crystals()>0:items.append("Кристалл Короля-чародея ×%d"%_crystals())
	if flags.has("key") and not flags.has("door"):items.append("Ключ троллей")
	if has_sting():items.append("Жало")
	return ", ".join(items)

func _crystals() -> int:
	return int(flags.has("lianna_return"))+int(flags.has("crystal"))-int(flags.has("path"))-int(flags.has("slides"))

func _available(key:String) -> bool:
	if key=="gandalf" or key in ["balin","thorin","bombur"]:return true
	if key=="lianna":return not flags.has("lianna_return")
	if key=="door":return flags.has("key") and not flags.has(key)
	if key=="sting":return flags.has("door") and not flags.has(key)
	return not flags.has(key)

func nearest_action(player:Node3D) -> String:
	if cinematic_active():return "skip"
	var peer:=_peer_for(player)
	if vines.riders.has(peer):return "drop_rope"
	if cliffs.riders.has(peer):return "drop_cliff"
	var best:=""
	var limit:=2.9
	for key:String in LABELS:
		if key=="guardian" or not _available(key):continue
		var at:=point(key)
		var distance:=player.global_position.distance_to(at)
		if distance<limit:
			best=key
			limit=distance
	var chest:=treasure.nearest(player.global_position,minf(limit,2.6))
	if chest!="":return chest
	var save:=nearest_pedestal(player.global_position,minf(2.2,limit))
	if not save.is_empty():return "save_"+save
	if best!="":return best
	var rope:=vines.nearest(player.global_position)
	if not rope.is_empty():return "rope/"+rope
	var cliff:=cliffs.nearest(player.global_position)
	return "" if cliff.is_empty() else "cliff/"+cliff

func _peer_for(player:Node3D) -> int:
	return player.get_multiplayer_authority()

func hint(action:String) -> String:
	if action=="skip":return "Пропустить сцену"
	if treasure.motions.has(action):return "Взломать сундук" if int(treasure.records[action].pins)>0 else "Открыть сундук"
	if action=="drop_rope":return "Отпустить верёвку"
	if action=="drop_cliff":return "Спуститься со скалы"
	if action.begins_with("cliff/"):return "Карабкаться по скале"
	if action.begins_with("rope/"):return "Ухватиться за верёвку"
	if action.begins_with("save_"):return "Сохранить у постамента"
	if action=="lianna" and flags.has("draught"):return "Отдать Лианне лекарство"
	if action in ["slides","path"] and _crystals()<1:return "Осмотреть пустую подставку"
	return LABELS.get(action,"")

func has_sting() -> bool:return flags.has("sting")

func sting_threat_distance(_at:Vector3) -> float:return INF

func courage_points() -> int:return int(loot.courage)

func silver_pennies() -> int:return int(loot.silver)

func health_for(peer:int) -> int:return combat.health(peer)

func _reward(amount:int) -> void:loot.courage+=amount

func _peer_film(title:String,player:Node3D) -> Dictionary:
	treasure.attempts.clear()
	_cinema=title
	_elapsed=0.
	_serial+=1
	_film_role=preload("res://campaign/interface/wardrobe.gd").player_role(player)
	_present()
	return {"cinematic":title}

func cinematic_active() -> bool:return not _cinema.is_empty()

func _present() -> void:
	if not is_instance_valid(_local) or _shown==_serial:return
	_shown=_serial
	if director.is_playing():director.stop()
	if cinematic_active():
		sound.scene_start(_cinema)
		var lead:=_local
		var owner:=get_parent()
		if owner and owner.get("players") is Dictionary:lead=owner.players.get(1,_local)
		director.play({"cinema":_cinema,"speaker_role":_film_role},self,cast,lead,_elapsed)

func set_local_player(player:Node3D) -> void:
	_local=player
	var cam:=get_viewport().get_camera_3d()
	if cam and cam!=director.camera and cam!=_view:
		_view=cam
		_previous_environment=cam.environment
		cam.environment=_sky
	_present()

func _cue(key:String,offset:=0.) -> void:
	var words:Array=STORY.data.subtitles.get(key,[])
	subtitle.text=str(words[0]) if words.size()>0 else ""
	speaker_name.text=str(words[1]) if words.size()>1 else ""
	voice.stop()
	var path:="res://campaign/ch02a_data/voice/"+key+".ogg"
	if ResourceLoader.exists(path):
		voice.stream=load(path)
		if offset<voice.stream.get_length():voice.play(offset)

func _stop_voice() -> void:
	voice.stop()
	subtitle.text=""
	speaker_name.text=""

func _finish_film() -> Dictionary:
	var title:=_cinema
	_cinema=""
	_serial+=1
	_present()
	var result:={"party_notice":true}
	match title:
		"Cine01 Gandalf Intro":
			flags.gandalf=true
			_set_active("A")
		"Gandalf Main Quest":flags.gandalf_quest=true
		"Gloin":
			flags.gloin=true
			_set_active("B")
		"Cine03 Lianna Intro":
			flags.lianna=true
			if not flags.has("draught"):_set_active("C")
		"Cine04 Lianna Outro":
			flags.lianna_return=true
			_complete("D")
			_reward(100)
			result.text="Лианна подарила кристалл Короля-чародея."
		"Cine05 Naming Sting":
			flags.sting=true
			_complete("A")
			result.grant_sting=true
			result.finished=true
			result.text="Бильбо назвал эльфийский меч Жалом."
	_sync_world()
	return result

func interact(peer:int,player:Node3D,action:String) -> Dictionary:
	if cinematic_active():return _finish_film() if action=="skip" else {}
	if action=="swing":
		if point("guardian").distance_to(player.global_position)<3.4:return _strike_guard(player)
		return combat.attack(peer,player,false)
	if action=="drop_cliff":
		cliffs.release(peer)
		return {}
	if action.begins_with("cliff/"):
		cliffs.grab(action.trim_prefix("cliff/"),peer,player)
		return {}
	if action=="drop_rope":
		vines.release(peer)
		return {}
	if action.begins_with("rope/"):
		vines.grab(action.trim_prefix("rope/"),peer,player)
		return {}
	if action in ["lock_key","lock_cancel"]:
		if not valid_lock_action(peer,player,action):return {}
		var attempt:Dictionary=treasure.attempts[treasure.owned(peer)]
		return treasure.operate(peer,player,"key" if action=="lock_key" else "cancel",attempt.serial,attempt.revision,-1)
	if action!=nearest_action(player):return {}
	if treasure.motions.has(action):return treasure.open(action,peer)
	if not _available(action):return {}
	match action:
		"gandalf":return _peer_film("Gandalf Quest Reminder" if flags.has("gandalf_quest") else "Gandalf Main Quest",player)
		"balin":return _peer_film("Balin Idle",player)
		"bombur":return _peer_film("Bombur Cin",player)
		"thorin":return _peer_film("Thorin Idle",player)
		"gloin":return _peer_film("Gloin",player)
		"lianna":
			if flags.has("draught"):return _peer_film("Cine04 Lianna Outro",player)
			return _peer_film("Lianna Quest Remind" if flags.has("lianna") else "Cine03 Lianna Intro",player)
		"draught":
			_complete("C")
			_set_active("D")
		"key":_complete("B")
		"path","slides":
			if _crystals()<1:return {"text":"В углублении не хватает кристалла Короля-чародея."}
		"door":
			pass
		"sting":return _peer_film("Cine05 Naming Sting",player)
		"crystal":pass
		_:return {}
	flags[action]=true
	if action=="door":sound.effect("TROLLDOORUNLOCK")
	if action in ["key","draught","crystal"]:sound._score("MUSIC_CH02_QUESTITEMFOUND")
	if action in ["path","slides"]:sound._score("MUSIC_CH02_PUZZLESUCCESS")
	_sync_world()
	var text:String={"draught":"Бильбо нашёл лекарство для Лианны.","key":"Ключ троллей найден. Верёвка к выходу опустилась.",
		"door":"Замок открыт. В сокровищнице лежит эльфийский клинок.","path":"Кристалл привёл в движение каменную платформу.",
		"slides":"Из скалы выдвинулись ступени.","crystal":"Найден кристалл Короля-чародея."}[action]
	return {"text":text,"party_notice":true}

func _sync_world() -> void:
	for key in ["draught","key","crystal","sting"]:
		set_object_active(STORY.data.anchors[key].id,not flags.has(key))
	for code:String in _crystal_nodes:
		var item:Dictionary=_crystal_nodes[code]
		item.visual.mesh=item.full if flags.has(code) else item.empty
	for entries:Array in _platforms.values():
		for entry:Dictionary in entries:
			var id:String=entry.node.get_meta("source_guid")
			var group:="path" if id in STORY.data.platforms.path else "slides"
			if not flags.has(group):
				entry.node.transform=entry.start
	var door:=get_object(DOOR_MESH)
	door.transform=_door_rest.rotated_local(Vector3.UP,-1.47) if flags.has("door") else _door_rest
	vines.shortcut("0D8AD40D_BFB9D401",flags.has("key"))
	vines.shortcut("CD588910_EC295000",flags.has("shortcut"))
	if guard_body:
		minions.refresh()
		guard_body.collision_layer=17 if _guardian_hp>0 else 0
		cast.actor_by_guid(GUARD).visible=_guardian_hp>0 or _guardian_action=="deathfront"
		if _guardian_action!=_guardian_last:
			cast.clip(GUARD,_guardian_action,_guardian_action in ["idle","combat_idle"])
			_guardian_last=_guardian_action

func _physics_process(delta:float) -> void:
	super(delta)
	traps.sample(delta)
	for group:String in _platforms:
		if not flags.has(group):continue
		var t:=float(_platform_age.get(group,0.))+delta
		_platform_age[group]=t
		for entry:Dictionary in _platforms[group]:
			var clip:Dictionary=entry.clip
			var frame:=fposmod((t*float(entry.speed)+float(entry.offset))*30.,clip.rotations.size()-1)
			var i:=floori(frame)
			var f:=frame-i
			var q:=_quat(clip.rotations[i]).slerp(_quat(clip.rotations[i+1]),f)
			var turn:=Basis(q*entry.first_q_inverse)
			var displacement:=(_v3(clip.translations[i]).lerp(_v3(clip.translations[i+1]),f)-Vector3(entry.first_position))*(100.*SOURCE_SCALE)
			var pivot:Vector3=entry.pivot
			entry.node.transform=entry.start*Transform3D(turn,pivot+displacement-turn*pivot)

func _inside_zone(key:String,at:Vector3) -> bool:
	var r:Dictionary=STORY.data.zones[key]
	var pos:Vector3=Basis.from_euler(_v3(r.r)*PI/180.).inverse()*(to_local(at)/SOURCE_SCALE-_v3(r.p))
	return absf(pos.x)<=r.half[0] and absf(pos.y)<=r.half[1] and absf(pos.z)<=r.half[2]

func _proximity_loot(peer:int,player:Node3D) -> void:
	var at:=to_local(player.global_position)
	var base:=Vector2i(floori(at.x/4),floori(at.z/4))
	for dx in range(-1,2):
		for dz in range(-1,2):
			for id:String in _item_cells.get(base+Vector2i(dx,dz),[]):
				if taken.has(id):continue
				var row:Dictionary=STORY.data.pickups[id]
				if (at+Vector3.UP*.55).distance_squared_to(_v3(row.p)*SOURCE_SCALE)>1.2*1.2:continue
				if str(row.type).begins_with("Courage"):_reward(str(row.type).trim_prefix("Courage").to_int())
				elif row.type in ["Coin","CoinBag5"]:loot.silver+=5 if row.type=="CoinBag5" else 1
				elif row.type=="Stones":
					var game:=get_parent()
					var cap:int=game.ranged.bag_capacity()
					var amount:=mini(cap-supply_count("Stones"),int(row.amount))
					if amount<=0:continue
					game.quests._give("STONES",amount)
					game._share_story()
				elif row.type=="Health":
					if combat.health(peer)>=combat.capacity:continue
					combat.heal(peer,1)
				elif row.type=="Bilbo_Staff_Swing2":
					get_parent().quests._give("BILBO_STAFF_SWING2",1)
					get_parent()._share_story()
					if not cinematic_active():_peer_film("Balin Scroll Info",player)
				else:continue
				taken[id]=true
				set_object_active(id,false)

func tick_party(delta:float,members:Dictionary) -> Dictionary:
	_age+=delta
	if not is_instance_valid(_local) and members.has(multiplayer.get_unique_id()):set_local_player(members[multiplayer.get_unique_id()])
	if cinematic_active():
		_elapsed+=delta
		if _elapsed>=float(FILMS.data.scenes[_cinema].duration):return _finish_film()
		return {}
	if not flags.has("gandalf") and not members.is_empty():return _peer_film("Cine01 Gandalf Intro",members.values()[0])
	for peer:int in members:
		var player:Node3D=members[peer]
		_proximity_loot(peer,player)
		if not flags.has("lianna") and _inside_zone("Lianna Convo TrigVol",player.global_position):return _peer_film("Cine03 Lianna Intro",player)
		if not flags.has("shortcut") and _inside_zone("Vine Lower Trigger 001",player.global_position):
			flags.shortcut=true
			_sync_world()
	var hazard:=traps.update(delta,members)
	if not hazard.is_empty():return hazard
	var lock_events:=treasure.update(members)
	if not lock_events.is_empty():return {"chest_results":lock_events}
	var minion_event:=minions.advance(delta,members)
	if not minion_event.is_empty():return minion_event
	var guard_event:=_guardian_advance(delta,members)
	if not guard_event.is_empty():return guard_event
	return combat.advance(delta,members)

func _guardian_advance(delta:float,members:Dictionary) -> Dictionary:
	_guard_time=maxf(0.,_guard_time-delta)
	_guard_cooldown=maxf(0.,_guard_cooldown-delta)
	var mark:Node3D=cast.actor_by_guid(GUARD)
	if _guardian_hp<=0:
		if _guard_time<=0 and _guardian_action=="deathfront":
			_guardian_action=""
			_sync_world()
		return {}
	if _guard_time>0:return {}
	if _guard_victim!=0:
		var target:int=_guard_victim
		_guard_victim=0
		if members.has(target) and mark.global_position.distance_to(members[target].global_position)<3.3:
			combat.damage(target,1)
			if combat.health(target)<=0:
				combat.vitals[target]=combat.capacity
				return {"respawn":{target:checkpoint()}}
	if not flags.has("lianna") or _guard_cooldown>0 or minions.exposed>0:return {}
	var nearest:=7.
	var victim:=0
	for id:int in members:
		var dist:=mark.global_position.distance_to(members[id].global_position)
		if dist<nearest:nearest=dist;victim=id
	if victim==0:return {}
	var dir:Vector3=members[victim].global_position-mark.global_position
	mark.rotation.y=rotate_toward(mark.rotation.y,atan2(-dir.x,-dir.z),delta*1.75)
	if nearest<3.2:
		_guardian_action="stand_attack"
		cast.clip(GUARD,_guardian_action,false)
		_guard_victim=victim
		_guard_time=.56
		_guard_cooldown=2.25
	return {}

func _strike_guard(player:Node3D,reach:=3.5) -> Dictionary:
	if _guardian_hp<=0 or not flags.has("lianna"):return {}
	var mark:Node3D=cast.actor_by_guid(GUARD)
	var delta:=player.global_position-mark.global_position
	if delta.length()>reach:return {}
	var before:=_guardian_hp
	var vulnerable:=minions.exposed>0 and reach<5.
	if vulnerable:
		minions.close_opening(true)
		_guard_hits+=1
		_guardian_hp=maxi(0,2750-1000*_guard_hits)
		_guardian_action="standing_NormalFlinch" if _guardian_hp>0 else "deathfront"
		_guard_time=1.1 if _guardian_hp>0 else 2.5
		_guard_victim=0
		if _guardian_hp==0:_reward(int(STORY.data.foes[GUARD].courage))
	else:
		_guardian_action="standing_ArmorFlinch"
		_guard_time=.4
	_guardian_last=""
	_sync_world()
	return {"hit_id":GUARD,"previous_hp":before,"text":"Панцирь защищает стража. Сначала одолейте приспешника." if not vulnerable else "Удар в незащищённый живот стража."}

func combat_target_ids() -> Array:
	var result:=combat.enemies.keys()
	if _guardian_hp>0:result.append(GUARD)
	if minions.active()!="":result.append(minions.active())
	return result

func stone_targets() -> Dictionary:
	var result:={}
	for id in combat_target_ids():
		var status:=enemy_status(id)
		if status.is_empty() or status.hp<=0 or not status.body.visible or status.body.collision_layer==0:continue
		if id==GUARD and not flags.has("lianna"):continue
		var body:StaticBody3D=status.body
		var shape:CollisionShape3D=body.get_child(0)
		result[id]={"at":shape.global_position,"r":maxf(.4,shape.shape.radius),"body":body}
	return result

func supply_count(kind:String) -> int:
	return get_parent().quests.item_count(kind.to_upper())

func drink_supply(peer:int,action:String) -> Dictionary:
	var potion:=action=="drink_health"
	var item:="HEALTH POTION" if potion else "WATER OF VIGOR"
	if supply_count(item)<=0:return {"text":"В аптечке нет этого зелья."}
	if potion and combat.health(peer)>=combat.capacity:return {"text":"Здоровье уже полное."}
	get_parent().quests._give(item,-1)
	if potion:combat.heal(peer,6)
	else:combat.drink_vigour(peer)
	return {"used":true,"shared_supply":true,"text":"Выпито лечебное зелье." if potion else "Живая вода восстановила здоровье и защитила от урона."}

func spend_stone() -> bool:
	if supply_count("Stones")<=0:return false
	get_parent().quests._give("STONES",-1)
	return true

func stone_contact(player:Node3D,id:String) -> Dictionary:
	if id==minions.active():return minions.hit(id,24)
	if id==GUARD:
		if player.global_position.distance_to(point("guardian"))>26.:return {}
		return _strike_guard(player,26.)
	if combat.enemies.has(id):return combat.hit(id,24,true)
	return {}

func enemy_status(id:String) -> Dictionary:
	if minions.hp.has(id):return {"body":minions.bodies[id],"hp":minions.hp[id],"maximum":int(minions.rows[minions.index].hp) if minions.index<minions.rows.size() else 30}
	if id==GUARD:return {"body":guard_body,"hp":_guardian_hp,"maximum":2750}
	if combat.enemies.has(id):return {"body":combat.bodies[id],"hp":int(combat.enemies[id].hp),"maximum":int(combat.records[id].hp)}
	return {}

func ground_melee_hit(_peer:int,player:Node3D,id:String) -> Dictionary:
	if id==minions.active() and combat._can_reach(cast.actor_by_guid(id),player):return minions.hit(id,15)
	if id==GUARD:return _strike_guard(player)
	if combat.enemies.has(id) and combat._can_reach(cast.actor_by_guid(id),player):return combat.hit(id,15,false)
	return {}

func _owned_chest(peer:int)->String:return treasure.owned(peer)

func lock_view(peer:int)->Dictionary:return treasure.view(peer)

func valid_lock_action(peer:int,player:Node3D,action:String)->bool:return treasure.valid(peer,player,action)

func operate_lock(peer:int,player:Node3D,cmd:String,serial:int,revision:int,age:int)->Dictionary:
	return treasure.operate(peer,player,cmd,serial,revision,age)

func release_member(peer:int) -> void:
	treasure.attempts.erase(treasure.owned(peer))
	vines.release(peer)
	cliffs.release(peer)

func advance_member(peer:int,player:Node3D,delta:float) -> bool:
	if cliffs.riders.has(peer):return cliffs.advance(peer,player,delta)
	if not vines.riders.has(peer):vines.catch_jump(peer,player)
	return vines.advance(peer,player,delta)

func snapshot() -> Dictionary:
	return {"flags":flags.duplicate(),"done":_done.duplicate(),"active":_active.duplicate(),"taken":taken.duplicate(),"loot":loot.duplicate(),
		"film":_cinema,"film_role":_film_role,"sequence":_serial,"elapsed":snappedf(_elapsed,.1),"ropes":vines.save_riders(),"combat":combat.snapshot(),
		"traps":traps.state(),"treasure":treasure.state(),"minions":minions.state(),"climbers":cliffs.frame(),"platform_age":_platform_age.duplicate(),"guard":[_guardian_hp,_guard_hits,_guardian_action,snappedf(_guard_time,.1),_guard_victim,snappedf(_guard_cooldown,.1),snappedf(cast.actor_by_guid(GUARD).rotation.y,.02)],
		"finished":has_sting(),"checkpoint":_checkpoint,"clock":snappedf(_animation_seconds,.25)}

func restore(data:Dictionary) -> void:
	if not data.has("flags"):return
	var changed:bool=flags!=data.flags
	flags=data.flags.duplicate()
	_done=data.get("done",{}).duplicate()
	_active=data.get("active",{"A":true}).duplicate()
	loot=data.get("loot",{"courage":0,"silver":0}).duplicate()
	var new_taken:Dictionary=data.get("taken",{})
	if new_taken!=taken:
		for id:String in taken:
			if not new_taken.has(id):set_object_active(id,true)
		for id:String in new_taken:
			if not taken.has(id):set_object_active(id,false)
		taken=new_taken.duplicate()
	_cinema=str(data.get("film",""))
	_film_role=str(data.get("film_role",""))
	_serial=int(data.get("sequence",0))
	_elapsed=float(data.get("elapsed",0.))
	_checkpoint=str(data.get("checkpoint",""))
	var target_clock:=float(data.get("clock",0.))
	if absf(_animation_seconds-target_clock)>.3:set_animation_time(target_clock)
	for group:String in _platforms:
		var time:=float(data.get("platform_age",{}).get(group,0.))
		if not flags.has(group) or absf(float(_platform_age.get(group,0.))-time)>.2:_platform_age[group]=time
	var guard:Array=data.get("guard",[])
	if guard.size()==7:
		changed=changed or int(guard[0])!=_guardian_hp or str(guard[2])!=_guardian_action
		_guardian_hp=guard[0]
		_guard_hits=guard[1]
		_guardian_action=guard[2]
		_guard_time=guard[3]
		_guard_victim=guard[4]
		_guard_cooldown=guard[5]
		cast.actor_by_guid(GUARD).rotation.y=float(guard[6])
	if changed:_sync_world()
	combat.restore(data.get("combat",{}))
	traps.restore(data.get("traps",{}))
	treasure.restore(data.get("treasure",{}))
	cliffs.apply_frame(data.get("climbers",{}))
	minions.restore(data.get("minions",{}))
	vines.restore_riders(data.get("ropes",{}))
	_present()

func _exit_tree() -> void:
	if director and director.is_playing():director.stop()
	if is_instance_valid(_view):_view.environment=_previous_environment
	events=null
