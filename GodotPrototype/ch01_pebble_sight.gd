extends Node3D
## Local shoulder camera. The marker is the predicted first water contact.
const Gauge := preload("res://ch01_golf_gauge.gd")
const TARGET := preload("res://ranged/hud_targeting.webp")
var pond
var camera:=Camera3D.new()
var gauge:Control
var mark:=TextureRect.new()
var hint_label:Label
var aim:=Vector2.ZERO
var session:=-1
var pending_hold:=false
var charge_input:=""
var sync_left:=0.
var sent:=Vector2.ZERO
var was_camera:Camera3D
var return_mouse:=Input.MOUSE_MODE_CAPTURED
var watching:=false
var axes:=Vector2.ZERO
var pad:=Vector2.ZERO

func setup(owner_pond,game):
	pond=owner_pond
	name="PebbleSight"
	pond.add_child(self)
	camera.name="Shoulder";camera.near=.055;camera.fov=61.
	add_child(camera);camera.current=false
	gauge=Gauge.new()
	game.hud.add_child(gauge)
	gauge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gauge.mouse_filter=Control.MOUSE_FILTER_IGNORE
	mark.mouse_filter=Control.MOUSE_FILTER_IGNORE;mark.texture=TARGET
	mark.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gauge.add_child(mark)
	hint_label=game.hud._label(gauge,16)
	hint_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	hint_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint_label.add_theme_color_override("font_color",Color("fff0cd"))
	gauge.hide()

func _local()->int:return multiplayer.get_unique_id()
func _aiming()->bool:return pond.thrower==_local() and pond.release_at<0.
func _start():
	var game=pond.game
	if game.ranged.aiming:game.ranged._end_aim()
	was_camera=get_viewport().get_camera_3d()
	return_mouse=Input.mouse_mode
	session=pond.attempt;aim=pond.aim;sent=aim
	game.feedback_time=0.;game._status.text=pond.hint(pond.CAST)
	pending_hold=false;charge_input="";sync_left=0.;axes=Vector2.ZERO;pad=Vector2.ZERO
	watching=true;gauge.show()
	camera.make_current()
	Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _leave():
	if camera.current:
		if is_instance_valid(was_camera) and was_camera.is_inside_tree():was_camera.make_current()
		else:
			var body=pond.game.players.get(_local())
			if body and body._camera:body._camera.make_current()
		var player=pond.game.players.get(_local())
		if player and not player.menu_open:Input.mouse_mode=return_mouse
	gauge.hide();watching=false;pending_hold=false;charge_input="";session=-1

func _input(event:InputEvent):
	if not pond or not _aiming():return
	var player=pond.game.players.get(_local())
	if not player or player.menu_open:return
	if session!=pond.attempt:_start()
	var button:=""
	var pressed:=false
	if event is InputEventMouseMotion:
		aim=pond.clamp_aim(aim+Vector2(-event.relative.x*.003,-event.relative.y*.0027))
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT and event.pressed:pond.control("cancel",aim)
		elif event.button_index==MOUSE_BUTTON_LEFT:button="mouse";pressed=event.pressed
		else:return
	elif event is InputEventJoypadMotion:
		if event.axis==JOY_AXIS_RIGHT_X:pad.x=event.axis_value if absf(event.axis_value)>.16 else 0.
		elif event.axis==JOY_AXIS_RIGHT_Y:pad.y=event.axis_value if absf(event.axis_value)>.16 else 0.
		elif event.axis==JOY_AXIS_TRIGGER_RIGHT:button="trigger";pressed=event.axis_value>.45
		else:return
	elif event is InputEventJoypadButton:
		if event.button_index==JOY_BUTTON_B and event.pressed:pond.control("cancel",aim)
		elif event.button_index==JOY_BUTTON_A:button="pad";pressed=event.pressed
		else:return
	elif event is InputEventKey:
		var key:Key=event.physical_keycode if event.physical_keycode else event.keycode
		if event.echo:return
		pressed=event.pressed
		match key:
			KEY_LEFT: axes.x=1. if pressed else 0.
			KEY_RIGHT: axes.x=-1. if pressed else 0.
			KEY_UP: axes.y=1. if pressed else 0.
			KEY_DOWN: axes.y=-1. if pressed else 0.
			KEY_E,KEY_ENTER,KEY_SPACE:button=str(key)
			KEY_ESCAPE:
				if pressed:pond.control("cancel",aim)
			KEY_Q,KEY_TAB,KEY_F2,KEY_F9,KEY_H,KEY_J:
				if pressed:pond.control("cancel",aim)
				return
			_:return
	else:return
	if button!="":
		if pressed and not pending_hold:
			pending_hold=true;charge_input=button;pond.control("charge",aim)
		elif not pressed and pending_hold and charge_input==button:
			pending_hold=false;charge_input="";pond.control("release",aim)
	get_viewport().set_input_as_handled()

func _process(dt:float):
	if not pond or not pond.game:return
	var game=pond.game
	var id:=_local()
	var p=game.players.get(id)
	var active:bool=pond.thrower==id and id!=0
	if active and p and not p.menu_open and p.controls_enabled:
		if session!=pond.attempt:_start()
	elif watching and (not pond.airborne or pond.caster!=id or not p or p.menu_open or not p.controls_enabled or p.direction.length()>.1):
		_leave()
	if not watching or not p:return
	if p.menu_open or not p.controls_enabled:
		_leave();return
	if active and pond.release_at<0.:
		aim=pond.clamp_aim(aim+(axes+Vector2(-pad.x,-pad.y))*dt*.92)
		sync_left-=dt
		if sync_left<=0. and aim.distance_to(sent)>.004:
			pond.send_aim(aim);sent=aim;sync_left=.1
	var direction:Vector3=pond.bearing(aim)
	var flat:=direction.slide(Vector3.UP).normalized()
	var right:=flat.cross(Vector3.UP)
	var shoulder:Vector3=p.global_position+Vector3.UP*1.48+right*.72-flat*1.9
	camera.global_position=shoulder
	camera.look_at(p.global_position+flat*10.+Vector3.UP*.40,Vector3.UP)
	gauge.visible=active and pond.release_at<0.
	if gauge.visible:
		var power:float=pond.power()
		gauge.power=power;gauge.queue_redraw()
		# Show the landing mark for the strength currently displayed. The ray
		# uses the native pond height, not a fixed distance from the player.
		var spot:Vector3=pond.first_contact(pond.hand(id),aim,power)
		mark.visible=not camera.is_position_behind(spot)
		var screen:=get_viewport().get_visible_rect().size
		mark.size=Vector2.ONE*clampf(screen.y*.058,28.,50.)
		mark.position=camera.unproject_position(spot)-mark.size*.5
		hint_label.offset_top=screen.y*.84+12.;hint_label.offset_bottom=hint_label.offset_top+28.
		hint_label.text="Отпустите для броска" if pending_hold or pond.charging_at>=0. else "Удерживайте ЛКМ или E для замаха"

