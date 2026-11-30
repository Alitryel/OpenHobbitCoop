extends Node3D

const Staging := preload("res://campaign/ch00_stage.gd")
const DATA := Staging.DATA
const HERO := Staging.HERO
var stage: Node3D
var _camera: Camera3D
var _prior: Camera3D
var _hero: Node3D
var _hero_pc: Node3D
var role:="":
	set(value):
		if role==value:return
		role=value
		if not _id.is_empty() and _hero and _hero_pc:
			_equip_cast()
var _hero_equipment:=preload("res://ch01_actor_motion.gd").new()
var _native_tool:=preload("res://ch01_actor_motion.gd").new()
var _native_blade:ShaderMaterial
var _grip: BoneAttachment3D
var _sword: Node3D
var _players := {}
var _shade: ColorRect
var _overlay: CanvasLayer
var _id := ""
var speech := preload("res://campaign/ch00_cinema_voice.gd").new()
var _bilbo_face: Skeleton3D
var archer:=preload("res://campaign/ch00_archer_shot.gd").new()

func bind(source: Node3D) -> void:
	stage = source
	add_child(speech)
	add_child(archer)
	archer.bind(stage)
	_camera = Camera3D.new()
	_camera.near = 0.05
	_camera.far = 2400
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(_camera)
	_camera.clear_current()
	_hero = preload("res://campaign/ch00/actors/bilbo.glb").instantiate()
	_hero_pc = preload("res://ch01_actors/bilbo.glb").instantiate()
	for visual: Node3D in [_hero,_hero_pc]:
		add_child(visual)
		visual.hide()
		_players[visual] = visual.find_children("*","AnimationPlayer",true,false)[0]
	_hero_equipment.bind(_hero_pc)
	_hero_equipment.equip_sting()
	var rig: Skeleton3D = _hero.find_children("*","Skeleton3D",true,false)[0]
	_native_tool.bind(_hero)
	_bilbo_face = rig
	_grip = BoneAttachment3D.new()
	rig.add_child(_grip)
	_sword = preload("res://campaign/ch00/props/sting.glb").instantiate()
	_grip.add_child(_sword)
	_native_blade=preload("res://party_arms/weapons.gd").install_glow(_sword,.47)
	_overlay = CanvasLayer.new()
	_overlay.layer = 1
	add_child(_overlay)
	_shade = ColorRect.new()
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_shade)
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.hide()

func close() -> void:
	speech.reset()
	archer.reset()
	_id = ""
	_hero.hide()
	_hero_pc.hide()
	_overlay.hide()
	if _camera.current and is_instance_valid(_prior): _prior.make_current()
	else: _camera.clear_current()
	stage.indoor(false)

func seek(id: String, t: float) -> void:
	if not is_visible_in_tree():
		if not _id.is_empty(): close()
		return
	if _id != id:
		begin(id)
	speech.clear_pose()
	var scene: Dictionary = DATA.data.cinema.scenes[id]
	var shade := 0.0
	var selected_camera:Dictionary={}
	for act: Dictionary in scene.actions:
		if float(act.Offset) > t: continue
		var clock: float = clampf(t-float(act.Offset),0.0,float(act.Duration))
		match int(act.Type):
			4:
				selected_camera=act
			2:
				if act.Character == HERO:
					var native: bool = DATA.data.cinema.roots.has(act.AnimName)
					var visual := _hero if native else _hero_pc
					_hero.visible = native
					_hero_pc.visible = not native
					_show_hero(visual,act.AnimName,clock)
				else:
					stage.animate(act.Character,act.AnimName,false,clock)
			8:
				if clock < float(act.Duration):
					match int(act.FXType):
						1: shade = maxf(shade,1.0-clock/maxf(act.Duration,0.001))
						2: shade = maxf(shade,clock/maxf(act.Duration,0.001))
	speech.sample_at(id,t,_bilbo_face,stage.units)
	if not selected_camera.is_empty():
		_shot_camera(selected_camera,t-float(selected_camera.Offset))
	if scene.name=="Bal1 Cin":archer.seek(t)
	if scene.name=="Cine03 - BagEnd":stage.seek_hearth(t,_camera)
	_shade.color = Color(0,0,0,shade)
	if not _camera.current: _camera.make_current()

func _equip_cast() -> void:
	for visual:Node3D in [_hero,_hero_pc]:preload("res://campaign/interface/wardrobe.gd").stage(visual,role)
	var cast_role:String=_hero.get_meta("costume_role","bilbo")
	_hero_equipment.equip_personal(cast_role)
	if _hero_equipment.signature_role.is_empty():
		_native_tool.unequip_staff()
		_sword.show()
	else:
		_native_tool.equip_personal(cast_role)
		_sword.hide()

func _process(delta:float)->void:
	if _id.is_empty() or not (_hero.visible or _hero_pc.visible):return
	var at:=_hero.global_position if _hero.visible else _hero_pc.global_position
	_hero_equipment.update_sting(get_parent(),at,delta)
	if _native_blade:_native_blade.set_shader_parameter("threat",_hero_equipment._glow)

func begin(id: String) -> void:
	_equip_cast()
	speech.reset()
	archer.reset()
	var current := get_viewport().get_camera_3d()
	if current != _camera: _prior = current
	_id = id
	var scene: Dictionary = DATA.data.cinema.scenes[id]
	stage.indoor(scene.name=="Cine03 - BagEnd")
	_hero.hide()
	_hero_pc.hide()
	_overlay.show()
	for act: Dictionary in scene.actions:
		if int(act.Type) != 6 or not DATA.data.volumes.has(act.Location): continue
		var node: Node3D = _hero_pc if act.Object==HERO else (stage.units[act.Object].node if stage.units.has(act.Object) else null)
		if not node: continue
		if act.Object==Staging.BOLG and scene.pop_at_end:
			var placed:Dictionary=stage.units[act.Object].record
			node.position=stage.point(placed.p)
			node.rotation_degrees=Vector3(0,placed.r[1]+180.0,0)
			continue
		var pos: Vector3 = stage.native_pos(act.Location)
		if act.Object==HERO and (float(act.Offset)>0 or scene.name=="Cine03 - BagEnd"):continue
		node.position = pos
		if DATA.data.volumes.has(act.Facing):
			var toward: Vector3 = stage.native_pos(act.Facing)-pos
			node.rotation.y = atan2(-toward.x,-toward.z)
		node.show()
		if node == _hero_pc: _show_hero(node,"idle_weapon",0.0)
	if scene.name=="Cine02 - Bolg Pt2":
		# The second scene inherits the hero mark from the first. Resolve it
		# explicitly too, since a late peer can enter during this shot.
		var first:Dictionary=DATA.data.cinema.scenes["0D8AD211_5AB5F000"]
		for a in first.actions:
			if a.Type==6 and a.Object==HERO:
				_hero_pc.position=stage.native_pos(a.Location)
				var toward:Vector3=stage.native_pos(a.Facing)-_hero_pc.position
				_hero_pc.rotation.y=atan2(-toward.x,-toward.z)
		_hero_pc.show()

func _shot_camera(shot:Dictionary,clock:float) -> void:
	var keys:Array=DATA.data.cinema.cameras[shot.Target]
	var frame:=clampf(clock*30.0,0,keys.size()-1)
	var a:Array=keys[floori(frame)]
	var b:Array=keys[ceili(frame)]
	_camera.position=_p(a).lerp(_p(b),frame-floorf(frame))
	_camera.quaternion=_q(a).slerp(_q(b),frame-floorf(frame))*Quaternion(Vector3.UP,PI)
	var aim:Dictionary=DATA.data.cinema.aims.get(shot.Target,{})
	if not aim.is_empty():
		var target:=Vector3.INF
		if DATA.data.volumes.has(aim.id):target=stage.native_pos(aim.id)
		elif stage.units.has(aim.id):target=stage.units[aim.id].node.position
		elif aim.id==HERO:target=_hero.position if _hero.visible else _hero_pc.position
		if target.is_finite():
			var mark:=to_global(target+_p(aim.offset))
			if _camera.global_position.distance_squared_to(mark)>.0001:_camera.look_at(mark)
	_camera.fov=rad_to_deg(lerpf(shot.StartFOV,shot.EndFOV,clampf(clock/maxf(shot.Duration,.001),0,1)))


func _show_hero(visual: Node3D, clip: String, t: float) -> void:
	var ap: AnimationPlayer = _players[visual]
	if ap.has_animation(clip):
		if ap.assigned_animation != clip:
			ap.play(clip)
			ap.pause()
		ap.seek(t,true)
	if visual==_hero_pc:
		_hero_equipment.active_clip=clip
		_hero_equipment._update_grip(t)
	if not DATA.data.cinema.roots.has(clip): return
	var frames: Array = DATA.data.cinema.roots[clip]
	var k := clampf(t*30,0,frames.size()-1)
	visual.position = _p(frames[floori(k)]).lerp(_p(frames[ceili(k)]),k-floorf(k))
	var track: Dictionary = Staging.ATTACH.data.HERO.get(clip,{})
	_grip.visible = not track.is_empty()
	if not _native_tool.signature_role.is_empty():
		_native_tool.active_clip=clip
		_native_tool._update_grip(t)
		_native_tool._grip.visible=_grip.visible
	if not track.is_empty():
		var item: Array = track.keys[mini(floori(k),track.keys.size()-1)]
		_grip.bone_name = track.bone
		_sword.position = _p(item)
		_sword.quaternion = _q(item)

func _p(v: Array) -> Vector3:
	return Vector3(v[0],v[1],v[2])

func _q(v: Array) -> Quaternion:
	return Quaternion(v[3],v[4],v[5],v[6]).normalized()

