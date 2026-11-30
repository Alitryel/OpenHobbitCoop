extends "res://ch01_side_cinema.gd"

const FILMS := preload("res://campaign/ch02a_data/cinemas.json")

const NAMING_GRIP := preload("res://campaign/ch02a_data/naming_grip.json")

func _catalog() -> Dictionary:
	return FILMS.data

func _hero_scene(_visual: Node3D) -> PackedScene:
	return preload("res://campaign/ch02a_data/actors/bilbo.glb")

func _sample() -> void:
	super()
	if DisplayServer.get_name()=="headless" or not _cast.has(BILBO):
		return
	var hero:Dictionary = _cast[BILBO]
	var motion = hero.motion
	var clip:String = motion.active_clip
	if not NAMING_GRIP.data.has(clip):
		return
	if not is_instance_valid(motion._held_mesh):
		motion.equip_sting()
		motion._prop_tracks = NAMING_GRIP.data
	motion._update_grip(maxf(0.,elapsed-float(hero.get("at",0.))))
