extends RefCounted
## The 2003 PC mechanisms sample their moving parts at 29.97 Hz.
enum { PENDULUM, WHEEL, BOLTS, SLIDERS }
enum { NEUTRAL, GREEN, RED }
const FRAME:=.0333667
const PENDULUM_MARKS:=[[0,1,0,0,1,0],[2,2,1,2,2,2],[0,0,2,1,2,0],[0,0,1,0,0,0],[0,2,2,1,2,0],[0,0,0,0,1,0],[0,0,0,2,2,1],[2,1,2,2,0,0]]
const WHEEL_MARKS:=[[1,1,0,0,1,1],[2,2,1,1,1,1],[2,2,2,1,1,1],[0,1,1,1,1,0],[1,1,2,2,1,1],[0,0,1,1,1,0],[2,2,2,1,1,1],[2,1,1,1,1,2]]
const DOOR_ORDER:=[[4,1,0,2,3,5],[0,3,1,4,2,5],[2,1,5,3,0,4],[3,0,4,1,5,2],[1,0,3,2,5,4],[5,1,4,2,0,3]]
const SECTORS:=[295,305,315,325,335,347,361]

static func begin(chest:Dictionary,now:int)->Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.randomize()
	var a:={"id":chest.id,"serial":rng.randi(),"seed":rng.randi_range(0,65535),"start":now,
		"duration":roundi(float(chest.seconds)*1000),"deadline":now+roundi(float(chest.seconds)*1000),
		"pins":0,"seated":[],"count":int(chest.pins),"difficulty":int(chest.get("difficulty",0)),"revision":0,"last_press":now-1000}
	return a

static func instructions(count:int)->String:
	return "Механизмов: %d. Совместите указатель с зелёным зубцом и нажмите Enter или ЛКМ. Красный зубец заклинит замок."%count

static func _choice(a:Dictionary,stage:int,salt:int,n:int)->int:
	return posmod(hash([int(a.seed),stage,salt]),n)
static func kind(a:Dictionary,stage:int)->int:
	return _choice(a,stage,41,4)
static func speed(a:Dictionary,stage:int,k:int)->int:
	return (2 if k==PENDULUM else 8)+_choice(a,stage,19,3)
static func door_ticks(a:Dictionary,stage:int)->int:
	var duration:=lerpf(.40,.45,_choice(a,stage,83,1001)*.001)
	return floori(duration/FRAME)+1
static func _moving_frame(a:Dictionary,stage:int,age:float)->int:
	var f:=floori(maxf(0.,age)/FRAME+.00001)
	# The first six-port door hides its active pin for half a second.
	if kind(a,stage)==BOLTS and stage==0:f-=15
	return f
static func angle_deg(a:Dictionary,stage:int,age:float)->int:
	var k:=kind(a,stage)
	var f:=maxi(0,_moving_frame(a,stage,age))
	var step:=speed(a,stage,k)
	if k==PENDULUM:
		var high:=180+(floori(37./step)+1)*step
		var low:=high-ceili(float(high-144)/step)*step
		return low+roundi(pingpong(180-low+step*f,high-low))
	# Native rotation retains 360 for that tick before wrapping.
	return 1+posmod(128+_choice(a,stage,86,232)+f*step-1,360)

static func slot_at(a:Dictionary,stage:int,age:float)->int:
	var k:=kind(a,stage)
	if k==PENDULUM:
		var angle:=angle_deg(a,stage,age)
		if angle<=145 or angle>=217 or posmod(angle-145,12)==0:return -1
		return floori((angle-145.)/12.)
	if k==WHEEL:
		var angle:=angle_deg(a,stage,age)
		for i in 6:
			if angle>=SECTORS[i] and angle<SECTORS[i+1]:return i
		return -1
	var f:=_moving_frame(a,stage,age)
	if f<0:return -1
	var sequence:Array=DOOR_ORDER[_choice(a,stage,27,DOOR_ORDER.size())]
	return sequence[posmod(floori(float(f)/door_ticks(a,stage)),6)]

static func mark(a:Dictionary,stage:int,slot:int)->int:
	if slot<0 or slot>=6:return NEUTRAL
	match kind(a,stage):
		PENDULUM:return PENDULUM_MARKS[_choice(a,stage,93,8)][slot]
		WHEEL:return WHEEL_MARKS[_choice(a,stage,93,8)][slot]
	var target:=_choice(a,stage,71,6)
	if slot==target:return GREEN
	if _choice(a,stage,59,101)<50 and slot==posmod(target+1+_choice(a,stage,7,5),6):return RED
	return NEUTRAL

static func zone(a:Dictionary,stage:int,age:float)->int:
	return mark(a,stage,slot_at(a,stage,age))
static func motion(a:Dictionary,stage:int,age:float)->float:
	match kind(a,stage):
		PENDULUM:return (angle_deg(a,stage,age)-144.)/74.
		WHEEL:return angle_deg(a,stage,age)/360.
	return (slot_at(a,stage,age)+.5)/6.

static func next_green(a:Dictionary,stage:int,from:float)->float:
	var tick:=maxi(0,ceili(from/FRAME))
	var previous:=zone(a,stage,tick*FRAME-.001) if tick>0 else NEUTRAL
	for f in range(tick,tick+160):
		var state:=zone(a,stage,f*FRAME)
		if state==GREEN and previous!=GREEN:return f*FRAME
		previous=state
	return INF

static func elapsed_ms(a:Dictionary,now:int)->int:
	return maxi(int(a.get("hold_age",0)) if now<int(a.get("hold_until",-1)) else 0,now-int(a.start))
static func view(a:Dictionary,now:int)->Dictionary:
	return {"id":a.id,"peer":a.peer,"serial":a.serial,"revision":a.revision,"seed":a.seed,"pins":a.pins,"count":a.count,
		"difficulty":a.difficulty,"duration":a.duration,"seated":a.get("seated",[]),"elapsed_ms":elapsed_ms(a,now),
		"freeze_ms":maxi(0,int(a.get("hold_until",0))-now),"left_ms":maxi(0,int(a.deadline)-now),
		"left":maxi(0,ceili((int(a.deadline)-now)/1000.))}

static func press(a:Dictionary,now:int,seen_age:=-1)->String:
	if now>=int(a.deadline):return "failed"
	if now<int(a.get("ready",a.last_press+90)):return "ignore"
	var elapsed:=elapsed_ms(a,now)
	if seen_age>=0:elapsed=clampi(seen_age,maxi(0,elapsed-180),elapsed)
	var stage:=int(a.pins)
	var k:=kind(a,stage)
	var tooth:=slot_at(a,stage,elapsed*.001)
	var color:=mark(a,stage,tooth)
	a.last_press=now
	a.revision=int(a.revision)+1
	match color:
		GREEN:
			if not a.has("seated"):a.seated=[]
			a.seated.append(elapsed)
			a.pins=stage+1;a.start=now;a.ready=now+90;a.hold_until=0;a.hold_age=0
			return "opened" if a.pins==a.count else "next"
		RED:return "failed"
	a.deadline=int(a.deadline)-500
	var delay:=200 if k in [BOLTS,SLIDERS] else 100 if k==WHEEL else 1000 if tooth<0 else 90
	a.ready=now+delay
	if k!=PENDULUM:
		a.hold_age=elapsed_ms(a,now);a.hold_until=now+delay;a.start=int(a.start)+delay
	return "failed" if now>=int(a.deadline) else "miss"
