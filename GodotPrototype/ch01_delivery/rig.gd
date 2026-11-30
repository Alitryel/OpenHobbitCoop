extends Node3D
## Loading skid above the market road; its stop is a real physics collider.
const TIMBER := preload("res://ch01_world/meshes/inst_htown_boardc.glb")
const WINCH := preload("res://ch01_delivery/meshes/winch.glb")
const CASK := preload("res://ch01_delivery/meshes/cask.glb")
const MARK := preload("res://ranged/hud_targetempty.webp")
const RADIUS := .35
const HEIGHT := .79
var cargo := CharacterBody3D.new()
var model:Node3D
var stop := StaticBody3D.new()
var chock:Node3D
var winch:Node3D
var display:Node3D
var markers:Array[Sprite3D]=[]
var _lever := 0.0
var _closed := false
var _cranked := false
var line_post := Vector3.ZERO
var _home_axle := Vector3.ZERO
var _line_segments:Array[MeshInstance3D]=[]
const LINE_SKIN := preload("res://ch01_world/textures/lvl_htown_rope2_d.png")

func plank(parent:Node3D, a:Vector3,b:Vector3,width:float,thickness:float)->Node3D:
	var board:Node3D = TIMBER.instantiate()
	parent.add_child(board)
	var along:=a.direction_to(b)
	var up:=Vector3.UP if absf(along.y)<.95 else Vector3.FORWARD
	var side:=along.cross(up).normalized()
	board.basis=Basis(along,side.cross(along).normalized(),side).scaled_local(Vector3(a.distance_to(b)/5.1,thickness/.27,width/.27))
	board.position=(a+b)*.5-board.basis.y*.135
	return board

func build(route)->void:
	name="MarketLoadingSkid"
	route.add_child(self)
	cargo.name="DeliveryCask"
	cargo.collision_layer=0
	cargo.collision_mask=1
	cargo.floor_snap_length=.24
	cargo.floor_max_angle=deg_to_rad(48)
	add_child(cargo)
	var collider:=CollisionShape3D.new()
	var cylinder:=CylinderShape3D.new()
	cylinder.radius=RADIUS
	cylinder.height=HEIGHT
	collider.shape=cylinder
	collider.rotation.x=PI*.5
	cargo.add_child(collider)
	model=CASK.instantiate()
	cargo.add_child(model)
	var start:Vector3=route.LOAD_POINT+Vector3.UP*.85
	var end:Vector3=route.STOP_POINT+Vector3.UP*.10
	for offset in [-.48,-.24,0.,.24,.48]:
		var lateral:=Vector3.BACK*float(offset)
		plank(self,start+lateral,end+lateral,.22,.12)
	for fraction in [0.05,.50,.95]:
		var deck:=start.lerp(end,fraction)
		for z in [-.4,.4]:
			var top:=deck+Vector3.BACK*float(z)
			plank(self,top-Vector3.UP*(.85-.75*fraction),top,.16,.17)
	var floor:=StaticBody3D.new()
	add_child(floor)
	var shape:=CollisionShape3D.new()
	var box:=BoxShape3D.new()
	box.size=Vector3(start.distance_to(end)+.12,.12,1.18)
	shape.shape=box;floor.add_child(shape)
	floor.position=(start+end)*.5-Vector3.UP*.06
	floor.rotation.z=atan2(start.y-end.y,start.x-end.x)
	add_child(stop)
	stop.name="SkidBrake"
	stop.position=end
	var bar:=CollisionShape3D.new()
	var bar_box:=BoxShape3D.new()
	bar_box.size=Vector3(.21,.72,1.2)
	bar.shape=bar_box
	bar.position.y=.23
	stop.add_child(bar)
	stop.collision_layer=0
	chock=Node3D.new();stop.add_child(chock)
	plank(chock,Vector3(0.,0.,-.62),Vector3(0.,0.,.62),.20,.26)
	line_post=start+Vector3(0.18,0.17,0.65)
	plank(self,line_post-Vector3.UP, line_post+Vector3.UP*.1,.16,.16)
	_home_axle=start+Vector3(-.42,.10,.47)
	var fibre:=StandardMaterial3D.new()
	fibre.albedo_texture=LINE_SKIN
	fibre.roughness=0.95
	var rope:=CylinderMesh.new()
	rope.material=fibre
	rope.top_radius=.035;rope.bottom_radius=.035;rope.height=1.
	rope.radial_segments=8;rope.rings=0
	for i in 9:
		var segment:=MeshInstance3D.new()
		segment.mesh=rope
		add_child(segment);_line_segments.append(segment)
	set_line(false,false,line_post+Vector3(.15,-.60,.06))
	var anchor:Vector3=route.BRAKE_POINT
	plank(self,anchor+Vector3.UP*.04,anchor+Vector3.UP*1.1,.22,.22)
	winch=WINCH.instantiate();add_child(winch);winch.position=anchor+Vector3(.12,.90,0)
	winch.scale=Vector3.ONE*.74
	# An angled wooden linkage connects the hand crank to the movable chock.
	plank(self,anchor+Vector3(0,.41,.12),end+Vector3(0,.08,-.60),.075,.08)
	display=CASK.instantiate();add_child(display)
	display.position=route.DOOR+Vector3(.19,.39,-.38)
	display.scale=Vector3.ONE*.52
	for i in 3:
		var marker:=Sprite3D.new()
		marker.texture=MARK;marker.pixel_size=.0035
		marker.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		marker.modulate=Color("#ffdc80")
		add_child(marker);markers.append(marker)

func set_line(rolling:bool,taut:bool,hand:Vector3)->void:
	var axle:=cargo.position+Vector3(0,0,.40) if rolling else _home_axle
	var a:=line_post
	for i in 8:
		var t:=(i+1)/8.
		var b:=line_post.lerp(axle,t)
		b.y-=(.055 if taut else .27)*sin(t*PI)
		_span(_line_segments[i],a,b)
		a=b
	_span(_line_segments[8],line_post,hand)

func _span(segment:MeshInstance3D,a:Vector3,b:Vector3)->void:
	var direction:=b-a
	var length:=direction.length()
	segment.visible=length>.004
	if not segment.visible:return
	segment.position=(a+b)*.5
	segment.basis=Basis(Quaternion(Vector3.UP,direction/length)).scaled_local(Vector3(1,length,1))

func set_stop(closed:bool,cranked:bool)->void:
	_cranked=cranked
	_closed=closed
	stop.collision_layer=1 if closed else 0

func _process(delta:float)->void:
	_lever=move_toward(_lever,1. if _closed else 0.,delta*4.5)
	chock.position.y=lerpf(-.12,.36,_lever)
	winch.rotation.x=move_toward(winch.rotation.x, PI*.82 if _cranked else 0., delta*PI*3.5)

func roll_pose(angle:float)->void:
	model.basis=(Basis(Vector3.BACK,angle)*Basis(Vector3.RIGHT,PI*.5)).scaled_local(Vector3.ONE*.52)

func stand_pose()->void:
	model.basis=Basis.IDENTITY.scaled_local(Vector3.ONE*.52)
