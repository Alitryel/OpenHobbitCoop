extends Node3D

const DATA := preload("res://campaign/ch00/source.json")
const TERRAIN := preload("res://campaign/ch00/terrain.json")
const SHIELDS := preload("res://campaign/ch00/shields.json")
const ATTACH := preload("res://campaign/ch00/props.json")
const BASE := "res://campaign/ch00/"
const Death := preload("res://campaign/creature_death_fx.gd")
const HERO := "ABCABCAB_CABCABC0"
const BOLG := "0D8AD590_E298FC00"
const RUN_SPEED := {"GOBLIN":9.633, "WARDWARF":7.392, "WARMANELF":9.724}
const LADDER := "0D8ADC10_E28B9400"
var objects := {}
var _blasts := {}
var units := {}
var actor_bodies: Array[RID] = []
var _meshes := {}
var _terrain_materials := {}
var _shapes := {}
var _scenes := {}
var _inside: Node3D
var _outside: Node3D
var _spikes := {}
var _old_spike_time := -10.0
var _ladder_origin := Vector3.ZERO
var sky: Node3D
var hearth: Node3D
var hearth_light: OmniLight3D
var hearth_light_settings: Dictionary

func point(a: Array) -> Vector3:
	return Vector3(a[0],a[1],a[2]) * 0.017

func _scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load(path)
	return _scenes[path]

func _ready() -> void:
	# Advance sockets after the AnimationPlayers have sampled the rendered pose.
	process_priority=1
	_inside = Node3D.new()
	_outside = Node3D.new()
	add_child(_inside)
	add_child(_outside)
	for record:Dictionary in DATA.data.wake_lights:
		if record.get("FXResource:s","")=="Torch":
			hearth=preload("res://campaign/ch00_powder_fx.gd").new()
			_inside.add_child(hearth)
			hearth.position=point(record["Pos:fff"])
			hearth.configure(1000,preload("res://campaign/ch00/props/hearth_fx/effect.json"),true)
		elif record.get("Dynamic:d",0):
			hearth_light_settings=record
			hearth_light=OmniLight3D.new()
			_inside.add_child(hearth_light)
			hearth_light.position=point(record["Pos:fff"])
			var color_channels:Array=record["Color:dddd"]
			hearth_light.light_color=Color8(color_channels[0],color_channels[1],color_channels[2])
			hearth_light.omni_range=record["AttenEnd:f"]*.017
			hearth_light.omni_attenuation=1
			hearth_light.light_energy=record["Intensity:f"]
	for r: Dictionary in DATA.data.objects:
		_add_object(r)
	for wall: Array in DATA.data.walls:
		var node := StaticBody3D.new()
		var hit := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = (point(wall[3]).abs()*2.0).max(Vector3.ONE*0.01)
		hit.shape = shape
		node.add_child(hit)
		node.position = point(wall[1])
		node.rotation_degrees = point(wall[2])/0.017
		_outside.add_child(node)
		objects[wall[0]] = node
	for r: Dictionary in DATA.data.npcs:
		_add_actor(r)
	indoor(false)

func indoor(inside: bool) -> void:
	_inside.visible = inside
	_inside.process_mode = Node.PROCESS_MODE_INHERIT if inside else Node.PROCESS_MODE_DISABLED
	_outside.visible = not inside
	_outside.process_mode = Node.PROCESS_MODE_DISABLED if inside else Node.PROCESS_MODE_INHERIT

func _terrain_material(slot: String) -> ShaderMaterial:
	if not _terrain_materials.has(slot):
		var layers: Array = TERRAIN.data.slots[slot]
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://campaign/ch00_landscape.gdshader")
		mat.set_shader_parameter("first_texture", load(BASE + "textures/" + layers[0]))
		mat.set_shader_parameter("second_texture", load(BASE + "textures/" + layers[1]))
		_terrain_materials[slot] = mat
	return _terrain_materials[slot]

func _add_object(r: Dictionary) -> void:
	var key := str(r.asset).get_basename()
	if not _meshes.has(key):
		var model := _scene(BASE+"meshes/"+key+".glb").instantiate()
		var visual: MeshInstance3D = model.find_children("*","MeshInstance3D",true,false)[0]
		_meshes[key] = visual.mesh
		if key.begins_with("cb_newplaysurface_"):
			for index in visual.mesh.get_surface_count():
				var slot: String = visual.mesh.surface_get_material(index).resource_name
				if TERRAIN.data.slots.has(slot):
					visual.mesh.surface_set_material(index, _terrain_material(slot))
		model.free()
	var mesh: Mesh = _meshes[key]
	var node: Node3D = StaticBody3D.new() if r.collide else Node3D.new()
	node.name = str(r.name).validate_node_name() + "_" + str(r.guid)
	node.position = point(r.p)
	node.rotation_degrees = point(r.r)/0.017
	node.scale = Vector3(r.s[0],r.s[1],r.s[2])
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	if TERRAIN.data.rows.has(r.guid):
		var lightmap := preload("res://campaign/ch00/textures/architecture_vertexlight.png")
		for surface in mesh.get_surface_count():
			var base := mesh.surface_get_material(surface) as StandardMaterial3D
			if not base or not base.albedo_texture: continue
			var placed := ShaderMaterial.new()
			placed.shader = preload("res://campaign/ch00_landscape.gdshader")
			placed.set_shader_parameter("first_texture", base.albedo_texture)
			placed.set_shader_parameter("second_texture", base.albedo_texture)
			placed.set_shader_parameter("light_row", int(TERRAIN.data.rows[r.guid]))
			placed.set_shader_parameter("vertex_lights", lightmap)
			visual.set_surface_override_material(surface, placed)
	node.add_child(visual)
	if r.collide:
		if not _shapes.has(key):
			var baked := mesh.create_trimesh_shape()
			if baked: baked.backface_collision = true
			_shapes[key] = baked
		if _shapes[key]:
			var shape := CollisionShape3D.new()
			shape.shape = _shapes[key]
			node.add_child(shape)
	if key == "cb_spike":
		var moving := _scene(BASE+"props/cb_spike.glb").instantiate()
		node.add_child(moving)
		visual.hide()
		_spikes[r.guid]=moving.find_children("*","AnimationPlayer",true,false)[0]
	if key == "cb_skybox_cloud01":
		sky = node
		preload("res://campaign/ch00_sky.gd").install(visual)
	var parent := _inside if r.layer == "CH00_PLAYSURFACE_BAGEND" else _outside
	parent.add_child(node)
	node.visible = r.on
	if not r.on: node.process_mode = Node.PROCESS_MODE_DISABLED
	if DATA.data.breakables.has(r.guid):node.set_meta("melee_target",r.guid)
	objects[r.guid] = node
	if r.guid == LADDER: _ladder_origin = node.position

func set_broken(id: String, broken: bool, show_effect := false, blast_age := 0.0) -> void:
	if not DATA.data.breakables.has(id):return
	var object: StaticBody3D = objects[id]
	if object.visible != broken:return
	object.visible = not broken
	object.collision_layer = 0 if broken else 1
	if not broken and _blasts.has(id):
		_blasts[id].node.queue_free()
		_blasts.erase(id)
	if not broken or not show_effect:return
	if DATA.data.breakables[id].explodes and blast_age>=0.:
		var burst:=preload("res://campaign/ch00_powder_fx.gd").new()
		_outside.add_child(burst)
		burst.position=object.position+Vector3.UP*.6
		burst.configure(id.hash())
		_blasts[id]={"node":burst,"age":blast_age}
	var name_in_source: String = DATA.data.breakables[id].effect
	var path := BASE+"props/"+name_in_source+".glb"
	if not ResourceLoader.exists(path):return
	var pieces: Node3D = _scene(path).instantiate()
	pieces.transform=object.transform
	_outside.add_child(pieces)
	var light: Array=DATA.data.breakables[id].get("debris_light",[])
	if light.size()==3:
		var tint:=Color8(int(light[0]),int(light[1]),int(light[2]))
		var materials: Dictionary={}
		for mesh:MeshInstance3D in pieces.find_children("*","MeshInstance3D",true,false):
			for i in mesh.mesh.get_surface_count():
				var base:=mesh.mesh.surface_get_material(i) as StandardMaterial3D
				if not base:continue
				if not materials.has(base):
					var lit:=base.duplicate() as StandardMaterial3D
					lit.albedo_color=tint
					lit.metallic_specular=0.0
					materials[base]=lit
				mesh.set_surface_override_material(i,materials[base])
	var animation: AnimationPlayer=pieces.find_children("*","AnimationPlayer",true,false)[0]
	animation.play("Break")
	animation.animation_finished.connect(func(_clip):pieces.queue_free(),CONNECT_ONE_SHOT)

func _process(delta: float) -> void:
	if sky and _outside.visible:
		var camera := get_viewport().get_camera_3d()
		if camera: sky.global_position = camera.global_position
	if not _outside.visible:return
	if not _blasts.is_empty():
		var eye := get_viewport().get_camera_3d()
		for id:String in _blasts.keys():
			var blast:Dictionary=_blasts[id]
			blast.age+=delta
			if blast.age>2.31:
				blast.node.queue_free()
				_blasts.erase(id)
			elif eye:
				blast.node.seek(blast.age,eye)
	for actor:Dictionary in units.values():
		var player:AnimationPlayer=actor.player
		if actor.node.visible and player.is_playing():
			_pose_equipment(actor,actor.active,player.current_animation_position)

func seek_hearth(t:float, camera:Camera3D) -> void:
	if hearth:hearth.seek(t,camera)
	if hearth_light:
		var rate:float=hearth_light_settings["FlickerSpeed:f"]
		var amplitude:float=hearth_light_settings["FlickerAmp:f"]/100
		hearth_light.light_energy=hearth_light_settings["Intensity:f"]*(1.0+amplitude*sin(t*TAU*rate))

func ladder(t: float) -> void:
	var keys: Array = ATTACH.data.ladder
	var at := clampf(t*30.0,0.0,keys.size()-1)
	objects[LADDER].position = _ladder_origin + Vector3.UP*lerpf(keys[floori(at)],keys[ceili(at)],at-floorf(at))

func spikes(t: float) -> void:
	if is_equal_approx(t,_old_spike_time):return
	_old_spike_time=t
	for index in [10,36,37]:
		var act: Dictionary = DATA.data.rules["Action%d"%index]
		for n in int(act["Action%dInstanceCount:d"%index]):
			var guid: String = act["Action%dRigidInstance%d:g"%[index,n]]
			var animation: AnimationPlayer = _spikes[guid]
			if animation.assigned_animation != "Move":
				animation.play("Move")
				animation.pause()
			var delay: float = act["Action%dExecuteDelay:f"%index]
			animation.seek(clampf(t-delay,0,animation.get_animation("Move").length),true)
	var blocker: Dictionary = DATA.data.rules.Action47
	if objects.has(blocker["Action47Object:g"]):
		var wall: Node3D = objects[blocker["Action47Object:g"]]
		if not wall.has_meta("initial"):wall.set_meta("initial",wall.position)
		wall.position=native_pos(blocker["Action47Volume:g"]) if t>0.0 else wall.get_meta("initial")

func _add_actor(record: Dictionary) -> void:
	var visual: Node3D = _scene(BASE+"actors/"+str(record.model)+".glb").instantiate()
	visual.name = str(record.name).validate_node_name()+"_"+str(record.id)
	_outside.add_child(visual)
	visual.position = point(record.p)
	visual.rotation_degrees = point(record.r)/0.017
	# Native placed headings use +Z. The imported skin and its root travel use -Z.
	visual.rotate_y(PI)
	# Scale the imported skin, including every bone socket, before adding
	# gameplay collision so the body remains at its chapter placement.
	var source_scale:=float(record.get("scale",1.0))
	var authored_basis:=Basis.IDENTITY.scaled(Vector3.ONE*source_scale)
	if record.id==BOLG:
		# Unlike the biped rigs, the mounted skin faces the opposite way
		# after the authored animation transforms its root.
		authored_basis=authored_basis.rotated(Vector3.UP,PI)
	for root_part:Node in visual.get_children():
		if root_part is Node3D:root_part.transform=Transform3D(authored_basis,Vector3.ZERO)*root_part.transform
	visual.visible = record.visible
	var player: AnimationPlayer = visual.find_children("*","AnimationPlayer",true,false)[0]
	var rig: Skeleton3D = visual.find_children("*","Skeleton3D",true,false)[0]
	var names := {}
	for anim in player.get_animation_list(): names[str(anim).to_lower()] = str(anim)
	var group := "GOBLIN"
	match str(record.type):
		"WarDwarf": group = "WARDWARF"
		"WarHuman","WarElf": group = "WARMANELF"
		"Goblin Bolg": group = "GOBBOLG"
	var actor := {"node":visual,"rig":rig,"player":player,"names":names,"record":record,"active":"","group":group}
	var mesh:MeshInstance3D=visual.find_children("*","MeshInstance3D",true,false)[0]
	var height:=mesh.mesh.get_aabb().size.y*source_scale
	var body:=preload("res://campaign/creature_body.gd").attach(visual,record.id,record.type,height,1)
	actor["body"] = body
	actor_bodies.append(body.get_rid())
	if record.id != BOLG:
		var grip := BoneAttachment3D.new()
		rig.add_child(grip)
		var prop: Node3D = _scene(BASE+"props/"+str(record.weapon).to_lower().replace(" ","_")+".glb").instantiate()
		grip.add_child(prop)
		actor["grip"] = grip
		actor["prop"] = prop
	if SHIELDS.data.owners.has(record.id):
		var mount := BoneAttachment3D.new()
		mount.name = "ShieldSocket"
		rig.add_child(mount)
		var shield:Node3D = _scene(BASE+"props/"+SHIELDS.data.owners[record.id]+".glb").instantiate()
		mount.add_child(shield)
		actor.shield_mount = mount
		actor.shield = shield
	units[record.id] = actor
	animate(record.id,record.idle,true)

func play_actor(id:String, unit:Dictionary, clock:float) -> void:
	var actor:Dictionary = units[id]
	if float(unit.hp) <= 0:
		# Old saves contain the death clip but no timestamp. Restore its settled pose.
		var age:float = maxf(0.0, clock - float(unit.get("death_at", clock - 10.0)))
		var clip:String=actor.names.get("death",actor.names.get("fall",""))
		if clip.is_empty():return
		var duration:float=actor.player.get_animation(clip).length
		var cue:="DeathGoblin" if str(actor.record.type).contains("Goblin") else "DeathEffect"
		animate(id, clip, false, age)
		if age<duration:actor.player.play(clip)
		Death.show_at(actor.node,id,cue,age,duration)
		return
	if actor.node.has_meta("defeat"):
		Death.clear(actor.node)
		actor.node.visible=actor.record.visible
		actor.body.collision_layer=1 if actor.node.visible else 0
	if unit.clip in ["s_left","s_right","s_double","s_jump","Attack"] and unit.has("attack_at"):
		_play_timed(actor,unit.clip,unit.attack_at,clock)
		return
	if unit.clip in ["block_hit","shield_block_hit"] and unit.has("guard_hit_at"):
		_play_timed(actor,unit.clip,unit.guard_hit_at,clock)
		return
	if str(unit.clip).to_lower() in ["flinch","forwardflinch","backflinch","strongflinch"]:
		var flinch:String=actor.names.get(str(unit.clip).to_lower(),"")
		if not flinch.is_empty():
			var length:float=actor.player.get_animation(flinch).length
			_play_timed(actor,flinch,unit.get("hurt_at",float(unit.hurt)-length),clock)
		return
	animate(id, unit.clip, unit.clip not in ["backflinch","forwardflinch","strongflinch"])
	if unit.clip in ["Run", "RunSword"]:
		# Metres per second from the original root translations and frame counts.
		var stride:float = RUN_SPEED[actor.group]
		actor.player.speed_scale = float(unit.get("stride_speed",stride)) / stride

func _play_timed(actor:Dictionary, clip:String, began:float, clock:float) -> void:
	var name_in_rig:String=actor.names.get(clip.to_lower(),"")
	if name_in_rig.is_empty():return
	var player:AnimationPlayer=actor.player
	var animation:=player.get_animation(name_in_rig)
	var phase:=clampf(clock-began,0.0,animation.length)
	var changed:bool=actor.active!=name_in_rig or actor.get("one_shot_at")!=began
	player.speed_scale=1.0
	if changed:
		actor.active=name_in_rig
		actor.one_shot_at=began
		animation.loop_mode=Animation.LOOP_NONE
		player.play(name_in_rig,0.0)
		player.seek(phase,true)
	elif phase<animation.length:
		if not player.is_playing():player.play(name_in_rig,0.0)
		# Between network snapshots the skeleton advances on the same clock as its sockets.
		# Correct a seek or a clock jump without rewinding on every physics/render boundary.
		if absf(player.current_animation_position-phase)>.055:player.seek(phase,true)
	if phase>=animation.length and player.is_playing():
		player.seek(animation.length,true)
		player.pause()
	_pose_equipment(actor,name_in_rig,phase)

func animate(id: String, clip: String, loop := true, time := -1.0) -> void:
	if not units.has(id): return
	var actor: Dictionary = units[id]
	var name_in_rig: String = actor.names.get(clip.to_lower(),"")
	if name_in_rig.is_empty(): return
	var player: AnimationPlayer = actor.player
	player.speed_scale = 1.0
	if actor.active != name_in_rig or (time < 0 and loop and not player.is_playing()):
		actor.active = name_in_rig
		var animation := player.get_animation(name_in_rig)
		animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
		player.play(name_in_rig,0.0 if time >= 0 else 0.1)
		if loop and time < 0.0:
			player.seek(animation.length*float(hash([id,name_in_rig])%997)/997.0,true)
		if time >= 0: player.pause()
	if time >= 0:
		player.seek(clampf(time,0,player.get_animation(name_in_rig).length),true)
	var pose_time := player.current_animation_position if time < 0 and player.is_playing() else maxf(time,0.0)
	_pose_equipment(actor,name_in_rig,pose_time)

func _pose_equipment(actor:Dictionary, name_in_rig:String, pose_time:float) -> void:
	if actor.has("grip"):
		_pose_prop(actor.grip,actor.prop,ATTACH.data[actor.group],name_in_rig,actor.record.idle,pose_time)
	if actor.has("shield_mount"):
		_pose_prop(actor.shield_mount,actor.shield,SHIELDS.data.clips,name_in_rig,actor.record.idle,pose_time)

func _pose_prop(mount:BoneAttachment3D, prop:Node3D, clips:Dictionary, clip:String, idle:String, t:float) -> void:
	var track:Dictionary = clips.get(clip,clips.get(idle,{}))
	mount.visible = not track.is_empty()
	if track.is_empty():return
	var frame:=clampf(t*30.0,0,track.keys.size()-1)
	var a:Array=track.keys[floori(frame)]
	var b:Array=track.keys[ceili(frame)]
	var blend:=frame-floorf(frame)
	if mount.bone_name!=track.bone:mount.bone_name=track.bone
	prop.position=Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),blend)
	prop.quaternion=Quaternion(a[3],a[4],a[5],a[6]).normalized().slerp(Quaternion(b[3],b[4],b[5],b[6]).normalized(),blend)

func native_pos(id: String) -> Vector3:
	return point(DATA.data.volumes[id]["Pos:fff"])

func inside_volume(id: String, local: Vector3) -> bool:
	var v: Dictionary = DATA.data.volumes[id]
	var rotation := Basis.from_euler(point(v["Orient:fff"])/0.017*PI/180.0)
	var delta: Vector3 = rotation.inverse()*(local-native_pos(id))
	var half := point(v["HalfDimensions:fff"])
	# The original tests the player's capsule against the trigger box.
	return absf(delta.x)<=half.x+0.45 and absf(delta.z)<=half.z+0.45 and absf(delta.y)<=half.y+1.45

