extends Node3D

const Meadow := preload("res://ch01_golf_meadow.gd")
const Flight := preload("res://ch01_golf_ball.gd")
const Swing := preload("res://ch01_golf_swing.gd")
const TITLE := "Гольф в Зеленополье"
const GATE := Vector3(24.6,-3.6,21.2)
const FIELD := Vector3(241,-4,81)
const BALL_RADIUS := Flight.RADIUS
const MEDAL := "GOLF_MEDAL"
var game
var meadow:=Meadow.new()
var signpost:=Node3D.new()
var ball:=MeshInstance3D.new()
var guide:MultiMeshInstance3D
var hole:=-1
var strokes:=0
var best:=0
var holder:=0
var charging_at:=0.
var shot_at:=-1.
var lie:=Vector3.ZERO
var destination:=Vector3.ZERO
var travel_time:=1.
var in_cup:=false
var club:=0
var aim_yaw:=0.
var turn:=0
var turn_at:=0.
var foot_side:=1.
var stance_gap:=.64
var shot:Dictionary={}
var flight:=Flight.new()
var poses:Dictionary={}
var arc:=Flight.new()
var guide_tick:=0.
var heard:=-1.
var gauge:Control
var local_address:=false
var previous_orbit:=Vector2.ZERO

func setup(world:Node3D,chapter:Node)->void:
	game=chapter
	name="GreenfieldsGolf"
	world.add_child(self)
	add_child(signpost);signpost.position=GATE
	add_child(meadow);meadow.position=FIELD;meadow.hide()
	meadow.signpost(signpost,Vector3.ZERO,true)
	var sphere:=SphereMesh.new()
	sphere.radius=BALL_RADIUS;sphere.height=BALL_RADIUS*2.;sphere.radial_segments=20;sphere.rings=10
	var ivory:=StandardMaterial3D.new();ivory.albedo_color=Color("fff2cc");ivory.roughness=.48
	sphere.material=ivory;ball.mesh=sphere;meadow.add_child(ball)
	guide=MultiMeshInstance3D.new()
	var dot:=SphereMesh.new();dot.radius=.044;dot.height=.088;dot.radial_segments=8;dot.rings=4
	var brass:=StandardMaterial3D.new();brass.albedo_color=Color("ffe1a1");brass.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;dot.material=brass
	guide.multimesh=MultiMesh.new();guide.multimesh.transform_format=MultiMesh.TRANSFORM_3D;guide.multimesh.mesh=dot;guide.multimesh.instance_count=18
	guide.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;meadow.add_child(guide)
	_draw_ball();_ground_gate.call_deferred()

func _ground_gate()->void:
	if not is_inside_tree():return
	await get_tree().physics_frame
	var center:=to_global(GATE)
	var ray:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*1.5,center-Vector3.UP*2.5,1)
	var hit:=get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty() and hit.normal.y>.65:signpost.global_position=hit.position

func _feet(peer:int)->Vector3:return meadow.to_local(game.players[peer].global_position)
func _here(peer:int)->bool:
	return game.players.has(peer) and game.zones.get(peer)==game.OUTDOORS and _feet(peer).length_squared()<42.*42.
func controls_locked(peer:int)->bool:
	return peer!=0 and (holder==peer or (int(shot.get("peer",0))==peer and shot_at>=0. and game.level_time<shot_at+Swing.END-Swing.CONTACT))
func nearest(peer:int,limit:float)->String:
	var body=game.players.get(peer)
	if not body or not body.controls_enabled or game.zones.get(peer)!=game.OUTDOORS:return ""
	if game.delivery.holder==peer or game.pony.riders.has(peer):return ""
	if holder==peer:return "golf_hit"
	if body.global_position.distance_to(signpost.global_position)<minf(limit,2.1):return "golf_enter"
	var feet:=_feet(peer)
	if feet.distance_to(meadow.ground(Meadow.EXIT))<minf(limit,2.2):return "golf_leave"
	var at:Vector3=Meadow.TEES[0] if hole<0 else lie
	if feet.distance_to(meadow.ground(at))>=minf(limit,2.15):return ""
	if hole<0:return "golf_begin"
	if shot_at>=0. or holder!=0:return "golf_wait"
	return "golf_address"
func field_hint(peer:int)->String:
	if not _here(peer):return ""
	if hole<0:return "Зеленополье · первый мяч у флажка I · три лунки"
	if holder==peer:return hint("golf_hit")
	var metres:=roundi(_feet(peer).distance_to(lie))
	return "Лунка %d из 3 · до мяча %d м · ударов %d"%( [hole+1,metres,strokes] )
func hint(action:String)->String:
	match action:
		"golf_enter":return "E — пройти на поле Зеленополья"
		"golf_leave":return "E — через калитку в Хоббитон"
		"golf_begin":return "E — начать партию на три лунки"
		"golf_wait":return "Мяч в игре" if shot_at>=0 else "Спутник готовит удар"
		"golf_hit":return "%s · A/D — прицел · 1–3 — клюшка · E/ЛКМ — удар · Esc — отойти"%Flight.LABELS[club]
	return "Лунка %d · E — встать к мячу"%[hole+1]

func power(at:float=-1.)->float:
	var time:float=game.level_time if at<0. else at
	return .05+.95*absf(sin(maxf(0.,time-charging_at)*1.05))
func bearing(_peer:int)->Vector3:
	var yaw:float=aim_yaw+turn*.78*maxf(0.,game.level_time-turn_at)
	return Vector3(sin(yaw),0,cos(yaw))
func _set_turn(axis:int):
	var d:=bearing(holder)
	aim_yaw=atan2(d.x,d.z);turn=axis;turn_at=game.level_time
func _side(d:Vector3)->Vector3:return Vector3(-d.z,0,d.x)*foot_side

func _input(event:InputEvent)->void:
	if not game or not is_inside_tree() or holder==0 or holder!=multiplayer.get_unique_id():return
	var body=game.players.get(holder)
	if not body or body.menu_open:return
	var action:=""
	if event is InputEventKey and not event.echo:
		var key:Key=event.physical_keycode if event.physical_keycode!=0 else event.keycode
		if event.pressed and key in [KEY_Q,KEY_TAB,KEY_H,KEY_J,KEY_F2]:
			game._ask_action("golf_cancel")
			return
		if key in [KEY_A,KEY_LEFT,KEY_D,KEY_RIGHT]:
			var axis:=int(key in [KEY_D,KEY_RIGHT])*2-1
			action="golf_left" if axis<0 else "golf_right"
			if not event.pressed:action="golf_steady"
		elif event.pressed:
			match key:
				KEY_1,KEY_2,KEY_3:action="golf_club_%d"%(key-KEY_1)
				KEY_ESCAPE:action="golf_cancel"
				KEY_E,KEY_ENTER,KEY_SPACE:action="golf_strike_%d"%roundi(game.level_time*1000.)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT:action="golf_strike_%d"%roundi(game.level_time*1000.)
			MOUSE_BUTTON_RIGHT:action="golf_cancel"
			MOUSE_BUTTON_WHEEL_UP:action="golf_club_%d"%posmod(club-1,3)
			MOUSE_BUTTON_WHEEL_DOWN:action="golf_club_%d"%posmod(club+1,3)
	if not action.is_empty():
		get_viewport().set_input_as_handled();game._ask_action(action)

func interact(peer:int,action:String)->void:
	if not multiplayer.is_server():return
	if holder==peer and holder!=0 and game.players.has(peer) and _here(peer):
		if action.begins_with("golf_club_"):
			var choice:=action.trim_prefix("golf_club_")
			if choice not in ["0","1","2"]:return
			club=choice.to_int()
		elif action in ["golf_left","golf_right","golf_steady"]:
			_set_turn(-1 if action=="golf_left" else 1 if action=="golf_right" else 0)
		elif action=="golf_cancel":holder=0;turn=0
		elif action=="golf_hit" or action.begins_with("golf_strike_"):
			var at:float=game.level_time
			if action!="golf_hit":
				var stamp:=action.trim_prefix("golf_strike_")
				if not stamp.is_valid_int():return
				at=clampf(stamp.to_int()*.001,game.level_time-.28,game.level_time+.02)
			_hit(peer,at)
		else:return
	else:
		if action!=nearest(peer,INF):return
		match action:
			"golf_enter":
				_prepare_field()
				game._respawn_at(peer,meadow.to_global(meadow.ground(Meadow.TEES[0]+Vector3.BACK*1.8))+Vector3.UP*.05)
				game._deliver(peer,{"text":"Первый мяч у двух светлых колышков. Обратный путь обозначен круглой зелёной дверью."})
			"golf_leave":_leave(peer)
			"golf_begin":strokes=0;_tee_off(0)
			"golf_address":
				var aim:=lie.direction_to(Meadow.CUPS[hole]);aim_yaw=atan2(aim.x,aim.z);turn=0;turn_at=game.level_time
				club=2 if lie.distance_to(Meadow.CUPS[hole])<5.8 else 0
				foot_side=1.;stance_gap=.64
				if not _stance_clear(peer,aim):foot_side=-1.
				if not _stance_clear(peer,aim):stance_gap=.97
				if not _stance_clear(peer,aim):foot_side=1.
				if not _stance_clear(peer,aim):game._deliver(peer,{"text":"Нужно место с одной стороны мяча. Попросите спутника отойти на шаг."});return
				holder=peer;charging_at=game.level_time
				_align(peer,aim)
			_:return
	_draw_ball();game._share_story()

func _leave(peer:int):
	game._respawn_at(peer,signpost.global_position+Vector3(.68,.20,.22))
func _stance_clear(peer:int,dir:Vector3)->bool:
	var mark:=lie+_side(dir)*stance_gap
	for id:int in game.players:
		if id!=peer and _here(id) and (_feet(id)-mark).slide(Vector3.UP).length()<.83:return false
	return true
func _align(peer:int,dir:Vector3):
	var p=game.players[peer];var side:=_side(dir)
	var mark:=meadow.ground(lie+side*stance_gap)+Vector3.UP*.06
	p.global_position=meadow.to_global(mark);p.velocity=Vector3.ZERO
	p.rotation.y=atan2(side.x,side.z)
func _hit(peer:int,at:float):
	var aim:=bearing(peer)
	shot={"peer":peer,"aim":aim,"power":power(at),"club":club,"side":foot_side,"stance":stance_gap}
	flight.launch(meadow,lie,aim,club,shot.power,Meadow.CUPS[hole])
	destination=flight.stopped;in_cup=flight.pocket;travel_time=flight.duration
	shot_at=game.level_time+Swing.CONTACT;holder=0;turn=0;strokes+=1
func _tee_off(index:int):
	hole=index;lie=Meadow.TEES[index];destination=lie;holder=0;shot_at=-1.;in_cup=false;turn=0;shot={}
func _finish_shot():
	var penalty:=not shot.is_empty() and flight.outside
	shot_at=-1.;lie=destination;shot={}
	if penalty:strokes+=1;_announce("За изгородью. Штрафной удар, мяч возвращён на прежнее место.")
	elif in_cup:
		if hole+1<Meadow.CUPS.size():
			_tee_off(hole+1);_announce("В лунке! Следующая площадка — %s."%["II","III"][hole-1])
		else:
			best=strokes if best==0 else mini(best,strokes);hole=-1;in_cup=false
			var first:bool=game.quests.item_count(MEDAL)==0
			if first:game.quests._give(MEDAL,1)
			_announce("Три лунки за %d уд. · рекорд %d%s"%[strokes,best," · медаль Зеленополья" if first else ""])
	game._share_story()
func _announce(message:String):
	for peer:int in game.players:
		if _here(peer):game._deliver(peer,{"text":message})

func _physics_process(_dt:float):
	if not game or not multiplayer.is_server():return
	if holder!=0:
		if not _here(holder) or not game.players[holder].controls_enabled or _feet(holder).distance_to(lie)>2.5:
			holder=0;turn=0;game._share_story()
		else:
			var d:=bearing(holder)
			if turn!=0 and not _stance_clear(holder,d):_set_turn(0);game._share_story()
			_align(holder,d)
	if shot_at>=0. and game.level_time>=shot_at+maxf(travel_time,Swing.END-Swing.CONTACT):_finish_shot()
	for peer:int in game.players:
		if not _here(peer):continue
		var feet:=_feet(peer)
		if feet.y< -3. or meadow.past_wicket(feet):
			_leave(peer);game._share_story()
func _process(delta:float):
	if not game:return
	var id:=multiplayer.get_unique_id()
	meadow.visible=_here(id)
	if meadow.world==null:
		for peer:int in game.players:
			var p:Node3D=game.players[peer]
			if _here(peer) or p.global_position.distance_squared_to(signpost.global_position)<49.:
				_prepare_field();break
	if meadow.visible:
		guide_tick-=delta;_draw_ball()
	_update_pose()
	_local_view(id)
func _local_view(id:int):
	var golfer:bool=holder==id and meadow.visible and game.players.has(id)
	var p=game.players.get(id)
	if golfer:
		if not gauge and game.hud and game.hud.meters:
			gauge=preload("res://ch01_golf_gauge.gd").new();game.hud.meters.add_child(gauge)
			gauge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if gauge:
			gauge.visible=p.controls_enabled and not p.menu_open;gauge.power=power();gauge.queue_redraw()
		if not local_address:
			previous_orbit=Vector2(p._camera_yaw,p._camera_pitch)
		if not local_address or turn!=0:
			var aim:=bearing(id)
			p.align_follow_camera(atan2(-aim.x,-aim.z)-.14*foot_side)
			p._camera_pitch=-.16
	elif local_address:
		if gauge:gauge.hide()
		if p and shot.is_empty():
			p._camera_yaw=previous_orbit.x;p._camera_pitch=previous_orbit.y;p._sync_camera_pivot()
	local_address=golfer
func _prepare_field():
	if meadow.world==null:meadow.build(get_parent())

func _update_pose():
	var id:=holder
	if not shot.is_empty() and shot_at>=0. and game.level_time<=shot_at+Swing.END-Swing.CONTACT:id=int(shot.peer)
	if not meadow.visible:id=0
	for peer:int in poses.keys():
		var old:Swing=poses[peer]
		if peer==id and is_instance_valid(old) and is_instance_valid(old.actor):continue
		if is_instance_valid(old):old.hide();old.active=false;old.queue_free()
		poses.erase(peer)
		if game.actor_motion.has(peer):
			var original_grip=game.actor_motion[peer]._grip
			if is_instance_valid(original_grip):original_grip.show()
			game._equip_member(peer)
	if id==0 or not game.players.has(id) or not game.actor_motion.has(id):return
	var p:Node3D=game.players[id]
	var swing:Swing=poses.get(id)
	if not swing:
		var rig:Skeleton3D=game.actor_motion[id].skeleton
		if not rig:return
		game.actor_motion[id].unequip_staff()
		swing=Swing.new();swing.actor=p;rig.add_child(swing);poses[id]=swing
	swing.ball=meadow.to_global(meadow.ground(lie)+Vector3.UP*BALL_RADIUS)
	swing.direction=bearing(id) if holder!=0 else Vector3(shot.aim)
	swing.outward=Vector3(-swing.direction.z,0,swing.direction.x)*(foot_side if holder!=0 else float(shot.side))
	swing.kind=club if holder!=0 else int(shot.club)
	swing.power=power() if holder!=0 else float(shot.power)
	swing.elapsed=-1. if holder!=0 else game.level_time-shot_at+Swing.CONTACT
	var grip=game.actor_motion[id]._grip
	if is_instance_valid(grip):grip.hide()
func _draw_ball():
	if not ball.mesh or not guide:return
	guide.hide()
	for i in meadow.flags.size():meadow.flags[i].get_child(2).visible=(i==maxi(hole,0))
	if hole<0:
		ball.position=meadow.ground(Meadow.TEES[0])+Vector3.UP*BALL_RADIUS;return
	ball.position=meadow.ground(lie)+Vector3.UP*BALL_RADIUS
	if shot_at>=0.:
		if not shot.is_empty():
			ball.position=flight.at(maxf(0.,game.level_time-shot_at))
			if game.level_time>=shot_at and game.level_time<shot_at+.20 and heard!=shot_at:
				heard=shot_at
				if meadow.visible:meadow.tap(ball.position,shot.club)
		else:
			# A stroke saved by the earlier release has a destination but no launch data.
			var t:=clampf((game.level_time-shot_at)/travel_time,0.,1.)
			ball.position=meadow.ground(lie.lerp(destination,t))+Vector3.UP*(BALL_RADIUS+sin(t*PI)*lie.distance_to(destination)*.10)
	if holder!=0 and game.players.has(holder):
		guide.show()
		if guide_tick<=0.:
			guide_tick=.06
			arc.launch(meadow,lie,bearing(holder),club,power(),Meadow.CUPS[hole])
			for i in guide.multimesh.instance_count:
				var t:=minf(.79,arc.duration)*float(i+1)/guide.multimesh.instance_count
				guide.multimesh.set_instance_transform(i,Transform3D(Basis.IDENTITY,arc.at(t)))

func journal()->Array:
	if hole<0 and best==0:return []
	var result:="Лучший результат — %d ударов."%best if hole<0 else "Лунка %d из 3, ударов %d."%[hole+1,strokes]
	return [{"id":"greenfields_golf","title":TITLE,"status":"done" if hole<0 else "active","description":"У мяча нажмите E. A/D поворачивают прицел, 1 — драйвер, 2 — ведж, 3 — паттер. Нажмите E или ЛКМ в момент нужной силы. Напарники могут играть следующим ударом. "+result}]
func snapshot(live:=true)->Dictionary:
	return {"hole":hole,"strokes":strokes,"best":best,"holder":holder if live else 0,"charging_at":charging_at,"shot_at":shot_at,"lie":lie,"destination":destination,"travel_time":travel_time,"in_cup":in_cup,"shot":shot.duplicate(),"club":club,"yaw":aim_yaw,"turn":turn if live else 0,"turn_at":turn_at,"side":foot_side,"stance":stance_gap}
func restore(data:Dictionary):
	var old_time:=shot_at;var old_lie:=lie;var before:=shot
	hole=clampi(int(data.get("hole",-1)),-1,2);strokes=data.get("strokes",0);best=data.get("best",0)
	holder=data.get("holder",0);charging_at=data.get("charging_at",0.);shot_at=data.get("shot_at",-1.)
	lie=data.get("lie",Meadow.TEES[0]);destination=data.get("destination",lie);travel_time=maxf(.01,data.get("travel_time",1.));in_cup=data.get("in_cup",false)
	shot=data.get("shot",{}).duplicate();club=clampi(data.get("club",0),0,2);aim_yaw=data.get("yaw",0.);turn=data.get("turn",0);turn_at=data.get("turn_at",game.level_time);foot_side=data.get("side",1.);stance_gap=data.get("stance",.64)
	if hole>=0 and shot_at>=0. and not shot.is_empty() and (before!=shot or old_time!=shot_at or old_lie!=lie or flight.points.is_empty()):
		flight.launch(meadow,lie,shot.aim,int(shot.club),float(shot.power),Meadow.CUPS[hole])
	_draw_ball()
