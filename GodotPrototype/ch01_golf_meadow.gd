extends Node3D

const Landscape:=preload("res://ch01_golf_landscape.gd")
const GRASS := preload("res://ch01_world/textures/lvl_htown_grass_d.png")
const WOOD := preload("res://ch01_world/textures/lvl_htown_wood_fence_d.png")
const TEES := [Vector3(-8,0,9),Vector3(7,0,-4),Vector3(-7,0,-9)]
const CUPS := [Vector3(7,0,2),Vector3(-6,0,-12),Vector3(-9,0,6)]
const EXIT := Vector3(-12.4,0,17.2)
# Sand sits off the straight line to each cup. Its lip and friction are shared
# by the visible mesh, the golfer's floor and the ball simulation.
const BUNKERS := [Vector4(4.,-9.15,2.18,1.41),Vector4(-12.15,-.12,1.81,1.32)]
var flags:Array[Node3D]=[]
var world
var wood:=StandardMaterial3D.new()

func _init()->void:
	wood.albedo_texture=WOOD
	wood.albedo_color=Color("#c6ad8c")
	wood.roughness=.88

func sand_radius(angle:float)->float:
	return 1.+.11*sin(3.*angle+.69)+.09*cos(2.*angle-.45)

func sand_depth(x:float,z:float)->float:
	for b:Vector4 in BUNKERS:
		if absf(x-b.x)>b.z*1.22 or absf(z-b.y)>b.w*1.22:continue
		var p:=Vector2((x-b.x)/b.z,(z-b.y)/b.w)
		var radius:=p.length()/sand_radius(p.angle())
		if radius<1.:return 1.-smoothstep(.40,1.,radius)
	return 0.

func surface(x:float,z:float)->float:
	var edge:=smoothstep(13.,21.,maxf(absf(x),absf(z)))
	return .19*sin(x*.20)*cos(z*.21)+edge*(1.6+.75*cos(z*.32)+.7*sin(x*.4))-.19*sand_depth(x,z)

func ground(p:Vector3)->Vector3:
	return Vector3(p.x,surface(p.x,p.z),p.z)

func normal_at(p:Vector3)->Vector3:
	return Vector3(surface(p.x-.10,p.z)-surface(p.x+.10,p.z),.20,surface(p.x,p.z-.10)-surface(p.x,p.z+.10)).normalized()

func turf_drag(p:Vector3)->float:
	if sand_depth(p.x,p.z)>.055:return 8.4
	var at:=Vector2(p.x,p.z)
	var fairway:=INF
	for i in CUPS.size():
		if at.distance_squared_to(Vector2(CUPS[i].x,CUPS[i].z))<3.1*3.1:return 1.95
		var nearest:=Geometry2D.get_closest_point_to_segment(at,Vector2(TEES[i].x,TEES[i].z),Vector2(CUPS[i].x,CUPS[i].z))
		fairway=minf(fairway,at.distance_to(nearest))
	return lerpf(2.85,4.3,smoothstep(2.,3.6,fairway))

func past_wicket(p:Vector3)->bool:
	return absf(p.x-EXIT.x)<1.25 and p.z>18.55

func build(scene_world:Node3D)->void:
	world=scene_world
	Landscape.horizon(self)
	var turf:=Landscape.turf_material()
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(turf)
	for z in range(-23,24):
		for x in range(-23,24):
			var p:=ground(Vector3(x,0,z))
			var distance:=INF
			for i in TEES.size():
				var near:=Geometry2D.get_closest_point_to_segment(Vector2(x,z),Vector2(TEES[i].x,TEES[i].z),Vector2(CUPS[i].x,CUPS[i].z))
				distance=minf(distance,near.distance_to(Vector2(x,z)))
			var mown:=1.-smoothstep(1.9,3.6,distance)
			var putting:=0.
			for cup:Vector3 in CUPS:putting=maxf(putting,1.-smoothstep(2.4,3.3,Vector2(x-cup.x,z-cup.z).length()))
			var color:=Color("#728358").lerp(Color("#d9d6a2"),mown*(.86+.14*cos(z*PI*.5))).lerp(Color("#ece5aa"),putting*.87)
			st.set_color(color)
			st.set_uv(Vector2(x,z)*.27)
			st.add_vertex(p)
	for z in 46:
		for x in 46:
			var k:=z*47+x
			for index in [k,k+1,k+47,k+1,k+48,k+47]:st.add_index(index)
	st.generate_normals()
	var turf_mesh:=MeshInstance3D.new()
	turf_mesh.mesh=st.commit()
	add_child(turf_mesh)
	turf_mesh.create_trimesh_collision()
	for b:Vector4 in BUNKERS:Landscape.bunker(self,b)
	var iron:=StandardMaterial3D.new()
	iron.albedo_color=Color("#3e3529")
	var cup_material:=StandardMaterial3D.new()
	cup_material.albedo_color=Color("#25281b")
	var flag_material:=StandardMaterial3D.new()
	flag_material.albedo_color=Color("#b62d25")
	flag_material.cull_mode=BaseMaterial3D.CULL_DISABLED
	for i in CUPS.size():
		var mark:=Node3D.new()
		add_child(mark)
		flags.append(mark)
		mark.position=ground(CUPS[i])
		var cup:=CylinderMesh.new()
		cup.top_radius=.22
		cup.bottom_radius=.22
		cup.height=.025
		cup.radial_segments=20
		_piece(mark,cup,Vector3.UP*.016,cup_material)
		_beam(mark,Vector3.UP*.73,Vector3(.033,1.47,.033),iron)
		var pennant:=SurfaceTool.new()
		pennant.begin(Mesh.PRIMITIVE_TRIANGLES)
		pennant.set_material(flag_material)
		var pole_top:=Vector3(0,1.47,0);var pole_base:=Vector3(0,1.16,0)
		var fold_top:=Vector3(.28,1.43,.10);var fold_base:=Vector3(.28,1.24,.10)
		for point in [pole_top,fold_top,pole_base,fold_top,fold_base,pole_base,fold_top,Vector3(.68,1.32,.01),fold_base]:
			pennant.add_vertex(point)
		pennant.generate_normals()
		_piece(mark,pennant.commit(),Vector3.ZERO,flag_material)
		var tee:=ground(TEES[i])
		for side in [-1,1]:_beam(self,tee+Vector3(side*.27,.057,0),Vector3(.12,.13,.14),wood)
		var mark_wood:=ground(TEES[i]+Vector3(.48,0,0))
		_beam(self,mark_wood+Vector3.UP*.085,Vector3(.29,.17,.13),wood)
		var numeral:=StandardMaterial3D.new();numeral.albedo_color=Color("f6d192")
		for stroke in i+1:
			var x:float=(stroke-i*.5)*.052
			for z in [-.067,.067]:_beam(self,mark_wood+Vector3(x,.089,z),Vector3(.015,.10,.006),numeral)
	for i in 28:
		var a:=TAU*i/28.
		var r:=16.2+1.4*sin(i*2.34)
		var p:=ground(Vector3(cos(a)*r,0,sin(a)*r))
		if i%5 in [0,1,3]:_native("inst_htown_shrub%d"%(i%3+1),p-Vector3.UP*.24,.68+fmod(i*.76,.9),a)
		if i%3==0:
			var tree:=_native("inst_htown_treeb_lod2",ground(p+Vector3(cos(a)*1.7,0,sin(a)*1.7)),5.2+cos(a)*1.4,a)
			var orchard_crown:Node3D=world.get_object("9911858F_2BD13404")
			if tree and orchard_crown:
				var crown:=orchard_crown.get_child(0).duplicate() as MeshInstance3D
				tree.add_child(crown)
	for i in 4:
		var turn:=i*PI*.5
		var normal:=Vector3.FORWARD.rotated(Vector3.UP,turn)
		var tangent:=Vector3.RIGHT.rotated(Vector3.UP,turn)
		for j in range(-8,9):
			var point:=normal*17.9+tangent*j*2.1
			if point.z>17. and absf(point.x-EXIT.x)<2.5:continue
			var fence:=_native("inst_htown_fencebrn00deg",ground(point),.98,turn)
			if fence:
				var slope:=(ground(point+tangent)-ground(point-tangent)).y*.5
				fence.rotate_object_local(Vector3.BACK,atan(slope))
			var edge:=point+normal*.62
			if posmod(i*3+j,5)!=2:
				_native("inst_htown_shrub%d"%(1+posmod(i+j,3)),ground(edge)-Vector3.UP*.28,.85+.44*absf(sin(j*1.4+i)),j*.8)
		var a:=normal*18.+tangent*18.;var b:=normal*18.-tangent*18.
		if i==2:
			Landscape.boundary(self,Vector3(-18.,0,18.),Vector3(EXIT.x-1.40,0,18.))
			Landscape.boundary(self,Vector3(EXIT.x+1.40,0,18.),Vector3(18.,0,18.))
		else:Landscape.boundary(self,a,b)
	Landscape.gate(self)
	_native("flowerpotyellow",ground(EXIT+Vector3(1.65,0,-.67)),.56,-.3)
	for i in 7:
		var p:=Vector3(-14.7+sin(i*.8)*1.5,0,-12.6+i*3.3)
		_native("inst_htown_rock"+["a","c","d"][i%3],ground(p),.32+.14*fmod(i*1.32,2.),i*.65)

func signpost(parent:Node3D,at:Vector3,to_field:bool):
	Landscape.make_sign(self,parent,at,to_field)

var _taps:Dictionary={}
func tap(point:Vector3,kind:int):
	if not _taps.has(kind):
		var stream:=AudioStreamWAV.new();stream.format=AudioStreamWAV.FORMAT_16_BITS;stream.mix_rate=22050
		var data:=PackedByteArray();data.resize(4200)
		for i in 2100:
			var t:=i/22050.
			var tone:float=sin(TAU*(430.+kind*205.)*t)*exp(-t*72.)+.5*sin(TAU*(1041.+kind*110.)*t)*exp(-t*105.)
			data.encode_s16(i*2,roundi(clampf(tone,-1.,1.)*14400.))
		stream.data=data;_taps[kind]=stream
	var sound:=AudioStreamPlayer3D.new();sound.stream=_taps[kind];sound.volume_db=-8.;sound.max_distance=26.
	add_child(sound);sound.position=point;sound.finished.connect(sound.queue_free);sound.play()

func _native(resource_name:String,at:Vector3,height:float,yaw:float)->MeshInstance3D:
	var visual:MeshInstance3D=world.create_visual(resource_name)
	if not visual:return null
	var bounds:=visual.get_aabb()
	var ratio:=height/maxf(.01,bounds.size.y)
	visual.scale=Vector3.ONE*ratio
	visual.rotation.y=yaw
	visual.position=at-Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z).rotated(Vector3.UP,yaw)*ratio
	add_child(visual)
	return visual

func _beam(parent:Node3D,at:Vector3,size:Vector3,mat:Material)->void:
	var box:=BoxMesh.new()
	box.size=size
	_piece(parent,box,at,mat)

func _piece(parent:Node3D,mesh:Mesh,at:Vector3,mat:Material)->MeshInstance3D:
	var visual:=MeshInstance3D.new()
	visual.mesh=mesh
	visual.material_override=mat
	visual.position=at
	parent.add_child(visual)
	return visual
