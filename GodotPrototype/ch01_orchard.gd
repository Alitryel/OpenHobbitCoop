extends Node3D
## Cooperative orchard side quest, independent of the original story pickups.

const TITLE := "Яблочный переполох"
const TREES := ["99118BCE_A0071800", "99118BCE_A00A2404", "99118BCE_A00A8004"]
const LEAVES := ["99118BCE_A0078800", "99118BCE_A00A2402", "99118BCE_A00A8002"]
# Local attachment points sampled from the original wood meshes.
const TWIG := [Vector3(-1.51,4.823,2.204), Vector3(-1.315,4.51,-2.474), Vector3(-1.315,4.51,-2.474)]
# Ground heights on the orchard terrain directly below each twig and at its trunk.
const GROUND := [-23.4877, -23.8195, -23.6153]
const SHAKE := [Vector3(53.573,-23.6613,-42.981), Vector3(61.2816,-23.6792,-34.3345), Vector3(47.5372,-23.3461,-33.0287)]
const BASKET_POINT := Vector3(44.1,-23.5906,-38.3)
const WINDUP := 0.48
const GRAVITY := 8.0
const RETICLE := preload("res://ranged/hud_targetempty.webp")

var started := false
var caught := 0
var falling := -1
var shaker := 0
var released_at := 0.0

var basket := Node3D.new()
var full_basket: MeshInstance3D
var _empty_basket: MeshInstance3D
var _harvest: Array[MeshInstance3D] = []
var _markers: Array[Sprite3D] = []
var _fruit: Array[MeshInstance3D] = []
var _wood: Array[MeshInstance3D] = []
var _canopy: Array[MeshInstance3D] = []
var _twigs: Array[Vector3] = []
var _stage

func setup(world, chapter) -> void:
	_stage = chapter
	name = "AppleOrchardCoop"
	world.add_child(self)
	basket.name = "OrchardBasket"
	add_child(basket)
	basket.position = BASKET_POINT
	full_basket = world.create_visual("inst_htown_basketofapples.rgeom")
	basket.add_child(full_basket)
	_empty_basket = MeshInstance3D.new()
	var empty_mesh := full_basket.mesh.duplicate() as ArrayMesh
	# The second native material is the fruit. Preserve the wicker and handle.
	for i in range(empty_mesh.get_surface_count()-1,-1,-1):
		var material := empty_mesh.surface_get_material(i) as StandardMaterial3D
		if material and material.albedo_texture and "greenapple" in material.albedo_texture.resource_path:
			empty_mesh.surface_remove(i)
			var red := material.duplicate() as StandardMaterial3D
			var apple_atlas := preload("res://ch01_world/textures/lvl_htown_apple_mip0_d.png")
			red.albedo_texture = apple_atlas
			full_basket.set_surface_override_material(i,red)
	_empty_basket.mesh = empty_mesh
	basket.add_child(_empty_basket)
	for offset: Vector3 in [Vector3(-.14,.48,.03), Vector3(.16,.52,-.05)]:
		var stored: MeshInstance3D = world.create_visual("inst_htown_apple.rgeom")
		basket.add_child(stored)
		stored.position = offset
		stored.scale = Vector3.ONE*.40
		_harvest.append(stored)
	_marker(BASKET_POINT+Vector3.UP*1.35)
	for i in TREES.size():
		var trunk: Node3D = world.get_object(TREES[i])
		_wood.append(trunk.get_child(0))
		_canopy.append(world.get_object(LEAVES[i]).get_child(0))
		var twig := to_local(trunk.to_global(TWIG[i]))
		_twigs.append(twig)
		var fruit: MeshInstance3D = world.create_visual("inst_htown_apple.rgeom")
		fruit.name = "BranchApple%d" % (i+1)
		fruit.scale = Vector3.ONE*.76
		add_child(fruit)
		_fruit.append(fruit)
		_marker(twig+Vector3.UP*.33)
	_update_visuals()

func _marker(at: Vector3) -> void:
	var marker := Sprite3D.new()
	marker.texture = RETICLE
	marker.modulate = Color("#ffdc80")
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.pixel_size = .0035
	marker.position = at
	add_child(marker)
	_markers.append(marker)

func shake_point(branch: int) -> Vector3:
	return to_global(SHAKE[branch])

func catch_point(branch: int) -> Vector3:
	var at := _twigs[branch]
	at.y = GROUND[branch]
	return to_global(at)

func journal() -> Array:
	if not started: return []
	return [{"id":"coop_apple_orchard", "title":TITLE,
		"status":"completed" if caught == 7 else "active",
		"description":"Корзина полна. Урожай собран вместе!" if caught == 7 else
			"Совместное задание. Один игрок трясёт яблоню у ствола, второй встаёт под отмеченное яблоко. Поймано с разных веток: %d / 3." % _count()}]

func _count() -> int:
	return (caught & 1) + ((caught >> 1) & 1) + ((caught >> 2) & 1)

func snapshot(live := true) -> Dictionary:
	var result := {"started":started,"caught":caught}
	if live and falling >= 0:
		result.merge({"falling":falling,"shaker":shaker,"released_at":released_at})
	return result

func restore(data: Dictionary) -> void:
	_set_sway(0.0)
	started = bool(data.get("started",false))
	caught = (int(data.get("caught",0)) & 7) if started else 0
	falling = int(data.get("falling",-1))
	shaker = int(data.get("shaker",0))
	if not started or falling < 0 or falling >= 3 or caught & (1 << falling) or shaker <= 0:
		falling = -1
		shaker = 0
	released_at = float(data.get("released_at",0.0))
	_update_visuals()

func nearest(at: Vector3, limit: float) -> String:
	var best := ""
	var distance := at.distance_to(basket.global_position)
	if distance <= minf(2.05,limit):
		best = "orchard_basket"
		limit = distance
	if not started or caught == 7: return best
	for i in 3:
		if caught & (1 << i) or (falling >= 0 and i != falling): continue
		distance = at.distance_to(catch_point(i))
		if distance < minf(1.25,limit):
			best = "orchard_wait_%d" % i
			limit = distance
		distance = at.distance_to(shake_point(i))
		if distance < minf(1.65,limit):
			best = "orchard_shake_%d" % i
			limit = distance
	return best

func hint(action: String) -> String:
	if action == "orchard_basket":
		if not started: return "E — взять совместное задание «Яблочный переполох»"
		if caught == 7: return "E — осмотреть полную корзину"
		return "E — проверить корзину (%d/3)" % _count()
	if action.begins_with("orchard_wait_"):
		return "Стойте под яблоком — напарник трясёт ветку"
	if falling >= 0: return "Яблоко падает — его может поймать напарник"
	return "E — потрясти ветку для напарника"

func _outdoors(id: int) -> bool:
	return _stage.players.has(id) and _stage.zones.get(id) == _stage.OUTDOORS and _stage.players[id].controls_enabled

func _has_helper(id: int) -> bool:
	for other in _stage.players:
		if other != id and _outdoors(other): return true
	return false

func interact(peer: int, action: String) -> void:
	if not multiplayer.is_server() or not _outdoors(peer): return
	if action == "orchard_basket":
		if not started:
			started = true
			_announce("Яблочный переполох: один трясёт яблоню, напарник ловит яблоко под веткой.")
			_changed()
		elif caught == 7: _stage._deliver(peer,{"text":"Корзина полна. Вы собрали весь урожай вместе."})
		else: _stage._deliver(peer,{"text":"В корзине %d из 3. Ищите отмеченные яблоки." % _count()})
		return
	if not action.begins_with("orchard_shake_") or not started or falling >= 0: return
	var branch := action.right(1).to_int()
	if branch not in range(3) or caught & (1 << branch): return
	if not _has_helper(peer):
		_stage._deliver(peer,{"text":"Позовите второго игрока в Хоббитон: он поймает яблоко под веткой."})
		return
	falling = branch
	shaker = peer
	released_at = _stage.level_time
	_stage._perform(peer,"pickup")
	_announce("Ветка качнулась! Встаньте под падающее яблоко.", "APPLEFALL")
	_changed()

func _announce(message: String, sound := "") -> void:
	var members: Array = [1]
	members.append_array(_stage._connected_guests())
	for id: int in members:
		if _outdoors(id) and _stage.players[id].global_position.distance_to(basket.global_position) < 24.0:
			_stage._deliver(id,{"text":message,"sound":sound})

func _changed() -> void:
	_update_visuals()
	_stage._share_story()

func _set_sway(angle: float) -> void:
	if falling >= 0 and falling < _wood.size():
		_wood[falling].rotation.z = angle
		_canopy[falling].rotation.z = angle

func _finish_attempt() -> void:
	_set_sway(0.0)
	falling = -1
	shaker = 0
	_changed()

func _physics_process(_delta: float) -> void:
	if falling < 0 or not multiplayer.is_server(): return
	if not _outdoors(shaker) or not _has_helper(shaker):
		_finish_attempt()
		return
	var elapsed: float = _stage.level_time-released_at-WINDUP
	if elapsed < 0.0: return
	var center := to_global(_twigs[falling])+Vector3.DOWN*(.30+.5*GRAVITY*elapsed*elapsed)
	var floor_y := catch_point(falling).y
	if center.y > floor_y+.27:
		for id: int in _stage.players:
			if id == shaker or not _outdoors(id): continue
			var offset: Vector3 = center-_stage.players[id].global_position
			if offset.y >= .25 and offset.y <= 1.70 and offset.slide(Vector3.UP).length() <= 1.02:
				caught |= 1 << falling
				_stage._perform(id,"pickup")
				_announce("Корзина полна! «Яблочный переполох» завершён." if caught == 7 else
					"Поймано! В корзине %d из 3. Переходите к следующей ветке." % _count(), "APPLELAND")
				_finish_attempt()
				return
	elif center.y < floor_y-2.0:
		_announce("Яблоко упало на землю. Эту ветку можно потрясти снова.", "APPLELAND")
		_finish_attempt()

func _update_visuals() -> void:
	_empty_basket.visible = caught != 7
	full_basket.visible = caught == 7
	for i in _harvest.size(): _harvest[i].visible = caught != 7 and i < _count()
	for i in _fruit.size():
		_fruit[i].visible = started and not (caught & (1 << i))
		_fruit[i].position = _twigs[i]
		_fruit[i].rotation = Vector3.ZERO
	if falling >= 0: _animate_fall()

func _animate_fall() -> void:
	var age: float = maxf(0.0,_stage.level_time-released_at)
	var time := maxf(0.0,age-WINDUP)
	var sway := sin(age*28.0)*.032*(1.0-clampf(age/WINDUP,0.0,1.0))
	_set_sway(sway)
	var at := _twigs[falling]
	at.x += sway*3.5
	at.y = maxf(GROUND[falling]+.61,at.y-.5*GRAVITY*time*time)
	_fruit[falling].position = at
	_fruit[falling].rotation.z = sway + minf(time,.96)*.35

func _process(_delta: float) -> void:
	if _stage == null or not is_visible_in_tree(): return
	if falling >= 0: _animate_fall()
	var local: Node3D = _stage.players.get(multiplayer.get_unique_id())
	if not local: return
	for i in _markers.size():
		var nearby := local.global_position.distance_squared_to(_markers[i].global_position) < 160.0
		if i == 0: _markers[i].visible = nearby and caught != 7
		else: _markers[i].visible = nearby and started and not (caught & (1 << (i-1))) and falling != i-1
