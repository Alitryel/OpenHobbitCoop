extends RefCounted
## Ambient staging stays on the original interaction marks. Story scenes use their own actors.
const HANNA := "CA3DDD8E_6EB85001"
const VISITOR := "CA3DD711_D41F9C00"
const KILI := "CA3DDC50_040FE800"
const CHILDREN := ["CA3DD48F_5BA30400","CA3DD58F_5BD13800","CA3DD58F_5BD28001","CA3DD58F_5BD6DC00"]
# Imported actions in seconds. The orchard keeper watches his canopy; the
# farmer tests the soil, while Bombur looks over his stall and its provisions.
const SWEEPERS := [HANNA,VISITOR,"CA3DDD8E_6EC92401","CA3DDD8E_6F151801"]
const CHORES := {
	KILI:[["StandIdle3",7.],["LookAround",6.],["StandIdle",5.],["GestureAtWall",3.2]],
	"CA3DDD8E_6EB33800":[["Lookup",8.07],["Idle",4.1],["ScratchFace",4.],["GrabHips",6.67]],
	"CA3DDD8E_6F1AC001":[["KickDirt",2.37],["Idle",3.8],["GrabHips",6.67],["Lookup",8.07]],
	"CA3DDD8E_6EC92401":[["Sweep",8.],["Idle",4.8],["ScratchFace",4.],["Lookup",8.07],["GrabHips",6.67]],
	"CA3DDD8E_6F151801":[["Sweep",6.],["GrabHips",6.67],["Idle",5.5],["Lookup",8.07]],
	"CA3DDD8E_6F161002":[["Lookup",8.07],["KickDirt",2.37],["Idle",4.7],["ScratchFace",4.]],
	"CA3DDD90_04216C00":[["StandIdle2",5.2],["LookAround",5.8],["StandIdle",5.2],["Handoff",3.2]],
	"CA3DDD8E_6ED94C01":[["Idle",6.4],["SeatedPlay",11.],["Idle",4.8]]
}
var home := {}
var yaws := {}
func setup(actors:Dictionary) -> void:
	for guid:String in participants():
		home[guid]=actors[guid].position
		yaws[guid]=actors[guid].rotation.y

func participants() -> Array:
	return CHORES.keys()+CHILDREN+[HANNA]

func face(from:Vector3,to:Vector3) -> float:
	var d:=to-from
	return atan2(-d.x,-d.z)

func visitor_path() -> Curve3D:
	var path:=Curve3D.new()
	for point:Vector3 in [Vector3(-56.731,-12.116,12.217),Vector3(-56.731,-12.214,9.217),
			Vector3(-58.0,-12.35,9.2),Vector3(-60.0,-12.50,9.2),Vector3(-61.8,-12.47,9.2),Vector3(-63.25,-12.29,9.2)]:
		path.add_point(point)
	return path

func _series(time:float, rows:Array) -> Array:
	var duration:=0.
	for row:Array in rows: duration+=float(row[1])
	var phase:=fposmod(time,duration)
	for row:Array in rows:
		if phase<float(row[1]):return [row[0],phase,1.]
		phase-=float(row[1])
	return ["Idle",0.,1.]

func visitor_turn(time:float) -> Array:
	return _series(time,[["Conversation",4.8],["Idle",5.4],["GrabHips",3.3]])

func resident(actor:Node3D,guid:String,time:float,visit:Dictionary,seeking:bool) -> Array:
	if guid in CHILDREN:
		var member:=CHILDREN.find(guid)
		if seeking: return ["SeatedPlay" if member==2 else "Idle",time,1.]
		# Two neighbours listen while their opposite number speaks. The seated
		# child keeps her original pose throughout the exchange.
		var partner:String=CHILDREN[[1,0,3,2][member]]
		actor.rotation.y=face(home[guid],home[partner])
		if member==2:return ["SeatedPlay",time,1.]
		var turn:=fposmod(time+float(member/2)*2.,12.)
		if (member%2==0 and turn<4.9) or (member%2==1 and turn>5.6 and turn<10.7):
			return ["Conversation",turn if member%2==0 else turn-5.6,1.]
		return ["Idle",turn,1.]
	if guid==HANNA:
		var phase:float=fposmod(time+float(visit.phase),float(visit.home[1])+3.+float(visit.stop[1])+2.+2.*float(visit.trip))
		var at_porch:float=phase-(float(visit.home[1])+3.+float(visit.trip))
		var length:float=float(visit.stop[1])+2.
		var look:=smoothstep(-1.3,.35,at_porch)*(1.-smoothstep(length-.3,length+1.1,at_porch))
		var path:Curve3D=visit.path
		actor.rotation.y=lerp_angle(yaws[guid],face(home[guid],path.get_point_position(path.point_count-1)),look)
		if at_porch>=0. and at_porch<length:
			if at_porch>=4.8 and at_porch<10.2:return ["Conversation",at_porch-4.8,1.]
			return ["Idle",at_porch,1.]
		return _series(time,[["Sweep",8.],["Idle",3.],["GrabHips",6.67]])
	return _series(time+float(guid.right(8).hex_to_int()%19),CHORES[guid])
