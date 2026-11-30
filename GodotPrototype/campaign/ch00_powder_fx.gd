extends Node3D
## A seekable instance of POWDERKEG_ANI's ExplosionMedium. Particle choices are
## generated once so replay, late joins and seeking all show the same burst.
const EFFECT := preload("res://campaign/ch00/props/powder_fx/effect.json")
var effect:JSON
var looping := false
const METRES := 0.017
var batches: Array = []

func configure(sequence: int, definition: JSON=EFFECT, continuous := false) -> void:
	effect=definition
	looping=continuous
	var base:=effect.resource_path.get_base_dir()+"/"
	var random := RandomNumberGenerator.new()
	random.seed = 18963 + sequence
	for element: Dictionary in effect.data.elements:
		var creature:bool=element.has("channels")
		var particles: Array = []
		var count := int(element.get("count",1))
		var material := StandardMaterial3D.new()
		var texture_name: String=effect.data.textures[int(element.texture)]
		# The PC subtractive pass uses the brightness of an RGB image as a mask.
		if element.blend==-1:texture_name=texture_name.get_basename()+"_dark.png"
		material.albedo_texture=load(base+texture_name)
		material.vertex_color_use_as_albedo = true
		material.render_priority = -3 if element.blend==-1 else (1 if element.blend==1 else -2)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		if element.blend==1:
			material.blend_mode=BaseMaterial3D.BLEND_MODE_ADD
			if not looping and not creature:
				material.albedo_color=Color(.58,.59,.81) if element.kind=="SPRT" else Color(.30,.34,.34)
		elif element.blend==0 and not creature:
			material.albedo_color=Color(.66,.70,.87)
		var mesh:PrimitiveMesh = QuadMesh.new()
		if element.kind=="CYLN":
			var tube:=CylinderMesh.new()
			tube.radial_segments=int(element.sides)
			tube.rings=0
			tube.height=1.0
			tube.top_radius=float(element.top)*.5
			tube.bottom_radius=float(element.bottom)*.5
			tube.cap_top=false
			tube.cap_bottom=false
			mesh=tube
		if element.has("uv_tile"):
			material.uv1_scale=Vector3(element.uv_tile[0],element.uv_tile[1],1)
		mesh.material = material
		var instances:=MultiMesh.new()
		instances.transform_format=MultiMesh.TRANSFORM_3D
		instances.use_colors=true
		instances.mesh=mesh
		instances.instance_count=count
		var draw:=MultiMeshInstance3D.new()
		draw.multimesh=instances
		draw.custom_aabb=AABB(Vector3.ONE*-45,Vector3.ONE*90)
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		if element.kind=="SPEM":
			for n in count:
				var v := Vector3.ZERO
				for axis in 3:
					v[axis] = random.randf_range(element.velocity_min[axis],element.velocity_max[axis])*METRES
				var period:float=element.lifetime if looping else element.emit[1]
				var born:float=lerpf(element.emit[0],period,(n+random.randf())/count)
				var particle := [born,v,random.randf_range(-PI,PI),random.randf_range(element.spin[0],element.spin[1])]
				if creature:
					var dims:=Vector3(element.constants[0],element.constants[1],element.constants[2])
					var origin:=Vector3.ZERO
					if (int(element.flags)&4)!=0:
						origin=Vector3(random.randf()-.5,random.randf()-.5,random.randf()-.5)*dims*METRES
					var rot:=Vector3.ZERO
					for axis in 3:
						rot[axis]=_value(element.channels[3+axis],element.constants[3+axis],born)
						origin[axis]+=_value(element.channels[6+axis],element.constants[6+axis],born)*METRES
					particle[1]=Basis.from_euler(rot)*v
					particle.append(origin)
				particles.append(particle)
		batches.append({"def":element,"particles":particles,"draw":draw,"instances":instances})
	hide()

func _value(channel: int, fallback: float, age: float) -> float:
	if channel < 0: return fallback
	var track:Array=effect.data.tracks[str(channel)]
	for i in range(1,track.size()):
		if age>track[i][0]:continue
		var prior:Array=track[i-1]
		return lerpf(prior[1],track[i][1],clampf(inverse_lerp(prior[0],track[i][0],age),0,1))
	return track.back()[1]

func _color(row:Array) -> Color:
	return Color8(int(row[0]),int(row[1]),int(row[2]),int(row[3]))

func seek(age:float, camera:Camera3D, origin_at_birth:=Callable(), emission_end:=INF) -> void:
	visible=age>=0 and (looping or age<=float(effect.data.get("duration",2.31)))
	if not visible:return
	var faces:=global_basis.inverse()*camera.global_basis
	for batch:Dictionary in batches:
		var e:Dictionary=batch.def
		var inst:MultiMesh=batch.instances
		if e.kind=="PLAN" or e.kind=="CYLN":
			var size:=Vector3.ZERO
			var rotation_radians:=Vector3.ZERO
			var at:=Vector3.ZERO
			var tint:=Color.WHITE
			for axis in 3:
				size[axis]=maxf(.0001,_value(e.channels[axis],e.constants[axis],age)*METRES)
				rotation_radians[axis]=_value(e.channels[3+axis],e.constants[3+axis],age)
				at[axis]=_value(e.channels[6+axis],e.constants[6+axis],age)*METRES
			for channel in 4:
				tint[channel]=clampf(_value(e.channels[9+channel],e.constants[9+channel],age),0,1)
			batch.draw.visible=age>=e.emit[0] and age<e.emit[1] and tint.a>.001
			if batch.draw.visible:
				inst.set_instance_transform(0,Transform3D(Basis.from_euler(rotation_radians).scaled_local(size),at))
				inst.set_instance_color(0,tint)
			continue
		if e.kind=="SPRT":
			batch.draw.visible=age>=e.emit[0] and age<minf(e.emit[1],emission_end)
			if not batch.draw.visible:continue
			var channels: Array=[]
			for i in e.tracks.size():channels.append(_value(int(e.tracks[i]),e.values[i],age))
			var size:=Vector3(maxf(channels[0]*METRES,.001),maxf(channels[1]*METRES,.001),1)
			var roll:=_value(e.channels[5],e.constants[5],age) if origin_at_birth.is_valid() else 0.0
			inst.set_instance_transform(0,Transform3D((faces*Basis(Vector3.BACK,roll)).scaled_local(size),Vector3.ZERO))
			inst.set_instance_color(0,Color(clampf(channels[2],0,1),clampf(channels[3],0,1),clampf(channels[4],0,1),clampf(channels[5],0,1)))
			continue
		var count := 0
		for particle:Array in batch.particles:
			var life:float = age-particle[0]
			if looping:life=fposmod(life,e.lifetime)
			if life<0.0 or life>=e.lifetime:continue
			var born:=age-life
			if origin_at_birth.is_valid() and (born<0.0 or born>=emission_end):continue
			var u:float=life/e.lifetime
			var at:float=u*(e.keys.size()-1)
			var low:Array=e.keys[floori(at)]
			var high:Array=e.keys[ceili(at)]
			var weight:=at-floorf(at)
			var tint:=_color(low[0]).lerp(_color(high[0]),weight)
			if e.blend==0 and not e.has("channels"):tint.a=minf(1.0,tint.a*1.18)
			var size:=maxf(METRES*lerpf(low[1],high[1],weight),.001)
			if e.blend==1 and not looping and not e.has("channels"):size*=1.12
			var pos:Vector3=particle[1]*life+Vector3.DOWN*(e.gravity*METRES*.5*life*life)
			if particle.size()>4:pos+=particle[4]
			if origin_at_birth.is_valid():pos+=to_local(origin_at_birth.call(born))
			if looping or e.has("channels"):pos.y+=e.up*METRES*life*life
			var spin:float=particle[2]+particle[3]*life
			var basis:=faces*Basis(Vector3.BACK,spin)
			inst.set_instance_transform(count,Transform3D(basis.scaled_local(Vector3(size,size,1)),pos))
			inst.set_instance_color(count,tint)
			count+=1
		inst.visible_instance_count=count
		batch.draw.visible=count>0
