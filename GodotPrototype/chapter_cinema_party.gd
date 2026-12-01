extends Node
## The server owns one ballot per authored take, and counts only peers in its audience.
const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const SKIPS:=["skip","skip_intro","finish_gandalf","skip_finale","skip_side","skip_line"]
var game
var generation:=0
var ballots:={}
var last_sent:={}
var local_ballot:={}
var side:={}
var mirrored_provisions:Dictionary={}
var side_serial:=0
var shown_side:=-1
var changing:=false
var frozen:={}
var cast:=preload("res://chapter_cinema_cast.gd").new()

func _ready() -> void:
	game=get_parent()
	cast.name="CompanionsOnSet"
	add_child(cast)
	set_process(true)

func _process(_delta:float) -> void:
	if shown_side>=0 and not game.connecting and game.side_cinema.is_playing() and not game.side_cinema.camera.current:
		game.side_cinema.camera.make_current()
	if multiplayer.is_server() and not game.connecting:
		if not side.is_empty() and (not _in_hobbiton() or game.level_time>=side.start+side.duration):
			_next_side()
		refresh()

func _in_hobbiton() -> bool:
	return not game.has_method("_mission_cinema") or not is_instance_valid(game.mission)

func _audience(zone:String)->Array:
	var roster:Array=[]
	var online:=multiplayer.get_peers()
	for id in game.players:
		if id!=1 and not online.has(id):continue
		if zone=="*" or game.zones.get(id)==zone:roster.append(id)
	roster.sort()
	return roster

func _describe()->Dictionary:
	var now:={}
	if not _in_hobbiton():
		if game._mission_cinema():
			var m=game.mission
			var identity:String=m.scene_id if game.chapter_id=="ch00" else m._cinema+"/"+str(m._scene_number)
			now.mission=[game.chapter_id+"/"+identity,game.chapter_id,"skip"]
		return now
	if game._intro_active:now.bag=["opening",game.INDOORS,"skip_intro"]
	elif game._conversation_active:now.bag=["gandalf/"+str(game.conversation_peer)+"/"+str(game._staff_taken),game.INDOORS,"finish_gandalf"]
	if game.finale_started>=0.:now.finale=["inn/"+str(game.finale_started),"*","skip_finale"]
	elif not side.is_empty():now.outdoor=[str(side.serial),side.zone,"skip_side" if side.result.has("cinema") else "skip_line"]
	return now

func start_side(peer:int,result:Dictionary)->bool:
	if not _in_hobbiton() or not game.players.has(peer) or game.zones.get(peer)!=game.OUTDOORS:return false
	var name_in_source:=str(result.get("cinema",""))
	var cinematic:bool=game.side_cinema.DATA.data.scenes.has(name_in_source)
	if not cinematic and result.get("lines",[]).is_empty():return false
	if not side.is_empty():return true
	var queue:Array=[]
	if cinematic:
		var scene:={"cinema":name_in_source}
		if result.has("speaker_guid"): scene["speaker_guid"]=result.speaker_guid
		if result.has("stealth_zone"):
			scene["stealth_zone"]=result.stealth_zone
			scene["respawn"]=result.respawn
		queue.append(scene)
		for film in result.get("cinema_queue",[]):
			if game.side_cinema.DATA.data.scenes.has(film):queue.append({"cinema":film})
	else:
		var voices:Array=result.get("voices",[])
		for i in result.lines.size():
			queue.append({"lines":[result.lines[i]],"voices":[voices[i] if i<voices.size() else ""],"speaker_guid":result.get("speaker_guid","")})
	side={"lead":peer,"role":game.players[peer].companion,"zone":game.OUTDOORS,"queue":queue}
	_next_side()
	refresh()
	return true

func lead_for(role:String)->int:
	if role=="bilbo":role=""
	for id in game.players:
		if game.players[id].companion==role:return id
	return 0

func _next_side()->void:
	if side.is_empty():return
	var previous_speaker := str(side.get("result",{}).get("speaker_guid",""))
	var schedule_changed:bool = game.actors.set_resident_conversation(previous_speaker,game.level_time,0.)
	if _in_hobbiton() and side.get("result",{}).get("cinema","")=="HideSeek":
		var lead:=lead_for(side.role)
		if game.players.has(lead):game.finish_hide_seek_intro(lead)
	if side.queue.is_empty() or not _in_hobbiton():
		var finished:Dictionary=side.get("result",{})
		var role:=str(side.role)
		side={}
		if _in_hobbiton() and finished.get("cinema","")=="Bombur3Done" and game.quests.finish_bombur_dialogue():
			game._share_story()
		if _in_hobbiton() and finished.has("stealth_zone"):game.stealth_recovery.caught(game,role,finished)
	else:
		var line:Dictionary=side.queue.pop_front()
		side_serial+=1
		side.serial=side_serial
		side.start=game.level_time
		side.result=line
		if line.has("cinema"):
			side.duration=float(game.side_cinema.DATA.data.scenes[line.cinema].duration)
		else:
			var id:=str(line.voices[0]).to_upper()
			var path:="res://ch01_voice/"+id+".ogg"
			var seconds := LanguageSettings.shared_voice_duration(path) if id.is_valid_identifier() else 0.0
			side.duration=maxf(2.2,seconds+.25) if seconds>0.0 else clampf(str(line.lines[0]).length()/16.,2.6,11.)
		if game.actors.set_resident_conversation(str(line.get("speaker_guid","")),side.start,side.duration):
			schedule_changed = true
	if schedule_changed: game._share_story()

func side_active(peer:int)->bool:
	if multiplayer.is_server():return not side.is_empty() and game.zones.get(peer)==side.zone
	return local_ballot.get("group","")=="outdoor" and peer==multiplayer.get_unique_id()

func handle_key(key:Key)->bool:
	var action:=str(local_ballot.get("action",""))
	if action.is_empty():return false
	var matches:=key in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE] or (key==KEY_SPACE and action in ["skip","skip_intro","finish_gandalf"]) or (key==KEY_E and action=="skip_line")
	if not matches:return false
	route(action,multiplayer.get_unique_id())
	game.get_viewport().set_input_as_handled()
	return true

func route(action:String,peer:int)->bool:
	if not SKIPS.has(action):return false
	if not multiplayer.is_server():
		if local_ballot.get("action","")==action:
			vote.rpc_id(1,int(local_ballot.token))
		return true
	refresh()
	for group in ballots:
		var b:Dictionary=ballots[group]
		if b.action==action and b.people.has(peer):
			_cast(peer,b.token)
			break
	return true

@rpc("any_peer","reliable")
func vote(token:int)->void:
	if not multiplayer.is_server():return
	refresh()
	_cast(multiplayer.get_remote_sender_id(),token)

func _cast(peer:int,token:int)->void:
	for b:Dictionary in ballots.values():
		if b.token!=token or not b.people.has(peer) or b.votes.has(peer):continue
		b.votes[peer]=true
		refresh()
		break

func refresh()->void:
	if changing or not is_instance_valid(game) or not multiplayer.is_server():return
	changing=true
	var current:=_describe()
	for key in ballots.keys():
		if not current.has(key):ballots.erase(key)
	var targets:={}
	var skip_group:=""
	for key in current:
		var description:Array=current[key]
		if not ballots.has(key) or ballots[key].identity!=description[0]:
			generation+=1
			ballots[key]={"token":generation,"identity":description[0],"action":description[2],"votes":{}}
		var b:Dictionary=ballots[key]
		b.people=_audience(description[1])
		for id in b.votes.keys():
			if not b.people.has(id):b.votes.erase(id)
		if not b.people.is_empty() and b.votes.size()==b.people.size():skip_group=key
		for peer in b.people:
			targets[peer]={"group":key,"token":b.token,"action":b.action,"total":b.people.size(),"votes":b.votes.size(),"mine":b.votes.has(peer)}
			if key=="outdoor":targets[peer].side={"serial":side.serial,"result":side.result,"role":side.role,"lead":lead_for(side.role),"remaining":side.queue,"start":side.start,"duration":side.duration}
	_hold_outdoor(targets)
	for id in last_sent.keys():
		if not game.players.has(id):last_sent.erase(id)
	for id in game.players:
		if id!=1 and not game._connected_guests().has(id):continue
		var packet:Dictionary=targets.get(id,{})
		if last_sent.has(id) and last_sent[id]==packet:continue
		last_sent[id]=packet.duplicate(true)
		var offset:float=maxf(0.,game.level_time-float(side.get("start",game.level_time)))
		if id==1:status(packet,offset)
		else:status.rpc_id(id,packet,offset)
	changing=false
	if not skip_group.is_empty():
		var action:String=ballots[skip_group].action
		ballots.erase(skip_group)
		if skip_group=="outdoor":_next_side()
		else:game.commit_cinema_skip(action)
		refresh()

func _hold_outdoor(targets:Dictionary)->void:
	for id in frozen.keys():
		if targets.get(id,{}).get("group","")=="outdoor":continue
		if game.players.has(id) and not targets.has(id):
			game.players[id].set_controls_enabled(frozen[id])
		frozen.erase(id)
	for id in targets:
		if targets[id].group=="outdoor" and not frozen.has(id):
			frozen[id]=game.players[id].controls_enabled
			game.players[id].set_controls_enabled(false)

@rpc("authority","reliable")
func status(packet:Dictionary,offset:float)->void:
	local_ballot=packet
	var info:Dictionary=packet.get("side",{})
	var serial:=int(info.get("serial",-1))
	if serial!=shown_side:
		if shown_side>=0:game.end_shared_side()
		shown_side=serial
		if serial>=0:game.present_shared_side(info.result,info.lead,offset,info.role)
	game.hud.show_skip_ballot(packet)

func provisions_frame()->Dictionary:
	if side.get("result",{}).get("cinema","")!="Bombur3Done" or game.quests.is_completed("PROVISIONS"):
		return {}
	return {"start":side.start,"role":side.role}

func restore_provisions(info:Dictionary)->void:
	if info.is_empty() or not _in_hobbiton() or game.quests.is_completed("PROVISIONS"):return
	side_serial+=1
	var role:=str(info.role)
	var duration:=float(game.side_cinema.DATA.data.scenes.Bombur3Done.duration)
	side={"serial":side_serial,"result":{"cinema":"Bombur3Done"},"queue":[],"start":float(info.start),
		"duration":duration,"lead":lead_for(role),"role":role,"zone":game.OUTDOORS}
	refresh()

func recover_authority()->void:
	# On promotion the transport has new peer IDs; keep the film's time but
	# create a new ballot. The old viewers cannot vote in the new session.
	var info:Dictionary=local_ballot.get("side",{})
	generation=maxi(generation,int(local_ballot.get("token",0)))
	ballots.clear()
	last_sent.clear()
	frozen.clear()
	cast.clear()
	if not info.is_empty() and _in_hobbiton():
		side_serial=maxi(side_serial,int(info.serial))
		side={"serial":info.serial,"result":info.result,"queue":info.remaining.duplicate(true),"start":info.start,"duration":info.duration,"lead":lead_for(info.role),"role":info.role,"zone":game.OUTDOORS}
		if game.side_cinema.is_playing():game.side_cinema.camera.make_current()
	elif not mirrored_provisions.is_empty():restore_provisions(mirrored_provisions)
	elif game._intro_active and is_instance_valid(game._intro_camera):game._intro_camera.make_current()
	elif game._conversation_active and is_instance_valid(game.conversation_camera):
		game._place_gandalf_listener(game.conversation_peer)
		game._stage_bag_cast(game.conversation_peer)
		game.conversation_camera.make_current()
	elif is_instance_valid(game.finale):game.finale.camera.make_current()
	elif not _in_hobbiton() and game._mission_cinema():
		var camera:Camera3D=game.mission.film._camera if game.chapter_id=="ch00" else game.mission.director.camera
		if is_instance_valid(camera):camera.make_current()
	refresh()

func reset()->void:
	side={}
	mirrored_provisions={}
	_hold_outdoor({})
	cast.clear()
	ballots.clear()
	last_sent.clear()
	if shown_side>=0:game.end_shared_side()
	shown_side=-1
	local_ballot={}
	if game and game.hud:game.hud.show_skip_ballot({})

