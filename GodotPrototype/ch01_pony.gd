extends Node3D
## Riding ponies live on their own course. The native village pack animals keep their placements and animation.
const Pose := preload("res://ch01_pony_pose.gd")
const RIDING_SKIN := preload("res://ch01_actors/pony_riding.res")
const IDS := ["CA3DDC50_04167400","CA3DDD90_041FC001"]
const Course := preload("res://ch01_pony_course.gd")
const TITLE := "Скачки в Ивовой лощине"
const VILLAGE_GATE := Vector3(-13.8,-34.13,-157.8)
const FIELD := Vector3(-380,0,270)
const PONY_SCENE := preload("res://ch01_actors/char_pony_bind.glb")
const NativeMotion := preload("res://ch01_actor_motion.gd")
var signpost:Node3D
var motions:Array = []
const GATES := Course.GATES
const PLACES := Course.PLACES
const WALK := 2.9
const TROT := 5.6
const GALLOP := 8.5
# The pack pony skin is bound off-centre in its original NPCGEOM.
const SKIN_CENTER := Vector3(1.274,0,-.02)
const SEAT_LIFT := 1.82
const GATE_RADIUS := 2.2
var game
var started := false
var best := 0.
var last := 0.
var completed := 0
var village_laps:=0
var village_best:=0.
var horses:Array = []
var stalls:Array = []
var parked:Array = []
var riders := {}  # peer -> pony index
var races := {}   # peer -> starting gate, host time, next ordinal
var results := {} # pony -> previous finish, identified by shared starting clock
var views := {}
var course := Course.new()
var treats := {}       # durable character role -> a real stable apple
var fed := 0
var feed_events := {}  # pony -> start time and hand position
var _fruit := {}
var _muzzles:Array[Marker3D]=[]
var single_pony:=0
var _last_party := -1
var _light_gate := -2
var _leather:BoxMesh

func setup(world:Node3D,chapter:Node)->void:
	game=chapter
	name="HobbitonPonies"
	world.add_child(self)
	position=FIELD
	signpost=Course.make_sign("Ивовая лощина",true)
	world.add_child(signpost)
	signpost.position=VILLAGE_GATE
	_leather=BoxMesh.new()
	_leather.size=Vector3(.022,.024,1.)
	_leather.material=_material(Color("593723"))
	add_child(course);course.setup(world)
	for i in 2:
		var horse:=Node3D.new()
		horse.name="RidingPony%d"%(i+1)
		add_child(horse)
		var visual:=PONY_SCENE.instantiate() as Node3D
		visual.scale=Vector3.ONE*1.5
		horse.add_child(visual)
		var motion:=NativeMotion.new()
		motion.bind(visual)
		motion.play_clip("Graze",true,0.)
		motions.append(motion)
		var body:=StaticBody3D.new()
		body.add_to_group("character_obstacle")
		var shape:=CollisionShape3D.new()
		var capsule:=CapsuleShape3D.new()
		capsule.radius=.6;capsule.height=2.325
		shape.shape=capsule;shape.position.y=capsule.height*.5
		body.add_child(shape);horse.add_child(body)
		horses.append(horse)
		var rig:Skeleton3D=horse.find_children("*","Skeleton3D",true,false)[0]
		var head:=BoneAttachment3D.new();head.bone_name="Bone_Head";rig.add_child(head)
		var muzzle:=Marker3D.new();head.add_child(muzzle)
		muzzle.position=rig.get_bone_global_rest(rig.find_bone("Bone_Head")).affine_inverse()*Vector3(.84,1.35,-1.58)
		_muzzles.append(muzzle)
		horse.find_children("*","StaticBody3D",true,false)[0].position=SKIN_CENTER
		var skin:MeshInstance3D=horse.find_children("*","MeshInstance3D",true,false)[0]
		var coat:=skin.get_active_material(0).duplicate() as StandardMaterial3D
		if coat:
			# The fascia, pale mane and hoof socks share the original coat atlas.
			# Preserve the highlights under the exterior's directional sunlight.
			coat.albedo_color=Color(.88,.88,.88);coat.metallic_specular=.24
			skin.set_surface_override_material(0,coat)
		var stall:={"at":Course.STALLS[stalls.size()],"yaw":PI*.52}
		stalls.append(stall)
		parked.append(stall.duplicate())
	for i in horses.size():_park(i)
	_presence()

func _material(tint:Color, texture:Texture2D=null)->StandardMaterial3D:
	var mat:=StandardMaterial3D.new()
	mat.albedo_color=tint
	mat.albedo_texture=texture
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	mat.roughness=.92
	return mat

func _presence()->void:
	if not game or horses.size()!=2:return
	var count:int=game.players.size()
	if count<2 and riders.size()==1:single_pony=int(riders.values()[0])
	var lone:=single_pony
	var state:int=10*mini(count,2)+lone
	if state==_last_party:return
	_last_party=state
	for i in horses.size():
		var shown:bool=count>=2 or i==lone
		horses[i].visible=shown
		var shape:CollisionShape3D=horses[i].find_children("*","CollisionShape3D",true,false)[0]
		shape.disabled=not shown or i in riders.values()

func _member(peer:int)->String:
	var role:String=game.players[peer].companion
	return role if not role.is_empty() else "bilbo"

func _outdoors(peer:int)->bool:
	return game.players.has(peer) and game.zones.get(peer)==game.OUTDOORS and game.players[peer].controls_enabled and game.get("chapter_id") in [null,"ch01"]

func _on_field(at:Vector3)->bool:
	var near:=to_local(at)
	return absf(near.x)<120. and absf(near.z)<120. and absf(near.y)<52.

func _mount_centre(i:int)->Vector3:
	return horses[i].to_global(SKIN_CENTER)

func nearest(peer:int,limit:float)->String:
	if not _outdoors(peer):return ""
	if riders.has(peer):return "pony_down"
	if game.quests.carrier()==peer or game.delivery.holder==peer or game.ropes.riders.has(peer) or game.climbing.riders.has(peer):return ""
	var feet:Vector3=game.players[peer].global_position
	if feet.distance_to(signpost.global_position)<minf(limit,2.2):return "pony_enter"
	if feet.distance_to(course.to_global(Course.EXIT))<minf(limit,2.1):return "pony_leave"
	if not _on_field(feet):return ""
	_presence()
	var target:=""
	var snack:bool=treats.has(_member(peer))
	if not snack:
		var basket_distance:float=game.players[peer].global_position.distance_to(course.basket.global_position)
		if basket_distance<minf(1.95,limit):
			limit=basket_distance
			target="pony_apple"
	for i in horses.size():
		if not horses[i].visible or i in riders.values() or feed_events.has(i):continue
		var d:float=game.players[peer].global_position.distance_to(_mount_centre(i))
		if d<minf(2.8,limit):limit=d;target=("pony_feed_%d" if snack else "pony_up_%d")%i
	return target

func _line_at(at:Vector3)->int:
	return 0 if at.distance_to(GATES[0])<3.3 else -1

func hint(action:String,peer:int)->String:
	if action=="pony_enter":return "E — пройти на ипподром в Ивовой лощине"
	if action=="pony_leave":return "E — вернуться к рынку Хоббитона"
	if action=="pony_apple":return "E — взять кормовое яблоко из корзины"
	if action.begins_with("pony_feed_"):return "E — угостить пони яблоком"
	if action.begins_with("pony_up_"):return "E — сесть на пони"
	if not riders.has(peer):return ""
	if races.has(peer):
		var r:Dictionary=races[peer]
		if r.has("paused"):return "Заезд ждёт окончания сюжетной сцены."
		var clock:float=game.level_time-float(r.start)
		if clock<0:return "Старт через %d  ·  E — спешиться"%ceili(-clock)
		return "%s · %d/6 · %.1f с  |  Shift — галоп · пробел — прыжок"%[PLACES[int(r.step)%6],r.step,clock]
	if _line_at(to_local(game.players[peer].global_position))>=0:return "Enter — начать заезд · пробел — прыжок · E — спешиться"
	return "WASD — рысь · V — шаг · Shift — галоп · пробел — прыжок · E — спешиться"

func _notice(peer:int,msg:String)->void:
	game._deliver(peer,{"text":msg})

func interact(peer:int,action:String)->void:
	if not multiplayer.is_server() or not _outdoors(peer):return
	if action=="pony_start" and riders.has(peer):
		_start_run(peer,to_local(game.players[peer].global_position))
		return
	if action=="pony_down" and riders.has(peer):
		if not _dismount(peer):_notice(peer,"Подъедьте к свободному месту сбоку от дороги.")
		return
	if action!=nearest(peer,INF):return
	if action in ["pony_enter","pony_leave"]:
		var entering:=action=="pony_enter"
		var lane:float=-.65 if peer==1 else .65
		var destination:Vector3=to_global(Course.ARRIVAL+Vector3.RIGHT*lane) if entering else signpost.global_position+Vector3(lane,.02,1.7)
		game._respawn_at(peer,destination+Vector3.UP*.12)
		if entering:started=true
		_notice(peer,"Ивовая лощина · пони ждут у конюшни, старт у разноцветных вымпелов." if entering else "Хоббитон · рыночная дорога.")
		game._share_story()
		return
	if action=="pony_apple":
		started=true;treats[_member(peer)]=true
		_notice(peer,"Яблоко в руке. Поднесите угощение к свободному пони.")
		game._share_story()
		return
	if action.begins_with("pony_feed_"):
		var slot:=int(action.get_slice("_",2))
		if not treats.erase(_member(peer)):return
		fed+=1
		var hand:Node3D=_fruit.get("hand_%d"%peer)
		var fruit_start:Vector3=hand.global_position if is_instance_valid(hand) else game.players[peer].global_position+Vector3.UP*.9
		var to_hand:Vector3=(fruit_start-_mount_centre(slot)).slide(Vector3.UP)
		if to_hand.length_squared()>.1:
			parked[slot]={"at":to_local(_mount_centre(slot)),"yaw":atan2(-to_hand.x,-to_hand.z)+.26}
			_park(slot)
		feed_events[slot]={"start":game.level_time,"from":to_local(fruit_start)}
		_notice(peer,"Пони взял яблоко с ладони.")
		game._share_story()
		return
	if not action.begins_with("pony_up_"):return
	var i:=int(action.get_slice("_",2))
	var player=game.players[peer]
	if not player.grounded or not player.traversal.mode.is_empty():return
	var landing:=_mount_ground(player,i)
	if landing.is_empty():
		_notice(peer,"Подойдите к пони со свободной стороны.")
		return
	started=true
	riders[peer]=i
	player.global_position=landing.position+Vector3.UP*.08
	player.rotation.y=horses[i].global_rotation.y
	player.velocity=Vector3.ZERO
	player.sampled_speed=0.
	_link_looks()
	_notice(peer,"Пони осёдлан. Стартуйте под гирляндой вымпелов у конюшни.")
	game._share_story()

func _ground(at:Vector3)->Dictionary:
	var probe:=PhysicsRayQueryParameters3D.create(at+Vector3.UP*.48,at-Vector3.UP*1.05,1)
	return get_world_3d().direct_space_state.intersect_ray(probe)

func _mount_ground(p:CharacterBody3D,i:int)->Dictionary:
	# The inn pony grazes against a native fence. Follow the boarding side up
	# to the nearest unobstructed hoof position, keeping the fence solid.
	var cap:=CapsuleShape3D.new();cap.radius=.64;cap.height=3.24
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=p.collision_mask
	q.exclude=[p.get_rid(),horses[i].find_children("*","StaticBody3D",true,false)[0].get_rid()]
	var target:=_mount_centre(i)
	var steps:=maxi(1,ceili(p.global_position.distance_to(target)/.32))
	var best_ground:={}
	for j in steps+1:
		var at:=p.global_position.lerp(target,float(j)/steps)
		var hit:=_ground(at)
		if hit.is_empty() or hit.normal.y<.65:break
		q.transform.origin=hit.position+Vector3.UP*1.73
		if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty() or game.world.is_water_hazard(hit.position+Vector3.UP*.14):break
		best_ground=hit
	return best_ground

func _dismount(peer:int)->bool:
	var p=game.players[peer]
	var i:=int(riders[peer])
	var cap:=CapsuleShape3D.new();cap.radius=.42;cap.height=1.5
	var q:=PhysicsShapeQueryParameters3D.new();q.shape=cap;q.collision_mask=p.collision_mask;q.exclude=[p.get_rid()]
	for local:Vector3 in [Vector3.RIGHT*1.7,Vector3.LEFT*1.7,Vector3.BACK*2.35,Vector3.FORWARD*2.6]:
		var probe:Dictionary=_ground(p.to_global(local))
		if probe.is_empty() or probe.normal.y<.65:continue
		var at:Vector3=probe.position
		q.transform.origin=at+Vector3.UP*.88
		if not get_world_3d().direct_space_state.intersect_shape(q,1).is_empty():continue
		if game.world.is_water_hazard(at+Vector3.UP*.12):continue
		parked[i]={"at":to_local(p.global_position)-Vector3.UP*.1,"yaw":p.rotation.y}
		riders.erase(peer)
		var interrupted:=races.erase(peer)
		p.global_position=at+Vector3.UP*.12
		p.velocity=Vector3.ZERO;p.sampled_speed=0.
		_link_looks()
		if interrupted:_notice(peer,"Заезд прерван. У стартового флажка можно попробовать снова.")
		game._share_story()
		return true
	return false

func release(peer:int)->void:
	if not riders.has(peer):return
	var i:=int(riders[peer])
	parked[i]=stalls[i].duplicate()
	riders.erase(peer)
	races.erase(peer)
	_link_looks()

func _start_run(peer:int,at:Vector3)->void:
	if races.has(peer):return
	var gate:=_line_at(at)
	if gate<0:return
	var start:float=game.level_time+2.
	for other:int in races:
		var common:float=races[other].start
		if common>game.level_time:start=common;break
	races[peer]={"line":gate,"step":1,"start":start,"heat":start,"cleared":false}
	game._share_story()

func _physics_process(_dt:float)->void:
	if races.is_empty() or not multiplayer.is_server():return
	var pause_heat:={}
	for id:int in races:
		if game.cinema_party.side_active(id):pause_heat[races[id].heat]=true
	var changed:=false
	for id:int in races:
		var r:Dictionary=races[id]
		if pause_heat.has(r.heat) and not r.has("paused"):
			r.paused=game.level_time;changed=true
		elif not pause_heat.has(r.heat) and r.has("paused"):
			r.start+=game.level_time-float(r.paused)
			r.erase("paused");changed=true
	if changed:game._share_story()

func advance(peer:int,p:CharacterBody3D,dt:float)->bool:
	if not riders.has(peer):return false
	if not _outdoors(peer) or not _on_field(p.global_position):release(peer);return false
	var jumping:bool=p.jump_pending and p.grounded and (not races.has(peer) or (not races[peer].has("paused") and game.level_time>=float(races[peer].start)))
	p.jump_pending=false
	var desired:=Vector3(p.direction.x,0,p.direction.y)
	var gait:=GALLOP if p.sneaking or p.vault_ready else TROT if p.running else WALK
	var target_speed:float=gait*minf(1.,desired.length())
	if races.has(peer) and (races[peer].has("paused") or game.level_time<float(races[peer].start)):target_speed=0.
	if desired.length_squared()>.01:
		var look:=atan2(-desired.x,-desired.z)
		p.rotation.y=rotate_toward(p.rotation.y,look,dt*3.7)
		target_speed*=maxf(.12,cos(angle_difference(p.rotation.y,look)))
	var speed:=move_toward(Vector2(p.velocity.x,p.velocity.z).length(),target_speed,dt*(7.2 if target_speed>.05 else 15.))
	var travel:Vector3=-p.global_basis.z*speed
	if p.grounded and not jumping:
		var footprint:=_ground(p.global_position+travel.normalized()*(speed*dt+.24))
		if footprint.is_empty() or footprint.normal.y<.58 or game.world.is_water_hazard(footprint.position+Vector3.UP*.14):travel=Vector3.ZERO
	var vertical:float=7.25 if jumping else p.velocity.y-20.*dt
	p.velocity=Vector3(travel.x,vertical,travel.z)
	var old:=p.global_position
	p.move_and_slide()
	if not jumping and p.velocity.y<=0 and p.grounded:p.apply_floor_snap()
	p.sampled_speed=(p.global_position-old).slide(Vector3.UP).length()/maxf(.001,dt)
	p.grounded=p.is_on_floor()
	if races.has(peer) and not races[peer].has("paused") and game.level_time>=float(races[peer].start):
		var race:Dictionary=races[peer]
		var next:Vector3=GATES[(int(race.line)+int(race.step))%GATES.size()]
		var index:=int(race.step)%GATES.size()
		if index in Course.RAILS and (not p.grounded or jumping) and course.cleared(index,to_local(old),to_local(p.global_position)):race.cleared=true
		if to_local(p.global_position).distance_to(next)<GATE_RADIUS and (index not in Course.RAILS or race.cleared):
			if int(race.step)==GATES.size():
				last=game.level_time-float(race.start)
				best=last if best<=0 else minf(best,last)
				completed+=1;races.erase(peer)
				var i:=int(riders[peer])
				results[i]={"heat":race.heat,"seconds":last}
				var other:Dictionary=results.get(1-i,{})
				if other.get("heat",-1.)==race.heat:
					var gap:=absf(last-float(other.seconds))
					for id:int in riders:
						var ahead:bool=(id==peer)==(last<float(other.seconds))
						var place:="Ничья" if gap<.02 else "Первое место" if ahead else "Второе место"
						_notice(id,"%s! Разница %.2f с. Лучший круг %.2f с."%[place,gap,best])
				else:_notice(peer,"Финиш! %.2f с. Лучшее время %.2f с."%[last,best])
			else:race.step+=1;race.cleared=false
			game._share_story()
	return true

func _park(i:int)->void:
	var h:Node3D=horses[i]
	h.global_rotation.y=parked[i].yaw
	h.global_position=to_global(parked[i].at)-h.global_basis*SKIN_CENTER

func _collision(peer:int, i:int, mounted:bool)->void:
	var original:CollisionShape3D=horses[i].find_children("*","CollisionShape3D",true,false)[0]
	original.disabled=mounted
	if not game.players.has(peer):return
	var p=game.players[peer]
	var collider:CollisionShape3D=p.find_children("*","CollisionShape3D",false,false)[0]
	var capsule:=collider.shape as CapsuleShape3D
	capsule.radius=.64 if mounted else .42
	capsule.height=3.24 if mounted else 1.5
	collider.position.y=capsule.height*.5+.10

func _make_reins(rig:Skeleton3D,seat:Skeleton3D)->Array:
	var bridles:=[]
	for side:String in ["L","R"]:
		var bit:=BoneAttachment3D.new();bit.bone_name="Bone_Head";rig.add_child(bit)
		var tip:=Marker3D.new();bit.add_child(tip)
		var x:=.65 if side=="L" else 1.04
		tip.position=rig.get_bone_global_rest(rig.find_bone("Bone_Head")).affine_inverse()*Vector3(x,1.38,-1.50)
		var grip:=BoneAttachment3D.new();grip.bone_name="Bilbo_Bone_Arm_Wrist_"+side;seat.add_child(grip)
		var straps:=[]
		for j in 2:
			var strap:=MeshInstance3D.new();strap.mesh=_leather;strap.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(strap)
			straps.append(strap)
		bridles.append({"bit":bit,"tip":tip,"grip":grip,"straps":straps})
	return bridles

func _reins(bridles:Array)->void:
	for pair:Dictionary in bridles:
		var a:Vector3=pair.grip.global_position
		var b:Vector3=pair.tip.global_position
		if a.distance_squared_to(b)>25.:continue
		var mid:=a.lerp(b,.51)-Vector3.UP*.09
		for j in 2:
			var start:=a if j==0 else mid
			var end:=mid if j==0 else b
			if start.distance_squared_to(end)<.0001:continue
			var strap:Node3D=pair.straps[j]
			strap.look_at_from_position(start.lerp(end,.5),end)
			strap.scale=Vector3(1,1,start.distance_to(end))

func _link_looks()->void:
	for peer:int in views.keys():
		if riders.has(peer) and game.players.get(peer)==views[peer].get("body"):continue
		var v:Dictionary=views[peer]
		for modifier in [v.horse_pose,v.sit]:
			if is_instance_valid(modifier):modifier.active=false;modifier.queue_free()
		for pair:Dictionary in v.reins:
			for node in [pair.bit,pair.grip]+pair.straps:
				if is_instance_valid(node):node.queue_free()
		if is_instance_valid(v.body):
			var skin:Node3D=v.body.get_node("BilboOriginalMesh")
			skin.position=v.skin_pos
			if is_instance_valid(v.body._pivot):v.body._pivot.position.y=v.pivot
			v.body._camera_aim_height=v.aim
			v.body._travel_camera.z=v.travel_aim
		v.mesh.mesh=v.native_mesh
		v.mesh.set_surface_override_material(0,v.native_override)
		_collision(peer,v.i,false)
		_park(v.i)
		motions[v.i].play_clip("Graze",true)
		views.erase(peer)
	for peer:int in riders:
		if views.has(peer) or not game.players.has(peer):continue
		var i:=int(riders[peer])
		var body:Node3D=game.players[peer]
		var h:Node3D=horses[i]
		var rig:Skeleton3D=h.find_children("*","Skeleton3D",true,false)[0]
		var mesh:MeshInstance3D=h.find_children("*","MeshInstance3D",true,false)[0]
		var original:=mesh.mesh
		var original_override:=mesh.get_surface_override_material(0)
		var native_material:=mesh.get_active_material(0)
		mesh.mesh=RIDING_SKIN
		mesh.set_surface_override_material(0,native_material)
		var player:AnimationPlayer=h.find_children("*","AnimationPlayer",true,false)[0]
		player.stop();rig.reset_bone_poses()
		var hm:=Pose.new()
		rig.add_child(hm)
		var skin:=body.get_node("BilboOriginalMesh") as Node3D
		var sit:=Pose.new();sit.horse=false;sit.rider=body
		var seat:Skeleton3D=skin.find_children("*","Skeleton3D",true,false)[0]
		seat.add_child(sit)
		var v:={"body":body,"i":i,"mesh":mesh,"native_mesh":original,"native_override":original_override,"horse_pose":hm,"sit":sit,"skin_pos":skin.position,"phase":0.,"last":body.global_position,"pivot":0.,"aim":body._camera_aim_height,"travel_aim":body._travel_camera.z}
		if is_instance_valid(body._pivot):
			v.pivot=body._pivot.position.y
			body._pivot.position.y+=1.15
			body._camera_aim_height+=1.15
			body._travel_camera.z+=1.15
		v.reins=_make_reins(rig,seat)
		views[peer]=v
		_collision(peer,i,true)
	for i in horses.size():
		if i not in riders.values():_park(i)
	_last_party=-1;_presence()

func _process(_dt:float)->void:
	var local_player=game.players.get(multiplayer.get_unique_id())
	visible=is_instance_valid(local_player) and _on_field(local_player.global_position)
	if visible:course.downs.dress()
	_presence()
	if not feed_events.is_empty() or not treats.is_empty() or not _fruit.is_empty():_apples()
	if riders.size()!=views.size():_link_looks()
	for peer:int in views:
		var v:Dictionary=views[peer]
		if not is_instance_valid(v.body):continue
		var body:Node3D=v.body
		var h:Node3D=horses[v.i]
		h.global_rotation.y=body.global_rotation.y
		h.global_position=body.global_position-h.global_basis*SKIN_CENTER-Vector3.UP*.10
		var step:=minf(.45,body.global_position.distance_to(v.last))
		v.phase=fmod(float(v.phase)+step*TAU/3.35,TAU)
		v.last=body.global_position
		for pose in [v.horse_pose,v.sit]:
			pose.speed=body.sampled_speed;pose.stride=v.phase
			pose.in_air=move_toward(pose.in_air,0. if body.grounded else 1.,_dt*8.)
		var skin:=body.get_node("BilboOriginalMesh") as Node3D
		skin.position=v.skin_pos+Vector3(0,SEAT_LIFT+.045*sin(2.*v.phase)*clampf(body.sampled_speed/4.,0.,1.),.28)
		_reins(v.reins)
	var local:=multiplayer.get_unique_id()
	var gate:=-1
	if races.has(local):gate=(int(races[local].line)+int(races[local].step))%GATES.size()
	if gate!=_light_gate:
		_light_gate=gate
		course.mark(gate)

func _apples()->void:
	var visible_apples:={}
	for id:int in game.players:
		if not treats.has(_member(id)):continue
		var key:="hand_%d"%id
		visible_apples[key]=true
		if not _fruit.has(key):
			var skin:Node3D=game.players[id].get_node("BilboOriginalMesh")
			var rig:Skeleton3D=skin.find_children("*","Skeleton3D",true,false)[0]
			var hand:=BoneAttachment3D.new();hand.bone_name="Bilbo_Bone_Arm_Wrist_L";rig.add_child(hand)
			var snack:MeshInstance3D=game.world.create_visual("inst_htown_apple.rgeom");hand.add_child(snack)
			snack.scale=Vector3.ONE*.46
			_fruit[key]=hand
	for i:int in feed_events.keys():
		var e:Dictionary=feed_events[i]
		var age:float=game.level_time-float(e.start)
		if age>2.3:
			if multiplayer.is_server():feed_events.erase(i);game._share_story()
			continue
		var key:="feed_%d"%i
		visible_apples[key]=true
		if not _fruit.has(key):
			motions[i].play_clip("GrazePullHead",false)
			var snack:MeshInstance3D=game.world.create_visual("inst_htown_apple.rgeom")
			add_child(snack);_fruit[key]=snack
		var muzzle:Vector3=to_local(_muzzles[i].global_position)
		var u:=smoothstep(0.,.76,age)
		_fruit[key].position=(e["from"] as Vector3).lerp(muzzle,u)+Vector3.UP*.18*sin(u*PI)
		_fruit[key].scale=Vector3.ONE*.48*(1.-smoothstep(.72,1.10,age))
	for key:String in _fruit.keys():
		if visible_apples.has(key):continue
		if is_instance_valid(_fruit[key]):_fruit[key].queue_free()
		_fruit.erase(key)
		if key.begins_with("feed_"):motions[int(key.get_slice("_",1))].play_clip("Graze",true)

func journal()->Array:
	if not started:return []
	var note:="Указатель у рынка ведёт в Ивовую лощину. В конюшне ждёт верховой пони, для напарника выводят второго. Возьмите кормовое яблоко из корзины или садитесь в седло. У входного створа нажмите Enter. Скачите через шесть створов по порядку и перепрыгните обе поперечные жерди. Для галопа удерживайте Shift, для шага — V."
	if fed>0:note+=" Яблок скормлено: %d."%fed
	if village_laps>0:note+=" Архив прежней трассы: %d финишей, лучший круг %.2f с."%[village_laps,village_best]
	if completed>0:note+=" Финишей %d. Последний круг %.2f с, рекорд %.2f с."%[completed,last,best]
	return [{"id":"shire_pony_lap","title":TITLE,"description":note,"status":"completed" if completed>0 else "active"}]

func snapshot(live:=true)->Dictionary:
	var berths:=parked.duplicate(true)
	if not live:
		for i:int in riders.values():berths[i]=stalls[i].duplicate()
	var data:={"course":3,"single":single_pony,"old_laps":village_laps,"old_best":village_best,"treats":treats.duplicate(),"fed":fed,"started":started,"completed":completed,"best":best,"last":last,"parked":berths}
	if live:data.merge({"riders":riders.duplicate(),"races":races.duplicate(true),"results":results.duplicate(true),"feeding":feed_events.duplicate(true)})
	return data

func restore(data:Dictionary)->void:
	started=data.get("started",false);completed=data.get("completed",0)
	best=data.get("best",0.);last=data.get("last",0.)
	single_pony=clampi(int(data.get("single",0)),0,1)
	treats=data.get("treats",{}).duplicate();fed=data.get("fed",0);feed_events=data.get("feeding",{}).duplicate(true)
	parked=(data.get("parked",stalls) if data.get("course",0)==3 else stalls).duplicate(true)
	if parked.size()!=IDS.size():parked=stalls.duplicate(true)
	riders=data.get("riders",{}).duplicate() if int(data.get("course",0))==3 else {}
	races=data.get("races",{}).duplicate(true) if data.get("course",0)==3 else {}
	village_laps=data.get("old_laps",0);village_best=data.get("old_best",0.)
	if int(data.get("course",0))!=3:
		village_laps+=completed
		if best>0. and (village_best<=0. or best<village_best):village_best=best
		best=0.;last=0.;completed=0
	results=data.get("results",{}).duplicate(true) if int(data.get("course",0))==3 else {}
	_link_looks()
