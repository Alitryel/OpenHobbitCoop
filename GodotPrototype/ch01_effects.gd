extends Node3D

const BIRDS := preload("res://ch01_actors/birds.json")
const JAR := preload("res://ch01_actors/breakable_jar.glb")
const CHEST := preload("res://ch01_actors/opening_chest.glb")
const FLY := ["Flyaway", "Flyaway2", "Flyaway3"]
const PORCH := "CA3DD20F_41F8D400"
const CHURN_GUID := "CA3DD20F_41F77800"
const CHURN := "butterchurn.rgeom"

var _applied := {}
var _tweens := {}
var _transient := {}
var _chests := {}
var _rewards := {}
var loose_nails := {}
var _known_world
var _churn: MeshInstance3D
var _carrier: Node3D
var _rig: Skeleton3D
var _left := -1
var _right := -1

## First application and explicit save loads silently materialize durable state.
## Later quest changes animate once, including on client peers.
func snapshot(world, actors, quests, players: Dictionary, instant := false) -> void:
	var first: bool = _known_world != world or instant
	_known_world = world
	var state: Dictionary = quests.snapshot()
	if first:
		for key in _tweens.keys(): _cancel(key)
		for key in _rewards.keys(): _clear_reward(key)
	var current := {}
	for target: Dictionary in quests.targets():
		var guid := str(target.id)
		var action := str(target.action)
		if target.has("jar"):
			var shown: bool = quests.target_visible(guid)
			if shown and not loose_nails.has(guid):
				var nails: MeshInstance3D = world.create_visual("nails")
				world.add_child(nails)
				nails.global_position = world.source_to_world(quests.target_position(guid))
				nails.position.y += .07 - nails.get_aabb().position.y
				loose_nails[guid] = nails
			elif not shown and loose_nails.has(guid):
				loose_nails[guid].hide()
				loose_nails[guid].queue_free()
				loose_nails.erase(guid)
			continue
		if action not in ["jar", "chest", "scarecrow", "knock_apple"]:
			continue
		if action=="scarecrow":
			var hits:int=quests.scarecrow_hits(guid)
			current[guid]=hits
			if first or _applied.get(guid,0)!=hits:
				_cancel(guid)
				_scatter(actors,guid,hits,not first and hits>0)
			continue
		var done:bool=state.taken.has(guid)
		current[guid]=done
		if not first and _applied.get(guid, false) == done:
			continue
		_cancel(guid)
		var animate: bool = done and not first
		match action:
			"jar":
				world.set_object_active(guid, not done)
				if animate:
					_break_jar(world.get_object(guid), guid)
			"chest":
				_show_chest(world.get_object(guid), guid, done, animate)
				if animate: _reveal_reward(world, guid, str(target.item).to_lower(), 0.22)
			"knock_apple":
				world.set_object_active(guid, not done)
				if animate and quests.target_visible(target.drop_id):
					_drop_apple(world, guid, target.drop_id)
	_applied = current
	_sync_churn(world, quests, state.flags, players)
	set_process(is_instance_valid(_carrier))

func _cancel(key: String) -> void:
	if _tweens.has(key):
		_tweens[key].kill()
		_tweens.erase(key)
	if _transient.has(key):
		var transient: Node3D = _transient[key]
		if is_instance_valid(transient): transient.queue_free()
		_transient.erase(key)

# The quest awards these directly. Show the original hidden pickup model
# at the actual broken jar or opened chest without creating a second pickup.
func _reveal_reward(world, guid: String, model: String, delay: float) -> void:
	var container: Node3D = world.get_object(guid)
	if not container: return
	var item: MeshInstance3D = world.create_visual(model)
	if not item: return
	_clear_reward(guid)
	add_child(item)
	var base: MeshInstance3D = container.get_child(0)
	var top := base.to_global(base.get_aabb().get_center() + Vector3.UP * base.get_aabb().size.y * 0.5)
	item.global_position = top - Vector3.UP * item.get_aabb().position.y
	item.name = "Reward_" + model
	item.visible = false
	_rewards[guid] = item
	var rise := item.create_tween()
	rise.tween_interval(delay)
	rise.tween_callback(item.show)
	rise.tween_property(item, "position:y", item.position.y + 0.52, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	rise.parallel().tween_property(item, "rotation:y", PI * 0.8, 1.1)
	rise.tween_property(item, "scale", Vector3.ONE * 0.025, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rise.tween_callback(_clear_reward.bind(guid))

func _clear_reward(guid: String) -> void:
	var item: MeshInstance3D = _rewards.get(guid)
	if is_instance_valid(item):
		item.hide()
		item.queue_free()
	_rewards.erase(guid)

func _break_jar(original: Node3D, guid: String) -> void:
	if not original: return
	var debris: Node3D = JAR.instantiate()
	add_child(debris)
	debris.global_transform = original.global_transform
	_transient[guid] = debris
	var animator: AnimationPlayer = debris.find_children("*","AnimationPlayer",true,false)[0]
	animator.play("Break")
	var timer := create_tween()
	_tweens[guid] = timer
	timer.tween_interval(animator.get_animation("Break").length)
	timer.tween_callback(_cancel.bind(guid))

func _show_chest(original: Node3D, guid: String, done: bool, animate: bool) -> void:
	if not original: return
	var closed := original.get_child(0) as MeshInstance3D
	if not closed: return
	closed.visible = not done
	if _chests.has(guid):
		var old: Node3D = _chests[guid]
		if is_instance_valid(old): old.queue_free()
		_chests.erase(guid)
	if not done: return
	var opened := CHEST.instantiate()
	original.add_child(opened)
	_chests[guid] = opened
	var animator: AnimationPlayer = opened.find_children("*","AnimationPlayer",true,false)[0]
	animator.play("Open")
	if not animate:
		animator.seek(animator.get_animation("Open").length,true)
		animator.pause()

func _scatter(actors, scarecrow:String, hits:int, animate:bool) -> void:
	if not BIRDS.data.has(scarecrow):return
	var flock:Array=BIRDS.data[scarecrow]
	var permanent:=hits==3
	var reaction:="StrongFlinch" if permanent else "Flinch"
	var timer:Tween
	actors.play_actor_clip(scarecrow,reaction if animate else "Idle",not animate)
	if animate:
		timer=create_tween().set_parallel(true)
		_tweens[scarecrow]=timer
		timer.tween_callback(actors.play_actor_clip.bind(scarecrow,"Idle",true)).set_delay(
			actors.motions[scarecrow].animation_player.get_animation(reaction).length)
	for index in flock.size():
		var guid:String=flock[index]
		actors.set_actor_active(guid,animate or not permanent)
		if animate:
			var clip:String=FLY[index%FLY.size()]
			actors.play_actor_clip(guid,clip,false)
			var length:float=actors.motions[guid].animation_player.get_animation(clip).length
			timer.tween_callback(actors.set_actor_active.bind(guid,false)).set_delay(length)
			if not permanent:
				timer.tween_callback(_return_crow.bind(actors,guid)).set_delay(maxf(10.,length))
		elif not permanent:
			actors.play_actor_clip(guid,"Idle",true)
	if animate:timer.chain().tween_callback(_cancel.bind(scarecrow))

func _return_crow(actors,guid:String) -> void:
	actors.set_actor_active(guid,true)
	actors.play_actor_clip(guid,"Idle",true)

func _drop_apple(world, source_guid: String, ground_guid: String) -> void:
	var branch: Node3D = world.get_object(source_guid)
	var ground: Node3D = world.get_object(ground_guid)
	if not branch or not ground: return
	var fruit: MeshInstance3D = world.create_visual("inst_htown_apple.rgeom")
	if not fruit: return
	add_child(fruit)
	fruit.global_transform = branch.global_transform
	_transient[source_guid] = fruit
	var destination := ground.global_position
	var travel := clampf(sqrt(2.0 * absf(fruit.global_position.y - destination.y) / 9.8), 0.18, 1.4)
	# Hide only the ground mesh during the fall. Quest state keeps ownership of
	# the pickup and can remove it while the transient visual is in flight.
	var ground_mesh := ground.get_child(0) as MeshInstance3D
	if ground_mesh: ground_mesh.hide()
	fruit.set_meta("ground", ground_mesh)
	fruit.tree_exiting.connect(func():
		if is_instance_valid(ground_mesh): ground_mesh.show(), CONNECT_ONE_SHOT)
	var tween := create_tween()
	_tweens[source_guid] = tween
	tween.tween_property(fruit,"global_position",destination,travel).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(_cancel.bind(source_guid))

func _sync_churn(world, quests, flags: Dictionary, players: Dictionary) -> void:
	var actor: Node3D = players.get(int(flags.get("carrier",0)))
	world.set_object_active(CHURN_GUID, not flags.has("carrier") and not flags.has("churn_delivered"))
	if not _churn and (actor or flags.has("churn_delivered")):
		_churn = world.create_visual(CHURN)
		if _churn: _churn.name = "QuestButterChurn"
	if not is_instance_valid(_churn): return
	if actor != _carrier or (actor and not is_instance_valid(_rig)):
		_carrier = actor
		_rig = null
		if actor:
			var models := actor.find_children("*","Skeleton3D",true,false)
			if not models.is_empty():
				_rig = models[0]
				_left = _rig.find_bone("Bilbo_Bone_Hand_L")
				_right = _rig.find_bone("Bilbo_Bone_Hand_R")
	var parent: Node3D = actor.get_node_or_null("BilboOriginalMesh") if actor else self
	if not parent: parent = actor
	if _churn.get_parent() != parent:
		if _churn.get_parent(): _churn.reparent(parent,false)
		else: parent.add_child(_churn)
	_churn.visible = actor != null or flags.has("churn_delivered")
	if actor:
		_process(0.0)
	elif flags.has("churn_delivered"):
		var center: Vector3 = world.source_to_world(quests.target_position(PORCH))
		var query := PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.3, center + Vector3.DOWN * 3.0, 1)
		var floor_hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
		_churn.global_position = floor_hit.get("position", center)
		_churn.global_basis = world.global_basis

func _process(_delta: float) -> void:
	if not is_instance_valid(_churn) or not is_instance_valid(_carrier): return
	var center := Vector3(0,0.9,-0.33)
	if is_instance_valid(_rig) and _left >= 0 and _right >= 0:
		center = (_rig.get_bone_global_pose(_left).origin + _rig.get_bone_global_pose(_right).origin) * 0.5
	_churn.position = center + Vector3(0,-0.42,-0.28)

