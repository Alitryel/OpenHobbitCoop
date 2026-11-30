extends Node3D
## Visual instance of Meridian pickup::SpawnCouragePickups. Inventory is awarded
## by the authoritative quest action. These meshes have no pickup or collision.
const Flight := preload("res://chapter_pickup_flight.gd")
const Glow := preload("res://campaign/ch00_powder_fx.gd")
const TRAVEL := preload("res://ch01_world/courage_flight/effect.json")
# pickup::BreakDownCP at 0x004B2600; these are every positive reward in CH01.
const SPLITS := {
	10:[1,1,1,1,1,5],
	25:[5,5,5,5,5],
	50:[5,5,10,10,10,10],
	75:[5,5,10,10,10,10,25],
	100:[5,5,10,10,10,10,25,25]
}
var pieces:Array[Dictionary]=[]
var age:=0.0
var recipient:Node3D
var giver:Node3D
var cinema:Node3D
var speaker_guid:String
var initialized:=false
var start:=Vector3.ZERO
var awards:Array
var materials:Dictionary={}

func launch(world:Node3D,actors:Node3D,shot:Node3D,member:Node3D,speaker:String,groups:Array,seed_value:int)->void:
	recipient=member
	cinema=shot
	speaker_guid=speaker
	awards=groups.duplicate()
	if speaker!="":giver=actors.actor_by_guid(speaker)
	var random:=RandomNumberGenerator.new()
	random.seed=seed_value
	for group:int in groups:
		for value:int in SPLITS[group]:
			var suffix:=20 if value==25 else value
			var gem:MeshInstance3D=world.create_visual("inst_couragepoint_%d.rgeom"%suffix)
			add_child(gem)
			gem.hide()
			# GLOWCP_TRAVEL replaces the idle pickup's flare while airborne.
			if gem.has_node("CourageGlow"):gem.get_node("CourageGlow").hide()
			# The launched gem in Meridian has a dark rim around the lit core.
			# The larger inward-facing shell samples the black swatch in [D].
			if not materials.has(value):
				var surfaces:Array[Material]=[]
				for i in gem.mesh.get_surface_count():
					var material:StandardMaterial3D=gem.mesh.surface_get_material(i).duplicate()
					material.transparency=BaseMaterial3D.TRANSPARENCY_DISABLED
					material.emission_enabled=false
					material.albedo_color=Color.WHITE
					if material.resource_name.ends_with("_shell"):
						material.roughness=.45
					surfaces.append(material)
				materials[value]=surfaces
			for i in gem.mesh.get_surface_count():gem.set_surface_override_material(i,materials[value][i])
			gem.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gem.rotation.y=random.randf_range(0,TAU)
			var glow:=Glow.new()
			add_child(glow)
			glow.configure(random.randi(),TRAVEL,true)
			var spread:=Vector3.BACK.rotated(Vector3.UP,random.randf_range(0,TAU))*random.randf_range(.24,.98)
			pieces.append({"gem":gem,"glow":glow,"spread":spread,"rise":random.randf_range(.35,.60),
				"delay":random.randf_range(0,.22),"launch":random.randf_range(.28,.48),
				"chase":random.randf_range(.5,1.),"lift":random.randf_range(100,200)*Flight.SOURCE_SCALE,
				"history":[],"center":gem.get_aabb().get_center().y})
	add_to_group("ch01_flying_reward")

func _past(at:float,samples:Array)->Vector3:
	var prior:Vector4=samples[0]
	for i in range(1,samples.size()):
		var next:Vector4=samples[i]
		if next.w>=at:
			var t:=clampf(inverse_lerp(prior.w,next.w,at),0,1)
			return Vector3(prior.x,prior.y,prior.z).lerp(Vector3(next.x,next.y,next.z),t)
		prior=next
	return Vector3(prior.x,prior.y,prior.z)

func _process(dt:float)->void:
	if not is_instance_valid(recipient) or not recipient.is_inside_tree():
		queue_free()
		return
	var mark:Node3D=cinema.staged_actor(cinema.BILBO,recipient)
	var feet:=mark.global_position if mark else recipient.global_position
	if not initialized:
		var speaker:Node3D=cinema.staged_actor(speaker_guid,recipient) if giver else null
		if not speaker:speaker=giver
		start=(speaker.global_position+Vector3.UP*1.12) if speaker else feet+Flight.AIM
		initialized=true
	var camera:=get_viewport().get_camera_3d()
	var finished:=true
	for part in pieces:
		var elapsed:=age-float(part.delay)
		var travel:float=part.launch+part.chase
		if elapsed>=travel+.5:continue
		finished=false
		if elapsed<0:continue
		var outer:Vector3=start+part.spread+Vector3.UP*float(part.rise)
		var pos:Vector3
		if elapsed<float(part.launch):
			pos=Flight.arc(start,outer,elapsed/float(part.launch),float(part.rise))
		else:
			pos=Flight.arc(outer,feet+Flight.AIM,clampf((elapsed-float(part.launch))/float(part.chase),0,1),part.lift)
		part.gem.visible=elapsed<travel
		part.gem.global_position=pos-Vector3.UP*float(part.center)
		part.gem.rotation.y+=dt*2.7
		part.glow.global_position=pos
		var history:Array=part.history
		history.append(Vector4(pos.x,pos.y,pos.z,elapsed))
		while history.size()>2 and history[1].w<elapsed-.53:history.pop_front()
		if camera:part.glow.seek(elapsed,camera,_past.bind(history),travel)
	if finished:queue_free()
	age+=dt
