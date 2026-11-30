extends Node3D
## Exterior level built from the installed PC CH01 layer exports.
## Source placement units are converted once. Mesh vertices are already in metres.
const SOURCE_SCALE := 0.017
const MANIFEST_PATH := "res://ch01_world/world.json"
const PICKUP_REFLECTIONS := preload("res://ch01_world/pickup_reflections.json")

var manifest: Dictionary = {}
var _meshes: Dictionary = {}
var _shapes: Dictionary = {}
var _objects: Dictionary = {}
var pedestals: Dictionary = {}
var _source_layers: Dictionary = {}
const HAMFAST_GATE := "CA3DD2CF_E9EEE401"
const GATE_CLIP := "inst_htown_fencebrngt10deg_ani.anim"
var _gate: Node3D
var _gate_start := Transform3D.IDENTITY
var _gate_target := false
var _gate_frame := 0.0
var _world_active := true
var _exterior_view := true
var _terrain_materials: Dictionary = {}
var _foliage_materials: Dictionary = {}
var _ambient_players: Array[AnimationPlayer] = []
var _scripted_lilies: Array[AnimatableBody3D] = []
var _water: Array[Dictionary] = []
var _pond_reflections: Array[ReflectionProbe] = []
var _river: ShaderMaterial
var _bark: ShaderMaterial
var _moving: Array[Dictionary] = []
var _pickups: Array[Dictionary] = []
var _red_glow_quad: QuadMesh
var _push_body: AnimatableBody3D
var _push_shape: BoxShape3D
var _push_bounds := AABB()
var _skybox: Node3D
var _sky_center := Vector3(-1000,-2500,-4000) * SOURCE_SCALE
var _sky_offset := Vector3(0.01,0.01,0.01)
var _animation_seconds := 0.0

var streamed_build := false

func _ready() -> void:
	if streamed_build or not _read_manifest(): return
	for record: Dictionary in manifest.objects:
		_add_object(record)
	_finish_build()

func prepare_streamed() -> void:
	if not _read_manifest(): return
	var until := Time.get_ticks_usec() + 9000
	for record: Dictionary in manifest.objects:
		_add_object(record)
		if Time.get_ticks_usec() >= until:
			await get_tree().process_frame
			until = Time.get_ticks_usec() + 9000
	_finish_build()

func _read_manifest() -> bool:
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open the CH01 world manifest.")
		return false
	manifest = JSON.parse_string(file.get_as_text())
	return true

func _finish_build() -> void:
	if DisplayServer.get_name() != "headless":
		_add_terrain_occluder()

	for record: Dictionary in manifest["walls"]:
		_add_barrier(record)
	for row: Dictionary in manifest.get("water", []):
		var rot := Basis.from_euler(_v3(row["r"]) * PI / 180.0)
		var transform_in_level := Transform3D(rot, _v3(row["p"]) * SOURCE_SCALE)
		_water.append({"inverse": transform_in_level.affine_inverse(), "half": _v3(row["half"]) * SOURCE_SCALE})

	for pond in preload("res://ch01_world/pond_surfaces.json").data:
		_add_pond_surface(pond)

func _add_terrain_occluder() -> void:
	# The opaque hill geometry screens whole streets while walking through the
	# village. Keep the occluder just under the turf so the ground stays visible.
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for row:Dictionary in manifest.objects:
		if not row.active or not manifest.assets[row.asset].has("terrain"): continue
		var hill := get_object(row.guid)
		var mesh := hill.get_child(0) as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var offset := vertices.size()
			for v:Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				vertices.append(hill.transform * v - Vector3.UP * 0.14)
			for index:int in arrays[Mesh.ARRAY_INDEX]:
				indices.append(offset + index)
	if indices.is_empty(): return
	var shape := ArrayOccluder3D.new()
	shape.set_arrays(vertices,indices)
	var occluder := OccluderInstance3D.new()
	occluder.name = "VillageHills"
	occluder.occluder = shape
	add_child(occluder)
	get_viewport().use_occlusion_culling = true

func _add_pond_surface(pond: Dictionary) -> void:
	var half := _v3(pond.half) * SOURCE_SCALE
	var grid := PlaneMesh.new()
	grid.size = Vector2(half.x, half.z) * 2.0
	var step := float(pond.quad) * SOURCE_SCALE
	grid.subdivide_width = maxi(0, ceili(grid.size.x / step) - 1)
	grid.subdivide_depth = maxi(0, ceili(grid.size.y / step) - 1)
	var material := ShaderMaterial.new()
	material.shader = preload("res://ch01_world/pond.gdshader")
	material.set_shader_parameter("base_map", preload("res://campaign/ch02_data/textures/water.png"))
	material.set_shader_parameter("gloss_map", preload("res://campaign/ch02_data/textures/watergloss.png"))
	material.set_shader_parameter("tile_size", float(pond.density) * SOURCE_SCALE)
	material.set_shader_parameter("normal_strength", pond.normal)
	material.set_shader_parameter("opacity", Vector2(pond.alpha[0], pond.alpha[1]) / 255.0)
	material.set_shader_parameter("surface_tint", Vector3(pond.tint[0], pond.tint[1], pond.tint[2]) / 255.0)
	var waves := PackedVector4Array()
	for wave in pond.waves:
		waves.append(Vector4(wave[0] * SOURCE_SCALE, deg_to_rad(wave[1]), wave[2] * SOURCE_SCALE, wave[3]))
	material.set_shader_parameter("waves", waves)
	grid.material = material
	var surface := MeshInstance3D.new()
	surface.name = str(pond.name) + "WaterSurface"
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	surface.mesh = grid
	surface.position = _v3(pond.p) * SOURCE_SCALE
	surface.position.y += float(pond.height) * SOURCE_SCALE - half.y
	surface.rotation.y = deg_to_rad(pond.yaw)
	if pond.name == "Pond":
		# WaterChurned vertices at the foot of the original mill waterfall.
		var mouth := surface.transform.affine_inverse() * Vector3(-118.0, surface.position.y, -85.4)
		material.set_shader_parameter("waterfall_mouth", Vector2(mouth.x, mouth.z))
		material.set_shader_parameter("bank_reflection",load("res://ch01_world/textures/pond_bank.jpg"))
		material.set_shader_parameter("river_mask",preload("res://ch01_world/textures/mill_pond_join.png"))
		material.set_shader_parameter("join_river",true)
		material.set_shader_parameter("pond_origin",Vector2(surface.position.x,surface.position.z))
		material.set_shader_parameter("pond_yaw",surface.rotation.y)
	surface.layers = 2
	add_child(surface)
	# One small cube per pond captures its actual banks and canopy. Distant sky
	# uses the same authored skylight as the village. Feedback from the water
	# surface itself is excluded. Ripples and the sunlight are evaluated live.
	var reflection := ReflectionProbe.new()
	reflection.name = str(pond.name) + "BankReflection"
	reflection.position = surface.position + Vector3.UP * 0.65
	reflection.rotation.y = surface.rotation.y
	reflection.size = Vector3(half.x * 2.2, 10.0, half.z * 2.2)
	reflection.max_distance = 125.0
	reflection.cull_mask = 1
	reflection.reflection_mask = 2
	reflection.enable_shadows = false
	reflection.box_projection = true
	reflection.update_mode = ReflectionProbe.UPDATE_ONCE
	reflection.hide()
	add_child(reflection)
	_pond_reflections.append(reflection)

func set_exterior_view(enabled: bool) -> void:
	_exterior_view = enabled and _world_active
	for probe in _pond_reflections: probe.visible = _exterior_view
	if _skybox: _skybox.visible = _exterior_view
	for player in _ambient_players:
		var mode := AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE if _exterior_view else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
		if player.callback_mode_process == mode: continue
		player.callback_mode_process = mode
		if _exterior_view and player.current_animation_length > 0:
			player.seek(fposmod(_animation_seconds, player.current_animation_length),true)

## The original drowning boxes are oriented; a character may stand on the bridge above them.
func is_water_hazard(world_position: Vector3) -> bool:
	if not _world_active:
		return false
	var local_point := to_local(world_position)
	for volume: Dictionary in _water:
		var point: Vector3 = volume.inverse * local_point
		var extent: Vector3 = volume.half
		if absf(point.x) <= extent.x and absf(point.y) <= extent.y and absf(point.z) <= extent.z:
			return true
	return false

func _process(_delta: float) -> void:
	if not _exterior_view: return
	if _river: _river.set_shader_parameter("water_time",_animation_seconds)
	if _world_active and _skybox:
		var camera := get_viewport().get_camera_3d()
		if camera:
			var eye_offset := (to_local(camera.global_position) - _sky_center) * _sky_offset
			_skybox.global_position = camera.global_position - eye_offset * _skybox.scale

	if not _world_active:
		return
	for pickup: Dictionary in _pickups:
		var node: MeshInstance3D = pickup.node
		if not node.is_visible_in_tree():
			continue
		var t := _animation_seconds + float(pickup.phase)
		if pickup.spin:
			node.rotation.y = t * 1.65
		if pickup.bob:
			node.position.y = (1.0 + sin(t * 2.1)) * 0.075

func _quat(values: Array) -> Quaternion:
	return Quaternion(values[0], values[1], values[2], values[3]).normalized()

func set_animation_time(seconds: float) -> void:
	_animation_seconds = maxf(seconds, 0.0)
	for player in _ambient_players:
		if not _exterior_view or player.current_animation_length <= 0.: continue
		var time:=fposmod(_animation_seconds,player.current_animation_length)
		if absf(player.current_animation_position-time)>.13:player.seek(time,true)

func _physics_process(delta: float) -> void:
	if not _world_active:
		return
	_animation_seconds += delta
	_advance_gate(delta)
	var players := get_tree().get_nodes_in_group("players")
	for lily in _scripted_lilies:
		if lily.visible: lily.sample(delta,players)
	for entry: Dictionary in _moving:
		var node: Node3D = entry.node
		if not node.visible:
			continue
		var clip: Dictionary = entry.clip
		var rotations: Array = clip.rotations
		var frame := fposmod((_animation_seconds * entry.speed + entry.offset) * 30.0, rotations.size() - 1)
		var i := floori(frame)
		var blend := frame - i
		var current_q := _quat(rotations[i]).slerp(_quat(rotations[i+1]), blend)
		var turn := Basis(current_q * entry.first_q_inverse)
		var translations: Array = clip.translations
		var displacement := (_v3(translations[i]).lerp(_v3(translations[i+1]), blend) - Vector3(entry.first_position)) * (100.0 * SOURCE_SCALE)
		var pivot: Vector3 = entry.pivot
		node.transform = entry.start * Transform3D(turn, pivot + displacement - turn * pivot)


func source_to_world(original: Vector3) -> Vector3:
	return to_global(original * SOURCE_SCALE)

func get_spawn_position() -> Vector3:
	return source_to_world(_v3(manifest.get("spawn", [-7.6, 4, 1430])))

func get_object(guid: String) -> Node3D:
	return _objects.get(guid.to_upper())

func _v3(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])

func _mesh(key: String) -> Mesh:
	if not _meshes.has(key):
		var asset: Dictionary = manifest["assets"].get(key, {})
		if asset.is_empty():
			return null
		var scene := load(str(asset["path"])) as PackedScene
		if not scene:
			push_error("Failed to load CH01 mesh " + key)
			return null
		var instance := scene.instantiate()
		var source := instance as MeshInstance3D
		if source == null:
			source = instance.find_child("*", true, false) as MeshInstance3D
		if source != null:
			if key.begins_with("htown01_water") and key != "htown01_water01.rgeom":
				# Meridian rendered gloss and colour over coincident triangles. Draw
				# the single complete WaterChurned layer once for correct blending.
				for i in source.mesh.get_surface_count():
					var base := source.mesh.surface_get_material(i)
					if base and "waterchurned" in base.resource_name:
						var surface := ArrayMesh.new()
						surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source.mesh.surface_get_arrays(i))
						if not _river:
							_river = ShaderMaterial.new()
							_river.shader = preload("res://ch01_world/river.gdshader")
							_river.set_shader_parameter("bank_view",preload("res://ch01_world/textures/mill_reflection.jpg"))
							_river.set_shader_parameter("surface_detail", preload("res://campaign/ch02_data/textures/watergloss.png"))
						surface.surface_set_material(0,_river)
						source.mesh = surface
						break
			if PICKUP_REFLECTIONS.data.has(key):
				_set_pickup_reflection(source.mesh, PICKUP_REFLECTIONS.data[key])
			if key in ["htown01_treea.rgeom", "inst_htown_appletree.rgeom", "inst_htown_appletree_lod2.rgeom", "inst_htown_treeb_lod2.rgeom", "inst_htown_treec_lod1.rgeom"]:
				if not _bark:
					_bark = ShaderMaterial.new()
					_bark.shader = preload("res://ch01_world/bark.gdshader")
					_bark.set_shader_parameter("bark", preload("res://ch01_world/textures/lvl_htown_trunktile_d.png"))
					_bark.set_shader_parameter("turf", preload("res://ch01_world/textures/lvl_htown_grass_d.png"))
					_bark.set_shader_parameter("shade_masks", preload("res://ch01_world/textures/tree_shade_atlas.png"))
					_bark.set_shader_parameter("grass_mask", preload("res://ch01_world/textures/tree_root_blend.png"))
				source.mesh.surface_set_material(0, _bark)
			if key.begins_with("inst_couragepoint_") or key == "inst_silverpenny.rgeom":
				for index in source.mesh.get_surface_count():
					var material := source.mesh.surface_get_material(index) as StandardMaterial3D
					if material and material.resource_name.ends_with("_shell"):
						material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					if material and material.resource_name.ends_with("_core") and material.albedo_texture:
						material.emission_enabled = true
						material.emission_texture = material.albedo_texture
						material.emission_energy_multiplier = 0.22 if key == "inst_silverpenny.rgeom" else 0.55
						if key == "inst_couragepoint_5.rgeom":
							material.albedo_color = Color(1.0,0.83,0.80)
							material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
							material.emission = Color(1.0,0.75,0.68)
							material.emission_energy_multiplier = 1.05
			if key == "htown01_water01.rgeom":
				for i in source.mesh.get_surface_count():
					var base := source.mesh.surface_get_material(i) as StandardMaterial3D
					var channels:Dictionary=preload("res://ch01_world/stream_materials.json").data
					if base and channels.has(base.resource_name):
						var row:Dictionary=channels[base.resource_name]
						var stream:=ShaderMaterial.new()
						stream.shader=preload("res://ch01_world/stream.gdshader")
						stream.set_shader_parameter("foam",base.albedo_texture)
						stream.set_shader_parameter("scroll",Vector2(row.rate[0],row.rate[1]))
						stream.set_shader_parameter("opacity",row.alpha)
						if row.mask!="":
							stream.set_shader_parameter("edge",load("res://ch01_world/textures/"+row.mask+".png"))
						stream.render_priority=int(row.order)-40
						source.mesh.surface_set_material(i,stream)
			if asset.has("terrain"):
				for index in source.mesh.get_surface_count():
					source.mesh.surface_set_material(index, _terrain_material(asset.terrain[index]))
			if asset.has("native_mix"):
				for index in source.mesh.get_surface_count():
					var material := source.mesh.surface_get_material(index)
					if material and asset.native_mix.has(material.resource_name):
						source.mesh.surface_set_material(index, _native_mix(asset.native_mix[material.resource_name]))
					elif key.begins_with("rm_playsurface_final_") and material is StandardMaterial3D:
						# These single-texture stretches share the baked RGB lighting
						# of the blended faces on either side of the original cliff.
						material.vertex_color_use_as_albedo = true
			_meshes[key] = source.mesh
		instance.free()
	return _meshes.get(key)

func _set_pickup_reflection(mesh: Mesh, maps: Array) -> void:
	for i in mesh.get_surface_count():
		var base := mesh.surface_get_material(i) as StandardMaterial3D
		if base == null or not base.resource_name.ends_with("_core"):
			continue
		var gloss := ShaderMaterial.new()
		gloss.resource_name = base.resource_name
		gloss.shader = preload("res://ch01_world/pickup_reflection.gdshader")
		gloss.set_shader_parameter("diffuse_map", base.albedo_texture)
		gloss.set_shader_parameter("gloss_mask", load("res://ch01_world/textures/%s.png" % maps[0]))
		gloss.set_shader_parameter("environment_map", load("res://ch01_world/textures/%s.png" % maps[1]))
		mesh.surface_set_material(i, gloss)

func _native_mix(textures: Array) -> ShaderMaterial:
	var key := str(textures)
	if not _terrain_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = preload("res://campaign/ch02_landscape.gdshader")
		material.set_shader_parameter("first_texture",load(textures[0]))
		material.set_shader_parameter("second_texture",load(textures[1]))
		_terrain_materials[key] = material
	return _terrain_materials[key]

func _terrain_material(textures: Array) -> ShaderMaterial:
	var key := str(textures[0]) + "/" + str(textures[1])
	if not _terrain_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = preload("res://ch01_world/terrain.gdshader")
		material.set_shader_parameter("mill_bank", str(textures[0]) == "lvl_htown_pondrocks_mip0_d")
		material.set_shader_parameter("base_texture", load("res://ch01_world/textures/%s.png" % textures[0]))
		material.set_shader_parameter("detail_texture", load("res://ch01_world/textures/%s.png" % textures[1]))
		material.set_shader_parameter("blend_map", preload("res://ch01_world/textures/lvl_htown_blend_mip0_m.png"))
		_terrain_materials[key] = material
	return _terrain_materials[key]

## Returns a detached mesh instance in Godot units.
func create_visual(resource_name: String) -> MeshInstance3D:
	var key := resource_name.replace("\\", "/").get_file().to_lower()
	if key.get_extension().is_empty():
		key += ".rgeom"
	var mesh := _mesh(key)
	if not mesh:
		return null
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	if key.begins_with("htown01_water"):
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.layers = 4
	if key == "inst_couragepoint_5.rgeom":
		if _red_glow_quad == null:
			_red_glow_quad = QuadMesh.new()
			_red_glow_quad.size = Vector2(1.25, 1.45)
			var glow_material := ShaderMaterial.new()
			glow_material.shader = preload("res://ch01_world/crystal_glow.gdshader")
			glow_material.set_shader_parameter("pickup_star", preload("res://ch01_world/textures/pickupstar01.png"))
			_red_glow_quad.material = glow_material
		var glow := MeshInstance3D.new()
		glow.name = "CourageGlow"
		glow.mesh = _red_glow_quad
		glow.position.y = mesh.get_aabb().get_center().y
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.add_child(glow)
	return visual

func _register(node: Node3D, row: Dictionary) -> void:
	var guid := str(row["guid"]).to_upper()
	node.name = str(row.get("name", "Object")).validate_node_name() + "_" + guid
	node.position = _v3(row["p"]) * SOURCE_SCALE
	node.rotation_degrees = _v3(row["r"])
	node.set_meta("source_guid", guid)
	node.set_meta("source_layer", row["layer"])
	node.set_meta("source_kind", row.get("kind", "Wall"))
	_objects[guid] = node
	if not _source_layers.has(row["layer"]):
		_source_layers[row["layer"]] = []
	_source_layers[row["layer"]].append(guid)
	add_child(node)

func _add_object(row: Dictionary) -> void:
	var info: Dictionary = manifest.assets[row.asset]
	if info.has("lily_scene") and manifest.lily_triggers.has(row.guid):
		var platform := preload("res://ch01_lilypad.gd").new()
		_register(platform,row)
		platform.configure(load(str(info.lily_scene)),manifest.lily_triggers[row.guid],SOURCE_SCALE)
		set_object_active(row.guid,row.active)
		_scripted_lilies.append(platform)
		return
	if info.has("animated_scene"):
		var scene := load(str(info.animated_scene)) as PackedScene
		var effect := scene.instantiate() as Node3D
		_register(effect,row)
		effect.scale = _v3(row.s)
		set_object_active(row.guid,row.active)
		var player := effect.find_child("AnimationPlayer",true,false) as AnimationPlayer
		if player:
			var animation := player.get_animation("ambient")
			if animation:
				animation.loop_mode = Animation.LOOP_LINEAR
				player.play("ambient")
				_ambient_players.append(player)
		return
	var visual := create_visual(row["asset"])
	if visual == null:
		return
	if str(row.asset).begins_with("inst_htown_cliffpiece"):
		# All 53 placements have distinct native baked lighting, sharing three collision meshes.
		var cliff := ShaderMaterial.new()
		cliff.shader = preload("res://ch01_world/cliff.gdshader")
		cliff.set_shader_parameter("placement", int(preload("res://ch01_world/cliff_light_rows.json").data[row.guid]))
		cliff.set_shader_parameter("vertex_colors", preload("res://ch01_world/textures/cliff_vertex_tints.png"))
		cliff.set_shader_parameter("grass", preload("res://ch01_world/textures/lvl_htown_grass_d.png"))
		cliff.set_shader_parameter("rock", preload("res://ch01_world/textures/lvl_htown_rockwallb_mip0_d.png"))
		visual.material_override = cliff
	if str(row.asset).begins_with("inst_couragepoint_"):
		# Translucent, self-lit courage pickups do not cast an opaque silhouette.
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if row.has("light_row"):
		for i in visual.mesh.get_surface_count():
			var blend := visual.mesh.surface_get_material(i) as ShaderMaterial
			if blend:
				var placed := blend.duplicate() as ShaderMaterial
				placed.set_shader_parameter("vertex_lights", load("res://campaign/ch02_data/textures/rock_vertexlight.png"))
				placed.set_shader_parameter("light_row", int(row.light_row))
				visual.set_surface_override_material(i, placed)
	var object: Node3D
	if (row.has("motion") or row["kind"] == "PushBox" or row.guid == HAMFAST_GATE) and row["collision"]:
		var platform := AnimatableBody3D.new()
		platform.sync_to_physics = false
		object = platform
	else:
		object = StaticBody3D.new() if row["collision"] else Node3D.new()
	if row.asset == "jar.rgeom":
		object.set_meta("melee_target", str(row.guid))
	if row.has("leaves"):
		var leaves_key := str(row.asset) + str(row.leaves)
		if not _foliage_materials.has(leaves_key):
			var mat := ShaderMaterial.new()
			mat.shader = preload("res://ch01_world/leaves.gdshader")
			var base := visual.mesh.surface_get_material(0) as StandardMaterial3D
			mat.set_shader_parameter("leaf_atlas",base.albedo_texture)
			var crown := visual.mesh.get_aabb()
			mat.set_shader_parameter("crown_center", crown.get_center())
			mat.set_shader_parameter("crown_extent", crown.size * 0.5)
			var d: Array = row.leaves
			mat.set_shader_parameter("distances",Vector2(d[3],d[4])*SOURCE_SCALE)
			mat.set_shader_parameter("rate",float(d[1]))
			mat.set_shader_parameter("phase_count",float(d[2]))
			mat.set_shader_parameter("base_roll",deg_to_rad(float(d[6])))
			mat.set_shader_parameter("max_roll",deg_to_rad(float(d[0])))
			mat.set_shader_parameter("max_pitch",deg_to_rad(float(d[5])))
			_foliage_materials[leaves_key] = mat
		visual.material_override = _foliage_materials[leaves_key]
	object.add_child(visual)
	if row["collision"]:
		var key := str(row["asset"])
		if not _shapes.has(key):
			if info.has("collision_hull"):
				var vertices := PackedVector3Array()
				for point: Array in info.collision_hull:
					vertices.append(_v3(point))
				var hull := ConvexPolygonShape3D.new()
				hull.points = vertices
				_shapes[key] = hull
			else:
				var shape := visual.mesh.create_trimesh_shape()
				if shape: shape.backface_collision = true
				_shapes[key] = shape
		if _shapes[key] != null:
			var collision := CollisionShape3D.new()
			collision.shape = _shapes[key]
			object.add_child(collision)
	_register(object, row)
	object.scale = _v3(row["s"])
	if row.kind == "SavePedestal":
		var glow := preload("res://campaign/save_glow.gd").new()
		glow.name = "SaveGlow"
		glow.position.y = visual.mesh.get_aabb().end.y + 0.30
		glow.seed_offset = str(row.guid).hash() % 10000
		object.add_child(glow)
		pedestals[row.guid] = object
	if row.guid == HAMFAST_GATE:
		_gate = object
		_gate_start = object.transform
	if row.get("spin",false) or row.get("bob",false):
		_pickups.append({"node": visual, "spin": bool(row.get("spin",false)), "bob": bool(row.get("bob",false)),
			"phase": float(str(row["guid"]).hash() % 1600) / 400.0})
	if row["kind"] == "PushBox":
		_push_body = object
		_push_bounds = visual.mesh.get_aabb()
		_push_shape = BoxShape3D.new()
		_push_shape.size = _push_bounds.size * Vector3(0.97,0.80,0.97)
	if row.has("motion") and manifest.get("motion", {}).has(row.motion):
		var clip: Dictionary = manifest.motion[row.motion]
		_moving.append({"node": object, "start": object.transform, "speed": float(row.speed),
			"offset": float(row.offset), "clip": clip, "first_q_inverse": _quat(clip.rotations[0]).inverse(),
			"first_position": _v3(clip.translations[0]), "pivot": _v3(clip.pivot) * (100.0 * SOURCE_SCALE)})
	if row["kind"] == "Skybox":
		_skybox = object
		_skybox.scale = Vector3.ONE * 220.0
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in visual.mesh.get_surface_count():
			var mat := visual.mesh.surface_get_material(i) as StandardMaterial3D
			if not mat or not mat.albedo_texture:
				continue
			mat.disable_fog = true
			var file_name := mat.albedo_texture.resource_path.get_file()
			if "hills" in file_name:
				var depth_order := file_name.split("hills")[1].left(1).to_int()
				mat.render_priority = -114 + depth_order
				mat.texture_repeat = false
			elif "clouds" in file_name:
				mat.render_priority = -117
				mat.albedo_color.a = 0.33
			else:
				mat.render_priority = -120
	set_object_active(str(row["guid"]), bool(row["active"]))

func light_saved_pedestal(guid: String) -> void:
	for key in pedestals:
		pedestals[key].get_node("SaveGlow").active = (key == guid)

func nearest_pedestal(at: Vector3, max_distance: float = 2.4) -> String:
	var best := ""
	for key in pedestals:
		var pedestal: Node3D = pedestals[key]
		var distance := at.distance_to(pedestal.global_position)
		if pedestal.is_visible_in_tree() and distance < max_distance:
			max_distance = distance
			best = str(key)
	return best

func _add_barrier(row: Dictionary) -> void:
	var wall := StaticBody3D.new()
	var box := BoxShape3D.new()
	box.size = (_v3(row["half"]).abs() * (2.0 * SOURCE_SCALE)).max(Vector3.ONE * 0.01)
	var collision := CollisionShape3D.new()
	collision.shape = box
	wall.add_child(collision)
	_register(wall, row)
	set_object_active(str(row["guid"]), true)

func set_object_active(guid: String, active: bool) -> void:
	var node := get_object(guid)
	if node == null:
		return
	node.set_meta("source_active", active)
	node.visible = active
	if node is CollisionObject3D:
		node.collision_layer = (17 if node.has_meta("melee_target") else 1) if active and _world_active else 0

func set_layer_active(layer_name: String, active: bool) -> void:
	for guid: String in _source_layers.get(layer_name.to_upper(), []):
		set_object_active(guid, active)

## Visibility alone does not disable static collision bodies during the indoor cutscene.
func set_world_active(active: bool) -> void:
	_world_active = active
	visible = active
	set_exterior_view(active)
	for node: Node3D in _objects.values():
		if node is CollisionObject3D:
			node.collision_layer = (17 if node.has_meta("melee_target") else 1) if active and node.get_meta("source_active", true) else 0


func get_push_position() -> Vector3:
	return _push_body.position if _push_body else Vector3.ZERO

func set_push_position(at: Vector3) -> void:
	if _push_body and at.is_finite():
		_push_body.position = at

## Called by the authority while a grounded player walks into the orchard hay bale.
func push_from_player(player: CharacterBody3D, movement: Vector2, delta: float) -> bool:
	if not _push_body or not _world_active or not player.is_on_floor() or movement.length_squared() < 0.04:
		return false
	var direction := Vector3(movement.x, 0.0, movement.y).normalized()
	var toward := _push_body.global_position - player.global_position
	if absf(toward.y) > 0.95:
		return false
	toward.y = 0.0
	if toward.length() > 1.6 or direction.dot(toward.normalized()) < 0.70:
		return false
	var shift := direction * 1.65 * clampf(delta,0.0,0.13)
	var target := _push_body.global_position + shift
	var excluded: Array[RID] = [_push_body.get_rid(), player.get_rid()]
	var floor_probe := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 0.32, target - Vector3.UP * 0.8, 1, excluded)
	var space := get_world_3d().direct_space_state
	var floor_hit := space.intersect_ray(floor_probe)
	if floor_hit.is_empty() or Vector3(floor_hit.normal).y < 0.72:
		return false
	var floor_position: Vector3 = floor_hit.position
	if is_water_hazard(floor_position):
		return false
	target.y = floor_position.y - _push_bounds.position.y + 0.015
	var overlap := PhysicsShapeQueryParameters3D.new()
	overlap.shape = _push_shape
	overlap.exclude = excluded
	overlap.collision_mask = 1
	overlap.transform = Transform3D(_push_body.global_basis,target) * Transform3D(Basis.IDENTITY,_push_bounds.get_center() + Vector3.UP * 0.08)
	if not space.intersect_shape(overlap,1).is_empty():
		return false
	_push_body.global_position = target
	return true


## Globals link 23 (KiddiesRunTrig), action 267: play the fence clip once as hide-and-seek starts.
func set_hamfast_gate_open(open: bool, instant := false) -> void:
	_gate_target = open
	if instant:
		_advance_gate(2.0)

func _advance_gate(delta: float) -> void:
	if not _gate or not manifest.motion.has(GATE_CLIP):
		return
	var rotations: Array = manifest.motion[GATE_CLIP].rotations
	var target := float(rotations.size()-1) if _gate_target else 0.0
	if _gate_frame == target:
		return
	_gate_frame = move_toward(_gate_frame,target,delta*30.0)
	var i := floori(_gate_frame)
	var q := _quat(rotations[i]).slerp(_quat(rotations[mini(i+1,rotations.size()-1)]),_gate_frame-i)
	_gate.transform = _gate_start * Transform3D(Basis(q * _quat(rotations[0]).inverse()),Vector3.ZERO)
