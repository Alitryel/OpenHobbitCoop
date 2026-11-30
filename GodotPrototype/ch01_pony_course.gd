extends Node3D
## Willow Hollow is a separate riding venue reached from the market sign.
const WOOD:=preload("res://ch01_world/textures/lvl_htown_wood_fence_d.png")
const GATES:=[Vector3(-17,0,8),Vector3(-3,0,8.3),Vector3(15,0,7),Vector3(20,0,-10),Vector3(0,0,-15),Vector3(-17.5,0,-11)]
const PLACES:=["Старт у конюшни","Берёзовые жерди","Липовый поворот","Дальний вираж","Бревно у изгороди","Финишная прямая"]
const STALLS:=[Vector3(-15,0,14),Vector3(-9.5,0,13.5)]
const BASKET:=Vector3(-20.1,0,14.8)
const ARRIVAL:=Vector3(-21.,0,17.5)
const EXIT:=Vector3(-22.3,0,20.6)
const RAILS:={1:.67,4:.78}
const HALF_WIDTH:=2.45
var markers: Array[MeshInstance3D]=[]
var standings:Label3D
var downs:=preload("res://ch01_pony_downs.gd").new()
var wood:StandardMaterial3D
var cream:StandardMaterial3D
var green:StandardMaterial3D
var amber:StandardMaterial3D
var basket:Node3D
var actual:PackedVector3Array=[]
var beams:Dictionary={}

func paint(color:Color,texture:Texture2D=null)->StandardMaterial3D:
	var m:=StandardMaterial3D.new()
	m.albedo_color=color;m.albedo_texture=texture;m.roughness=.97
	return m

func _rail(a:Vector3,b:Vector3,r:float,mat:Material,solid:=false)->void:
	var woodwork:=MeshInstance3D.new()
	var pole:=CylinderMesh.new()
	pole.top_radius=r*.94;pole.bottom_radius=r;pole.height=a.distance_to(b);pole.radial_segments=8;pole.rings=1;pole.material=mat
	woodwork.mesh=pole;add_child(woodwork)
	var axis:=(b-a).normalized()
	var side:=Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT))<.8 else Vector3.BACK
	var z:=side.cross(axis).normalized()
	woodwork.transform=Transform3D(Basis(axis.cross(z),axis,z),(a+b)*.5)
	if solid:
		var body:=StaticBody3D.new();body.name="JumpRail"
		woodwork.add_child(body)
		var hit:=CollisionShape3D.new();var shape:=CylinderShape3D.new()
		shape.radius=r;shape.height=pole.height;hit.shape=shape;body.add_child(hit)

func _sign(copy:String,at:Vector3,size:int)->Label3D:
	var sign:=Label3D.new();sign.text=copy;sign.font_size=size;sign.pixel_size=.006
	sign.modulate=Color("fff3d0");sign.outline_size=5;sign.billboard=BaseMaterial3D.BILLBOARD_ENABLED
	sign.visibility_range_end=15.;add_child(sign);sign.position=at
	return sign

func setup(world:Node3D)->void:
	wood=paint(Color("e1c49d"),WOOD);cream=paint(Color("e6dfbc"));green=paint(Color("507749"));amber=paint(Color("e3ad43"))
	add_child(downs);downs.build(world)
	var exit_sign:=make_sign("К рынку",false);add_child(exit_sign);exit_sign.position=EXIT
	for point:Vector3 in GATES:actual.append(point)
	for i in GATES.size():
		var centre:Vector3=actual[i]
		var toward:Vector3=(actual[1]-centre if i==0 else centre-actual[i-1]).slide(Vector3.UP).normalized()
		var side:=Vector3(-toward.z,0,toward.x)
		for signum:float in [-1.,1.]:
			var foot:Vector3=centre+side*(HALF_WIDTH+.18)*signum
			_rail(foot-Vector3.UP*.33,foot+Vector3.UP*1.24,.075,wood)
			_rail(foot+Vector3.UP*.96,foot+Vector3.UP*1.20,.079,cream)
		var flag:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=Vector3(.63,.32,.06)
		flag.mesh=box;flag.material_override=green;flag.position=centre+side*(HALF_WIDTH+.19)+Vector3.UP*1.25;add_child(flag);markers.append(flag)
		if i in RAILS:
			var h:float=RAILS[i]
			var low:Vector3=centre-side*HALF_WIDTH+Vector3.UP*h
			var high:Vector3=centre+side*HALF_WIDTH+Vector3.UP*h
			_rail(low,high,.105,wood,true)
			for j:int in [-2,0,2]:
				var u:=.5+j*.145
				_rail(low.lerp(high,u-.03),low.lerp(high,u+.03),.108,cream)
			beams[i]={"toward":toward,"side":side}
	basket=world.create_visual("inst_htown_basketofapples.rgeom")
	add_child(basket);basket.position=BASKET
	for i in basket.mesh.get_surface_count():
		var mat:=basket.mesh.surface_get_material(i) as StandardMaterial3D
		if mat and mat.albedo_texture and "greenapple" in mat.albedo_texture.resource_path:
			var red:=mat.duplicate() as StandardMaterial3D
			red.albedo_texture=preload("res://ch01_world/textures/lvl_htown_apple_mip0_d.png")
			basket.set_surface_override_material(i,red)
	for at:Vector3 in [Vector3(3,0,-13.05),Vector3(3.5,0,-16.75)]:
		var bale:MeshInstance3D=world.create_visual("haybail.rgeom")
		var bounds:=bale.get_aabb()
		bale.scale=Vector3.ONE*1.35/maxf(.1,bounds.size[bounds.size.max_axis_index()])
		bale.position=at-Vector3.UP*bounds.position.y*bale.scale.y
		add_child(bale)
	var fruit=world.create_visual("inst_htown_apple.rgeom")
	basket.add_child(fruit);fruit.position=Vector3(.02,.46,0);fruit.scale=Vector3.ONE*.48
	standings=_sign("Ивовая лощина · старт",GATES[0]+Vector3(-1.6,1.95,-2.2),38)
	var gate:=GATES[0] as Vector3
	var a:=gate+Vector3(0,3.35,-2.72)
	var b:=gate+Vector3(0,3.15,2.72)
	_rail(a-Vector3.UP*3.5,a,.095,wood)
	_rail(b-Vector3.UP*3.5,b,.095,wood)
	_rail(a,b,.035,wood)
	var cloth:=SurfaceTool.new();cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors:=[Color("ce7044"),Color("e1d49e"),Color("779258")]
	for i in 8:
		var l:=a.lerp(b,.04+i*.118)
		var r:=a.lerp(b,.13+i*.118)
		var point:=l.lerp(r,.52)+Vector3(.10,-.46,0)
		for v:Vector3 in [l,r,point,r,l,point]:
			cloth.set_color(colors[i%3]);cloth.set_normal(Vector3.RIGHT);cloth.add_vertex(v)
	var line:=MeshInstance3D.new();line.mesh=cloth.commit();add_child(line)
	var twill:=paint(Color.WHITE);twill.vertex_color_use_as_albedo=true;line.material_override=twill

func mark(index:int)->void:
	for i in markers.size():
		markers[i].material_override=amber if i==index else cream if i==0 else green

func cleared(index:int,from:Vector3,to:Vector3)->bool:
	if not beams.has(index):return false
	var c:Vector3=GATES[index];var b:Dictionary=beams[index]
	var old:float=(from-c).dot(b.toward);var new:float=(to-c).dot(b.toward)
	if old>0. or new<0. or new-old<.001:return false
	var crossing:=from.lerp(to,-old/(new-old))
	var across:float=(crossing-c).dot(b.side)
	var height:float=c.y+float(RAILS[index])
	return absf(across)<HALF_WIDTH and crossing.y>height-.16


static func make_sign(caption:String,village:bool)->Node3D:
	var panel:=Node3D.new()
	panel.name="WillowHollowRoadsign" if village else "HobbitonRoadsign"
	var oak:=StandardMaterial3D.new();oak.albedo_texture=WOOD;oak.roughness=.93
	var paint_wood:=StandardMaterial3D.new();paint_wood.albedo_color=Color("526446");paint_wood.roughness=.93
	for part in [[Vector3(.13,1.74,.14),Vector3(0,.84,0),oak],[Vector3(1.93,.49,.14),Vector3(0,1.50,0),oak],[Vector3(1.79,.38,.025),Vector3(0,1.50,.079),paint_wood],[Vector3(1.79,.38,.025),Vector3(0,1.50,-.079),paint_wood]]:
		var piece:=MeshInstance3D.new();var mesh:=BoxMesh.new();mesh.size=part[0];mesh.material=part[2]
		piece.mesh=mesh;piece.position=part[1];panel.add_child(piece)
	for side:float in [-1.,1.]:
		var label:=Label3D.new();label.text=caption;label.font_size=46;label.pixel_size=.0045
		label.modulate=Color("fff0c4");label.outline_size=2;label.position=Vector3(0,1.5,.097*side)
		if side<0:label.rotation.y=PI
		label.visibility_range_end=30.;panel.add_child(label)
	return panel
