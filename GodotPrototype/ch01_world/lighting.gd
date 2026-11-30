extends Node
## Presentation is local to the current camera. Coop partners can be in different buildings.
var _environment_node: WorldEnvironment
var _base: Environment
var _outside: Environment
var _inside: Environment
var _old_sun: DirectionalLight3D
var _shire_sun: DirectionalLight3D
var _lamps: Node3D
var _legacy_lamps: Array[Node3D] = []
var _active := false
var _hearth
var _ember: OmniLight3D
var _seconds := 0.0
var _last_draw := -1.0

func setup(chapter: Node3D) -> void:
	set_process(false)
	for child in chapter.get_children():
		if child is WorldEnvironment: _environment_node = child
		elif child is DirectionalLight3D: _old_sun = child
	if not _environment_node or not _old_sun: return
	_base = _environment_node.environment
	_outside = _base.duplicate()
	_outside.background_mode = Environment.BG_SKY
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://ch01_world/skylight.gdshader")
	sky_material.set_shader_parameter("original_skylight", preload("res://ch01_world/textures/lvl_htown_envmap_rgb.png"))
	_outside.sky = Sky.new()
	_outside.sky.radiance_size = Sky.RADIANCE_SIZE_128
	_outside.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_outside.sky.sky_material = sky_material
	_outside.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_outside.background_color = Color("#b5d5e7")
	_outside.ambient_light_color = Color("#bcc6d6")
	_outside.ambient_light_energy = 0.69
	_outside.tonemap_exposure = 0.88
	# CH01 Globals: pale distance haze starts at 4000 source units, ends at 70000.
	_outside.fog_enabled = true
	_outside.fog_mode = Environment.FOG_MODE_DEPTH
	_outside.fog_light_color = Color8(231,250,249)
	_outside.fog_depth_begin = 68.0
	_outside.fog_depth_end = 1190.0
	_outside.fog_depth_curve = 0.88
	_outside.fog_density = 1.0
	_inside = _base.duplicate()
	_inside.background_color = Color("#425665")
	_inside.ambient_light_color = Color("#e5cdc0")
	_inside.ambient_light_energy = 0.48
	_inside.tonemap_exposure = 0.89
	_inside.fog_enabled = false
	_shire_sun = DirectionalLight3D.new()
	_shire_sun.name = "HobbitonSun"
	_shire_sun.hide()
	chapter.add_child(_shire_sun)
	# HTOWNLIGHTS Outside1, looking from the original source position to the village.
	_shire_sun.look_at_from_position(Vector3(-187.53,103.94,-143.83),Vector3(-17,-30,-68))
	_shire_sun.light_color = Color8(255,246,204)
	_shire_sun.light_energy = 0.72
	_shire_sun.shadow_enabled = true
	_shire_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_shire_sun.directional_shadow_split_1 = 0.30
	_shire_sun.directional_shadow_max_distance = 66.0
	_shire_sun.shadow_bias = 0.035
	_shire_sun.shadow_normal_bias = 1.25
	# The original painted room already contains the static pools of light. Reuse
	# their real positions for the fireplace, reading nook, hall and entry door.
	for lamp_name in ["BagEndHearthLight", "BagEndCeilingLight"]:
		var old := chapter.get_node_or_null(NodePath(lamp_name)) as Node3D
		if old: _legacy_lamps.append(old)
	_lamps = Node3D.new()
	_lamps.name = "BagEndPracticals"
	_lamps.hide()
	chapter.add_child(_lamps)
	var room := chapter.get_node_or_null("BagEndInterior") as Node3D
	if room: _lamps.position = room.position
	_add_lamp("Hearth", Vector3(-10.4,-28.3,3.4), Color("#f78a42"), 0.82, 3.6)
	_add_lamp("ReadingNook", Vector3(-5.8,-27.5,7.7), Color("#ffcf91"), 0.91, 6.0)
	_add_lamp("Hall", Vector3(-0.6,-27.4,-4.3), Color("#ffdb9d"), 0.93, 5.1)
	_add_lamp("Entry", Vector3(4.5,-27.6,-4.3), Color("#ffdfa8"), 0.85, 5.8)
	_add_lamp("Study", Vector3(-7.9,-26.9,-8.7), Color("#ffd29a"), 0.97, 6.0)

	# BAGEND_LIGHTS1, Campfire1000: Torch.FXO, native position and playback rate.
	_hearth = preload("res://campaign/ch00_powder_fx.gd").new()
	_lamps.add_child(_hearth)
	_hearth.position = Vector3(-629.342,-1684.708,215.158) * 0.017
	_hearth.configure(1000, preload("res://campaign/ch00/props/hearth_fx/effect.json"), true)
	_ember = _lamps.get_node("Hearth")

func _process(delta: float) -> void:
	_seconds += delta
	# Particle animation uses the current room/cutscene camera, including on a guest.
	var camera := get_viewport().get_camera_3d()
	if camera and _seconds - _last_draw >= 1.0 / 30.0:
		_last_draw = _seconds
		if not camera.is_position_behind(_hearth.global_position):
			_hearth.seek(_seconds, camera)
		_ember.light_energy = 0.82 * (1.0 + 0.15 * sin(_seconds * TAU * 5.0))

func _add_lamp(label: String, point: Vector3, tint: Color, energy: float, radius: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.name = label
	lamp.position = point
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = radius
	lamp.omni_attenuation = 1.15
	lamp.shadow_enabled = false
	_lamps.add_child(lamp)

func use(indoors: bool) -> void:
	if not _environment_node: return
	_active = true
	_old_sun.hide()
	_shire_sun.visible = not indoors
	_lamps.visible = indoors
	set_process(indoors)
	for lamp in _legacy_lamps: lamp.hide()
	_environment_node.environment = _inside if indoors else _outside

func leave() -> void:
	if not _active: return
	_active = false
	set_process(false)
	_environment_node.environment = _base
	_old_sun.show()
	_shire_sun.hide()
	_lamps.hide()
	for lamp in _legacy_lamps: lamp.show()
