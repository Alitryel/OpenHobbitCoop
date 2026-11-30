extends Node3D
## Each viewer samples the same replicated bodies. Cosmetic wakes need no extra
## RPC and a player joining in the water does not produce a false entry splash.
const RING := preload("res://ch01_world/water_effects/waterring.png")
const FOOT := preload("res://ch01_world/water_effects/footsplash.json")
const SMALL := preload("res://ch01_world/water_effects/bilbo_splash_small.json")
const LARGE := preload("res://ch01_world/water_effects/bilbo_splash_large.json")
const Splash := preload("res://ch01_world/splash.gd")
const LIFE := 1.45
const MAX_RINGS := 32
const MAX_POND_WAVES := 12

var _chapter
var _ponds: Array[MeshInstance3D] = []
var _bodies := {}
var _rings: Array[Dictionary] = []
var _ring_mesh := PlaneMesh.new()
var _seed := 0

func setup(chapter) -> void:
	_chapter=chapter
	chapter.world.add_child(self)
	_ring_mesh.size=Vector2.ONE
	for row in preload("res://ch01_world/pond_surfaces.json").data:
		_ponds.append(chapter.world.get_node(str(row.name)+"WaterSurface"))

func _physics_process(dt:float)->void:
	if not is_visible_in_tree():
		if not _bodies.is_empty() or not _rings.is_empty():
			_bodies.clear()
			for ring in _rings:ring.node.queue_free()
			_rings.clear()
		return
	for peer in _bodies.keys():
		if not _chapter.players.has(peer) or _chapter.zones.get(peer)!=_chapter.OUTDOORS:_bodies.erase(peer)
	for peer:int in _chapter.players:
		if _chapter.zones.get(peer)==_chapter.OUTDOORS:_track(peer,_chapter.players[peer],dt)
	_advance_rings(dt)
	for pond in _ponds:_disturb_surface(pond)

func _track(peer:int,body:Node3D,dt:float)->void:
	var feet:=body.global_position
	var water:Dictionary=_chapter.water_for(peer,feet)
	var wet:bool=not water.is_empty() and feet.y<float(water.surface)-.14
	var record:Dictionary=_bodies.get(peer,{})
	if record.is_empty() or Vector3(record.at).distance_squared_to(feet)>9.:
		_bodies[peer]={"at":feet,"wet":wet,"step":0.,"delay":0.,"fall":0.}
		return
	var travel:=feet-Vector3(record.at)
	var vertical:=travel.y/dt
	if wet:
		var surface:=Vector3(feet.x,float(water.surface)+float(water.wave_height),feet.z)
		var flow:Vector3=water.flow
		if not record.wet:
			var impact:float=maxf(-vertical,-float(record.fall))
			var strength:=clampf(.55+impact*.12,.55,1.55)
			_emit(peer,surface,water,strength,LARGE if impact>3.4 else SMALL)
			record.step=0.;record.delay=.24
		else:
			record.delay=maxf(0.,float(record.delay)-dt)
			var relative:Vector3=(travel-flow*dt).slide(Vector3.UP)
			record.step+=relative.length()
			if float(record.step)>=.62 and float(record.delay)<=0. and body.traversal.mode!="water_drown":
				var strength:=clampf(relative.length()/dt*.19,.28,.78)
				_emit(peer,surface,water,strength,FOOT)
				record.step=0.;record.delay=.17
	else:
		record.step=0.
	record.fall=vertical
	record.at=feet
	record.wet=wet

func pebble_contact(at:Vector3,strength:float)->void:
	var water:Dictionary=_chapter.water_physics.sample(_chapter.world,at-Vector3.UP*.10,_chapter.level_time)
	if not water.is_empty():_emit(0,at,water,strength,FOOT)

func _emit(peer:int,at:Vector3,water:Dictionary,strength:float,cue:JSON)->void:
	if water.splash:
		var spray:=Splash.new()
		add_child(spray)
		spray.global_position=at
		_seed+=1
		spray.start(cue,peer+_seed,clampf(strength,.55,1.10))
	if water.response<=0.:return
	if _rings.size()>=MAX_RINGS:
		var oldest:Dictionary=_rings.pop_front()
		oldest.node.queue_free()
	var draw:=MeshInstance3D.new()
	draw.mesh=_ring_mesh
	draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=StandardMaterial3D.new()
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode=BaseMaterial3D.CULL_DISABLED
	material.albedo_texture=RING
	material.render_priority=34
	draw.material_override=material
	add_child(draw)
	draw.global_position=at+Vector3.UP*.04
	_rings.append({"peer":peer,"node":draw,"material":material,"at":at,"flow":water.flow,
		"amplitude":float(water.response)*strength,"strength":strength,"age":0.})

func _advance_rings(dt:float)->void:
	for i in range(_rings.size()-1,-1,-1):
		var r:Dictionary=_rings[i]
		r.age+=dt
		if float(r.age)>=LIFE:
			r.node.queue_free()
			_rings.remove_at(i)
			continue
		r.at+=Vector3(r.flow)*dt
		r.node.global_position=Vector3(r.at)+Vector3.UP*.045
		var radius:float=.20+1.14*float(r.age)
		r.node.scale=Vector3(radius*2.57,1.,radius*2.57)
		var a:float=(1.-float(r.age)/LIFE)*float(r.strength)*.60
		r.material.albedo_color=Color(.80,.94,1.,a)

func _disturb_surface(pond:MeshInstance3D)->void:
	var shader:ShaderMaterial=pond.mesh.material
	shader.set_shader_parameter("water_time",_chapter.level_time)
	var wake:=PackedVector4Array()
	var half:Vector2=pond.mesh.size*.5
	for i in range(_rings.size()-1,-1,-1):
		var ring:Dictionary=_rings[i]
		var at:=pond.to_local(ring.at)
		if absf(at.x)>half.x+2. or absf(at.z)>half.y+2. or absf(at.y)>1.:continue
		wake.append(Vector4(at.x,at.z,ring.age,ring.amplitude))
		if wake.size()==MAX_POND_WAVES:break
	shader.set_shader_parameter("wake_count",wake.size())
	if not wake.is_empty():
		wake.resize(MAX_POND_WAVES)
		shader.set_shader_parameter("wakes",wake)
