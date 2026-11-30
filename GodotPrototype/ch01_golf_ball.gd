extends RefCounted
## Deterministic 90 Hz projectile and turf simulation. Only the host adjudicates a stroke.
const STEP:=1./90.
const RADIUS:=.088
const LABELS:=["Драйвер","Ведж","Паттер"]
const LOFT:=[25.,52.,0.]
const SPEED:=[13.6,10.0,7.3]
var points:=PackedVector3Array()
var stopped:=Vector3.ZERO
var pocket:=false
var outside:=false
var hops:=0
var duration:=0.

func launch(field,lie:Vector3,aim:Vector3,club:int,power:float,cup:Vector3) -> void:
	points.clear();hops=0;pocket=false;outside=false
	var up:=Vector3.UP
	var angle:=deg_to_rad(float(LOFT[club]))
	var speed:float=lerpf(.54,SPEED[club],clampf(power,0.,1.))
	var velocity:Vector3=(aim*cos(angle)+up*sin(angle))*speed
	var pos:Vector3=field.ground(lie)+up*RADIUS
	var rolling:=club==2
	points.append(pos)
	for step in 1150:
		var normal:Vector3=field.normal_at(pos)
		if rolling:
			var drag:float=field.turf_drag(pos)
			var weight:=Vector3.DOWN*10.7
			velocity=(velocity+weight.slide(normal)*STEP).slide(normal).move_toward(Vector3.ZERO,drag*STEP)
			if velocity.length()<.085:break
		else:
			velocity+=Vector3.DOWN*10.7*STEP
			velocity*=1.-.055*STEP
		var next:=pos+velocity*STEP
		var floor_y:float=field.surface(next.x,next.z)+RADIUS
		if rolling or next.y<=floor_y:
			next.y=floor_y
			if not rolling:
				var incoming:float=velocity.dot(normal)
				if incoming<0.:
					var rebound:float=clampf(-incoming*.30,0.,2.4)
					velocity=velocity.slide(normal)*.72+normal*rebound
					hops+=1
					if rebound<.64:rolling=true;velocity=velocity.slide(normal)
		var cup_ground:Vector3=field.ground(cup)
		var near:=Vector2(next.x-cup.x,next.z-cup.z).length()
		if near<.21 and next.y<cup_ground.y+RADIUS+.065 and velocity.length()<3.05:
			for i in 16:points.append(next.lerp(cup_ground-Vector3.UP*.1,smoothstep(0.,1.,float(i+1)/16.)))
			pos=cup_ground;pocket=true;break
		pos=next
		points.append(pos)
		if absf(pos.x)>16.5 or absf(pos.z)>16.5:
			outside=true;break
	stopped=lie if outside else Vector3(pos.x,0,pos.z)
	duration=maxf((points.size()-1)*STEP,STEP)

func at(seconds:float)->Vector3:
	if points.is_empty():return Vector3.ZERO
	var f:=clampf(seconds/STEP,0.,points.size()-1.)
	var i:=floori(f)
	return points[i].lerp(points[mini(i+1,points.size()-1)],f-i)
