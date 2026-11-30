extends SceneTree

class Guest extends CharacterBody3D:
	var jump_pending:=false
	var climb_axis:=0.0
	var direction:=Vector2.ZERO
	var sampled_speed:=0.0
	var grounded:=true
	var peer_id:=1
	var running:=false
	var sneaking:=false

var failures:=0
var stage
var p:=Guest.new()
var friend:=Guest.new()
var normal:=Camera3D.new()

func check(condition:bool,label:String) -> void:
	if not condition:
		printerr("FAIL: ",label)
		failures+=1

func _initialize() -> void:
	run.call_deferred()

func use(action:String,player:Guest=p) -> Dictionary:
	player.global_position=stage._point(action)
	check(stage.nearest_action(player)==action,"real interaction at "+action)
	return stage.interact(player.peer_id,player,action)

func skip_all() -> void:
	var guard:=6
	while stage.cinematic_active() and guard>0:
		stage.interact(1,p,"skip")
		guard-=1
	check(guard>0,"cinematic queue terminates")

func check_return_rope() -> void:
	var saved:Dictionary=stage.snapshot()
	var id:String=stage.STORY.data.rope_lengths.return_rope.keys()[0]
	var row:Dictionary=stage.vines.ropes[id]
	var pivot:Node3D=row.pivot
	var low:=pivot.global_position-Vector3.UP*7.4
	check(is_equal_approx(row.length,3.4) and stage.vines.nearest(low)!=id,"Balin's return rope starts above the lower ledge")
	var zone:Dictionary=stage.STORY.data.actions.return_rope
	friend.global_position=stage.source_to_world(stage._v3(zone.p))
	stage.tick_party(.02,{2:friend})
	check(is_equal_approx(row.length,7.65) and stage.vines.nearest(low)==id,"a guest entering Trigger37 extends the rope far enough for a return climb")
	var mesh:MeshInstance3D=pivot.get_child(0)
	check(is_equal_approx(mesh.mesh.height,row.length),"rope rendering matches new grab range")
	var extended:Dictionary=JSON.parse_string(JSON.stringify(stage.snapshot()))
	stage.restore(saved)
	check(is_equal_approx(row.length,3.4),"a save made before the volume keeps the short rope")
	stage.restore(extended)
	check(is_equal_approx(row.length,7.65) and stage.vines.nearest(low)==id,"a late join or save load restores the extended rope without any quest change")
	stage.restore(saved)

func press_zone(peer:int,who:Node3D,color:int)->Dictionary:
	var id:String=stage._owned_chest(peer)
	if id.is_empty():return {}
	var a:Dictionary=stage._chest_attempts[id]
	for i in 340:
		stage.tick_party(.013,{1:p,2:friend})
		var age:float=stage._clock-float(a.start)*.001
		if stage._clock*1000>=maxf(float(a.get("ready",0)),float(a.last_press)+190) and stage.LockPins.zone(a,int(a.pins),age)==color:
			return stage.operate_lock(peer,who,"press",a.serial,a.revision,-1)
	return {}

func check_chests() -> void:
	var source:Array=stage.STORY.data.pickups.filter(func(row):return row.item=="chest")
	var by_pins:={}
	for chest in source:
		if int(chest.pins)>0:by_pins[int(chest.pins)]=chest
	check(source.size()==5 and by_pins.size()==3 and by_pins[1].seconds==4 and by_pins[2].seconds==8 and by_pins[4].seconds==12,"original chest timers and tumblers")
	var initial:Dictionary=stage.snapshot()
	var chest_id:String=by_pins[4].id
	var first:=use(chest_id,p)
	friend.global_position=p.global_position
	check(first.text.contains("4") and stage._owned_chest(1)==chest_id,"four-pin lock starts with instructions")
	check(not stage.valid_lock_action(1,p,"lock_key"),"a missing skeleton key cannot be spent")
	stage.interact(2,friend,chest_id)
	check(not stage.valid_lock_action(2,friend,"lock_cancel") and stage._owned_chest(2)=="","guest cannot steal another player's lock")
	var first_attempt: Dictionary=stage._chest_attempts[chest_id]
	# Roll the stage that this test needs; a valid native pattern may contain no red.
	for seed_value in 512:
		first_attempt.seed=seed_value
		var red:=false
		for tooth in 6:
			if stage.LockPins.mark(first_attempt,1,tooth)==stage.LockPins.RED:red=true
		if red:break
	check(press_zone(1,p,stage.LockPins.GREEN).lock_outcome=="next","first green mechanism opens")
	check(stage.snapshot().locks[chest_id].pins==1,"remote snapshot contains the next mechanism and elapsed time")
	check(stage.operate_lock(1,p,"press",first_attempt.serial,0,-1).is_empty(),"stale first-stage input is rejected")
	check(press_zone(1,p,stage.LockPins.NEUTRAL).lock_outcome=="miss","grey contact costs clock time")
	var health_before: int=stage.health_for(1)
	check(press_zone(1,p,stage.LockPins.RED).lock_outcome=="failed" and stage.health_for(1)==health_before-1,"red trap closes puzzle and damages only its opener")
	stage.interact(1,p,chest_id)
	p.global_position+=Vector3.RIGHT*10
	stage.tick_party(.1,{1:p,2:friend})
	check(stage._owned_chest(1).is_empty() and stage.interact(1,p,chest_id).is_empty(),"leaving range cancels an attempt and rejects remote input")
	stage.interact(2,friend,chest_id)
	check(stage._owned_chest(2)==chest_id,"a second player may then take the lock")
	stage.interact(2,friend,"lock_cancel")
	check(stage._owned_chest(2).is_empty(),"Escape releases the owner's lock")
	stage.interact(2,friend,chest_id)
	stage.release_member(2)
	check(stage._owned_chest(2).is_empty(),"disconnect releases the reserved chest")
	stage.interact(2,friend,chest_id)
	var locked:Dictionary=stage.snapshot()
	stage.restore(locked)
	check(stage._chest_attempts.is_empty(),"save/reload safely releases interrupted attempts")
	stage.interact(2,friend,chest_id)
	stage.tick_party(12.1,{2:friend})
	check(stage._owned_chest(2).is_empty() and not stage._taken.has(chest_id),"timer expires without awarding loot")
	# Acquire the key through the native pickup at its source position.
	var key:Dictionary=stage.STORY.data.pickups.filter(func(row):return row.item=="Skeleton Key")[0]
	friend.global_position=stage.source_to_world(stage._v3(key.p))
	stage.tick_party(.1,{2:friend})
	friend.global_position=stage._point(chest_id)
	p.global_position=friend.global_position
	stage.interact(2,friend,chest_id)
	check(stage.valid_lock_action(2,friend,"lock_key") and not stage.valid_lock_action(1,p,"lock_key"),"only owner with an inventory key can bypass the lock")
	check(stage._loot["Skeleton Key"]==1,"beginning a lock keeps the key")
	stage.interact(1,p,"lock_key")
	var before:int=stage._loot.get("silver",0)
	stage.interact(2,friend,"lock_key")
	check(stage._loot["Skeleton Key"]==0 and stage._loot.silver==before+int(by_pins[4].amount),"K consumes exactly one key and awards contents once")
	check(stage.interact(1,p,chest_id).is_empty() and stage.interact(2,friend,"lock_key").is_empty(),"completed chest cannot be reopened by another peer")
	stage.restore(initial)
	for chest in source:
		var first_loot:int=stage._loot.get("silver",0)
		use(chest.id,friend)
		for pin in int(chest.pins):
			press_zone(2,friend,stage.LockPins.GREEN)
		check(stage._taken.has(chest.id) and stage._loot.silver==first_loot+int(chest.amount),"all five chests pay exact authored amounts through actual controls")
	check(int(stage._loot.get("Health Potion",0))==1,"the health potion from chest 007 is awarded once")
	stage.restore(initial)

func run() -> void:
	stage=preload("res://campaign/ch02_mission.gd").new()
	stage.position=Vector3(1200,0,0)
	root.add_child(stage)
	root.add_child(p)
	root.add_child(friend)
	friend.peer_id=2
	var visual:Node3D=preload("res://ch01_actors/bilbo.glb").instantiate()
	visual.name="BilboOriginalMesh"
	p.add_child(visual)
	p.add_child(normal)
	normal.make_current()
	p.global_position=stage.spawn_point()
	stage.set_local_player(p)
	await physics_frame
	await physics_frame
	var space=p.get_world_3d().direct_space_state
	var ground=space.intersect_ray(PhysicsRayQueryParameters3D.create(p.global_position+Vector3.UP*2,p.global_position+Vector3.DOWN*4))
	check(not ground.is_empty(),"spawn is supported by original map collision")
	var th:Node3D=stage.cast.actor_by_guid(stage.STORY.data.actions.thorin.id)
	var yaw:=th.rotation.y
	p.global_position=th.global_position+th.global_basis.x
	for i in 24:stage.cast.look_at_party(.1,{1:p})
	check(absf(angle_difference(yaw,th.rotation.y))>1,"Thorin turns toward nearby Bilbo")
	var kili_id:String=stage.STORY.data.actions.kili.id
	var kili:Node3D=stage.cast.actor_by_guid(kili_id)
	yaw=kili.rotation.y
	p.global_position=kili.global_position+kili.global_basis.x
	for i in 24:stage.cast.look_at_party(.1,{1:p})
	check(absf(angle_difference(yaw,kili.rotation.y))<.01 and absf(stage.cast.dwarves[kili_id].gaze.yaw)>.2,"seated Kili turns his head while staying on his mark")
	use("thorin")
	check(stage.cinematic_active() and root.get_camera_3d()==stage.director.camera,"native camera for Thorin")
	check(stage.director._cast.size()==2,"Bilbo and Thorin staged")
	stage.tick_party(1,{1:p})
	stage.director._process(1)
	check(stage.voice.playing and not stage.subtitle.text.is_empty(),"original Russian voice and captions")
	skip_all()
	check(root.get_camera_3d()==normal and visual.visible,"camera restored")
	# Save files may contain peer keys converted to strings by JSON.
	var tether:String=stage.vines.ropes.keys()[0]
	var pivot=stage.vines.ropes[tether].pivot
	p.global_position=pivot.global_position-Vector3.UP*2
	check(stage.interact(1,p,"rope/"+tether).is_empty() and stage.vines.riders.has(1),"grab original rope")
	var first_height:float=stage.vines.riders[1].height
	p.climb_axis=-1
	check(stage.advance_member(1,p,.2) and stage.vines.riders[1].height<first_height,"hanging overrides player physics and climbs")
	var rope_state:Dictionary=JSON.parse_string(JSON.stringify(stage.snapshot()))
	stage.release_member(1)
	stage.restore(rope_state)
	check(stage.vines.riders.has(1) and stage.vines.ropes[tether].owner==1,"load recreates rope owner and rider")
	p.jump_pending=true
	check(stage.advance_member(1,p,.1) and not stage.vines.riders.has(1),"jump releases rope")
	# Original wolf spawn, two players, actual terrain wall and floor rays.
	check(stage.ladders.faces.size()==6,"all four native climb walls and both ladders are present")
	var ladder_id:String=stage.STORY.data.ladders[0].guid
	var ladder:Dictionary=stage.ladders.faces[ladder_id]
	p.global_position=stage.ladders.to_global(ladder.plane*Vector3(0,0,ladder.offset+.1))
	check(stage.nearest_action(p)=="climb/"+ladder_id,"ladder is reachable at its actual incline")
	stage.interact(1,p,"climb/"+ladder_id)
	var ladder_before:=p.global_position
	p.climb_axis=-1
	stage.advance_member(1,p,.25)
	check(p.global_position.y>ladder_before.y+.25 and Vector2(p.global_position.x-ladder_before.x,p.global_position.z-ladder_before.z).length()>.12,"ascend the sloping ladder along its original mesh")
	stage.interact(1,p,"drop_climb")
	var cable:String=stage.STORY.data.zipline.chain
	var chain:Node3D=stage.vines.ropes[cable].pivot
	var chain_start:=chain.position
	p.global_position=chain.global_position-Vector3.UP*2
	stage.interact(1,p,"rope/"+cable)
	stage.vines.advance_carriage(3.6)
	stage.advance_member(1,p,.1)
	check(chain_start.distance_to(chain.position)>4 and p.global_position.distance_to(chain.global_position)<4,"native zipline carries its rider along the 301-frame track")
	stage.release_member(1)
	var wolf:Dictionary=stage.STORY.data.npcs.filter(func(n):return n.name=="Wolf-001")[0]
	var vol:Dictionary=stage.events.SOURCE.data.regions.wolves_mobile
	friend.global_position=stage.source_to_world(stage._v3(vol.p))
	stage.events.advance(.1,{2:friend},"",0.0)
	check(stage.events.wolf_released(wolf.id),"native trigger releases rooted wolves")
	var mark:Node3D=stage.cast.actor_by_guid(wolf.id)
	var home:=mark.global_position
	friend.global_position=home+Vector3.RIGHT*5
	for frame in 6:stage.combat.advance(.11,{2:friend})
	check(home.distance_to(mark.global_position)>.15,"wolf moves across the original terrain toward a guest")
	friend.global_position=mark.global_position
	for frame in 20:stage.combat.advance(.11,{2:friend})
	check(stage.health_for(2)<5 and stage.health_for(1)==5,"enemy telegraphs and hits only the target")
	var hurt_state:Dictionary=JSON.parse_string(JSON.stringify(stage.snapshot()))
	var hp:int=stage.combat.enemies[wolf.id].hp
	stage.interact(2,friend,"swing")
	check(stage.combat.enemies[wolf.id].hp<hp,"staff hits live wolf")
	stage.combat.advance(.52,{2:friend})
	stage.interact(2,friend,"swing")
	check(stage.combat.enemies[wolf.id].hp==0,"wolf defeated by two hits")
	stage.restore(hurt_state)
	check(stage.health_for(2)<5 and stage.combat.enemies[wolf.id].hp==hp and mark.visible,"guest HP and enemy restored from serialized snapshot")
	# Switch while an audio line is active, as in the campaign chapter menu.
	use("kili")
	stage.director._process(2.1)
	check(stage.voice.playing and stage.sound.bed.playing,"dialogue and native ambience are audible before unloading")
	var remount:Dictionary=stage.snapshot()
	root.remove_child(stage)
	check(root.get_camera_3d()==normal and not stage.voice.playing and not stage.sound.bed.playing,"removing active scene stops audio and releases the camera")
	stage.free()
	stage=preload("res://campaign/ch02_mission.gd").new()
	stage.position=Vector3(1200,0,0)
	root.add_child(stage)
	stage.set_local_player(p)
	stage.restore(remount)
	check(root.get_camera_3d()==stage.director.camera and stage.cinematic_active(),"remount resumes the serialized film")
	skip_all()
	use("plant",friend)
	check(stage.interact(1,friend,"plant").is_empty(),"no duplicate plant")
	use("kili")
	skip_all()
	check_return_rope()
	check_chests()
	var waters:Array=stage.STORY.data.water
	var upper:Dictionary=waters.filter(func(v):return v.id=="CA3DDA90_97C3E801")[0]
	var below:Vector3=stage.source_to_world(stage._v3(upper.p)-Vector3.UP*(upper.half[1]-1))
	var before:Dictionary=stage.water_at(below)
	check(before.has("drown") and before.drown,"original drowning water")
	use("lower",friend)
	skip_all()
	var saved:Dictionary=stage.snapshot()
	var changing:String="CA3DDED0_A7C51C01"
	var rope_before:float=stage.vines.ropes[changing].length
	use("raise")
	skip_all()
	check(stage.vines.ropes[changing].length<rope_before-4.9,"the large sluice shortens its two authored vines")
	check(stage.water_at(below).surface-before.surface>8,"large sluice raises water")
	check(stage._moving.size()>0,"source moving platforms")
	stage.restore(saved)
	check(stage.water_at(below).surface==before.surface,"load restores sluice level")
	use("raise")
	skip_all()
	use("camp")
	check(stage.cinematic_active(),"troll sequence starts")
	skip_all()
	var troll:Dictionary=stage.STORY.data.npcs.filter(func(n):return n.name=="Troll_Bert")[0]
	friend.global_position=stage.source_to_world(stage._v3(stage.STORY.data.actions.goal_112.p))
	stage.tick_party(1./60.,{2:friend})
	check(stage.patrol.hostile,"Trigger112 arms all troll senses together")
	var guard:Node3D=stage.cast.actor_by_guid(troll.id)
	friend.global_position=guard.global_position-guard.global_basis.z*2.5
	friend.running=true
	friend.sampled_speed=5.42
	for frame in 45:
		friend.global_position=guard.global_position-guard.global_basis.z*2.5
		stage.tick_party(1./60.,{2:friend})
		if stage.cinematic_active():break
	check(stage.cinematic_active(),"Bert catches a running player")
	var caught:Dictionary=stage.interact(1,p,"skip")
	check(caught.get("respawn",{}).has(2),"detected member returns to the start of the sneak")
	friend.running=false
	friend.sampled_speed=0
	friend.global_position=stage.source_to_world(stage._v3(stage.STORY.data.actions.bert_cam1.p))
	stage.tick_party(.12,{2:friend})
	check(stage._cinema=="NEW Bert Path Switch Cin","Bert changes paths in the original player trigger")
	skip_all()
	var tom_trigger:Dictionary=stage.STORY.data.switches.filter(func(r):return r.goal=="GoTo Yawn")[0]
	friend.sneaking=true
	friend.global_position=stage.source_to_world(stage._v3(stage.STORY.data.actions[tom_trigger.zone].p))
	stage.tick_party(.12,{2:friend})
	check(stage.patrol.states[tom_trigger.who].goal=="GoTo Yawn","Tom reacts to the authored yawn volume")
	use("wallet")
	var ending:Dictionary=stage.tick_party(30,{1:p})
	check(ending.get("finished",false),"wallet cutscene closes mission")
	for q in stage.journal():check(q.status=="completed","all original journal objectives")
	check(stage.journal().size()==8,"8/8 source quests")
	print("CH02: ",stage._objects.size()," world objects, ",stage.cast.inhabitants.size()," actors, ",stage.journal().size(),"/8 quests, ",failures," failures")
	stage.queue_free()
	await process_frame
	# The Vorbis mixer releases playback buffers on wall time, even under --fixed-fps.
	var drained:=Time.get_ticks_msec()+350
	while Time.get_ticks_msec()<drained: await process_frame
	quit(1 if failures else 0)
