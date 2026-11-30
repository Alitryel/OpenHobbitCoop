extends Node3D
## An optional relay. Addresses follow the original NPCs as they move.
const TITLE := "Почта Заселья"
const DESK := Vector3(2.4,0.60,22.4)
const LETTERS := [
	{"guid":"CA3DDD8E_6EB85001","name":"Ханна","clue":"Хозяйке маслобойки на ферме за рекой."},
	{"guid":"CA3DDD8E_6F1AC001","name":"Холберт","clue":"Хозяину поля, где над пугалами кружат вороны."},
	{"guid":"CA3DDD90_04216C00","name":"Бомбур","clue":"Гному у рынка, который собирает провизию для похода."}
]
var game
var letter := -1
var carrier := ""
var scout := ""
var exchanged := false
var all_paired := true
var started_at := 0.0
var best_solo := 0
var best_team := 0
var stand := Node3D.new()
const PostBag := preload("res://ch01_post_bag.gd")
var mailbag := PostBag.new()
var worn_socket: BoneAttachment3D
var bag_role := ""
var worn_bag: PostBag
var wearer: Node3D
var placed := false

func setup(world:Node3D, chapter) -> void:
	game=chapter
	name="ShirePost"
	world.add_child(self)
	add_child(stand)
	stand.position=DESK
	var wood:=StandardMaterial3D.new()
	wood.albedo_texture=preload("res://ch01_world/textures/lvl_htown_wood_d.png")
	var dark:=StandardMaterial3D.new()
	dark.albedo_color=Color("#302015")
	_box(stand,Vector3(0,.46,0),Vector3(.15,.92,.17),wood)
	_box(stand,Vector3(0,.98,0),Vector3(.74,.46,.36),wood)
	var roof:=MeshInstance3D.new()
	var pitched:=PrismMesh.new()
	pitched.size=Vector3(.88,.25,.46)
	roof.mesh=pitched
	roof.position=Vector3(0,1.325,0)
	roof.material_override=wood
	stand.add_child(roof)
	_box(stand,Vector3(0,1.105,.186),Vector3(.48,.043,.016),dark)
	_box(stand,Vector3(.43,1.265,.055),Vector3(.28,.035,.035),wood)
	stand.add_child(mailbag)
	mailbag.name = "SatchelOnPeg"
	mailbag.build(true)
	mailbag.place_on_peg()

func _display_mail(player: Node3D) -> void:
	var role:String=player.companion if is_instance_valid(player) else ""
	if is_instance_valid(worn_socket) and (not is_instance_valid(wearer) or player != wearer or bag_role!=role):
		worn_socket.get_parent().remove_child(worn_socket)
		worn_socket.queue_free()
		worn_socket = null
		worn_bag = null
	wearer = player
	bag_role=role
	if is_instance_valid(player) and not is_instance_valid(worn_socket):
		var rig: Skeleton3D = game.actor_motion[player.peer_id].skeleton
		var joint:=PostBag.JOINT
		var native:=preload("res://campaign/interface/wardrobe.gd").native_visual(player.get_node("BilboOriginalMesh"))
		if native:
			rig=native.find_child("Skeleton3D",true,false)
			joint="HipDummy"
		if rig and rig.find_bone(joint)>=0:
			worn_socket = BoneAttachment3D.new()
			worn_socket.name = "PostPouchSocket"
			worn_socket.bone_name = joint
			rig.add_child(worn_socket)
			worn_bag = PostBag.new()
			worn_socket.add_child(worn_bag)
			worn_bag.build(not player.companion.is_empty())
			worn_bag.fit_to(rig, role, joint)
	var delivered := letter if _active() else 0
	mailbag.visible = not is_instance_valid(player)
	if mailbag.visible: mailbag.set_delivered(delivered)
	if is_instance_valid(worn_bag): worn_bag.set_delivered(delivered)

func _box(parent:Node3D, at:Vector3, size:Vector3, mat:Material) -> MeshInstance3D:
	var shape:=BoxMesh.new()
	shape.size=size
	var mesh:=MeshInstance3D.new()
	mesh.mesh=shape
	mesh.material_override=mat
	mesh.position=at
	parent.add_child(mesh)
	return mesh

func _role(id:int)->String:
	var outfit:String=game.players[id].companion
	return "bilbo" if outfit.is_empty() else outfit

func _outdoors(id:int)->bool:
	return game.players.has(id) and game.zones.get(id)==game.OUTDOORS

func _find(role:String)->int:
	for id:int in game.players:
		if _outdoors(id) and _role(id)==role:return id
	return 0

func _active()->bool:
	return letter>=0 and letter<LETTERS.size()

func _physics_process(_delta:float)->void:
	if not placed and game.world.visible:
		var start:=to_global(DESK+Vector3.UP*3.)
		var ray:=PhysicsRayQueryParameters3D.create(start,start+Vector3.DOWN*14.,1)
		var floor_hit:=get_world_3d().direct_space_state.intersect_ray(ray)
		if not floor_hit.is_empty():
			stand.global_position=floor_hit.position
			placed=true
	var owner:=_find(carrier)
	_display_mail(game.players.get(owner))
	if multiplayer.is_server() and _active() and not game.connecting:
		if not carrier.is_empty() and not owner:
			carrier=""
			scout=""
			exchanged=false
			game._share_story()
		elif not scout.is_empty() and _find(scout)==0:
			scout=""
			game._share_story()

func nearest(peer:int,limit:float)->String:
	if not placed or not _available(peer) or not carrier.is_empty():return ""
	return "mail_take" if stand.global_position.distance_to(game.players[peer].global_position)<minf(limit,1.85) else ""

func take(peer:int)->void:
	if nearest(peer,INF).is_empty():return
	if not _active():
		letter=0
		started_at=game.level_time
		all_paired=true
	carrier=_role(peer)
	scout=""
	exchanged=false
	_announce("Первое письмо. " + LETTERS[letter].clue if letter==0 else str(LETTERS[letter].clue))
	game._share_story()

func _available(id:int)->bool:
	return not get_tree().paused and _outdoors(id) and game.players[id].controls_enabled and not game.players[id].menu_open and not game.cinema_party.side_active(id) and game.finale_started<0.

func _recipient(id:int)->bool:
	var target=game.actors.actor_by_guid(LETTERS[letter].guid)
	return target!=null and game.players[id].global_position.distance_to(target.global_position)<2.8

func _has_partner(id:int)->bool:
	for other:int in game.players:
		if id!=other and _outdoors(other):return true
	return false

func action(id:int)->String:
	if not _active() or carrier.is_empty() or not _available(id):return ""
	var role:=_role(id)
	if role==carrier:
		if (exchanged or not _has_partner(id)) and _recipient(id):return "deliver"
		return ""
	if scout.is_empty() and not exchanged and _recipient(id):return "locate"
	if role==scout and not exchanged:
		var owner:=_find(carrier)
		if owner and game.players[id].global_position.distance_to(game.players[owner].global_position)<2.35:return "pass"
	return ""

func hint(id:int)->String:
	match action(id):
		"locate":return "T — уточнить адрес письма"
		"pass":return "T — принять почтовую сумку"
		"deliver":return "T — вручить письмо"
	return ""

func use_local()->bool:
	var id:=multiplayer.get_unique_id()
	var verb:=action(id)
	if verb.is_empty():return false
	if multiplayer.is_server():interact(id)
	else:use_post.rpc_id(1,letter,verb)
	return true

@rpc("any_peer","reliable")
func use_post(stamp:int,verb:String)->void:
	var id:=multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and stamp==letter and action(id)==verb:interact(id)

func interact(id:int)->void:
	match action(id):
		"locate":
			scout=_role(id)
			_announce("Адрес подтвердили. Встретьтесь с почтальоном и примите сумку клавишей T.")
		"pass":
			carrier=_role(id)
			exchanged=true
			scout=""
			_announce("Сумка передана. Осталось вручить письмо.")
		"deliver":
			if not exchanged:all_paired=false
			var recipient:String=LETTERS[letter].name
			letter+=1
			scout=""
			exchanged=false
			if _active():
				_announce("Письмо доставлено — "+recipient+". Следующая надпись: "+str(LETTERS[letter].clue))
			else:
				var elapsed:=maxi(1,roundi(game.level_time-started_at))
				if all_paired:best_team=elapsed if best_team==0 else mini(best_team,elapsed)
				else:best_solo=elapsed if best_solo==0 else mini(best_solo,elapsed)
				carrier=""
				_announce("Три письма доставлены за "+duration(elapsed)+". Новый рейс ждёт у Бэг-Энда.")
		_:return
	game._share_story()

func _announce(message:String)->void:
	for id:int in game.players:
		if _outdoors(id):game._deliver(id,{"text":message})

static func duration(seconds:int)->String:
	return "%d:%02d" % [seconds/60,seconds%60]

func journal()->Array:
	if letter<0:return []
	var note:=""
	if _active():
		note="Доставлено %d из 3. %s " % [letter,LETTERS[letter].clue]
		if carrier.is_empty():note+="Заберите сумку у почтового ящика."
		elif exchanged:note+="Вручите письмо адресату (T)."
		elif scout.is_empty():note+="Напарник подтверждает адрес (T), принимает сумку вблизи почтальона (T) и вручает письмо (T). В одиночку можно вручить сразу."
		else:note+="Адрес найден. Напарнику нужно подойти к почтальону и принять сумку (T)."
	else:note="Три письма доставлены. У почтового ящика можно начать новый рейс."
	if best_team>0:note+="  Рекорд эстафеты — "+duration(best_team)+"."
	if best_solo>0:note+="  Рекорд свободного маршрута — "+duration(best_solo)+"."
	return [{"id":"shire_post","title":TITLE,"description":note,"status":"active" if _active() else "completed"}]

func snapshot(live:=true)->Dictionary:
	return {"letter":letter,"carrier":carrier if live else "","scout":scout if live else "","exchanged":exchanged if live else false,
		"paired":all_paired,"started_at":started_at,"solo":best_solo,"team":best_team}

func restore(state:Dictionary)->void:
	letter=clampi(int(state.get("letter",-1)),-1,LETTERS.size())
	carrier=str(state.get("carrier",""))
	scout=str(state.get("scout",""))
	exchanged=bool(state.get("exchanged",false))
	all_paired=bool(state.get("paired",true))
	started_at=float(state.get("started_at",0.))
	best_solo=int(state.get("solo",0))
	best_team=int(state.get("team",0))
