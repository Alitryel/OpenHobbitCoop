extends Control
## Vendor layout from the PC manual, page 16. Rows are in native screen order.
const Folio := preload("res://campaign/interface/folio.gd")
const ART := "res://campaign/interface/vendor/"
const ORDER := ["stones", "key", "fortitude", "antidote", "health", "vigour", "bag", "medicine"]
const IMAGES := {
	"stones":"rock_icon", "key":"skeletonkey_icon", "fortitude":"entwater_icon",
	"antidote":"antidotepotion_icon", "vigour":"vigor_icon",
}
const COIN := preload("res://campaign/interface/vendor/buttons_silverpenny.webp")
const POTION := preload("res://campaign/interface/healthpotion_icon.webp")
signal order_requested(id:String)
signal order_confirmed(id:String, price:int)
signal continued
var grid := GridContainer.new()
var tiles := {}
var catalog := {}
var title:Label
var detail:Label
var wallet:Label
var proceed := Button.new()
var confirm := ConfirmationDialog.new()
var selected := ""
var pending := ""
var quoted_price := 0
var buyer := false
var buyer_hint:Label
var result := ""
var game

func setup(campaign) -> void:
	game = campaign
	custom_minimum_size = Vector2(920, 682)
	var frame := TextureRect.new()
	frame.texture = Folio.FRAME
	frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var heading := _caption("Торговец", 27, true)
	_place(heading, .35, .048, .65, .124)
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 0)
	_place(grid, .067, .163, .937, .624)
	for id:String in ORDER:
		_make_tile(id)
	var strip := Panel.new()
	var backing := StyleBoxFlat.new()
	backing.bg_color = Color(.075, .067, .051, .76)
	backing.set_border_width_all(1)
	backing.border_color = Color(.73, .64, .44, .74)
	strip.add_theme_stylebox_override("panel", backing)
	_place(strip, .071, .622, .929, .803)
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 1)
	strip.add_child(info)
	info.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info.offset_left = 19
	info.offset_right = -19
	title = _caption("", 20, true)
	info.add_child(title)
	detail = _caption("", 20, false)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(detail)
	Folio.button(proceed, 22)
	_place(proceed, .36, .803, .64, .892)
	proceed.pressed.connect(func():continued.emit())
	var purse := HBoxContainer.new()
	purse.alignment = BoxContainer.ALIGNMENT_END
	_place(purse, .70, .805, .878, .88)
	wallet = _caption("", 23, true)
	purse.add_child(wallet)
	var penny := Folio.texture(purse, COIN)
	penny.custom_minimum_size = Vector2(25, 24)
	buyer_hint = _caption("Покупки подтверждает ведущий", 15, false)
	_place(buyer_hint, .13, .892, .87, .943)
	confirm.title = "Покупка"
	confirm.ok_button_text = "Да"
	confirm.cancel_button_text = "Нет"
	confirm.min_size = Vector2i(440, 174)
	add_child(confirm)
	Folio.frame_window(confirm)
	Folio.button(confirm.get_cancel_button(), 18)
	confirm.get_label().horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	confirm.get_label().add_theme_font_override("font", Folio.serif())
	confirm.confirmed.connect(_accept)
	confirm.canceled.connect(cancel)
	confirm.close_requested.connect(cancel)

func _place(child:Control, left:float, top:float, right:float, bottom:float) -> void:
	add_child(child)
	child.anchor_left = left
	child.anchor_top = top
	child.anchor_right = right
	child.anchor_bottom = bottom

func _caption(text:String, size:int, native_face:bool) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Folio.FACE if native_face else Folio.serif())
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 2)
	label.add_theme_color_override("font_outline_color", Color(.10,.08,.06,.9))
	return label

func _make_tile(id:String) -> void:
	var button := Button.new()
	button.name = id.capitalize()
	button.flat = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		button.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	grid.add_child(button)
	var contents := HBoxContainer.new()
	button.add_child(contents)
	contents.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_theme_constant_override("separation", 6)
	contents.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var slot := Control.new()
	slot.custom_minimum_size = Vector2(87,82)
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	contents.add_child(slot)
	var image := Folio.texture(slot, null)
	image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var brackets := Control.new()
	brackets.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(brackets)
	brackets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	brackets.draw.connect(func():
		var extent:Vector2 = brackets.size - Vector2(4,8)
		for x:int in [0,1]:
			for y:int in [0,1]:
				var corner := Vector2(2 + x * extent.x, 4 + y * extent.y)
				var color := Color(1, .92, .68)
				brackets.draw_line(corner,corner+Vector2(10*(1-2*x),0),color,3)
				brackets.draw_line(corner,corner+Vector2(0,10*(1-2*y)),color,3))
	var numbers := VBoxContainer.new()
	numbers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	numbers.add_theme_constant_override("separation", 0)
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	contents.add_child(numbers)
	var price_line := HBoxContainer.new()
	price_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_line.add_theme_constant_override("separation", 3)
	numbers.add_child(price_line)
	var price := _caption("", 21, true)
	price_line.add_child(price)
	var coin := Folio.texture(price_line, COIN)
	coin.custom_minimum_size = Vector2(20,20)
	var owned := _caption("", 19, false)
	owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	numbers.add_child(owned)
	tiles[id] = {"button":button, "image":image, "brackets":brackets, "price":price, "owned":owned, "coin":coin}
	button.focus_entered.connect(select.bind(id))
	button.mouse_entered.connect(select.bind(id))
	button.pressed.connect(func():
		select(id)
		order_requested.emit(id))

func _image(id:String, owned:int) -> Texture2D:
	if id == "health":return POTION
	var name_in_ui:String
	match id:
		"bag","medicine":
			var prefix := "rockbag_" if id == "bag" else "medchest_"
			name_in_ui = prefix + str(mini(3, owned+2))
		_: name_in_ui = IMAGES[id]
	return load(ART+name_in_ui+".webp")

func _capacity(id:String) -> int:
	match id:
		"stones":return game.quests.stone_capacity()
		"key":return 9
		"health","antidote":return game.quests.medicine_capacity()
		"vigour":return game.quests.medicine_rank()+1
	return 0

func refresh(offers:Array, balance:int, authority:bool) -> void:
	buyer = authority
	buyer_hint.visible = not buyer
	catalog.clear()
	for offer:Dictionary in offers:
		var id:String = offer.id
		catalog[id] = offer
		var t:Dictionary = tiles[id]
		var current:int = offer.owned
		var max_count := _capacity(id)
		var full:bool = (max_count > 0 and current >= max_count) or (id in ["bag","medicine"] and current >= 2) or (id=="fortitude" and game.health_capacity()>=30)
		t.button.accessibility_name = str(offer.title)
		t.image.texture = _image(id, current)
		t.price.text = "Полно" if full else str(int(offer.price))
		t.price.modulate = Color(1,.79,.64) if not full and int(offer.price)>balance else Color.WHITE
		t.coin.visible = not full
		t.owned.visible = max_count > 0
		t.owned.text = "%d / %d" % [current,max_count]
	wallet.text = str(balance)
	if not pending.is_empty() and (not buyer or not catalog[pending].enabled or int(catalog[pending].price)!=quoted_price):
		cancel()
	if selected.is_empty():selected = ORDER[0]
	_show_selection()

func select(id:String) -> void:
	if not catalog.has(id) or not pending.is_empty():return
	selected = id
	result = ""
	_show_selection()

func _show_selection() -> void:
	for id:String in tiles:
		tiles[id].brackets.visible = id == selected
	if catalog.has(selected):
		title.text = str(catalog[selected].title)
		detail.text = result if not result.is_empty() else str(catalog[selected].description)

func ask(id:String) -> void:
	if not buyer or not pending.is_empty() or not catalog.has(id):return
	if not catalog[id].enabled:
		if int(catalog[id].price) > int(wallet.text):
			result = "Для покупки нужно ещё %d пенни." % (int(catalog[id].price) - int(wallet.text))
		elif not tiles[id].coin.visible:
			result = "Запас полон."
		_show_selection()
		return
	pending = id
	quoted_price = int(catalog[id].price)
	confirm.dialog_text = "Купить «%s» за %d пенни?" % [catalog[id].title, quoted_price]
	confirm.popup_centered()
	confirm.get_cancel_button().grab_focus()

func _accept() -> void:
	var id := pending
	var price := quoted_price
	cancel()
	if buyer and not id.is_empty():order_confirmed.emit(id,price)

func cancel() -> void:
	pending = ""
	quoted_price = 0
	if confirm.visible:confirm.hide()

func clear() -> void:
	cancel()
	selected = ""
	result = ""

