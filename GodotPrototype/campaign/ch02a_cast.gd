extends "res://campaign/ch02_cast.gd"

const RESIDENTS := preload("res://campaign/ch02a_data/actors.json")

func _ready() -> void:
	firefly_material.shader=preload("res://campaign/ch02_data/fireflies.gdshader")
	for row: Dictionary in RESIDENTS.data:
		var mark := Node3D.new()
		mark.name = row.id
		mark.position = Vector3(row.p[0],row.p[1],row.p[2])*.017
		mark.rotation_degrees = Vector3(row.r[0],row.r[1]+180.,row.r[2])
		mark.visible = row.active
		add_child(mark)
		inhabitants[row.id]=mark
		if row.type=="FireFlies":
			_add_fireflies(mark,row.id)
			continue
		var model: PackedScene = load(row.model)
		var visual: Node3D = model.instantiate()
		mark.add_child(visual)
		visual.scale *= float(row.scale)
		var motion := Motion.new()
		if motion.bind(visual):
			motions[row.id]=motion
			motion.play_clip(row.idle,true)

func _process(_delta: float) -> void:
	firefly_material.set_shader_parameter("flight_time",get_parent()._animation_seconds)
