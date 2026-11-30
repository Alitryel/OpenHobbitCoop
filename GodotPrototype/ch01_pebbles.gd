extends Node3D

const TITLE := "Блинчики на пруду"
const PILE := Vector3(-69.02,-34.766,-112.92)
const AIM := Vector3(-.973,0,-.231)
const STONE := preload("res://ranged/hobbiton_throwing_stone.glb")
const FULL_SPEED := 21.25
const CHARGE_TIME := 1.05
const RELEASE := 3./30.
const GRAVITY := 12.6
const GATHER := "pebble_pick"
const CAST := "pebble_cast"
const WAIT := "pebble_wait"

var game
var started := false
var throws := 0
var best := 0
var last := 0
var chain := 0
var team_best := 0
var last_role := ""
var last_ticket := ""
var last_session := ""
var thrower_ticket := ""
var thrower_session := ""
var thrower := 0
var thrower_role := ""
var aimed_at := 0.0
var aim:=Vector2(0.,deg_to_rad(-3.))
var charging_at:=-1.
var release_at:=-1.
var strength:=0.
var caster:=0
var attempt:=0
var equipped:=0
var recover_until:=-1.
var sight
var origin:=Vector3.ZERO
var last_metres:=0.
var airborne := false
var crew_at_cast := false
var speed := Vector3.ZERO
var skips := 0
var stone:Node3D
signal impact(at:Vector3, bounced:bool)
signal released(peer:int,at:Vector3)

func setup(world:Node3D,chapter:Node)->void:
	game=chapter
	name="PondPebbles"
	world.add_child(self)
	for i in 7:
		var flat:=_flat_stone()
		var offset:=Vector3(cos(i*2.4),0,sin(i*2.4))*sqrt(float(i))*.096
		flat.position=PILE+offset+Vector3.UP*(.045+.009*(6-i))
		flat.rotation=Vector3(.15*sin(i),i*1.15,.11*cos(i))
	stone=_flat_stone()
	stone.hide()
	_show_stone()

func _flat_stone()->Node3D:
	var flat:Node3D=STONE.instantiate()
	flat.scale=Vector3(1.15,.48,1.15)
	add_child(flat)
	return flat

func _role(peer:int)->String:
	var p=game.players.get(peer)
	if not p:return ""
	return "bilbo" if p.companion=="" else str(p.companion)

# Continuity tickets follow a person after host migration. Character roles provide
# the same turn order when an expedition is reopened from disk in a fresh session.
func _seat(peer:int)->Dictionary:
	var continuity=game.get_node_or_null("PartyContinuity")
	if continuity:
		var ticket:String=continuity.roster.get(peer,{}).get("ticket","")
		if ticket.is_empty() and peer==multiplayer.get_unique_id():ticket=continuity.ticket.sha256_text()
		return {"ticket":ticket,"session":continuity.expedition}
	return {"ticket":str(peer),"session":str(OS.get_process_id())}

func _here(peer:int)->bool:
	var body=game.players.get(peer)
	return body!=null and game.zones.get(peer)==game.OUTDOORS and body.controls_enabled and to_local(body.global_position).distance_to(PILE)<1.65

func nearest(peer:int,limit:float)->String:
	if peer==thrower and peer!=0:return CAST
	if game.quests.carrier()==peer or game.delivery.holder==peer or game.pony.riders.has(peer):return ""
	if not _here(peer) or to_local(game.players[peer].global_position).distance_to(PILE)>=limit:return ""
	if airborne or thrower!=0 and thrower!=peer:return WAIT
	return CAST if thrower==peer else GATHER

func stone_in_hand(peer:int)->bool:
	return peer!=0 and (peer==thrower or peer==caster and game.level_time<recover_until)

func controls_locked(peer:int)->bool:
	return peer!=0 and peer==thrower

func hint(action:String)->String:
	match action:
		CAST:return "Мышь / стрелки — прицел · Esc — отложить гальку"
		WAIT:return "Блинчики · отскоков: %d" % skips if airborne else "Спутник целится"
	return "E — взять плоскую гальку · рекорд: %d" % best

func clamp_aim(value:Vector2)->Vector2:
	return Vector2(clampf(value.x,-1.02,1.02),clampf(value.y,deg_to_rad(-32.),deg_to_rad(18.)))

func bearing(value:Vector2)->Vector3:
	return AIM.normalized().rotated(Vector3.UP,value.x)*cos(value.y)+Vector3.UP*sin(value.y)

func power()->float:
	if release_at>=0.:return strength
	if charging_at<0.:return 0.
	return clampf((game.level_time-charging_at)/CHARGE_TIME,0.,1.)

func hand(peer:int)->Vector3:
	var body=game.players[peer]
	var m=game.actor_motion.get(peer)
	if m and is_instance_valid(m._held_mesh):return m._held_mesh.global_position
	return body.global_position+Vector3.UP*.73+bearing(aim)*.25

func first_contact(start:Vector3,angles:Vector2,force:float)->Vector3:
	var v:=bearing(angles)*lerpf(6.2,FULL_SPEED,force)
	# Solve the same ballistic arc twice to include the wave at the landing mark.
	var h:=to_global(PILE).y-.36
	var at:=start
	for i in 2:
		var t:=(v.y+sqrt(maxf(0.,v.y*v.y+2.*GRAVITY*(start.y-h))))/GRAVITY
		at=start+v*t+Vector3.DOWN*(GRAVITY*.5*t*t)
		var water:Dictionary=game.water_physics.sample(game.world,Vector3(at.x,to_global(PILE).y-.85,at.z),game.level_time+t)
		if water.is_empty():break
		h=float(water.surface)+float(water.wave_height)
	return at

func interact(peer:int,action:String)->void:
	if not multiplayer.is_server() or action!=GATHER or action!=nearest(peer,INF):return
	if game.ranged.windups.has(peer):return
	started=true;thrower=peer;caster=peer;recover_until=-1.;thrower_role=_role(peer)
	var seat:=_seat(peer)
	thrower_ticket=seat.ticket;thrower_session=seat.session
	aimed_at=game.level_time;attempt+=1
	aim=Vector2(0.,deg_to_rad(-3.));charging_at=-1.;release_at=-1.;strength=0.;skips=0
	_sync()

func send_aim(value:Vector2)->void:
	if multiplayer.is_server():_point(1,attempt,value)
	else:point.rpc_id(1,attempt,value)

@rpc("any_peer","unreliable_ordered")
func point(sequence:int,value:Vector2)->void:
	if multiplayer.is_server():_point(multiplayer.get_remote_sender_id(),sequence,value)

func _point(peer:int,sequence:int,value:Vector2)->void:
	if peer==thrower and sequence==attempt and release_at<0. and value.is_finite():
		aim=clamp_aim(value)

func control(command:String,value:Vector2)->void:
	if multiplayer.is_server():_command(1,attempt,command,value)
	else:submit.rpc_id(1,attempt,command,value)

@rpc("any_peer","reliable")
func submit(sequence:int,command:String,value:Vector2)->void:
	if multiplayer.is_server():_command(multiplayer.get_remote_sender_id(),sequence,command,value)

func _command(peer:int,sequence:int,command:String,value:Vector2)->void:
	if peer!=thrower or peer==0 or sequence!=attempt or release_at>=0. or not value.is_finite():return
	if command=="cancel":
		_clear();return
	if not _here(peer) or game.cinema_party.side_active(peer):return
	aim=clamp_aim(value)
	match command:
		"charge":
			if charging_at>=0.:return
			charging_at=game.level_time
		"release":
			if charging_at<0.:return
			strength=power();release_at=game.level_time+RELEASE
			game._perform(peer,"stone_attack")
		_:return
	_sync()

func _clear():
	thrower=0;caster=0;charging_at=-1.;release_at=-1.;recover_until=-1.
	_sync()

func pose(peer:int)->bool:
	if thrower!=peer:return false
	var m=game.actor_motion.get(peer)
	if not m:return false
	if equipped!=peer or not is_instance_valid(m._held_mesh) or m._held_mesh.name!="BilboThrowingStoneHobbiton":
		m.equip_stone(true);equipped=peer
	if not m.animation_player.has_animation("stone_attack"):return false
	if release_at>=0.:
		if m.active_clip!="stone_attack":m.play_clip("stone_attack",false,.035)
		m.sync_grip()
	elif charging_at>=0.:
		# Slowly draw the native throwing arm back and hold the last pre-release pose.
		var clip:Animation=m.animation_player.get_animation("stone_attack")
		var t:=clampf((game.level_time-charging_at)/.34,0.,1.)*2./30.
		m.seek_clip("stone_attack",t/clip.length)
	else:
		if m.active_clip!="combat_ready_stone_idle":m.play_clip("combat_ready_stone_idle",true,.12)
		m.sync_grip()
	return true

func _launch():
	var motion=game.actor_motion.get(thrower)
	if motion and motion.active_clip=="stone_attack":
		motion.animation_player.seek(RELEASE,true)
		# BoneAttachment3D is normally updated at the end of the render tick.
		# Sample the release bone immediately, including on a slow render frame.
		var grip:BoneAttachment3D=motion._grip
		if is_instance_valid(grip) and grip.bone_idx>=0:
			if grip.get_parent()!=motion.skeleton:
				motion._update_grip(RELEASE,true)
			else:grip.transform=motion.skeleton.get_bone_global_pose(grip.bone_idx)
	var from:=hand(thrower)
	var body:Node3D=game.players[thrower]
	var eye:Vector3=body.global_position+Vector3.UP*.79
	if not get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye,from,1)).is_empty():from=eye
	origin=to_local(from);stone.position=origin
	released.emit(thrower,from)
	crew_at_cast=game.players.size()>1
	speed=bearing(aim)*lerpf(6.2,FULL_SPEED,strength)
	recover_until=game.action_until.get(thrower,game.level_time)
	airborne=true;thrower=0;charging_at=-1.;release_at=-1.
	_sound();_sync()

func _sound()->void:
	if is_visible_in_tree():game.ranged._sound("stoneswoosh_00",stone.global_position)

func _physics_process(dt:float)->void:
	if not game:return
	if not sight and game.hud:
		sight=preload("res://ch01_pebble_sight.gd").new();sight.setup(self,game)
	if equipped!=0 and not stone_in_hand(equipped):
		if game.actor_motion.has(equipped):game._equip_member(equipped)
		equipped=0
	if thrower!=0:
		var p=game.players.get(thrower)
		if multiplayer.is_server() and (not _here(thrower) or _role(thrower)!=thrower_role or p.menu_open or game.cinema_party.side_active(thrower)):
			_clear()
		elif p:
			var dir:=bearing(aim)
			p.rotation.y=atan2(-dir.x,-dir.z)
			if multiplayer.is_server():
				p.direction=Vector2.ZERO;p.jump_pending=false
				if release_at>=0. and game.level_time+.00001>=release_at:_launch()
	if airborne:
		if multiplayer.is_server():_flight(dt)
		else:
			stone.position+=speed*dt+Vector3.DOWN*.5*GRAVITY*dt*dt
			speed.y-=GRAVITY*dt
		stone.rotation.y+=dt*18.

func _flight(dt:float)->void:
	var previous:=stone.position
	var target:=previous+speed*dt+Vector3.DOWN*.5*GRAVITY*dt*dt
	speed.y-=GRAVITY*dt
	var probe:=to_global(Vector3(target.x,PILE.y-.85,target.z))
	var water:Dictionary=game.water_physics.sample(game.world,probe,game.level_time)
	var crossed:=false
	var at:=target
	if not water.is_empty() and speed.y<0.:
		var surface:float=float(water.surface)+float(water.wave_height)-global_position.y
		if target.y<=surface and previous.y>surface-.06:
			var fraction:=clampf((previous.y-surface)/maxf(previous.y-target.y,.0001),0.,1.)
			at=previous.lerp(target,fraction)
			at.y=surface
			crossed=true
	var ray:=PhysicsRayQueryParameters3D.create(to_global(previous),to_global(at),1)
	var solid:=get_world_3d().direct_space_state.intersect_ray(ray)
	if not solid.is_empty():
		stone.position=to_local(solid.position)
		_finish(true)
		return
	stone.position=at
	if crossed:
		var flat:=speed.slide(Vector3.UP)
		var incidence:float=-speed.y/maxf(flat.length(),.001)
		var bounces:=flat.length()>5.3 and incidence<.46
		_contact(at,bounces)
		for id:int in game._connected_guests():_contact.rpc_id(id,at,bounces)
		if not bounces:
			_finish()
			return
		skips+=1
		# A steeper impact sheds more horizontal momentum into the water.
		var efficiency:=clampf((incidence-.18)/.28,0.,1.)
		var retained:=lerpf(.835,.42,efficiency*efficiency)
		speed=flat*retained+Vector3.UP*clampf(-speed.y*.56+.55,1.35,3.1)
		stone.position.y+=.026
		_sync()
	elif target.y<PILE.y-2.0 or target.distance_to(PILE)>52.:
		_finish()

@rpc("authority","reliable")
func _contact(at:Vector3,bounced:bool)->void:
	impact.emit(at,bounced)
	if is_visible_in_tree():game.water_wakes.pebble_contact(to_global(at),.78 if bounced else .98)

func _finish(on_bank:=false)->void:
	airborne=false
	last_metres=origin.slide(Vector3.UP).distance_to(stone.position.slide(Vector3.UP))
	throws+=1
	last=skips
	best=maxi(best,last)
	if last==0:
		chain=0
		last_role=""
	else:
		var passed_turn:=thrower_role!=last_role
		if not last_session.is_empty() and last_session==thrower_session and not last_ticket.is_empty() and not thrower_ticket.is_empty():
			passed_turn=thrower_ticket!=last_ticket
		chain=chain+1 if crew_at_cast and last_role!="" and passed_turn else 1
		if chain>=2:team_best=maxi(team_best,chain)
		last_role=thrower_role
	last_ticket=thrower_ticket
	last_session=thrower_session
	_sync()
	for id:int in game.players:
		if _here(id) and (id==1 or game._connected_guests().has(id)):
			var result:="Камень ушёл под воду. Попробуйте бросить положе." if last==0 else "Отскоков: %d · рекорд: %d" % [last,best]
			if on_bank and last==0:result="Камень упал на берег. Направьте бросок на воду."
			result+=" · %.1f м" % last_metres
			if chain>1:result+=" · серия вдвоём: %d" % chain
			game._deliver(id,{"text":result})

func _show_stone()->void:
	stone.visible=airborne

func _sync()->void:
	_show_stone()
	game._share_story()

func journal()->Array:
	if not started:return []
	return [{"id":"pond_pebbles","title":TITLE,"status":"active","description":"На краю пирса возьмите гальку клавишей E. Наведите прицел мышью или стрелками к дальней кромке воды. Удерживайте ЛКМ или E для замаха и отпустите для броска. Сильный пологий бросок отскакивает дальше. Esc — отложить гальку. Чередуйте удачные броски с напарником, чтобы собрать серию. Последний бросок: %d. Рекорд отскоков: %d. Общая серия: %d, лучшая: %d." % [last,best,chain,team_best]}]

func snapshot(live:=true)->Dictionary:
	var info:={"started":started,"throws":throws,"last_metres":last_metres,"last":last,"best":best,"chain":chain,"team_best":team_best,"last_role":last_role,"last_ticket":last_ticket,"last_session":last_session}
	if live:
		info.merge({"recover_until":recover_until,"caster":caster,"attempt":attempt,"aim":aim,"charging_at":charging_at,"release_at":release_at,"strength":strength,"origin":origin,"thrower":thrower,"thrower_role":thrower_role,"thrower_ticket":thrower_ticket,"thrower_session":thrower_session,"aimed_at":aimed_at,"airborne":airborne,"crew_at_cast":crew_at_cast,"at":stone.position,"speed":speed,"skips":skips})
	return info

func restore(info:Dictionary)->void:
	var was_airborne:=airborne
	recover_until=info.get("recover_until",-1.)
	caster=info.get("caster",0);aim=info.get("aim",Vector2(0.,deg_to_rad(-3.)))
	attempt=info.get("attempt",attempt+1);charging_at=info.get("charging_at",-1.);release_at=info.get("release_at",-1.)
	strength=info.get("strength",0.);origin=info.get("origin",PILE);last_metres=info.get("last_metres",0.)
	started=info.get("started",false)
	throws=info.get("throws",0)
	last=info.get("last",0)
	best=info.get("best",0)
	chain=info.get("chain",0)
	team_best=info.get("team_best",0)
	last_role=info.get("last_role","")
	last_ticket=info.get("last_ticket","")
	last_session=info.get("last_session","")
	thrower_ticket=info.get("thrower_ticket","")
	thrower_session=info.get("thrower_session","")
	thrower=info.get("thrower",0)
	thrower_role=info.get("thrower_role","")
	aimed_at=info.get("aimed_at",0.)
	airborne=info.get("airborne",false)
	crew_at_cast=info.get("crew_at_cast",false)
	stone.position=info.get("at",PILE)
	speed=info.get("speed",Vector3.ZERO)
	skips=info.get("skips",0)
	if airborne and not was_airborne:_sound()
	_show_stone()
