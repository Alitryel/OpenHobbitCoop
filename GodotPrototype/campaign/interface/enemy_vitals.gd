extends Control
## A single local target. The amber sliver shows health just lost before it fades.
const WIDTH := 76.0
const HOLD := 2.2
var target := ""
var last_struck := ""
var remaining := 0.0
var ratio := 1.0
var trail := 1.0
var linger := 0.0

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	size=Vector2(WIDTH,7)
	hide()

func clear() -> void:
	last_struck=""
	target=""
	remaining=0.0
	hide()

func struck(id:String, before:int, after:int, maximum:int) -> void:
	if id.is_empty() or maximum<=0:return
	var previous:=clampf(float(before)/maximum,0,1)
	trail=maxf(trail,previous) if target==id else previous
	target=id
	last_struck=id
	ratio=clampf(float(after)/maximum,0,1)
	linger=.28
	remaining=.58 if after==0 else HOLD

func follow(delta:float,mission:Node3D,locked:String,player:Node3D,camera:Camera3D) -> void:
	remaining=maxf(remaining-delta,0)
	var id:=locked
	var info:Dictionary=mission.enemy_status(locked) if not locked.is_empty() else {}
	if info.is_empty() or int(info.hp)<=0:
		id=last_struck if remaining>0 else ""
		info=mission.enemy_status(id) if not id.is_empty() else {}
	if info.is_empty() or not camera:
		target=""
		hide()
		return
	var body:StaticBody3D=info.body
	if not body.is_visible_in_tree() or (int(info.hp)==0 and (remaining<=0 or id!=last_struck)):
		hide()
		return
	var fraction:=clampf(float(info.hp)/maxi(1,info.maximum),0,1)
	if target!=id:
		target=id
		ratio=fraction
		trail=fraction
	elif fraction<ratio:
		trail=maxf(trail,ratio)
		ratio=fraction
		linger=.28
	elif id!=last_struck or remaining<=0:
		ratio=fraction
		trail=maxf(trail,ratio)
	var hit:=body.get_child(0) as CollisionShape3D
	var capsule:=hit.shape as CapsuleShape3D
	var extent:=capsule.radius+absf(hit.global_basis.y.normalized().y)*maxf(0,capsule.height*.5-capsule.radius)
	var summit:=hit.global_position+Vector3.UP*(extent+.20)
	var safe:=get_viewport_rect().grow_individual(-WIDTH*.5,-24,-WIDTH*.5,-12)
	var where:=Vector2.ZERO
	var found:=false
	if camera.global_position.distance_squared_to(hit.global_position)<35.0*35.0:
		for height:float in [1.0,.75,.5,.25,0.0]:
			var point:=hit.global_position+Vector3.UP*lerpf(-extent,extent+.20,height)
			if camera.is_position_behind(point):continue
			var projected:=camera.unproject_position(point)
			if not safe.has_point(projected):continue
			# At arm’s length a tall guard can fill the screen from boot to shoulder.
			# Keep his meter near the top of the visible silhouette in that case.
			summit=point
			where=projected if height==1.0 else Vector2(projected.x,safe.position.y+6)
			found=true
			break
	if not found:
		hide()
		return
	var ignored:Array[RID]=[body.get_rid()]
	if player is CollisionObject3D:ignored.append(player.get_rid())
	var ray:=PhysicsRayQueryParameters3D.create(camera.global_position,summit,1,ignored)
	if not camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
		hide()
		return
	linger=maxf(linger-delta,0)
	if linger==0:trail=move_toward(trail,ratio,delta*.9)
	modulate.a=1 if id==locked else clampf(remaining/.35,0,1)
	position=(where-Vector2(WIDTH*.5,10)).round()
	show()
	queue_redraw()

func _draw() -> void:
	draw_rect(Rect2(0,0,WIDTH,7),Color("#33251fe8"))
	draw_rect(Rect2(1,1,WIDTH-2,5),Color("#b39963"))
	draw_rect(Rect2(2,2,WIDTH-4,3),Color("#372825"))
	if trail>0:draw_rect(Rect2(2,2,(WIDTH-4)*trail,3),Color("#e9c177"))
	if ratio>0:draw_rect(Rect2(2,2,(WIDTH-4)*ratio,3),Color("#b54a36"))

