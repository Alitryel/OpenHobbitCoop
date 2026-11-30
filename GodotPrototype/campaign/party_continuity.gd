extends Node
## The surviving party keeps the replicated world. ENet assigns peer 1 to every new server.
var game
var ticket := Crypto.new().generate_random_bytes(24).hex_encode()
var expedition := ""
var roster := {}
var reservations := {}
var _reserved_until := 0
var local_id := 0
var elected := 0
var migrating := false
var reconnecting := false
var voluntary := false
var handoff_announced := false
var _awaiting_receipts := {}
var _generation := 0
var _addresses: Array[String] = []
var _standby_port := 40100

func setup(campaign) -> void:
	game = campaign
	name = "PartyContinuity"
	process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(self)

func hosting() -> void:
	if expedition.is_empty(): expedition = Crypto.new().generate_random_bytes(16).hex_encode()
	local_id = 1
	roster[1] = {"ticket":ticket.sha256_text(),"address":""}

func role_reserved(role:String)->bool:
	if Time.get_ticks_msec()>=_reserved_until:return false
	for seat:Dictionary in reservations.values():
		if seat.get("role")==role:return true
	return false

func admit(id:int, key:String, previous:String) -> Dictionary:
	if expedition.is_empty(): hosting()
	if not previous.is_empty() and previous != expedition:
		decline.rpc_id(id)
		return {"denied":true}
	if key.length()>128: return {"denied":true}
	var hash_key := key.sha256_text() if not key.is_empty() else ""
	if Time.get_ticks_msec() >= _reserved_until: reservations.clear()
	var data:Dictionary = reservations.get(hash_key, {})
	reservations.erase(hash_key)
	if data.is_empty() and not reservations.is_empty():
		if game.players.size() + reservations.size() >= game.MAX_PLAYERS:
			decline.rpc_id(id)
			return {"denied":true}
		var reserved_roles := []
		for seat in reservations.values(): reserved_roles.append(seat.role)
		data = {"role":game._companion_for_join(reserved_roles)}
	var transport := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var remote := transport.get_peer(id)
	roster[id] = {"ticket":hash_key,"address":remote.get_remote_address() if remote else ""}
	return data

@rpc("authority","reliable")
func decline() -> void:
	if reconnecting:
		abort_attempt()
	else:
		_offline()
		game.connecting=false
		game.room.open()
		game.room.refresh("Отряд недоступен или ждёт прежних участников. Попробуйте ещё раз.")

func share() -> void:
	if not multiplayer.is_server() or roster.is_empty(): return
	for id in game._connected_guests():
		member_list.rpc_id(id, expedition, roster, game.session_port)

@rpc("authority","reliable")
func member_list(key:String,members:Dictionary,port:int) -> void:
	expedition = key
	roster = members.duplicate(true)
	local_id = multiplayer.get_unique_id()
	_standby_port = port
	reconnecting = false
	migrating = false
	_generation += 1

func record(id:int) -> Dictionary:
	var p = game.players[id]
	var result := {"role":"bilbo" if p.companion == "" else p.companion,
		"at":p.snapshot_position,
		"yaw":p.rotation.y,"zone":game.zones[id],"staff":game.staff_selection.get(id,false),
		"checkpoint":game.checkpoints.get(id,p.global_position),"weapons":{}}
	for chapter in game.titles:
		var slot := "%d/%s" % [id,chapter]
		if game.ranged.selections.has(slot): result.weapons[chapter]=game.ranged.selections[slot]
	if game.mission and game.mission.has_method("health_for") and game.mission.get("combat")!=null:
		result.health = game.mission.health_for(id)
		result.vigour = int(game.mission.combat.vigorous.get(id,0))
	return result

func restore_member(id:int, data:Dictionary) -> void:
	if not data.has("at"):return
	var p = game.players[id]
	p.global_position=data.at
	p.snapshot_position=data.at
	p.rotation.y=data.yaw
	p.snapshot_yaw=data.yaw
	game.checkpoints[id]=data.checkpoint
	game.staff_selection[id]=data.staff
	for chapter in data.weapons: game.ranged.selections["%d/%s" % [id,chapter]]=data.weapons[chapter]
	if data.has("health") and game.mission and game.mission.has_method("health_for") and game.mission.get("combat")!=null:
		game.mission.combat.vitals[id]=data.health
		game.mission.combat.vigorous[id]=int(data.get("vigour",0))
	game._equip_member(id)

func departed(id:int) -> void:
	roster.erase(id)
	if multiplayer.is_server(): share.call_deferred()

func announce() -> void:
	if not multiplayer.multiplayer_peer is ENetMultiplayerPeer or not multiplayer.is_server() or handoff_announced: return
	handoff_announced=true
	multiplayer.multiplayer_peer.refuse_new_connections=true
	game._share_story()
	_awaiting_receipts.clear()
	for id in game._connected_guests():
		_awaiting_receipts[id]=true
		retiring.rpc_id(id)
	multiplayer.multiplayer_peer.host.flush()
	var deadline:=Time.get_ticks_msec()+2600
	while not _awaiting_receipts.is_empty() and Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	handoff_announced=false

@rpc("authority","reliable")
func retiring() -> void:
	received_handoff.rpc_id(1)
	multiplayer.multiplayer_peer.host.flush()
	var generation:=_generation
	await get_tree().create_timer(.32,true).timeout
	if generation==_generation and not voluntary and local_id>1 and not migrating:
		game._lost_connection()

@rpc("any_peer","reliable")
func received_handoff() -> void:
	if multiplayer.is_server() and handoff_announced:
		_awaiting_receipts.erase(multiplayer.get_remote_sender_id())

func _offline() -> void:
	if multiplayer.multiplayer_peer: multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()

func _survivors() -> Array:
	var ids := roster.keys()
	ids.erase(1)
	ids.sort()
	return ids

func recover() -> void:
	if migrating:
		if reconnecting: abort_attempt()
		return
	var ids := _survivors()
	if local_id<=1 or not game.players.has(local_id) or not ids.has(local_id):
		_offline()
		game.connecting=false
		game.room.open()
		game.room.refresh("Не удалось подключиться. Проверьте адрес и порт ведущего.")
		if not game.players.has(1): game._spawn_member(1,game._zone_start(game.INDOORS),game.INDOORS)
		return
	migrating=true
	elected=ids[0]
	var current:Dictionary=record(local_id)
	reservations.clear()
	for id in ids:
		if not game.players.has(id):continue
		var identifier:String=roster[id].ticket
		if not identifier.is_empty(): reservations[identifier]=record(id)
	# Keep quest progress and positions. Transient interactions with a departed member can be resumed nearby.
	var carrier:int=game.quests.carrier()
	var album:Dictionary=game.field_album.snapshot()
	var cask:Dictionary=game.delivery.snapshot()
	var left_home:bool=game.quests._flags.has("left_bag_end_%d" % local_id)
	_offline()
	if local_id != elected and not voluntary:
		game.connecting=true
		begin_reconnect(str(roster[elected].address))
		return
	var old_id:=local_id
	# A flying ball belongs to the expedition. Only the surviving player's
	# unfinished backswing follows their newly assigned peer ID.
	game.golf.holder=1 if game.golf.holder==old_id else 0
	for id in game.players.keys():
		game._release_quest_member(id)
		game._free_member(id)
	game.connecting=false
	if game._conversation_active: game.conversation_peer=1
	game._spawn_member(1,current.at,current.zone,current.role)
	restore_member(1,current)
	game._set_zone(current.zone)
	game.players[1]._camera.make_current()
	if game.mission and game.mission.has_method("set_local_player"):
		game.mission.set_local_player(game.players[1])
	if carrier == old_id:
		game.quests._flags["carrier"] = 1
	elif carrier != 0:
		game._refresh_targets()
	game.quests._flags.erase("left_bag_end_1")
	if left_home: game.quests._flags["left_bag_end_1"]=true
	if album.get("reader",0)==old_id: album.reader=1
	else: album.reader=0
	if album.get("model",0)==old_id: album.model=1
	else: album.model=0
	game.field_album.restore(album)
	if cask.held!=0 and cask.held!=old_id or cask.mode==game.delivery.ROLLING:
		cask=game.delivery.snapshot(false)
	for field in ["held","roller","brake","line_holder","offer","signed_by"]:
		cask[field]=1 if int(cask.get(field,0))==old_id else 0
	game.delivery.restore(cask)
	if game.has_method("_reset_party_votes"): game._reset_party_votes()
	elif game.get_node_or_null("CinemaParty"): game.get_node("CinemaParty").reset()
	roster.clear()
	reservations.erase(ticket.sha256_text())
	_reserved_until=Time.get_ticks_msec()+20000
	local_id=1
	migrating=false
	if not voluntary:
		var opened:=false
		for port in [_standby_port,_standby_port+1]:
			if port<=65535 and game._listen_on(port)==OK:
				opened=true
				break
		hosting()
		var msg:String="Вы стали ведущим · UDP %d" % game.session_port if opened else "Игра продолжена. Откройте сетевой сеанс через F2, когда порт освободится."
		game.hud.lobby_status.text=msg
		if opened:game.hud.lobby_status.text+="\nПри пробросе порта через Porthole откройте свой туннель и отправьте друзьям его код."
		game._notice(msg)
		if game.room.pending:game.room.refresh(msg)
	else:
		roster.clear()
		reservations.clear()
		expedition=""
	voluntary=false
	game._update_location()
	game._sync_pause()
	if not game.chapter_end.phase.is_empty():game.chapter_end.members_changed()

func begin_reconnect(address:String) -> void:
	_addresses.clear()
	if address.begins_with("::ffff:"):address=address.trim_prefix("::ffff:")
	if not address.is_empty():
		_addresses.append(address if _standby_port==game.PORT else "%s:%d" % [address,_standby_port])
		if _standby_port<65535:_addresses.append("%s:%d" % [address,_standby_port+1])
	game.room.open()
	_next_attempt()

func _next_attempt() -> void:
	if not migrating:return
	if _addresses.is_empty():
		reconnecting=false
		game.connecting=false
		game.room.refresh("Ведущий сменился. Введите адрес нового ведущего или адрес нового туннеля.")
		game.room.create.hide()
		game.room.choice.hide()
		return
	var address:String = _addresses.pop_front()
	reconnecting=true
	game._join_game(address)
	game.room.refresh("Переходим к новому ведущему…")
	_generation+=1
	var generation:=_generation
	await get_tree().create_timer(4,true).timeout
	if reconnecting and generation==_generation:abort_attempt()

func abort_attempt() -> void:
	_generation+=1
	reconnecting=false
	_offline()
	_next_attempt.call_deferred()

