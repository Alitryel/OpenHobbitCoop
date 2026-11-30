extends RefCounted
## SpawnMinion0..2 from the guardian's StateControl. The heavy damage link is
## driven by standing_NormalFlinch after a minion is defeated.
const Body:=preload("res://campaign/creature_body.gd")
var stage:Node3D
var rows:=[]
var bodies:={}
var hp:={}
var index:=0
var exposed:=0.
var recovering:=0.
var bite:=0.
var step:=0.
var clip:=""
var clock:=0.
var local_clip:=""
var previous_index:=-1

func setup(world:Node3D) -> void:
	stage=world
	rows=world.STORY.data.minions
	for row:Dictionary in rows:
		var actor:Node3D=stage.cast.actor_by_guid(row.id)
		bodies[row.id]=Body.attach(actor,row.id,"LittleRockBadger",1.05,17)
		hp[row.id]=int(row.hp)
	refresh()

func active() -> String:
	return str(rows[index].id) if index<rows.size() else ""

func refresh() -> void:
	var current:=active()
	for row:Dictionary in rows:
		var body:StaticBody3D=bodies[row.id]
		var actor:Node3D=stage.cast.actor_by_guid(row.id)
		var alive:bool=row.id==current and hp[row.id]>0 and stage._guardian_hp>0
		var dying:bool=row.id==current and clip=="deathfront" and recovering>0
		actor.visible=alive or dying
		body.collision_layer=17 if alive and stage.flags.has("lianna") else 0
	if current!="" and (local_clip!=clip or previous_index!=index):
		if clip!="":stage.cast.clip(current,clip,clip in ["idle","run","combat_idle"])
	previous_index=index
	local_clip=clip

func _play(next:String) -> void:
	if next!=clip:
		clip=next
		refresh()

func hit(id:String,damage:int) -> Dictionary:
	if id!=active() or not stage.flags.has("lianna") or hp.get(id,0)<=0:return {}
	var previous:int=hp[id]
	hp[id]=maxi(0,previous-damage)
	if hp[id]==0:
		exposed=5.
		recovering=1.2
		_play("deathfront")
		stage._guardian_action="stand_up"
		stage._guard_victim=0
		stage.cast.clip(stage.GUARD,"stand_up")
		stage._reward(int(rows[index].courage))
	else:
		recovering=.34
		_play("StrongFlinch")
	return {"hit_id":id,"previous_hp":previous,"text":"Страж встал на задние лапы — живот открыт!" if hp[id]==0 else "Удар по приспешнику"}

func close_opening(success:bool) -> void:
	exposed=0.
	if index>=rows.size():return
	if success:index+=1
	elif hp[active()]<=0:hp[active()]=int(rows[index].hp)
	recovering=0.
	bite=.5
	clip="idle"
	refresh()

func advance(delta:float,members:Dictionary) -> Dictionary:
	if stage._guardian_hp<=0 or not stage.flags.has("lianna"):return {}
	var id:=active()
	if id=="":return {}
	clock+=delta
	recovering=maxf(0.,recovering-delta)
	if exposed>0:
		exposed=maxf(0.,exposed-delta)
		if exposed<=0:
			close_opening(false)
			stage._guardian_action="combat_idle"
			stage.cast.clip(stage.GUARD,"combat_idle",true)
		elif recovering<=0:refresh()
		return {}
	if recovering>0:return {}
	bite=maxf(0.,bite-delta)
	step+=delta
	if step<.065:return {}
	var dt:=step;step=0.
	var mark:Node3D=stage.cast.actor_by_guid(id)
	var target:int=0
	var distance:=14.
	for peer:int in members:
		var p:Node3D=members[peer]
		var d:=p.global_position.distance_to(mark.global_position)
		if d<distance and stage.combat._can_reach(mark,p):distance=d;target=peer
	if not target:
		_play("idle")
		return {}
	var at:Vector3=members[target].global_position
	var dir:Vector3=(at-mark.global_position).slide(Vector3.UP).normalized()
	if dir.length_squared()>.01:mark.rotation.y=atan2(-dir.x,-dir.z)
	if distance<1.65:
		if bite<=0:
			bite=2.8
			recovering=.58
			_play("bite")
			stage.combat.damage(target,1)
			if stage.combat.health(target)<=0:
				stage.combat.vitals[target]=stage.combat.capacity
				return {"respawn":{target:stage.checkpoint()}}
		return {}
	var destination:Vector3=mark.global_position+dir*dt*2.4
	var h:Dictionary=stage.combat._ray(destination+Vector3.UP*.75,destination-Vector3.UP*1.3)
	if not h.is_empty() and h.normal.y>.56 and Body.clears_party(bodies[id],h.position,members):
		mark.global_position=h.position
		_play("run")
	return {}

func state() -> Dictionary:
	var info:={"index":index,"hp":hp.duplicate(),"exposed":snappedf(exposed,.1),"recover":snappedf(recovering,.1),"bite":snappedf(bite,.1),"clip":clip}
	if active()!="":
		var mark:Node3D=stage.cast.actor_by_guid(active())
		info.p=[snappedf(mark.position.x,.02),snappedf(mark.position.y,.02),snappedf(mark.position.z,.02),snappedf(mark.rotation.y,.02)]
	return info

func restore(info:Dictionary) -> void:
	if info.is_empty():return
	index=clampi(int(info.index),0,rows.size());hp=info.hp.duplicate()
	exposed=float(info.exposed);recovering=float(info.recover);bite=float(info.bite);clip=str(info.clip)
	if active()!="" and info.has("p"):
		var mark:Node3D=stage.cast.actor_by_guid(active())
		mark.position=Vector3(info.p[0],info.p[1],info.p[2])
		mark.rotation.y=info.p[3]
	refresh()
