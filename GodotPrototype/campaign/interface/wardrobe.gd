extends RefCounted

const Clothes := preload("res://campaign/interface/travelling_clothes.gd")
const Hood := preload("res://campaign/interface/hood.gd")
const Hat := preload("res://campaign/interface/rack_hat.gd")
const Masks := preload("res://campaign/interface/masquerade.gd")
const Balin := preload("res://party_arms/balin_rig.gd")
const Brother := preload("res://party_arms/brother_rig.gd")
const COMPANIONS := {"dwarf":Balin.SCENE,"gardener":Brother.KILI,"miller":Brother.FILI}

static func player_role(player:Node)->String:
	if not is_instance_valid(player) or not ("companion" in player):return "bilbo"
	return str(player.companion) if COMPANIONS.has(player.companion) else "bilbo"

static func apply(visual:Node3D,role:String,id:String,outfit:String="")->void:
	var native:=native_visual(visual)
	if native:visual=native
	Hood.dress(visual,role,id=="hood")
	Hat.wear(visual,role,id=="hat")
	Masks.wear(visual,role,id)
	Hood.tuck_hair(visual,role,not id.is_empty() and id!="bare",id)
	Clothes.wear(visual,role,outfit,id=="hood")

static func body(visual:Node3D)->MeshInstance3D:
	var native:=native_visual(visual)
	if native:visual=native
	return visual.find_child("CharacterMesh",true,false) as MeshInstance3D

static func native_visual(visual:Node3D)->Node3D:
	var bridge:=visual.get_node_or_null("BalinRig") as Balin
	return bridge.model if bridge else null

static func set_body(visual:Node3D,role:String)->void:
	var old_role:=str(visual.get_meta("costume_role","bilbo"))
	if old_role==role:return
	var previous:=visual.get_node_or_null("BalinRig") as Balin
	if previous:previous.release()
	var mesh:=visual.find_child("CharacterMesh",true,false) as MeshInstance3D
	if not mesh:return
	if COMPANIONS.has(role):
		apply(visual,"bilbo","","")
		mesh.hide()
		var bridge:Balin
		if role=="dwarf":
			bridge=Balin.new()
		else:
			var brother:=Brother.new()
			brother.role=role
			bridge=brother
		bridge.name="BalinRig"
		visual.add_child(bridge)
		bridge.install(visual)
	else:
		mesh.show()
	visual.set_meta("costume_role",role)

static func stage(visual:Node3D,requested:String="")->void:
	var chapter:Node=visual
	while chapter and not ("satchel" in chapter):chapter=chapter.get_parent()
	var role:=requested
	if role.is_empty() and chapter and chapter.players.has(1):role=player_role(chapter.players[1])
	if not COMPANIONS.has(role):role="bilbo"
	set_body(visual,role)
	if chapter:
		visual.add_to_group("wardrobe_cast")
		apply(visual,role,chapter.satchel.head_item(role),chapter.satchel.outfits.get(role,""))
