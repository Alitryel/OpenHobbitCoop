extends RefCounted
const Lock:=preload("res://ch01_quest_lock.gd")
const Chest:=preload("res://opening_chest.gd")
var world:Node3D
var motions:={}
var opened:={}
var attempts:={}
var remote:={}
var records:Dictionary
func setup(stage:Node3D) -> void:
	world=stage
	records=world.STORY.data.chests
	for id:String in records:
		var body:Node3D=world.get_object(id)
		if not body:continue
		var visual:MeshInstance3D=body.get_child(0)
		var original:Mesh=visual.mesh
		var gold:=false
		var black:=false
		for i in original.get_surface_count():
			var mat:=original.surface_get_material(i) as StandardMaterial3D
			if mat and mat.albedo_texture:
				var name:=mat.albedo_texture.resource_path.to_lower()
				gold=gold or "gold" in name
				black=black or "black" in name
		visual.hide()
		for c in body.get_children():
			if c is CollisionShape3D:c.disabled=true
		var lid:=Chest.new()
		lid.setup(body,null,Chest.BLACK_MODEL if black else Chest.MODEL)
		motions[id]=lid
		if gold:
			for part:MeshInstance3D in lid.visual.find_children("*","MeshInstance3D",true,false):
				for i in part.mesh.get_surface_count():
					part.set_surface_override_material(i,original.surface_get_material(mini(i,original.get_surface_count()-1)))

func nearest(at:Vector3,limit:float) -> String:
	var hit:=""
	for id:String in motions:
		if opened.has(id):continue
		var d:float=world.get_object(id).global_position.distance_to(at)
		if d<limit:hit=id;limit=d
	return hit

func owned(peer:int)->String:
	var owners:Dictionary=attempts if world.multiplayer.is_server() else remote
	for id:String in owners:
		if int(owners[id].peer)==peer:return id
	return ""

func view(peer:int)->Dictionary:
	var id:=owned(peer)
	if id=="":return {}
	return Lock.view(attempts[id],roundi(world._age*1000)) if world.multiplayer.is_server() else remote[id]

func open(id:String,peer:int)->Dictionary:
	if opened.has(id) or not records.has(id):return {}
	var row:Dictionary=records[id]
	if int(row.pins)==0:return claim(row)
	if attempts.has(id):return {"text":"Механизм уже открыт для взлома."}
	var old:=owned(peer)
	if old!="":attempts.erase(old)
	var attempt:=Lock.begin(row,roundi(world._age*1000))
	attempt.peer=peer;attempts[id]=attempt
	return {"text":Lock.instructions(int(row.pins))}

func valid(peer:int,player:Node3D,cmd:String)->bool:
	var id:=owned(peer)
	if id=="" or world.cinematic_active():return false
	return cmd=="lock_cancel" or (cmd=="lock_key" and world.supply_count("Skeleton Key")>0 and world.nearest_action(player)==id)

func operate(peer:int,player:Node3D,cmd:String,serial:int,revision:int,age:int)->Dictionary:
	var id:=owned(peer)
	if id=="" or not attempts.has(id) or world.cinematic_active():return {}
	var a:Dictionary=attempts[id]
	if serial!=a.serial or revision!=a.revision:return {}
	if cmd=="cancel":return cancel(id)
	if world.nearest_action(player)!=id:return {}
	var clock:=roundi(world._age*1000)
	var outcome:="opened"
	if clock>=int(a.deadline):outcome="failed"
	elif cmd=="key":
		if not valid(peer,player,"lock_key"):return {}
		world.get_parent().quests._give("SKELETON KEY",-1)
	elif cmd=="press":outcome=Lock.press(a,clock,age)
	else:return {}
	if outcome=="ignore":return {}
	if outcome in ["next","miss"]:return {"lock_outcome":outcome}
	attempts.erase(id)
	if outcome=="failed":return trap(peer,id,player)
	var res:=claim(records[id]);res.lock_outcome="opened";return res

func cancel(id:String)->Dictionary:
	attempts.erase(id)
	return {"lock_outcome":"cancel","text":"Вы отошли от замка."}

func trap(peer:int,id:String,player:Node3D)->Dictionary:
	var res:={"lock_outcome":"failed","text":"Ловушка сработала. Сундук остался закрыт."}
	if int(records[id].damage)==4:
		var origin:Vector3=world.get_object(id).global_position
		res.lock_explosion=origin+origin.direction_to(player.global_position)*.51+Vector3.UP*1.445
		world.combat.damage(peer,1)
		if world.combat.health(peer)<=0:
			world.combat.vitals[peer]=world.combat.capacity
			res.respawn={peer:world.checkpoint()}
	return res

func claim(row:Dictionary)->Dictionary:
	if opened.has(row.id):return {}
	opened[row.id]=true
	motions[row.id].set_open(true)
	var silver:=0
	var summary:=PackedStringArray()
	for item:String in row.contents:
		var n:int=row.contents[item]
		if item.begins_with("CoinBag"):silver+=n*item.trim_prefix("CoinBag").to_int()
		elif item=="Coin":silver+=n
		else:
			world.get_parent().quests._give(item.to_upper(),n)
			summary.append("лечебное зелье" if item=="Health Potion" else "свиток метания камней")
	world.loot.silver+=silver
	if silver>0:summary.append("%d серебряных пенни"%silver)
	return {"text":"В сундуке — "+", ".join(summary)+".","shared_supply":true,"party_notice":true}

func update(members:Dictionary)->Dictionary:
	var results:={}
	for id in attempts.keys():
		var a:Dictionary=attempts[id]
		var peer:=int(a.peer);var player:Node3D=members.get(peer)
		if not player or world.get_object(id).global_position.distance_to(player.global_position)>2.8:
			results[peer]=cancel(id)
		elif world._age*1000>=a.deadline:
			attempts.erase(id);results[peer]=trap(peer,id,player)
	return results

func state()->Dictionary:
	var views:={}
	for id:String in attempts:views[id]=Lock.view(attempts[id],roundi(world._age*1000))
	return {"opened":opened.duplicate(),"locks":views}

func restore(data:Dictionary)->void:
	if data.is_empty():return
	attempts.clear()
	remote=data.get("locks",{}).duplicate(true) if not world.multiplayer.is_server() else {}
	var changed:Dictionary=data.get("opened",{})
	if opened!=changed:
		for id:String in motions:
			if opened.has(id)!=changed.has(id):motions[id].set_open(changed.has(id),true)
		opened=changed.duplicate()

