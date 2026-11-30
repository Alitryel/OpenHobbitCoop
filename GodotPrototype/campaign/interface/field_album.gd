extends AcceptDialog
## An owned journal page. The parent journal stays open and retains the gameplay input lock.
const Folio := preload("res://campaign/interface/folio.gd")
const LEAVES := [
	["У мельницы Сэндимена", "Не успел я зарисовать одну лопасть, как колесо уже подставило мне следующую.", "mill"],
	["Старый колодец", "Я начал с крыши, а после долго выводил камни. Двух одинаковых так и не нашёл.", "well"],
	["На пруду", "С мостков кувшинки кажутся совсем близкими. Смотрю на рисунок и снова вспоминаю тот прыжок.", "pond"]
]
const PAGE_SIZE := Vector2i(860,500)
var mask:=0
var index:=-1
var page_title:Label
var note:Label
var count:Label
var image:TextureRect
var previous:Button
var following:Button
var opener:Button

func bind(book:AcceptDialog) -> void:
	title="Полевой альбом Бильбо"
	ok_button_text="К дневнику"
	book.add_child(self)
	Folio.frame_window(self)
	opener=book.add_button("Полевой альбом",true,"field_album")
	opener.name="OpenFieldAlbum"
	Folio.button(opener,19)
	opener.icon=preload("res://campaign/interface/book.webp")
	opener.add_theme_constant_override("icon_max_width",28)
	opener.add_theme_constant_override("h_separation",8)
	opener.add_theme_color_override("font_color",Color("#ffe4a1"))
	book.custom_action.connect(func(action):if action==&"field_album":open())
	visibility_changed.connect(func():if not visible and book.visible:opener.grab_focus.call_deferred())
	book.visibility_changed.connect(func():if not book.visible:hide())
	var pages:=Control.new()
	add_child(pages)
	pages.custom_minimum_size=Vector2(790,404)
	var paper:=Folio.texture(pages,preload("res://campaign/interface/bookbckground.webp"))
	paper.stretch_mode=TextureRect.STRETCH_SCALE
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var writing:=VBoxContainer.new()
	pages.add_child(writing)
	writing.anchor_left=.102
	writing.anchor_top=.19
	writing.anchor_right=.449
	writing.anchor_bottom=.80
	writing.add_theme_constant_override("separation",17)
	page_title=_ink(writing,32)
	note=_ink(writing,24)
	count=_ink(pages,15)
	count.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	count.anchor_left=.104
	count.anchor_right=.42
	count.anchor_top=.807
	count.autowrap_mode=TextServer.AUTOWRAP_OFF
	image=TextureRect.new()
	image.name="EarnedSketch"
	pages.add_child(image)
	image.anchor_left=.534
	image.anchor_right=.952
	image.anchor_top=.095
	image.anchor_bottom=.898
	image.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter=Control.MOUSE_FILTER_IGNORE
	previous=add_button("Предыдущий лист",false,"previous")
	following=add_button("Следующий лист",true,"following")
	for b in [previous,following]:Folio.button(b,17)
	custom_action.connect(func(action):turn(-1 if action==&"previous" else 1))
	window_input.connect(_keys)

func _ink(parent:Control,text_size:int) -> Label:
	var label:=Label.new()
	parent.add_child(label)
	label.add_theme_font_override("font",Folio.serif())
	label.add_theme_font_size_override("font_size",text_size)
	label.add_theme_color_override("font_color",Folio.INK)
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return label

func set_progress(value:int) -> void:
	mask=value & 7
	if index<0 or (mask & (1<<index))==0:index=_find(-1,1)
	_draw_page()

func open() -> void:
	if not opener.visible:return
	if index<0:index=_find(-1,1)
	_draw_page()
	popup_centered(PAGE_SIZE)
	get_ok_button().grab_focus()

func _find(from:int,dir:int) -> int:
	var i:=from+dir
	while i>=0 and i<LEAVES.size():
		if mask & (1<<i):return i
		i+=dir
	return -1

func turn(dir:int) -> void:
	var found:=_find(index,dir)
	if found>=0:
		index=found
		_draw_page()

func _keys(event:InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode in [KEY_LEFT,KEY_RIGHT]:
		turn(-1 if event.keycode==KEY_LEFT else 1)
		set_input_as_handled()

func _draw_page() -> void:
	if not page_title:return
	var present:=index>=0
	previous.disabled=not present or _find(index,-1)<0
	following.disabled=not present or _find(index,1)<0
	image.visible=present
	if not present:
		image.texture=null
		page_title.text="Пока чистые листы"
		note.text="Здесь будут рисунки, сделанные в Хоббитоне."
		count.text=""
		return
	var leaf:Array=LEAVES[index]
	page_title.text=leaf[0]
	note.text=leaf[1]
	count.text="Лист "+["I","II","III"][index]
	image.texture=load("res://campaign/interface/field_album/"+str(leaf[2])+".webp")

