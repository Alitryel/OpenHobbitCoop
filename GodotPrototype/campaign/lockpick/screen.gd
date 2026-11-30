extends Control
## The single local player's lock screen. The host owns session IDs, rewards and the clock.
const Game := preload("res://ch01_quest_lock.gd")
const ATLAS := preload("res://campaign/lockpick/mechanism.webp")
const TILES := preload("res://campaign/lockpick/mechanism.json")
const FACE:=preload("res://campaign/interface/hobbit.fnt")
# A 200-ms silent lead lets us schedule the original click against the audio mixer.
# Largest sample of the resampled 48 kHz recording: 9600 + 335.
const CLICK := preload("res://campaign/lockpick/lock_contact.wav")
const CLICK_PEAK := 9935./48000.
const PRESENTATION_DELAY:=.045
const AUDIO := {
	"opened":preload("res://campaign/lockpick/locksuccess.ogg"),"failed":preload("res://campaign/lockpick/lockfailure.ogg"),
	"miss":preload("res://campaign/lockpick/lockmistake.ogg"),"next":preload("res://campaign/lockpick/lockgadgetclickleft.ogg"),
	"door":preload("res://campaign/lockpick/lockgadgetdoor.ogg"),"piston":preload("res://campaign/lockpick/lockgadgetpiston.ogg"),
	"timer":preload("res://campaign/lockpick/locktimer_tick.ogg"),"tock":preload("res://campaign/lockpick/locktimer_tock.ogg"),
	"green":preload("res://campaign/lockpick/chest_greenlight.ogg"),"red":preload("res://campaign/lockpick/chest_redlight.ogg"),
	"left":preload("res://campaign/lockpick/lockgadgetclickleft.ogg"),"right":preload("res://campaign/lockpick/lockgadgetclickright.ogg"),
	"chest":preload("res://campaign/lockpick/chestopen.ogg")}
const SLOT := Vector2(86,163)
const HOLES := [Vector2(64,127),Vector2(163,127),Vector2(262,127),Vector2(362,127),
	Vector2(64,306),Vector2(163,306),Vector2(262,306),Vector2(362,306)]
const BOLTS := [Vector2(64,33),Vector2(98,49),Vector2(98,77),Vector2(64,95),Vector2(31,77),Vector2(31,49)]
const NAMES := ["Маятник","Зубчатое колесо","Затворы","Засовы"]
var chapter
var state := {}
var age := 0.
var remaining := 0.
var outcome := ""
var result_time := 0.
var feedback := ""
var _last_tick := -1
var _last_slot := -1
var _was_menu := false
var sfx := AudioStreamPlayer.new()
var gears := AudioStreamPlayer.new()
var contact := AudioStreamPlayer.new()
var display_age:=0.
var signal_zone:=Game.NEUTRAL
var _next_green:=-1.
var _sent_green:=-1.
var _freeze_left:=0.
var _pend_dir:=0
var note:=AudioStreamPlayer.new()
var _output_delay:=0.
var _playback_delay:=0.
var _press_time:=0.
var _feedback_time:=0.
var _pad:=-1
var _mouse_before:=Input.MOUSE_MODE_VISIBLE
const KEY_PLATE:=Rect2(462,9,37,42)
var board_origin := Vector2.ZERO
var board_scale := Vector2.ONE

func setup(owner_scene) -> void:
	chapter=owner_scene
	name="LockMechanism"
	chapter.hud.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(sfx)
	add_child(gears)
	add_child(contact)
	add_child(note);note.volume_db=-13.
	contact.stream=CLICK
	gears.volume_db=-19.
	hide()

func _mission():
	return chapter.get("mission") if chapter.has_method("_publish_mission") else null

func local_state(peer:int) -> Dictionary:
	if not chapter.players.has(peer):return {}
	var mission=_mission()
	if mission:
		return mission.lock_view(peer) if mission.has_method("lock_view") else {}
	if multiplayer.is_server():
		var attempt:Dictionary=chapter.quests._locks.get(peer,{})
		return {} if attempt.is_empty() else Game.view(attempt,roundi(chapter.quests.lock_clock*1000))
	return chapter.quests.guest_locks.get(peer,{})

func server_submit(peer:int, cmd:String, serial:int,revision:int,seen_age:int) -> void:
	if not multiplayer.is_server() or not chapter.players.has(peer):return
	var player=chapter.players[peer]
	var mission=_mission()
	if mission:
		if not mission.has_method("operate_lock") or chapter.zones.get(peer)!=chapter.chapter_id:return
		var result:Dictionary=mission.operate_lock(peer,player,cmd,serial,revision,seen_age)
		if result.is_empty():return
		chapter._handle_result(result,peer)
		chapter._publish_mission(true)
		return
	var a:Dictionary=chapter.quests._locks.get(peer,{})
	if a.is_empty() or chapter.zones.get(peer)!=chapter.OUTDOORS or not player.controls_enabled:return
	if cmd!="cancel" and (not chapter.quests.target_visible(a.id) or player.global_position.distance_to(chapter.target_positions[a.id])>2.8):return
	var result:Dictionary=chapter.quests.operate_lock(peer,cmd,serial,revision,seen_age)
	if result.is_empty():return
	chapter._deliver(peer,result)
	if result.get("lock_outcome")=="opened":chapter._refresh_targets()
	chapter._share_story()

@rpc("any_peer","reliable")
func submit(cmd:String, serial:int, revision:int, seen_age:int)->void:
	if multiplayer.is_server():server_submit(multiplayer.get_remote_sender_id(),cmd,serial,revision,seen_age)

func send_command(cmd:String)->void:
	if state.is_empty() or result_time>0:return
	var elapsed:=roundi(display_age*1000.0)
	if cmd=="press":_press_time=.18
	if multiplayer.is_server(): server_submit(1,cmd,state.serial,state.revision,elapsed)
	else:submit.rpc_id(1,cmd,int(state.serial),int(state.revision),elapsed)

func _keys()->int:
	var mission=_mission()
	return mission.supply_count("Skeleton Key") if mission and mission.has_method("supply_count") else chapter.quests.item_count("SKELETON KEY")

func _input(event:InputEvent)->void:
	if not visible:return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo:
			match event.keycode:
				KEY_ENTER,KEY_KP_ENTER,KEY_E,KEY_SPACE:send_command("press")
				KEY_K:send_command("key")
				KEY_ESCAPE:send_command("cancel")
	elif event is InputEventMouseButton or event is InputEventMouseMotion or event is InputEventJoypadButton:
		get_viewport().set_input_as_handled()
		if event is InputEventMouseButton and event.pressed:
			if event.button_index==MOUSE_BUTTON_LEFT:
				var panel_pos:Vector2=(event.position-board_origin)/board_scale
				if KEY_PLATE.has_point(panel_pos) or Rect2(6,8,65,62).has_point(panel_pos):
					if _keys()>0:send_command("key")
				else:send_command("press")
			elif event.button_index==MOUSE_BUTTON_RIGHT:send_command("cancel")
		elif event is InputEventJoypadButton and event.pressed:
			_pad=event.device
			if event.button_index==JOY_BUTTON_A:send_command("press")
			elif event.button_index==JOY_BUTTON_B:send_command("cancel")

func _close() -> void:
	if visible and chapter.players.has(multiplayer.get_unique_id()):
		chapter.players[multiplayer.get_unique_id()].menu_open=_was_menu
		if Input.mouse_mode==Input.MOUSE_MODE_VISIBLE:Input.mouse_mode=_mouse_before
	hide()
	contact.stop()
	gears.stop()
	note.stop()
	_pad=-1
	state={}
	outcome="";feedback="";result_time=0.

func trap_for_party(at:Vector3,peer:int)->void:
	var seed_value:=peer ^ Time.get_ticks_msec()
	show_trap(at,seed_value)
	for guest in chapter._connected_guests():show_trap.rpc_id(guest,at,seed_value)

@rpc("authority","reliable")
func show_trap(at:Vector3,seed_value:int)->void:
	var mission=_mission()
	if not mission or not mission.has_method("lock_view"):return
	var burst=preload("res://campaign/lockpick/trap.gd").new()
	mission.add_child(burst)
	burst.global_position=at
	burst.start(seed_value)

func result_event(data:Dictionary)->void:
	if not data.has("lock_outcome"):return
	var value:=str(data.lock_outcome)
	if AUDIO.has(value):
		sfx.stream=AUDIO.opened if value=="next" else AUDIO.chest if value=="opened" else AUDIO[value]
		sfx.volume_db=-8. if value=="next" else -2.
		sfx.play()
	if value=="cancel":
		_close()
	elif value in ["opened","failed"] and visible:
		contact.stop()
		outcome=value
		feedback=str(data.get("text",""))
		result_time=.26 if data.has("lock_explosion") else .80
		queue_redraw()
	elif value=="miss":
		feedback="Промах · потеряно полсекунды"
		_feedback_time=.75
	elif value=="next":
		feedback="Механизм зафиксирован"
		_feedback_time=.52

func _sync_contact(dt:float)->void:
	var stage:=int(state.pins)
	display_age=maxf(0.,age-PRESENTATION_DELAY)
	if _next_green<0. or display_age>_next_green+.026:
		_next_green=Game.next_green(state,stage,display_age+.002)
	var until_peak:=_next_green-display_age
	var delay:=_output_delay+AudioServer.get_time_to_next_mix()
	if _sent_green!=_next_green and until_peak<=CLICK_PEAK+delay and _freeze_left<=0.:
		_sent_green=_next_green
		contact.play(clampf(CLICK_PEAK+delay-until_peak,0.,CLICK_PEAK))
	if contact.playing and _sent_green==_next_green and absf(until_peak)<.05:
		var heard:=contact.get_playback_position()+AudioServer.get_time_since_last_mix()-_playback_delay
		var from_audio:=_sent_green+heard+minf(dt*.5,.009)-CLICK_PEAK
		if absf(from_audio-display_age)<.018:display_age=maxf(0.,from_audio)
	var previous:=signal_zone
	signal_zone=Game.zone(state,stage,display_age)
	if previous!=signal_zone and signal_zone!=Game.NEUTRAL:
		if Game.kind(state,stage) in [Game.BOLTS,Game.SLIDERS]:
			note.stream=AUDIO.green if signal_zone==Game.GREEN else AUDIO.red
			note.play()
		if signal_zone==Game.GREEN and _pad>=0:Input.start_joy_vibration(_pad,.18,.37,.075)

func _process(dt:float)->void:
	if not is_instance_valid(chapter) or not is_inside_tree():return
	var transport:=multiplayer.multiplayer_peer
	if not transport or transport.get_connection_status()!=MultiplayerPeer.CONNECTION_CONNECTED:return
	var peer:=multiplayer.get_unique_id()
	_press_time=maxf(0.,_press_time-dt)
	_feedback_time=maxf(0.,_feedback_time-dt)
	if result_time>0:
		result_time-=dt
		if result_time<=0:_close()
		return
	var next:=local_state(peer)
	if next.is_empty():
		if visible:_close()
		return
	if not visible:
		_was_menu=chapter.players[peer].menu_open
		chapter.players[peer].menu_open=true
		_mouse_before=Input.mouse_mode
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		show()
		feedback=""
		_last_tick=-1
		_last_slot=-1
		_output_delay=clampf(AudioServer.get_output_latency(),0.,.28)
		# The stream playhead reports the end of the mixed buffer. This matters
		# for an output-disabled driver which reports zero hardware latency.
		_playback_delay=maxf(_output_delay,AudioServer.get_time_since_last_mix()+AudioServer.get_time_to_next_mix())
	if state.get("serial",-1)!=next.serial or state.get("pins",-1)!=next.pins:
		contact.stop()
		_next_green=-1.
		_sent_green=-1.
		_last_slot=-1;_pend_dir=0
		display_age=0.
		signal_zone=Game.NEUTRAL
	if state.get("serial",-1)!=next.serial or state.get("revision",-1)!=next.revision:
		age=float(next.elapsed_ms)/1000.
		_freeze_left=float(next.get("freeze_ms",0))*.001
		if _freeze_left>0.:contact.stop();_next_green=-1.;_sent_green=-1.
		remaining=float(next.left_ms)/1000.
	elif multiplayer.is_server():
		_freeze_left=float(next.get("freeze_ms",0))*.001
		age=float(next.elapsed_ms)/1000.
		remaining=float(next.left_ms)/1000.
	else:
		age+=maxf(0.,dt-_freeze_left)
		_freeze_left=maxf(0.,_freeze_left-dt)
		remaining=maxf(0.,remaining-dt)
	state=next
	_sync_contact(dt)
	var tick:=ceili(remaining)
	var slot:=Game.slot_at(state,state.pins,display_age)
	if _last_tick>=0 and tick!=_last_tick:
		gears.stream=AUDIO.timer if tick%2==0 else AUDIO.tock;gears.play()
	elif _last_slot>=0 and slot!=_last_slot and not gears.playing:
		match Game.kind(state,state.pins):
			Game.BOLTS:gears.stream=AUDIO.door;gears.play()
			Game.SLIDERS:gears.stream=AUDIO.piston;gears.play()
	if Game.kind(state,state.pins)==Game.PENDULUM:
		var dir:=signi(Game.angle_deg(state,state.pins,display_age)-Game.angle_deg(state,state.pins,maxf(0.,display_age-Game.FRAME)))
		if dir!=0 and dir!=_pend_dir and _pend_dir!=0:
			gears.stream=AUDIO.left if dir<0 else AUDIO.right;gears.play()
		if dir!=0:_pend_dir=dir
	_last_tick=tick;_last_slot=slot
	queue_redraw()

func _tile(key:String, rect:Rect2, tint:=Color.WHITE)->void:
	var r:Array=TILES.data[key]
	draw_texture_rect_region(ATLAS,rect,Rect2(r[0],r[1],r[2],r[3]),tint)

func _sprite(key:String,point:Vector2,extent:Vector2,tint:=Color.WHITE)->void:
	_tile(key,Rect2(point-extent*.5,extent),tint)

func _set_board(pos:=Vector2.ZERO, scale_xy:=Vector2.ONE)->void:
	draw_set_transform(board_origin+pos*board_scale,0.,board_scale*scale_xy)

func _device(stage:int, slot:int)->void:
	var area:=Rect2(Vector2(HOLES[slot]),SLOT)
	var kind:=Game.kind(state,stage)
	var base:=["pendulum_bg","spinney_bg","wackamole_bg","wackamole2_bg"]
	var seated:Array=state.get("seated",[])
	var at:=display_age if stage==state.pins else (float(seated[stage])*.001 if stage<seated.size() else 0.)
	var index:=Game.slot_at(state,stage,at)
	var zone:=signal_zone if stage==state.pins and outcome.is_empty() else Game.NEUTRAL
	var green:=index if zone==Game.GREEN or stage<int(state.pins) else -1
	var red:=index if zone==Game.RED else -1
	var shade:=Color.WHITE if stage==state.pins and outcome.is_empty() else Color(.70,.70,.70)
	_set_board(area.position,area.size/128.)
	_tile(base[kind], Rect2(0,0,128,128),shade)
	match kind:
		Game.PENDULUM,Game.WHEEL:
			var root:=Transform2D(Vector2(board_scale.x,0),Vector2(0,board_scale.y),board_origin)
			var local:=Transform2D(Vector2(area.size.x/128.,0),Vector2(0,area.size.y/128.),area.position)
			if kind==Game.WHEEL:
				var square:=minf(area.size.x*board_scale.x,area.size.y*board_scale.y)/128.
				var scale_local:=Vector2.ONE*square/board_scale
				local=Transform2D(Vector2(scale_local.x,0),Vector2(0,scale_local.y),area.get_center()-64.*scale_local)
				draw_set_transform_matrix(root*local)
			var pivot:=Vector2(64,93) if kind==Game.PENDULUM else Vector2(64,64)
			var radius:=61. if kind==Game.PENDULUM else 47.
			for i in 6:
				var mark:=Game.mark(state,stage,i)
				if mark==Game.NEUTRAL:continue
				var degree:float=151.+i*12.-180. if kind==Game.PENDULUM else (Game.SECTORS[i]+Game.SECTORS[i+1])*.5
				var center:=pivot+Vector2.UP.rotated(deg_to_rad(degree))*radius
				var sprite:=("pendulum_section" if kind==Game.PENDULUM else "spinney_piece")+str(i+1)+("green" if mark==Game.GREEN else "red")
				_sprite(sprite,center,Vector2(19,19) if kind==Game.PENDULUM else Vector2(15.5,15.5),shade if i==index else shade*Color(.78,.78,.78))
			var degree:=float(Game.angle_deg(state,stage,at))
			draw_set_transform_matrix(root*local*Transform2D(deg_to_rad(degree-180. if kind==Game.PENDULUM else degree),pivot))
			if kind==Game.PENDULUM:_tile("pendulum_needle",Rect2(-4,-74,8,158),shade)
			else:
				_tile("spinney_gearbg",Rect2(-46,-46,92,92),shade)
				_draw_wheel_index(shade)
		Game.BOLTS:
			for i in 6:
				if i!=index:continue
				var color:="green" if i==green else ("red" if i==red else "grey")
				_sprite("wackamole_doors"+color,BOLTS[i],Vector2(29,29),shade)
			if index>=0:_sprite("wackamole_ringhl",BOLTS[index],Vector2(36,36))
		Game.SLIDERS:
			for i in 6:
				var y:=20.+17.5*i
				var color:="green" if i==green else ("red" if i==red else "gray")
				var x:=26. if i==index else 12.
				_tile("wackamole2_on"+color+"l" if i==index else "wackamole2_offgrayl",Rect2(x,y-7,64,14),shade)
				_tile("wackamole2_onr" if i==index else "wackamole2_offr",Rect2(97,y-7,29,14),shade)
				if i==index:draw_rect(Rect2(17,y-8,94,16),Color("#e1c583"),false,1.5)
	_set_board()
	if stage==state.pins and outcome.is_empty():
		draw_rect(area.grow(1.),Color("#f7d782"),false,2.0)
	elif stage<state.pins or outcome=="opened":
		_sprite("winplate",area.get_center(),Vector2(29,37))
	if stage==state.pins and outcome=="failed":_sprite("loseplate",area.get_center(),Vector2(36,44))

func _draw_wheel_index(tint:Color):
	# The brass wheel has its own black diamond. The front bearing stays centred.
	draw_colored_polygon(PackedVector2Array([Vector2(-2.5,-37),Vector2(0,-48),Vector2(2.5,-37)]),Color("fff1ac")*tint)
	_sprite("spinney_gearfrontplate",Vector2.ZERO,Vector2(52,52),tint)

func _label(y:float,text:String,font_size:int,color:Color)->void:
	var font:=ThemeDB.fallback_font
	draw_string_outline(font,Vector2(8,y),text,HORIZONTAL_ALIGNMENT_CENTER,size.x-16,font_size,3,Color("#171411"))
	draw_string(font,Vector2(8,y),text,HORIZONTAL_ALIGNMENT_CENTER,size.x-16,font_size,color)

func _draw()->void:
	if state.is_empty():return
	draw_rect(Rect2(Vector2.ZERO,size),Color(.03,.024,.018,.77))
	var factor:=minf((size.x-8.)/750.,(size.y-50.)/524.)
	var extent:=Vector2(750,524)*factor
	board_origin=Vector2((size.x-extent.x)*.5,maxf(1.,(size.y-extent.y-48.)*.5))
	board_scale=extent/512.
	_set_board()
	_tile("coverbackgroundplate",Rect2(0,0,512,512))
	for slot in 8:
		if slot<int(state.count) and slot<=int(state.pins):_device(slot,slot)
		else:_tile("coverbackgroundplate",Rect2(Vector2(HOLES[slot]),SLOT))
	_set_board()
	_tile("lockpickback",Rect2(0,0,512,512))
	var keys:=_keys()
	draw_string(FACE,Vector2(22,65),"K",HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color("#67bb4c"))
	draw_string(FACE,Vector2(41,43),"×"+str(keys),HORIZONTAL_ALIGNMENT_LEFT,-1,16)
	if keys>0:_tile("skeletonkeyplate",KEY_PLATE)
	var fraction:=clampf(remaining*1000./float(state.duration),0.,1.)
	# 640 px PC board: timer_x = 135 + 337 * remaining / initial.
	var timer_x:float=(135.+337.*fraction)*.8+12.
	_sprite("timersliderarrows",Vector2(timer_x,31),Vector2(25.6,29.))
	var root:=Transform2D(Vector2(board_scale.x,0),Vector2(0,board_scale.y),board_origin)
	draw_set_transform_matrix(root*Transform2D(deg_to_rad((timer_x+4.)*5.09),Vector2(timer_x,44)))
	_sprite("gametimerplate",Vector2.ZERO,Vector2(22,24))
	_set_board()
	if outcome.is_empty():
		_tile("highlight",Rect2(Vector2(HOLES[int(state.pins)])+Vector2(3,4),SLOT-Vector2(6,8)),Color("#ffe3ac"))
	_set_board()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	var foot:=board_origin.y+extent.y
	draw_rect(Rect2(0.,foot+2.,size.x,maxf(0.,size.y-foot-2.)),Color(.036,.030,.022,.88))
	var line:=str(NAMES[Game.kind(state,int(state.pins))])+"  ·  %d / %d"%[mini(int(state.pins)+1,int(state.count)),int(state.count)]
	if not outcome.is_empty() or _feedback_time>0.:line=feedback
	var desc:="Enter / ЛКМ — зафиксировать на зелёном     Esc — отойти"
	if keys>0:desc+="     K — ключ"
	_label(foot+18.,line,clampi(roundi(16*factor),12,17),Color("#f2d793"))
	_label(foot+37.,desc,clampi(roundi(15*factor),11,16),Color("#e2d3ba"))
