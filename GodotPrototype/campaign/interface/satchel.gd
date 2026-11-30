extends ColorRect

const Folio:=preload("res://campaign/interface/folio.gd")
const Arms:=preload("res://party_arms/weapons.gd")
const Wardrobe:=preload("res://campaign/interface/wardrobe.gd")
const Masks:=preload("res://campaign/interface/masquerade.gd")
const Hat:=preload("res://campaign/interface/rack_hat.gd")
const Clothes:=preload("res://campaign/interface/travelling_clothes.gd")
const Reader:=preload("res://campaign/interface/home_folio.gd")
const ART:="res://campaign/interface/satchel/"
const GOLD:=Color("#f4ce81")
const INK:=Color("#fff1ce")
const MUTED:=Color("#e7d7b9")
const CATEGORIES:=["Все","Снаряжение","Припасы","Задания","Примерочная"]
# Name, plate, category and use as recorded in the chapter.
const ITEMS:={
	"outfit_bilbo":["Камзол путешественника","outfit_bilbo",1,"Янтарный камзол и сине-зелёный плащ. По краю дорожной ткани вышита цепочка ромбов."],
	"outfit_dwarf":["Наряд Эребора","outfit_dwarf",1,"Сливовый плащ Балина с золотой каймой. Под плащом — кожаный доспех с заклёпками."],
	"outfit_gardener":["Плащ следопыта","outfit_gardener",1,"Дымчато-синий плащ Кили. На спине сохранилась золотая вышивка."],
	"outfit_miller":["Плащ Фили","outfit_miller",1,"Плащ из красно-коричневой шерсти. Край оторочен узорной тесьмой."],
	"feather_cap":["Берет с пером","feather_cap",1,"Мягкий шерстяной берет. Золотистое перо заправлено за кожаный околыш."],
	"mask_creeper":["Маска крипера","mask_creeper",4,"Квадратная зелёная маска с пятнистой раскраской."],
	"mask_brick":["Голова LEGO","mask_brick",4,"Жёлтая голова игрушечного человечка. Улыбку видно с другого конца улицы."],
	"hat_fungus":["Мухомор","hat_fungus",4,"Красный грибной колпак с кремовыми крапинками и пластинками под полями."],
	"hat":["Шляпа с вешалки","hat",1,"Мягкая дорожная шляпа с загнутыми полями. Она висела у входа в Бэг-Энд."],
	"hood":["Дорожный капюшон","hood",1,"Глубокий капюшон из зелёной шерсти. Его можно поднять или снять. У каждого путника свой."],
	"staff":["Посох","staff",1,"Дубовый посох Бильбо. Им можно сражаться и перепрыгивать широкие расселины."],
	"sting":["Жало","sting",1,"Эльфийский клинок светится голубым, когда рядом орки или гоблины."],
	"stones":["Камни","stones",1,"Гладкие камешки для метания. Выберите их и возьмите цель на прицел."],
	"HEALTH POTION":["Зелье здоровья","health",2,"Восстанавливает здоровье путника, который его выпьет."],
	"WATER OF VIGOR":["Вода бодрости","vigour",2,"Наполняет запас сил и даёт защиту от следующих ударов."],
	"SKELETON KEY":["Универсальный ключ","key",2,"Открывает один сундук с замком. Ключ можно выбрать на экране отмычки."],
	"BURBERRY LEAVES":["Листья барбариса","leaves",3,"Лечебные листья из Троллиной чащи."],
	"HAMMER":["Молоток","hammer",3,"Молоток для ремонта моста. Карл знает, где искать инструменты."],
	"NAILS":["Гвозди","nails",3,"Кузнечные гвозди для моста к Зелёному Дракону."],
	"SEWING NEEDLE":["Швейная игла","needle",3,"Потерянная игла Садока. Отнесите её хозяину."],
	"WHEAT_SACK":["Мешок пшеницы","sack",3,"Мешок с зерном из Хоббитона."],
	"WHEAT":["Пшеница","wheat",3,"Спелые колосья с поля. Бомбур ждёт их вместе с другими припасами."],
	"FLOUR":["Мука","flour",3,"Мешок свежей муки для дорожных припасов Бомбура."],
	"QUILT":["Колбаски","sausages",3,"Связка колбасок для Бомбура."],
	"TEA_CAKES":["Кексы к чаю","cakes",3,"Маленькие кексы, приготовленные к чаепитию."],
	"SUGAR":["Сахар","sugar",3,"Сахар из сундука на рынке. Он нужен для дорожных припасов."],
	"SPICE":["Пряности","spice",3,"Душистые пряности из Хоббитона."],
	"APPLE":["Яблоко","apple",3,"Спелое яблоко из сада. Для Бомбура нужно собрать три."],
	"BERRY":["Гроздь ягод","berry",3,"Ягоды из лабиринта Хобарта. Бомбур просил три грозди."],
	"EGG":["Яйцо","egg",3,"Свежее яйцо из курятника. Для провизии нужно три."],
	"GOLF_MEDAL":["Медаль Зеленополья","medal",3,"Памятная награда за три пройденные лунки Зеленополья."],
	"letter":["Почтовое письмо","letter",3,"Письмо Хоббитонской почты. Разверните лист, чтобы прочитать адрес и послание."]
}
var game
var hoods:Dictionary={}
var outfits:Dictionary={}
var last_outfit:=""
var outfit_label:=Button.new()
var hat:=Hat.new()
var selected:="hood"
var filter:=0
var tiles:Dictionary={}
var filters:Array[Button]=[]
var stored:Dictionary={}
var last_equip:=""
var last_hood:=false
var last_head:=""
var masks:Dictionary={}
var clock:=0.
var role_title:=Label.new()
var role_picker:OptionButton
var grid:=GridContainer.new()
var portrait:=SubViewportContainer.new()
var viewport:=SubViewport.new()
var preview_camera:=Camera3D.new()
var model:Node3D
var motion
var model_role:=""
var weapon_label:=Button.new()
var head_label:=Button.new()
var nameplate:=Label.new()
var tag:=Label.new()
var detail:=Label.new()
var use:=Button.new()
var closes:=Button.new()
var wallet:=Label.new()
var detail_art:=TextureRect.new()
var letter:=Reader.new()
var journal_origin:=false
var original_mouse:=Input.MOUSE_MODE_VISIBLE
var last_mouse:=false
var yaw:=.24
var frame:=HBoxContainer.new()
var menu_control:Button

func setup(chapter)->void:
	game=chapter
	hat.bind(game)
	name="TravelBag"
	game.hud.add_child(self)
	process_mode=Node.PROCESS_MODE_ALWAYS
	color=Color("#17150f")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter=Control.MOUSE_FILTER_STOP
	hide()
	var surround:=Folio.texture(self,Folio.FRAME)
	surround.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surround.stretch_mode=TextureRect.STRETCH_SCALE
	var heading:=_text(self,"Дорожная сумка",25,GOLD)
	heading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heading.anchor_top=.042;heading.anchor_bottom=.112
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	heading.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var margin:=MarginContainer.new()
	add_child(margin);margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.anchor_left=.067;margin.anchor_right=.933;margin.anchor_top=.145;margin.anchor_bottom=.905
	var box:=VBoxContainer.new();margin.add_child(box);box.add_theme_constant_override("separation",8)
	var top:=HBoxContainer.new();box.add_child(top)
	top.add_child(wallet);_style_text(wallet,18,GOLD);wallet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	top.add_child(closes);closes.text="Закрыть";_button(closes,17);closes.pressed.connect(close)
	box.add_child(frame);frame.size_flags_vertical=Control.SIZE_EXPAND_FILL;frame.add_theme_constant_override("separation",20)
	var left:=_column(1.18)
	var tabs:=HBoxContainer.new();left.add_child(tabs);tabs.add_theme_constant_override("separation",4)
	for i in 4:
		var b:=Button.new();b.text=CATEGORIES[i];_button(b,15);tabs.add_child(b);filters.append(b);b.pressed.connect(set_filter.bind(i))
	var fitting:=Button.new();fitting.text="Примерочная";fitting.tooltip_text="Отладочная примерка масок и шляп"
	_button(fitting,16);top.add_child(fitting);top.move_child(fitting,1);filters.append(fitting)
	fitting.pressed.connect(set_filter.bind(4))
	var scroll:=ScrollContainer.new();left.add_child(scroll);scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	grid.columns=3;grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(grid)
	grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",6)
	var middle:=_column(.95)
	middle.add_child(role_title);_style_text(role_title,20,GOLD);role_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if OS.has_feature("debug_wardrobe") and "fitting" in game:
		role_picker=OptionButton.new()
		role_picker.name="CharacterPicker"
		role_picker.tooltip_text="Сменить игрового персонажа"
		_button(role_picker,18)
		middle.add_child(role_picker)
		for key:String in game.fitting.ROLES:
			var title:String="Бильбо" if key=="bilbo" else str(preload("res://chapter_player.gd").COMPANIONS[key][0])
			role_picker.add_item(title)
			role_picker.set_item_metadata(role_picker.item_count-1,key)
		role_picker.item_selected.connect(_choose_role)
	middle.add_child(portrait);portrait.stretch=true;portrait.size_flags_vertical=Control.SIZE_EXPAND_FILL
	portrait.mouse_default_cursor_shape=Control.CURSOR_DRAG
	portrait.tooltip_text="Повернуть героя — перетащите мышью"
	portrait.gui_input.connect(_turn_model);portrait.add_child(viewport);viewport.own_world_3d=true;viewport.transparent_bg=true
	viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_build_stage()
	var slots:=HBoxContainer.new();middle.add_child(slots)
	for slot in [head_label,weapon_label]:
		slots.add_child(slot);slot.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_button(slot,17)
	head_label.pressed.connect(func():_slot_select(head_item(role(multiplayer.get_unique_id())) if not head_item(role(multiplayer.get_unique_id())).is_empty() else "hood"));weapon_label.pressed.connect(_weapon_slot)
	middle.add_child(outfit_label);_button(outfit_label,16)
	outfit_label.pressed.connect(func():_slot_select(Clothes.PIECES[role(multiplayer.get_unique_id())]))
	var right:=_column(.87)
	right.add_child(tag);_style_text(tag,15,GOLD)
	right.add_child(detail_art);detail_art.expand_mode=TextureRect.EXPAND_IGNORE_SIZE;detail_art.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_art.custom_minimum_size=Vector2(0,120);detail_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
	right.add_child(nameplate);_style_text(nameplate,25,INK);nameplate.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	right.add_child(detail);_style_text(detail,18,MUTED);detail.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	right.add_child(use);_button(use);use.pressed.connect(_apply)
	game.hud.add_child(letter)
	letter.visibility_changed.connect(func():if visible and not letter.visible:use.grab_focus())
	menu_control=game.hud.journal.add_button("Сумка",true,"satchel")
	Folio.button(menu_control,17)
	game.hud.journal.custom_action.connect(func(id):if id=="satchel":open(true))

func _column(weight:float)->VBoxContainer:
	var c:=VBoxContainer.new();frame.add_child(c);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL;c.size_flags_stretch_ratio=weight
	c.add_theme_constant_override("separation",12);return c

func _style_text(label:Label,sz:int,col:Color)->void:
	label.add_theme_font_override("font",Folio.FACE);label.add_theme_font_size_override("font_size",sz);label.add_theme_color_override("font_color",col)
	label.add_theme_color_override("font_shadow_color",Color("#21180f"))
	label.add_theme_constant_override("shadow_offset_x",1);label.add_theme_constant_override("shadow_offset_y",2)

func _text(parent:Node,content:String,sz:int,color_:Color)->Label:
	var label:=Label.new();parent.add_child(label);label.text=content;_style_text(label,sz,color_);return label

func _plate(fill:Color,edge:Color)->StyleBoxFlat:
	var s:=StyleBoxFlat.new();s.bg_color=fill;s.border_color=edge;s.set_border_width_all(1)
	s.content_margin_left=7;s.content_margin_right=7;s.content_margin_top=5;s.content_margin_bottom=5
	return s

func _button(b:Button,size_:int=18)->void:
	b.add_theme_font_override("font",Folio.FACE);b.add_theme_font_size_override("font_size",size_)
	b.add_theme_color_override("font_color",INK);b.mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND
	b.add_theme_stylebox_override("normal",_plate(Color("#242321c9"),Color("#816746")))
	for st in ["hover","pressed","focus"]:b.add_theme_stylebox_override(st,_plate(Color("#58402b"),GOLD))

func _build_stage()->void:
	var e:=WorldEnvironment.new();e.environment=Environment.new()
	e.environment.background_mode=Environment.BG_COLOR;e.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	e.environment.ambient_light_color=Color("#ddd9c8");e.environment.ambient_light_energy=.74;viewport.add_child(e)
	for row in [[Vector3(-35,150,0),1.15,Color("#fff1d7")],[Vector3(-22,-34,0),.62,Color("#d8e4d8")]]:
		var light:=DirectionalLight3D.new();light.rotation_degrees=row[0];light.light_energy=row[1];light.light_color=row[2];viewport.add_child(light)
	viewport.add_child(preview_camera)
	preview_camera.projection=Camera3D.PROJECTION_ORTHOGONAL

func role(id:int)->String:
	return game.home_reading.role_for(id)

func dress(id:int)->void:
	if not game.players.has(id):return
	var owner:=role(id)
	var visual:Node3D=game.players[id].get_node("BilboOriginalMesh")
	Wardrobe.apply(visual,owner,head_item(owner),outfits.get(owner,""))

func head_item(owner:String)->String:
	if hat.held and hat.owner==owner:return "hat"
	if hoods.get(owner,false):return "hood"
	return str(masks.get(owner,""))

func dress_cast()->void:
	for visual in get_tree().get_nodes_in_group("wardrobe_cast"):
		if is_instance_valid(visual) and game.is_ancestor_of(visual) and not visual.is_queued_for_deletion():
			var owner:String=visual.get_meta("costume_role","bilbo")
			Wardrobe.apply(visual,owner,head_item(owner),outfits.get(owner,""))

func hat_snapshot()->Dictionary:
	return {"taken":hat.held,"owner":hat.owner}

func take_hat(id:int)->void:
	if not multiplayer.is_server() or game.zones.get(id)!=game.INDOORS or not _can_open(id) or not is_finite(hat.distance(game,id)):return
	hat.restore({"taken":true})
	game._deliver(id,{"text":"Шляпа в сумке. Нажмите I, чтобы надеть её."})
	game._share_story()

func restore(data:Dictionary,rack_state:Dictionary={},saved_masks:Dictionary={},saved_outfits:Dictionary={})->void:
	hat.restore(rack_state)
	hoods={}
	masks={}
	outfits={}
	for key:String in ["bilbo","dwarf","gardener","miller"]:
		if saved_outfits.get(key)==Clothes.PIECES[key]:outfits[key]=Clothes.PIECES[key]
		if data.get(key,false)==true and hat.owner!=key:hoods[key]=true
		elif (saved_masks.get(key,"") in Masks.IDS or saved_masks.get(key)=="feather_cap") and hat.owner!=key:masks[key]=saved_masks[key]
	for id in game.players:dress(id)
	if is_inside_tree():dress_cast()
	if visible:refresh(true)

func _can_open(id:int)->bool:
	if game.connecting or not game.players.has(id) or not game.players[id].controls_enabled:return false
	if game._intro_active or game._conversation_active or game.finale_started>=0 or game.side_cinema.is_playing() or not game.dialogue_lines.is_empty():return false
	if game.has_method("_mission_cinema") and (game._mission_cinema() or game.room.pending or not game.chapter_end.phase.is_empty()):return false
	return id!=multiplayer.get_unique_id() or not game.lockpick.visible

func open(from_journal:=false)->void:
	var id:=multiplayer.get_unique_id()
	if visible or not _can_open(id):return
	if not from_journal and game.players[id].menu_open:return
	journal_origin=from_journal
	original_mouse=Input.mouse_mode
	if from_journal:game.hud.journal.hide()
	game.players[id].menu_open=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	show();filter=0;viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	refresh(true)
	if tiles.has(selected):tiles[selected].grab_focus()
	if game.has_method("_sync_pause"):game._sync_pause()

func close()->void:
	if not visible:return
	if letter.visible:letter.hide()
	hide();viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	var id:=multiplayer.get_unique_id()
	if game.players.has(id):game.players[id].menu_open=false
	Input.mouse_mode=original_mouse
	if journal_origin and game.players.has(id):
		game.players[id].menu_open=true;Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
		game.hud.journal.popup_centered_clamped(game.hud.JOURNAL_SIZE)
	if game.has_method("_sync_pause"):game._sync_pause()

func _input(event:InputEvent)->void:
	if not is_instance_valid(game) or not game.is_node_ready() or letter.visible:return
	var key:bool=event is InputEventKey and event.pressed and not event.echo
	var pad:bool=event is InputEventJoypadButton and event.pressed
	var toggle:bool=(key and (event.keycode==KEY_I or event.physical_keycode==KEY_I)) or (pad and event.button_index==JOY_BUTTON_BACK)
	if not visible:
		if toggle:
			open()
			if visible:get_viewport().set_input_as_handled()
		return
	if toggle or (key and event.keycode==KEY_ESCAPE) or (pad and event.button_index==JOY_BUTTON_B):
		close();get_viewport().set_input_as_handled()
	elif pad and event.button_index in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		set_filter(posmod(filter+(-1 if event.button_index==JOY_BUTTON_LEFT_SHOULDER else 1),CATEGORIES.size()))
		get_viewport().set_input_as_handled()

func _unhandled_input(_event:InputEvent)->void:
	if visible:get_viewport().set_input_as_handled()

func _process(dt:float)->void:
	if not visible:return
	clock+=dt
	if not _can_open(multiplayer.get_unique_id()):journal_origin=false;close();return
	if model and Input.get_connected_joypads().size()>0:
		var axis:=Input.get_joy_axis(Input.get_connected_joypads()[0],JOY_AXIS_RIGHT_X)
		if absf(axis)>.2:yaw+=axis*dt*2.;model.rotation.y=yaw
	if clock>.18:clock=0.;refresh()

func _turn_model(event:InputEvent)->void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:last_mouse=event.pressed
	if event is InputEventMouseMotion and last_mouse and model:yaw+=event.relative.x*.009;model.rotation.y=yaw

func set_filter(index:int)->void:
	filter=index;refresh(true)
	if tiles.has(selected):tiles[selected].grab_focus()

func _slot_select(id:String)->void:
	filter=4 if id in Masks.IDS else 0;selected=id;refresh(true)
	if tiles.has(id):tiles[id].grab_focus()

func _update_role_picker(id:int)->void:
	if not role_picker:return
	var enabled:bool=game.fitting.enabled()
	role_picker.visible=enabled
	role_title.visible=not enabled
	if not enabled:return
	for i in role_picker.item_count:
		var key:String=role_picker.get_item_metadata(i)
		role_picker.set_item_disabled(i,not game.fitting.free_for(id,key))
		if key==role(id):role_picker.select(i)

func _choose_role(index:int)->void:
	var choice:String=role_picker.get_item_metadata(index)
	if multiplayer.is_server():game.fitting.change(multiplayer.get_unique_id(),choice)
	else:request_item.rpc_id(1,"play_as/"+choice)
	refresh(true)

func _weapon_slot()->void:
	var id:=multiplayer.get_unique_id();var choices:Array=game.ranged.choices(id)
	if not choices.is_empty():_slot_select(last_equip if last_equip in choices else choices[0])

func _icon(id:String)->Texture2D:
	if id=="sting" and Arms.ITEMS.has(model_role):return Arms.icon(model_role)
	var plate:String=ITEMS[id][1]
	if plate=="health":return preload("res://campaign/interface/healthpotion_icon.webp")
	if plate=="letter":return preload("res://campaign/interface/book.webp")
	if plate=="leaves":return preload("res://campaign/interface/hud_berrie.webp")
	if plate=="medal":return preload("res://campaign/interface/silver_penny_mf.webp")
	return load(ART+plate+".webp")

func _contents(id:int)->Dictionary:
	var result:={"hood":1,"feather_cap":1}
	result[Clothes.PIECES[role(id)]]=1
	if filter==4:
		var dressing:Dictionary={}
		for item in Masks.IDS:dressing[item]=1
		return dressing
	if hat.held:result.hat=1
	for weapon in game.ranged.choices(id):result[weapon]=game.ranged.amount(id) if weapon=="stones" else 1
	var level=game.get("mission")
	for key:String in ITEMS:
		if key in Masks.IDS or key in ["hood","hat","staff","sting","stones","letter"]:continue
		var amount:int=game.quests.item_count(key)
		if level and level.has_method("supply_count"):
			var source:={"HEALTH POTION":"Health Potion","WATER OF VIGOR":"Water of Vigor","SKELETON KEY":"Skeleton Key","BURBERRY LEAVES":"Burberry Leaves"}
			if source.has(key):amount=game.mission.supply_count(source[key])
		if amount>0:result[key]=amount
	if game.ranged.chapter(id)=="ch01" and not game.home_reading.envelope().is_empty():result.letter=1
	return result

func refresh(force:=false)->void:
	var id:=multiplayer.get_unique_id()
	if not game.players.has(id):return
	_update_role_picker(id)
	var items:=_contents(id);var equipped:String=game.ranged.selected(id);var owner:=role(id);var hood:bool=hoods.get(owner,false)
	var money:int=game.silver_wallet()
	wallet.text="%d пенни   "%money
	if not force and items==stored and equipped==last_equip and head_item(owner)==last_head and model_role==owner and last_outfit==outfits.get(owner,""):return
	last_equip=equipped;last_hood=hood;last_head=head_item(owner);last_outfit=outfits.get(owner,"");stored=items
	_preview(id,owner,equipped,hood)
	var focus:=get_viewport().gui_get_focus_owner()
	var restore_focus:=focus!=null and grid.is_ancestor_of(focus)
	for child in grid.get_children():grid.remove_child(child);child.queue_free()
	tiles.clear()
	for i in filters.size():filters[i].modulate=Color.WHITE if i==filter else Color("#afb29e")
	for key:String in stored:
		if filter and ITEMS[key][2]!=filter:continue
		var b:=Button.new();b.custom_minimum_size=Vector2(80,88);b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_button(b,16);b.icon=_icon(key);b.expand_icon=true;b.add_theme_constant_override("icon_max_width",58)
		b.vertical_icon_alignment=VERTICAL_ALIGNMENT_TOP;b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var title:String=_item_row(key)[0]
		b.text=title+(" ×%d"%int(stored[key]) if key=="stones" or int(stored[key])>1 else "")
		b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;b.tooltip_text=title
		grid.add_child(b);tiles[key]=b
		b.pressed.connect(_select.bind(key));b.focus_entered.connect(_select.bind(key))
	if not tiles.has(selected):selected=tiles.keys()[0] if not tiles.is_empty() else ""
	head_label.text="Голова\n"+({"feather_cap":"Берет","hat":"Шляпа","hood":"Капюшон","mask_creeper":"Крипер","mask_brick":"LEGO","hat_fungus":"Мухомор"}.get(last_head,"Свободно"))
	weapon_label.text="В руках\n"+(str(_item_row(equipped)[0]) if ITEMS.has(equipped) else "Свободно")
	outfit_label.text="Одежда · "+(str(ITEMS[last_outfit][0]) if ITEMS.has(last_outfit) else "Обычная")
	_select(selected)
	if (restore_focus or (focus==use and not use.visible)) and tiles.has(selected):tiles[selected].grab_focus()

func _item_row(id:String)->Array:
	return Arms.ITEMS[model_role] if id=="sting" and Arms.ITEMS.has(model_role) else ITEMS[id]

func _select(id:String)->void:
	selected=id
	for key in tiles:
		tiles[key].add_theme_stylebox_override("normal",_plate(Color("#5d482d") if key==id else Color("#222323cc"),GOLD if key==id else Color("#766b59")))
	use.hide();detail_art.visible=not id.is_empty()
	if id.is_empty():tag.text=CATEGORIES[filter];nameplate.text="Пока пусто";detail.text="";return
	var row:Array=_item_row(id);tag.text=CATEGORIES[row[2]];nameplate.text=row[0];detail.text=row[3];detail_art.texture=_icon(id)
	if id=="letter":detail.text+="\n\nКому: "+game.home_reading.envelope()
	if id=="hat":
		if hat.owner==model_role:use.text="Снять шляпу"
		elif _hat_is_worn_elsewhere(model_role):
			detail.text+="\n\nСейчас её носит "+("Бильбо" if hat.owner=="bilbo" else str(game.players[multiplayer.get_unique_id()].COMPANIONS[hat.owner][0]).to_lower())+"."
			return
		else:use.text="Надеть шляпу"
	elif id.begins_with("outfit_"):use.text="Снять" if id==last_outfit else "Надеть"
	elif id in Masks.IDS or id=="feather_cap":use.text="Снять" if id==last_head else "Надеть"
	elif id=="hood":use.text="Снять капюшон" if last_hood else "Надеть капюшон"
	elif id in ["staff","sting","stones"]:
		if last_equip==id:return
		use.text="Взять в руки"
	elif id=="letter":use.text="Развернуть письмо"
	elif id in ["HEALTH POTION","WATER OF VIGOR"] and game.get("mission") and game.mission.has_method("drink_supply"):use.text="Выпить"
	else:return
	use.show()

func _apply()->void:
	if selected=="letter":
		if not game.home_reading.envelope().is_empty():letter.open(0,game.post.letter)
		return
	var act:=("hood_off" if last_hood else "hood_on") if selected=="hood" else selected
	if selected.begins_with("outfit_") and selected==last_outfit:act="outfit_off"
	if selected in Masks.IDS or selected=="feather_cap":act="mask_off" if last_head==selected else selected
	if selected=="hat":act="hat_off" if hat.owner==model_role else "hat_on"
	if multiplayer.is_server():operate(1,act)
	else:request_item.rpc_id(1,act)

@rpc("any_peer","reliable")
func request_item(action:String)->void:
	if multiplayer.is_server():operate(multiplayer.get_remote_sender_id(),action)

func _hat_is_worn_elsewhere(who:String)->bool:
	if hat.owner.is_empty() or hat.owner==who:return false
	for member in game.players:
		if role(member)==hat.owner:return true
	return false

func operate(id:int,action:String)->void:
	if not multiplayer.is_server() or not _can_open(id):return
	if action.begins_with("play_as/") and "fitting" in game:
		game.fitting.change(id,action.trim_prefix("play_as/"))
		return
	match action:
		"outfit_bilbo","outfit_dwarf","outfit_miller","outfit_gardener","outfit_off":
			var who:=role(id)
			if action=="outfit_off":outfits.erase(who)
			elif Clothes.PIECES.get(who)==action:outfits[who]=action
			else:return
			dress(id);dress_cast();game._share_story()
		"feather_cap","mask_creeper","mask_brick","hat_fungus","mask_off":
			var who:=role(id)
			if action=="mask_off":masks.erase(who)
			else:
				masks[who]=action;hoods.erase(who)
				if hat.owner==who:hat.owner=""
			dress(id);dress_cast();game._share_story()
		"hat_on","hat_off":
			var who:=role(id)
			if not hat.held or _hat_is_worn_elsewhere(who) or (action=="hat_off" and hat.owner!=who):return
			hat.owner=who if action=="hat_on" else ""
			if action=="hat_on":hoods.erase(who);masks.erase(who)
			dress(id);dress_cast();game._share_story()
		"hood_on","hood_off":
			if action=="hood_on":
				hoods[role(id)]=true;masks.erase(role(id))
				if hat.owner==role(id):hat.owner=""
			else:hoods.erase(role(id))
			dress(id);dress_cast();game._share_story()
		"staff","sting","stones":game.ranged.choose(id,action,true)
		"HEALTH POTION","WATER OF VIGOR":
			if game.get("mission") and game.mission.has_method("drink_supply"):game._act(id,"drink_health" if action=="HEALTH POTION" else "drink_vigour")
	if visible:refresh(true)

func _preview(id:int,owner:String,equipped:String,worn:bool)->void:
	var p=game.players[id]
	role_title.text="Бильбо" if owner=="bilbo" else str(p.COMPANIONS[owner][0])
	if model_role!=owner or not model:
		if model:model.free()
		model=load("res://ch01_actors/bilbo.glb").instantiate()
		viewport.add_child(model)
		Wardrobe.set_body(model,owner)
		motion=game._make_motion(model);model_role=owner
		model.rotation.y=yaw
		var center:float=1.05 if owner!="bilbo" else .84
		preview_camera.size=2.78 if owner!="bilbo" else 2.06
		preview_camera.position=Vector3(0,center+.18,-3.6)
		preview_camera.look_at(Vector3(0,center,0))
	Wardrobe.apply(model,owner,head_item(owner),outfits.get(owner,""))
	match equipped:
		"staff":motion.equip_staff()
		"sting":motion.equip_personal(owner)
		"stones":motion.equip_stone(game.ranged.chapter(id)=="ch01")
		_:motion.unequip_staff()
	motion.set_motion(0.,true,false)
