extends RefCounted

const SOURCE_SKY := preload("res://campaign/ch00_sky.gdshader")
const CLOUD := preload("res://campaign/ch00/textures/lvl_cburst_cloud01_d.png")
const MASK := preload("res://campaign/ch00/textures/lvl_cburst_cloudmask_m.png")

static func install(visual: MeshInstance3D) -> void:
	var backdrop := MeshInstance3D.new()
	backdrop.mesh = BoxMesh.new()
	visual.add_child(backdrop)
	for renderable:MeshInstance3D in [backdrop, visual]:
		renderable.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		renderable.ignore_occlusion_culling = true
		renderable.custom_aabb = AABB(Vector3.ONE * -1500, Vector3.ONE * 3000)
	var lower := _material(0, -128)
	backdrop.material_override = lower
	for i in visual.mesh.get_surface_count():
		var source := visual.mesh.surface_get_material(i) as StandardMaterial3D
		var texture := source.albedo_texture
		var filename := texture.resource_path.get_file()
		var layer := 3
		var priority := -124
		var speed := .038
		if filename.contains("cloud02"):
			layer = 1
			priority = -127
			speed = .060
		elif filename.contains("lonemount"):
			layer = 2
			priority = -126
		elif filename.contains("cloud03"):
			priority = -125
		var mat := _material(layer, priority)
		mat.set_shader_parameter("diffuse_map", texture)
		mat.set_shader_parameter("uv_speed", speed)
		visual.set_surface_override_material(i, mat)

static func _material(layer:int, priority:int) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SOURCE_SKY
	mat.render_priority = priority
	mat.set_shader_parameter("layer",layer)
	mat.set_shader_parameter("dome_cloud",CLOUD)
	mat.set_shader_parameter("cloud_mask",MASK)
	return mat
