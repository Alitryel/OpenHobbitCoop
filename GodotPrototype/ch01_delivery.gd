extends Node3D
## The host owns the cask, transfer, winch contact, checkpoints and clean records.
enum { READY, MARKET, ROLLING, LOOSE, TO_INN, AT_DOOR, FINISHED }
const DEPOT := Vector3(-7.1,-34.38,-149.1)
const LOAD_POINT := Vector3(-22.6,-34.48,-151.3)
const LINE_POINT := LOAD_POINT + Vector3(0.0,0.0,1.10)
const STOP_POINT := Vector3(-32.4,-34.48,-151.3)
const BRAKE_POINT := Vector3(-32.4,-34.40,-153.0)
const DOOR := Vector3(-49.05,-34.0,-151.22)
const TITLE := "Бочонок для «Зелёного дракона»"
const RIG := preload("res://ch01_delivery/rig.gd")

var rig := RIG.new()
var mode := READY
var holder := 0
var roller := 0
var brake := 0
var line_holder := 0
var offer := 0
var completed := 0
var best := 0.0
var last := 0.0
var mishaps := 0
var last_clean := false
var released_by := 0
var safe := DEPOT
var elapsed := 0.0
var _offer_until := 0.0
var _moving := false
var _speed := 0.0
var _angle := 0.0
var _revision := 0
var _net_time := 0.0
var _remote_pos := Vector3.ZERO
var _remote_angle := 0.0
var _scene
var _local_rig:Skeleton3D
var _left := -1
var _right := -1
var _previous_holder := -1

func setup(world,chapter)->void:
	_scene=chapter
	name="GreenDragonDelivery"
	world.add_child(self)
	rig.build(self)
	rig.cargo.position=DEPOT+Vector3.UP*.39
	_refresh()

func _outdoors(id:int)->bool:
	return id>0 and _scene.players.has(id) and _scene.zones.get(id)==_scene.OUTDOORS and _scene.players[id].controls_enabled

func _partner(peer:int, limit:=INF)->int:
	var origin:Vector3=_scene.players[peer].global_position
	var found:=0
	for id:int in _scene.players:
		if id==peer or not _outdoors(id) or _scene.quests.carrier()==id:continue
		var distance:=origin.distance_to(_scene.players[id].global_position)
		if distance<limit:
			limit=distance;found=id
	return found

func _at(peer:int,point:Vector3)->float:
	return to_local(_scene.players[peer].global_position).distance_to(point)

func nearest(peer:int,limit:float)->String:
	if not _outdoors(peer):return ""
	if mode in [READY,FINISHED]:
		return "cask_start" if _at(peer,DEPOT)<minf(2.12,limit) else ""
	if mode==AT_DOOR and _at(peer,DOOR)<minf(2.25,limit):return "cask_sign"
	if holder==peer:
		if mode==MARKET and _at(peer,LOAD_POINT)<2.20:return "cask_launch"
		if mode==TO_INN and _at(peer,DOOR)<2.10:return "cask_unload"
		return "cask_offer" if _partner(peer,2.20) else "cask_set_down"
	if offer==peer and holder and _scene.players.has(holder) and _at(peer,to_local(_scene.players[holder].global_position))<2.55:return "cask_accept"
	if mode==ROLLING and _scene.quests.carrier()!=peer:
		if brake!=peer and line_holder in [0,peer] and _at(peer,LINE_POINT)<minf(1.65,limit):
			return "cask_line"
		if line_holder!=peer and brake in [0,peer] and _at(peer,BRAKE_POINT)<minf(1.9,limit):
			return "cask_brake"
	if mode in [MARKET,LOOSE,TO_INN] and holder==0 and _scene.quests.carrier()!=peer:
		if _at(peer,rig.cargo.position)<minf(1.65,limit):return "cask_lift"
		if rig.cargo.position.distance_to(LOAD_POINT)>4.0 and _at(peer,LOAD_POINT)<minf(1.7,limit):return "cask_recover"
	return ""

func hint(action:String)->String:
	match action:
		"cask_start": return "E — взять заказ на бочонок" if completed==0 else "E — начать новый рейс · лучший "+_time(best)
		"cask_launch":return "E — пустить бочонок · затем взять страховочную верёвку"
		"cask_offer":return "E — предложить бочонок напарнику"
		"cask_accept":return "E — принять бочонок из рук напарника"
		"cask_set_down":return "E — поставить бочонок · несите к настилу" if mode==MARKET else "E — поставить бочонок · несите к трактиру"
		"cask_line":return "E — отпустить страховку" if line_holder else "E — натянуть и держать страховочную верёвку"
		"cask_brake":return "E — отпустить ворот" if brake else "E — поймать бочонок воротом"
		"cask_lift":return "E — спасти бочонок и вернуть на настил" if mode==LOOSE else "E — взять бочонок"
		"cask_recover":return "E — вернуть оставленный бочонок к настилу"
		"cask_unload":return "E — выгрузить у «Зелёного дракона»"
		"cask_sign":return "E — подтвердить доставку напарника"
	return ""

func _time(seconds:float)->String:
	if seconds<=0:return "—"
	return "%d:%04.1f" % [int(seconds)/60,fmod(seconds,60.)]

func journal()->Array:
	if mode==READY:return []
	var directions:={
		MARKET:"Несите бочонок от торгового ряда на деревянный настил. Груз можно передать напарнику. После запуска один берёт верёвку у верхнего столбика, второй ловит бочонок нижним воротом.",
		ROLLING:"Вверху натяните верёвку у столбика (E). Внизу одновременно удерживайте рукоять ворота (E), пока бочонок не упрётся в деревянный упор.",
		LOOSE:"Бочонок проскочил упор! Догоните его или верните с начала настила.",
		TO_INN:"Бочонок заторможен. Заберите его у упора и отнесите к крыльцу «Зелёного дракона».",
		AT_DOOR:"Второй игрок принимает груз у крыльца.",
		FINISHED:"Поставка принята. У торгового ряда можно начать новый рейс и поменяться ролями."}
	var details:String=directions[mode]
	if completed:
		details+="\nРейсов: %d · последний %s%s · чистый рекорд %s." % [completed,_time(last)," (чисто)" if last_clean else "",_time(best)]
	return [{"id":"coop_cask_delivery","title":TITLE,"status":"completed" if mode==FINISHED else "active","description":details}]

func _announce(message:String,peer:=0)->void:
	var list:Array=[1]
	list.append_array(_scene._connected_guests())
	for id:int in list:
		if _outdoors(id) and (id==peer or (peer==0 and _at(id,LOAD_POINT)<45.0)):
			_scene._deliver(id,{"text":message})

func interact(peer:int,action:String)->void:
	if not multiplayer.is_server() or action!=nearest(peer,INF):return
	match action:
		"cask_start":
			if not _partner(peer):
				_announce("Для доставки нужен второй игрок в Хоббитоне.",peer);return
			if _scene.quests.carrier()==peer:
				_announce("Сначала освободите руки.",peer);return
			mode=MARKET;elapsed=0.;mishaps=0;safe=DEPOT
			_lift(peer)
			_announce("Заказ принят! Несите бочонок вдоль берега к настилу. После запуска нужны страховочная верёвка и нижний ворот.")
		"cask_offer":
			offer=_partner(peer,2.20);_offer_until=_scene.level_time+7.
			_announce("Напарник предлагает бочонок. Нажмите E рядом с ним.",offer)
		"cask_accept":
			_lift(peer);_announce("Бочонок передан из рук в руки.")
		"cask_set_down":
			_rest(safe);_announce("Бочонок поставлен. Его может забрать любой напарник.",peer)
		"cask_lift":
			if mode==LOOSE:mode=MARKET
			_lift(peer)
		"cask_launch":
			if not _partner(peer):
				_announce("Позовите напарника к тормозному вороту.",peer);return
			holder=0;offer=0;roller=peer;line_holder=0;brake=0;mode=ROLLING;_speed=2.30;_angle=0.;_moving=true
			rig.cargo.position=LOAD_POINT+Vector3(-.12,.85+RIG.RADIUS+.035,0.)
			rig.cargo.velocity=Vector3.LEFT*_speed
			_scene._perform(peer,"drop")
			_announce("Бочонок пошёл! Один берёт страховку наверху, второй бежит к вороту и ловит груз.")
		"cask_line":
			line_holder=0 if line_holder==peer else peer
			_scene._perform(peer,"pickup")
			_announce("Верёвка натянута! Оставайтесь у столбика. Напарник, поверните нижний ворот." if line_holder else "Страховку отпустили, бочонок разгоняется.")
		"cask_brake":
			if brake!=0 and brake!=peer:return
			brake=0 if brake==peer else peer
			_scene._perform(peer,"pickup")
			_announce(("Упор поднят! Держите обе точки до касания." if line_holder else "Ворот готов. Нужен напарник со страховкой наверху.") if brake else "Ворот отпущен.")
		"cask_recover":
			if mode==LOOSE:mode=MARKET
			else:mishaps+=1
			var dock:Vector3=STOP_POINT if mode==TO_INN else LOAD_POINT
			_rest(dock+Vector3(1.1,0.,.85))
			_announce("Бочонок снова у настила.")
		"cask_unload":
			mode=AT_DOOR;released_by=peer;_rest(DOOR)
			_announce("Бочонок у крыльца. Напарник, примите поставку клавишей E.")
		"cask_sign":
			if peer==released_by or not _partner(peer):
				_announce("Поставку принимает второй участник.",peer);return
			last=maxf(.001,elapsed);last_clean=mishaps==0
			if last_clean and (best==0. or last<best):best=last
			completed+=1;mode=FINISHED;released_by=0;_rest(DEPOT)
			_announce("Доставлено за %s%s. Чистый рекорд: %s." % [_time(last)," без потерь" if last_clean else "",_time(best)])
	_changed()

func _lift(id:int)->void:
	holder=id;offer=0;_moving=false
	safe=to_local(_scene.players[id].global_position)
	_scene._perform(id,"pickup")

func _rest(ground:Vector3)->void:
	holder=0;offer=0;brake=0;line_holder=0;roller=0;_moving=false;_speed=0.
	rig.cargo.velocity=Vector3.ZERO
	safe=ground
	rig.cargo.position=ground+Vector3.UP*.39

func _changed()->void:
	_revision+=1
	_refresh()
	_scene._share_story()

func _refresh()->void:
	rig.display.visible=completed>0
	var caught:bool=mode==TO_INN and not holder and rig.cargo.position.distance_to(STOP_POINT)<2.
	rig.set_stop((mode==ROLLING and line_holder>0 and brake>0 and line_holder!=brake) or caught, brake!=0 or caught)
	if mode in [ROLLING,LOOSE] or (mode==TO_INN and not holder and rig.cargo.position.distance_to(STOP_POINT)<2.):rig.roll_pose(_angle)
	else:rig.stand_pose()

func snapshot(live:=true)->Dictionary:
	var position:=rig.cargo.position
	var state:={"mode":mode,"held":holder,"roller":roller,"line_holder":line_holder,"brake":brake,"offer":offer,"offer_until":_offer_until,
		"signed_by":released_by,"safe":safe,"position":position,"angle":_angle,"moving":_moving,"speed":_speed,
		"revision":_revision,"elapsed":elapsed,"mishaps":mishaps,
		"completed":completed,"best":best,"last":last,"last_clean":last_clean}
	if not live:
		state.merge({"held":0,"roller":0,"line_holder":0,"brake":0,"offer":0,"signed_by":0,"moving":false,"speed":0.},true)
		if holder:state.position=safe+Vector3.UP*.39
		if mode==ROLLING:
			state.mode=MARKET;state.mishaps=mishaps+1
			state.safe=LOAD_POINT+Vector3(1.1,0.,.85);state.position=state.safe+Vector3.UP*.39
	return state

func restore(s:Dictionary)->void:
	mode=clampi(int(s.get("mode",READY)),READY,FINISHED)
	holder=int(s.get("held",0));roller=int(s.get("roller",0));brake=int(s.get("brake",0));offer=int(s.get("offer",0))
	line_holder=int(s.get("line_holder",0))
	_offer_until=float(s.get("offer_until",0.));released_by=int(s.get("signed_by",0))
	safe=s.get("safe",DEPOT);rig.cargo.position=s.get("position",DEPOT+Vector3.UP*.39)
	_remote_pos=rig.cargo.position;_angle=float(s.get("angle",0.));_remote_angle=_angle
	_moving=s.get("moving",false);_speed=float(s.get("speed",0.));_revision=int(s.get("revision",0))
	elapsed=float(s.get("elapsed",0.));mishaps=int(s.get("mishaps",0))
	completed=int(s.get("completed",0));best=float(s.get("best",0.));last=float(s.get("last",0.));last_clean=s.get("last_clean",false)
	_refresh()

func _physics_process(dt:float)->void:
	if not multiplayer.is_server() or _scene.connecting:return
	if mode not in [READY,FINISHED] and _scene.zones.values().has(_scene.OUTDOORS):
		elapsed+=dt
	if holder:
		if not _outdoors(holder) or _scene.players[holder].traversal.wet:
			_rest(safe);_changed();return
		var member=_scene.players[holder]
		if member.grounded and not _scene.world.is_water_hazard(member.global_position):
			safe=to_local(member.global_position)
	if line_holder and (not _outdoors(line_holder) or _at(line_holder,LINE_POINT)>1.95):
		line_holder=0
		_announce("Страховочная верёвка выскользнула! Её можно снова схватить у столбика.")
		_changed()
	if brake and (not _outdoors(brake) or _at(brake,BRAKE_POINT)>2.45 or brake==holder):
		brake=0;_changed()
	if offer and (not holder or not _outdoors(offer) or _scene.level_time>_offer_until or _at(offer,to_local(_scene.players[holder].global_position))>2.75):
		offer=0;_changed()
	if not _moving:return
	var body:CharacterBody3D=rig.cargo
	if mode==ROLLING:
		_speed=move_toward(_speed,1.38,3.8*dt) if line_holder else minf(4.8,_speed+.82*dt)
	else:_speed=move_toward(_speed,0.,2.15*dt)
	body.velocity.x=-_speed;body.velocity.z=0.;body.velocity.y=minf(0.,body.velocity.y)-18.*dt
	var before:=body.position
	body.move_and_slide()
	_angle+=absf(body.position.x-before.x)/RIG.RADIUS
	rig.roll_pose(_angle)
	if mode==ROLLING:
		for i in body.get_slide_collision_count():
			if brake and line_holder and line_holder!=brake and body.get_slide_collision(i).get_collider()==rig.stop:
				mode=TO_INN;_moving=false;_speed=0.;brake=0;line_holder=0;roller=0
				body.velocity=Vector3.ZERO;safe=body.position-Vector3.UP*RIG.RADIUS
				_announce("Упор удержал бочонок! Заберите его и несите к крыльцу трактира.")
				_changed();return
		if body.position.x<STOP_POINT.x-.40:
			mode=LOOSE;brake=0;line_holder=0;roller=0;mishaps+=1
			_announce("Бочонок проскочил! Подберите его и верните к началу настила.");_changed()
	elif _speed<.001 and body.is_on_floor():
		_moving=false;safe=body.position-Vector3.UP*RIG.RADIUS;_changed();return
	_net_time+=dt
	if _net_time>=.05:
		_net_time=0.
		for peer in _scene._connected_guests():rolling_pose.rpc_id(peer,_revision,body.position,_angle)

@rpc("authority","call_remote","unreliable_ordered",3)
func rolling_pose(revision:int,position_on_road:Vector3,angle:float)->void:
	if _revision!=revision or not _moving:return
	_remote_pos=position_on_road;_remote_angle=angle

func _process(dt:float)->void:
	if not _scene or not is_visible_in_tree():return
	if holder!=_previous_holder:
		_previous_holder=holder;_local_rig=null;_left=-1;_right=-1
		var motion=_scene.actor_motion.get(holder)
		if motion:
			_local_rig=motion.skeleton
			_left=_local_rig.find_bone("Bilbo_Bone_Hand_L");_right=_local_rig.find_bone("Bilbo_Bone_Hand_R")
	if holder and _scene.players.has(holder):
		var carrier:Node3D=_scene.players[holder]
		var center:=carrier.to_global(Vector3(0,.80,-.38))
		if is_instance_valid(_local_rig) and _left>=0 and _right>=0:
			var hands:=(_local_rig.get_bone_global_pose(_left).origin+_local_rig.get_bone_global_pose(_right).origin)*.5
			center=_local_rig.to_global(hands)+(-carrier.global_basis.z)*.10
		rig.cargo.global_position=center
		rig.model.global_basis=(carrier.global_basis*Basis(Vector3.FORWARD,PI*.5)).scaled_local(Vector3.ONE*.52)
	elif _moving and not multiplayer.is_server():
		var mix:=1.-exp(-25.*dt)
		rig.cargo.position=rig.cargo.position.lerp(_remote_pos,mix);_angle=lerpf(_angle,_remote_angle,mix)
		rig.roll_pose(_angle)
	var hand:Vector3=rig.line_post+Vector3(.15,-.60,.06)
	if line_holder and _scene.players.has(line_holder):
		hand=to_local(_scene.players[line_holder].global_position)+Vector3.UP*.9
		var motion=_scene.actor_motion.get(line_holder)
		if motion and is_instance_valid(motion.skeleton):
			var bone:int=motion.skeleton.find_bone("Bilbo_Bone_Hand_R")
			if bone>=0:hand=to_local(motion.skeleton.to_global(motion.skeleton.get_bone_global_pose(bone).origin))
	rig.set_line(mode==ROLLING, line_holder!=0, hand)
	var id:=multiplayer.get_unique_id()
	var local:Node3D=_scene.players.get(id)
	if not local:return
	var positions:Array[Vector3]=[]
	if mode in [READY,FINISHED]:positions.append(DEPOT+Vector3.UP*1.25)
	elif mode==AT_DOOR:positions.append(DOOR+Vector3.UP*1.60)
	else:
		if not holder and not _moving:positions.append(rig.cargo.position+Vector3.UP*.85)
		if mode in [MARKET,LOOSE]:positions.append(LOAD_POINT+Vector3.UP*1.55)
		if mode==ROLLING:
			if id!=brake and line_holder in [0,id]:positions.append(LINE_POINT+Vector3.UP*1.55)
			if id!=line_holder and brake in [0,id]:positions.append(BRAKE_POINT+Vector3.UP*1.65)
		if mode==TO_INN:positions.append(DOOR+Vector3.UP*1.55)
	for i in rig.markers.size():
		var marker:Sprite3D=rig.markers[i]
		marker.visible=i<positions.size() and _at(id,positions[i])<(14. if mode in [READY,FINISHED] else 55.)
		if marker.visible:marker.position=positions[i]
