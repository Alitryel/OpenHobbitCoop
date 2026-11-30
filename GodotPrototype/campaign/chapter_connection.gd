extends Node
## ENet cannot poll while the main thread instantiates a chapter. Each guest
## returns to the normal disconnect timeout as soon as its scene is ready.
const LOBBY := "lobby"
var revision:=1
var announced:=""
var waiting:Dictionary={}
var expected:=""
var expected_revision:=0
var ready_sent:=false

func _timeout(peer:int,loading:bool)->void:
	var transport:=multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if not transport:return
	var remote:=transport.get_peer(peer)
	if remote:remote.set_timeout(32,60000 if loading else 3500,90000 if loading else 9000)

func connected_to_host()->void:
	expected=""
	expected_revision=0
	ready_sent=false
	waiting.clear()
	_timeout(1,true)

func admit(peer:int,id:String)->void:
	var destination:=id if announced.is_empty() else announced
	waiting[peer]=destination
	_timeout(peer,true)
	expect_scene.rpc_id(peer,destination,revision)

func announce(id:String,peers:PackedInt32Array)->void:
	revision+=1
	announced=id
	for peer:int in peers:admit(peer,id)
	if not peers.is_empty():
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).host.flush()

func entering(id:String,peers:PackedInt32Array)->void:
	if announced!=id:announce(id,peers)
	announced=""

@rpc("authority","reliable")
func expect_scene(id:String,serial:int)->void:
	if serial<=expected_revision:return
	expected=id
	expected_revision=serial
	ready_sent=false
	_timeout(1,true)

func loaded(id:String,serial:int)->void:
	if multiplayer.is_server() or ready_sent or id!=expected or serial!=expected_revision:return
	ready_sent=true
	scene_ready.rpc_id(1,id,serial)
	(multiplayer.multiplayer_peer as ENetMultiplayerPeer).host.flush()

@rpc("any_peer","reliable")
func scene_ready(id:String,serial:int)->void:
	if not multiplayer.is_server() or serial!=revision:return
	var peer:=multiplayer.get_remote_sender_id()
	if waiting.get(peer)!=id:return
	waiting.erase(peer)
	_timeout(peer,false)
	resume_play.rpc_id(peer,id,serial)

@rpc("authority","reliable")
func resume_play(id:String,serial:int)->void:
	if not ready_sent or expected!=id or expected_revision!=serial:return
	expected=""
	_timeout(1,false)
