extends RefCounted
## Per-character movement, simulated by the host. The clients receive the resulting pose and clip.
const Melee := preload("res://chapter_melee.gd")
var melee := Melee.new()
const GAITS := preload("res://ch01_actors/bilbo_gaits.json")
# Speeds measured from the installed game. GAITS describes the animation stride.
const ARMED_RUN_SPEED := 5.42
const SNEAK_SPEED := 1.70
const CHURN_SPEED := 1.54
const RUN_JUMP_SPEED := 7.62
const RUN_JUMP_HEIGHT := 2.08
const RUN_JUMP_TIME := 0.68
const RUN_JUMP_GRAVITY := 8.0 * RUN_JUMP_HEIGHT / (RUN_JUMP_TIME * RUN_JUMP_TIME)
const VAULT_SPEED := 11.3
const VAULT_LIFT := 8.9
# State 23 in Meridian: playback runs at 4x, then holds source frame 28 in the dive.
const STRIKE_RAISE_TIME := 26.0/120.0
const STRIKE_LIFT := 200.0*.017
const STRIKE_GRAVITY := 2000.0*.017
const STRIKE_DROP := 1250.0*.017
const STRIKE_RECHARGE := 10.0
const STANDING_HEIGHT := 2.16
const STANDING_TIME := .69
# PC 30 Hz samples from both a standing jump and a run on the same flat ground.
# The first five frames rise faster than a constant-gravity parabola of equal height.
const ARMED_JUMP_RISE := [0.,.463,.864,1.206,1.491,1.712,1.880,2.017,2.100,2.149,2.160]
const POLE_CONTACT_TIME := 2.0 / 30.0 # First ground contact of the tip in pole_plant.
const HAND_HEIGHT := 1.26
const PULL_TIME := 19.0 / 30.0
var mode := ""
var elapsed := 0.0
var lockout := 0.0
var forward := Vector3.ZERO
var pole_lifted := false
var grip := Vector3.ZERO
var normal := Vector3.ZERO
var pull_from := Vector3.ZERO
var stand := Vector3.ZERO
var wet := false
var wet_time := 0.0
var support: AnimatableBody3D
var standing_at := Vector3.ZERO
var floor_layers := -1
const MILL_WHEEL := "9911800E_2FCDAC00"
var wheel_support: AnimatableBody3D
var wheel_foot := Vector3.ZERO
var wheel_grip:AnimatableBody3D
var wheel_grip_transform:=Transform3D.IDENTITY
var wheel_leave_until := -1
var last_paddle: AnimatableBody3D
var last_paddle_tick := -100
var wheel_jump_until := -1
var wheel_air_time := 0.
var wheel_air_heading := Vector3.ZERO

var _running_jump_tick := -2
var charge_remaining := 0.0
var _jump_age := 0.
var _jump_height := RUN_JUMP_HEIGHT
var _jump_duration := RUN_JUMP_TIME
var _fallback_hit := false

func reset() -> void:
	charge_remaining=0.0
	_running_jump_tick=-2
	support=null
	wheel_support=null
	wheel_grip=null
	wheel_leave_until=-1
	last_paddle=null
	last_paddle_tick=-100
	wheel_jump_until=-1
	wheel_air_time=0.
	pole_lifted=false
	mode = ""
	elapsed = 0.0
	lockout = 0.0
	wet = false
	wet_time = 0.0

func _set_mode(value: String) -> void:
	if mode != value:
		mode = value
		elapsed = 0.0

func _ray(p: CharacterBody3D, a: Vector3, b: Vector3, mask:=1) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a,b,mask,[p.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(q)

func _character(body: Object) -> bool:
	return body is CharacterBody3D or (body is Node and body.is_in_group("character_obstacle"))

func _push_off_character(p: CharacterBody3D, dt: float) -> void:
	if p.velocity.y>0.0:return
	var feet:=p.global_position
	var hit:=_ray(p,feet+Vector3.UP*.35,feet-Vector3.UP*(.28-p.velocity.y*dt),1|4|8)
	if hit.is_empty() or not _character(hit.collider):return
	var away:Vector3=(feet-hit.collider.global_position).slide(Vector3.UP)
	if away.length_squared()<.0004:away=p.global_basis.z
	# Retain side collisions, but slide a falling player off a character's head.
	var sideways:=away.normalized()*maxf(3.8,Vector2(p.velocity.x,p.velocity.z).length())
	p.velocity.x=sideways.x
	p.velocity.z=sideways.z

func _ledge(p: CharacterBody3D, approach: Vector3) -> Dictionary:
	# Find a wall and a walkable top on the same lip. A vertical blocking plane alone cannot be grabbed.
	var at := p.global_position
	var front:Dictionary
	for height in [0.62,0.16,1.25]:
		var start:=at+Vector3.UP*float(height)
		var hit:=_ray(p,start,start+approach*.99)
		if not hit.is_empty() and not _character(hit.collider) and absf(hit.normal.y)<.44:
			front=hit
			break
	if front.is_empty(): return {}
	var out:=Vector3(front.normal.x,0,front.normal.z).normalized()
	if out.dot(approach)>-0.45: return {}
	# The orchard hedge is a sloped, bevelled mesh. Sample the plateau just behind its lip.
	var xz: Vector3 = front.position-out*0.30
	var top := _ray(p,Vector3(xz.x,at.y+2.54,xz.z),Vector3(xz.x,at.y+.04,xz.z))
	if top.is_empty() or top.normal.y < 0.68 or _character(top.collider): return {}
	var lip := Vector3(front.position.x,top.position.y,front.position.z)
	# An overhang protrudes above the lower face hit by the chest ray. Fit the
	# hands and the capsule to the actual walkable rim, not its projection below.
	var upper := lip + Vector3.UP*.12
	var outer := _ray(p,upper+out*.06,upper+out*.06-Vector3.UP*.24)
	if not outer.is_empty() and outer.normal.y>.67:
		var inside:=0.06
		var outside:=.85
		for i in 6:
			var mid:float=(inside+outside)*.5
			var sample:=upper+out*mid
			var surface:=_ray(p,sample,sample-Vector3.UP*.24)
			if surface and surface.normal.y>.67 and not _character(surface.collider):
				inside=mid
				lip.y=surface.position.y
			else:
				outside=mid
		lip+=out*inside
	var end := lip - out*0.60
	var floor_hit := _ray(p,end+Vector3.UP*0.28,end-Vector3.UP*0.32)
	if floor_hit.is_empty() or _character(floor_hit.collider) or floor_hit.normal.y<0.67: return {}
	end=Vector3(floor_hit.position)+Vector3.UP*0.015
	var shape: CollisionShape3D = p.get_child(0) as CollisionShape3D
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape=shape.shape
	q.transform=Transform3D(Basis.IDENTITY,end+shape.position+Vector3.UP*0.02)
	q.exclude=[p.get_rid()]
	q.collision_mask=1
	if not p.get_world_3d().direct_space_state.intersect_shape(q,1).is_empty(): return {}
	return {"lip":lip,"normal":out,"stand":end,"body":floor_hit.collider}

func _try_grab(p, direction: Vector3) -> bool:
	if lockout > 0.0 or p.is_on_floor() or p.velocity.y > 4.0 or direction.length_squared()<0.2: return false
	var ledge := _ledge(p,direction.normalized())
	if ledge.is_empty(): return false
	var hang: Vector3 = ledge.lip+ledge.normal*0.47-Vector3.UP*HAND_HEIGHT
	var step: Vector3 = hang-p.global_position
	if p.test_move(p.global_transform,step): return false
	p.global_position=hang
	p.velocity=Vector3.ZERO
	p.rotation.y=atan2(ledge.normal.x,ledge.normal.z)
	normal=ledge.normal
	grip=ledge.lip
	stand=ledge.stand
	wheel_grip=null
	if ledge.body is AnimatableBody3D and ledge.body.get_meta("source_guid","")==MILL_WHEEL:
		wheel_grip=ledge.body
		wheel_grip_transform=wheel_grip.global_transform
	_set_mode("edge_idle")
	return true

# A hand on a moving plank follows the plank throughout the original pull-up
# clip. A world-space grip leaves the feet behind while the paddle rises.
func _move_wheel_grip(p:CharacterBody3D) -> void:
	if not is_instance_valid(wheel_grip):return
	var now:=wheel_grip.global_transform
	var relative:=now*wheel_grip_transform.affine_inverse()
	wheel_grip_transform=now
	grip=relative*grip
	stand=relative*stand
	normal=(relative.basis*normal).slide(Vector3.UP).normalized()
	if mode=="edge_pullup":
		pull_from=relative*pull_from
	else:
		var hanging_at:=grip+normal*.47-Vector3.UP*HAND_HEIGHT
		p.add_collision_exception_with(wheel_grip)
		p.move_and_collide(hanging_at-p.global_position)
		p.remove_collision_exception_with(wheel_grip)

func _hold(p, direction: Vector3, delta: float) -> void:
	_move_wheel_grip(p)
	if p.sneaking or p.climb_axis>0.5:
		lockout=0.35
		_set_mode("")
		p.velocity=normal*0.6+Vector3.DOWN
		p.move_and_slide()
		return
	var tangent := Vector3.UP.cross(normal)
	var sideways := direction.dot(tangent)
	if p.jump_pending or (elapsed>0.22 and direction.dot(-normal)>maxf(0.55,absf(sideways))):
		p.jump_pending=false
		pull_from=p.global_position
		_set_mode("edge_pullup")
		return
	if absf(sideways)<0.3:
		_set_mode("edge_idle")
		return
	var speed := 1.017 if sideways>0 else 1.055
	var shift := tangent*sideways*speed*delta
	if p.test_move(p.global_transform,shift):
		_set_mode("edge_idle")
		return
	var original: Vector3=p.global_position
	p.global_position+=shift
	var next := _ledge(p,-normal)
	if next.is_empty() or next.normal.dot(normal)<0.86:
		p.global_position=original
		_set_mode("edge_idle")
		return
	_set_mode("edge_right" if sideways>0 else "edge_left")
	grip=next.lip
	stand=next.stand
	normal=next.normal

func _pull(p) -> void:
	_move_wheel_grip(p)
	var t := minf(elapsed/PULL_TIME,1)
	var above := Vector3(pull_from.x,maxf(stand.y,grip.y)+0.08,pull_from.z)
	var desired := pull_from.lerp(above,smoothstep(0,0.62,t)) if t<=0.62 else above.lerp(stand,smoothstep(0.62,1,t))
	if is_instance_valid(wheel_grip):p.add_collision_exception_with(wheel_grip)
	var hit: KinematicCollision3D = p.move_and_collide(desired-p.global_position)
	if is_instance_valid(wheel_grip):p.remove_collision_exception_with(wheel_grip)
	if hit and hit.get_normal().y<0.65:
		lockout=0.3
		_set_mode("")
	elif t>=1:
		_set_mode("")
		p.velocity=Vector3.DOWN
		p.move_and_slide()

func _water(p, input: Vector3, water: Dictionary, dt: float) -> bool:
	if mode=="water_drown":
		wet=true
		p.velocity=Vector3.DOWN*0.24
		p.move_and_slide()
		if elapsed>=2.15:
			p.get_parent().recover_from_water(p.peer_id)
		return true
	wet = not water.is_empty() and float(water.surface) - p.global_position.y > 0.16
	if not wet:
		wet_time=0
		if mode.begins_with("water_"): _set_mode("")
		return false
	var surface: float=water.surface
	var depth: float = surface-p.global_position.y
	var floor_hit := _ray(p, Vector3(p.global_position.x,surface+0.12,p.global_position.z),Vector3(p.global_position.x,surface-1.20,p.global_position.z))
	var shallow: bool = not floor_hit.is_empty() and floor_hit.normal.y>0.52 and surface-float(floor_hit.position.y)<1.02
	if shallow or not water.get("drown",true):
		wet_time=0.0
		_set_mode("water_wade")
	else:
		wet_time+=dt
		_set_mode("water_deep")
		if wet_time>=float(water.get("seconds",2.0)):
			_set_mode("water_drown")
			return true
	var flow: Vector3=water.get("flow",Vector3.ZERO)
	if water.has("wave_height"):
		# Work in the water's frame: an idle body approaches the original
		# current gradually, while entry momentum decays with immersion.
		var submerged := smoothstep(.16,.90,depth)
		var drive := lerpf(3.30,1.88,submerged)
		var drag := lerpf(6.8,3.9,submerged)
		var planar := Vector2(p.velocity.x,p.velocity.z)
		var target := Vector2(flow.x,flow.z) + Vector2(input.x,input.z)*drive
		planar = planar.lerp(target,1.0-exp(-drag*dt))
		p.velocity.x=planar.x
		p.velocity.z=planar.y
	else:
		var speed := 2.55 if shallow else 1.9
		p.velocity.x=input.x*speed+flow.x
		p.velocity.z=input.z*speed+flow.z
	if p.jump_pending and (shallow or depth<1.05):
		p.velocity.y=6.7
		p.jump_pending=false
		lockout=0.3
		_set_mode("")
	elif water.has("wave_height"):
		# While wading, keep enough weight on a reachable bed for feet to
		# settle and keep their grip. In deeper water the full body floats.
		var displaced:float=clampf((depth+float(water.wave_height))/.74,0.,0.82 if shallow else 1.75)
		var vertical_drag:=lerpf(1.8,4.4,minf(displaced,1.))
		var acceleration:float=p.GRAVITY*(displaced-1.)
		var retention:=exp(-vertical_drag*dt)
		p.velocity.y=clampf(p.velocity.y*retention+acceleration*(1.-retention)/vertical_drag,-5.0,2.6)
	else:
		p.velocity.y=maxf(-2.1,p.velocity.y-p.GRAVITY*dt) if shallow else clampf((surface-0.82-p.global_position.y)*4,-1.8,1.5)
	p.move_and_slide()
	return true

# The mill blades rotate around a world-space axle. Godot's generic platform
# take-off adds tangential speed a second time when the foot leaves the paddle.
# Carry the point of contact once, including while walking toward the window.
func _carry_wheel(p: CharacterBody3D, jumping: bool) -> bool:
	var tick := Engine.get_physics_frames()
	var blade: AnimatableBody3D
	if p.is_on_floor() and not mode.begins_with("edge_"):
		for i in p.get_slide_collision_count():
			var hit := p.get_slide_collision(i)
			var body := hit.get_collider() as AnimatableBody3D
			if body and body.get_meta("source_guid","")==MILL_WHEEL and hit.get_normal().y>.43:
				blade=body
				break
	if blade:
		last_paddle=blade
		last_paddle_tick=tick
		if wheel_support!=blade:
			wheel_foot=blade.to_local(p.global_position)
		wheel_support=blade
		var travel:=blade.to_global(wheel_foot)-p.global_position
		if travel.length_squared()<.36 and travel.length_squared()>.0000001:
			p.add_collision_exception_with(blade)
			p.move_and_collide(travel)
			p.remove_collision_exception_with(blade)
		wheel_leave_until=tick+2
		if jumping:wheel_support=null
	else:
		wheel_support=null
	if tick> wheel_leave_until:
		p.platform_on_leave=CharacterBody3D.PLATFORM_ON_LEAVE_ADD_VELOCITY
		return false
	p.platform_on_leave=CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	p.platform_floor_layers=0
	support=null
	return true

# Launch from a rising blade, even when the rim of the moving wheel stopped
# the run-up. The circular wooden sill at Z=-125.05 remains a solid obstacle.
func _jump_to_mill(p, direction:Vector3, dt:float) -> bool:
	if not is_instance_valid(last_paddle):return false
	var tick := Engine.get_physics_frames()
	if wheel_air_time<=0. and not p.jump_pending and tick>wheel_jump_until:return false
	var exterior := last_paddle.get_parent_node_3d()
	var at := exterior.to_local(p.global_position)
	if wheel_air_time<=0.:
		if direction.z<.42 or tick-last_paddle_tick>32:return false
		if not p.jump_pending and tick>wheel_jump_until:return false
		if at.x< -41.85 or at.x> -37.5 or at.z< -130.2 or at.z> -125.25 or at.y< -28.85 or at.y> -25.46:return false
		var toward := Vector3(-39.73-at.x,0.,-123.35-at.z).normalized()
		if direction.dot(toward)<.64:return false
		# A rotating lip can momentarily pass under a foot between the two
		# timber crossbars. Retain the button until the next actual contact.
		if p.jump_pending:wheel_jump_until=tick+15
		if tick-last_paddle_tick>7:
			var braced := false
			for i in p.get_slide_collision_count():
				var touch: KinematicCollision3D = p.get_slide_collision(i)
				if touch.get_collider()==last_paddle and absf(touch.get_position().y-p.global_position.y)<HAND_HEIGHT:
					braced=true
					break
			if not braced:return false
		wheel_jump_until=-1
		wheel_air_heading=(direction.normalized()*.24+toward*.76).normalized()
		_jump_age=0.
		_jump_height=clampf(-25.84-at.y,STANDING_HEIGHT,2.9)
		_jump_duration=.75
		wheel_air_time=.82
		wheel_support=null
		last_paddle_tick=-100
		_set_mode("")
	wheel_air_time=maxf(0.,wheel_air_time-dt)
	p.platform_floor_layers=0
	p.platform_on_leave=CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	var horizontal := wheel_air_heading*RUN_JUMP_SPEED
	p.velocity.x=horizontal.x
	p.velocity.z=horizontal.z
	# Last tick's ceiling flag can belong to the wheel rim during a buffered
	# takeoff. Re-evaluate ceilings after moving clear of that same collider.
	if _jump_age<_jump_duration*.5 and (_jump_age==0. or not p.is_on_ceiling()):
		var before:=_jump_altitude(_jump_age)
		_jump_age+=dt
		p.velocity.y=(_jump_altitude(_jump_age)-before)/dt
	else:
		_jump_age=_jump_duration
		p.velocity.y-=8.*_jump_height/(_jump_duration*_jump_duration)*dt
	# Only the wheel bar immediately beside the takeoff foot is ignored.
	# The player can still land on the sill and collide with every mill wall.
	p.add_collision_exception_with(last_paddle)
	p.move_and_slide()
	p.remove_collision_exception_with(last_paddle)
	if (p.is_on_floor() and p.velocity.y<=0.) or at.z> -124.12:
		wheel_air_time=0.
	return true

func _steady_on_platform(p:CharacterBody3D, direction:Vector3, jumping:bool) -> void:
	if floor_layers<0: floor_layers=p.platform_floor_layers
	p.platform_floor_layers=floor_layers
	if _carry_wheel(p,jumping): return
	if not direction.is_zero_approx() or jumping or not p.is_on_floor() or mode.begins_with("edge_"):
		support=null
		return
	var platform_motion:=p.get_platform_velocity()
	if not is_instance_valid(support) and Vector2(platform_motion.x,platform_motion.z).length_squared()<0.01: return
	var at:=p.global_position
	var below:=_ray(p,at+Vector3.UP*0.24,at-Vector3.UP*0.45)
	var body:=below.get("collider") as AnimatableBody3D
	if not is_instance_valid(body):
		support=null
		return
	if support!=body or body.to_global(standing_at).distance_squared_to(at)>1.5:
		support=body
		standing_at=body.to_local(at)
	# The original whirlpool has a distant pivot. Carry a resting foot in the
	# platform's frame so the physics solver cannot slide it outward each turn.
	p.platform_floor_layers=0
	var shift:=body.to_global(standing_at)-at
	if shift.length_squared()>0.0000001:
		p.add_collision_exception_with(body)
		var obstruction:=p.move_and_collide(shift)
		p.remove_collision_exception_with(body)
		if obstruction: standing_at=body.to_local(p.global_position)
	p.velocity.x=0.0
	p.velocity.z=0.0

func begin_air_strike(p:CharacterBody3D, weapon:String) -> bool:
	if is_striking():return true
	if p.is_on_floor() or not mode.is_empty():return false
	if charge_remaining>.001:
		_fallback_hit=false
		_set_mode("air_swing")
		return true
	_set_mode(weapon+"_jump_strike")
	charge_remaining=STRIKE_RECHARGE
	p.velocity=Vector3.UP*STRIKE_LIFT
	return true

func charge_fraction() -> float:
	return clampf(1.0-charge_remaining/STRIKE_RECHARGE,0,1)

func is_striking() -> bool:
	return Melee.is_ground_clip(mode) or mode=="air_swing" or mode.ends_with("_jump_strike") or mode.ends_with("_jump_strike_land")

func timeline_clip() -> bool:
	return mode=="pole_plant" or is_striking()

func _air_strike(p, direction:Vector3, dt:float) -> void:
	if mode.ends_with("_land"):
		p.velocity.x=move_toward(p.velocity.x,0,19.0*dt)
		p.velocity.z=move_toward(p.velocity.z,0,19.0*dt)
		p.velocity.y=-.2
		p.move_and_slide()
		if elapsed>=9.0/30.0 or not p.is_on_floor():_set_mode("")
		return
	# Native state 23 rebuilds horizontal speed from input during the upswing.
	# Full forward input reaches ordinary jump speed within four game frames.
	var planar:=Vector2(p.velocity.x,p.velocity.z).move_toward(Vector2(direction.x,direction.z)*RUN_JUMP_SPEED,52.0*dt)
	p.velocity.x=planar.x
	p.velocity.z=planar.y
	p.velocity.y=-STRIKE_DROP if elapsed>=STRIKE_RAISE_TIME else p.velocity.y-STRIKE_GRAVITY*dt
	_push_off_character(p,dt)
	p.move_and_slide()
	if p.is_on_floor():
		_set_mode(mode+"_land")
		p.velocity.x*=.25
		p.velocity.z*=.25
		p.get_parent().landed_strike(p.peer_id)

func advance(p, dt: float, staff: bool, water: Dictionary) -> void:
	elapsed+=dt
	if not mode.ends_with("_jump_strike"):
		charge_remaining=maxf(0,charge_remaining-dt)
	lockout=maxf(0.0,lockout-dt)
	var direction := Vector3(p.direction.x,0,p.direction.y)
	var carrying:bool=p.get_parent().quests.carrier()==p.peer_id
	if carrying:
		p.jump_pending=false
		if p.climb_axis>=0.:direction=Vector3.ZERO
	_steady_on_platform(p,direction,p.jump_pending)
	var before: Vector3 = p.global_position
	if carrying:
		_set_mode("")
		p.velocity.x=direction.x*CHURN_SPEED
		p.velocity.z=direction.z*CHURN_SPEED
		p.velocity.y=-.2 if p.is_on_floor() else p.velocity.y-p.GRAVITY*dt
		p.move_and_slide()
	elif _jump_to_mill(p,direction,dt):
		pass
	elif Melee.is_ground_clip(mode):
		melee.advance(p,direction,dt)
	elif mode.ends_with("_jump_strike") or mode.ends_with("_jump_strike_land"):
		_air_strike(p,direction,dt)
	elif mode=="air_swing":
		_ground_and_air(p,direction,staff,dt)
		_push_off_character(p,dt)
		p.move_and_slide()
		if elapsed>=.13 and not _fallback_hit:
			_fallback_hit=true
			p.get_parent().air_strike_impact(p.peer_id)
		if p.is_on_floor() or elapsed>=20.0/30.0:_set_mode("")
	elif mode=="edge_pullup":
		_pull(p)
	elif mode in ["edge_idle","edge_left","edge_right"]:
		_hold(p,direction,dt)
	elif (lockout<=0 or mode.begins_with("water_")) and _water(p,direction,water,dt):
		pass
	else:
		var vault: bool = p.jump_pending and p.is_on_floor() and staff and p.vault_ready and p.sampled_speed>1.8 and direction.length_squared()>0.24
		if mode!="pole_plant" and vault:
			_set_mode("pole_plant")
			pole_lifted=false
			forward=direction.normalized()
		if mode=="pole_plant":
			if pole_lifted:
				p.velocity.y-=p.GRAVITY*dt
			elif elapsed>=POLE_CONTACT_TIME:
				pole_lifted=true
				p.velocity=forward*VAULT_SPEED+Vector3.UP*VAULT_LIFT
			else:
				# The pole is planted here even when the input arrived at the last inch of a ledge.
				p.velocity=Vector3.DOWN*0.2
		else:
			_ground_and_air(p,direction,staff,dt)
		if not _try_grab(p,direction):
			_push_off_character(p,dt)
			p.move_and_slide()
			if mode=="pole_plant" and pole_lifted and (p.is_on_floor() or p.is_on_wall()):
				if p.is_on_floor() and direction.length_squared()<0.001:
					p.velocity.x=0.0
					p.velocity.z=0.0
				_set_mode("")
	if not is_striking() and not mode.begins_with("edge") and direction.length_squared()>0.01:
		p.rotation.y=lerp_angle(p.rotation.y,atan2(-direction.x,-direction.z),minf(12.0*dt,1.0))
	if is_instance_valid(wheel_support):wheel_foot=wheel_support.to_local(p.global_position)
	p.jump_pending=false
	p.grounded=p.is_on_floor()
	# Contact with a wall can consume the entire requested motion. Animate only actual travel.
	var movement: Vector3 = p.global_position-before
	p.sampled_speed=Vector2(movement.x,movement.z).length()/maxf(dt,.0001)
	if mode in ["water_wade","water_deep"]:
		# Passive drift moves the capsule but does not drive a walking cycle.
		var flow: Vector3 = water.get("flow",Vector3.ZERO)
		var relative_motion := Vector2(movement.x,movement.z)/maxf(dt,.0001) - Vector2(flow.x,flow.z)
		p.sampled_speed = maxf(0.,relative_motion.dot(p.direction.normalized()))
	elif not mode.begins_with("edge_"):
		p.sampled_speed=minf(p.sampled_speed,Vector2(p.velocity.x,p.velocity.z).length())

func _ground_and_air(p, direction:Vector3, staff:bool, dt:float) -> void:
	var speed:float=GAITS.data.walk_weapon
	var armed:bool=p.get_parent().has_equipped_weapon(p.peer_id)
	if p.sneaking:speed=SNEAK_SPEED
	elif staff and p.vault_ready:speed=GAITS.data.pole_ready
	elif p.running:speed=ARMED_RUN_SPEED if armed else GAITS.data.run_no_weapon

	var grounded:bool=p.is_on_floor()
	var tick:=Engine.get_physics_frames()
	var running_takeoff:bool=p.running and p.sampled_speed>=ARMED_RUN_SPEED*.85 and direction.length_squared()>.64
	var standing_takeoff:bool=direction.is_zero_approx() and p.sampled_speed<.12
	var takeoff:bool=grounded and p.jump_pending and armed and not p.vault_ready and not p.sneaking and (standing_takeoff or running_takeoff)
	# Climbing, a strike, water or a ledge can take ownership on the next tick.
	# These all bypass this branch, so releasing a ladder cannot resume an old jump.
	var running_jump:=takeoff or (not grounded and _running_jump_tick==tick-1)
	if running_jump:
		_running_jump_tick=tick
		speed=RUN_JUMP_SPEED
	if takeoff:
		p.velocity.x=direction.x*speed
		p.velocity.z=direction.z*speed
		_jump_age=0.
		_jump_height=STANDING_HEIGHT if standing_takeoff else RUN_JUMP_HEIGHT
		_jump_duration=STANDING_TIME if standing_takeoff else RUN_JUMP_TIME
	else:
		p.velocity.x=move_toward(p.velocity.x,direction.x*speed,22*dt)
		p.velocity.z=move_toward(p.velocity.z,direction.z*speed,22*dt)
	if running_jump and (takeoff or not p.is_on_ceiling()) and _jump_age<_jump_duration*.5:
		var then:=_jump_altitude(_jump_age)
		_jump_age+=dt
		p.velocity.y=(_jump_altitude(_jump_age)-then)/dt
	elif running_jump:
		_jump_age=_jump_duration
		p.velocity.y-=8.*_jump_height/(_jump_duration*_jump_duration)*dt
	elif grounded:
		p.velocity.y=p.JUMP_VELOCITY if p.jump_pending else -.2
	else:
		p.velocity.y-=p.GRAVITY*dt

func _jump_altitude(time:float)->float:
	var index:=clampf(time*20./_jump_duration,0.,10.)
	return _jump_height*lerpf(ARMED_JUMP_RISE[floori(index)],ARMED_JUMP_RISE[ceili(index)],fposmod(index,1.))/STANDING_HEIGHT

func clip(staff: bool) -> String:
	match mode:
		"air_swing": return "R2L_swing_start"
		"water_wade","water_deep": return "trudge_water" + ("_weapon" if staff else "_no_weapon")
		"water_drown": return "death_water"
		_: return mode


