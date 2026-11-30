extends RefCounted

const ROUTES := preload("res://ch01_actors/resident_routines.json")
const MILLER := "CA3DDD8E_6ED56801"
# Distance covered by a planted toe in the native 0.8-second Walk cycle.
const STRIDE_SPEED := 1.75
const WALK_SPEED := 1.30
const TURN_SECONDS := 0.72

var activities := preload("res://ch01_village_activities.gd").new()
var seeking := false
var routes := {}
var bridge_repaired := false
# Only residents actually spoken to need an entry. Values are seconds already
# spent talking, the current line start and its scheduled length.
var clocks: Dictionary = {}

func _point(row:Array) -> Vector3:
	return Vector3(row[0],row[1],row[2])

func setup(actors:Dictionary) -> void:
	activities.setup(actors)
	for guid:String in ROUTES.data:
		var route:Dictionary = ROUTES.data[guid].duplicate()
		var path := Curve3D.new()
		for key in ["start","middle","end"]:
			path.add_point(_point(route[key]))
		if guid==activities.VISITOR:
			path=activities.visitor_path()
			route.home=["Sweep",7.]
			route.stop=["Conversation",11.5]
		var delta := path.get_point_position(1)-path.get_point_position(0)
		route.path = path
		route.out = atan2(-delta.x,-delta.z)
		var end_vector:=path.get_point_position(path.point_count-1)-path.get_point_position(path.point_count-2)
		route.end_yaw=atan2(-end_vector.x,-end_vector.z)
		route.visitor=guid==activities.VISITOR
		route.home_yaw = actors[guid].rotation.y
		route.trip = path.get_baked_length()/WALK_SPEED
		routes[guid] = route

func includes(guid:String) -> bool:
	return guid == MILLER or routes.has(guid)

func _delay(row:Array, seconds:float) -> float:
	return float(row[0])+clampf(seconds-float(row[1]),0.,float(row[2]))

func set_conversation(guid:String, seconds:float, duration:float) -> bool:
	if not includes(guid) and not activities.home.has(guid): return false
	var key:=_clock_key(guid)
	var previous:Array = clocks.get(key,[0.,0.,0.])
	clocks[key] = [_delay(previous,seconds),seconds,maxf(duration,0.),guid]
	return true

func saved_clocks(seconds:float) -> Dictionary:
	var saved := {}
	for guid in clocks:
		saved[guid] = [_delay(clocks[guid],seconds),seconds,0.]
	return saved

func _clock_key(guid:String) -> String:
	if guid==activities.HANNA:return activities.VISITOR
	return guid

func sample(actor:Node3D, guid:String, seconds:float) -> Array:
	var time := seconds
	var talking := false
	var elapsed := 0.
	var key:=_clock_key(guid)
	if clocks.has(key):
		var row:Array = clocks[key]
		time -= _delay(row,seconds)
		elapsed = seconds-float(row[1])
		talking = elapsed>=0. and elapsed<float(row[2])
	var track:Array
	if guid==MILLER: track=_miller(time)
	elif routes.has(guid):track=_stroll(actor,routes[guid],time)
	else:track=activities.resident(actor,guid,time,routes[activities.VISITOR],seeking)
	if talking:
		var row:Array=clocks[key]
		var speaker:String=row[3] if row.size()>3 else key
		if speaker==guid:return ["Conversation",elapsed,1.]
		return ["Idle",elapsed,1.]
	return track

func _miller(time:float) -> Array:
	# His imported facing points at the sawhorse. The work area's pivot is
	# behind him, separate from the visible boards.
	var t := fposmod(time+1.5,20.)
	if bridge_repaired:
		return ["GrabHips",t,1.] if t<6.67 else ["Idle",t-6.67,1.]
	if t < 10.: return ["SandymanSaws",t,1.]
	if t < 14.: return ["ScratchFace",t-10.,1.]
	return ["Idle",t-14.,1.]

func _stroll(actor:Node3D, route:Dictionary, time:float) -> Array:
	var trip:float = route.trip
	var home_hold:float = route.home[1]+3.
	var end_hold:float = route.stop[1]+2.
	var t := fposmod(time+float(route.phase),home_hold+end_hold+trip*2.)
	var outbound:float = route.out
	var end_yaw:float=route.end_yaw
	var inbound := outbound+PI
	var path:Curve3D = route.path
	if t < home_hold:
		var facing:float = route.home_yaw
		_hold(actor,path.get_point_position(0),_hold_yaw(t,home_hold,inbound,facing,outbound))
		return ["Idle",t,1.] if t<2. else [route.home[0],t-2.,1.]
	t -= home_hold
	if t < trip:
		return _walk(actor,path,t,trip,outbound,false)
	t -= trip
	if t < end_hold:
		var end:=path.get_point_position(path.point_count-1)
		var facing:=activities.face(end,activities.home[activities.HANNA]) if route.visitor else end_yaw
		_hold(actor,end,_hold_yaw(t,end_hold,end_yaw,facing,end_yaw+PI))
		if route.visitor:return activities.visitor_turn(t)
		return [route.stop[0],t,1.] if t<float(route.stop[1]) else ["Idle",t-float(route.stop[1]),1.]
	return _walk(actor,path,t-end_hold,trip,inbound,true)

func _hold_yaw(t:float, length:float, incoming:float, facing:float, outgoing:float) -> float:
	if t < TURN_SECONDS: return lerp_angle(incoming,facing,smoothstep(0.,TURN_SECONDS,t))
	return lerp_angle(facing,outgoing,smoothstep(length-TURN_SECONDS,length,t))

func _hold(actor:Node3D, point:Vector3, yaw:float) -> void:
	# A waiting resident's static collider can sleep between turns.
	if actor.position != point: actor.position = point
	if absf(angle_difference(actor.rotation.y,yaw))>.0001: actor.rotation.y = yaw

func _walk(actor:Node3D, path:Curve3D, t:float, trip:float, yaw:float, returning:bool) -> Array:
	var distance := (trip-t if returning else t)*WALK_SPEED
	actor.position = path.sample_baked(distance)
	var ahead:=path.sample_baked(minf(distance+.05,path.get_baked_length()))
	var behind:=path.sample_baked(maxf(distance-.05,0.))
	var tangent:=ahead-behind
	actor.rotation.y=atan2(-tangent.x,-tangent.z)+(PI if returning else 0.) if tangent.length_squared()>.000001 else yaw
	return ["Walk",t*WALK_SPEED/STRIDE_SPEED,WALK_SPEED/STRIDE_SPEED]

