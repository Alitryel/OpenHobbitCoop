extends RefCounted
## Solo captures reload the most recent save in this run. Online, only the
## caught role's unsaved guarded produce returns to its original placements.
var last_save:Dictionary={}
var anchors:Dictionary={}
var claims:Dictionary={}
var returning:Dictionary={}

func clear()->void:
	last_save.clear()
	anchors.clear()
	claims.clear()
	returning.clear()

func commit(state:Dictionary)->void:
	clear()
	if state.get("campaign",{}).get("chapter","ch01")!="ch01":return
	last_save=state.duplicate(true)
	var roles:Dictionary=state.get("party_roles",{})
	for id in state.get("positions",{}):
		if roles.has(id):anchors[roles[id]]={"at":state.positions[id],"zone":state.zones.get(id,state.zone)}

func record(id:String,kind:String,role:String)->void:
	if kind in ["BERRY","EGG"]:claims[id]=role

func frame()->Dictionary:
	return {"anchors":anchors.duplicate(true),"claims":claims.duplicate(),"returning":returning.duplicate(true)}

func mirror(data:Dictionary)->void:
	anchors=data.get("anchors",{}).duplicate(true)
	claims=data.get("claims",{}).duplicate()
	returning=data.get("returning",{}).duplicate(true)

func caught(game,role:String,scene:Dictionary)->void:
	if not game.multiplayer.multiplayer_peer is ENetMultiplayerPeer and not last_save.is_empty():
		game._apply_chapter_save(last_save.duplicate(true))
		return
	var item:="BERRY" if scene.stealth_zone=="holman" else "EGG"
	var ids:Array=[]
	for id in claims.keys():
		if claims[id]==role and game.outdoor_targets.get(id,{}).get("item")==item:
			ids.append(id)
			claims.erase(id)
	game.quests.return_guarded_pickups(item,ids)
	var v:Array=scene.respawn
	var fallback:Vector3=game.world.source_to_world(Vector3(v[0],v[1],v[2]))
	returning[role]=anchors.get(role,{"at":fallback,"zone":game.OUTDOORS})
	var peer:int=game.cinema_party.lead_for(role)
	if game.players.has(peer):resume(game,peer)
	game._refresh_targets()
	game._share_story()

func resume(game,peer:int)->void:
	var role:String=game.players[peer].companion
	if not returning.has(role):return
	var point:Dictionary=returning[role]
	returning.erase(role)
	if game.zones.get(peer)!=point.zone:game._travel(peer,point.zone)
	game._respawn_at(peer,point.at)
