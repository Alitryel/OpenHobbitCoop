extends Node3D
## Three sight lines surveyed on Hobbiton's original terrain. Coordinates are level-local metres.
const TITLE := "Полевой альбом Бильбо"
const BENCH := Vector3(-3.40, 0.66, 23.40)
const PAGES := [
	{"title":"Колесо мельницы Сэндимена", "clue":"Кто мелет зерно без ветра? У реки найдите большое деревянное колесо. Натурщику нужен берег у колеса, художнику — тропа чуть выше по берегу.",
	"model":Vector3(-45.57,-34.36,-125.19), "view":Vector3(-53.56,-34.32,-122.28), "pose":"fidget_look"},
	{"title":"Старый колодец в яблоневом саду", "clue":"Среди яблонь под маленькой крышей прячется круг из камня. Встаньте у входа в изгородь, а художник пусть отойдёт по траве спиной к колодцу.",
	"model":Vector3(43.90,-24.04,-63.37), "view":Vector3(35.40,-24.17,-63.37), "pose":"idle_pumped_up"},
	{"title":"Пристань у кувшинок", "clue":"Семь зелёных островков растут прямо из пруда. Натурщику — на деревянную пристань у первого листа, художнику — на траву перед настилом.",
	"model":Vector3(-65.25,-34.77,-112.24), "view":Vector3(-57.26,-34.56,-115.15), "pose":"idle_cool_down"}
]
const MODEL_RADIUS := 2.35
const VIEW_RADIUS := 3.25
const MIN_FACING := 0.68
const BOOK_ICON := preload("res://campaign/interface/book.webp")
const SIGHT_ICON := preload("res://ranged/hud_targetempty.webp")

var started := false
var page := 0
var revealed := false
var reader := 0
var model := 0
var mark_anchor := Vector3.ZERO
var _stage
var _book: MeshInstance3D
var _reading: Sprite3D
var _stance: Sprite3D
var _view: Sprite3D

func setup(world, chapter) -> void:
	_stage = chapter
	name = "FieldAlbum"
	world.add_child(self)
	_book = MeshInstance3D.new()
	var paper := PlaneMesh.new()
	paper.size = Vector2(.58, .44)
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://campaign/interface/bookbckground.webp")
	material.roughness = 1.0
	paper.material = material
	_book.mesh = paper
	_book.position = BENCH + Vector3.UP * .025
	_book.rotation.y = -.35
	add_child(_book)
	_reading = _marker(BOOK_ICON, Color.WHITE, .007)
	_stance = _marker(SIGHT_ICON, Color("#a6dfb2"), .006)
	_view = _marker(BOOK_ICON, Color("#ffe6a4"), .005)

func _marker(texture: Texture2D, tint: Color, pixels: float) -> Sprite3D:
	var marker := Sprite3D.new()
	marker.texture = texture
	marker.modulate = tint
	marker.pixel_size = pixels
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.hide()
	add_child(marker)
	return marker

func mask() -> int:
	return (1 << page) - 1

func _outdoor(id: int) -> bool:
	return id != 0 and _stage.players.has(id) and _stage.zones.get(id) == _stage.OUTDOORS

func _feet(id: int) -> Vector3:
	return to_local(_stage.players[id].global_position)

func _near(spot: Vector3, pos: Vector3, radius: float, closer_than := INF) -> bool:
	return spot.distance_squared_to(pos) < closer_than*closer_than and absf(spot.y-pos.y) < 1.6 and Vector2(spot.x-pos.x,spot.z-pos.z).length_squared() < radius*radius

func _reading_spot() -> Vector3:
	return BENCH if page == 0 else Vector3(PAGES[page-1].view)

func _suffix(action: String) -> String:
	return "album_%s_%d" % [action, page]

func nearest(id: int, limit: float) -> String:
	if not _outdoor(id) or not _stage.players[id].controls_enabled: return ""
	var at := _feet(id)
	var home := _near(BENCH, at, 2.15, limit)
	if page == PAGES.size(): return "album_collection" if home else ""
	if not started: return "album_open" if home else ""
	var at_view := _near(PAGES[page].view, at, VIEW_RADIUS, limit)
	var at_model := _near(PAGES[page].model, at, MODEL_RADIUS, limit)
	if revealed and at_model:
		if model == id: return _suffix("release")
		if model != 0: return _suffix("occupied")
		return _suffix("pose") if reader != id else _suffix("writer")
	if revealed and at_view and reader == id: return _suffix("draw")
	if home or _near(_reading_spot(), at, 2.7, limit) or (revealed and at_view and model != id):
		return _suffix("read")
	return ""

func hint(action: String) -> String:
	if action == "album_open": return "E — открыть «Полевой альбом Бильбо»"
	if action == "album_collection": return "E — перелистать три готовые зарисовки"
	if action == _suffix("read"): return "E — прочитать страницу и взять карандаш"
	if action == _suffix("pose"): return "E — встать натурщиком"
	if action == _suffix("release"): return "Вы позируете · E — закончить позировать"
	if action == _suffix("occupied"): return "Напарник уже позирует"
	if action == _suffix("writer"): return "Карандаш у вас · отойдите к значку альбома"
	if action == _suffix("draw"):
		if not model: return "Место художника · напарник должен встать на зелёной отметке"
		return "E — зарисовать напарника" if can_frame(reader, _look()) else "Поверните камеру к напарнику, чтобы его было видно"
	return ""

func _look() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return -camera.global_basis.z if camera else Vector3.ZERO

func can_frame(id: int, look: Vector3) -> bool:
	if page >= PAGES.size() or id != reader or model == id or not _outdoor(id) or not _outdoor(model): return false
	if not _stage.players[id].grounded or not _stage.players[model].grounded: return false
	if not _near(PAGES[page].view, _feet(id), VIEW_RADIUS) or not _posing(): return false
	if not look.is_finite() or absf(look.length_squared()-1.0) > .02: return false
	var eye: Vector3 = _stage.players[id].global_position + Vector3.UP * 1.23
	var subject: Vector3 = _stage.players[model].global_position + Vector3.UP * .97
	if look.dot(eye.direction_to(subject)) < MIN_FACING: return false
	var query := PhysicsRayQueryParameters3D.create(eye, subject, 1)
	query.exclude = [_stage.players[id].get_rid(), _stage.players[model].get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _posing() -> bool:
	return model != 0 and _outdoor(model) and page < PAGES.size() and _stage.players[model].controls_enabled and _near(PAGES[page].model,_feet(model),MODEL_RADIUS) and _feet(model).distance_to(mark_anchor) < .95

func pose_for(id: int) -> String:
	return str(PAGES[page].pose) if model == id and page < PAGES.size() else ""

func _tell(id: int, text: String) -> void:
	_stage._deliver(id, {"text":text})

func _announce(text: String) -> void:
	for id: int in _stage.players:
		if _outdoor(id): _tell(id, text)

func _read(id: int) -> void:
	started = true
	revealed = true
	reader = id
	_tell(id, "Страница %d. %s" % [page+1, PAGES[page].clue])
	for other: int in _stage.players:
		if other != id and _outdoor(other): _tell(other,"Напарник читает альбом. Найдите вместе место и нажмите E у зелёной отметки.")
	_changed()

func interact(id: int, action: String) -> void:
	if not multiplayer.is_server() or action != nearest(id, INF): return
	if action == "album_collection":
		_tell(id, "Три зарисовки готовы. Откройте дневник клавишей Tab, чтобы их рассмотреть.")
	elif action == "album_open" or action == _suffix("read"):
		_read(id)
	elif action == _suffix("pose"):
		if not _stage.players[id].grounded or _stage.players[id].traversal.wet: return
		model = id
		mark_anchor = _feet(id)
		_announce("Натурщик встал на место. Художнику нужен вид со стороны значка альбома.")
		_changed()
	elif action == _suffix("release"):
		model = 0
		_changed()
	elif action == _suffix("draw") and id == multiplayer.get_unique_id():
		_finish(id, page, _look())

## Transmit only camera direction. The authority derives both endpoints from simulated bodies.
func submit_view() -> void:
	if multiplayer.is_server(): _finish(1, page, _look())
	else: submit_direction.rpc_id(1, page, _look())

@rpc("any_peer", "reliable")
func submit_direction(sheet: int, look: Vector3) -> void:
	if multiplayer.is_server(): _finish(multiplayer.get_remote_sender_id(), sheet, look)

func _finish(id: int, sheet: int, look: Vector3) -> void:
	if not multiplayer.is_server() or sheet != page or page >= PAGES.size() or not _outdoor(id): return
	if not _stage.players[id].controls_enabled or _stage._nearest_action(id) != _suffix("draw"): return
	if not can_frame(id, look):
		_tell(id, hint(_suffix("draw")) if not model else "Повернитесь к напарнику. Между вами должен быть открытый вид.")
		return
	var title: String = PAGES[page].title
	page += 1
	reader = 0
	model = 0
	revealed = false
	_announce(("Альбом завершён! Все три рисунка в дневнике." if page == PAGES.size() else "Зарисовка «%s» готова. У места художника любой из вас может открыть следующую страницу." % title))
	_changed()

func journal() -> Array:
	if not started: return []
	var lines := PackedStringArray()
	for i in page: lines.append("✓ " + str(PAGES[i].title))
	if page < PAGES.size():
		lines.append("Страница %d. %s" % [page+1, PAGES[page].clue] if revealed else "Откройте следующую страницу там, где рисовали, или на скамье перед Бэг-Эндом.")
		if revealed: lines.append("Один позирует, второй смотрит на него со стороны значка альбома и нажимает E.")
	return [{"id":"coop_field_album","title":TITLE,"status":"completed" if page == PAGES.size() else "active","description":"\n".join(lines)}]

func snapshot(live := true) -> Dictionary:
	var data := {"started":started,"page":page,"revealed":revealed}
	if live:
		data.merge({"reader":reader,"model":model,"anchor":mark_anchor})
	return data

func restore(data: Dictionary) -> void:
	started = bool(data.get("started",false))
	page = clampi(int(data.get("page",0)),0,PAGES.size()) if started else 0
	revealed = bool(data.get("revealed",false)) and started and page < PAGES.size()
	reader = int(data.get("reader",0)) if revealed else 0
	model = int(data.get("model",0)) if revealed else 0
	mark_anchor = data.get("anchor",Vector3.ZERO)
	_refresh_book()

func _refresh_book() -> void:
	if is_instance_valid(_stage.hud) and _stage.hud.has_method("set_field_album"):
		_stage.hud.set_field_album(mask())

func _changed() -> void:
	_refresh_book()
	_stage._share_story()

func _physics_process(_delta: float) -> void:
	if not started or page == PAGES.size() or _stage.connecting or not multiplayer.is_server(): return
	var changed := false
	if reader != 0 and not _outdoor(reader):
		reader = 0
		changed = true
	if model != 0 and (not _posing() or not _stage.players[model].grounded):
		model = 0
		changed = true
	if changed: _changed()

func _process(_delta: float) -> void:
	var id := multiplayer.get_unique_id()
	if not _outdoor(id) or not _stage.players[id].controls_enabled or not visible or page >= PAGES.size():
		_reading.hide(); _stance.hide(); _view.hide()
		return
	var at := _feet(id)
	var reading := _reading_spot()
	_reading.position = reading + Vector3.UP * (.88 if reading == BENCH else 1.1)
	_reading.visible = (not revealed or not reader) and at.distance_squared_to(reading) < 14*14
	_stance.position = Vector3(PAGES[page].model) + Vector3.UP * 1.15
	_view.position = Vector3(PAGES[page].view) + Vector3.UP * 1.05
	_stance.visible = revealed and model == 0 and at.distance_squared_to(_stance.position) < 19*19
	_view.visible = revealed and at.distance_squared_to(_view.position) < 19*19
