extends Control
## Dimensions are measured against the original PC HUD at 1280 x 720.
const Courage := preload("res://campaign/courage.gd")
const BASE := preload("res://campaign/interface/jumpattackmeter_empty.webp")
const STAFF := preload("res://campaign/interface/jumpattackmeter_staff.webp")
const STING := preload("res://campaign/interface/jumpattackmeter_sting.webp")
const END := preload("res://campaign/interface/cpborderends.webp")
const MIDDLE := preload("res://campaign/interface/cpbordermiddle.webp")
const FULL := preload("res://campaign/interface/hud_berrie.webp")
const EMPTY := preload("res://campaign/interface/hud_emptyberrie.webp")
const PENNY := preload("res://campaign/interface/silver_penny_mf.webp")
const FACE := preload("res://campaign/interface/hobbit.fnt")

var stones:=false
var ammunition:=0
func stone_info(active:bool,count:int)->void:
	if stones==active and ammunition==count:return
	stones=active
	ammunition=count
	queue_redraw()

var armed := false
var sword := false
var personal_icon:Texture2D
var prologue := false
var hp := 3
var hp_limit := 3
var courage := 0
var silver := 0
var potions := 0
var bonus_hp := 0
var readiness := 1.0
var pickup_text := ""
var pickup_timer := Timer.new()

func _ready() -> void:
	pickup_timer.one_shot = true
	add_child(pickup_timer)
	pickup_timer.timeout.connect(clear_pickup)

func show_pickup(message: String, seconds: float) -> void:
	pickup_text = message
	pickup_timer.start(seconds)
	queue_redraw()

func clear_pickup() -> void:
	pickup_text = ""
	pickup_timer.stop()
	queue_redraw()

func equipment(is_sword: bool, selected: bool, role_icon:Texture2D=null) -> void:
	sword = is_sword
	armed = selected
	personal_icon=role_icon
	prologue = is_sword
	queue_redraw()

func inventory(current: int, cap: int, points: int, coins: int, flasks: int, vigour:=0) -> void:
	if hp == current and hp_limit == cap and courage == points and silver == coins and potions == flasks and bonus_hp==vigour: return
	hp = current
	hp_limit = cap
	courage = points
	silver = coins
	potions = flasks
	bonus_hp=vigour
	queue_redraw()

func recovery(fraction: float) -> void:
	if is_equal_approx(readiness,fraction): return
	readiness = clampf(fraction,0,1)
	queue_redraw()

func courage_text() -> String:
	return "%d / %d" % [Courage.meter_points(courage), Courage.STEP]

func _draw() -> void:
	var left := roundf(size.x * 0.030)
	var bottom := roundf(size.y * 0.032)
	var meter := Rect2(left,size.y-bottom-59,222,59)
	draw_texture_rect(BASE,meter,false)
	if armed:
		if personal_icon:
			draw_texture_rect(personal_icon,Rect2(meter.position+Vector2(4,2),Vector2(51,54)),false)
		else:
			draw_texture_rect(preload("res://ranged/jumpattackmeter_stones.webp") if stones else (STING if sword else STAFF),Rect2(meter.position,Vector2(59,59)),false)
	if stones and ammunition>=0:
		draw_string(FACE,Vector2(meter.position.x+55,meter.end.y-2),"x"+str(ammunition),HORIZONTAL_ALIGNMENT_LEFT,-1,18)
	if readiness < 1:
		var fill := Rect2(meter.position+Vector2(59,23),Vector2(158,14))
		var gap := (1.0-readiness)*fill.size.x
		draw_rect(Rect2(fill.end.x-gap,fill.position.y,gap,fill.size.y),Color(.02,.015,.06,.94))
	if prologue: return
	var top := roundf(size.y*.022)
	var width := 326.0
	draw_texture_rect(MIDDLE,Rect2(left+6,top,width-12,19),false)
	draw_texture_rect(END,Rect2(left,top,9,19),false)
	draw_set_transform(Vector2(left+width,top),0,Vector2(-1,1))
	draw_texture_rect(END,Rect2(0,0,9,19),false)
	draw_set_transform(Vector2.ZERO)
	var filled := width-9
	draw_rect(Rect2(left+4,top+4,filled,11),Color("#100b09"))
	draw_rect(Rect2(left+4,top+4,filled * Courage.meter_points(courage) / Courage.STEP,11),Color("#75af31"))
	# The original 19px strip leaves room for one centred, high-contrast line.
	var caption := courage_text()
	var caption_font := ThemeDB.fallback_font
	var baseline := Vector2(left, top + 14)
	draw_string_outline(caption_font, baseline, caption, HORIZONTAL_ALIGNMENT_CENTER, width, 14, 3, Color("#20180d"))
	draw_string(caption_font, baseline, caption, HORIZONTAL_ALIGNMENT_CENTER, width, 14, Color("#fff6df"))
	for i in hp_limit:
		var berry := Rect2(left+2+i*20,top+19,24,24)
		draw_texture_rect(EMPTY,Rect2(berry.position+Vector2(3,4),berry.size),false,Color(0,0,0,.44))
		var texture:=FULL if i<hp else EMPTY
		if i<bonus_hp:texture=preload("res://campaign/interface/blueberriefull.webp")
		draw_texture_rect(texture,berry,false)
	var bottle := Rect2(size.x-left-29,roundf(size.y*.132),29,44)
	draw_texture_rect(preload("res://campaign/interface/healthpotion_icon.webp"),bottle,false)
	draw_string(FACE,bottle.position+Vector2(-18,45),"x"+str(potions),HORIZONTAL_ALIGNMENT_RIGHT,47,15)
	var coin := Rect2(size.x-left-39,size.y-bottom-66,39,39)
	draw_texture_rect(PENNY,coin,false)
	draw_string(FACE,coin.position+Vector2(-85,24),str(silver),HORIZONTAL_ALIGNMENT_RIGHT,81,17)
	if not pickup_text.is_empty():
		_draw_pickup_message()

func _draw_pickup_message() -> void:
	# Original 640 × 480 frame spans x=14..629 and y=310..430.
	var width := minf(size.x * .96, size.y * 1.6)
	var box := Rect2((size.x-width)*.5, size.y*.646, width, size.y*.25)
	var border := maxf(2., roundf(size.y/160.))
	draw_rect(box, Color(0,0,0,.65))
	draw_rect(box.grow(-border*.5), Color("#593c32"), false, border)
	draw_rect(box.grow(-border*1.05), Color("#a78c66"), false, maxf(1.,border*.35))
	var point_size := clampi(roundi(size.y/24.), 24, 32)
	var inner := box.grow(-border*4.)
	var text_height := FACE.get_multiline_string_size(pickup_text,HORIZONTAL_ALIGNMENT_CENTER,inner.size.x,point_size).y
	var baseline := inner.get_center().y - text_height*.5 + FACE.get_ascent(point_size)
	draw_multiline_string(FACE, Vector2(inner.position.x,baseline), pickup_text,HORIZONTAL_ALIGNMENT_CENTER,inner.size.x,point_size)
