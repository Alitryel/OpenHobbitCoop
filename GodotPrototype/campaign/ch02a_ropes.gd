extends "res://campaign/ch02_ropes.gd"

const CAVE := preload("res://campaign/ch02a_data/story.json")

func _ready() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_texture=preload("res://ch01_world/textures/rope_climbable_rgb.png")
	material.uv1_scale=Vector3(1,6,1)
	for id: String in CAVE.data.ropes:
		var row: Dictionary=CAVE.data.ropes[id]
		var pivot:=Node3D.new()
		pivot.position=Vector3(row.anchor[0],row.anchor[1],row.anchor[2])*SCALE
		add_child(pivot)
		var length:=float(row.length)*SCALE
		var mesh:=CylinderMesh.new()
		mesh.top_radius=float(row.radius)*SCALE
		mesh.bottom_radius=mesh.top_radius
		mesh.height=length
		mesh.radial_segments=8
		mesh.material=material
		var visual:=MeshInstance3D.new()
		visual.mesh=mesh
		visual.position.y=-length*.5
		pivot.add_child(visual)
		ropes[id]={"pivot":pivot,"length":length,"owner":0}

func shortcut(id: String, lowered: bool) -> void:
	var length := float(CAVE.data.ropes[id].length)*SCALE
	if lowered: length = (850. if id=="0D8AD40D_BFB9D401" else 900.)*SCALE
	var row: Dictionary=ropes[id]
	if is_equal_approx(row.length,length): return
	row.length=length
	var visual: MeshInstance3D=row.pivot.get_child(0)
	visual.mesh.height=length
	visual.position.y=-length*.5
