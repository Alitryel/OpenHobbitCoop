extends "res://ch01_side_cinema.gd"
const TRACKS:=preload("res://campaign/ch04_data/cinemas.json")
func _catalog()->Dictionary:return TRACKS.data
func _hero_scene(_visual:Node3D)->PackedScene:return load("res://campaign/ch04_data/actors/bilbo.glb")
