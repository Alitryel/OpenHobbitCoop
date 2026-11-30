extends Node3D

const Emitter := preload("res://campaign/ch00_powder_fx.gd")
const INACTIVE := preload("res://campaign/save_fx/inactive/effect.json")
const ACTIVE := preload("res://campaign/save_fx/active/effect.json")
var active := false
var seed_offset := 0
var _effect: Node3D
var _shown_active := false
var _elapsed := 0.0

func _process(delta: float) -> void:
	_elapsed += delta
	if not is_visible_in_tree(): return
	var camera := get_viewport().get_camera_3d()
	if not camera: return
	if camera.global_position.distance_squared_to(global_position) > 180.0*180.0:
		if _effect: _effect.hide()
		return
	if not _effect or _shown_active != active:
		if _effect:
			remove_child(_effect)
			_effect.queue_free()
		_effect = Emitter.new()
		add_child(_effect)
		_effect.configure(seed_offset,ACTIVE if active else INACTIVE,true)
		_shown_active = active
	_effect.seek(_elapsed,camera)
