extends "res://campaign/ch00_powder_fx.gd"

var age := 0.0
var duration := 0.0

func start(cue:JSON, seed_value:int, strength:float) -> void:
	configure(seed_value,cue)
	duration=float(cue.data.duration)
	for draw in get_children():
		draw.scale=Vector3.ONE*(strength*.55)
		var material:StandardMaterial3D=draw.multimesh.mesh.material
		material.render_priority=35
		material.disable_fog=true
	_process(0.)

func _process(delta:float)->void:
	age+=delta
	var camera:=get_viewport().get_camera_3d()
	if camera:seek(age,camera)
	if age>=duration:queue_free()
