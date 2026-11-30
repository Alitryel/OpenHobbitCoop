extends RefCounted

const DATA := preload("res://ch01_world/water_physics.json")
var volumes: Array[Dictionary] = []
var pond_waves := {}
var millrace_surface := PackedVector3Array()

func _init() -> void:
	for triangle in preload("res://ch01_world/millrace_surface.json").data:
		for v in triangle:millrace_surface.append(Vector3(v[0],v[1],v[2]))
	for pond in preload("res://ch01_world/pond_surfaces.json").data:
		pond_waves[pond.name] = pond.waves
	for row in DATA.data:
		var rotation := Vector3(row.r[0],row.r[1],row.r[2]) * PI / 180.0
		var at := Vector3(row.p[0],row.p[1],row.p[2]) * 0.017
		var half := Vector3(row.half[0],row.half[1],row.half[2]) * 0.017
		var local_transform := Transform3D(Basis.from_euler(rotation),at)
		volumes.append({"name":row.name,"to_volume":local_transform.affine_inverse(), "half":half,
			"top":(local_transform * (Vector3.UP * half.y)).y,
			"flow":Vector3(row.flow[0],row.flow[1],row.flow[2])*0.017,
			"splash":row.splash,"response":float(row.response)*.017,"drown":row.drown, "seconds":maxf(0.5, row.seconds)})

# The pressure boxes partly extend beyond the tilted river volume. Use the
# actual render triangles there, so submerged feet never see a strip of air.
func _millrace_y(point:Vector3) -> float:
	for i in range(0,millrace_surface.size(),3):
		var a:=millrace_surface[i]
		var ab:=millrace_surface[i+1]-a
		var ac:=millrace_surface[i+2]-a
		var ap:=point-a
		var det:=ab.x*ac.z-ab.z*ac.x
		if absf(det)<.001:continue
		var b:=(ap.x*ac.z-ap.z*ac.x)/det
		var c:=(ab.x*ap.z-ab.z*ap.x)/det
		if b>=-.0001 and c>=-.0001 and b+c<=1.0001:return a.y+b*ab.y+c*ac.y
	return -INF

func sample(world: Node3D, at: Vector3, clock := 0.0) -> Dictionary:
	var local := world.to_local(at)
	var top := -INF
	var current := Vector3.ZERO
	var interval := 2.0
	var wheel_push := Vector3.ZERO
	var can_drown := false
	var wave_height := 0.0
	var splash := false
	var response := 0.0
	for v in volumes:
		var pos: Vector3 = v.to_volume * local
		var half: Vector3 = v.half
		if absf(pos.x)>half.x or absf(pos.z)>half.z or pos.y>half.y+0.08 or pos.y < -half.y-1.5: continue
		if str(v.name).begins_with("Water_Wheel_Push"):
			# These mill-race boxes apply an outward force. Their upper edges
			# extend above the river and are not a second water surface.
			var boundary := minf(half.x-absf(pos.x),half.z-absf(pos.z))
			var force:Vector3=v.flow*smoothstep(0.,.8,boundary)
			if force.length_squared()>wheel_push.length_squared():wheel_push=force
			continue
		if v.top > top:
			top = v.top
			wave_height = 0.
			for wave in pond_waves.get(v.name,[]):
				if float(wave[0])==0.: continue
				var angle := deg_to_rad(float(wave[1]))
				var along := pos.x*sin(angle)+pos.z*cos(angle)
				wave_height += float(wave[0])*.017*sin(TAU*(along/(float(wave[2])*.017)-clock/float(wave[3])))
		splash = splash or v.splash
		response = maxf(response,v.response)
		can_drown = can_drown or v.drown
		if v.flow.length_squared()>current.length_squared(): current=v.flow
		interval=minf(interval,v.seconds)
	if top == -INF and not wheel_push.is_zero_approx():
		var channel_level := _millrace_y(local)
		if channel_level != -INF and local.y <= channel_level+.08:
			top=channel_level
			can_drown=true
			splash=true
	if top == -INF: return {}
	if not wheel_push.is_zero_approx():
		# The shallow race can be waded against near the paddles. The native
		# full-strength discharge still acts below the wading depth.
		var immersed := smoothstep(.98,1.70,top-local.y)
		var push := wheel_push * lerpf(.105,1.,immersed)
		if push.length_squared()>current.length_squared():current=push
	return {"wave_height":wave_height, "splash":splash, "response":response, "surface":top+world.global_position.y, "flow":current, "drown":can_drown, "seconds":interval}

