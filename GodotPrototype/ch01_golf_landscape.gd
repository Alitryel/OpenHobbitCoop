extends RefCounted
const GRASS:=preload("res://ch01_world/textures/lvl_htown_grass_d.png")
const ROCK:=preload("res://ch01_world/textures/lvl_htown_rockwallb_mip0_d.png")
const SOIL:=preload("res://ch01_world/textures/lvl_htown_sand_d.png")
const TEE_ICON:=preload("res://ch01_world/textures/greenfields_tee.png")
const HOME_ICON:=preload("res://ch01_world/textures/greenfields_home.png")

static func turf_material()->ShaderMaterial:
	var ground:=ShaderMaterial.new()
	ground.shader=preload("res://ch01_golf_turf.gdshader")
	ground.set_shader_parameter("sward",GRASS)
	return ground

static func horizon(course:Node3D):
	var terrain:=turf_material()
	var s:=SurfaceTool.new();s.begin(Mesh.PRIMITIVE_TRIANGLES);s.set_material(terrain)
	# Two successive ridgelines and a distant blue-green ridge hide the much
	# lower Hobbiton terrain outside this satellite meadow in all camera yaws.
	const RINGS:=[21.,27.,36.,49.,73.,97.,125.]
	for ring in RINGS.size():
		for j in 97:
			var a:=TAU*float(j)/96.;var d:=Vector2(cos(a),sin(a))
			var radius:float=RINGS[ring]
			if ring==0:radius=21.8/maxf(absf(d.x),absf(d.y))
			else:radius+=sin(3.*a+.8)*1.6+cos(6.*a-.9)*.9
			if ring==1:radius=maxf(radius,21.8/maxf(absf(d.x),absf(d.y))+2.2)
			var x:=d.x*radius;var z:=d.y*radius
			var height:float=course.surface(x,z)-.25
			if ring>0:
				var waves:=sin(a*3.+ring*.65)*1.8+sin(a*6.+ring)*.9+cos(2.*a-.5)*1.3
				height=float([0.,2.7,4.3,3.,7.8,5.,8.8][ring])+waves*(.50+ring*.18)
			var colour:=Color("718257").lerp(Color("93ad91"),clampf((ring-1.)/6.,0.,1.))
			colour=colour.lightened(.065*(1.+sin(a*13.+ring)))
			s.set_color(colour);s.set_uv(Vector2(x,z)*(.13 if ring<3 else .07));s.add_vertex(Vector3(x,height,z))
	for ring in RINGS.size()-1:
		for j in 96:
			var i:=ring*97+j
			for idx in [i,i+97,i+1,i+1,i+97,i+98]:s.add_index(idx)
	s.generate_normals();var hills:=MeshInstance3D.new();hills.name="Зелёные холмы";hills.mesh=s.commit();course.add_child(hills)

static func make_sign(course,parent:Node3D,at:Vector3,tee:bool):
	var node:=Node3D.new();parent.add_child(node);node.position=at
	var board:=StandardMaterial3D.new();board.albedo_texture=course.WOOD;board.albedo_color=Color("d0ac79");board.roughness=.91
	course._beam(node,Vector3.UP*.47,Vector3(.135,.94,.135),board)
	var gold:=StandardMaterial3D.new();gold.albedo_color=Color("a17b42");gold.metallic=.32
	course._beam(node,Vector3.UP*1.25,Vector3(1.23,.68,.116),board)
	for y in [.93,1.57]:course._beam(node,Vector3.UP*y,Vector3(1.26,.044,.128),gold)
	var print_mat:=StandardMaterial3D.new();print_mat.albedo_texture=TEE_ICON if tee else HOME_ICON
	print_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR;print_mat.alpha_scissor_threshold=.34;print_mat.roughness=.97
	var ink:=QuadMesh.new();ink.size=Vector2(1.20,.65)
	course._piece(node,ink,Vector3(0,1.25,.061),print_mat)
	var back=course._piece(node,ink,Vector3(0,1.25,-.061),print_mat);back.rotation.y=PI

static func gate(course):
	var mark:Vector3=course.ground(course.EXIT)
	for dx in [-1.52,1.52]:
		var p:Vector3=course.ground(Vector3(course.EXIT.x+dx,0,18.0))
		course._beam(course,p+Vector3.UP*.93,Vector3(.18,1.86,.18),course.wood)
	var left:Vector3=course.ground(Vector3(course.EXIT.x-1.52,0,18.))+Vector3.UP*1.80
	var right:Vector3=course.ground(Vector3(course.EXIT.x+1.52,0,18.))+Vector3.UP*1.80
	var top:Vector3=left.lerp(right,.5)+Vector3.UP*.23
	for post:Vector3 in [left,right]:
		var timber:=BoxMesh.new();timber.size=Vector3(post.distance_to(top)+.20,.16,.21)
		var lintel=course._piece(course,timber,(post+top)*.5,course.wood)
		lintel.rotation.z=atan2(top.y-post.y,top.x-post.x)
	make_sign(course,course,mark+Vector3(-1.56,0,-.53),false)
	var gravel:=StandardMaterial3D.new();gravel.albedo_texture=SOIL;gravel.albedo_color=Color("95856f");gravel.roughness=1.
	var road:=SurfaceTool.new();road.begin(Mesh.PRIMITIVE_TRIANGLES);road.set_material(gravel)
	for j in 21:
		var z:float=13.9+j*.51;var centre:float=course.EXIT.x+.33*sin(j*.34)+1.65*smoothstep(8.,20.,j)
		for side in [-1,1]:
			var x:float=centre+side*(.82+.04*cos(j*1.9)-.46*smoothstep(10.,20.,j))
			road.set_uv(Vector2(side*.52,j*.18));road.add_vertex(course.ground(Vector3(x,0,z))+Vector3.UP*(.035-.72*smoothstep(16.,20.,j)))
	for j in 20:
		var i:=j*2
		for idx in [i,i+1,i+2,i+1,i+3,i+2]:road.add_index(idx)
	road.generate_normals();var path:=MeshInstance3D.new();path.mesh=road.commit();course.add_child(path)

static func bunker(course,b:Vector4):
	var sand:=StandardMaterial3D.new()
	sand.albedo_texture=SOIL;sand.vertex_color_use_as_albedo=true;sand.roughness=1.
	var shape:=SurfaceTool.new();shape.begin(Mesh.PRIMITIVE_TRIANGLES);shape.set_material(sand)
	const STEPS:=48
	for i in 6:
		var k:=float(i)/5.
		for j in STEPS+1:
			var angle:=TAU*float(j)/STEPS
			var radius:float=course.sand_radius(angle)*maxf(.0001,k)
			var x:=b.x+b.z*cos(angle)*radius;var z:=b.y+b.w*sin(angle)*radius
			shape.set_color(Color("d4c99f").lerp(Color("938858"),smoothstep(.70,1.,k)))
			shape.set_uv(Vector2(x,z)*.39)
			shape.add_vertex(course.ground(Vector3(x,0,z))+Vector3.UP*.051)
	for i in 5:
		for j in STEPS:
			var n:=i*(STEPS+1)+j
			for idx in [n,n+STEPS+1,n+1,n+1,n+STEPS+1,n+STEPS+2]:shape.add_index(idx)
	shape.generate_normals()
	var pit:=MeshInstance3D.new();pit.mesh=shape.commit();course.add_child(pit)

static func boundary(course,from:Vector3,to:Vector3):
	var start:Vector3=course.ground(from);var end:Vector3=course.ground(to)
	var direction:=start.direction_to(end)
	var fence:=StaticBody3D.new();fence.name="MeadowHedge";course.add_child(fence)
	var across:=direction.cross(Vector3.UP).normalized();fence.basis=Basis(direction,across.cross(direction),across)
	fence.position=(start+end)*.5+Vector3.UP*1.10
	var box:=BoxShape3D.new();box.size=Vector3(start.distance_to(end),3.3,.38)
	var collider:=CollisionShape3D.new();collider.shape=box;fence.add_child(collider)
