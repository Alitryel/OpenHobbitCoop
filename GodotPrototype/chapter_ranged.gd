extends Node3D
## Weapon selection and stone projectiles. The server owns ammunition, contact and damage.
const Bow := preload("res://party_arms/field_bow.gd")
const STONE := "res://ranged/throwing_stone.glb"
const HOBBITON_STONE := "res://ranged/hobbiton_throwing_stone.glb"
# Meridian projectile type 0x19 initializes normalized velocity with 1250 units/s.
const SPEED := 1250.0*.017
const RANGE := 64.0
# BILBOPCANIMS stone_attack: StoneSwoosh and Old Event on frame 3 of 24.
const RELEASE := 3.0/30.0
var selections := {}
var shots := {}
var windups := {}
var serial:=0
var aiming:=false
var camera:Camera3D
var locked:=""
var last_hit:=""
var game
var is_campaign:=false
var status:TextureRect
var marker:TextureRect
var aim_layers:Dictionary={}
var last_zone:=""
var last_ammo:=-999
var orchard_apples:Array[String]=[]

func _ready() -> void:
	game=get_parent()
	is_campaign=game.has_method("_mission_cinema")
	for t in game.quests.CATALOG.data.targets:
		if t.action=="knock_apple":orchard_apples.append(t.id)
	camera=Camera3D.new()
	camera.name="StoneLook"
	add_child(camera)
	camera.current=false
	camera.set_cull_mask_value(19,false)
	camera.near=.035
	camera.fov=70.
	status=TextureRect.new()
	status.name="StoneSight"
	status.mouse_filter=Control.MOUSE_FILTER_IGNORE
	status.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	status.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	game.hud.add_child(status)
	status.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var dot:=ColorRect.new()
	dot.color=Color(1,.08,.015)
	dot.mouse_filter=Control.MOUSE_FILTER_IGNORE
	status.add_child(dot)
	dot.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	dot.offset_left=-1.5
	dot.offset_right=1.5
	dot.offset_top=-1.5
	dot.offset_bottom=1.5
	marker=TextureRect.new()
	marker.mouse_filter=Control.MOUSE_FILTER_IGNORE
	marker.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	marker.modulate=Color(1,.87,.36,.92)
	game.hud.add_child(marker)
	marker.hide()
	status.size=Vector2(42,42)
	status.hide()

func mission():
	return game.mission if is_campaign else null

func zone(id:int) -> String:
	return str(game.zones.get(id,""))

func chapter(id:int) -> String:
	var z:=zone(id)
	return z if z.begins_with("ch") and z!="ch01" else "ch01"

func grant_sting() -> void:
	selections["unlocked_sting"]=true
	for peer in game.actor_motion:
		if chapter(peer)!="ch01":game._equip_member(peer)

func has_sting() -> bool:
	var level=mission()
	return selections.get("unlocked_sting",false) or (is_campaign and game.chapter_id=="ch04") or (level and level.has_method("has_sting") and level.has_sting())

func _slot(id:int) -> String:
	return "%d/%s"%[id,chapter(id)]

func remember(id:int,weapon:String) -> void:
	selections[_slot(id)]=weapon

func _can_wield_personal(id:int,place:String) -> bool:
	var player=game.players.get(id)
	return place=="ch00" or (player and preload("res://party_arms/weapons.gd").MODELS.has(player.companion)) or has_sting()

func selected(id:int) -> String:
	var place:=chapter(id)
	match selections.get(_slot(id),""):
		"stones":return "stones"
		"staff":
			if place!="ch01" or game._staff_taken:return "staff"
		"sting":
			if _can_wield_personal(id,place):return "sting"
	if place!="ch01":return "sting" if _can_wield_personal(id,place) else "staff"
	return "staff" if game._staff_taken and game.staff_selection.get(id,false) else ""

func bow_selected(id:int)->bool:
	return game.players.has(id) and game.players[id].companion=="gardener" and selected(id)=="sting"

func _uses_sight(id:int)->bool:
	return selected(id)=="stones" or bow_selected(id)

func amount(id:int) -> int:
	# Meridian's player update restores item 2 to 10 every tick in the Dream.
	if chapter(id)=="ch00":return 10
	var items:int=game.quests.item_count("STONES")
	var m=mission()
	if m and m.has_method("spend_stone"):
		return mini(bag_capacity(),m.supply_count("Stones"))
	return mini(bag_capacity(),items+int(m._loot.get("Stones",0))) if chapter(id)=="ch02" and m and m.get("_loot") is Dictionary else items

func choices(id:int) -> Array[String]:
	var allow:Array[String]=[]
	var place:=chapter(id)
	if place!="ch01" or game._staff_taken:allow.append("staff")
	if place=="ch00" or amount(id)>0 or game.quests._flags.has("had_stones") or selections.has("unlocked_stones"):allow.append("stones")
	if _can_wield_personal(id,place):allow.append("sting")
	return allow

func release_member(id:int) -> void:
	windups.erase(id)
	for key:String in selections.keys():
		if key.begins_with(str(id)+"/"):selections.erase(key)
	if id==multiplayer.get_unique_id():_end_aim()

func reset_scene()->void:
	_end_aim()
	windups.clear()
	for shot in shots.values():
		if is_instance_valid(shot.draw):shot.draw.queue_free()
	shots.clear()

func refresh_hud()->void:
	if not game or not game.hud:return
	var id:=multiplayer.get_unique_id()
	var w:=selected(id)
	var role_icon:Texture2D=preload("res://party_arms/weapons.gd").icon(game.players[id].companion) if w=="sting" and game.players.has(id) else null
	game.hud.meters.equipment(w=="sting",w!="",role_icon)
	game.hud.meters.prologue=chapter(id)=="ch00"
	game.hud.meters.stone_info(w=="stones",-1 if chapter(id)=="ch00" else amount(id))

func orchard_hint(id:int)->String:
	if not game.players.has(id) or zone(id)!=game.OUTDOORS:return ""
	if amount(id)==0:return ""
	for fruit in orchard_apples:
		if not game.target_positions.has(fruit):continue
		if game.players[id].global_position.distance_squared_to(game.target_positions[fruit])<14.*14.:
			if selected(id)!="stones":return "2 — выбрать камни"
			return "ЛКМ — бросить камень" if aiming else "F — прицелиться   ЛКМ — бросить камень"
	return ""

func bag_capacity()->int:
	return game.quests.stone_capacity()

func _end_aim() -> void:
	if not aiming:return
	aiming=false
	if get_tree().node_added.is_connected(_mask_aim_mesh):get_tree().node_added.disconnect(_mask_aim_mesh)
	for mesh in aim_layers:
		if is_instance_valid(mesh):mesh.layers=aim_layers[mesh]
	aim_layers.clear()
	locked=""
	status.hide()
	marker.hide()
	var p=game.players.get(multiplayer.get_unique_id())
	if p:
		p._camera_pitch=clampf(p._camera_pitch,-.7,.55)
		if camera.current and p._camera:p._camera.make_current()

func permitted(id:int,from_inventory:=false) -> bool:
	if not game or game.connecting or not game.players.has(id):return false
	var p=game.players[id]
	if not p.controls_enabled or (p.menu_open and not from_inventory) or game.is_on_rope(id) or game.is_on_cliff(id) or game.on_native_ladder(id):return false
	if p.traversal.is_striking() or game.quests.carrier()==id or game.delivery.holder==id or game.pony.riders.has(id) or game.pebbles.controls_locked(id) or game.golf.controls_locked(id):return false
	if game._intro_active or game._conversation_active or game.finale_started>=0:return false
	if id==multiplayer.get_unique_id() and (game.side_cinema.is_playing() or not game.dialogue_lines.is_empty()):return false
	return not (is_campaign and game._mission_cinema())

func _unhandled_input(event:InputEvent) -> void:
	if not is_inside_tree() or not game or game.connecting:return
	var id:=multiplayer.get_unique_id()
	if not permitted(id) or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:return
	var key:int=0
	if event is InputEventKey and event.pressed and not event.echo:key=event.keycode
	var button:int=event.button_index if event is InputEventMouseButton and event.pressed else 0
	var slot:String={KEY_1:"staff",KEY_2:"stones",KEY_3:"sting",KEY_PAGEDOWN:"next",KEY_PAGEUP:"previous"}.get(key,"")
	if button==MOUSE_BUTTON_WHEEL_DOWN:slot="next"
	if button==MOUSE_BUTTON_WHEEL_UP:slot="previous"
	if not slot.is_empty():
		if multiplayer.is_server():choose(1,slot)
		else:request_weapon.rpc_id(1,slot)
	elif (key in [KEY_F,KEY_R] or button==MOUSE_BUTTON_RIGHT) and _uses_sight(id):
		if button==MOUSE_BUTTON_RIGHT:
			if not locked.is_empty():
				locked=""
				_end_aim()
			else:
				_begin_aim(id)
				locked=_nearest_lock(id)
		elif aiming:_end_aim()
		else:_begin_aim(id)
	elif (button==MOUSE_BUTTON_LEFT or key==KEY_ALT) and _uses_sight(id):
		var p=game.players[id]
		var direction:Vector3
		if aiming:
			_sync_view(id)
			direction=-camera.global_basis.z
		else:
			# Quick throws follow Bilbo. Manual shots use his independent eye direction.
			direction=-p.global_basis.z
		if multiplayer.is_server():throw_stone(id,direction)
		else:request_throw.rpc_id(1,direction)
	else:return
	get_viewport().set_input_as_handled()

@rpc("any_peer","reliable")
func request_weapon(command:String)->void:
	if multiplayer.is_server():choose(multiplayer.get_remote_sender_id(),command)

func choose(id:int,command:String,from_inventory:=false)->void:
	if not multiplayer.is_server() or not permitted(id,from_inventory) or windups.has(id):return
	var available:=choices(id)
	if available.is_empty():return
	var w:=command
	if command in ["next","previous"]:
		var i:=available.find(selected(id))
		if i<0:i=-1 if command=="next" else 0
		w=available[posmod(i+(1 if command=="next" else -1),available.size())]
	if w not in available or w==selections.get(_slot(id),""):return
	if w=="stones" and chapter(id)!="ch00":selections["unlocked_stones"]=true
	remember(id,w)
	if chapter(id)!="ch00":game.staff_selection[id]=w=="staff"
	if id==multiplayer.get_unique_id() and not _uses_sight(id):_end_aim()
	game._equip_member(id)
	game._share_story()

func _begin_aim(id:int)->void:
	aiming=true
	locked=""
	# Reserve a local render layer while looking through Bilbo's eye. Other
	# viewports and other peers keep their meshes and cinematic visibility.
	var visual:Node3D=game.players[id].get_node("BilboOriginalMesh")
	for mesh:VisualInstance3D in visual.find_children("*","VisualInstance3D",true,false):_mask_aim_mesh(mesh)
	get_tree().node_added.connect(_mask_aim_mesh)
	camera.make_current()
	_sync_view(id)
	status.show()

func _mask_aim_mesh(node:Node)->void:
	if not node is VisualInstance3D or aim_layers.has(node):return
	var p=game.players.get(multiplayer.get_unique_id())
	if not p or not p.get_node("BilboOriginalMesh").is_ancestor_of(node):return
	aim_layers[node]=node.layers
	node.layers=1<<18

func _eye(id:int)->Vector3:
	if bow_selected(id):
		var rig=game.players[id].get_node_or_null("BilboOriginalMesh/BalinRig")
		if rig:return rig.rig.to_global(rig.rig.get_bone_global_pose(rig.rig.find_bone("HeadBone")).origin)+Vector3.UP*.1
	return game.players[id].global_position+Vector3.UP*1.13

func _nearest_lock(id:int)->String:
	var origin:=_eye(id)
	var direction:Vector3=-camera.global_basis.z
	var best:=""
	var score:=-1.0
	var entries:=candidates(id)
	for target in entries:
		var c:Dictionary=entries[target]
		var offset:Vector3=c.at-origin
		if offset.length()>RANGE or offset.length()<.15:continue
		var dot:=direction.dot(offset.normalized())
		if dot<.68 or dot<score:continue
		var contact:=trace(id,origin,origin+offset.normalized()*(offset.length()+float(c.r)),entries)
		if contact.get("id","")==target:
			best=target
			score=dot
	return best

func _sync_view(id:int)->void:
	var p=game.players[id]
	camera.global_rotation=Vector3(p._camera_pitch,p._camera_yaw,0)
	var eye:=_eye(id)
	var shoulder:=eye-camera.global_basis.x*.29+camera.global_basis.z*.13
	var ray:=PhysicsRayQueryParameters3D.create(eye,shoulder,1,[p.get_rid()])
	var wall:=get_world_3d().direct_space_state.intersect_ray(ray)
	camera.global_position=eye.lerp(wall.position,.75) if not wall.is_empty() else shoulder
	if not locked.is_empty():
		var entries:=candidates(id)
		if entries.has(locked):
			var pos:Vector3=entries[locked].at
			var offset:=camera.global_position.direction_to(pos)
			if trace(id,camera.global_position,pos+offset*float(entries[locked].r),entries).get("id","")==locked:
				camera.look_at(pos,Vector3.UP)
			else:locked=""
		else:locked=""
	var size_y:=get_viewport().get_visible_rect().size.y
	status.size=Vector2.ONE*size_y*.09
	marker.hide()
	if locked!="":
		var point:Vector3=candidates(id)[locked].at+Vector3.UP*.55
		marker.size=Vector2.ONE*size_y*.042
		marker.texture=preload("res://ranged/hud_target.webp")
		marker.position=camera.unproject_position(point)-marker.size*.5
		marker.show()
	status.position=(get_viewport().get_visible_rect().size-status.size)*.5
	status.texture=preload("res://ranged/hud_targeting.webp")

func _process(dt:float)->void:
	if not game or game.connecting or not game.players.has(multiplayer.get_unique_id()):return
	for peer in game.actor_motion:
		game.actor_motion[peer].update_sting(mission(),game.players[peer].global_position,dt)
	var id:=multiplayer.get_unique_id()
	var w:=selected(id)
	var z:=zone(id)+"/"+w
	var count:=amount(id)
	if z!=last_zone or count!=last_ammo:
		refresh_hud()
		last_zone=z
		last_ammo=count
	if aiming:
		if not _uses_sight(id) or not permitted(id) or Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:_end_aim()
		else:_sync_view(id)

@rpc("any_peer","reliable")
func request_throw(direction:Vector3)->void:
	if multiplayer.is_server():throw_stone(multiplayer.get_remote_sender_id(),direction)

func throw_stone(id:int,direction:Vector3)->void:
	if not multiplayer.is_server() or not permitted(id) or not _uses_sight(id):return
	if not direction.is_finite() or absf(direction.length()-1.0)>.01 or windups.has(id) or game.action_until.get(id,0.)>game.level_time:return
	var arrow:=bow_selected(id)
	if not arrow and amount(id)==0:
		game._deliver(id,{"text":"Камни закончились"})
		return
	windups[id]={"direction":direction.normalized(),"time":Bow.RELEASE if arrow else RELEASE,"zone":zone(id),"arrow":arrow}
	var p=game.players[id]
	if direction.slide(Vector3.UP).length_squared()>.001:p.rotation.y=atan2(-direction.x,-direction.z)
	if arrow:
		bow_draw(id,direction.y)
		for guest in game._connected_guests():bow_draw.rpc_id(guest,id,direction.y)
	game._perform(id,"stone_attack")

@rpc("authority","reliable")
func bow_draw(id:int,vertical:float)->void:
	var player=game.players.get(id)
	if not player:return
	var rig=player.get_node_or_null("BilboOriginalMesh/BalinRig")
	if rig and rig.get("role")=="gardener":rig.aim_pitch=asin(clampf(vertical,-1.,1.))

func _spend(id:int)->bool:
	if chapter(id)=="ch00":return true
	if amount(id)<=0:return false
	var m=mission()
	if m and m.has_method("spend_stone"):
		if not m.spend_stone():return false
		game._publish_mission(true)
	elif chapter(id)=="ch02" and m and int(m._loot.get("Stones",0))>0:
		m._loot.Stones=mini(bag_capacity()-game.quests.item_count("STONES"),int(m._loot.Stones))
		if int(m._loot.Stones)>0:m._loot.Stones-=1
		else:game.quests._give("STONES",-1)
		game._publish_mission(true)
	else:game.quests._give("STONES",-1)
	selections["unlocked_stones"]=true
	game._share_story()
	refresh_hud()
	return true

func candidates(id:int)->Dictionary:
	var found:={}
	var m=mission()
	if m and m.has_method("stone_targets"):
		return m.stone_targets()
	match chapter(id):
		"ch00":
			if m and m.phase in ["approach","fight"]:
				for guid in m.combat:
					var a:Dictionary=m.stage.units[guid]
					if m.combat[guid].hp<=0 or not a.node.visible or not str(a.record.type).contains("Goblin") or guid==m.Stage.BOLG:continue
					if m.phase=="fight" and not m.required.has(guid):continue
					if m.phase=="approach" and a.record.layer!="CH00_NPC_RAV" and not m.required.has(guid):continue
					found[guid]={"at":a.node.global_position+Vector3.UP*.88,"r":.43,"body":a.body}
			if m:
				for guid in m.DATA.data.breakables:
					if m.can_strike_keg(guid):
						var prop=m.stage.objects[guid]
						found[guid]={"at":prop.global_position+Vector3.UP*.65,"r":.43,"body":prop}
		"ch02":
			if m:
				for guid in m.combat.enemies:
					var enemy:Dictionary=m.combat.enemies[guid]
					var node:Node3D=m.cast.actor_by_guid(guid)
					if enemy.hp<=0 or m.combat.sleeping.has(guid) or not node.is_visible_in_tree():continue
					var kind:String=m._enemies[guid].kind
					var height:=.68 if kind=="Wolf" else (.49 if kind=="BasicWaterLeaper" else .9)
					found[guid]={"at":node.global_position+Vector3.UP*height,"r":height*.82,"body":node}
		"ch01":
			if zone(id)==game.OUTDOORS:
				for apple in orchard_apples:
					if not game.target_positions.has(apple):continue
					var prop:Node3D=game.world.get_object(apple)
					var at:Vector3=game.target_positions[apple]
					var r:=.17
					if prop:
						var meshes:=prop.find_children("*","MeshInstance3D",true,false)
						if not meshes.is_empty():
							var mesh:MeshInstance3D=meshes[0]
							var bounds:AABB=mesh.global_transform*mesh.get_aabb()
							at=bounds.get_center()
							r=bounds.size.length()*.40
					found[apple]={"at":at,"r":r,"body":prop}
	return found

func trace(id:int,from:Vector3,to:Vector3,entries:Dictionary)->Dictionary:
	var p=game.players[id]
	var query:=PhysicsRayQueryParameters3D.create(from,to,0xffffffff,[p.get_rid()])
	query.hit_from_inside=true
	var wall:=get_world_3d().direct_space_state.intersect_ray(query)
	var limit:=from.distance_to(wall.position) if not wall.is_empty() else from.distance_to(to)
	var hit:={"at":to,"id":"","stop":false}
	if not wall.is_empty():hit={"at":wall.position,"id":"","stop":true}
	for guid in entries:
		var t:Dictionary=entries[guid]
		var own_body:bool=not wall.is_empty() and is_instance_valid(t.body) and (wall.collider==t.body or t.body.is_ancestor_of(wall.collider))
		if own_body and from.distance_to(wall.position)<=limit:
			limit=from.distance_to(wall.position)
			hit={"at":wall.position,"id":guid,"stop":true}
			continue
		# Use the swept segment against characters/fruit without a physics body.
		if t.body is CollisionObject3D:continue
		var cross=Geometry3D.segment_intersects_sphere(from,to,t.at,t.r)
		if cross.is_empty():continue
		var distance:=from.distance_to(cross[0])
		if distance<limit:
			limit=distance
			hit={"at":cross[0],"id":guid,"stop":true}
	return hit

func _physics_process(dt:float)->void:
	if not game:return
	if multiplayer.is_server():
		for id in windups.keys():
			var wind:Dictionary=windups[id]
			if not permitted(id) or zone(id)!=wind.zone or bool(wind.arrow)!=bow_selected(id):
				windups.erase(id)
				continue
			wind.time-=dt
			if wind.time>0:continue
			windups.erase(id)
			if wind.arrow or _spend(id):_launch(id,wind.direction,wind.arrow)
	for key in shots.keys():
		var shot:Dictionary=shots[key]
		var begin:Vector3=shot.draw.global_position
		var next:=begin+Vector3(shot.velocity)*dt
		shot.time-=dt
		if multiplayer.is_server():
			var id:int=shot.peer
			if not game.players.has(id) or zone(id)!=shot.zone or shot.time<=0:
				_stop(key,begin)
				continue
			var hit:=trace(id,begin,next,candidates(id))
			if hit.stop:
				_stop(key,hit.at)
				if hit.id!="":impact(id,hit.id)
				continue
		elif shot.time<-.35:
			end_shot(key,begin)
			continue
		shot.draw.global_position=next
		if not shot.arrow:shot.draw.rotate_x(dt*13.0)

func _launch(id:int,direction:Vector3,arrow:=false)->void:
	var eye:=_eye(id)
	var scene:=candidates(id)
	var right:=direction.cross(Vector3.UP).normalized()
	var scope:=eye-right*.29-direction*.13
	var beside:=trace(id,eye,scope,scene)
	if beside.stop:scope=eye.lerp(beside.at,.75)
	var sight:=trace(id,scope,scope+direction*RANGE,scene)
	var origin:=eye+Vector3.RIGHT.rotated(Vector3.UP,game.players[id].rotation.y)*.19-Vector3.UP*.08
	var motion=game.actor_motion[id]
	if arrow and motion._held_mesh is Bow:
		origin=motion._held_mesh.global_position
	elif is_instance_valid(motion._grip):
		var hand:Vector3=motion._grip.global_position
		if hand.distance_to(eye)<.85:origin=hand
	# The hand must never spawn the shot through a wall beside the player.
	var cover:=trace(id,eye,origin,scene)
	if cover.stop:origin=eye
	var aim:Vector3=sight.at-origin
	if aim.length_squared()<.0001:aim=direction
	var velocity:=aim.normalized()*(33.0 if arrow else SPEED)
	serial+=1
	spawn_shot(serial,id,zone(id),origin,velocity,arrow)
	for guest in game._connected_guests():spawn_shot.rpc_id(guest,serial,id,zone(id),origin,velocity,arrow)

@rpc("authority","reliable")
func spawn_shot(key:int,id:int,location:String,origin:Vector3,velocity:Vector3,arrow:=false)->void:
	if shots.has(key):return
	var source:PackedScene=Bow.ARROW if arrow else load(STONE if location.begins_with("ch") and location!="ch01" else HOBBITON_STONE)
	var draw:Node3D=source.instantiate()
	add_child(draw)
	draw.global_position=origin
	if arrow:
		var forward:=velocity.normalized()
		draw.look_at(origin+forward,Vector3.RIGHT if absf(forward.y)>.99 else Vector3.UP)
		draw.scale=Vector3.ONE*Bow.ARROW_SCALE
	draw.visible=zone(multiplayer.get_unique_id())==location
	shots[key]={"peer":id,"zone":location,"velocity":velocity,"time":RANGE/maxf(velocity.length(),1.),"draw":draw,"arrow":arrow}
	if draw.visible:_sound("arrowswoosh_00" if arrow and ResourceLoader.exists("res://campaign/ch00/audio/arrowswoosh_00.ogg") else "stoneswoosh_00",origin)

func _sound(name_in_source:String,at:Vector3)->void:
	if not game.local_audio:return
	var voice:=AudioStreamPlayer3D.new()
	voice.stream=load("res://campaign/ch00/audio/"+name_in_source+".ogg")
	add_child(voice)
	voice.global_position=at
	voice.finished.connect(voice.queue_free)
	voice.play()

func _stop(key:int,at:Vector3)->void:
	end_shot(key,at)
	for guest in game._connected_guests():end_shot.rpc_id(guest,key,at)

@rpc("authority","reliable")
func end_shot(key:int,_at:Vector3)->void:
	if not shots.has(key):return
	shots[key].draw.queue_free()
	shots.erase(key)

func impact(id:int,guid:String)->void:
	if not multiplayer.is_server():return
	var m=mission()
	var result:={}
	if m and m.has_method("stone_contact"):
		result=m.stone_contact(game.players[id],guid)
		if not result.is_empty():
			game._handle_result(result,id)
			game._publish_mission(true)
		last_hit=guid
		return
	match chapter(id):
		"ch01":
			result=game.quests.struck_apple(guid)
			if not result.is_empty():
				game._deliver(id,result)
				game._refresh_targets()
				game._share_story()
		"ch02":
			result=m.combat.hit(guid,24,true)
			if result.has("hit_id"):
				m.events.hit_enemy(guid)
				game._handle_result(result,id)
				game._publish_mission(true)
		"ch00":
			if m.stage.objects.has(guid):
				if not m.can_strike_keg(guid):return
				m._shatter(guid)
			elif m.combat.has(guid):
				if m.phase=="approach" and m.required.has(guid):m._start("battle_intro",m.BATTLE)
				else:
					m._sound("throwingstoneimpactflesh_00",m.combat[guid].p)
					var before:=int(m.combat[guid].hp)
					m._hit(guid,48,m.to_local(game.players[id].global_position))
					game._handle_result({"hit_id":guid,"previous_hp":before},id)
					if m.phase=="fight" and m._defeated()==m.required.size():m._start("ladder_film",m.DROP)
			game._publish_mission(true)
	last_hit=guid
