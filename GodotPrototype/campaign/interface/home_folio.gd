extends AcceptDialog
## A readable spread from Bilbo's home, or the letter currently in the postbag.
const Folio = preload("res://campaign/interface/folio.gd")
const MISC = preload("res://ch01_world/textures/lvl_be_misc_d.png")
const MAPS = preload("res://ch01_world/textures/lvl_be_maps_d.png")
const LEAVES = [
	["Банго и Белладонна", "Портрет родителей висит у меня дома с самого детства.", MISC, Rect2(550,333,473,394)],
	["На семейной стене", "Тётушка Белба, добряк дядюшка Бинго, кузен Фалько… У каждого своя история. А маленькая девочка на портрете — тётушка Линда.", MISC, Rect2(143,0,860,297)],
	["Дорога от порога", "Сегодня Гэндальф поторопил меня. Гномы ждут в «Зелёном Драконе». Надо взять посох и выбраться из дому, пока меня снова не задержали.", MAPS, Rect2(0,0,165,269)]
]
const MESSAGES = [
	["Ханне", "Хозяйке маслобойки, на ферму за рекой.", "Дорогая Ханна!\n\nК вечеру мы соберёмся печь лепёшки. Прибереги, пожалуйста, немного свежего масла. Пустую кринку я верну с первым почтальоном.", "Твоя соседка"],
	["Холберту", "Хозяину поля, где над пугалами кружат вороны.", "Дорогой Холберт!\n\nНа нижней меже опять собираются вороны. Когда обойдёшь поле, загляни к изгороди. Я оставил там солому для нового пугала.", "Твой сосед"],
	["Бомбуру", "Гному у рынка, который собирает провизию для похода.", "Господину Бомбуру.\n\nЕсли покупки займут всё утро, оставьте корзины у прилавка. Мы донесём их до «Зелёного Дракона» перед вашим отъездом.", "С торговых рядов Хоббитона"]
]
signal bookmarked(index:int)
var page:=0
var letter:=-1
var heading:Label
var copy:Label
var facing:Label
var illustration:TextureRect
var imprint:Label
var previous:Button
var following:Button
var printed:Control
var window_heading:Label
var page_corners:Array[Button]=[]

func _ready()->void:
	title="Бэг-Энд"
	ok_button_text="Закрыть"
	Folio.frame_window(self)
	window_heading=get_child(-1).get_child(0)
	printed=Control.new()
	add_child(printed)
	printed.custom_minimum_size=Vector2(720,376)
	var paper:=Folio.texture(printed,preload("res://campaign/interface/bookbckground.webp"))
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.stretch_mode=TextureRect.STRETCH_SCALE
	heading=_label(.103,.15,.465,.31,30)
	copy=_label(.105,.34,.445,.82,20)
	imprint=_label(.105,.824,.451,.91,15)
	illustration=TextureRect.new()
	printed.add_child(illustration)
	illustration.anchor_left=.555
	illustration.anchor_right=.919
	illustration.anchor_top=.2
	illustration.anchor_bottom=.79
	illustration.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	illustration.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	illustration.mouse_filter=Control.MOUSE_FILTER_IGNORE
	facing=_label(.536,.17,.926,.88,19)
	for sign_:int in [-1,1]:
		var corner:=Button.new()
		printed.add_child(corner)
		corner.flat=true
		corner.focus_mode=Control.FOCUS_NONE
		corner.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
		corner.tooltip_text="Предыдущая страница" if sign_<0 else "Следующая страница"
		corner.anchor_left=.063 if sign_<0 else .883
		corner.anchor_right=.17 if sign_<0 else .969
		corner.anchor_top=.836
		corner.anchor_bottom=.964
		corner.pressed.connect(turn.bind(sign_))
		page_corners.append(corner)
	previous=add_button("Назад",true,"previous")
	following=add_button("Дальше",false,"next")
	for button in [previous,following]:Folio.button(button,17)
	custom_action.connect(func(action):turn(-1 if action==&"previous" else 1))
	window_input.connect(func(e):
		if e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_LEFT,KEY_RIGHT]:
			turn(-1 if e.keycode==KEY_LEFT else 1)
			set_input_as_handled())
	process_mode=Node.PROCESS_MODE_ALWAYS

func _label(x:float,y:float,r:float,b:float,pt:int)->Label:
	var node:=Label.new()
	printed.add_child(node)
	node.anchor_left=x
	node.anchor_top=y
	node.anchor_right=r
	node.anchor_bottom=b
	node.vertical_alignment=VERTICAL_ALIGNMENT_TOP
	node.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_override("font",Folio.serif())
	node.add_theme_font_size_override("font_size",pt)
	node.add_theme_color_override("font_color",Folio.INK)
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return node

func open(index:int,mail:=-1)->void:
	page=clampi(index,0,LEAVES.size()-1)
	letter=mail
	draw_page()
	popup_centered(Vector2i(826,480))
	get_ok_button().grab_focus()

func turn(direction:int)->void:
	if letter>=0:return
	var next:=clampi(page+direction,0,LEAVES.size()-1)
	if next!=page:
		page=next
		draw_page()
		bookmarked.emit(page)

func draw_page()->void:
	var is_letter:=letter>=0 and letter<MESSAGES.size()
	window_heading.text="Почта Заселья" if is_letter else "Домашняя книга Бильбо"
	page_corners[0].visible=not is_letter and page>0
	page_corners[1].visible=not is_letter and page<LEAVES.size()-1
	previous.visible=not is_letter
	following.visible=not is_letter
	previous.disabled=page==0
	following.disabled=page==LEAVES.size()-1
	illustration.visible=not is_letter
	facing.visible=is_letter
	if is_letter:
		var message:Array=MESSAGES[letter]
		heading.text=message[0]
		copy.text=message[1]
		imprint.text="Почта Заселья  ·  письмо %d"%[letter+1]
		facing.text=message[2]+"\n\n"+message[3]
	else:
		var leaf:Array=LEAVES[page]
		heading.text=leaf[0]
		copy.text=leaf[1]
		imprint.text="Домашняя книга  ·  %d / %d"%[page+1,LEAVES.size()]
		var image:=AtlasTexture.new()
		image.atlas=leaf[2]
		image.region=leaf[3]
		image.filter_clip=true
		illustration.texture=image

