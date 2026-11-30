extends "res://campaign/ch00_powder_fx.gd"

const BLAST := preload("res://campaign/lockpick/trap/effect.json")
var age := 0.

func start(seed_value:int) -> void:
	configure(seed_value,BLAST)
	# The PC's EXPLOD_1 applies a uniform 0.2 effect scale after particle billboarding.
	for draw in get_children():
		draw.scale=Vector3.ONE*.2
		var material:StandardMaterial3D=draw.multimesh.mesh.material
		# Fog would add its grey colour to the black border of the additive source plates.
		if material.blend_mode==BaseMaterial3D.BLEND_MODE_ADD:material.disable_fog=true
	add_to_group("lock_explosion")
	_process(0.)

func _process(delta:float)->void:
	age+=delta
	var camera:=get_viewport().get_camera_3d()
	if camera:seek(age,camera)
	if age>=float(BLAST.data.duration):queue_free()
