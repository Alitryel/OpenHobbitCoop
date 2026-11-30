extends Node3D
## Companions use their own skinned mesh. Only the presentation takes a seat;
## the authoritative character stays at the point where the conversation began.
const Motion := preload("res://ch01_actor_motion.gd")
const BILBO := "ABCABCAB_CABCABC0"
var game
var seats := {}
var shot := ""
var previous_eye := Transform3D.IDENTITY
var check_seats := 0.0

func _ready() -> void:
	game=get_parent().get_parent()
	process_priority=10

func _process(delta:float) -> void:
	if game.players.size()<2 and seats.is_empty():return
	var group:String=game.cinema_party.local_ballot.get("group","")
	var camera:Camera3D
	var focal:Node3D
	var subjects:Array=[]
	var lead:=1
	var zone:String=game.zones.get(multiplayer.get_unique_id(),"")
	var key:=group
	var original_hidden:=false
	if group=="bag" and game._intro_active:
		camera=game._intro_camera
		focal=game.players.get(1)
		subjects=[focal,game._gandalf]
		key+="opening"
		original_hidden=true
	elif group=="bag" and game._conversation_active:
		camera=game.conversation_camera
		lead=game.conversation_peer
		focal=game.players.get(lead)
		subjects=[focal,game._gandalf]
		key+="gandalf"
		original_hidden=true
	elif group=="finale" and is_instance_valid(game.finale):
		lead=game.cinema_party.lead_for(game.finale_role)
		camera=game.finale.camera
		focal=game.finale._doubles.get(BILBO)
		subjects=game.finale._doubles.values()
		original_hidden=true
	elif group=="outdoor" or (group=="mission" and game.get("chapter_id") in ["ch02","ch02a","ch04"]):
		original_hidden=(group=="mission")
		var director=game.side_cinema if group=="outdoor" else game.mission.director
		if director.is_playing() and director._cast.has(BILBO):
			camera=director.camera
			focal=director._cast[BILBO].mark
			for actor in director._cast.values():subjects.append(actor.mark)
			if group=="outdoor":lead=int(game.cinema_party.local_ballot.side.lead)
			elif not director.speaker_role.is_empty():lead=game.cinema_party.lead_for(director.speaker_role)
			key+=str(game.cinema_party.local_ballot.token)+"/"+str(director._shot_at)
	if not is_instance_valid(camera) or not is_instance_valid(focal) or not camera.current:
		clear()
		return
	# Cut detection is needed for the opening's single baked camera track.
	var cut:=key!=shot or camera.global_position.distance_to(previous_eye.origin)>1.6 or camera.global_basis.z.dot(previous_eye.basis.z)<.63
	shot=key
	previous_eye=camera.global_transform
	check_seats-=delta
	if cut:check_seats=0
	var eligible:=[]
	for id in game.players:
		var player=game.players[id]
		if id==lead or game.zones.get(id)!=zone:continue
		eligible.append(id)
		if not seats.has(id):_add(id,player,original_hidden)
	for id in seats.keys():
		if not eligible.has(id):_remove(id)
	if check_seats>0:return
	check_seats=.12
	eligible.sort()
	var occupied:=subjects.duplicate()
	for id in eligible:
		var entry:Dictionary=seats[id]
		var mark:Node3D=entry.mark
		if cut or not entry.placed:
			var spot:=_choose(camera,focal,occupied)
			entry.placed=spot.is_finite()
			if entry.placed:
				mark.global_position=spot
				var target:=focal.global_position-spot
				mark.rotation.y=atan2(-target.x,-target.z)
		mark.visible=entry.placed and _framed(camera,mark.global_position,occupied)
		if mark.visible:occupied.append(mark)

func _add(id:int,player:Node3D,original_hidden:bool)->void:
	var visual:Node3D=player.get_node("BilboOriginalMesh")
	var mark:=Node3D.new()
	mark.name="Viewer_%s_%d"%[player.companion,id]
	add_child(mark)
	var model:Node3D=(load(visual.scene_file_path) as PackedScene).instantiate()
	mark.add_child(model)
	model.position=visual.position
	model.scale=visual.scale
	# The same role may be the lead in one scene and a seated listener in the next.
	preload("res://campaign/interface/wardrobe.gd").stage(model,game.satchel.role(id))
	var motion:=Motion.new()
	motion.bind(model)
	motion.play_clip("idle_no_weapon",true,0)
	motion.animation_player.seek(fmod(float(id%11)*.13,motion.animation_player.current_animation_length),true)
	seats[id]={"mark":mark,"live":player,"placed":false,"restore":not original_hidden,"was_visible":visual.visible,"label":player._label.visible}
	visual.hide()
	player._label.hide()
	mark.hide()

func _choose(camera:Camera3D,focal:Node3D,occupied:Array)->Vector3:
	var focus:=focal.global_position
	var right:=camera.global_basis.x.slide(Vector3.UP).normalized()
	var back:=(focus-camera.global_position).slide(Vector3.UP).normalized()
	var space:=get_world_3d().direct_space_state
	var best:=Vector3.INF
	var max_score:=-INF
	for depth in [.65,1.35,.0,2.0]:
		for lateral in [1.25,-1.25,1.85,-1.85,2.5,-2.5]:
			var approx:Vector3=focus+right*lateral+back*depth
			var ray:=PhysicsRayQueryParameters3D.create(approx+Vector3.UP*.78,approx-Vector3.UP*1.0,1)
			var floor_hit:=space.intersect_ray(ray)
			if floor_hit.is_empty() or floor_hit.normal.y<.75:continue
			var feet:Vector3=floor_hit.position
			if not _framed(camera,feet,occupied):continue
			var head:=feet+Vector3.UP*.95
			var hit:=space.intersect_ray(PhysicsRayQueryParameters3D.create(camera.global_position,head,1))
			if not hit.is_empty() and head.distance_to(hit.position)>.15:continue
			var shape:=CapsuleShape3D.new()
			shape.radius=.26
			shape.height=1.24
			var query:=PhysicsShapeQueryParameters3D.new()
			query.shape=shape
			query.collision_mask=1
			query.transform.origin=feet+Vector3.UP*.66
			if not space.intersect_shape(query,1).is_empty():continue
			var uv:=camera.unproject_position(head)/get_viewport().get_visible_rect().size
			var score:float=1.-absf(absf(uv.x-.5)-.27)-absf(uv.y-.51)*.18-absf(depth-.65)*.025
			if score>max_score:
				max_score=score
				best=feet
	return best

func _framed(cam:Camera3D,feet:Vector3,occupied:Array)->bool:
	var at:=feet+Vector3.UP*.85
	if cam.is_position_behind(at) or at.distance_to(cam.global_position)<1.5:return false
	var viewport_size:=get_viewport().get_visible_rect().size
	var uv:=cam.unproject_position(at)/viewport_size
	if uv.x<.08 or uv.x>.92 or uv.y<.12 or uv.y>.81:return false
	for subject in occupied:
		if not is_instance_valid(subject):continue
		var other:Vector3=subject.global_position
		if feet.distance_to(other)<1.:return false
		if cam.is_position_behind(other+Vector3.UP):continue
		var center:=cam.unproject_position(other+Vector3.UP*.95)/viewport_size
		if absf(uv.x-center.x)<.125 and absf(uv.y-center.y)<.26:return false
	return true

func _remove(id:int)->void:
	var entry:Dictionary=seats[id]
	if entry.restore and is_instance_valid(entry.live):
		entry.live.get_node("BilboOriginalMesh").visible=entry.was_visible
		entry.live._label.visible=entry.label
	if is_instance_valid(entry.mark):
		entry.mark.hide()
		entry.mark.queue_free()
	seats.erase(id)

func clear()->void:
	for id in seats.keys():_remove(id)
	shot=""
