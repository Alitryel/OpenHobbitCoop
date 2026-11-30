extends "res://campaign/ch02_sound.gd"
const MOUNTAIN:=preload("res://campaign/ch04_data/sound.json")
func _chapter_sound()->Dictionary:return MOUNTAIN.data
func _sound_root()->String:return "res://campaign/ch04_data/sound/"
func _opening_audio()->void:
	_background("CH04_RAIN_LOOP")
	_score("MUSIC_STONEGIANTS")

func scene_start(key:String) -> void:
	match key:
		"Cine01 Intro":_score("MUSIC_STONEGIANTS")
		"Cine Wood":
			_score("MUSIC_SLIPDOWNMOSS")
			effect("MUDSLIDE")
		"Cine02_FIrstInterlude":_score("MUSIC_MUGWORT")
		"Area06 Enter Cavern 001","Area06 Enter Maze 1 001","Area06 Enter Maze2 001":_background("CH04_CAVE_LOOP")
		"Area06 Exit Cavern 001","Area06 Exit Maze 1 001","Area06 Exit Maze2 001":_background("CH04_OUTDOORNIGHT_LOOP")
		"Area06 Gold PuzzSolve","Area07 TechPuzzle 001","Area07 TechPuzzle 002":
			effect("TECHMACHINERUN")
			_score("MUSIC_CH04_PUZZLESUCCESS")
		"BT Hits Pillar 1","BT Hits Pillar 2","BT Hits Pillar 3":effect("CAVETROLLHITPILLAR")
		"BT Troll Door 002 Opens":effect("CH04_TROLLDOOROPEN")
		"Bofur Quest Complete":_score("MUSIC_CH04_QUESTSUCCESS")

