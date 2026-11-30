extends "res://campaign/ch02_ropes.gd"
func _ready()->void:
	for id in get_parent().CHAPTER.data.ropes:
		var data:Dictionary=get_parent().CHAPTER.data.ropes[id]
		var pivot:=Node3D.new()
		pivot.position=Vector3(data.anchor[0],data.anchor[1],data.anchor[2])*SCALE
		add_child(pivot)
		var length:=float(data.length)*SCALE
		var mesh:=CylinderMesh.new()
		mesh.height=length
		mesh.top_radius=maxf(.025,float(data.radius)*SCALE)
		mesh.bottom_radius=mesh.top_radius
		mesh.radial_segments=8
		var mat:=StandardMaterial3D.new()
		mat.albedo_texture=preload("res://ch01_world/textures/rope_climbable_rgb.png")
		mat.uv1_scale.y=maxf(1.,length)
		mesh.material=mat
		var visual:=MeshInstance3D.new()
		visual.mesh=mesh
		visual.position.y=-length*.5
		pivot.add_child(visual)
		ropes[id]={"pivot":pivot,"length":length,"owner":0}
