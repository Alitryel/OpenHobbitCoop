extends RefCounted
const Mechanism:=preload("res://ch01_quest_lock.gd")

## In board coordinates, the steel hook follows the live tooth. Only an actual
## catch shows the white squeeze marks. Its handle pivots around that point.
static func draw_on(c:Control,tip:Vector2,press_left:float,zone:int,after_peak:float)->void:
	var kick:=sin(PI*clampf(press_left/.18,0.,1.))
	var catch_motion:=sin(TAU*after_peak/.16)*.17*maxf(0.,1.-after_peak/.16) if zone==Mechanism.GREEN and after_peak>=0. else 0.
	var along:=Vector2(.91,.42).rotated(-.23*kick+catch_motion).normalized()
	var across:=along.orthogonal()
	var bend:=tip+along*5.-across*5.
	var tang:=bend+along*33.
	var end:=tang+along*22.
	var edges:=PackedVector2Array([tip,bend,tang+along*4.])
	c.draw_polyline(edges,Color("#241a13"),4.5,true)
	c.draw_polyline(edges,Color("#b6c1bd"),2.5,true)
	c.draw_line(bend+across*.55,tang+across*.55,Color("#f9edce"),.9,true)
	var handle:=PackedVector2Array([tang+across*2.,tang+along*3.+across*3.8,end+across*3.,end+along*2.,end-across*3.,tang+along*3.-across*3.8,tang-across*2.])
	c.draw_colored_polygon(handle,Color("#54371e"))
	c.draw_polyline(handle+PackedVector2Array([handle[0]]),Color("#251a13"),1.4,true)
	c.draw_line(tang+along*4.+across*2.,end+across*1.4,Color("#ad7c42"),1.5,true)
	c.draw_line(tang+across*2.6,tang-across*2.6,Color("#e2bc74"),2.7,true)
	c.draw_circle(tang+along*15.,1.25,Color("#c5a15d"),true,-1,true)
	if zone==Mechanism.GREEN:
		for side:float in [-1.,1.]:
			var at:=tip+across*(6.*side)
			c.draw_polyline(PackedVector2Array([at-along*2.+across*4.*side,at,at+along*2.+across*4.*side]),Color("#f4ffcd"),1.8,true)
	elif zone==Mechanism.RED:
		for signum:float in [-1.,1.]:
			var mark:=(along+across*signum)*3.
			c.draw_line(tip-mark,tip+mark,Color("#ffd0b1"),1.5,true)
