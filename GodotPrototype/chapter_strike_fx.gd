extends Node3D
## Native FX02 definitions. Dream World equips all three sword scrolls at level start.
const IMPACTS := preload("res://strike_fx/impacts.json")
const UNIT := .017
# Bilbo's landing CHARANIM emits its projectile at source frame 1.
var age := -1.0/30.0
var definition:Dictionary
var parts:Array[Dictionary]=[]
var duration:=0.
var dream_sting:=false

func configure(weapon:String, yaw:float, audible:bool) -> void:
	definition=IMPACTS.data[weapon]
	dream_sting=weapon=="dream_sting"
	rotation.y=yaw
	var rng:=RandomNumberGenerator.new()
	rng.seed=1953
	for row:Dictionary in definition.elements:
		var mesh:Mesh
		if row.kind=="SHOK":mesh=_shockwave(row)
		elif row.kind=="CYLN":mesh=_cylinder(row)
		else:mesh=QuadMesh.new()
		var mat:=StandardMaterial3D.new()
		mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode=BaseMaterial3D.BLEND_MODE_ADD if row.blend==1 else BaseMaterial3D.BLEND_MODE_MIX
		mat.cull_mode=BaseMaterial3D.CULL_DISABLED
		mat.vertex_color_use_as_albedo=true
		mat.depth_draw_mode=BaseMaterial3D.DEPTH_DRAW_DISABLED
		mat.albedo_texture=load("res://strike_fx/"+definition.textures[int(row.texture)])
		var count:=int(row.get("count",1))
		var inst:=MultiMesh.new()
		inst.transform_format=MultiMesh.TRANSFORM_3D
		inst.use_colors=true
		inst.mesh=mesh
		inst.instance_count=count
		inst.visible_instance_count=0
		var draw:=MultiMeshInstance3D.new()
		draw.multimesh=inst
		draw.material_override=mat
		draw.custom_aabb=AABB(Vector3.ONE*-13,Vector3.ONE*26)
		draw.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(draw)
		var particles:Array=[]
		if row.kind=="SPEM":
			for i in count:
				var v:=Vector3.ZERO
				for axis in 3:v[axis]=rng.randf_range(row.v0[axis],row.v1[axis])*UNIT
				var birth:=lerpf(row.birth,row.end,(i+rng.randf())/count)
				var at:=Vector3.ZERO
				for axis in 3:
					var track:int=row.tracks[6+axis]
					at[axis]=_value(definition.tracks[str(track)],birth) if track>=0 else float(row.base[6+axis])
				at.z*=-1.0
				v.z*=-1.0
				particles.append([birth,v,rng.randf_range(row.spin[0],row.spin[1]),at*UNIT])
		parts.append({"row":row,"inst":inst,"particles":particles,"material":mat})
		# Two third-tier cylinders use FLT_MAX and fade to zero on their final key.
		var end:float=row.end
		if end>1e6:
			end=0.
			for track:int in row.tracks:
				if track>=0:end=maxf(end,definition.tracks[str(track)].back()[0])
		duration=maxf(duration,end+float(row.get("life",0)))
	if audible:
		var impact:=AudioStreamPlayer3D.new()
		var cue:="stickjumpattack_lvl01" if weapon=="staff" else ("stingjumpattack_lvl03" if weapon=="dream_sting" else "stingjumpattack_lvl01")
		impact.stream=load("res://strike_fx/%s.ogg" % cue)
		impact.max_distance=36
		add_child(impact)
		get_tree().create_timer(1.0/30.0).timeout.connect(impact.play)
		duration=maxf(duration,impact.stream.get_length())
	add_to_group("weapon_impact")

func _process(dt:float) -> void:
	age+=dt
	if age>duration:
		queue_free()
		return
	var camera:=get_viewport().get_camera_3d()
	if not camera:return
	var facing:=global_basis.inverse()*camera.global_basis
	for part:Dictionary in parts:
		var row:Dictionary=part.row
		var inst:MultiMesh=part.inst
		if age<row.birth or (age>=row.end and row.kind!="SPEM"):
			inst.visible_instance_count=0
			continue
		if row.has("scroll"):
			part.material.uv1_offset=Vector3(row.scroll[0]*age,row.scroll[1]*age,0)
		var values:Array=row.base.duplicate()
		for i in values.size():
			var channel:int=row.tracks[i]
			if channel>=0:values[i]=_value(definition.tracks[str(channel)],age)
		var size:=Vector3(values[0],values[1],values[2])*UNIT
		var rotation3:=Vector3(values[3],values[4],values[5])
		var offset:=Vector3(values[6],values[7],-values[8])*UNIT
		var color:=Color(values[9],values[10],values[11],values[12])
		if dream_sting and row.kind=="SHOK":
			# Screen-space calibration against the PC strike on the meadow. The
			# native ring first emerges beneath the flash, then fades with the FXO track.
			color.a*=lerpf(.065,.36,smoothstep(.25,.61,age))
		if row.kind=="SPEM":
			_particles(part,facing)
			continue
		var basis:=Basis.from_euler(rotation3)
		if row.kind=="SPRT":basis=facing*Basis(Vector3.BACK,rotation3.z)
		inst.set_instance_transform(0,Transform3D(basis.scaled_local(size),offset))
		inst.set_instance_color(0,color)
		inst.visible_instance_count=1

func _particles(part:Dictionary, facing:Basis) -> void:
	var row:Dictionary=part.row
	var count:=0
	for particle:Array in part.particles:
		var t:=age-float(particle[0])
		if t<0 or t>=row.life:continue
		var u:float=t/row.life*(row.keys.size()-1)
		var a:Array=row.keys[floori(u)]
		var b:Array=row.keys[ceili(u)]
		var size:=UNIT*lerpf(a[1],b[1],fposmod(u,1))
		var pos:Vector3=particle[3]+particle[1]*t+Vector3.DOWN*.5*row.gravity*UNIT*t*t
		var basis:=facing*Basis(Vector3.BACK,t*float(particle[2]))
		part.inst.set_instance_transform(count,Transform3D(basis.scaled_local(Vector3(size,size,1)),pos))
		part.inst.set_instance_color(count,_color(a[0]).lerp(_color(b[0]),fposmod(u,1)))
		count+=1
	part.inst.visible_instance_count=count

func _value(keys:Array, time:float)->float:
	if time<=keys[0][0]: return keys[0][1]
	for i in range(1,keys.size()):
		var a:Array=keys[i-1]
		var b:Array=keys[i]
		if time>b[0]:continue
		var t:=inverse_lerp(a[0],b[0],time)
		if a.size()==2:return lerpf(a[1],b[1],t)
		var t2:=t*t
		var t3:=t2*t
		return (2*t3-3*t2+1)*a[1]+(t3-2*t2+t)*a[2]+(-2*t3+3*t2)*b[1]+(t3-t2)*b[2]
	return keys.back()[1]

func _color(bytes:Array)->Color:
	return Color8(int(bytes[2]),int(bytes[1]),int(bytes[0]),int(bytes[3]))

func _cylinder(row:Dictionary)->ArrayMesh:
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for k in range(int(row.segments)+1):
		var u:=float(k)/int(row.segments)
		var axis:=Vector3(cos(TAU*u),0,sin(TAU*u))
		for side in 2:
			var radius:=.5*(float(row.bottom) if side==0 else float(row.top))
			surface.set_color(_color(row.edge_colors[1-side]))
			surface.set_uv(Vector2(u*row.tile,(1.-float(side))*row.tile_v))
			surface.add_vertex(axis*radius+Vector3.UP*(float(side)-.5))
	return surface.commit()

func _shockwave(row:Dictionary)->ArrayMesh:
	# PC SHOKs have either a flat strip or a four-ring diamond cross-section.
	# Both place the second packed colour on the outer edge.
	var surface:=SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outer:=_color(row.edge_colors[1])
	var inner:=_color(row.edge_colors[0])
	var crest:=outer.lerp(inner,row.crest_mix)
	var colors:=[outer,crest,inner,crest]
	var ridge_radius:=.5*(1.-float(row.crest_width))
	var radii:=[.5,ridge_radius,.5*(1.-float(row.inner)),ridge_radius]
	var heights:=[0.,.5,0.,-.5]
	var v:=[0.,float(row.crest_mix),1.,float(row.crest_mix)]
	if row.flat:
		colors=[outer,inner]
		radii=[.5,.5*(1.-float(row.inner))]
		heights=[0.,0.]
		v=[0.,1.]
	var rings:=colors.size()
	var sides:=int(row.segments)
	for ring in rings:
		for k in range(sides+1):
			var u:float=(k+.5*(ring%2))/sides
			var angle:=TAU*u
			surface.set_color(colors[ring])
			var vertex:=Vector3(sin(angle)*radii[ring],heights[ring],cos(angle)*radii[ring])
			var uv:=Vector2(-u*row.tile,v[ring]*row.tile_v)
			if row.planar_uv:uv=Vector2((vertex.x+.5)*row.tile,(vertex.z+.5)*row.tile_v)
			surface.set_uv(uv)
			surface.add_vertex(vertex)
	for ring in (1 if row.flat else 4):
		for k in sides:
			var a:=ring*(sides+1)+k
			var b:=((ring+1)%4)*(sides+1)+k
			for idx:int in [a,b,a+1,a+1,b,b+1]:surface.add_index(idx)
	return surface.commit()
