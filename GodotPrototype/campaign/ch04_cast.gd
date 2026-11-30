extends Node3D
const SOURCE:=preload("res://campaign/ch04_data/actors.json")
const Motion:=preload("res://ch01_actor_motion.gd")
const Body:=preload("res://campaign/creature_body.gd")
var inhabitants:={}
var motions:={}
var records:={}
var bodies:={}
var wolves:={}
var goblins:Array[String]=[]
const TROLL:="0D8AD40C_C9071800"
func _ready()->void:
	for row:Dictionary in SOURCE.data:
		var mark:=Node3D.new()
		mark.name=row.id
		mark.position=Vector3(row.p[0],row.p[1],row.p[2])*.017
		mark.rotation_degrees=Vector3(row.r[0],row.r[1]+180.,row.r[2])
		add_child(mark)
		inhabitants[row.id]=mark
		records[row.id]=row
		var model:=load(str(row.model)) as PackedScene
		if not model:continue
		var visual:=model.instantiate() as Node3D
		visual.scale*=float(row.scale)
		mark.add_child(visual)
		var anim:=Motion.new()
		if anim.bind(visual):
			motions[row.id]=anim
			play(row.id,[row.idle,"idle","standidle","fly"])
		mark.visible=bool(row.active) and row.layer!="OH_CAMERAS"
		if row.kind in ["Wolf","StormWolf","Goblin Guard","BridgeTroll","Imp Blue","Imp Purple","Imp Red","Bat"]:
			var height:=5.5 if row.kind=="BridgeTroll" else (.7 if str(row.kind).begins_with("Imp ") or row.kind=="Bat" else 2.2)
			var kind:String="Goblin Slave" if row.kind=="Goblin Guard" else str(row.kind)
			bodies[row.id]=Body.attach(mark,row.id,kind,height,Body.BODY_LAYER)
			if row.kind=="Goblin Guard":goblins.append(str(row.id));set_active(row.id,false)
			elif row.kind=="BridgeTroll":set_active(row.id,false)
			else:wolves[row.id]=true
	goblins.sort_custom(func(a,b):return records[a].name<records[b].name)
func actor_by_guid(guid:String)->Node3D:return inhabitants.get(guid)
func play(id:String,options:Array,loop:=true)->void:
	if not motions.has(id):return
	var motion:RefCounted=motions[id]
	var ap:AnimationPlayer=motion.animation_player
	for name in options:
		for clip in ap.get_animation_list():
			if str(clip).nocasecmp_to(str(name))==0:
				if motion.active_clip!=clip or not ap.is_playing():motion.play_clip(clip,loop)
				return
func set_active(id:String,on:bool)->void:
	if not inhabitants.has(id):return
	inhabitants[id].visible=on
	if bodies.has(id):bodies[id].collision_layer=Body.BODY_LAYER if on else 0
