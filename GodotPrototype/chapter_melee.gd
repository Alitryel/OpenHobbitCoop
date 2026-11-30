extends RefCounted
## Native state 16. The server moves the capsule and tests the authored Pain events.
const TRACKS := preload("res://ch01_actors/bilbo_melee.json")
const Arms := preload("res://party_arms/weapons.gd")
const OPEN := "L2R_swing_start"
const RETURN := "L2R_swing_start_2_Idle"
const FOLLOW := "R2L_swing"
const FOLLOW_RETURN := "L_2_Idle"
const SPIN := "L2R_spin"
# Displacement sampled at successive PC gameplay ticks with W held in CH00.
# Distances are measured from the last run tick; recovery ends with a planted foot.
const LUNGE := [0.,.117,.487,.865,1.067,1.19,1.30,1.39,1.47,1.54,1.61]
const SETTLE := [0.,.052,.091,.113,.103,.071,.001,-.116,-.232,-.317,-.355]
var queued := false
var struck := {}
var direction := Vector3.ZERO
var carried_speed := 0.0
var awaiting_step := false
var weapon := "sting"
var sphere := SphereShape3D.new()
var shaft := CapsuleShape3D.new()
var last_edge := PackedVector3Array()

static func is_ground_clip(clip:String) -> bool:
	return Arms.is_axe_clip(clip) or TRACKS.data.has(clip)

static func rate(clip:String) -> float:
	return 1.9 if clip in [OPEN,FOLLOW] else 1.5

static func duration(clip:String) -> float:
	if clip==Arms.AXE_SWING:return (int(Arms.DWARF.data.frames)-1)/30.
	if clip==Arms.AXE_FOLLOW:return Arms.BALIN_MOVES.get_animation("Crosscut").length
	if clip==Arms.AXE_FINISH:return Arms.BALIN_MOVES.get_animation("Overhead").length
	return (TRACKS.data[clip].root.size()-1)/(30.0*rate(clip))

static func vector(values:Array) -> Vector3:
	return Vector3(values[0],values[1],values[2])

static func sample(keys:Array, frame:float) -> Vector3:
	var f:=clampf(frame,0,keys.size()-1)
	return vector(keys[floori(f)]).lerp(vector(keys[ceili(f)]),f-floorf(f))

static func _distance(keys:Array, progress:float) -> float:
	var t:=clampf(progress,0,1)*(keys.size()-1)
	return lerpf(keys[floori(t)],keys[ceili(t)],t-floorf(t))

static func _stroke_distance(clip:String, seconds:float) -> float:
	if clip==Arms.AXE_SWING:
		# SwingAxe includes both the outward cut and its recovery in one clip.
		# Carry the running step through the first sweep, then plant the foot.
		var frame:=seconds*float(Arms.DWARF.data.fps)
		const FIRST_SWEEP_END:=14.0
		if frame<=FIRST_SWEEP_END:return _distance(LUNGE,frame/FIRST_SWEEP_END)
		var recovery_frames:=float(Arms.DWARF.data.frames)-1.0-FIRST_SWEEP_END
		return float(LUNGE.back())+_distance(SETTLE,(frame-FIRST_SWEEP_END)/recovery_frames)
	if clip in [Arms.AXE_FOLLOW,Arms.AXE_FINISH]:
		var contact:=17./30.
		if seconds<=contact:return _distance(LUNGE,seconds/contact)
		return float(LUNGE.back())+_distance(SETTLE,(seconds-contact)/(duration(clip)-contact))
	var keys:Array=SETTLE if clip in [RETURN,FOLLOW_RETURN] else LUNGE
	return _distance(keys,seconds/duration(clip))

func start(p, staff:bool) -> void:
	weapon="staff" if staff else ("sting" if str(p.companion).is_empty() else str(p.companion))
	direction=Vector3(p.direction.x,0,p.direction.y).normalized()
	carried_speed=clampf(p.sampled_speed/p.traversal.ARMED_RUN_SPEED,0,1)
	awaiting_step=carried_speed<float(p.traversal.GAITS.data.walk_weapon)/p.traversal.ARMED_RUN_SPEED
	if not direction.is_zero_approx():p.rotation.y=atan2(-direction.x,-direction.z)
	queued=false
	struck.clear()
	last_edge.clear()
	p.traversal._set_mode(Arms.AXE_SWING if weapon in ["dwarf","miller"] else OPEN)
	if p.get_parent().has_method("ground_swing_sound"):p.get_parent().ground_swing_sound(p.peer_id)

func advance(p, input:Vector3, dt:float) -> void:
	var tr=p.traversal
	var clip:String=tr.mode
	var length:=duration(clip)
	var travel:=_stroke_distance(clip,tr.elapsed)-_stroke_distance(clip,tr.elapsed-dt)
	# The button event can arrive a physics tick before the first movement
	# sample (or before the guest's movement packet). Accept that initial
	# direction during wind-up and carry one walking step through the cut.
	if awaiting_step:
		if tr.elapsed>.10:
			awaiting_step=false
		elif not input.is_zero_approx():
			direction=input.normalized()
			p.rotation.y=atan2(-direction.x,-direction.z)
			var walk_fraction:float=tr.GAITS.data.walk_weapon/tr.ARMED_RUN_SPEED
			carried_speed=maxf(carried_speed,walk_fraction*minf(input.length(),1.))
			awaiting_step=false
	# Input released during the PC stroke stops its physical travel. A stationary
	# strike retains all skeletal translation while the gameplay origin stays put.
	if input.is_zero_approx():carried_speed=0.0
	var velocity:=direction*travel*carried_speed/dt
	p.velocity=Vector3(velocity.x,-.2 if p.is_on_floor() else p.velocity.y-p.GRAVITY*dt,velocity.z)
	p.move_and_slide()
	var frame:float=tr.elapsed*30.*rate(clip)
	if Arms.MODELS.has(weapon):
		_role_contacts(p,clip,tr.elapsed)
	else:_contacts(p,clip,frame)
	if tr.mode!=clip:return
	if tr.elapsed+0.00001<length and p.is_on_floor():return
	var next:=""
	if p.is_on_floor():
		match clip:
			Arms.AXE_SWING:
				if queued:next=Arms.AXE_FOLLOW if weapon=="dwarf" else Arms.AXE_SWING
			Arms.AXE_FOLLOW:next=Arms.AXE_FINISH if queued else ""
			Arms.AXE_FINISH:next=Arms.AXE_SWING if queued else ""
			OPEN: next=FOLLOW if queued else RETURN
			FOLLOW: next=SPIN if queued else FOLLOW_RETURN
			SPIN: next=""
			RETURN,FOLLOW_RETURN:
				if queued:next=OPEN
	queued=false
	struck.clear()
	last_edge.clear()
	tr._set_mode(next)
	if clip==Arms.AXE_SWING and next==clip:tr.elapsed=0.
	if (next in [FOLLOW,SPIN,OPEN] or Arms.is_axe_clip(next)) and p.get_parent().has_method("ground_swing_sound"):
		p.get_parent().ground_swing_sound(p.peer_id)

func _role_contacts(p,clip:String,elapsed:float) -> void:
	var frame:=elapsed*30.
	if Arms.is_axe_clip(clip):
		# The two new moves are frames 0–25 and 25–74 of the warrior attack.
		# Only the outward sweeps may deal damage. Recovery cannot hit again.
		var cutting:=frame>=8. and frame<=14. or frame>=20. and frame<=25.
		if clip==Arms.AXE_FOLLOW:cutting=frame>=15. and frame<=21.
		if clip==Arms.AXE_FINISH:cutting=frame>=14. and frame<=21.
		if not cutting:
			last_edge.clear()
			return
	else:
		var events:Array=TRACKS.data[clip].events
		var source_frame:=frame*rate(clip)
		if events.is_empty() or source_frame<float(events[0].begin) or source_frame>float(events[0].begin)+events[0].centres.size()-1:
			last_edge.clear()
			return
	var scene:Node=p.get_parent()
	var field:bool=not scene.mission_handles_melee()
	if field and not scene.field_melee_enabled(p.peer_id):return
	var motion=scene.actor_motion.get(p.peer_id)
	if not motion or motion.signature_role!=weapon:return
	var edge:PackedVector3Array=motion.role_strike_segment(clip,elapsed)
	if edge.size()!=2:return
	var q:=PhysicsShapeQueryParameters3D.new()
	q.collision_mask=16 if field else 5
	q.collide_with_areas=field
	q.exclude=[p.get_rid()]
	var previous:=edge if last_edge.is_empty() else last_edge
	var steps:=clampi(ceili(previous[1].distance_to(edge[1])/.14),1,12)
	last_edge=edge
	for i in range(1,steps+1):
		var fraction:=float(i)/steps
		var start:=previous[0].lerp(edge[0],fraction)
		var end:=previous[1].lerp(edge[1],fraction)
		var span:=end-start
		if span.length_squared()<.00001:continue
		shaft.radius=.14 if weapon!="gardener" else .105
		shaft.height=span.length()+2.*shaft.radius
		q.shape=shaft
		q.transform=Transform3D(Basis(Quaternion(Vector3.UP,span.normalized())),(start+end)*.5)
		for hit in p.get_world_3d().direct_space_state.intersect_shape(q,24):
			var id:String=hit.collider.get_meta("melee_target","")
			if id.is_empty() or struck.has(id):continue
			struck[id]=true
			scene.ground_melee_contact(p.peer_id,id)
			if not p.controls_enabled:return

func _contacts(p, clip:String, frame:float) -> void:
	var events:Array=TRACKS.data[clip].events
	if events.is_empty():return
	var scene:Node=p.get_parent()
	if not scene.has_method("ground_melee_contact"):return
	var field:bool=not scene.has_method("mission_handles_melee") or not scene.mission_handles_melee()
	if field:
		if weapon!="staff" or not scene.has_method("field_melee_enabled") or not scene.field_melee_enabled(p.peer_id):return
	var space:PhysicsDirectSpaceState3D=p.get_world_3d().direct_space_state
	var q:=PhysicsShapeQueryParameters3D.new()
	q.shape=sphere
	q.collision_mask=16 if field else 5
	q.collide_with_areas=field
	q.exclude=[p.get_rid()]
	for event:Dictionary in events:
		var t:=frame-float(event.begin)
		if weapon!=event.weapon or t<0 or t>event.centres.size()-1:continue
		var end:Vector3=p.to_global(sample(event.centres,t))
		if field:
			# The small mill jars fit inside the arc traced by the staff tip.
			# Sweep the wood between the hands and each authored impact point.
			var grip:Vector3=p.to_global(Vector3(.12,.82,-.12))
			var span:=end-grip
			shaft.radius=.16
			shaft.height=span.length()+2.*shaft.radius
			q.shape=shaft
			q.transform=Transform3D(Basis(Quaternion(Vector3.UP,span.normalized())),(grip+end)*.5)
		else:
			sphere.radius=event.radius
			q.transform=Transform3D(Basis.IDENTITY,end)
		var contacts:=space.intersect_shape(q,24)
		if field:
			q.shape=sphere
			sphere.radius=event.radius
			q.transform=Transform3D(Basis.IDENTITY,end)
			contacts.append_array(space.intersect_shape(q,24))
		for hit:Dictionary in contacts:
			var target:String=hit.collider.get_meta("melee_target","")
			if target.is_empty() or struck.has(target):continue
			struck[target]=true
			scene.ground_melee_contact(p.peer_id,target)
			if not p.controls_enabled:return

