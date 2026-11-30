extends Node
## A short-lived rally point placed by a party member at their actual position.

const DISPLAY_TIME := 8.0
const COOLDOWN_MS := 2200
const GOLD := Color("#f9d878")
var diamond := PackedVector2Array([Vector2(0, -6), Vector2(5, 0), Vector2(0, 6), Vector2(-5, 0)])
var arrow := PackedVector2Array([Vector2(8, 0), Vector2(-5, 5), Vector2(-3, 0), Vector2(-5, -5)])

var chapter: Node
var caller := 0
var place := ""
var point := Vector3.ZERO
var remaining := 0.0
var last_call := {}
var marker := Control.new()
var caption := Label.new()
var pointer := Polygon2D.new()


func _ready() -> void:
	chapter = get_parent()
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chapter.hud.add_child(marker)
	marker.hide()
	pointer.color = GOLD
	marker.add_child(pointer)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_color_override("font_color", Color("#fff4ce"))
	caption.add_theme_color_override("font_outline_color", Color("#32230e"))
	caption.add_theme_constant_override("outline_size", 4)
	caption.add_theme_font_size_override("font_size", 16)
	marker.add_child(caption)
	multiplayer.peer_disconnected.connect(_forget)


func _forget(peer: int) -> void:
	last_call.erase(peer)
	if peer == caller:
		remaining = 0.0
		marker.hide()


func _can_call(peer: int) -> bool:
	var player = chapter.players.get(peer)
	return multiplayer.multiplayer_peer is ENetMultiplayerPeer and chapter.players.size() > 1 and player != null and player.controls_enabled and not player.menu_open


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and event.pressed):
		return
	if chapter.connecting or not multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not _can_call(multiplayer.get_unique_id()) or chapter.hud.skip.visible:
		return
	if multiplayer.is_server():
		_broadcast_call(1)
	else:
		request_call.rpc_id(1)
	get_viewport().set_input_as_handled()


@rpc("any_peer", "reliable")
func request_call() -> void:
	if multiplayer.is_server():
		_broadcast_call(multiplayer.get_remote_sender_id())


func _broadcast_call(peer: int) -> void:
	var now := Time.get_ticks_msec()
	if not _can_call(peer) or now - int(last_call.get(peer, -COOLDOWN_MS)) < COOLDOWN_MS:
		return
	last_call[peer] = now
	var location: String = chapter.zones[peer]
	var at: Vector3 = chapter.players[peer].global_position
	show_call(peer, location, at)
	for guest in chapter._connected_guests():
		show_call.rpc_id(guest, peer, location, at)


@rpc("authority", "reliable")
func show_call(peer: int, location: String, at: Vector3) -> void:
	if peer == multiplayer.get_unique_id():
		chapter._notice("Вы позвали отряд")
		return
	caller = peer
	place = location
	point = at
	remaining = DISPLAY_TIME


func _process(delta: float) -> void:
	if remaining <= 0.0:
		return
	remaining -= delta
	var local = chapter.players.get(multiplayer.get_unique_id())
	var friend = chapter.players.get(caller)
	if remaining <= 0.0 or local == null or friend == null or chapter.zones.get(caller) != place:
		marker.hide()
		return
	var camera := get_viewport().get_camera_3d()
	if not local.controls_enabled or local.menu_open or chapter.hud.skip.visible or not camera:
		marker.hide()
		return
	# Work in the HUD's canvas coordinates, including Godot's stretch transform.
	var area := get_viewport().get_visible_rect()
	var name_text: String = friend._label.text
	var anchor := Vector2(area.get_center().x, 72)
	pointer.visible = false
	if chapter.zones.get(local.peer_id) != place:
		var locations := {"bag_end":"Бэг-Энд", "hobbiton":"Хоббитон", "ch00":"Сон Бильбо", "ch02":"Баранье жаркое"}
		caption.text = "%s зовёт · %s" % [name_text, locations.get(place, place)]
	else:
		var target := point + Vector3.UP * 1.65
		var local_at := camera.to_local(target)
		# Projection behind the eye is mirrored. Use view-space direction there.
		var behind := local_at.z >= -camera.near
		if not behind:
			anchor = camera.unproject_position(target)
		var inset := Rect2(90, 70, maxf(1, area.size.x-180), maxf(1, area.size.y-140))
		var on_screen := not behind and inset.has_point(anchor)
		var direction := Vector2(local_at.x, -local_at.y) if behind else anchor-area.get_center()
		if behind and absf(local_at.x) < .01:
			direction = Vector2.DOWN
		if not on_screen:
			direction = direction.normalized()
			var half := inset.size * .5
			var edge := minf(half.x / maxf(.0001, absf(direction.x)), half.y / maxf(.0001, absf(direction.y)))
			anchor = inset.get_center() + direction * edge
		pointer.visible = true
		pointer.polygon = diamond if on_screen else arrow
		pointer.rotation = 0.0 if on_screen else direction.angle()
		caption.text = "%s · %d м" % [name_text, roundi(local.global_position.distance_to(point))]
	caption.reset_size()
	caption.position = Vector2(-caption.size.x*.5, 8.0)
	marker.position = anchor
	marker.modulate.a = clampf(remaining * 2.0, 0.0, 1.0)
	marker.show()

