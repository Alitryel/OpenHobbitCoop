extends "res://campaign/ch02_sound.gd"
const ARCHIVE:=preload("res://campaign/ch02a_data/sound.json")
func _chapter_sound()->Dictionary:return ARCHIVE.data
func _sound_root()->String:return "res://campaign/ch02a_data/sound/"
func _opening_audio()->void:_background("CH02A_OUTDOOR_LOOP")
func scene_start(key:String)->void:
	match key:
		"Cine01 Gandalf Intro":_score("MUSIC_BOSSCMBT_REG2_LVL5")
		"Cine03 Lianna Intro":_background("CH02A_CAVE_LOOP")
		"Cine04 Lianna Outro":_score("MUSIC_CH02_QUESTSUCCESS")
		"Cine05 Naming Sting":_score("MUSIC_FINDSTING")
