extends Node3D

const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const PORT := 40100
const MAX_PLAYERS := 4
const PLAYER_SCENE := preload("res://player.tscn")
const ENEMY_SCRIPT := preload("res://enemy.gd")
const SKELETON_ANIMATOR_SCRIPT := preload("res://skeleton_animator.gd")
const GARDEN_SPAWN := Vector3(0, 0.1, 10)

var players := {}
var _enemy: PrototypeGoblin
var _outdoor_visual_nodes: Array[Node3D] = []
var _objective_area: Area3D
var _pickup_area: Area3D
var _status: Label
var _objective: Label
var _health_label: Label
var _mode_label: Label
var _pickup_taken := false
var _health := 5
var _mod_objective_text := "Задача: дойти до Зелёного Дракона"
var _loaded_mod_names: Array[String] = []
var _legacy_block_instances: Array[String] = []
var _bag_end_spawn := Vector3(0, 0.15, 27)
var _bag_end_ready := false
var _in_bag_end := true
var _bag_end_exit_area: Area3D
var _bag_end_exit_available := false
var _gandalf: Node3D
var _gandalf_area: Area3D
var _gandalf_label: Label3D
var _gandalf_nearby := false
var _staff: Node3D
var _staff_area: Area3D
var _staff_nearby := false
var _staff_available := false
var _staff_taken := false
var _carried_staff: Node3D
var _chest: Node3D
var _conversation_active := false
var _conversation_elapsed := 0.0
var _conversation_index := 0
var _conversation_lines: Array[String] = []
var _conversation_gandalf_base_position := Vector3.ZERO
var _conversation_root_base: Dictionary = {}
var _conversation_gandalf_base_quaternion := Quaternion.IDENTITY
var _gandalf_talked := false
var _intro_active := false
var _intro_elapsed := 0.0
var _intro_total_elapsed := 0.0
var _intro_phase := 0
var _intro_camera_phase := -1
var _intro_gandalf_start := Vector3.ZERO
var _intro_gandalf_waypoint := Vector3.ZERO
var _intro_gandalf_target := Vector3.ZERO
var _intro_camera: Camera3D
var _intro_camera_path: Array = []
var _intro_gandalf_root_track: Array = []
var _intro_bilbo_root_track: Array = []
var _stick_gandalf_root_track: Array = []
var _intro_gandalf_root_base: Dictionary = {}
var _intro_gandalf_base_quaternion := Quaternion.IDENTITY
var _intro_bilbo_root_base: Dictionary = {}
var _intro_bilbo_visual_base_quaternion := Quaternion.IDENTITY
var _intro_bilbo_base_position := Vector3.ZERO
var _intro_source_duration := 28.566668
var _gandalf_stick_source_duration := 4.472
var _conversation_line_duration := 2.236
var _opening_animation_source: Dictionary = {}
var _opening_skeleton_source: Dictionary = {}
var _gandalf_skeleton_animator: HobbitSkeletonAnimator
var _bilbo_skeleton_animator: HobbitSkeletonAnimator
var _intro_gandalf_frames := 865
var _intro_bilbo_frames := 857
var _gandalf_stick_frames := 210
var _dialogue_panel: ColorRect
var _dialogue_label: Label
var _opening_source: Dictionary = {}

const INTRO_PHASE_DURATIONS: Array[float] = [3.0, 8.0, 8.0, 9.566668]

const INTRO_CUES := ["GANDALF_01_01", "GANDALF_01_02", "GANDALF_01_04"]

func _bag_end_subtitle(cue: String) -> String:
	var subtitles: Dictionary = preload("res://ch01_quests_data/catalog.json").data.subtitles
	var line: Array = subtitles[cue]
	var timing := RegEx.new()
	timing.compile("<[0-9.]+>")
	var body := timing.sub(str(line[0]), "", true).replace("  ", " ").strip_edges()
	return LanguageSettings.speaker(str(line[1])) + ": " + LanguageSettings.subtitle(body,cue)

func _ready() -> void:
	_build_world()
	_build_ui()
	_start_singleplayer()
	if "--prototype-test" in OS.get_cmdline_args():
		_run_prototype_test.call_deferred()
	else:
		_begin_intro_sequence.call_deferred()

func _process(delta: float) -> void:
	if _intro_active:
		_update_intro_sequence(delta)
	elif _conversation_active:
		_update_conversation(delta)

func _build_lighting() -> void:
	var environment := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#172b3a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#b7c9df")
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.72
	environment.environment = env
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -28, 0)
	sun.light_color = Color("#ffe5b1")
	sun.light_energy = 0.38
	sun.shadow_enabled = true
	add_child(sun)

func _build_world() -> void:
	_build_lighting()
	_add_box("Ground", Vector3(0, -0.35, 0), Vector3(42, 0.7, 32), Color("#4d7550"))
	_add_box("MainPath", Vector3(0, 0.02, 2), Vector3(42, 0.12, 5.5), Color("#b89565"))
	_add_box("PathCrossing", Vector3(-10, 0.03, -7), Vector3(15, 0.14, 4.0), Color("#b89565"))
	_add_house("GreenDragonInn", Vector3(-12, 0, -12), Vector3(6, 3.5, 5), Color("#aa6244"))
	_add_house("BilboHome", Vector3(10, 0, -10), Vector3(5, 3, 4), Color("#8d7352"))
	_add_house("Market", Vector3(14, 0, 8), Vector3(4, 2.7, 4), Color("#a37c49"))
	for position in [Vector3(-18, 0, -10), Vector3(-19, 0, 10), Vector3(-7, 0, -13), Vector3(2, 0, -13), Vector3(18, 0, -9), Vector3(19, 0, 14), Vector3(-16, 0, 15), Vector3(8, 0, 14)]:
		_add_tree(position)
	for position in [Vector3(-4, 0, 7), Vector3(5, 0, -5), Vector3(16, 0, -1), Vector3(-15, 0, 4)]:
		_add_fence(position)
	_add_legacy_tree(Vector3(-8, 0, 6))
	_add_legacy_mesh("res://legacy_import/STONEPILE.obj", "LegacyStonepile", Vector3(-2, 0.1, 4), 0.017, Vector3.ZERO)
	_load_legacy_block()
	_load_data_mods()
	_capture_outdoor_visuals()
	_load_bag_end_interior()

	_enemy = ENEMY_SCRIPT.new()
	_enemy.name = "GoblinSentinel"
	_enemy.position = Vector3(4, 0, 5)
	add_child(_enemy)
	_outdoor_visual_nodes.append(_enemy)

	_objective_area = _add_area("InnObjective", Vector3(-12, 1, -12), Vector3(5.5, 2.0, 4.5))
	_objective_area.body_entered.connect(_on_objective_entered)
	_pickup_area = _add_area("MushroomPickup", Vector3(7, 0.7, 5), Vector3(1.5, 1.5, 1.5))
	_pickup_area.body_entered.connect(_on_pickup_entered)
	var mushroom := MeshInstance3D.new()
	var mushroom_mesh := SphereMesh.new()
	mushroom_mesh.radius = 0.45
	mushroom_mesh.height = 0.7
	mushroom.mesh = mushroom_mesh
	var mushroom_mat := StandardMaterial3D.new()
	mushroom_mat.albedo_color = Color("#e58b57")
	mushroom.material_override = mushroom_mat
	mushroom.position = Vector3(7, 0.55, 5)
	add_child(mushroom)
	_outdoor_visual_nodes.append(mushroom)

func _capture_outdoor_visuals() -> void:
	_outdoor_visual_nodes.clear()
	for node in get_children():
		if node is Node3D and not node is WorldEnvironment and not node is DirectionalLight3D:
			_outdoor_visual_nodes.append(node)

func _set_outdoor_visibility(visible: bool) -> void:
	for node in _outdoor_visual_nodes:
		if is_instance_valid(node):
			node.visible = visible

func _add_box(node_name: String, position: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	mesh_instance.material_override = material
	body.add_child(mesh_instance)
	add_child(body)
	return body

func _add_collision_box(node_name: String, position: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	return body

func _load_bag_end_interior() -> void:
	# The small starting room comes from BAGEND.EXPORT's PlaySurface:
	# BAGENDINTERIOR_BE_BAGEND.RGEOM converted with HMCT/rgeom2obj.
	var file := FileAccess.open("res://legacy_import/BAGEND_INTERIOR.json", FileAccess.READ)
	if file == null:
		return
	var manifest = JSON.parse_string(file.get_as_text())
	if not manifest is Dictionary:
		return
	var position_data: Array = manifest.get("position", [0, 0, 0])
	var room_origin_data: Array = manifest.get("room_origin", [0, 0, 24])
	var spawn_offset_data: Array = manifest.get("spawn_offset", [0, 0.15, 3])
	var floor_data: Array = manifest.get("floor_size", [20.5, 0.35, 22.5])
	var door_position_data: Array = manifest.get("door_position", [-9.4, 1.0, 18.5])
	var door_size_data: Array = manifest.get("door_size", [1.4, 2.2, 2.4])
	if position_data.size() < 3 or room_origin_data.size() < 3 or spawn_offset_data.size() < 3 or floor_data.size() < 3 or door_position_data.size() < 3 or door_size_data.size() < 3:
		return
	var room_position := Vector3(float(position_data[0]), float(position_data[1]), float(position_data[2]))
	var room_origin := Vector3(float(room_origin_data[0]), float(room_origin_data[1]), float(room_origin_data[2]))
	_bag_end_spawn = room_origin + Vector3(float(spawn_offset_data[0]), float(spawn_offset_data[1]), float(spawn_offset_data[2]))
	var floor_size := Vector3(float(floor_data[0]), float(floor_data[1]), float(floor_data[2]))
	var door_position := Vector3(float(door_position_data[0]), float(door_position_data[1]), float(door_position_data[2]))
	var door_size := Vector3(float(door_size_data[0]), float(door_size_data[1]), float(door_size_data[2]))
	var asset := str(manifest.get("asset", "BAGENDINTERIOR_BE_BAGEND.obj"))
	var asset_scale := float(manifest.get("scale", 0.017))
	var asset_resource := load("res://legacy_import/" + asset)
	var room_from_scene := false
	if asset_resource is PackedScene:
		var room_instance: Node3D = asset_resource.instantiate()
		room_instance.name = "BagEndInterior"
		room_instance.position = room_position
		room_instance.scale = Vector3.ONE * asset_scale
		add_child(room_instance)
		room_from_scene = true
	elif not _add_legacy_mesh("res://legacy_import/" + asset, "BagEndInterior", room_position, asset_scale, Vector3.ZERO):
		return
	if bool(manifest.get("collision_mesh", true)):
		var collision_asset := "res://legacy_import/" + asset
		if room_from_scene and ResourceLoader.exists("res://legacy_import/BAGENDINTERIOR_BE_BAGEND.obj"):
			# The FBX is the stable visual import; the original OBJ supplies a
			# matching static collision hull for player/camera containment.
			collision_asset = "res://legacy_import/BAGENDINTERIOR_BE_BAGEND.obj"
		_add_legacy_mesh_collision(collision_asset, "BagEndInteriorCollision", room_position, asset_scale, Vector3.ZERO)
	_add_bag_end_shell(get_node("BagEndInterior"))
	_add_collision_box("BagEndFloor", room_origin + Vector3(0, -0.18, 0), floor_size)
	var wall_height := float(manifest.get("wall_height", 5.8))
	var wall_thickness := float(manifest.get("wall_thickness", 0.35))
	var half_width := floor_size.x * 0.5
	var half_depth := floor_size.z * 0.5
	var wall_y := wall_height * 0.5 - 0.05
	var west_min_z := room_origin.z - half_depth
	var west_max_z := room_origin.z + half_depth
	if absf(door_position.x - (room_origin.x - half_width)) < 1.0:
		var door_min_z := clampf(door_position.z - door_size.z * 0.5, west_min_z, west_max_z)
		var door_max_z := clampf(door_position.z + door_size.z * 0.5, west_min_z, west_max_z)
		var south_length := door_min_z - west_min_z
		var north_length := west_max_z - door_max_z
		if south_length > 0.1:
			_add_collision_box("BagEndWallWestSouth", room_origin + Vector3(-half_width, wall_y, -half_depth + south_length * 0.5), Vector3(wall_thickness, wall_height, south_length))
		if north_length > 0.1:
			_add_collision_box("BagEndWallWestNorth", room_origin + Vector3(-half_width, wall_y, door_max_z - room_origin.z + north_length * 0.5), Vector3(wall_thickness, wall_height, north_length))
	else:
		_add_collision_box("BagEndWallWest", room_origin + Vector3(-half_width, wall_y, 0), Vector3(wall_thickness, wall_height, floor_size.z))
	_add_collision_box("BagEndWallEast", room_origin + Vector3(half_width, wall_y, 0), Vector3(wall_thickness, wall_height, floor_size.z))
	_add_collision_box("BagEndWallNorth", room_origin + Vector3(0, wall_y, -half_depth), Vector3(floor_size.x, wall_height, wall_thickness))
	_add_collision_box("BagEndWallSouth", room_origin + Vector3(0, wall_y, half_depth), Vector3(floor_size.x, wall_height, wall_thickness))
	_bag_end_exit_area = _add_area("BagEndExit", door_position, door_size)
	_bag_end_exit_area.body_entered.connect(_on_bag_end_exit_entered)
	_bag_end_exit_area.body_exited.connect(_on_bag_end_exit_exited)
	var room_light := OmniLight3D.new()
	room_light.name = "BagEndHearthLight"
	room_light.position = room_origin + Vector3(-6.0, 3.2, -6.5)
	room_light.light_color = Color("#ffd0a0")
	room_light.light_energy = 0.85
	room_light.omni_range = 14.0
	room_light.shadow_enabled = true
	add_child(room_light)
	var ceiling_light := OmniLight3D.new()
	ceiling_light.name = "BagEndCeilingLight"
	ceiling_light.position = room_origin + Vector3(1.0, 5.0, 2.0)
	ceiling_light.light_color = Color("#ffe5c2")
	ceiling_light.light_energy = 0.4
	ceiling_light.omni_range = 18.0
	ceiling_light.shadow_enabled = true
	add_child(ceiling_light)
	_build_intro_props(room_position, room_origin)
	_bag_end_ready = true

func _add_bag_end_shell(room: Node3D) -> void:
	# BAGEND.EXPORT places both PlaySurfaces at identity. The room FBX uses
	# source units, while its separate sky and painted hills are exported in metres.
	var view:Node3D=preload("res://ch01_world/meshes/bagendinterior_be_bagendext.glb").instantiate()
	view.name="BagEndWindowScenery"
	room.add_child(view)
	view.scale=Vector3.ONE/room.scale.x
	for part:MeshInstance3D in view.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in part.mesh.get_surface_count():
			var source:=part.mesh.surface_get_material(i) as StandardMaterial3D
			if source and source.resource_name.contains("sky"):
				var painting:=source.duplicate() as StandardMaterial3D
				painting.vertex_color_use_as_albedo=false
				painting.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
				part.set_surface_override_material(i,painting)
	# Back only the openings in the authored room. Its arched aisles and the
	# alcove under the portraits extend well beyond the old ellipsoid.
	var surfaces := room.find_children("*","MeshInstance3D",true,false)
	if room is MeshInstance3D: surfaces.append(room)
	var bounds := AABB()
	for visual:MeshInstance3D in surfaces:
		if not visual.mesh: continue
		var local_bounds: AABB = (global_transform.affine_inverse() * visual.global_transform) * visual.get_aabb()
		bounds = local_bounds if not bounds.has_volume() else bounds.merge(local_bounds)
	if not bounds.has_volume(): return
	var shell := MeshInstance3D.new()
	shell.name = "BagEndInteriorShell"
	var mesh := BoxMesh.new()
	mesh.size = bounds.grow(1.2).size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#9d9b82")
	material.albedo_texture = preload("res://legacy_import/LVL_BagEnd_WallStucco[D].dds")
	material.cull_mode = BaseMaterial3D.CULL_FRONT
	material.roughness = 1.
	mesh.material = material
	shell.mesh = mesh
	shell.position = bounds.get_center()
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shell)

func _build_intro_props(room_position: Vector3, room_origin: Vector3) -> void:
	# These transforms come from the original BAGEND_INSTANCES1.EXPORT record.
	# Keeping them in a data file means the scene can be regenerated from the
	# reverse-engineered source instead of accumulating hand-tuned coordinates.
	var source_file := FileAccess.open("res://legacy_import/CH01_OPENING_SOURCE.json", FileAccess.READ)
	if source_file:
		var parsed = JSON.parse_string(source_file.get_as_text())
		if parsed is Dictionary:
			_opening_source = parsed
	var camera_file := FileAccess.open("res://legacy_import/CH01_CAMERA_PATH.json", FileAccess.READ)
	if camera_file:
		var camera_parsed = JSON.parse_string(camera_file.get_as_text())
		if camera_parsed is Dictionary:
			var camera_cinemas: Dictionary = camera_parsed.get("cinemas", {})
			var intro_source: Dictionary = camera_cinemas.get("intro", {})
			_intro_source_duration = float(intro_source.get("duration", _intro_source_duration))
			var camera_paths: Dictionary = camera_parsed.get("camera_paths", {})
			var intro_path: Dictionary = camera_paths.get(str(intro_source.get("camera_path_guid", "CA3DDF12_3268F000")), {})
			_intro_camera_path = intro_path.get("keyframes", [])
	var animation_file := FileAccess.open("res://legacy_import/CH01_ANIMATION_SOURCE.json", FileAccess.READ)
	if animation_file:
		var animation_parsed = JSON.parse_string(animation_file.get_as_text())
		if animation_parsed is Dictionary:
			_opening_animation_source = animation_parsed
			var animation_clips: Dictionary = animation_parsed.get("clips", {})
			var intro_gandalf: Dictionary = animation_clips.get("intro_gandalf", {})
			var intro_bilbo: Dictionary = animation_clips.get("intro_bilbo", {})
			var stick_gandalf: Dictionary = animation_clips.get("stick_gandalf", {})
			_intro_gandalf_frames = int(intro_gandalf.get("frames", _intro_gandalf_frames))
			_intro_bilbo_frames = int(intro_bilbo.get("frames", _intro_bilbo_frames))
			_gandalf_stick_frames = int(stick_gandalf.get("frames", _gandalf_stick_frames))
			_gandalf_stick_source_duration = float(_opening_source.get("cinematics", {}).get("gandalf_stick", {}).get("duration", _gandalf_stick_source_duration))
			_conversation_line_duration = _gandalf_stick_source_duration / 2.0
	var root_track_file := FileAccess.open("res://legacy_import/CH01_ROOT_TRACKS.json", FileAccess.READ)
	if root_track_file:
		var root_track_parsed = JSON.parse_string(root_track_file.get_as_text())
		if root_track_parsed is Dictionary:
			var root_clips: Dictionary = root_track_parsed.get("clips", {})
			_intro_gandalf_root_track = root_clips.get("intro_gandalf_root", {}).get("frames", [])
			_intro_bilbo_root_track = root_clips.get("intro_bilbo_root", {}).get("frames", [])
			_stick_gandalf_root_track = root_clips.get("stick_gandalf_root", {}).get("frames", [])
	var skeleton_file := FileAccess.open("res://legacy_import/CH01_SKELETON_TRACKS.json", FileAccess.READ)
	if skeleton_file and _uses_legacy_skin():
		var skeleton_parsed = JSON.parse_string(skeleton_file.get_as_text())
		if skeleton_parsed is Dictionary:
			_opening_skeleton_source = skeleton_parsed
	var source_scale := float(_opening_source.get("scale", 0.017))
	var scene_source: Dictionary = _opening_source.get("scene", {})
	var gandalf_source: Dictionary = scene_source.get("gandalf", {})
	var gandalf_data: Array = gandalf_source.get("position", [85.664124, -1694.278076, -184.749634])
	var gandalf_rotation: Array = gandalf_source.get("rotation", [0.0, -167.849976, 0.0])
	var source_gandalf_position := room_position + Vector3(float(gandalf_data[0]), float(gandalf_data[1]), float(gandalf_data[2])) * source_scale
	# The community Gandalf mesh has a different pivot from the NPC runtime
	# object. Keep the recovered transform above for provenance while staging the
	# skinned runtime bridge on the central platform.
	# The original cutscene approaches Bilbo from the side of the room.  Keep
	# that staging explicit: a straight line through the spawn point makes the
	# imported robe mesh visibly pass through Bilbo during the first camera cut.
	_intro_gandalf_target = room_origin + Vector3(-3.35, 0.45, 0.5)
	_intro_gandalf_waypoint = room_origin + Vector3(-3.85, 0.45, 1.55)
	_intro_gandalf_start = room_origin + Vector3(-4.35, 0.45, 2.65)
	var gandalf_position := _intro_gandalf_target
	var chest_source: Dictionary = scene_source.get("staff_chest", {})
	var chest_data: Array = chest_source.get("position", [-515.990112, -1664.828125, 325.710815])
	var chest_rotation: Array = chest_source.get("rotation", [0.0, -76.050003, 0.0])
	var chest_position := room_position + Vector3(float(chest_data[0]), float(chest_data[1]), float(chest_data[2])) * source_scale
	var gandalf_asset := "res://legacy_import/modern_gandalf/CHAR_GANDALF_BIND.fbx"
	if not ResourceLoader.exists(gandalf_asset):
		gandalf_asset = "res://legacy_import/gandalf.obj"
	_gandalf = _add_legacy_visual_instance(gandalf_asset, "Gandalf", gandalf_position, 0.012, Vector3(float(gandalf_rotation[0]), float(gandalf_rotation[1]), float(gandalf_rotation[2])))
	if _gandalf:
		if _uses_legacy_skin():
			_setup_legacy_gandalf_skin()
		_gandalf.set_meta("original_source_position", source_gandalf_position)
		_gandalf.set_meta("original_source_guid", str(gandalf_source.get("guid", "CA3DD190_7D9EA000")))
		_gandalf.set_meta("source_animation", "ch1cin1_gandalf_Intro")
		_gandalf.set_meta("source_animation_frames", _intro_gandalf_frames)
		_gandalf_area = _add_area("GandalfConversation", _gandalf.position + Vector3(0, 1.0, 0), Vector3(3.2, 2.2, 3.2))
		_gandalf_area.body_entered.connect(_on_gandalf_entered)
		_gandalf_area.body_exited.connect(_on_gandalf_exited)
		_gandalf_label = _add_world_label("Гэндальф", _gandalf.position + Vector3(0, 3.8, 0), Color("#f0d39b"))
	_chest = _add_legacy_mesh_instance("res://legacy_import/chest_wood.obj", "StaffChest", chest_position, 0.017, Vector3(float(chest_rotation[0]), float(chest_rotation[1]), float(chest_rotation[2])))
	if _chest:
		_chest.set_meta("original_source_position", room_position + Vector3(float(chest_data[0]), float(chest_data[1]), float(chest_data[2])) * source_scale)
		_chest.set_meta("original_source_guid", str(chest_source.get("guid", "CA3DD291_311D1400")))
		_add_world_label("Сундук", _chest.position + Vector3(0, 0.75, 0), Color("#dcb479"))
	_staff = _add_legacy_mesh_instance("res://legacy_import/walkingstick.obj", "WalkingStick", chest_position + Vector3(0, 0.55, 0), 0.012, Vector3(float(chest_rotation[0]), float(chest_rotation[1]), float(chest_rotation[2]) - 8.0))
	if _staff:
		_staff.visible = false
		_staff_area = _add_area("WalkingStickPickup", _staff.position, Vector3(2.4, 2.1, 2.4))
		_staff_area.monitoring = false
		_staff_area.body_entered.connect(_on_staff_entered)
		_staff_area.body_exited.connect(_on_staff_exited)

func _uses_legacy_skin() -> bool:
	return true

func _setup_legacy_gandalf_skin() -> void:
	_gandalf_skeleton_animator = SKELETON_ANIMATOR_SCRIPT.new()
	add_child(_gandalf_skeleton_animator)
	if not _gandalf_skeleton_animator.setup(_gandalf, _opening_skeleton_source.get("clips", {}), "intro_gandalf"):
		_gandalf_skeleton_animator.queue_free()
		_gandalf_skeleton_animator = null

func _add_legacy_mesh_instance(asset_path: String, node_name: String, position: Vector3, asset_scale: float, rotation_degrees: Vector3) -> Node3D:
	var resource := load(asset_path)
	if not resource is Mesh:
		return null
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = resource
	instance.position = position
	instance.scale = Vector3.ONE * asset_scale
	instance.rotation_degrees = rotation_degrees
	add_child(instance)
	return instance

func _add_legacy_visual_instance(asset_path: String, node_name: String, position: Vector3, asset_scale: float, rotation_degrees: Vector3) -> Node3D:
	var resource := load(asset_path)
	if resource is PackedScene:
		var scene_instance: Node = resource.instantiate()
		if scene_instance is Node3D:
			scene_instance.name = node_name
			scene_instance.position = position
			scene_instance.scale = Vector3.ONE * asset_scale
			scene_instance.rotation_degrees = rotation_degrees
			add_child(scene_instance)
			return scene_instance
	return _add_legacy_mesh_instance(asset_path, node_name, position, asset_scale, rotation_degrees)

func _add_world_label(text: String, position: Vector3, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 28
	label.outline_size = 6
	label.modulate = color
	label.position = position
	add_child(label)
	return label

func _begin_intro_sequence() -> void:
	if not _bag_end_ready or not players.has(1):
		return
	_intro_active = true
	_intro_elapsed = 0.0
	_intro_total_elapsed = 0.0
	_intro_phase = 0
	_intro_bilbo_base_position = players[1].global_position
	_intro_gandalf_root_base = _intro_gandalf_root_track[0] if not _intro_gandalf_root_track.is_empty() else {}
	_intro_bilbo_root_base = _intro_bilbo_root_track[0] if not _intro_bilbo_root_track.is_empty() else {}
	_intro_gandalf_base_quaternion = _gandalf.quaternion if _gandalf else Quaternion.IDENTITY
	var bilbo_visual: Node3D = players[1].get_node_or_null("BilboOriginalMesh")
	_intro_bilbo_visual_base_quaternion = bilbo_visual.quaternion if bilbo_visual else Quaternion.IDENTITY
	if _uses_legacy_skin() and bilbo_visual and _bilbo_skeleton_animator == null:
		_bilbo_skeleton_animator = SKELETON_ANIMATOR_SCRIPT.new()
		_bilbo_skeleton_animator.name = "BilboSkeletonAnimator"
		add_child(_bilbo_skeleton_animator)
		if not _bilbo_skeleton_animator.setup(bilbo_visual, _opening_skeleton_source.get("clips", {}), "intro_bilbo"):
			_bilbo_skeleton_animator.queue_free()
			_bilbo_skeleton_animator = null
	_staff_available = false
	players[1].set_controls_enabled(false)
	if _gandalf:
		if _gandalf_skeleton_animator:
			_gandalf_skeleton_animator.set_clip("intro_gandalf", 0.0)
		_gandalf.global_position = _intro_gandalf_start
		_update_intro_gandalf(0.0)
	_update_intro_bilbo_root()
	var player_camera: Camera3D = players[1].get_node_or_null("CameraPivot/PlayerCamera")
	if player_camera:
		player_camera.current = false
	_intro_camera = Camera3D.new()
	_intro_camera.name = "IntroCamera"
	_intro_camera.fov = 58.0
	add_child(_intro_camera)
	_intro_camera.current = true
	# Start from a known point inside the central Bag End room.  A newly
	# created Camera3D otherwise begins at the scene origin and briefly cuts
	# through the imported arches before the first frame is rendered.
	_intro_camera_phase = -1
	_intro_camera.global_position = Vector3(0.0, 2.8, 30.0)
	_objective.text = "Задача: взять посох из сундука"
	_status.text = "Локация: Hobbiton · Bag End · вступление"
	_show_dialogue(LanguageSettings.subtitle("Гэндальф приближается к дому Бильбо…"))
	_update_intro_camera()

func _update_intro_sequence(delta: float) -> void:
	_intro_elapsed += delta
	_intro_total_elapsed += delta
	_update_intro_gandalf(delta)
	_update_intro_bilbo_root()
	_update_intro_camera()
	var phase_duration := _intro_phase_duration(_intro_phase)
	if _intro_elapsed >= phase_duration:
		_advance_intro_phase()

func _advance_intro_phase() -> void:
	_intro_elapsed = 0.0
	_intro_phase += 1
	if _intro_phase >= INTRO_CUES.size() + 1:
		_finish_intro_sequence()
		return
	if _intro_phase == 1:
		_show_dialogue(_bag_end_subtitle(INTRO_CUES[0]))
	elif _intro_phase == 2:
		_show_dialogue(_bag_end_subtitle(INTRO_CUES[1]))
	elif _intro_phase == 3:
		_show_dialogue(_bag_end_subtitle(INTRO_CUES[2]))

func _update_intro_gandalf(_delta: float) -> void:
	if not _gandalf:
		return
	var progress := 1.0
	if _intro_active and _intro_phase == 0:
		progress = clampf(_intro_elapsed / _intro_phase_duration(0), 0.0, 1.0)
		progress = progress * progress * (3.0 - 2.0 * progress)
	# Use a two-segment side approach instead of a direct lerp.  This keeps the
	# cinematic movement readable while preserving a clear silhouette around
	# Bilbo's body for the whole opening beat.
	if _intro_active and _intro_phase == 0 and progress < 0.58:
		var approach_t := smoothstep(0.0, 0.58, progress)
		_gandalf.global_position = _intro_gandalf_start.lerp(_intro_gandalf_waypoint, approach_t)
	elif _intro_active and _intro_phase == 0:
		var settle_t := smoothstep(0.58, 1.0, progress)
		_gandalf.global_position = _intro_gandalf_waypoint.lerp(_intro_gandalf_target, settle_t)
	else:
		_gandalf.global_position = _intro_gandalf_target
	var root_frame := _sample_root_track(_intro_gandalf_root_track, _intro_total_elapsed / maxf(_intro_source_duration, 0.001))
	var root_translation: Array = root_frame.get("translation", [])
	var base_translation: Array = _intro_gandalf_root_base.get("translation", [])
	if root_translation.size() >= 3 and base_translation.size() >= 3:
		_gandalf.global_position += Vector3(
			(float(root_translation[0]) - float(base_translation[0])) * float(_opening_source.get("scale", 0.017)),
			(float(root_translation[1]) - float(base_translation[1])) * float(_opening_source.get("scale", 0.017)),
			(float(root_translation[2]) - float(base_translation[2])) * float(_opening_source.get("scale", 0.017))
		)
	_apply_root_rotation(_gandalf, root_frame, _intro_gandalf_root_base, _intro_gandalf_base_quaternion)
	if _gandalf_skeleton_animator:
		_gandalf_skeleton_animator.set_clip("intro_gandalf", _intro_total_elapsed / maxf(_intro_source_duration, 0.001))
	_keep_intro_actors_separated()
	if _gandalf_area:
		_gandalf_area.global_position = _gandalf.global_position + Vector3(0, 1.0, 0)
	if _gandalf_label:
		_gandalf_label.global_position = _gandalf.global_position + Vector3(0, 3.8, 0)

func _update_intro_bilbo_root() -> void:
	if not _intro_active or not players.has(1) or _intro_bilbo_root_track.is_empty():
		return
	var frame := _sample_root_track(_intro_bilbo_root_track, _intro_total_elapsed / maxf(_intro_source_duration, 0.001))
	var translation: Array = frame.get("translation", [])
	var base_translation: Array = _intro_bilbo_root_base.get("translation", [])
	var bilbo_visual: Node3D = players[1].get_node_or_null("BilboOriginalMesh")
	_apply_root_rotation(bilbo_visual, frame, _intro_bilbo_root_base, _intro_bilbo_visual_base_quaternion)
	if _bilbo_skeleton_animator:
		_bilbo_skeleton_animator.set_clip("intro_bilbo", _intro_total_elapsed / maxf(_intro_source_duration, 0.001))
	if translation.size() < 3 or base_translation.size() < 3:
		return
	var source_scale := float(_opening_source.get("scale", 0.017))
	players[1].global_position = _intro_bilbo_base_position + Vector3(
		(float(translation[0]) - float(base_translation[0])) * source_scale,
		(float(translation[1]) - float(base_translation[1])) * source_scale,
		(float(translation[2]) - float(base_translation[2])) * source_scale
	)

func _sample_root_track(track: Array, path_t: float) -> Dictionary:
	if track.is_empty():
		return {}
	var index := clampi(int(round(clampf(path_t, 0.0, 1.0) * float(track.size() - 1))), 0, track.size() - 1)
	var frame = track[index]
	return frame if frame is Dictionary else {}

func _apply_root_rotation(actor: Node3D, frame: Dictionary, base_frame: Dictionary, base_quaternion: Quaternion) -> void:
	if not actor:
		return
	var rotation_data: Array = frame.get("rotation", [])
	var base_rotation_data: Array = base_frame.get("rotation", [])
	if rotation_data.size() < 4 or base_rotation_data.size() < 4:
		return
	var source_rotation := Quaternion(
		float(rotation_data[0]), float(rotation_data[1]), float(rotation_data[2]), float(rotation_data[3])
	).normalized()
	var source_base_rotation := Quaternion(
		float(base_rotation_data[0]), float(base_rotation_data[1]), float(base_rotation_data[2]), float(base_rotation_data[3])
	).normalized()
	var relative_rotation := (source_base_rotation.inverse() * source_rotation).normalized()
	actor.quaternion = (base_quaternion * relative_rotation).normalized()

func _keep_intro_actors_separated() -> void:
	if not _intro_active or not _gandalf or not players.has(1):
		return
	var player: Node3D = players[1]
	var flat_delta := Vector2(_gandalf.global_position.x - player.global_position.x, _gandalf.global_position.z - player.global_position.z)
	const MIN_INTRO_ACTOR_DISTANCE := 3.05
	if flat_delta.length() >= MIN_INTRO_ACTOR_DISTANCE:
		return
	var side := -1.0 if _gandalf.global_position.x <= player.global_position.x else 1.0
	_gandalf.global_position.x = player.global_position.x + side * MIN_INTRO_ACTOR_DISTANCE

func _intro_phase_duration(phase: int) -> float:
	# The camera and both character clips are sourced from the 28.566668-second
	# CH01 cinema.  Keep the same editorial cuts while taking the final beat
	# from the recovered cinema duration instead of a second hand-written total.
	if phase == 0:
		return INTRO_PHASE_DURATIONS[0]
	if phase == 1 or phase == 2:
		return INTRO_PHASE_DURATIONS[phase]
	return maxf(0.1, _intro_source_duration - INTRO_PHASE_DURATIONS[0] - INTRO_PHASE_DURATIONS[1] - INTRO_PHASE_DURATIONS[2])

func _update_intro_camera() -> void:
	if not _intro_camera:
		return
	var player: Node3D = players.get(1)
	var target := _gandalf.global_position + Vector3(0, 1.4, 0) if _gandalf else _bag_end_spawn + Vector3.UP
	var camera_position := Vector3(0.0, 2.8, 30.0)
	var using_source_path := _intro_camera_path.size() > 1 and _intro_phase <= 2
	if using_source_path:
		var path_t := clampf(_intro_total_elapsed / maxf(_intro_source_duration, 0.001), 0.0, 1.0)
		var path_position := _sample_intro_camera_path(path_t)
		if path_position != Vector3.INF:
			camera_position = path_position
	# Keep the first two dialogue beats on the central platform.  The imported
	# Bag End mesh has deep decorative arches; side angles put the lens inside
	# those beams even though the player remains in the room.
	if not using_source_path and (_intro_phase == 1 or _intro_phase == 2):
		camera_position = Vector3(0.0, 2.8, 30.0)
	elif not using_source_path and _intro_phase >= 3:
		# A clean cut to the chest makes the staff objective readable without
		# taking the camera through the fireplace arch.
		camera_position = Vector3(-4.0, 2.5, 26.0)
		if _chest:
			target = _chest.global_position + Vector3.UP * 0.65
	if player and _intro_phase == 0:
		target = player.global_position + Vector3.UP * 1.0
	camera_position.x = clampf(camera_position.x, -8.0, 8.0)
	camera_position.y = clampf(camera_position.y, 1.6, 4.2)
	camera_position.z = clampf(camera_position.z, 18.5, 31.5)
	camera_position = _keep_intro_camera_out_of_walls(camera_position, target)
	if using_source_path:
		_intro_camera.global_position = camera_position
		_intro_camera_phase = _intro_phase
	elif _intro_camera_phase != _intro_phase:
		# Treat a dialogue beat as a deliberate cinematic cut.  This prevents a
		# straight-line interpolation between two safe viewpoints from crossing
		# a wall or decorative arch in the radial room.
		_intro_camera.global_position = camera_position
		_intro_camera_phase = _intro_phase
	else:
		_intro_camera.global_position = _intro_camera.global_position.lerp(camera_position, 0.08)
	_intro_camera.look_at(target, Vector3.UP)

func _sample_intro_camera_path(path_t: float) -> Vector3:
	if _intro_camera_path.is_empty():
		return Vector3.INF
	var scaled_index := path_t * float(_intro_camera_path.size() - 1)
	var lower_index := clampi(int(floor(scaled_index)), 0, _intro_camera_path.size() - 1)
	var upper_index := clampi(lower_index + 1, 0, _intro_camera_path.size() - 1)
	var blend := scaled_index - float(lower_index)
	var lower_frame: Dictionary = _intro_camera_path[lower_index]
	var upper_frame: Dictionary = _intro_camera_path[upper_index]
	var lower_data: Array = lower_frame.get("position", [])
	var upper_data: Array = upper_frame.get("position", [])
	if lower_data.size() < 3 or upper_data.size() < 3:
		return Vector3.INF
	var lower_position := Vector3(float(lower_data[0]), float(lower_data[1]), float(lower_data[2]))
	var upper_position := Vector3(float(upper_data[0]), float(upper_data[1]), float(upper_data[2]))
	return lower_position.lerp(upper_position, blend)

func _keep_intro_camera_out_of_walls(desired: Vector3, target: Vector3) -> Vector3:
	var target_distance := desired.distance_to(target)
	if target_distance > 0.001 and target_distance < 4.5:
		desired = target + (desired - target).normalized() * 4.5
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(target, desired)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var excluded: Array[RID] = []
	var player: Node3D = players.get(1)
	if player:
		excluded.append(player.get_rid())
	query.exclude = excluded
	var hit := space_state.intersect_ray(query)
	if hit.is_empty():
		return desired
	var hit_position: Vector3 = hit.get("position", desired)
	var direction := (desired - target).normalized()
	return hit_position - direction * 0.35

func _finish_intro_sequence() -> void:
	_intro_active = false
	_update_intro_gandalf(0.0)
	_staff_available = true
	if _staff:
		_staff.visible = not _staff_taken
	if _staff_area:
		_staff_area.monitoring = not _staff_taken
	var player: HobbitPlayer = players.get(1)
	if player:
		player.set_controls_enabled(true)
		var player_camera: Camera3D = player.get_node_or_null("CameraPivot/PlayerCamera")
		if player_camera:
			player_camera.current = true
	if _intro_camera:
		_intro_camera.current = false
		_intro_camera.queue_free()
		_intro_camera = null
	_hide_dialogue()
	_objective.text = "Задача: взять посох из сундука"
	_status.text = "Начало: найдите сундук в боковой комнате"

func _show_dialogue(text: String, _id := "") -> void:
	if _dialogue_panel:
		_dialogue_panel.visible = LanguageSettings.subtitles_enabled()
	if _dialogue_label:
		_dialogue_label.text = text

func _hide_dialogue() -> void:
	if _dialogue_panel:
		_dialogue_panel.visible = false

func _start_gandalf_conversation() -> void:
	if not _staff_taken:
		_status.text = "Гэндальф: сначала возьмите посох из сундука"
		return
	if _gandalf_talked or _conversation_active:
		return
	_conversation_active = true
	_conversation_elapsed = 0.0
	_conversation_index = 0
	_conversation_gandalf_base_position = _gandalf.global_position if _gandalf else Vector3.ZERO
	_conversation_root_base = _stick_gandalf_root_track[0] if not _stick_gandalf_root_track.is_empty() else {}
	_conversation_gandalf_base_quaternion = _gandalf.quaternion if _gandalf else Quaternion.IDENTITY
	if _gandalf_skeleton_animator:
		_gandalf_skeleton_animator.set_clip("stick_gandalf", 0.0)
	var caption := _bag_end_subtitle("GANDALF_01_05")
	var pause := caption.find(". ")
	_conversation_lines = [caption]
	if pause >= 0:
		_conversation_lines[0] = caption.left(pause + 1)
		_conversation_lines.append(caption.get_slice(": ", 0) + ": " + caption.substr(pause + 2))
	players[1].set_controls_enabled(false)
	_show_dialogue(_conversation_lines[0])

func _update_conversation(delta: float) -> void:
	_conversation_elapsed += delta
	_update_stick_gandalf_root()
	if _conversation_elapsed >= _conversation_line_duration:
		_advance_conversation()

func _update_stick_gandalf_root() -> void:
	if not _conversation_active or not _gandalf or _stick_gandalf_root_track.is_empty():
		return
	var elapsed := float(_conversation_index) * _conversation_line_duration + _conversation_elapsed
	var frame := _sample_root_track(_stick_gandalf_root_track, elapsed / maxf(_gandalf_stick_source_duration, 0.001))
	var translation: Array = frame.get("translation", [])
	var base_translation: Array = _conversation_root_base.get("translation", [])
	if translation.size() < 3 or base_translation.size() < 3:
		return
	var source_scale := float(_opening_source.get("scale", 0.017))
	_gandalf.global_position = _conversation_gandalf_base_position + Vector3(
		(float(translation[0]) - float(base_translation[0])) * source_scale,
		(float(translation[1]) - float(base_translation[1])) * source_scale,
		(float(translation[2]) - float(base_translation[2])) * source_scale
	)
	_apply_root_rotation(_gandalf, frame, _conversation_root_base, _conversation_gandalf_base_quaternion)
	if _gandalf_skeleton_animator:
		_gandalf_skeleton_animator.set_clip("stick_gandalf", elapsed / maxf(_gandalf_stick_source_duration, 0.001))
	if _gandalf_area:
		_gandalf_area.global_position = _gandalf.global_position + Vector3(0, 1.0, 0)
	if _gandalf_label:
		_gandalf_label.global_position = _gandalf.global_position + Vector3(0, 3.8, 0)

func _advance_conversation() -> void:
	_conversation_elapsed = 0.0
	_conversation_index += 1
	if _conversation_index >= _conversation_lines.size():
		_finish_conversation()
	else:
		_show_dialogue(_conversation_lines[_conversation_index])

func _finish_conversation() -> void:
	_conversation_active = false
	_gandalf_talked = true
	players[1].set_controls_enabled(true)
	_hide_dialogue()
	_objective.text = _mod_objective_text
	_status.text = "Гэндальф: путь к Зелёному Дракону открыт"

func _take_staff() -> void:
	if not _staff_available or _staff_taken or not _staff_nearby:
		return
	_staff_taken = true
	_staff_available = false
	if _staff:
		_staff.visible = false
	if _staff_area:
		_staff_area.monitoring = false
	_attach_staff_to_player()
	_objective.text = "Задача: поговорить с Гэндальфом"
	_status.text = "Посох найден ✓ · вернитесь к Гэндальфу"

func _attach_staff_to_player() -> void:
	if _carried_staff or not players.has(1) or not _staff:
		return
	var player: HobbitPlayer = players[1]
	_carried_staff = _staff.duplicate()
	_carried_staff.name = "BilboCarriedStaff"
	_carried_staff.visible = true
	_carried_staff.position = Vector3(0.42, 1.1, 0.14)
	_carried_staff.rotation_degrees = Vector3(0, 12, -22)
	player.add_child(_carried_staff)

func _on_gandalf_entered(body: Node3D) -> void:
	if body.is_in_group("local_player") and _in_bag_end and not _intro_active:
		_gandalf_nearby = true
		if _staff_taken and not _gandalf_talked:
			_status.text = "E — поговорить с Гэндальфом"
		elif not _staff_taken:
			_status.text = "Гэндальф: найдите посох в сундуке"

func _on_gandalf_exited(body: Node3D) -> void:
	if body.is_in_group("local_player"):
		_gandalf_nearby = false

func _on_staff_entered(body: Node3D) -> void:
	if body.is_in_group("local_player") and _staff_available and not _staff_taken:
		_staff_nearby = true
		_status.text = "E — взять посох"

func _on_staff_exited(body: Node3D) -> void:
	if body.is_in_group("local_player"):
		_staff_nearby = false


func _add_house(node_name: String, position: Vector3, size: Vector3, color: Color) -> void:
	_add_box(node_name, position + Vector3(0, size.y * 0.5, 0), size, color)
	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(size.x + 0.8, 1.3, size.z + 0.8)
	roof_mesh.left_to_right = 0.5
	roof.mesh = roof_mesh
	var roof_material := StandardMaterial3D.new()
	roof_material.albedo_color = Color("#3a2730")
	roof.material_override = roof_material
	roof.position = position + Vector3(0, size.y + 0.55, 0)
	add_child(roof)

func _add_tree(position: Vector3) -> void:
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.22
	trunk_mesh.bottom_radius = 0.35
	trunk_mesh.height = 2.4
	trunk.mesh = trunk_mesh
	var trunk_mat := StandardMaterial3D.new()
	trunk_mat.albedo_color = Color("#4b3021")
	trunk.material_override = trunk_mat
	trunk.position = position + Vector3(0, 1.2, 0)
	add_child(trunk)
	var crown := MeshInstance3D.new()
	var crown_mesh := SphereMesh.new()
	crown_mesh.radius = 1.7
	crown_mesh.height = 3.2
	crown.mesh = crown_mesh
	var crown_mat := StandardMaterial3D.new()
	crown_mat.albedo_color = Color("#2f6a4b")
	crown.material_override = crown_mat
	crown.position = position + Vector3(0, 3.0, 0)
	add_child(crown)

func _add_fence(position: Vector3) -> void:
	for index in 3:
		_add_box("FencePost", position + Vector3(index * 1.3 - 1.3, 0.65, 0), Vector3(0.18, 1.3, 0.18), Color("#6d452d"))
	_add_box("FenceRail", position + Vector3(0, 0.75, 0), Vector3(3.0, 0.16, 0.16), Color("#6d452d"))

func _add_legacy_tree(position: Vector3) -> void:
	# HMCT/rgeom2obj converted this original Hobbiton asset from .RGEOM to .OBJ.
	# The old coordinate system is scaled and rotated into Godot space here.
	_add_legacy_mesh("res://legacy_import/INST_HTOWN_APPLETREE.obj", "LegacyAppleTree", position, 0.017, Vector3.ZERO)

func _add_legacy_mesh(asset_path: String, node_name: String, position: Vector3, asset_scale: float, rotation_degrees: Vector3, collision_size: Vector3 = Vector3.ZERO) -> bool:
	var resource := load(asset_path)
	var instance: Node3D
	if resource is PackedScene:
		var packed_instance = resource.instantiate()
		if packed_instance is Node3D:
			instance = packed_instance
	elif resource is Mesh:
		instance = MeshInstance3D.new()
		instance.name = node_name
		instance.mesh = resource
	if instance == null:
		return false
	instance.name = node_name
	instance.position = position
	instance.scale = Vector3.ONE * asset_scale
	instance.rotation_degrees = rotation_degrees
	add_child(instance)
	if collision_size.length_squared() > 0.001:
		var collision_body := StaticBody3D.new()
		collision_body.name = node_name + "Collision"
		collision_body.position = position
		collision_body.rotation_degrees = rotation_degrees
		var collision_shape := CollisionShape3D.new()
		var collision_box := BoxShape3D.new()
		collision_box.size = collision_size
		collision_shape.shape = collision_box
		collision_body.add_child(collision_shape)
		add_child(collision_body)
	return true

func _add_legacy_mesh_collision(asset_path: String, node_name: String, position: Vector3, asset_scale: float, rotation_degrees: Vector3) -> bool:
	var resource := load(asset_path)
	if not resource is Mesh:
		return false
	var collision_shape := CollisionShape3D.new()
	collision_shape.shape = resource.create_trimesh_shape()
	if collision_shape.shape == null:
		return false
	var collision_body := StaticBody3D.new()
	collision_body.name = node_name + "CollisionMesh"
	collision_body.position = position
	collision_body.scale = Vector3.ONE * asset_scale
	collision_body.rotation_degrees = rotation_degrees
	collision_body.add_child(collision_shape)
	add_child(collision_body)
	return true

func _load_legacy_block() -> void:
	# This manifest was generated from CH01_HOBBITON/APPLEORCHARD_GEN.EXPORT.
	# rgeom2obj already uses Y-up coordinates for Godot, so only the original
	# vertical-axis yaw is retained; an extra X=90 rotation would lay the well down.
	# It keeps the conversion result data-driven so the same path can later load
	# additional exported blocks supplied by mods.
	var file := FileAccess.open("res://legacy_import/APPLEORCHARD_GEN.json", FileAccess.READ)
	if file == null:
		return
	var manifest = JSON.parse_string(file.get_as_text())
	if not manifest is Dictionary:
		return
	var asset_scale := float(manifest.get("scale", 0.017))
	for item in manifest.get("instances", []):
		if not item is Dictionary:
			continue
		var position_data: Array = item.get("position", [0, 0, 0])
		var rotation_data: Array = item.get("rotation_degrees", [90, 0, 0])
		var collision_data: Array = item.get("collision_size", [0, 0, 0])
		if position_data.size() < 3 or rotation_data.size() < 3:
			continue
		var position := Vector3(float(position_data[0]), float(position_data[1]), float(position_data[2]))
		var rotation := Vector3(float(rotation_data[0]), float(rotation_data[1]), float(rotation_data[2]))
		var collision_size := Vector3.ZERO
		if collision_data.size() >= 3:
			collision_size = Vector3(float(collision_data[0]), float(collision_data[1]), float(collision_data[2]))
		var node_name := str(item.get("name", "LegacyAppleOrchardProp"))
		var asset := str(item.get("asset", ""))
		if asset.is_empty():
			continue
		if _add_legacy_mesh("res://legacy_import/" + asset, node_name, position, asset_scale, rotation, collision_size):
			_legacy_block_instances.append(node_name)

func _add_area(node_name: String, position: Vector3, size: Vector3) -> Area3D:
	var area := Area3D.new()
	area.name = node_name
	area.position = position
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	add_child(area)
	return area

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := ColorRect.new()
	panel.color = Color(0.03, 0.05, 0.08, 0.82)
	panel.position = Vector2(18, 18)
	panel.size = Vector2(360, 166)
	layer.add_child(panel)
	_mode_label = _make_label(layer, Vector2(36, 30), Vector2(325, 28), "HOBBITON VERTICAL SLICE", 22, Color("#f2d29b"))
	_status = _make_label(layer, Vector2(36, 64), Vector2(325, 25), "Статус: одиночный режим", 16, Color("#b8d9d0"))
	_objective = _make_label(layer, Vector2(36, 92), Vector2(325, 44), _mod_objective_text, 17, Color("#ffffff"))
	_health_label = _make_label(layer, Vector2(36, 137), Vector2(325, 24), "Здоровье: 5   |   E — подобрать гриб", 15, Color("#f4b5a6"))
	_dialogue_panel = ColorRect.new()
	_dialogue_panel.color = Color(0.02, 0.025, 0.04, 0.9)
	_dialogue_panel.position = Vector2(190, 520)
	_dialogue_panel.size = Vector2(900, 92)
	_dialogue_panel.visible = false
	layer.add_child(_dialogue_panel)
	_dialogue_label = _make_label(_dialogue_panel, Vector2(26, 18), Vector2(848, 56), "", 21, Color("#f6e4c2"))
	_dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var help := _make_label(layer, Vector2(18, 654), Vector2(1220, 42), "WASD — бег   V — шаг   Shift/Ctrl — красться   Space — прыжок   E — взаимодействие   Enter — продолжить сцену   B — дом Бильбо   G — сад   H — хост   J — подключиться", 15, Color("#e1e7e9"))
	help.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))

func _make_label(parent: Node, position: Vector2, size: Vector2, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.position = position
	label.size = size
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func _start_singleplayer() -> void:
	_spawn_player(1, _current_spawn_position(), Color("#d9b36c"))
	_set_outdoor_visibility(not _in_bag_end)
	_status.text = "Статус: одиночный режим · дом Бильбо" if _in_bag_end else "Статус: одиночный режим · сад"
	if not _loaded_mod_names.is_empty():
		_status.text += " · мод: " + ", ".join(_loaded_mod_names)
	_enemy.target = players[1]

func _current_spawn_position() -> Vector3:
	return _bag_end_spawn if _in_bag_end and _bag_end_ready else GARDEN_SPAWN

func _move_to_bag_end() -> void:
	if not _bag_end_ready or not players.has(1):
		return
	var player: HobbitPlayer = players[1]
	_intro_active = false
	_conversation_active = false
	player.global_position = _bag_end_spawn
	player.velocity = Vector3.ZERO
	player.set_controls_enabled(true)
	player.set_indoor_camera(true)
	_in_bag_end = true
	_set_outdoor_visibility(false)
	_bag_end_exit_available = false
	_status.text = "Локация: дом Бильбо · начальная комната"

func _move_to_garden() -> void:
	if not players.has(1):
		return
	var player: HobbitPlayer = players[1]
	_intro_active = false
	_conversation_active = false
	player.global_position = GARDEN_SPAWN
	player.velocity = Vector3.ZERO
	player.set_controls_enabled(true)
	player.set_indoor_camera(false)
	_in_bag_end = false
	_set_outdoor_visibility(true)
	_bag_end_exit_available = false
	_status.text = "Локация: Hobbiton · сад"

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if _intro_active:
			if event.keycode == KEY_ESCAPE:
				_finish_intro_sequence()
			elif event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
				_advance_intro_phase()
			return
		if _conversation_active:
			if event.keycode == KEY_ESCAPE or event.keycode == KEY_ENTER or event.keycode == KEY_SPACE:
				_advance_conversation()
			return
		if event.keycode == KEY_H:
			_host_game()
		elif event.keycode == KEY_J:
			_join_game("127.0.0.1")
		elif event.keycode == KEY_B:
			_move_to_bag_end()
		elif event.keycode == KEY_G:
			_move_to_garden()
		elif event.keycode == KEY_E and _in_bag_end:
			if _gandalf_nearby:
				_start_gandalf_conversation()
			elif _staff_nearby:
				_take_staff()
			elif _bag_end_exit_available:
				_move_to_garden()
		elif event.keycode == KEY_F5:
			_save_game()
		elif event.keycode == KEY_F9:
			_load_game()

func _host_game() -> void:
	_reset_session()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(PORT, MAX_PLAYERS)
	if error != OK:
		_status.text = "Ошибка хоста: %s" % error
		return
	multiplayer.multiplayer_peer = peer
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	_status.text = "Статус: хост, порт %d" % PORT
	_spawn_player(1, _current_spawn_position(), Color("#d9b36c"))
	_enemy.target = players[1]

func _join_game(address: String) -> void:
	_reset_session()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address, PORT)
	if error != OK:
		_status.text = "Ошибка подключения: %s" % error
		return
	multiplayer.multiplayer_peer = peer
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	_status.text = "Статус: подключение к %s..." % address

func _on_peer_connected(peer_id: int) -> void:
	for existing_id in players:
		spawn_player.rpc_id(peer_id, existing_id, players[existing_id].global_position)
	spawn_player.rpc(peer_id, _current_spawn_position(), Color("#8fc2d8"))

func _on_connected_to_server() -> void:
	request_spawn.rpc_id(1, multiplayer.get_unique_id())
	_status.text = "Статус: подключено к хосту"

func _on_connection_failed() -> void:
	_status.text = "Подключение не удалось"

@rpc("any_peer", "reliable")
func request_spawn(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender > 0:
		peer_id = sender
	for existing_id in players:
		spawn_player.rpc_id(peer_id, existing_id, players[existing_id].global_position)
	spawn_player.rpc(peer_id, _current_spawn_position(), Color("#8fc2d8"))

@rpc("authority", "call_local", "reliable")
func spawn_player(peer_id: int, position: Vector3, color: Color = Color("#8fc2d8")) -> void:
	_spawn_player(peer_id, position, color)

func _spawn_player(peer_id: int, position: Vector3, color: Color) -> void:
	if players.has(peer_id):
		return
	var player: HobbitPlayer = PLAYER_SCENE.instantiate()
	player.name = "Player_%d" % peer_id
	player.peer_id = peer_id
	player.player_color = color
	player.position = position
	player.set_multiplayer_authority(peer_id)
	add_child(player)
	player.set_indoor_camera(_in_bag_end)
	if peer_id == 1:
		player.set_meta("source_animation", "ch1cin1_bilbo_Intro")
		player.set_meta("source_animation_frames", _intro_bilbo_frames)
	players[peer_id] = player
	if _enemy and peer_id == 1:
		_enemy.target = player

func _reset_session() -> void:
	if _intro_active:
		_finish_intro_sequence()
	if _conversation_active:
		_finish_conversation()
	for player in players.values():
		if is_instance_valid(player):
			player.queue_free()
	players.clear()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer = null

func _on_objective_entered(body: Node3D) -> void:
	if body.is_in_group("local_player"):
		_objective.text = "Задача выполнена: добраться до трактира ✓"
		_status.text = "Событие: область цели активирована"

func _on_bag_end_exit_entered(body: Node3D) -> void:
	if body.is_in_group("local_player") and _in_bag_end and not _intro_active:
		_bag_end_exit_available = true
		_status.text = "Выход из Bag End: E — выйти в сад"

func _on_bag_end_exit_exited(body: Node3D) -> void:
	if body.is_in_group("local_player"):
		_bag_end_exit_available = false
		if _in_bag_end:
			_status.text = "Локация: дом Бильбо · начальная комната"

func _on_pickup_entered(body: Node3D) -> void:
	if body.is_in_group("local_player") and not _pickup_taken:
		_pickup_taken = true
		_health = mini(_health + 1, 5)
		_health_label.text = "Здоровье: %d   |   гриб подобран ✓" % _health
		_status.text = "Событие: предмет синхронизирован (прототип)"

func take_damage(amount: int) -> void:
	_health = maxi(_health - amount, 0)
	_health_label.text = "Здоровье: %d   |   E — подобрать гриб" % _health
	if _health == 0:
		_health = 5
		players[1].global_position = _current_spawn_position()
		_status.text = "Вы восстановились у дома Bilbo" if _in_bag_end else "Вы восстановились в саду"

func _save_game() -> void:
	var file := FileAccess.open("user://hobbiton_prototype.save", FileAccess.WRITE)
	if file:
		file.store_var({"position": players[1].global_position, "health": _health, "objective": _objective.text, "in_bag_end": _in_bag_end, "staff_taken": _staff_taken, "gandalf_talked": _gandalf_talked})
		_status.text = "Сохранено: F9 загрузит этот прогресс"

func _load_game() -> void:
	if not FileAccess.file_exists("user://hobbiton_prototype.save"):
		_status.text = "Сохранения пока нет — F5 создаёт его"
		return
	if _intro_active:
		_finish_intro_sequence()
	if _conversation_active:
		_finish_conversation()
	var file := FileAccess.open("user://hobbiton_prototype.save", FileAccess.READ)
	var data: Dictionary = file.get_var()
	if players.has(1):
		_in_bag_end = bool(data.get("in_bag_end", false)) and _bag_end_ready
		players[1].global_position = data.get("position", _current_spawn_position())
		players[1].velocity = Vector3.ZERO
		players[1].set_controls_enabled(true)
		players[1].set_indoor_camera(_in_bag_end)
		_bag_end_exit_available = false
		_staff_taken = bool(data.get("staff_taken", false))
		_gandalf_talked = bool(data.get("gandalf_talked", false))
		_staff_available = not _staff_taken and _bag_end_ready
		if _carried_staff:
			_carried_staff.queue_free()
			_carried_staff = null
		if _staff:
			_staff.visible = _staff_available
		if _staff_area:
			_staff_area.monitoring = _staff_available
		if _staff_taken:
			_attach_staff_to_player()
	_health = int(data.get("health", 5))
	_health_label.text = "Здоровье: %d   |   E — подобрать гриб" % _health
	_objective.text = data.get("objective", "Задача: дойти до Зелёного Дракона")
	_status.text = "Сохранение загружено"

func _load_data_mods() -> void:
	var directory := DirAccess.open("res://mods")
	if directory == null:
		return
	directory.list_dir_begin()
	var file_name := directory.get_next()
	while file_name != "":
		if not directory.current_is_dir() and file_name.to_lower().ends_with(".json"):
			var file := FileAccess.open("res://mods/" + file_name, FileAccess.READ)
			if file:
				var manifest = JSON.parse_string(file.get_as_text())
				if manifest is Dictionary and int(manifest.get("api_version", 0)) == 1:
					_loaded_mod_names.append(str(manifest.get("name", file_name)))
					if manifest.has("objective_text"):
						_mod_objective_text = str(manifest["objective_text"])
					for prop in manifest.get("props", []):
						if not (prop is Dictionary):
							continue
						var position_data: Array = prop.get("position", [0, 0, 0])
						if position_data.size() < 3:
							continue
						var position := Vector3(float(position_data[0]), float(position_data[1]), float(position_data[2]))
						match str(prop.get("type", "")):
							"tree": _add_tree(position)
							"crate": _add_box("ModCrate", position + Vector3(0, 0.5, 0), Vector3(1, 1, 1), Color("#9a623f"))
							"marker": _add_box("ModMarker", position + Vector3(0, 0.12, 0), Vector3(1.4, 0.24, 1.4), Color("#d4a34f"))
		file_name = directory.get_next()
		directory.list_dir_end()

func _run_prototype_test() -> void:
	await get_tree().process_frame
	var checks := {
		"player_spawned": players.has(1),
		"enemy_spawned": is_instance_valid(_enemy),
		"data_mod_loaded": _loaded_mod_names.has("Hobbiton Garden Sample"),
		"legacy_obj_loaded": get_node_or_null("LegacyAppleTree") != null,
		"legacy_block_loaded": _legacy_block_instances.size() == 3,
		"bag_end_loaded": _bag_end_ready and get_node_or_null("BagEndInterior") != null,
		"bilbo_original": players.has(1) and players[1].get_node_or_null("BilboOriginalMesh") != null,
		"original_intro_props": get_node_or_null("Gandalf") != null and get_node_or_null("StaffChest") != null and get_node_or_null("WalkingStick") != null,
		"bag_end_start": _in_bag_end and players[1].global_position.distance_to(_bag_end_spawn) < 0.2,
		"mod_objective_applied": _objective.text.begins_with("Задача: проверить сад"),
	}
	_save_game()
	var original_position: Vector3 = players[1].global_position
	players[1].global_position += Vector3(4, 0, 4)
	_load_game()
	checks["save_load_roundtrip"] = players[1].global_position.distance_to(original_position) < 0.01
	var failed := false
	for check_name in checks:
		print("PROTOTYPE_CHECK ", check_name, "=", checks[check_name])
		if not checks[check_name]:
			failed = true
	if failed:
		push_error("Godot prototype smoke test failed")
	get_tree().quit(1 if failed else 0)

