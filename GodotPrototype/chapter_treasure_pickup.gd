extends Node3D
## Cosmetic presentation only. Quest inventory and pickup arbitration belong to the host.
const WALKING_STICK := preload("res://ch01_actors/equipped_staff.glb")
const PICKUP := preload("res://chapter_pickup_flight.gd")
const STAR := preload("res://strike_fx/blurred_sharp_star2.png")
const FLARE := preload("res://strike_fx/chargeflare2.png")
const RING := preload("res://campaign/creature_death/deathpods/charge_ring3.png")
const GLOW := preload("res://ch01_world/treasure_glint.gdshader")
const HOME_ITEM := "walking_stick"
const RELEASE := .52
const FLIGHT := .82
const LID_LEAD := .18

var flights := {}
var resting := {}
var chest_glint: MeshInstance3D
var game

func _ready() -> void:
	game = get_parent()

func _spark(parent:Node3D, size_m:float, strength:float, treasure := true) -> MeshInstance3D:
	var material := ShaderMaterial.new()
	material.shader = GLOW
	material.set_shader_parameter("star",STAR)
	material.set_shader_parameter("flare",FLARE)
	material.set_shader_parameter("ring",RING)
	material.set_shader_parameter("treasure",treasure)
	material.set_shader_parameter("strength",strength)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size_m
	quad.material = material
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh

func chest_origin() -> Vector3:
	return game._chest.global_position + Vector3.UP * .47

func nails_origin(id:String) -> Vector3:
	var nails:MeshInstance3D = game.effects.loose_nails.get(id)
	if not is_instance_valid(nails):
		return game.target_positions[id] + Vector3.UP * .16
	return nails.to_global(nails.get_aabb().get_center())

func _process(dt:float) -> void:
	if not game or not game.is_node_ready() or not is_instance_valid(game._chest):return
	var local_id:int = multiplayer.get_unique_id()
	var zone:String = game.zones.get(local_id,"")
	if not is_instance_valid(chest_glint):
		chest_glint = _spark(self,.57,.72)
	chest_glint.visible = zone == game.INDOORS and game._staff_available and not game._staff_taken
	if chest_glint.visible:
		# Native Mesh03 closes 0.91 m above the source pivot; its latch faces local -Z.
		var front:Vector3=-game._chest.global_basis.z.normalized()
		chest_glint.global_position = game._chest.global_position+front*.69+Vector3.UP*(.79+.05*sin(game.level_time*3.))
	_update_loose(dt)
	for id in flights.keys():
		var f:Dictionary=flights[id]
		var player:Node3D=game.players.get(f.peer)
		if not is_instance_valid(player) or game.zones.get(f.peer)!=f.zone:
			_remove(id)
			continue
		f.age += dt
		var u:=clampf((float(f.age)-float(f.lead))/FLIGHT,0.,1.)
		if u>=1.:
			_remove(id)
			continue
		var body:Node3D=f.body
		body.visible = zone==f.zone and f.age>=f.lead
		var target:=player.global_position+PICKUP.AIM
		var lift:=1.48 if id==HOME_ITEM else 2.05
		body.global_position=PICKUP.arc(f.origin,target,u,lift)
		# The long stick clears the opening sideways and turns upright as Bilbo takes it.
		if id==HOME_ITEM:
			body.rotation=Vector3(.17,game._chest.global_rotation.y,lerpf(-.80,-.12,u))
		else:
			body.rotation=Vector3(.13*sin(PI*u),u*PI*.82,.23*sin(PI*u))
		var model:Node3D=f.model
		model.scale=Vector3.ONE * lerpf(1.,.18,smoothstep(.80,1.,u))
		var motes:Array=f.motes
		for index in motes.size():
			var v:=maxf(0.,u-(index+1)*.049)
			var star:Node3D=motes[index]
			star.visible=body.visible and v>0.
			if star.visible:
				star.global_position=PICKUP.arc(f.origin,target,v,lift)+Vector3(.07*sin(12.*v+index),.04*cos(7.*v),.07*cos(14.*v+index))

func _update_loose(dt:float) -> void:
	var loose:Dictionary=game.effects.loose_nails
	for id in resting.keys():
		if not loose.has(id) or not is_instance_valid(resting[id].mesh) or resting[id].mesh!=loose[id]:
			resting.erase(id)
	for id in loose:
		var mesh:MeshInstance3D=loose[id]
		if not is_instance_valid(mesh):continue
		if not resting.has(id):
			var glint:=_spark(mesh,1.10,.96)
			glint.position=mesh.get_aabb().get_center()+Vector3.UP*.08
			resting[id]={"mesh":mesh,"origin":mesh.position,"age":0.0,"yaw":mesh.rotation.y}
		var r:Dictionary=resting[id]
		r.age+=dt
		var a:float=r.age
		var h:=.80*sin(PI*minf(1.,a/RELEASE)) if a<RELEASE else .04*(1.-cos((a-RELEASE)*3.4))
		mesh.position=r.origin+Vector3.UP*h
		mesh.rotation.y=float(r.yaw)+.14*sin(a*2.8)

func fly(id:String,peer:int,origin:Vector3) -> void:
	if not multiplayer.is_server():return
	for guest in game._connected_guests():
		receive.rpc_id(guest,id,peer,origin)
	receive(id,peer,origin)

@rpc("authority","reliable")
func receive(id:String,peer:int,origin:Vector3) -> void:
	if flights.has(id) or (id!=HOME_ITEM and not id.begins_with("nails_")):return
	var model:Node3D=WALKING_STICK.instantiate() if id==HOME_ITEM else game.world.create_visual("nails")
	if not model:return
	var body:=Node3D.new()
	body.name="TreasurePickupFlight"
	add_child(body,true)
	body.global_position=origin
	body.hide()
	var socket:=Node3D.new()
	body.add_child(socket)
	socket.add_child(model)
	var surface:=model as MeshInstance3D
	if not surface:
		var parts:=model.find_children("*","MeshInstance3D",true,false)
		if not parts.is_empty():surface=parts[0]
	if surface and surface.mesh:
		model.position-=socket.to_local(surface.to_global(surface.get_aabb().get_center()))
	_spark(body,1.70,1.)
	var motes:Array[Node3D]=[]
	for i in 6:
		var star:=_spark(self,.25-.020*i,.82-.082*i,false)
		star.hide()
		motes.append(star)
	flights[id]={"body":body,"model":socket,"motes":motes,"peer":peer,"origin":origin,
		"zone":game.INDOORS if id==HOME_ITEM else game.OUTDOORS,
		"age":0.,"lead":LID_LEAD if id==HOME_ITEM else 0.}

func _remove(id:String) -> void:
	var f:Dictionary=flights[id]
	f.body.queue_free()
	for mote in f.motes:mote.queue_free()
	flights.erase(id)

func clear_flights() -> void:
	for id in flights.keys():_remove(id)
