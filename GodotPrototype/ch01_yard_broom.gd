extends BoneAttachment3D

const WOOD := preload("res://ch01_world/textures/lvl_htown_wood_fence_d.png")
const STRAW := preload("res://ch01_world/textures/haybail_d.png")
const ROPE := preload("res://ch01_world/textures/lvl_htown_rope_d.png")

func _part(holder:Node3D,y:float,length:float,top:float,bottom:float,texture:Texture2D,tint:Color,flat:=1.) -> void:
	var mesh:=CylinderMesh.new()
	mesh.height=length
	mesh.top_radius=top
	mesh.bottom_radius=bottom
	mesh.radial_segments=9
	mesh.rings=0
	var material:=StandardMaterial3D.new()
	material.albedo_texture=texture
	material.albedo_color=tint
	material.roughness=.95
	mesh.material=material
	var part:=MeshInstance3D.new()
	part.mesh=mesh
	part.position.y=y
	part.scale.z=flat
	holder.add_child(part)

func _ready() -> void:
	name="YardBroom"
	bone_name="R Hand"
	var shaft:=Node3D.new()
	# During the source Sweep clip both hands hold a single rigid grip. This
	# vector is the measured left-hand position in the right hand's frame.
	shaft.quaternion=Quaternion(Vector3.UP,-Vector3(-.147,-.121,.212).normalized())
	add_child(shaft)
	_part(shaft,-.37,1.08,.018,.023,WOOD,Color(.85,.72,.52))
	_part(shaft,-.98,.38,.047,.142,STRAW,Color(.78,.65,.44),.62)
	_part(shaft,-.85,.045,.067,.071,ROPE,Color(.62,.50,.36),.72)
	_part(shaft,-.90,.025,.078,.081,ROPE,Color(.70,.57,.40),.7)
	hide()
