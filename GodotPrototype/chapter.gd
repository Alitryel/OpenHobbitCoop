extends "res://main.gd"

const ChapterPlayer = preload("res://chapter_player.gd")
var shire_lighting := preload("res://ch01_world/lighting.gd").new()

const ChapterHUD = preload("res://chapter_hud.gd")
const SpokenCue := preload("res://campaign/interface/spoken_cue.gd")
var _feedback_voice := ""
const EXTERIOR_OFFSET := Vector3(1600, 0, 0)
const SAVE_PATH := preload("res://campaign/interface/entry.gd").SAVE_PATH
const INDOORS := "bag_end"
const OUTDOORS := "hobbiton"

const OPENING := preload("res://ch01_actors/opening.json")
const BAG_END_FACES := preload("res://ch01_actors/bag_end_faces.json")
const VoicePose := preload("res://original_voice_pose.gd")
var _dialogue_faces := {"bilbo": VoicePose.new(), "gandalf": VoicePose.new()}
const OPENING_CAMERAS := preload("res://legacy_import/CH01_CAMERA_PATH.json")
const ROOM_OFFSET := Vector3(3.79,29.22,24.32)
var save_path := SAVE_PATH
var session_port := PORT
var world
var ropes
var side_cinema
var cinema_party:=preload("res://chapter_cinema_party.gd").new()
var chest_motion
var climbing
var ambience
var effects
var delivery := preload("res://ch01_delivery.gd").new()
var lockpick := preload("res://campaign/lockpick/screen.gd").new()
var satchel:=preload("res://campaign/interface/satchel.gd").new()
var pony := preload("res://ch01_pony.gd").new()
var pebbles := preload("res://ch01_pebbles.gd").new()
var golf := preload("res://ch01_golf.gd").new()
var pickup_glints := preload("res://chapter_pickup_glints.gd").new()
var home_reading:=preload("res://ch01_home_reading.gd").new()
var post := preload("res://ch01_post.gd").new()
var field_album := preload("res://ch01_field_album.gd").new()
var orchard := preload("res://ch01_orchard.gd").new()
var actors
var quests
var hud: CanvasLayer
var voice := AudioStreamPlayer.new()
var local_audio := DisplayServer.get_name() != "headless"
var closing := false
var zones := {}
var outdoor_targets := {}
var indoor_visuals := {}
var treasure_pickups := preload("res://chapter_treasure_pickup.gd").new()
var pickup_flight := preload("res://chapter_pickup_flight.gd").new()
var _creaks := {}
var _last_creak := {}
var _last_grounded := {}
var target_positions := {}
var target_cells := {}
var nearest := ""
var location_text := ""
var feedback := ""
var feedback_time := 0.0
var dialogue_lines: Array = []
var dialogue_voices: Array = []
var dialogue_at := 0
var dialogue_time := 0.0
var tick_clock := 0.0
var hint_clock := 0.0
var connecting := false
var load_in_progress := false
var intro_cue := -1
var _bag_scene_cast := {}
var _bilbo_opening_voice := AudioStreamPlayer.new()
var _last_actor_cue := {"gandalf": -1, "bilbo": -1}
var subtitles: Dictionary
var actor_motion := {}
var staff_selection := {}
var ranged := preload("res://chapter_ranged.gd").new()
var wizard_motion
var conversation_camera: Camera3D
var conversation_peer := 1
# Bottom centre of the original Gandolf_Start_POP volume, in source coordinates.
const GANDALF_LISTENER_MARK := Vector3(74.404976,-1696.656616,-317.154175)
var level_time := 0.0
var trigger_clock := 0.0
var checkpoints := {}
var water_physics := preload("res://chapter_water.gd").new()
var water_wakes := preload("res://ch01_water_wakes.gd").new()
var saved_pedestal := ""
var holman_activity := preload("res://ch01_guard_activity.gd").new()
var stealth_recovery:=preload("res://chapter_stealth_recovery.gd").new()
var action_until := {}
var pushing := {}
var outdoor_characters: Array[String] = []
var finale
var finale_role:="bilbo"
var finale_started := -1.0
var leave_reason := "Соединение с ведущим прервано"


func _ready() -> void:
	var mounting:=get_tree().root.has_meta("campaign_entry")
	if mounting:process_mode=Node.PROCESS_MODE_DISABLED
	# Chapter membership, quest events and transforms all travel through the host.
	(multiplayer as SceneMultiplayer).server_relay = false
	await _build_world()
	if mounting:await get_tree().process_frame
	_build_ui()
	if mounting:await get_tree().process_frame
	holman_activity.name = "HolmanActivity"
	add_child(holman_activity)
	treasure_pickups.name = "TreasurePickups"
	add_child(treasure_pickups)
	ranged.name="Ranged"
	add_child(ranged)
	var party_call := preload("res://chapter_party_call.gd").new()
	party_call.name = "PartyCall"
	add_child(party_call)
	cinema_party.name="CinemaParty"
	add_child(cinema_party)
	add_child(voice)
	add_to_group("spoken_language_observers")
	add_child(_bilbo_opening_voice)
	add_child(preload("res://ch01_talk_marker.gd").new())
	var timing := RegEx.new()
	timing.compile("<[0-9.]+>")
	for id in quests.CATALOG.data.subtitles:
		subtitles[id] = timing.sub(quests.CATALOG.data.subtitles[id][0], "", true).replace("  ", " ").strip_edges()
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_lost_connection)
	multiplayer.server_disconnected.connect(_lost_connection)
	multiplayer.peer_disconnected.connect(_peer_left)
	_spawn_member(1, _bag_end_spawn, INDOORS)
	shire_lighting.use(true)
	_begin_intro_sequence.call_deferred()
	if get_tree().has_meta("chapter_notice"):
		_notice(str(get_tree().get_meta("chapter_notice")))
		get_tree().remove_meta("chapter_notice")

func _close_chapter() -> void:
	closing = true
	set_process(false)
	set_physics_process(false)
	if is_instance_valid(ambience):ambience.set_process(false)
	for type_name in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for player in find_children("*",type_name,true,false):
			player.stop()
			player.stream = null
	# Give the mixer time to release the active Ogg playbacks before teardown.
	await get_tree().create_timer(0.24).timeout
	get_tree().quit()

func _build_world() -> void:
	var mounting:=get_tree().root.has_meta("campaign_entry")
	_build_lighting()
	_load_bag_end_interior()
	if mounting:await get_tree().process_frame
	add_child(shire_lighting)
	shire_lighting.setup(self)
	chest_motion = preload("res://opening_chest.gd").new()
	chest_motion.setup(_chest,_staff)
	for child in get_children():
		if child is Label3D: child.hide()
	_conversation_line_duration = 3.05
	var loader=get_tree().root.get_node_or_null("ExpeditionTravel")
	if loader and is_instance_valid(loader.prepared_world):
		world=loader.prepared_world
		actors=loader.prepared_actors
		loader.prepared_world=null
		loader.prepared_actors=null
		world.reparent(self,false)
		world.position=EXTERIOR_OFFSET
		world.process_mode=Node.PROCESS_MODE_INHERIT
		world.show()
	else:
		world = load("res://ch01_world.gd").new()
		world.name = "HobbitonExterior"
		world.position = EXTERIOR_OFFSET
		add_child(world)
		actors = load("res://ch01_actors.gd").new()
		actors.name = "Inhabitants"
		world.add_child(actors)
	if mounting:await get_tree().process_frame
	water_wakes.setup(self)
	ropes = preload("res://ch01_ropes.gd").new()
	world.add_child(ropes)
	climbing = preload("res://ch01_climbing.gd").new()
	world.add_child(climbing)
	ambience = preload("res://ch01_ambience.gd").new()
	add_child(ambience)
	ambience.setup(world)
	if local_audio: ambience.set_zone(false)
	side_cinema = preload("res://ch01_side_cinema.gd").new()
	world.add_child(side_cinema)
	side_cinema.cue.connect(_side_cue)
	side_cinema.resume_cue.connect(_side_cue)
	side_cinema.finished.connect(_side_finished)
	quests = load("res://ch01_quests.gd").new()
	add_child(quests)
	quests.bind_actors(world,actors)
	effects = preload("res://ch01_effects.gd").new()
	world.add_child(effects)
	orchard.setup(world,self)
	delivery.setup(world,self)
	field_album.setup(world,self)
	pebbles.setup(world,self)
	golf.setup(world,self)
	pony.setup(world,self)
	post.setup(world,self)
	for target in quests.targets():
		outdoor_targets[str(target.id)] = target
		if target.kind == "npc": outdoor_characters.append(str(target.id))
	_refresh_targets()

func _build_ui() -> void:
	hud = ChapterHUD.new()
	hud.name="ChapterHUD"
	add_child(hud)
	lockpick.setup(self)
	home_reading.setup(self)
	satchel.setup(self)
	_objective = hud.objective
	_status = hud.hint
	_mode_label = hud.place
	_dialogue_label = hud.speech
	hud.host_requested.connect(_host_game)
	hud.join_requested.connect(_join_game)
	hud.closed.connect(_close_menu)
	hud.leave_requested.connect(_leave_session)
	_update_location()

func _notice(message: String) -> void:
	_feedback_voice=""
	feedback = message
	feedback_time = clampf(1.6 + message.length()/16.,4.,10.)
	_status.text = message

func _show_dialogue(message: String, id := "") -> void:
	hud.show_line(message,id)

func _hide_dialogue() -> void:
	hud.clear_line()

func _update_location() -> void:
	location_text = "Бэг-Энд" if _in_bag_end else "Хоббитон"
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		location_text += "   ·   " + ("Хост" if multiplayer.is_server() else "Совместная игра") + "   ·   %d/4" % players.size()
	_mode_label.text = location_text

func _process(delta: float) -> void:
	level_time += delta
	actors.set_world_time(level_time,holman_activity.phase,holman_activity.asleep)
	if finale_started >= 0.0:
		if finale:
			var elapsed := level_time - finale_started
			if elapsed < finale.duration(): finale.seek_time(elapsed)
			elif multiplayer.is_server(): _end_finale()
		return
	if _intro_active:
		super(delta)
		if _intro_active:
			_play_intro_cue()
	elif _conversation_active:
		super(delta)
	elif not dialogue_lines.is_empty() and not cinema_party.side_active(multiplayer.get_unique_id()):
		dialogue_time -= delta
		if dialogue_time <= 0:
			_next_line()
	if connecting or not players.has(multiplayer.get_unique_id()):
		return
	if not _intro_active and not _conversation_active: _face_nearby_listener(delta)
	feedback_time -= delta
	hint_clock += delta
	if hint_clock >= 0.13:
		hint_clock = 0.0
		if actors.has_method("set_observers"):
			var observers := []
			for peer in players:
				if zones.get(peer) == OUTDOORS: observers.append(players[peer])
			actors.set_observers(observers)
		_update_npc_positions()
		ambience.update_listener(players[multiplayer.get_unique_id()].global_position)
		_update_pickup_glints(multiplayer.get_unique_id())
		nearest = _nearest_action(multiplayer.get_unique_id())
		if feedback_time <= 0:
			_status.text = _action_hint(nearest)
		if not _in_bag_end:
			_update_zone_objective()
	_update_motion()

func _begin_intro_sequence() -> void:
	if connecting or _intro_active or not players.has(1):
		return
	players[1].rotation.y = 0.0
	super()
	intro_cue = -1
	_last_actor_cue = {"gandalf": -1, "bilbo": -1}
	voice.stop()
	_bilbo_opening_voice.stop()
	_hide_dialogue()
	hud.set_cinematic(true)
	_stage_bag_cast(1)
	_update_location()

func _stage_bag_actor(player, actor_id: int, lead: int) -> void:
	if lead == 0:
		_bag_scene_cast.erase(actor_id)
	else:
		_bag_scene_cast[actor_id] = true
	player.set_controls_enabled(lead == 0)
	player.get_node("BilboOriginalMesh").visible = lead == 0 or actor_id == lead
	player._label.visible = lead == 0 and not player.is_multiplayer_authority()

func _stage_bag_cast(lead: int) -> void:
	# A load can move the cast outside before the guest receives the end of the scene.
	for id in players:
		if (_bag_scene_cast.has(id) if lead == 0 else zones.get(id) == INDOORS):
			_stage_bag_actor(players[id], id, lead)

func _update_intro_sequence(delta: float) -> void:
	_intro_total_elapsed = minf(_intro_total_elapsed + delta, _intro_source_duration)
	if _intro_total_elapsed >= _intro_source_duration - 0.00001:
		if multiplayer.is_server():
			_finish_intro_sequence()
			for peer in _connected_guests():
				if zones.get(peer)==INDOORS:show_journal_lesson.rpc_id(peer)
			show_journal_lesson()
		return
	_update_intro_gandalf(delta)
	_update_intro_bilbo_root()
	_update_intro_camera()

@rpc("authority","reliable")
func show_journal_lesson() -> void:
	var id:=multiplayer.get_unique_id()
	if not players.has(id) or zones.get(id)!=INDOORS or hud.journal_lesson.visible:return
	players[id].menu_open=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	hud.journal_lesson.popup_centered(Vector2i(540,245))
	hud.journal_lesson.get_ok_button().grab_focus()

func _opening_rotation(values: Array, offset: int) -> Quaternion:
	return Quaternion(values[offset], values[offset + 1], values[offset + 2], values[offset + 3]).normalized()

func _opening_actor(actor: Node3D, visual: Node3D, keys: Array, seconds: float) -> void:
	var frame := clampf(seconds * 30.0, 0, mini(OPENING.data.bilbo.size() - 1, keys.size() - 1))
	var i := floori(frame)
	var a: Array = keys[i]
	var b: Array = keys[mini(i + 1, keys.size() - 1)]
	actor.global_position = ROOM_OFFSET + Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),frame-i)
	var rotation_now := _opening_rotation(a,3).slerp(_opening_rotation(b,3),frame-i)
	visual.quaternion = rotation_now * _opening_rotation(keys[0],3).inverse()

func _update_intro_bilbo_root() -> void:
	if _intro_active and players.has(1):
		_opening_actor(players[1], players[1].get_node("BilboOriginalMesh"), OPENING.data.bilbo, _intro_total_elapsed)

func _update_intro_gandalf(_delta: float) -> void:
	if not _gandalf: return
	if _intro_active:
		_opening_actor(_gandalf, _gandalf, OPENING.data.gandalf, _intro_total_elapsed)
	else:
		var source: Dictionary = _opening_source.scene.gandalf
		var pos: Array = source.position
		_gandalf.global_position = ROOM_OFFSET + Vector3(pos[0],pos[1],pos[2]) * 0.017
		_gandalf.rotation_degrees = Vector3(0,source.rotation[1] + 180.0,0)
	if _gandalf_area: _gandalf_area.global_position = _gandalf.global_position + Vector3.UP

func _face_nearby_listener(delta: float) -> void:
	var target_yaw := deg_to_rad(float(_opening_source.scene.gandalf.rotation[1]) + 180.0)
	var nearest_sq := 3.1 * 3.1
	for peer in players:
		if zones.get(peer) != INDOORS: continue
		var offset: Vector3 = players[peer].global_position - _gandalf.global_position
		var distance_sq := offset.length_squared()
		if distance_sq >= nearest_sq or Vector2(offset.x,offset.z).length_squared() < 0.01: continue
		nearest_sq = distance_sq
		target_yaw = atan2(-offset.x,-offset.z)
	_gandalf.rotation.y = rotate_toward(_gandalf.rotation.y,target_yaw,delta * 3.5)

func _update_intro_camera() -> void:
	if not _intro_camera or _intro_camera_path.is_empty(): return
	# Interpolate=0 on the authored 30 Hz path. It contains seven hard cuts.
	var i := clampi(floori(_intro_total_elapsed * 30.0 + 0.00001), 0, _intro_camera_path.size() - 1)
	var key: Dictionary = _intro_camera_path[i]
	var pos: Array = key.position
	_intro_camera.position = Vector3(pos[0], pos[1], pos[2])
	_intro_camera.quaternion = _opening_rotation(key.quaternion, 0) * Quaternion(Vector3.UP, PI)
	_intro_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_intro_camera.fov = 72
	_intro_camera.far = 55
	_intro_camera.near = 0.035

func _play_intro_cue() -> void:
	var cues: Array = OPENING.data.voices
	var frame := floori(_intro_total_elapsed * 30.0 + 0.00001)
	var latest := -1
	var actors_now := {"bilbo": -1, "gandalf": -1}
	for i in cues.size():
		if int(cues[i].frame) > frame: break
		latest = i
		actors_now[cues[i].actor] = i
	for actor in actors_now:
		var i: int = actors_now[actor]
		if _last_actor_cue[actor] == i: continue
		_last_actor_cue[actor] = i
		var speaker := _bilbo_opening_voice if actor == "bilbo" else voice
		speaker.stop()
		if i >= 0:
			_play_line_on(speaker, cues[i].id, maxf(0.0, _intro_total_elapsed - float(cues[i].frame) / 30.0))
	if latest == intro_cue: return
	intro_cue = latest
	if latest < 0:
		_hide_dialogue()
		return
	var cue: Dictionary = cues[latest]
	_show_dialogue(("Бильбо: " if cue.actor == "bilbo" else "Гэндальф: ") + str(subtitles.get(cue.id, "")),cue.id)

func _finish_intro_sequence() -> void:
	if players.has(1):
		players[1].get_node("BilboOriginalMesh").quaternion = Quaternion.IDENTITY
	super()
	if zones.get(1) == INDOORS:
		_place_gandalf_listener(1)
	_stage_bag_cast(0)
	voice.stop()
	_bilbo_opening_voice.stop()
	hud.set_cinematic(false)
	ambience.finish_opening()
	var local: Node = players.get(multiplayer.get_unique_id())
	if local and local._camera:
		local._camera.current = true
	_objective.text = "Найдите посох в сундуке"
	if multiplayer.is_server():
		_share_story()

func _start_gandalf_conversation() -> void:
	if _conversation_active: return
	_conversation_active = true
	_conversation_elapsed = 0.0
	_conversation_index = 0
	var scene: Dictionary = _opening_source.cinematics.gandalf_inn if _staff_taken else _opening_source.cinematics.gandalf_stick
	var sample := str(scene.dialogue_sample).to_upper()
	_conversation_lines = ["Гэндальф: " + str(subtitles.get(sample,""))]
	var viewing:bool=zones.get(multiplayer.get_unique_id())==INDOORS
	var path := "res://ch01_voice/"+sample+".ogg"
	_conversation_line_duration=maxf(float(scene.duration),LanguageSettings.shared_voice_duration(path))
	if viewing: _play_voice(sample)
	_place_gandalf_listener(conversation_peer)
	_gandalf.rotation.y = deg_to_rad(float(_opening_source.scene.gandalf.rotation[1]) + 180.0)
	_stage_bag_cast(conversation_peer)
	if not viewing:return
	_show_dialogue(_conversation_lines[0],sample)
	hud.set_cinematic(true)
	conversation_camera = Camera3D.new()
	conversation_camera.near = 0.035
	conversation_camera.far = 55
	conversation_camera.keep_aspect = Camera3D.KEEP_WIDTH
	conversation_camera.fov = 72
	add_child(conversation_camera)
	_sample_conversation_camera()
	conversation_camera.make_current()

func _place_gandalf_listener(peer: int) -> Vector3:
	var mark := ROOM_OFFSET + GANDALF_LISTENER_MARK * 0.017
	var listener: Node = players.get(peer)
	if listener:
		listener.global_position = mark
		var toward: Vector3 = (_gandalf.global_position - mark).slide(Vector3.UP)
		listener.rotation.y = atan2(-toward.x, -toward.z)
		listener.snapshot_yaw = listener.rotation.y
		if listener.is_multiplayer_authority(): listener.align_follow_camera(listener.rotation.y)
		listener.snapshot_position = mark
		listener.velocity = Vector3.ZERO
		listener.sampled_speed = 0.0
		listener.grounded = true
	return mark

func _sample_conversation_camera() -> void:
	var path: Array = OPENING_CAMERAS.data.camera_paths["CA3DDE51_209DB400"].keyframes
	var at := minf(_conversation_elapsed * 30.0, path.size() - 1)
	var i := floori(at)
	var a: Dictionary = path[i]
	var b: Dictionary = path[mini(i+1,path.size()-1)]
	var from: Array = a.position
	var to: Array = b.position
	conversation_camera.position = Vector3(from[0],from[1],from[2]).lerp(Vector3(to[0],to[1],to[2]),at-i)
	conversation_camera.quaternion = _opening_rotation(a.quaternion,0).slerp(_opening_rotation(b.quaternion,0),at-i) * Quaternion(Vector3.UP,PI)

func _update_conversation(delta: float) -> void:
	_conversation_elapsed += delta
	if _conversation_elapsed >= _conversation_line_duration:
		_conversation_elapsed = _conversation_line_duration
		if multiplayer.is_server(): _end_gandalf_take()
	elif conversation_camera:
		_sample_conversation_camera()

func _finish_conversation() -> void:
	_end_gandalf_take()

func _end_gandalf_take() -> void:
	_conversation_active = false
	_gandalf_talked = _staff_taken
	if conversation_camera:
		voice.stop()
		_hide_dialogue()
		conversation_camera.queue_free()
		conversation_camera = null
		hud.set_cinematic(false)
		var local: Node = players.get(multiplayer.get_unique_id())
		if local and local._camera: local._camera.make_current()
	_stage_bag_cast(0)
	quests.sync_opening(_staff_taken, _gandalf_talked)
	_share_story()
	_update_zone_objective()

func _ambient_caption(key: String) -> String:
	var body := LanguageSettings.subtitle(str(subtitles[key]),key)
	if body.is_empty():return ""
	return LanguageSettings.speaker(str(quests.CATALOG.data.subtitles[key][1]))+": "+body

func refresh_spoken_language() -> void:
	var front_id := str(voice.get_meta("dialogue_id",""))
	var active:bool = not front_id.is_empty() and (_intro_active or _conversation_active or hud._source_cue==front_id or _feedback_voice==front_id)
	_switch_chapter_voice(voice,active)
	_switch_chapter_voice(_bilbo_opening_voice,_intro_active)
	if feedback_time>0.0 and not _feedback_voice.is_empty():
		feedback=_ambient_caption(_feedback_voice)
		_status.text=feedback

func _switch_chapter_voice(player:AudioStreamPlayer, active:bool) -> void:
	var offset:=maxf(0.0,level_time-float(player.get_meta("dialogue_start",level_time))) if active and local_audio else -1.0
	SpokenCue.switch_track(player,offset)

func _play_voice(id: String, offset := 0.0) -> float:
	return _play_line_on(voice, id, offset)

func _play_line_on(speaker: AudioStreamPlayer, id: String, offset: float) -> float:
	speaker.stop()
	if not id.is_valid_identifier():
		return 0.0
	var path := LanguageSettings.voice_path("res://ch01_voice/" + id.to_upper() + ".ogg")
	if not ResourceLoader.exists(path):
		return 0.0
	speaker.set_meta("dialogue_id",id.to_upper())
	speaker.set_meta("dialogue_start",level_time-offset)
	speaker.stream = load(path)
	if local_audio and offset < speaker.stream.get_length():
		speaker.play(offset)
	return speaker.stream.get_length()

func _next_line() -> void:
	voice.stop()
	if dialogue_at >= dialogue_lines.size():
		dialogue_lines.clear()
		actors.focus_conversation("",null)
		_hide_dialogue()
		return
	var line := str(dialogue_lines[dialogue_at])
	var id := str(dialogue_voices[dialogue_at]) if dialogue_at < dialogue_voices.size() else ""
	_show_dialogue(line,id)
	if id.is_valid_identifier():
		_play_voice(id)
		dialogue_time=maxf(2.2,LanguageSettings.shared_voice_duration("res://ch01_voice/"+id.to_upper()+".ogg")+.25)
	else:
		dialogue_time=clampf(line.length()/16.0,2.6,11.0)
	dialogue_at += 1

func _close_menu() -> void:
	var p: Node = players.get(multiplayer.get_unique_id())
	if p:
		p.menu_open = side_cinema.is_playing()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _update_hobbiton_journal(open_book := false) -> void:
	if not open_book and (not hud or not hud.journal.visible or not hud.field_album.opener.visible):
		return
	home_reading.sync_journal(true)
	var leads := PackedStringArray()
	if not pony.started:leads.append("На дороге за рынком стоит указатель в Ивовую лощину. Там можно угостить пони, оседлать его и выйти на скачки.")
	if not pebbles.started:leads.append("На краю пирса у кувшинок лежит галька для блинчиков.")
	if golf.best==0 and golf.hole<0:leads.append("У рассказчика близ Бэг-Энда стоит указатель на поле Зеленополья.")
	if post.letter<0:leads.append("У почтового ящика перед Бэг-Эндом ждут три письма.")
	if players.size() > 1:
		if not field_album.started:
			leads.append("На скамье перед Бэг-Эндом лежит альбом для зарисовок.")
		if not orchard.started:
			leads.append("В яблоневом саду стоит пустая корзина.")
		if delivery.mode == delivery.READY:
			leads.append("У торговых рядов на берегу ждёт бочонок для трактира.")
	var rows: Array = quests.journal() + orchard.journal() + delivery.journal() + field_album.journal() + pebbles.journal() + post.journal() + pony.journal() + golf.journal()
	hud.open_journal(rows, quests.snapshot(), leads, field_album.mask(), open_book, home_reading.envelope())

func _unhandled_input(event: InputEvent) -> void:
	var mouse_attack:bool=event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed
	var key_attack:bool=event is InputEventKey and event.keycode==KEY_ALT and event.pressed and not event.echo
	if (mouse_attack or key_attack) and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		if has_equipped_weapon(multiplayer.get_unique_id()) and not _intro_active and not _conversation_active and not side_cinema.is_playing() and finale_started < 0:
			_ask_action("swing")
		return
	if not (event is InputEventKey and event.pressed and not event.echo) or not hud:
		return
	if cinema_party.handle_key(event.keycode):return
	if event.physical_keycode==KEY_T or event.keycode==KEY_T:
		if post.use_local():get_viewport().set_input_as_handled()
		return
	if event.keycode == KEY_1:
		_ask_action("select_staff")
		return
	if event.keycode in [KEY_F2, KEY_H, KEY_J, KEY_TAB, KEY_Q]:
		var p: Node = players.get(multiplayer.get_unique_id())
		if p: p.menu_open = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if event.keycode in [KEY_TAB, KEY_Q]:
			_update_hobbiton_journal(true)
		else: hud.lobby.popup_centered(Vector2i(440, 185))
	elif finale_started >= 0.0:
		if event.keycode in [KEY_ESCAPE, KEY_ENTER]: _ask_action("skip_finale")
	elif side_cinema.is_playing():
		if event.keycode in [KEY_ESCAPE, KEY_ENTER]: _ask_action("skip_side")
		elif event.keycode==KEY_F5 and cinema_party.local_ballot.get("side",{}).get("result",{}).get("cinema")=="Bombur3Done":
			_save_game()
	elif _intro_active:
		if event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
			_ask_action("skip_intro")
	elif _conversation_active and zones.get(multiplayer.get_unique_id())==INDOORS:
		if event.keycode in [KEY_ESCAPE, KEY_ENTER, KEY_SPACE]:
			_ask_action("finish_gandalf")
	elif not dialogue_lines.is_empty() and event.keycode in [KEY_E, KEY_ENTER, KEY_ESCAPE]:
		if cinema_party.side_active(multiplayer.get_unique_id()):_ask_action("skip_line")
		else:_next_line()
	elif event.keycode in [KEY_E,KEY_ENTER]:
		var rider:=multiplayer.get_unique_id()
		if event.keycode==KEY_ENTER and pony.riders.has(rider) and pony._line_at(pony.to_local(players[rider].global_position))==0:
			_ask_action("pony_start")
			return
		var id := _nearest_action(multiplayer.get_unique_id())
		if id != "": _ask_action(id)
	elif event.keycode == KEY_F5: _save_game()
	elif event.keycode == KEY_F9: _load_game()

func _ask_action(id: String) -> void:
	if connecting: return
	if cinema_party.route(id,multiplayer.get_unique_id()):return
	if id.begins_with("album_draw_"):
		field_album.submit_view()
		return
	if multiplayer.is_server(): _act(1, id)
	else: submit_action.rpc_id(1, id)

@rpc("any_peer", "reliable")
func submit_action(id: String) -> void:
	if multiplayer.is_server() and not cinema_party.SKIPS.has(id):
		_act(multiplayer.get_remote_sender_id(), id)

# bilbo::Conversation_CheckForParticipants reads the participant's yaw and
# the full three-dimensional distance between the two object origins.
const TALK_DISTANCE := 200.0 * .017
func _can_talk_from(at: Vector3, actor: Node3D) -> bool:
	if not actor or not actor.is_visible_in_tree(): return false
	var offset := at - actor.global_position
	if offset.length_squared() >= TALK_DISTANCE * TALK_DISTANCE: return false
	# Allow a passer-by to hail a moving neighbour or approach the miller's
	# bench from the street while he is looking down at his work.
	if offset.length_squared() < 1.85*1.85 and actors.residents.includes(str(actor.name)): return true
	var forward := -actor.global_basis.z
	return forward.x * offset.x + forward.z * offset.z > 0.0

func _nearest_action(peer: int) -> String:
	var player: Node3D = players.get(peer)
	if player == null or ((_intro_active or _conversation_active) and zones.get(peer)==INDOORS) or finale_started>=0.:return ""
	var at := player.global_position
	if zones.get(peer) == INDOORS:
		if not _staff_taken and _staff_available and at.distance_to(_staff.global_position) <= 2.9: return "staff"
		var door_distance := at.distance_to(_bag_end_exit_area.global_position)
		var wizard_distance := at.distance_to(_gandalf.global_position)
		var available:=""
		var distance:=INF
		if _can_talk_from(at,_gandalf):
			available="gandalf"
			distance=wizard_distance
		if door_distance<=2.25 and door_distance<distance:
			available="leave"
			distance=door_distance
		for id in _nearby_targets(at):
			var t:Dictionary=outdoor_targets[id]
			if t.get("zone","")!=INDOORS or t.get("item","") in ["COURAGE","SILVER"]:continue
			var d:=at.distance_to(target_positions[id])
			if d<=float(t.get("radius",2.4)) and d<distance:
				available=id
				distance=d
		var hat_distance:float=satchel.hat.distance(self,peer)
		if hat_distance<distance:
			available="bagend_hat";distance=hat_distance
		if home_reading.book_distance(at,distance)<distance: return home_reading.BOOK
		return available
	if pony.riders.has(peer):return pony.nearest(peer,INF)
	if quests.carrier()==peer:
		var source:Vector3=world.to_local(at)/world.SOURCE_SCALE
		return effects.PORCH if quests.on_churn_porch(source) else "put_down_churn"
	if climbing.riders.has(peer): return "drop_wall"
	if ropes.riders.has(peer): return "drop_rope"
	var reachable: String = ropes.nearest(at)
	if reachable != "": return "rope_" + reachable
	var ledge: String = climbing.nearest(at)
	if ledge != "": return "climb_" + ledge
	var best := ""
	var distance := INF
	for id in _nearby_targets(at):
		var target: Dictionary = outdoor_targets[id]
		if target.action=="knock_apple" or target.layer=="QUEST_PICK_UPS" or target.get("item", "") in ["COURAGE","SILVER"]: continue
		var talk: bool = target.kind == "npc"
		if talk and not _can_talk_from(at,actors.actor_by_guid(target.guid)): continue
		var radius := TALK_DISTANCE if talk else float(target.get("radius", 2.8))
		var d := at.distance_to(target_positions[id])
		if d <= radius and d < distance:
			best = id
			distance = d
	var save_guid: String = world.nearest_pedestal(at,minf(distance,2.4))
	if not save_guid.is_empty():
		best = "save_" + save_guid
		distance = at.distance_to(world.get_object(save_guid).global_position)
	var orchard_action := orchard.nearest(at,distance)
	if not orchard_action.is_empty(): return orchard_action
	var delivery_action := delivery.nearest(peer,distance)
	if not delivery_action.is_empty(): return delivery_action
	if best.is_empty():
		var door_distance := at.distance_to(world.get_spawn_position())
		if door_distance < 3.2:
			best = "return_home"
			distance = door_distance
	var postal_action := post.nearest(peer,distance)
	if not postal_action.is_empty():return postal_action
	var album_action := field_album.nearest(peer, distance)
	if not album_action.is_empty(): return album_action
	var pebble_action := pebbles.nearest(peer,distance)
	var golf_action := golf.nearest(peer,distance)
	if not golf_action.is_empty():return golf_action
	if not pebble_action.is_empty():return pebble_action
	var pony_action:=pony.nearest(peer,distance)
	return pony_action if not pony_action.is_empty() else best

func _action_hint(id: String) -> String:
	var postal_hint:=post.hint(multiplayer.get_unique_id())
	var usual:=_location_hint(id)
	if postal_hint.is_empty():return usual
	return postal_hint if usual.is_empty() else usual+"    "+postal_hint

func _location_hint(id: String) -> String:
	if id.begins_with("golf_"):return golf.hint(id)
	if id.begins_with("pony_"):return pony.hint(id,multiplayer.get_unique_id())
	if id=="bagend_hat":return "E — снять шляпу с вешалки"
	if id==home_reading.BOOK:return "E — раскрыть домашнюю книгу"
	if id=="mail_take":return "E — взять почтовую сумку"
	if id.begins_with("orchard_"): return orchard.hint(id)
	if id.begins_with("cask_"): return delivery.hint(id)
	if id.begins_with("pebble_"): return pebbles.hint(id)
	if id.begins_with("album_"): return field_album.hint(id)
	if id.begins_with("save_"): return "E — сохранить у постамента"
	if id.begins_with("climb_"): return "E — взобраться на стену"
	if id.begins_with("rope_"): return "Прыгните к лиане или нажмите E, чтобы ухватиться"
	if outdoor_targets.has(id) and outdoor_targets[id].action=="jar":
		return "ЛКМ — разбить кувшин" if staff_is_selected(multiplayer.get_unique_id()) else "1 — взять посох"
	if outdoor_targets.has(id) and outdoor_targets[id].action=="scarecrow":
		if quests.scarecrow_hits(id)==3:return "Вороны улетели"
		return "ЛКМ — ударить пугало посохом" if staff_is_selected(multiplayer.get_unique_id()) else "1 — взять посох"
	match id:
		"put_down_churn":return "E — поставить маслобойку на землю"
		"drop_wall": return "W/S — карабкаться · Пробел — оттолкнуться"
		"drop_rope": return "W/S — карабкаться · Пробел — спрыгнуть"
		"staff": return "E — взять посох"
		"gandalf": return "E — поговорить с Гэндальфом"
		"leave": return "E — выйти в Хоббитон"
		"return_home": return "E — войти в Бэг-Энд"
		"":
			var peer:=multiplayer.get_unique_id()
			if zones.get(peer)==OUTDOORS:
				var field_hint:=golf.field_hint(peer)
				if not field_hint.is_empty():return field_hint
			var movement_hint:=_traversal_hint(peer)
			return ranged.orchard_hint(peer) if movement_hint.is_empty() else movement_hint
		_: return "E — " + str(outdoor_targets[id].get("label", "Взаимодействовать"))

func _traversal_hint(peer:int) -> String:
	var player=players.get(peer)
	if not player or zones.get(peer)!=OUTDOORS or not player.controls_enabled:return ""
	if player.traversal.mode in ["edge_idle","edge_left","edge_right"]:
		return "Пробел — подтянуться    A / D — вдоль уступа"
	var at:Vector3=player.global_position
	var pier:Node3D=world.get_object("CA3DD2CF_51501C00")
	if pier and at.distance_squared_to(pier.global_position)<30. and absf(at.y-pier.global_position.y)<2.4:
		if not has_walking_stick(peer):return ""
		if not staff_is_selected(peer):return "1 — взять посох в руки для прыжка с разбега"
		return "Разбегитесь, зажмите Ctrl или Shift и нажмите Пробел"
	var bale:Vector3=world.to_global(world.get_push_position())
	if absf(at.y-bale.y)<1. and at.distance_squared_to(bale)<11.:
		return "Подтолкните тюк к изгороди, затем запрыгните на него"
	return ""

func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / 16), floori(at.z / 16))

func _nearby_targets(at: Vector3) -> Array:
	var result := []
	var cell := _cell(at)
	for x in range(-1, 2):
		for z in range(-1, 2):
			result.append_array(target_cells.get(cell + Vector2i(x,z), []))
	return result

func _refresh_targets(instant := false) -> void:
	var seeking: bool = quests.snapshot().flags.get("seek",false)
	if world.has_method("set_hamfast_gate_open"): world.set_hamfast_gate_open(seeking,instant)
	if actors.has_method("set_hide_seek_started"): actors.set_hide_seek_started(seeking)
	var repaired: bool = quests.is_completed("FIX_BRIDGE")
	actors.residents.bridge_repaired = repaired
	world.set_layer_active("BROKENBRIDGE", not repaired)
	world.set_layer_active("BRIDGE_FINAL", repaired)
	target_positions.clear()
	target_cells.clear()
	for id in outdoor_targets:
		var t: Dictionary = outdoor_targets[id]
		var active: bool = quests.target_visible(id)
		var guid := str(t.get("guid", ""))
		if (str(t.kind) == "pickup" or t.action in ["jar", "knock_apple", "churn"]) and guid != "":
			world.set_object_active(guid, active)
		if t.action == "Hobbit_Gadling": actors.set_actor_active(guid, active)
		if t.get("zone","") == INDOORS:
			world.set_object_active(guid,false)
			if not indoor_visuals.has(id) and not str(t.geometry).is_empty():
				var local_visual: Node3D = world.create_visual(str(t.geometry))
				if local_visual:
					add_child(local_visual)
					indoor_visuals[id] = local_visual
			if indoor_visuals.has(id): indoor_visuals[id].visible = active
		if not active: continue
		var source: Vector3 = quests.target_position(id)
		var at: Vector3 = world.source_to_world(source)
		if seeking and t.action == "Hobbit_Bell":
			# Her hideout volume is centred above the mill platform. Use the
			# same standing point while waiting and in both conversations.
			at = side_cinema.waiting_mark("BellFound",guid,world,at)
		if actors.residents.includes(guid):
			at = actors.actor_by_guid(guid).global_position
		if t.get("zone","") == INDOORS:
			at = ROOM_OFFSET + source * world.SOURCE_SCALE
			if indoor_visuals.has(id): indoor_visuals[id].global_position = at
		if t.get("move_visual", false):
			var prop: Node3D = world.get_object(guid)
			if prop: prop.global_position = at
		target_positions[id] = at
		var cell := _cell(at)
		if not target_cells.has(cell): target_cells[cell] = []
		target_cells[cell].append(id)
		if t.has("hide_pos") and guid != "":
			var npc: Node3D = actors.actor_by_guid(guid)
			if npc: npc.global_position = at

	effects.snapshot(world,actors,quests,players,instant)

func _update_npc_positions() -> void:
	for id in outdoor_characters:
		if not target_positions.has(id): continue
		var actor: Node3D = actors.actor_by_guid(str(outdoor_targets[id].guid))
		if not actor or not actor.visible: continue
		var previous := _cell(target_positions[id])
		var current := _cell(actor.global_position)
		if previous != current:
			target_cells[previous].erase(id)
			if not target_cells.has(current): target_cells[current] = []
			target_cells[current].append(id)
		target_positions[id] = actor.global_position

func _act(peer: int, id: String) -> void:
	if not players.has(peer): return
	if id in ["select_staff","swing"] and (delivery.holder == peer or quests.carrier()==peer or pony.riders.has(peer) or golf.controls_locked(peer) or pebbles.controls_locked(peer)): return
	if id == "select_staff":
		_select_staff(peer)
		return
	if cinema_party.route(id,peer):return
	if cinema_party.side_active(peer):return
	_update_npc_positions()
	if id == "swing":
		if not has_equipped_weapon(peer) or not players[peer].controls_enabled or action_until.get(peer,0.0) > level_time: return
		_start_melee(peer)
		return
	if id.begins_with("golf_") and golf.holder==peer:
		golf.interact(peer,id)
		return
	if id=="pony_start":
		pony.interact(peer,id)
		return
	if id == "" or _nearest_action(peer) != id: return
	if id=="bagend_hat":
		satchel.take_hat(peer)
		return
	if id in [home_reading.BOOK,home_reading.FAMILY,home_reading.PARENTS]:
		home_reading.examine(peer,id)
		return
	if outdoor_targets.has(id) and outdoor_targets[id].action in ["scarecrow","jar"]:return
	if id=="mail_take":
		post.take(peer)
		return
	if id.begins_with("pony_"):
		pony.interact(peer,id)
		return
	if id.begins_with("pebble_"):
		pebbles.interact(peer,id)
		return
	if id.begins_with("golf_"):
		golf.interact(peer,id)
		return
	if id.begins_with("album_"):
		field_album.interact(peer,id)
		return
	if id.begins_with("cask_"):
		delivery.interact(peer,id)
		return
	if id.begins_with("orchard_"):
		orchard.interact(peer,id)
		return
	if id.begins_with("save_"):
		_use_pedestal(peer,id.trim_prefix("save_"))
		return
	if id.begins_with("climb_"):
		climbing.grab(id.trim_prefix("climb_"), peer, players[peer])
		return
	if id.begins_with("rope_"):
		ropes.grab(id.trim_prefix("rope_"), peer, players[peer])
		return
	match id:
		"put_down_churn":
			var loaded:CharacterBody3D=players[peer]
			var placed_at := _churn_drop_position(loaded, true)
			if not placed_at.is_finite():
				_deliver(peer,{"text":"Поставьте маслобойку на ровное место."})
				return
			_deliver(peer,quests.put_down_churn(peer,placed_at))
			_perform(peer,"drop")
			_refresh_targets()
		"drop_wall": climbing.release(peer)
		"drop_rope": ropes.release(peer)
		"staff":
			for member in players: staff_selection[member] = false
			_staff_nearby = true
			_take_staff()
			chest_motion.set_open(_staff_taken)
			if _staff_taken: treasure_pickups.fly(treasure_pickups.HOME_ITEM,peer,treasure_pickups.chest_origin())
			quests.sync_opening(true, _gandalf_talked)
		"gandalf":
			conversation_peer = peer
			_start_gandalf_conversation()
		"leave":
			if not _staff_taken:
				_deliver(peer,quests._cinema("BilboCantLeave"))
				return
			_travel(peer, OUTDOORS)
			var final_mark: Dictionary = side_cinema.DATA.data.scenes.Cine02_BilboLostPennies.events.back()
			var actor = players[peer]
			actor.global_position = world.source_to_world(Vector3(final_mark.pos[0], final_mark.pos[1], final_mark.pos[2])) + Vector3.UP * 0.12
			actor.rotation.y = _garden_facing(final_mark)
			actor.snapshot_yaw = actor.rotation.y
			actor.snapshot_position = actor.global_position
			var departure: Dictionary = quests.leave_bag_end(peer)
			if not departure.is_empty():
				# A guest needs its exterior world and follow camera before the film starts.
				_share_story()
				_deliver(peer, departure)
				return
		"return_home": _travel(peer, INDOORS)
		_:
			var result: Dictionary = quests.interact(id, peer)
			if result.has("lines") and outdoor_targets[id].kind=="npc":
				result["speaker_guid"]=outdoor_targets[id].guid
				var listener:Node3D=players[peer]
				var speaker:Node3D=actors.actor_by_guid(str(result.speaker_guid))
				if speaker:
					var direction:Vector3=(speaker.global_position-listener.global_position).slide(Vector3.UP)
					if direction.length_squared()>.001:
						listener.rotation.y=atan2(-direction.x,-direction.z)
			var action: String = outdoor_targets[id].action
			if action in ["pickup","jar","knock_apple","churn","porch"]:
				var clip := "pickup"
				if action == "jar": clip = "L2R_swing"
				elif action == "knock_apple": clip = "stone_attack"
				elif action == "porch": clip = "drop"
				if not players[peer].traversal.is_striking(): _perform(peer,clip)
			if result.get("cinema", "") == "Cine10_NEW_GreenDragonInn":
				_begin_finale(level_time,satchel.role(peer))
			else:
				_deliver(peer, result)
			_refresh_targets()
	_share_story()

func _start_melee(peer:int) -> void:
	var player=players[peer]
	if ranged.bow_selected(peer):
		ranged.throw_stone(peer,-player.global_basis.z)
		return
	if player.traversal.Melee.is_ground_clip(player.traversal.mode):
		player.traversal.melee.queued=true
	elif not _start_air_strike(peer) and player.traversal.mode.is_empty():
		player.traversal.melee.start(player,staff_is_selected(peer))

func field_melee_enabled(peer:int) -> bool:
	return zones.get(peer,"")==OUTDOORS and has_equipped_weapon(peer)

func ground_melee_contact(peer:int,target:String) -> void:
	if not multiplayer.is_server() or not field_melee_enabled(peer):return
	if outdoor_targets.get(target,{}).get("action","") == "jar":
		var jar := world.get_object(target) as CollisionObject3D
		if not jar or not quests._clear_sight(players[peer].global_position+Vector3.UP*.8,jar.global_position+Vector3.UP*.48,peer,jar):return
		if quests.strike_jar(target):
			_refresh_targets()
			_share_story()
	else:
		hit_scarecrow(peer,target)

func hit_scarecrow(peer:int,id:String) -> void:
	if not multiplayer.is_server() or zones.get(peer,"")!=OUTDOORS:return
	var result:Dictionary=quests.struck_scarecrow(id)
	if result.is_empty():return
	if not str(result.text).is_empty():_deliver(peer,result)
	_refresh_targets()
	_share_story()

func mission_handles_melee() -> bool:
	return false

func _start_air_strike(peer: int) -> bool:
	var player=players[peer]
	if is_on_rope(peer) or is_on_cliff(peer) or on_native_ladder(peer):return true
	var weapon:="staff" if staff_is_selected(peer) or not str(player.companion).is_empty() else "sting"
	return player.traversal.begin_air_strike(player,weapon)

func landed_strike(peer:int) -> void:
	var player:CharacterBody3D=players[peer]
	var weapon:="staff" if player.traversal.mode.begins_with("staff") else "sting"
	var zone:String=zones[peer]
	var contact:=player.global_position
	if weapon=="sting":
		# The Dream World recording places the projectile ahead of Bilbo's landing foot.
		# Project back onto the battlefield so slope and wall contacts keep the light visible.
		var space:=player.get_world_3d().direct_space_state
		var start:=contact+Vector3.UP*.48
		var aim:=start-player.global_basis.z*1.55
		var ray:=PhysicsRayQueryParameters3D.create(start,aim,1,[player.get_rid()])
		var wall:=space.intersect_ray(ray)
		if wall:aim=wall.position+wall.normal*.08
		ray.from=aim+Vector3.UP*.5
		ray.to=aim-Vector3.UP*1.6
		var surface:=space.intersect_ray(ray)
		if surface:contact=surface.position
	strike_effect(contact,player.rotation.y,weapon,zone)
	for guest in _connected_guests():
		strike_effect.rpc_id(guest,contact,player.rotation.y,weapon,zone)
	air_strike_impact(peer)

@rpc("authority","reliable")
func strike_effect(at:Vector3, yaw:float, weapon:String, zone:String) -> void:
	if zones.get(multiplayer.get_unique_id(),"")!=zone:return
	var effect:=preload("res://chapter_strike_fx.gd").new()
	add_child(effect)
	effect.global_position=at+Vector3.UP*.08
	effect.configure("dream_sting" if weapon=="sting" and zone=="ch00" else weapon,yaw,local_audio)

func air_strike_impact(peer:int) -> void:
	if not field_melee_enabled(peer):return
	var player:CharacterBody3D=players[peer]
	var shape:=SphereShape3D.new()
	var airborne:bool=player.traversal.mode=="air_swing"
	shape.radius=.52 if airborne else 1.4
	var sweep:=PhysicsShapeQueryParameters3D.new()
	sweep.shape=shape
	sweep.collision_mask=16
	sweep.collide_with_areas=true
	sweep.exclude=[player.get_rid()]
	sweep.transform.origin=player.to_global(Vector3(0,.7,-.8 if airborne else 0.))
	for hit in player.get_world_3d().direct_space_state.intersect_shape(sweep):
		var guid:String=hit.collider.get_meta("melee_target","")
		if not guid.is_empty():ground_melee_contact(peer,guid)

func _perform(peer: int, clip: String) -> void:
	gesture(peer, clip)
	for id in _connected_guests(): gesture.rpc_id(id,peer,clip)

@rpc("authority","reliable")
func gesture(peer: int, clip: String) -> void:
	if not actor_motion.has(peer): return
	var motion = actor_motion[peer]
	if motion.play_clip(clip):
		if clip=="stone_attack" and pebbles.controls_locked(peer):motion.animation_player.seek(0.,true)
		action_until[peer] = level_time + motion.animation_player.get_animation(clip).length

func _reset_party_votes() -> void:
	cinema_party.recover_authority()

func commit_cinema_skip(action:String) -> void:
	match action:
		"skip_intro": _finish_intro_sequence()
		"finish_gandalf": _finish_conversation()
		"skip_finale": _end_finale()

func _show_courage_award(peer:int, result:Dictionary)->void:
	if not result.has("courage_awards") or not multiplayer.is_server():return
	var source:=str(result.get("speaker_guid",""))
	var seed_value:=randi()
	for guest in _connected_guests():
		if zones.get(guest)==OUTDOORS:quest_courage_flight.rpc_id(guest,peer,source,result.courage_awards,seed_value)
	if zones.get(1)==OUTDOORS:quest_courage_flight(peer,source,result.courage_awards,seed_value)

@rpc("authority","reliable")
func quest_courage_flight(peer:int,source:String,awards:Array,seed_value:int)->void:
	if not players.has(peer) or zones.get(multiplayer.get_unique_id())!=OUTDOORS:return
	var burst:=preload("res://ch01_courage_reward.gd").new()
	world.add_child(burst)
	burst.launch(world,actors,side_cinema,players[peer],source,awards,seed_value)

func _deliver(peer: int, result: Dictionary) -> void:
	var shared:bool=multiplayer.is_server() and cinema_party.start_side(peer,result)
	_show_courage_award(peer,result)
	if shared:return
	if peer == 1: action_result(result)
	else: action_result.rpc_id(peer, result)

@rpc("authority", "reliable")
func action_result(result: Dictionary) -> void:
	if result.has("photo") or result.has("open_home_book"):
		home_reading.present(result)
		return
	lockpick.result_event(result)
	if result.has("ambient_voice"):
		var key: String = result.ambient_voice
		_play_voice(key)
		var message := _ambient_caption(key)
		_notice(message)
		_feedback_voice=key
		return
	if result.has("lock_outcome") and not result.has("text"):return
	ambience.on_action(result)
	var message := str(result.get("text", ""))
	var lines: Array = result.get("lines", [])
	if result.has("pickup_message"):
		hud.meters.show_pickup(result.pickup_message.text, result.pickup_message.seconds)
	elif not message.is_empty() and (lines.is_empty() or message != str(lines.front())):
		_notice(message)
	if (side_cinema.is_playing() or cinema_party.side_active(multiplayer.get_unique_id())) and not result.has("cinema"): return
	var current: Node3D = players.get(multiplayer.get_unique_id())
	if result.has("cinema") and side_cinema.play(result, world, actors, current):
		dialogue_lines.clear()
		current.menu_open = true
		hud.set_cinematic(true)
		return
	actors.focus_conversation(str(result.get("speaker_guid","")),current)
	dialogue_lines = lines
	dialogue_voices = result.get("voices", [])
	dialogue_at = 0
	if not dialogue_lines.is_empty(): _next_line()

func present_shared_side(result:Dictionary, lead:int, offset:float, role:String)->void:
	var local=players.get(multiplayer.get_unique_id())
	if not local:return
	var listener=players.get(lead,local)
	if result.has("cinema"):
		var shot:=result.duplicate()
		shot["speaker_role"]=role
		if not side_cinema.play(shot,world,actors,listener,offset):return
		side_cinema.hold_final_frame=true
	else:
		actors.focus_conversation(str(result.get("speaker_guid","")),listener)
		dialogue_lines=result.lines
		dialogue_voices=result.voices
		dialogue_at=1
		_show_dialogue(str(dialogue_lines[0]),str(dialogue_voices[0]))
		if not str(dialogue_voices[0]).is_empty():_play_voice(dialogue_voices[0],offset)
	local.menu_open=true
	hud.set_cinematic(true)

func end_shared_side()->void:
	side_cinema.hold_final_frame=false
	if side_cinema.is_playing():side_cinema.stop()
	dialogue_lines.clear()
	actors.focus_conversation("",null)
	_side_finished()

func _side_cue(id: String, offset:=0.) -> void:
	var length := _play_voice(id,offset)
	if offset>0 and offset>=length:
		_hide_dialogue()
		return
	var line: Array = quests.CATALOG.data.subtitles.get(id.to_upper(),[])
	var body := str(subtitles.get(id.to_upper(),""))
	if not line.is_empty():
		_show_dialogue((str(line[1]) + ": " if line[1] else "") + body,id)
	else:
		_show_dialogue("",id)

func _side_finished() -> void:
	if not is_inside_tree() or closing or not is_instance_valid(hud):return
	hud.set_cinematic(false)
	voice.stop()
	_hide_dialogue()
	var p: Node = players.get(multiplayer.get_unique_id())
	if p:
		p.menu_open=false
		if p._camera and p._camera.is_inside_tree() and not _intro_active and not _conversation_active and not finale:
			p._camera.make_current()

func _begin_finale(start_time: float,role:="bilbo") -> void:
	if finale: return
	if side_cinema.is_playing(): side_cinema.stop()
	var script = load("res://ch01_cinema_finale.gd")
	if not script: return
	finale = script.new()
	world.add_child(finale)
	finale_started = start_time
	hud.set_cinematic(true)
	ambience.finale()
	for p in players.values():
		p.get_node("BilboOriginalMesh").hide()
		p.set_controls_enabled(false)
	voice.stop()
	dialogue_lines.clear()
	_hide_dialogue()
	finale_role=role
	finale.start(world, actors,role)
	finale.seek_time(maxf(0.0, level_time - start_time))
	_status.text = "Enter — пропустить сцену"

func _end_finale() -> void:
	if finale:
		finale.finish()
		finale.queue_free()
		finale = null
	finale_started = -1.0
	hud.set_cinematic(false)
	for p in players.values():
		p.get_node("BilboOriginalMesh").show()
		p.set_controls_enabled(true)
	_notice("Бильбо добрался до «Зелёного дракона». Глава завершена.")
	_share_story()

func _travel(peer: int, zone: String) -> void:
	pony.release(peer)
	var p: Node = players[peer]
	p.traversal.reset()
	zones[peer] = zone
	checkpoints.erase(peer)
	quests.reset_travel(peer)
	ropes.release(peer)
	climbing.release(peer)
	p.global_position = _zone_start(zone)
	p.snapshot_position = p.global_position
	p.velocity = Vector3.ZERO
	p.set_controls_enabled(true)
	if peer == multiplayer.get_unique_id(): _set_zone(zone)

func _garden_facing(mark: Dictionary) -> float:
	return atan2(mark.pos[0]-mark.face_pos[0], mark.pos[2]-mark.face_pos[2])

func finish_hide_seek_intro(peer:int) -> void:
	var marks:Array=side_cinema.DATA.data.scenes.HideSeek.events
	for i in range(marks.size()-1,-1,-1):
		var mark:Dictionary=marks[i]
		if mark.who!=side_cinema.BILBO or not mark.has("pos"):continue
		_respawn_at(peer,side_cinema._ground_mark(mark,world)+Vector3.UP*.015)
		players[peer].rotation.y=_garden_facing(mark)
		players[peer].snapshot_yaw=players[peer].rotation.y
		return

func _set_zone(zone: String) -> void:
	_in_bag_end = zone == INDOORS
	if local_audio: ambience.set_zone(not _in_bag_end)
	var p: Node = players.get(multiplayer.get_unique_id())
	if p:
		p.set_indoor_camera(_in_bag_end, false, true)
		if zone == OUTDOORS:
			# Cine02 ends on this authored facing, looking down the garden path.
			var shot: Dictionary = side_cinema.DATA.data.scenes.Cine02_BilboLostPennies
			p.align_follow_camera(_garden_facing(shot.events.back()))
	_update_location()
	shire_lighting.use(_in_bag_end)
	world.set_exterior_view(not _in_bag_end)
	_update_zone_objective()
	_feedback_clear()

func courage_total() -> int:
	return quests.item_count("COURAGE")

func health_capacity() -> int:
	return mini(30,preload("res://campaign/courage.gd").level(courage_total())+quests.item_count("FORTITUDE"))

func silver_wallet() -> int:
	return maxi(0,quests.item_count("SILVER")-quests.item_count("SPENT PENNIES"))

func _update_zone_objective() -> void:
	var points := courage_total()
	var lives := health_capacity()
	hud.set_vitals(lives, lives, points, silver_wallet(), quests.item_count("HEALTH POTION"))
	_objective.text = quests.objective_text() if not _in_bag_end else ("Выйдите в Хоббитон" if _staff_taken else "Найдите посох в сундуке")

func _feedback_clear() -> void:
	feedback_time = 0.0
	nearest = ""

func _companion_for_join(reserved: Array = []) -> String:
	var available := ChapterPlayer.COMPANIONS.keys()
	var has_bilbo := reserved.has("bilbo")
	for role in reserved: available.erase(role)
	for player in players.values():
		available.erase(player.companion)
		if player.companion == "": has_bilbo = true
	if not has_bilbo: return "bilbo"
	return str(available.front()) if not available.is_empty() else "dwarf"

func _spawn_member(id: int, at: Vector3, zone: String, appearance := "") -> void:
	if players.has(id): return
	var p := ChapterPlayer.new()
	p.name = "Player_%d" % id
	p.position = at
	p.peer_id = id
	if ChapterPlayer.COMPANIONS.has(appearance):
		p.companion = appearance
	elif id != 1 and appearance != "bilbo":
		var available := _companion_for_join()
		p.companion = "" if available == "bilbo" else available
	p.set_multiplayer_authority(id)
	zones[id] = zone
	add_child(p)
	players[id] = p
	var foot_shadow := preload("res://ch01_world/foot_shadow.gd").new()
	foot_shadow.name = "FootContact"
	p.add_child(foot_shadow)
	p.set_indoor_camera(zone == INDOORS, false, zone == OUTDOORS)
	_setup_motion(id)
	satchel.dress(id)
	effects.snapshot(world,actors,quests,players,true)
	if _staff_taken:
		if zone in [INDOORS,OUTDOORS] and not staff_selection.has(id): staff_selection[id] = false
		_equip_member(id)
	if (_intro_active or _conversation_active) and zone==INDOORS:
		_stage_bag_actor(p, id, 1 if _intro_active else conversation_peer)
	elif finale_started >= 0: p.set_controls_enabled(false)
	_update_location()

func _equip_member(id: int) -> void:
	if not players.has(id): return
	if pebbles.stone_in_hand(id):
		actor_motion[id].equip_stone(true)
		return
	match ranged.selected(id):
		"staff": actor_motion[id].equip_staff()
		"sting": actor_motion[id].equip_personal(players[id].companion)
		"stones": actor_motion[id].equip_stone(ranged.chapter(id)=="ch01")
		_: actor_motion[id].unequip_staff()
	if id == multiplayer.get_unique_id(): ranged.refresh_hud()

func _attach_staff_to_player() -> void:
	for id in players: _equip_member(id)

func _select_staff(id: int) -> void:
	var player = players.get(id)
	if not player or not player.controls_enabled or player.menu_open or not has_walking_stick(id) or staff_is_selected(id): return
	ranged.remember(id,"staff")
	staff_selection[id] = true
	_equip_member(id)
	_share_story()
	_perform(id, "equip_weapon")

func _free_member(id: int) -> void:
	_bag_scene_cast.erase(id)
	var p: Node = players.get(id)
	if p:
		remove_child(p)
		p.queue_free()
	players.erase(id)
	staff_selection.erase(id)
	ranged.release_member(id)
	zones.erase(id)
	_creaks.erase(id)
	_last_grounded.erase(id)
	_last_creak.erase(id)
	checkpoints.erase(id)
	ropes.release(id)
	climbing.release(id)
	actor_motion.erase(id)
	effects.snapshot(world,actors,quests,players,true)
	action_until.erase(id)
	pushing.erase(id)
	_update_location()

func _host_game() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		_notice("Сеанс уже открыт")
		return
	var error := _listen_on(session_port)
	if error != OK:
		_notice("Не удалось открыть порт %d: %s" % [session_port, error_string(error)])
		return
	_update_location()
	var addresses := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.is_valid_ip_address() and not ":" in ip and not ip.begins_with("127.") and not ip.begins_with("169.254."): addresses.append(ip)
	hud.lobby_status.text = "Ведущий · UDP %d · %s" % [session_port, ", ".join(addresses)]
	_notice("Друзья могут подключиться к " + ", ".join(addresses))

func _listen_on(port: int) -> Error:
	# A local IPv4 tunnel can own this port even when ENet's dual-stack bind succeeds.
	var check := PacketPeerUDP.new()
	var occupied := check.bind(port, "0.0.0.0")
	if occupied != OK: return occupied
	check.close()
	var transport := ENetMultiplayerPeer.new()
	var error := transport.create_server(port,MAX_PLAYERS-1)
	if error == OK:
		transport.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
		multiplayer.multiplayer_peer = transport
		session_port = port
	return error

func _join_game(address: String) -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		_notice("Сеанс уже открыт")
		return
	var transport := ENetMultiplayerPeer.new()
	var port := PORT
	if address.count(":") == 1:
		var suffix := address.get_slice(":",1)
		if not suffix.is_valid_int() or int(suffix)<1 or int(suffix)>65535:
			_notice("Порт должен быть числом от 1 до 65535")
			return
		port = int(suffix)
		address = address.get_slice(":",0)
	var error := transport.create_client(address, port)
	if error != OK:
		_notice("Адрес недоступен: " + error_string(error))
		return
	if _intro_active: _finish_intro_sequence()
	if _conversation_active: _finish_conversation()
	connecting = true
	session_port = port
	_free_member(1)
	transport.host.compress(ENetConnection.COMPRESS_RANGE_CODER)
	multiplayer.multiplayer_peer = transport
	hud.lobby_status.text = "Ведущий · " + address
	_notice("Подключение к " + address)

func _connected() -> void:
	join_chapter.rpc_id(1)

func _zone_start(zone:String) -> Vector3:
	return world.get_spawn_position() if zone==OUTDOORS else ROOM_OFFSET+Vector3(257.80,-1694.28,-203.65)*.017

func _party_arrival() -> Vector3:
	var host:CharacterBody3D=players[1]
	var origin:=host.global_position
	var space:=get_world_3d().direct_space_state
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.44
	capsule.height=1.5
	var check:=PhysicsShapeQueryParameters3D.new()
	check.shape=capsule
	check.collision_mask=1|4|ChapterPlayer.PARTY_COLLISION_LAYER
	var start:=_zone_start(zones[1])
	for centre:Vector3 in [origin,checkpoints.get(1,origin),start]:
		for ring:float in [1.35,2.55]:
			for side in 8:
				var beside:=centre+Vector3.RIGHT.rotated(Vector3.UP,host.rotation.y+side*TAU/8.)*ring
				var ray:=PhysicsRayQueryParameters3D.create(beside+Vector3.UP*.8,beside-Vector3.UP*2.3,1)
				var ground:=space.intersect_ray(ray)
				if ground.is_empty() or ground.normal.y<.65 or ground.collider.is_in_group("character_obstacle"):continue
				var feet:Vector3=ground.position+Vector3.UP*.035
				check.transform=Transform3D(Basis.IDENTITY,feet+Vector3.UP*.85)
				if space.intersect_shape(check,1).is_empty():return feet
	return start+Vector3.UP*.1

@rpc("any_peer", "reliable")
func join_chapter(ticket := "", expedition := "") -> void:
	if not multiplayer.is_server(): return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) or players.size() >= MAX_PLAYERS: return
	var returning := _admit_member(id,ticket,expedition)
	if returning.get("denied", false): return
	var where: Vector3 = returning.at if returning.has("at") else _party_arrival()
	_spawn_member(id, where, returning.get("zone",zones[1]), returning.get("role",""))
	_restore_returning_member(id,returning)
	stealth_recovery.resume(self,id)
	for member in players:
		var role: String = players[member].companion
		add_member.rpc_id(id, member, players[member].global_position, zones[member], "bilbo" if role.is_empty() else role)
	for other in players:
		if other != 1 and other != id:
			var role: String = players[id].companion
			add_member.rpc_id(other, id, players[id].global_position, zones[id], "bilbo" if role.is_empty() else role)
	_share_story()

func _admit_member(_id:int, _ticket:String, _expedition:String) -> Dictionary:
	return {}

func _restore_returning_member(_id:int, _data:Dictionary) -> void:
	pass

@rpc("authority","reliable")
func add_member(id: int, at: Vector3, zone: String, appearance := "") -> void:
	_spawn_member(id, at, zone, appearance)
	if id == multiplayer.get_unique_id():
		connecting = false
		_set_zone(zone)

func _churn_drop_position(body: CharacterBody3D, in_front: bool) -> Vector3:
	var origin := body.global_position + Vector3.UP * .65
	var space := body.get_world_3d().direct_space_state
	var at := origin
	if in_front:
		var front := origin - body.global_basis.z * .8
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(origin,front,1,[body.get_rid()])).is_empty():
			at = front
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at,at-Vector3.UP*1.3,1,[body.get_rid()]))
	if floor_hit.is_empty() or floor_hit.normal.y < .62: return Vector3.INF
	return world.to_local(floor_hit.position) / world.SOURCE_SCALE

func _release_quest_member(id: int) -> void:
	pony.release(id)
	if quests.carrier() == id and players.has(id) and zones.get(id) == OUTDOORS:
		var at := _churn_drop_position(players[id], false)
		if at.is_finite(): quests.put_down_churn(id,at)
	quests.release_player(id)

func _peer_left(id: int) -> void:
	if not multiplayer.is_server(): return
	_release_quest_member(id)
	_free_member(id)
	_refresh_targets()
	_notify_departure.call_deferred(id)

func _notify_departure(id: int) -> void:
	for peer in _connected_guests():
		remove_member.rpc_id(peer,id)
		story.rpc_id(peer,_state())

@rpc("authority","reliable")
func remove_member(id: int) -> void:
	_free_member(id)

func _lost_connection() -> void:
	if not is_inside_tree() or not multiplayer.multiplayer_peer is ENetMultiplayerPeer: return
	get_tree().set_meta("chapter_notice", leave_reason)
	if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	get_tree().reload_current_scene.call_deferred()

func _leave_session() -> void:
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer: return
	if multiplayer.is_server():
		var others := multiplayer.get_peers()
		for id in others:
			_release_quest_member(id)
			_free_member(id)
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_refresh_targets()
		_update_location()
		hud.lobby_status.text = "До четырёх игроков · UDP %d" % PORT
		_notice("Сеанс закрыт. Можно продолжить одному.")
	else:
		leave_reason = "Вы вышли из сетевой игры"
		_lost_connection()

func send_controls(move: Vector2, run: bool, jump: bool, sneak: bool, climb: float, ready_staff: bool) -> void:
	if connecting: return
	movement_input.rpc_id(1, move, run, false, sneak, climb, ready_staff)
	if jump: jump_input.rpc_id(1,move,run,sneak,climb,ready_staff)

@rpc("any_peer","reliable")
func jump_input(move: Vector2, run: bool, sneak: bool, climb: float, ready_staff: bool) -> void:
	if not multiplayer.is_server(): return
	var p: Node = players.get(multiplayer.get_remote_sender_id())
	if p and p.controls_enabled: p.accept_input(move,run,true,sneak,climb,ready_staff)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func movement_input(move: Vector2, run: bool, jump: bool, sneak: bool, climb: float, ready_staff := false) -> void:
	if not multiplayer.is_server(): return
	var p: Node = players.get(multiplayer.get_remote_sender_id())
	if p: p.accept_input(move, run, jump, sneak, climb, ready_staff)

func advance_climb(id:int, player:CharacterBody3D, delta:float) -> bool:
	if pony.advance(id,player,delta): return true
	if zones.get(id)==OUTDOORS and not climbing.riders.has(id) and quests.carrier()!=id and delivery.holder!=id:
		ropes.catch_jump(id,player)
	return ropes.advance(id,player,delta) or climbing.advance(id,player,delta)

func on_native_ladder(_id:int) -> bool:
	return false

func is_on_cliff(id:int) -> bool:
	return climbing.riders.has(id)

func is_on_rope(id:int) -> bool:
	return ropes.riders.has(id)

func has_walking_stick(_id: int) -> bool:
	return _staff_taken

func staff_is_selected(id: int) -> bool:
	return has_walking_stick(id) and ranged.selected(id)=="staff"

func has_equipped_weapon(id: int) -> bool:
	return staff_is_selected(id) or ranged.selected(id)=="sting"

func water_for(id: int, at: Vector3) -> Dictionary:
	return water_physics.sample(world,at,level_time) if zones.get(id) == OUTDOORS else {}

func recover_from_water(id: int) -> void:
	_respawn_at(id, checkpoints.get(id,world.get_spawn_position()))
	_deliver(id,{"text":"Бильбо вернулся на берег."})

func _physics_process(delta: float) -> void:
	if connecting: return
	var authority := multiplayer.is_server()
	holman_activity.advance(self,delta)
	var arrived := pickup_flight.advance(delta, players, _pickup_visual, authority)
	if not authority: return
	var ended:Dictionary = quests.advance_locks(delta,players,zones,target_positions,OUTDOORS)
	for owner in ended:
		if players.has(owner):_deliver(owner,ended[owner])
	var claimed:bool=quests.advance_stones(delta) or not ended.is_empty()
	for id in arrived:
		claimed = _credit_pickup(id, arrived[id]) or claimed
	if claimed:
		_refresh_targets()
		_share_story()
	for id in players:
		var member = players[id]
		var landed: bool = member.grounded and not _last_grounded.get(id, true)
		_last_grounded[id] = member.grounded
		if zones.get(id) == OUTDOORS and quests.near_coop(id) and member.grounded and (landed or member.sampled_speed > 0.10):
			if quests.creaky_step(member):
				_creaks[id] = true
				if level_time - float(_last_creak.get(id, -1.0)) >= 0.42:
					_last_creak[id] = level_time
					var variation := randi() % 5
					if local_audio: ambience.play_board(member.global_position, variation)
					for guest in _connected_guests(): board_sound.rpc_id(guest, member.global_position, variation)
	tick_clock += delta
	trigger_clock += delta
	if trigger_clock >= 0.1:
		trigger_clock = 0.0
		for id in players:
			if finale_started >= 0: continue
			var member: Node = players[id]
			if member.controls_enabled and zones[id] in [INDOORS,OUTDOORS]: _collect_touching(id,member.global_position)
			if zones[id] != OUTDOORS or cinema_party.side_active(id) or not member.controls_enabled: continue
			var source: Vector3 = world.to_local(member.global_position) / world.SOURCE_SCALE
			var noise := 0 if member.sneaking or not member.grounded or member.sampled_speed < 0.15 else (2 if member.running and member.sampled_speed >= 2.65 else 1)
			var result: Dictionary = quests.step_player(id, source, noise, member.traversal.wet, member.sneaking, _creaks.has(id), level_time)
			_creaks.erase(id)
			if result.is_empty() and not cinema_party.side_active(id) and member.controls_enabled:
				result=quests.take_provision_voice()
			if result.has("respawn") and not result.has("stealth_zone"):
				var a: Array = result.respawn
				_respawn_at(id, world.source_to_world(Vector3(a[0],a[1],a[2])))
			if not result.is_empty():
				_deliver(id, result)
				_refresh_targets()
				_share_story()
			if member.grounded and not member.traversal.wet and not result.has("respawn") and not world.is_water_hazard(member.global_position + Vector3.DOWN*0.3):
				var previous: Vector3 = checkpoints.get(id, world.get_spawn_position())
				if member.global_position.distance_to(previous) > 3.5:
					checkpoints[id] = member.global_position + Vector3.UP * 0.15
		pickup_flight.claim()
	for id in players:
		var p: Node = players[id]
		pushing[id] = zones[id] == OUTDOORS and p.controls_enabled and world.push_from_player(p, p.direction, delta)
		if p.global_position.y < -220.0 and zones[id] in [INDOORS,OUTDOORS]:
			_travel(id, zones[id])
	if tick_clock < 0.05 or multiplayer.get_peers().is_empty(): return
	tick_clock = 0.0
	var frames := {}
	for id in players:
		var p: Node = players[id]
		frames[id] = [p.global_position, p.rotation.y, p.sampled_speed, p.grounded, p.sneaking, p.climb_axis, pushing[id], p.traversal.mode, p.vault_ready, zones[id], p.climb_side, p.traversal.elapsed if p.traversal.timeline_clip() else 0.0, p.traversal.charge_remaining]
	for peer in _connected_guests():
		poses.rpc_id(peer,frames, level_time, ropes.frame(), world.get_push_position(), climbing.frame(), pickup_flight.active,actors.heard_alert,holman_activity.snapshot())

@rpc("authority", "unreliable")
func board_sound(at: Vector3, variation: int) -> void:
	if local_audio: ambience.play_board(at, variation)

func _pickup_visual(id: String) -> Node3D:
	if effects.loose_nails.has(id): return effects.loose_nails[id]
	return indoor_visuals[id] if indoor_visuals.has(id) else world.get_object(id)

func _update_pickup_glints(peer:int)->void:
	var feet:Vector3=players[peer].global_position
	var candidates:Array=[]
	if not _intro_active and not _conversation_active and not cinema_party.side_active(peer):
		for id in _nearby_targets(feet):
			var target:Dictionary=outdoor_targets[id]
			if target.action=="pickup" and not target.has("jar") and target.get("zone",OUTDOORS)==zones.get(peer) and feet.distance_squared_to(target_positions[id])<pickup_glints.DISTANCE_SQUARED:
				candidates.append(_pickup_visual(id))
	pickup_glints.update(candidates,feet)

func _credit_pickup(target: String, id: int) -> bool:
	if not target_positions.has(target) or not quests.target_visible(target): return false
	var result: Dictionary = quests.interact(target,id)
	if not result.get("ok",false): return false
	var item: String = result.get("item","")
	if target.begins_with("nails_"):
		treasure_pickups.fly(target,id,treasure_pickups.nails_origin(target))
	if quests.CATALOG.data.pickup_messages.has(item) and (item != "EGG" or quests.item_count(item) in [1,3]):
		result["pickup_message"] = quests.CATALOG.data.pickup_messages[item]
	stealth_recovery.record(target,str(result.get("item","")),players[id].companion)
	if id == 1 and side_cinema.is_playing():
		ambience.on_action(result)
		_show_courage_award(id,result)
	else: _deliver(id,result)
	return true

func _collect_touching(id: int, at: Vector3) -> void:
	var changed := false
	for target in _nearby_targets(at):
		var item: Dictionary = outdoor_targets[target]
		if item.layer != "QUEST_PICK_UPS" and item.get("item","") not in ["SILVER","COURAGE","HEALTH","STONES"]: continue
		if item.get("zone",OUTDOORS) != zones.get(id): continue
		var origin: Vector3 = target_positions[target]
		if item.item in ["COURAGE","SILVER"]:
			pickup_flight.consider(target, origin, id, at, item.get("vacuum",false))
			continue
		var offset := origin - at
		var nails: bool = item.has("jar")
		var reach_squared := 1.30*1.30 if nails else .55
		if Vector2(offset.x,offset.z).length_squared() > reach_squared or offset.y < -.65 or offset.y > (1.05 if nails else 1.9): continue
		if nails and not quests._clear_sight(at+Vector3.UP*.62,origin+Vector3.UP*.16,id): continue
		changed = _credit_pickup(target,id) or changed
	if changed:
		_refresh_targets()
		_share_story()

func _respawn_at(id: int, at: Vector3) -> void:
	ropes.release(id)
	climbing.release(id)
	quests.reset_travel(id)
	var p: Node = players[id]
	p.traversal.reset()
	p.velocity = Vector3.ZERO
	p.global_position = at
	p.snapshot_position = at
	if id != 1: relocate.rpc_id(id, at)

@rpc("authority", "reliable")
func relocate(at: Vector3) -> void:
	var p: Node = players.get(multiplayer.get_unique_id())
	if p:
		p.global_position = at
		p.snapshot_position = at

@rpc("authority","call_remote","unreliable_ordered",2)
func poses(frames: Dictionary, server_clock: float, rope_poses: Dictionary, push_position: Vector3, wall_poses: Dictionary, flights: Dictionary = {}, heard: Dictionary = {}, guard_state: Array = []) -> void:
	holman_activity.restore(guard_state,server_clock)
	pickup_flight.restore(flights, _pickup_visual)
	actors.heard_alert = heard
	world.set_push_position(push_position)
	ropes.apply_frame(rope_poses)
	climbing.apply_frame(wall_poses)
	level_time = lerpf(level_time,server_clock,0.15) if absf(level_time-server_clock)<0.4 else server_clock
	for id in frames:
		var p: Node = players.get(id)
		if p and zones.get(id) == frames[id][9]:
			p.sneaking = frames[id][4]
			p.climb_axis = frames[id][5]
			pushing[id] = frames[id][6]
			p.traversal.mode = frames[id][7]
			if p.traversal.timeline_clip() and frames[id].size()>11:
				p.traversal.elapsed=frames[id][11]
			if frames[id].size()>12:p.traversal.charge_remaining=float(frames[id][12])
			p.vault_ready = frames[id][8]
			p.climb_side = float(frames[id][10]) if frames[id].size()>10 else 0.0
			p.receive_pose(frames[id][0], frames[id][1], frames[id][2], frames[id][3])

func _connected_guests() -> PackedInt32Array:
	var result := PackedInt32Array()
	var transport := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not transport or transport.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED: return result
	for id in multiplayer.get_peers():
		if not players.has(id): continue
		var remote := transport.get_peer(id)
		if remote and remote.get_state() == ENetPacketPeer.STATE_CONNECTED: result.append(id)
	return result

func _share_story() -> void:
	if not multiplayer.is_server(): return
	_update_hobbiton_journal()
	var guests := _connected_guests()
	if guests.is_empty(): return
	var state := _state()
	for peer in guests: story.rpc_id(peer,state)

func _state() -> Dictionary:
	return {"golf":golf.snapshot(),"hoods":satchel.hoods.duplicate(),"outfits":satchel.outfits.duplicate(),"rack_hat":satchel.hat_snapshot(),"masks":satchel.masks.duplicate(),"resident_clocks":actors.residents.clocks.duplicate(true),"pony":pony.snapshot(),"provisions_scene":cinema_party.provisions_frame(),"holman_activity":holman_activity.snapshot(),"stealth_recovery":stealth_recovery.frame(),"post":post.snapshot(),"lock_sessions":quests.lock_views(),"pebbles":pebbles.snapshot(),"field_album":field_album.snapshot(),"delivery":delivery.snapshot(),"orchard":orchard.snapshot(),"weapons":ranged.selections.duplicate(true),"quests":quests.snapshot(), "staff":_staff_taken, "staff_selection":staff_selection.duplicate(), "talked":_gandalf_talked, "zones":zones.duplicate(), "intro":_intro_active, "time":_intro_total_elapsed, "talking":_conversation_active, "listener":conversation_peer, "talk_elapsed":_conversation_elapsed, "clock":level_time, "finale":finale_started,"finale_role":finale_role, "saved_pedestal":saved_pedestal, "push":world.get_push_position()}

@rpc("authority","reliable")
func story(state: Dictionary) -> void:
	satchel.restore(state.get("hoods",{}),state.get("rack_hat",{}),state.get("masks",{}),state.get("outfits",{}))
	if not players.has(multiplayer.get_unique_id()): return
	level_time = float(state.get("clock", level_time))
	actors.residents.clocks = state.get("resident_clocks",{}).duplicate(true)
	holman_activity.restore(state.get("holman_activity",[]),level_time)
	_set_saved_pedestal(str(state.get("saved_pedestal","")))
	world.set_animation_time(level_time)
	if state.has("push"): world.set_push_position(state.push)
	quests.restore(state.quests)
	if not multiplayer.is_server():cinema_party.mirrored_provisions=state.get("provisions_scene",{})
	if not multiplayer.is_server():stealth_recovery.mirror(state.get("stealth_recovery",{}))
	if not multiplayer.is_server():quests.guest_locks=state.get("lock_sessions",{}).duplicate(true)
	orchard.restore(state.get("orchard",{}))
	delivery.restore(state.get("delivery",{}))
	field_album.restore(state.get("field_album",{}))
	pebbles.restore(state.get("pebbles",{}))
	golf.restore(state.get("golf",{}))
	pony.restore(state.get("pony",{}))
	post.restore(state.get("post",{}))
	_update_hobbiton_journal()
	if load_in_progress:
		treasure_pickups.clear_flights()
		pickup_flight.restore({}, _pickup_visual)
		_creaks.clear()
		_last_grounded.clear()
		actors.heard_alert.clear()
	_refresh_targets()
	zones=state.zones.duplicate()
	if state.intro:
		if not _intro_active: _begin_intro_sequence()
		_intro_total_elapsed = float(state.time)
		_update_intro_camera()
		_update_intro_bilbo_root()
		_update_intro_gandalf(0)
		_play_intro_cue()
	elif not state.intro and _intro_active:
		_finish_intro_sequence()
	chest_motion.set_open(state.staff,load_in_progress or connecting)
	_staff_taken = state.staff
	ranged.selections = state.get("weapons",{}).duplicate(true)
	staff_selection = state.get("staff_selection",{}).duplicate()
	if not state.has("staff_selection") and _staff_taken:
		# Saves made before weapon selection always displayed the acquired stick.
		for id in players: staff_selection[id] = true
	_gandalf_talked = state.talked
	_staff_available = not _staff_taken and not state.intro
	_staff.visible = _staff_available
	_staff_area.set_deferred("monitoring", _staff_available)
	if state.talking and not _conversation_active:
		conversation_peer = int(state.get("listener",1))
		_start_gandalf_conversation()
		_conversation_elapsed = minf(float(state.get("talk_elapsed",0.0)), _conversation_line_duration)
		if conversation_camera and local_audio and voice.playing: voice.seek(_conversation_elapsed)
		if conversation_camera:_sample_conversation_camera()
	elif not state.talking and _conversation_active:
		_conversation_elapsed = float(state.get("talk_elapsed", 0.0))
		_end_gandalf_take()
	zones = state.zones.duplicate()
	for id in players:_equip_member(id)
	var local_zone: String = zones.get(multiplayer.get_unique_id(), INDOORS)
	if (local_zone == INDOORS) != _in_bag_end: _set_zone(local_zone)
	else: _update_zone_objective()
	var start := float(state.get("finale", -1.0))
	if start >= 0 and not finale: _begin_finale(start,str(state.get("finale_role","bilbo")))
	elif start>=0. and finale and finale_role!=str(state.get("finale_role","bilbo")):
		finale_role=str(state.get("finale_role","bilbo"))
		preload("res://campaign/interface/wardrobe.gd").stage(finale._doubles[finale.BILBO],finale_role)
	elif start < 0 and finale: _end_finale()

func _set_saved_pedestal(guid: String) -> void:
	saved_pedestal = guid
	world.light_saved_pedestal(guid)

func _use_pedestal(peer: int, guid: String) -> void:
	var previous := saved_pedestal
	_set_saved_pedestal(guid)
	if _write_chapter_save():
		checkpoints[peer] = players[peer].global_position
		_share_story()
	else:
		_set_saved_pedestal(previous)
	if peer != 1: _deliver(peer,{"text":feedback})

func _save_game() -> void:
	_write_chapter_save()

func _write_chapter_save() -> bool:
	if not multiplayer.is_server():
		_notice("Мир сохраняет ведущий")
		return false
	var temporary := save_path + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if not file:
		_notice("Не удалось создать файл сохранения")
		return false
	var state := _state()
	state["orchard"] = orchard.snapshot(false)
	state["resident_clocks"] = actors.residents.saved_clocks(level_time)
	state["delivery"] = delivery.snapshot(false)
	state["field_album"] = field_album.snapshot(false)
	state["pebbles"] = pebbles.snapshot(false)
	state["golf"] = golf.snapshot(false)
	state["pony"] = pony.snapshot(false)
	state["post"] = post.snapshot(false)
	state.erase("lock_sessions")
	state.erase("stealth_recovery")
	var carrier_id: int = quests.carrier()
	if players.has(carrier_id) and zones.get(carrier_id) == OUTDOORS:
		var drop := _churn_drop_position(players[carrier_id],false)
		if drop.is_finite(): state.quests.flags["churn_ground"] = [drop.x,drop.y,drop.z]
	state["position"] = players[1].global_position
	state["zone"] = zones[1]
	state["positions"] = {}
	state["party_roles"] = {}
	for id in players:
		state.positions[id] = players[id].global_position
		state.party_roles[id] = players[id].companion
	file.store_var(state)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(save_path))
	if error==OK:
		stealth_recovery.commit(state)
		_share_story()
	_notice("Глава сохранена" if error == OK else "Не удалось сохранить главу: " + error_string(error))
	return error == OK

func _prepare_loaded_chapter(_state_data: Dictionary) -> void:
	pass

func _load_game() -> void:
	if not multiplayer.is_server():
		_notice("Мир загружает ведущий")
		return
	var file := FileAccess.open(save_path, FileAccess.READ)
	if not file:
		_notice("Пока нет сохранённой главы")
		return
	var state = file.get_var(false)
	if not valid_chapter_save(state):
		_notice("Не удалось прочитать сохранение главы")
		return
	_apply_chapter_save(state)

func _apply_chapter_save(state:Dictionary) -> void:
	cinema_party.reset()
	if side_cinema.is_playing(): side_cinema.stop()
	_prepare_loaded_chapter(state)
	stealth_recovery.commit(state)
	var saved_zones: Dictionary = state.zones
	var saved_positions: Dictionary = state.get("positions",{})
	for id in players:
		_travel(id, saved_zones.get(id,state.zone if id==1 else zones.get(1,state.zone)))
		var at:Vector3=saved_positions.get(id,state.position)
		if id!=1 and not saved_positions.has(id): at=_party_arrival()
		_respawn_at(id, at)
		checkpoints[id] = players[id].global_position
	state.zones = zones.duplicate()
	load_in_progress = true
	story(state)
	load_in_progress = false
	_refresh_targets(true)
	var carrier := int(state.quests.flags.get("carrier",0))
	if carrier != 0 and not players.has(carrier):
		quests.release_player(carrier)
		_refresh_targets()
	cinema_party.restore_provisions(state.get("provisions_scene",{}))
	_share_story()
	_notice("Глава загружена")

func valid_chapter_save(state:Variant) -> bool:
	return state is Dictionary and state.has_all(["quests","zones","zone","intro","staff","talked","talking","time"]) and state.get("position") is Vector3

# Only join_chapter accepts membership requests in this scene.
@rpc("any_peer","reliable")
func request_spawn(_id: int) -> void:
	pass

func _uses_legacy_skin() -> bool:
	return false

func _add_legacy_visual_instance(asset_path: String, node_name: String, at: Vector3, asset_scale: float, angles: Vector3) -> Node3D:
	if node_name == "Gandalf":
		var wizard := super("res://ch01_actors/char_gandalf_bind.glb", node_name, at, 1.0, angles)
		wizard_motion = _make_motion(wizard)
		wizard_motion.equip_wizard_staff()
		return wizard
	return super(asset_path, node_name, at, asset_scale, angles)

func _make_motion(visual: Node3D):
	var motion = load("res://ch01_actor_motion.gd").new()
	motion.bind(visual)
	return motion

func _setup_motion(id: int) -> void:
	actor_motion[id] = _make_motion(players[id].get_node("BilboOriginalMesh"))

func _sample_bag_pose(motion, clip: String, seconds: float) -> void:
	var length: float = motion.animation_player.get_animation(clip).length
	motion.seek_clip(clip, seconds / length)

func _update_motion() -> void:
	for face in _dialogue_faces.values(): face.clear()
	var intro_seconds := minf(_intro_total_elapsed, (OPENING.data.bilbo.size() - 1) / 30.0)
	for id in actor_motion:
		var p: Node = players[id]
		if id == 1 and _intro_active:
			_sample_bag_pose(actor_motion[id], "ch1cin1_bilbo_Intro", intro_seconds)
			continue
		if pony.riders.has(id):
			if actor_motion[id].active_clip!="mine_cart_idle":actor_motion[id].play_clip("mine_cart_idle",true)
			continue
		if pebbles.pose(id):continue
		if action_until.get(id,-1.0) > level_time:
			actor_motion[id].sync_grip()
			continue
		var clip: String = p.traversal.clip(staff_is_selected(id))
		if clip.is_empty() and p.vault_ready and p.grounded and staff_is_selected(id): clip = "pole_ready"
		if on_native_ladder(id):
			clip = "ladder_idle" if absf(p.climb_axis)<.05 else ("climb_up_ladder" if p.climb_axis<0 else "climb_down_ladder")
		elif is_on_cliff(id):
			if absf(p.climb_side)>.16 and absf(p.climb_axis)<.55:
				clip="climb_right_cliff" if p.climb_side>0 else "climb_left_cliff"
			else:
				clip = "climb_idle_cliff" if absf(p.climb_axis)<0.01 else ("climb_cliff" if p.climb_axis < 0 else "climb_down_cliff")
		elif is_on_rope(id):
			clip = "rope_idle" if absf(p.climb_axis)<0.01 else ("rope_climb_up" if p.climb_axis < 0 else "rope_climb_down")
		elif pushing.get(id,false):
			clip = "push_block_forward"
		elif field_album.model == id:
			clip = field_album.pose_for(id)
		elif quests.carrier() == id or delivery.holder == id:
			clip = "carry_walk" if p.sampled_speed > 0.1 else "carry_idle"
		if clip != "":
			actor_motion[id].traverse(clip,p.sampled_speed,p.traversal.elapsed)
			continue
		actor_motion[id].has_staff = has_equipped_weapon(id)
		actor_motion[id].set_motion(players[id].sampled_speed, players[id].grounded, players[id].sneaking)
	if _intro_active:
		_sample_bag_pose(wizard_motion, "ch1cin1_gandalf_Intro", intro_seconds)
	elif _conversation_active:
		_sample_bag_pose(wizard_motion, "IdleConversation", _conversation_elapsed)
	else:
		if wizard_motion.active_clip != "Idle": wizard_motion.play_clip("Idle", true)
	_sample_bag_faces()

func _sample_bag_faces() -> void:
	if _intro_active:
		var frame := floori(_intro_total_elapsed*30.0 + 0.00001)
		for actor in _last_actor_cue:
			var index: int = _last_actor_cue[actor]
			if index < 0: continue
			var cue: Dictionary = OPENING.data.voices[index]
			var rig: Skeleton3D = wizard_motion.skeleton if actor == "gandalf" else actor_motion[1].skeleton
			_dialogue_faces[actor].apply(rig,BAG_END_FACES.data.poses[actor],LanguageSettings.voice_envelope(cue.id,BAG_END_FACES.data.voices[cue.id]),frame-int(cue.frame))
	elif _conversation_active and voice.stream:
		var sample := voice.stream.resource_path.get_file().get_basename().to_upper()
		if not BAG_END_FACES.data.voices.has(sample): return
		_dialogue_faces.gandalf.apply(wizard_motion.skeleton,BAG_END_FACES.data.poses.gandalf,LanguageSettings.voice_envelope(sample,BAG_END_FACES.data.voices[sample]),floori(_conversation_elapsed*30.0+0.00001))

