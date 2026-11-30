extends Control
const END:=preload("res://campaign/interface/cpborderends.webp")
const MIDDLE:=preload("res://campaign/interface/cpbordermiddle.webp")
var power:=0.

func _draw()->void:
	var width:=clampf(size.x*.17,140.,211.)
	var center:=Vector2(roundf(size.x*.5),roundf(size.y*.84))
	var bar:=Rect2(center-Vector2(width*.5,7.),Vector2(width,14.))
	draw_texture_rect(MIDDLE,bar,false)
	draw_texture_rect(END,Rect2(bar.position,Vector2(7,14)),false)
	draw_set_transform(Vector2(bar.end.x,bar.position.y),0.,Vector2(-1,1))
	draw_texture_rect(END,Rect2(0,0,7,14),false)
	draw_set_transform(Vector2.ZERO)
	var inside:=bar.grow(-3.)
	draw_rect(inside,Color("#392b1e"))
	var filled:=inside;filled.size.x*=power
	draw_rect(filled,Color("#dfbb61"))
	for i in range(1,5):
		var tick:=inside.position+Vector2(inside.size.x*i*.2,1)
		draw_line(tick,tick+Vector2.DOWN*3.,Color("#68532f"))
	draw_circle(Vector2(filled.end.x,bar.position.y-2),2.8,Color("#fff0bf"),true)

