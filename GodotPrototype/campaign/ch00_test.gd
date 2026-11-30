extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var mission = preload("res://campaign/ch00_mission.gd").new()
	mission.position=Vector3(780,0,170)
	root.add_child(mission)
	var player := Node3D.new()
	root.add_child(player)
	player.global_position=mission.spawn_point()
	var guest := Node3D.new()
	root.add_child(guest)
	guest.global_position=player.global_position
	var party: Dictionary = {1:player,8:guest}
	var errors := 0
	await physics_frame
	var query := PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*0.6,player.global_position+Vector3.DOWN*2.0)
	if mission.get_world_3d().direct_space_state.intersect_ray(query).is_empty(): errors+=1
	if not mission.cinematic_active() or mission.stage.units.size()!=52 or mission.required.size()!=11:errors+=1
	var capture := OS.get_cmdline_user_args().has("--capture")
	var environment:=WorldEnvironment.new()
	var sky:=Environment.new()
	sky.background_mode=Environment.BG_COLOR
	sky.background_color=Color("#555b85")
	sky.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.ambient_light_color=Color("#d5dbef")
	sky.ambient_light_energy=0.88
	environment.environment=sky
	root.add_child(environment)
	var sun:=DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-56,-27,0)
	root.add_child(sun)
	if capture:
		mission._local_time=7
		mission.film.seek(mission.INTRO,7)
		await _grab("opening")
	mission.interact(1,player,"skip")
	if mission.phase!="approach":errors+=1
	guest.global_position=mission.to_global(Vector3(0,-25,0))
	var recovery:Dictionary=mission.tick_party(0.1,party)
	if not recovery.get("respawn",{}).has(8) or guest.global_position.distance_to(mission.checkpoint())>.01:errors+=1
	player.global_position=mission.to_global(mission.stage.native_pos(mission.GATE))
	mission.tick_party(0.1,party)
	if mission.scene_id!=mission.BATTLE:errors+=1
	mission.tick_party(2.8,party)
	mission.film.seek(mission.BATTLE,2.8)
	var archer:Node3D=mission.stage.units[mission.film.archer.ARCHER].node
	var cam:Camera3D=mission.film._camera
	if not cam.is_position_in_frustum(archer.global_position+Vector3.UP) or cam.global_position.distance_to(archer.global_position)>12:errors+=1
	mission.tick_party(.7,party)
	mission.film.seek(mission.BATTLE,3.5)
	for id in mission.POWDER_SHOTS:
		if mission.stage.objects[id].visible or not mission._broken.has(id):errors+=1
	var blast=mission.film.archer.flames[0]
	if not blast.visible or blast.batches.size()!=14:errors+=1
	mission.film.seek(mission.BATTLE,4.45)
	var smoke:MultiMesh=blast.batches[0].instances
	if smoke.visible_instance_count!=5:errors+=1
	var first_puff:=smoke.get_instance_transform(0)
	mission.film.seek(mission.BATTLE,6.2)
	if blast.visible:errors+=1
	mission.film.seek(mission.BATTLE,4.45)
	if not first_puff.is_equal_approx(smoke.get_instance_transform(0)):errors+=1
	mission.interact(1,player,"skip")
	if mission.phase!="fight":errors+=1
	guest.global_position=mission.to_global(mission.combat[mission.required[0]].p)+Vector3.RIGHT*.9
	for frame in 35:
		if mission.tick_party(0.1,party).has("respawn"):errors+=1
	if capture:
		var target:Vector3=mission.combat[mission.required[0]].p
		camera.look_at_from_position(mission.to_global(target+Vector3(3.8,2.8,-3.8)),mission.to_global(target+Vector3.UP))
		camera.make_current()
		await _grab("battle")
	var keg := ""
	for id: String in mission.DATA.data.breakables:
		if mission.DATA.data.breakables[id].explodes and not mission.DATA.data.breakables[id].get("scripted",false):
			keg=id
			break
	var barrel: StaticBody3D = mission.stage.objects[keg]
	guest.global_position = barrel.global_position + Vector3.RIGHT*1.2
	var struck:Dictionary=mission.interact(8,guest,"swing")
	if not struck.get("changed",false) or mission._broken.size()!=13 or barrel.visible or barrel.collision_layer!=0:errors+=1
	mission.tick_party(0.65,party)
	var hits := 0
	for guard in mission.required:
		while mission.combat[guard].hp>0 and hits<90:
			var current:Vector3=mission.combat[guard].p
			guest.global_position=mission.to_global(current)
			var action:String=mission.nearest_action(guest)
			if action!="swing": errors+=1;break
			mission.interact(8,guest,action)
			mission.tick_party(0.45,party)
			hits+=1
	if mission.scene_id!=mission.DROP:errors+=1
	mission.film.seek(mission.DROP,.4)
	var rungs:Node3D=mission.stage.objects[mission.Stage.LADDER]
	if not cam.is_position_in_frustum(rungs.to_global(Vector3.UP*2)):errors+=1
	var state:Dictionary=mission.snapshot()
	var second=preload("res://campaign/ch00_mission.gd").new()
	second.hide()
	root.add_child(second)
	second.restore(state)
	if second._broken.size()!=13 or second.stage.objects[keg].visible or second._defeated()!=11 or second.scene_id!=mission.DROP or second.stage.units.size()!=52:errors+=1
	second.free()
	mission.interact(8,guest,"skip")
	# The controls test traverses the entire ladder with a real chapter player.
	guest.global_position=mission.to_global(mission.stage.native_pos(mission.TOP))
	mission.tick_party(.1,party)
	if mission.scene_id!=mission.BOLG:errors+=1
	var mounted:Dictionary=mission.stage.units[mission.Stage.BOLG]
	if not mounted.node.position.is_equal_approx(mission.stage.point(mounted.record.p)):errors+=1
	if not is_equal_approx(mounted.rig.global_basis.get_scale().x,4.0):errors+=1
	if capture:
		mission._local_time=0.8
		mission.film.seek(mission.BOLG,0.8)
		await _grab("bolg")
	mission.interact(8,guest,"skip")
	if mission.scene_id!=mission.BOLG2:errors+=1
	mission.tick_party(.45,party)
	mission.film.seek(mission.BOLG2,.45)
	if not cam.is_position_in_frustum(mission.film._hero_pc.global_position+Vector3.UP):errors+=1
	var restored=preload("res://campaign/ch00_mission.gd").new()
	var retiring_audio:Array[WeakRef]=[]
	restored.position=mission.position+Vector3.RIGHT*680
	root.add_child(restored)
	restored.restore(mission.snapshot())
	if restored.film._hero_pc.position.distance_to(mission.film._hero_pc.position)>.01:errors+=1
	if restored.film._camera.position.distance_to(cam.position)>.015:errors+=1
	var moving:=0
	var seen:=0
	for id in mission.stage.units:
		var r:Dictionary=mission.stage.units[id].record
		if not str(r.name).begins_with("BolgCin_Goblin"):continue
		var unit:Node3D=mission.stage.units[id].node
		if cam.is_position_in_frustum(unit.global_position+Vector3.UP):seen+=1
		if mission.combat[id].clip.to_lower()=="run":moving+=1
		if restored.stage.units[id].node.position.distance_to(unit.position)>.01:errors+=1
	print("CH00 final camera sees ",seen,"/5 goblins · ",moving," native run clips")
	if seen<4 or moving==0:errors+=1
	_track_playbacks(restored,retiring_audio)
	restored.free()
	mission.interact(8,guest,"skip")
	if mission.scene_id!=mission.WAKE:errors+=1
	mission.film.seek(mission.WAKE,6.0)
	if not mission.stage.hearth.visible or mission.stage.hearth.batches.size()!=7:errors+=1
	if not mission.stage.hearth_light.is_visible_in_tree():errors+=1
	if capture:
		mission._local_time=6
		mission.film.seek(mission.WAKE,6)
		await _grab("wake")
	_track_playbacks(mission,retiring_audio)
	var result:Dictionary=mission.interact(8,guest,"skip")
	if not result.get("finished",false):errors+=1
	if mission.journal().size()!=4 or mission.journal()[3].status!="completed":errors+=1
	print("CH00 WORLD ",mission.stage.objects.size()," NPC ",mission.stage.units.size()," GUARDS ",mission._defeated()," BROKEN_KEGS_AND_BARRICADES ",mission._broken.size()," PARTY_HITS ",hits," FINISHED ",result)
	mission.free()
	# With --fixed-fps, simulated frames can advance faster than the audio
	# driver's real mixing period. Wait for its ownership of these streams to end.
	var start:=Time.get_ticks_msec()
	while retiring_audio.any(_still_retained) and Time.get_ticks_msec()-start<4000:
		await process_frame
	if retiring_audio.any(_still_retained):
		push_error("CH00 audio playbacks remain after mission teardown")
		errors+=1
	print("CH00 AUDIO PLAYBACKS ",retiring_audio.size()," DRAIN MS ",Time.get_ticks_msec()-start," FAILURES ",errors)
	quit(1 if errors else 0)

func _track_playbacks(mission:Node, tracked:Array[WeakRef]) -> void:
	for type:String in ["AudioStreamPlayer","AudioStreamPlayer3D"]:
		for player in mission.find_children("*",type,true,false):
			if player.has_stream_playback():tracked.append(weakref(player.get_stream_playback()))

func _still_retained(ref:WeakRef) -> bool:
	return ref.get_ref()!=null

func _grab(cue:String)->void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	img.resize(960,540)
	img.save_png(ProjectSettings.globalize_path("res://../ch00_cache/"+cue+".png"))

