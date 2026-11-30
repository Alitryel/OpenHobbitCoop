extends Node3D

const MODEL := preload("res://ch01_actors/talk_symbol.glb")
var target_id := ""
var symbol: Node3D
var animation: AnimationPlayer

func _ready() -> void:
	name = "TalkMarker"
	symbol = MODEL.instantiate()
	add_child(symbol)
	animation = symbol.find_children("*", "AnimationPlayer", true, false)[0]
	animation.get_animation("exclam_pulse").loop_mode = Animation.LOOP_LINEAR
	for part: MeshInstance3D in symbol.find_children("*", "MeshInstance3D", true, false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hide()

func _process(_delta: float) -> void:
	var chapter = get_parent()
	if chapter.connecting or chapter._intro_active or chapter._conversation_active or chapter.finale_started >= 0 or chapter.side_cinema.is_playing() or not chapter.dialogue_lines.is_empty():
		_clear()
		return
	var peer := multiplayer.get_unique_id()
	var player = chapter.players.get(peer)
	var zone: String = chapter.zones.get(peer, "")
	if not player or not player.controls_enabled or player.menu_open or zone not in [chapter.INDOORS,chapter.OUTDOORS]:
		_clear()
		return
	var id: String = chapter.nearest
	var actor: Node3D
	var height := 1.08
	var radius := 3.1
	if id == "gandalf" and zone == chapter.INDOORS:
		actor = chapter._gandalf
		radius=chapter.TALK_DISTANCE
		if not chapter._can_talk_from(player.global_position,actor):
			_clear()
			return
	elif id == "staff" and zone == chapter.INDOORS:
		actor = chapter._staff
		height = 0.48
		radius = 2.9
	elif id == "leave" and zone == chapter.INDOORS:
		actor = chapter._bag_end_exit_area
		height = 0.34
		radius = 2.25
	elif zone == chapter.OUTDOORS and id in chapter.outdoor_characters:
		var target: Dictionary = chapter.outdoor_targets[id]
		actor = chapter.actors.actor_by_guid(target.guid)
		radius = chapter.TALK_DISTANCE
		if not chapter._can_talk_from(player.global_position,actor):
			_clear()
			return
		if actor:
			height = 0.63 if actor.get_meta("source_creature", "") == "HobbitKid" else 0.85
	var camera := get_viewport().get_camera_3d()
	if not actor or not actor.is_visible_in_tree() or actor.global_position.distance_to(player.global_position) > radius or not camera:
		_clear()
		return
	var camera_offset := (camera.global_position - actor.global_position).slide(Vector3.UP)
	var facing := camera_offset.normalized()
	# In the original the lower dot sits in front of the belt of Gandalf.
	global_position = actor.global_position + Vector3.UP * height + facing * minf(0.49, camera_offset.length() * 0.5)
	if facing.length_squared() > 0.1: look_at(global_position + facing, Vector3.UP, true)
	if target_id != id:
		target_id = id
		animation.play("exclam_pulse")
		show()

func _clear() -> void:
	if target_id.is_empty(): return
	target_id = ""
	animation.stop()
	hide()
