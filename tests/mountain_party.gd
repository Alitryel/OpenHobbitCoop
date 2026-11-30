extends SceneTree
var checkpoint_dir: String
var port: int
var s
var m
var errors:=0
var role:=""
func _initialize():call_deferred("run")
func check(ok:bool,label:String)->void:
	print("CH04 NET ",role," ",ok,"  ",label)
	if not ok:errors+=1
func until(condition:Callable,seconds:=30.)->bool:
	var end:=Time.get_ticks_msec()+int(seconds*1000)
	while Time.get_ticks_msec()<end and not condition.call():await physics_frame
	return condition.call()
func signal_step(key:String)->void:
	var f:=FileAccess.open(checkpoint_dir.path_join(key+".mark"),FileAccess.WRITE)
	f.store_line(str(Time.get_ticks_msec()))
func signalled(key:String)->bool:return FileAccess.file_exists(checkpoint_dir.path_join(key+".mark"))
func local_point(at:Vector3)->Vector3:return m.to_global(at)
func place(id:int,at:Vector3)->void:s._respawn_at(id,at+Vector3.UP*.12)
func floor_at(x:float,z:float,height:float)->Dictionary:
	var from:=local_point(Vector3(x,height+2,z))
	return s.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,from-Vector3.UP*8,1))
func close_scene_host()->void:
	if not m.cinematic_active():return
	s._ask_action("skip")
	await until(func():return not m.cinematic_active(),25)
func assemble(group:String)->bool:
	var at:Vector3=m._point(group)+Vector3(1.7,0,-1.60)
	place(1,at)
	for retry in 30:
		if m.cinematic_active():
			s._ask_action("skip")
		elif s._nearest_action(1)==group:
			s._ask_action(group)
		for f in 6:await physics_frame
		if m._done.has(m.GROUPS[group][0]):
			return true
	print("ASSEMBLY unresolved ",group," nearest=",s._nearest_action(1)," pos=",m.to_local(s.players[1].global_position)," scene=",m._cinema)
	return false

func run():
	var args:=OS.get_cmdline_user_args()
	role=args[0]
	checkpoint_dir=args[1]
	port=int(args[2])
	var timeout:=create_timer(195)
	timeout.timeout.connect(func():print("NETWORK WALL CLOCK TIMEOUT ",role);quit(9))
	change_scene_to_file("res://campaign/campaign.tscn")
	await scene_changed
	await physics_frame
	s=current_scene
	if role=="host":
		if s._listen_on(port)!=OK:quit(3);return
		s._choose_chapter("ch04")
		if not await until(func():return s.chapter_id=="ch04" and s.mission and s.mission.cinematic_active()):quit(2);return
		m=s.mission
		s._ask_action("skip")
		await until(func():return not m.cinematic_active())
		for group in ["gold","metallic","copper"]:
			for i in range(1,5 if group=="copper" else 6):
				var key:=str(group)+str(i)
				place(1,m._point(key))
				check(await until(func():return m._taken.has(key),4),"touch "+key)
				if m.cinematic_active():s._ask_action("skip")
			if group!="copper":
				check(await assemble(group),"host repair "+group)
				await close_scene_host()
		s._publish_mission(true)
		signal_step("ready")
		if not await until(func():return s.players.size()>1,65):check(false,"guest connects");quit(1);return
		var guest:int=s.multiplayer.get_peers()[0]
		check(await until(func():return signalled("received")),"late guest sees the partial device")
		place(guest,m._point("copper5"))
		check(await until(func():return m._taken.has("copper5")),"guest physically collects fifth copper component")
		var deck_start:=local_point(Vector3(-156.4,-17.12,215.4))
		place(guest,deck_start)
		check(await assemble("copper"),"host assembles device while companion waits at bridge")
		await close_scene_host()
		await until(func():return float(m._bridge_frame.get("copper",0))>=float(m.CHAPTER.data.doors.copper.q.size()-2),12)
		var deck:Node3D=m.get_object(m.CHAPTER.data.doors.copper.id)
		var ground:=floor_at(-161.2,215.4,-17.1)
		check(ground.get("collider")==deck,"server ray lands on lowered copper deck")
		signal_step("cross")
		check(await until(func():return signalled("crossed"),18),"guest finishes crossing")
		check(m.to_local(s.players[guest].global_position).x< -164.2,"host integrates guest forward input across the gap")
		var z:Dictionary=m.CHAPTER.data.zones[m.CHAPTER.data.touch.troll_begin]
		place(guest,m.source_to_world(m._v3(z.p)))
		check(await until(func():return m._cinema=="Cine05 Troll Intro"),"guest enters troll arena")
		await close_scene_host()
		for i in range(1,4):
			var who:Node3D=m.cast.actor_by_guid(m.encounters.TROLL)
			var target:Vector3=m.marker_point("pillar"+str(i))
			var direction:Vector3=(target-who.global_position).slide(Vector3.UP).normalized()
			var at:Vector3=m.to_local(target+direction*.95)
			var floor_hit:=floor_at(at.x,at.z,-20.)
			place(guest,floor_hit.get("position",local_point(Vector3(at.x,-20.,at.z))))
			check(await until(func():return m.encounters.columns.has("pillar"+str(i)),17),"guest baits charge into column "+str(i))
			await close_scene_host()
			if m.cinematic_active():await close_scene_host()
		check(await until(func():return m._visit.has("troll_defeated"),15),"three attacks release key")
		place(1,m._point("key"))
		await physics_frame
		s._ask_action("key")
		check(m._taken.has("key"),"waiting host picks up troll key")
		place(guest,m._point("troll_lock"))
		signal_step("door")
		check(await until(func():return m._visit.has("troll_lock"),12),"other player uses shared key to open exit")
		check(await until(func():return signalled("finish"),12),"guest sees quest flags and reward once")
		signal_step("quit")
	else:
		if not await until(func():return signalled("ready"),65):quit(2);return
		s._join_game("127.0.0.1:"+str(port))
		if not await until(func():return s.chapter_id=="ch04" and s.players.has(s.multiplayer.get_unique_id()) and s.mission and s.mission._taken.has("copper4"),65):quit(3);return
		m=s.mission
		var id:int=s.multiplayer.get_unique_id()
		var p:Node3D=s.players[id]
		check(m._done.has("C") and m._done.has("O") and not m._done.has("I"),"fresh process restores 2 repairs and the partial third")
		signal_step("received")
		var voted:=-1
		var moving:=false
		var started:=0
		var contact_ticks:=0
		var done:=false
		while not signalled("quit"):
			if m.cinematic_active() and m._scene_number!=voted and s.cinema_party.local_ballot.get("action")=="skip":
				voted=m._scene_number
				s._ask_action("skip")
			if signalled("cross") and not done:
				if not moving:
					moving=true
					started=Time.get_ticks_msec()
					Input.action_press("move_forward")
				p._camera_yaw=PI/2
				var here:Vector3=m.to_local(p.global_position)
				if here.x< -158 and here.x> -164.3 and absf(here.y+17.25)<.65:contact_ticks+=1
				if here.x< -164.2 or Time.get_ticks_msec()-started>10000:
					Input.action_release("move_forward")
					moving=false
					done=true
					check(here.x< -164.15 and contact_ticks>2,"physical crossing with W, floor samples "+str(contact_ticks)+" end "+str(here))
					signal_step("crossed")
			if signalled("door") and not m._visit.has("troll_lock") and s._nearest_action(id)=="troll_lock":s._ask_action("troll_lock")
			if m._visit.has("troll_lock") and not signalled("finish"):
				check(m._done.has("I") and m.courage_points()>=375 and m.encounters.columns.size()==3,"guest shares all repairs, boss columns and door")
				signal_step("finish")
			await physics_frame
	print("CH04 NET ",role," errors ",errors)
	# Stop packets before the test removes the entire game scene.
	multiplayer_poll=false
	s.multiplayer.multiplayer_peer.close()
	s.multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
	s.queue_free()
	await process_frame
	await process_frame
	quit(1 if errors else 0)

