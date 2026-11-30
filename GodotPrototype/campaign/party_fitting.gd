extends RefCounted

const ROLES := ["bilbo","dwarf","gardener","miller"]
const FEATURE := "debug_wardrobe"
var game
var customized:=false
var host_allows:=false

func _init(chapter:Node)->void:
	game=chapter

func enabled()->bool:
	return OS.has_feature(FEATURE) and (game.multiplayer.is_server() or host_allows)

func free_for(id:int,role:String)->bool:
	if role not in ROLES:return false
	for other:int in game.players:
		if other!=id and game.satchel.role(other)==role:return false
	return not game.continuity.role_reserved(role)

func change(id:int,role:String)->void:
	if not game.multiplayer.is_server() or not enabled() or not game.satchel._can_open(id):return
	if not free_for(id,role) or game.satchel.role(id)==role:return
	customized=true
	apply_role(id,role)
	game._share_story()

func apply_role(id:int,role:String)->void:
	if not game.players.has(id) or role not in ROLES or game.satchel.role(id)==role:return
	game.players[id].set_appearance(role)
	game.satchel.dress(id)
	game._equip_member(id)

func roles()->Dictionary:
	var result:={}
	for id:int in game.players:result[id]=game.satchel.role(id)
	return result

func receive(state:Dictionary)->void:
	if game.multiplayer.is_server():return
	host_allows=state.get("role_picker_enabled",false)
	customized=state.has("selected_party_roles")
	for id:int in state.get("selected_party_roles",{}):
		apply_role(id,state.selected_party_roles[id])

func restore_save(state:Dictionary)->void:
	if not customized and not state.has("selected_party_roles"):return
	customized=true
	var desired:Dictionary=state.get("selected_party_roles",{}).duplicate()
	if desired.is_empty():
		var original:Dictionary=state.get("party_roles",{1:""})
		for id:int in original:
			desired[id]="bilbo" if str(original[id]).is_empty() else original[id]
	var available:=ROLES.duplicate()
	var seats:={}
	# Restore returning peers first. A replacement guest may have a new ENet ID.
	for id:int in game.players:
		var saved=desired.get(id)
		if saved in available:
			seats[id]=saved
			available.erase(saved)
	for id:int in game.players:
		var current:String=game.satchel.role(id)
		if not seats.has(id) and current in available:
			seats[id]=current
			available.erase(current)
	for id:int in game.players:
		if not seats.has(id):seats[id]=available.pop_front()
		apply_role(id,seats[id])
	state.selected_party_roles=seats
