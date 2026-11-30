extends Node3D
## The string, nocked arrow and flying arrow share the same visual release.
const RELEASE:=.41
const ARROW_SCALE:=.49
const ARROW:=preload("res://campaign/ch00/props/arrow_goblin.glb")
const TOP:=Vector3(0,.71,.22)
const BOTTOM:=Vector3(0,-.71,.22)
const REST:=Vector3(0,0,.22)
static var stave_mesh:ArrayMesh
var thread:Array[MeshInstance3D]=[]
var arrow:Node3D

func _ready()->void:
	if not stave_mesh:stave_mesh=_build_stave()
	var shape:=MeshInstance3D.new();shape.mesh=stave_mesh;add_child(shape)
	var cord:=CylinderMesh.new()
	cord.height=1.;cord.radial_segments=5;cord.rings=0;cord.top_radius=.005;cord.bottom_radius=.005
	var flax:=StandardMaterial3D.new();flax.albedo_color=Color("#b09d74");cord.material=flax
	for i in 2:
		var half:=MeshInstance3D.new();half.mesh=cord;add_child(half);thread.append(half)
	arrow=ARROW.instantiate()
	arrow.name="NockedArrow";add_child(arrow)
	draw(REST,false,0.)

static func _build_stave()->ArrayMesh:
	# A carved yew stave with horn tips and a leather-wrapped grip.
	# Each side curves behind the grip and bends forward again at the tips.
	var wood:=StandardMaterial3D.new();wood.albedo_color=Color("#916132");wood.roughness=.88
	var horn:=StandardMaterial3D.new();horn.albedo_color=Color("#d6bf8e");horn.roughness=.52
	var hide:=StandardMaterial3D.new();hide.albedo_color=Color("#483526")
	var ridge:=StandardMaterial3D.new();ridge.albedo_color=Color("#9a7951")
	var batches:Dictionary={}
	for finish:StandardMaterial3D in [wood,horn,hide,ridge]:
		var surface:=SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES);surface.set_material(finish)
		batches[finish]=surface
	for side:float in [-1.,1.]:
		var sections:=[Vector3(0,0,.036),Vector3(.14,-.024,.033),Vector3(.29,-.018,.028),Vector3(.43,.025,.023),Vector3(.55,.103,.018),Vector3(.63,.186,.014),Vector3(.68,.24,.011),Vector3(.71,.22,.006)]
		for i in range(1,sections.size()):
			var a:Vector3=sections[i-1]
			var b:Vector3=sections[i]
			_stave(Vector3(0,a.x*side,a.y),Vector3(0,b.x*side,b.y),a.z,b.z,batches[horn if i>=6 else wood])
	_stave(Vector3.DOWN*.11,Vector3.UP*.11,.040,.040,batches[hide])
	for i in 7:
		var y:float=-.095+.029*i
		_stave(Vector3(0,y,-.002),Vector3(0,y+.008,-.002),.042,.042,batches[ridge])
	var mesh:=ArrayMesh.new()
	for finish:Material in batches:batches[finish].commit(mesh)
	return mesh

static func _stave(a:Vector3,b:Vector3,lower:float,upper:float,surface:SurfaceTool)->void:
	var wand:=CylinderMesh.new()
	wand.radial_segments=8;wand.rings=0;wand.height=a.distance_to(b)
	wand.bottom_radius=lower;wand.top_radius=upper
	var at:=Transform3D(Basis(Quaternion(Vector3.UP,a.direction_to(b))),(a+b)*.5)
	surface.append_from(wand,0,at)

func draw(nock:Vector3,nocked:bool,lift:float)->void:
	if not arrow:return
	var tail:=REST.lerp(nock,lift) if nocked else REST
	for i in 2:
		var tip:=TOP if i==0 else BOTTOM
		var span:=tip-tail
		var axial:=Basis(Quaternion(Vector3.UP,span.normalized()))
		thread[i].transform=Transform3D(axial.scaled_local(Vector3(1.,span.length(),1.)),(tip+tail)*.5)
	arrow.visible=nocked
	if nocked:
		var forward:=tail.direction_to(Vector3(REST.x,0,-.04))
		if forward.length_squared()<.001:forward=Vector3.FORWARD
		var pose:=Basis.looking_at(forward,Vector3.UP).scaled(Vector3.ONE*ARROW_SCALE)
		arrow.transform=Transform3D(pose,tail+forward*(.959*ARROW_SCALE))

