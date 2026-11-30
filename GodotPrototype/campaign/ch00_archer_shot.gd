extends Node3D
## Native archer prop socket and a seekable impact for Bal1's three shots.
const ARCHER := "0D8AD590_E29A0400"
const AIM := "0D8ADD11_16FD9400"
const TRACKS := preload("res://campaign/ch00/props/archer.json")
const IMPACT := 3.133333
const NOCK := 1.5
const RELEASE := 2.89
const NOCK_Z := .959
const KEGS := ["0D8ADD11_16FB6C00","0D8ADD11_16FC2C01","0D8ADD11_16FC4801"]
var stage:Node3D
var socket:=BoneAttachment3D.new()
var bow:Node3D
var arrow:Node3D
var rig:Skeleton3D
var fingers := -1
var release_nock := Vector3.ZERO
var flames:Array[Node3D]=[]
var flash:=OmniLight3D.new()
var spent_before_shot:Dictionary={}

func set_spent(broken:Dictionary,scene_start:float)->void:
	spent_before_shot.clear()
	for id:String in KEGS:
		if broken.has(id) and float(broken[id])<=scene_start+.001:
			spent_before_shot[id]=true

func bind(source:Node3D) -> void:
	stage=source
	var actor:Dictionary=stage.units[ARCHER]
	rig=actor.rig
	fingers=rig.find_bone("RHandBone")
	stage.animate(ARCHER,"Shootbow",false,RELEASE-2.7)
	rig.force_update_all_bone_transforms()
	release_nock=actor.node.to_local(_fingers_world())
	stage.animate(ARCHER,actor.record.idle,true)
	rig.add_child(socket)
	socket.bone_name="LHandBone"
	bow=preload("res://campaign/ch00/props/bow_goblin.glb").instantiate()
	socket.add_child(bow)
	var grip:Array=TRACKS.data.shootbow.keys[0]
	bow.position=Vector3(grip[0],grip[1],grip[2])
	bow.quaternion=Quaternion(grip[3],grip[4],grip[5],grip[6]).normalized()
	arrow=preload("res://campaign/ch00/props/arrow_goblin.glb").instantiate()
	add_child(arrow)
	add_child(flash)
	flash.light_color=Color("#ffb453")
	flash.omni_range=10.0
	for i in KEGS.size():
		var effect:=preload("res://campaign/ch00_powder_fx.gd").new()
		add_child(effect)
		effect.position=stage.objects[KEGS[i]].position+Vector3.UP*.8
		effect.configure(i)
		flames.append(effect)
	reset()

func _fingers_world() -> Vector3:
	return rig.to_global(rig.get_bone_global_pose(fingers).origin)

func reset() -> void:
	socket.hide()
	arrow.hide()
	flash.hide()
	for sprite in flames:sprite.hide()
	if stage.units[ARCHER].has("prop"):stage.units[ARCHER].prop.show()

func seek(t:float) -> void:
	var guard:Dictionary=stage.units[ARCHER]
	socket.visible=t>=1.5 and t<IMPACT+.15
	if guard.has("prop"):guard.prop.visible=not socket.visible
	var target:Vector3=stage.native_pos(AIM)
	arrow.visible=t>=NOCK and t<IMPACT
	if arrow.visible:
		var mark:Vector3=guard.node.to_global(release_nock)
		var aim:Vector3=to_global(target)
		var forward:Vector3=mark.direction_to(aim)
		var tail:=mark
		if t<RELEASE:
			tail=_fingers_world()
			var rest:Vector3=rig.to_global((rig.get_bone_global_pose(rig.find_bone("LHandBone"))*bow.transform).origin)
			var across:=tail.direction_to(rest)
			if across.length_squared()>.5:
				forward=across.slerp(forward,smoothstep(2.64,RELEASE,t)).normalized()
		else:
			var u:=clampf((t-RELEASE)/(IMPACT-RELEASE),0.,1.)
			tail=mark.lerp(aim-forward*1.532,u)+Vector3.UP*.1*sin(u*PI)
		# The imported arrow points along -Z, with its nock at +0.959 metres.
		arrow.global_position=tail+forward*NOCK_Z
		arrow.look_at(arrow.global_position+forward,Vector3.RIGHT if absf(forward.y)>.98 else Vector3.UP)
	var contact: float = stage.DATA.data.breakables[KEGS[0]].spike_contact_frame / 30.0
	var age:=t-IMPACT-contact
	var cam:=get_viewport().get_camera_3d()
	flash.hide()
	var intensity:=0.
	for i in flames.size():
		if spent_before_shot.has(KEGS[i]):
			flames[i].hide()
			continue
		var local_age:=age-(.2 if i==1 else 0.0)
		if cam:flames[i].seek(local_age,cam)
		var flash_age:=age if spent_before_shot.is_empty() else local_age
		if flash_age>=0. and flash_age<.52:
			var strength:=5.*(1.-flash_age/.52)
			if strength>intensity:
				intensity=strength
				flash.position=target if spent_before_shot.is_empty() else flames[i].position
	if intensity>0.:
		flash.light_energy=intensity
		flash.show()
