extends CanvasLayer

const Folio := preload("res://campaign/interface/folio.gd")
var game
var vendor
var phase:=""
var counts:={}
var ready_members:={}
var heading:=Label.new()
var rows:=GridContainer.new()
var backdrop:=ColorRect.new()
var summary_frame:=PanelContainer.new()
var shop:=preload("res://campaign/interface/ch01_vendor_grid.gd").new()
var proceed:=Button.new()

func setup(chapter)->void:
	game=chapter
	name="ChapterEnd"
	layer=39
	process_mode=Node.PROCESS_MODE_ALWAYS
	game.add_child(self)
	hide()
	var base:=backdrop
	base.color=Color(.055,.043,.035,.78)
	add_child(base)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center:=CenterContainer.new()
	base.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var frame:=summary_frame
	var skin:=StyleBoxTexture.new()
	skin.texture=Folio.FRAME
	skin.content_margin_left=42
	skin.content_margin_right=42
	skin.content_margin_top=24
	skin.content_margin_bottom=24
	frame.add_theme_stylebox_override("panel",skin)
	frame.custom_minimum_size=Vector2(532,0)
	center.add_child(frame)
	var column:=VBoxContainer.new()
	frame.add_child(column)
	column.add_theme_constant_override("separation",10)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font",Folio.FACE)
	heading.add_theme_font_size_override("font_size",25)
	column.add_child(heading)
	rows.columns=2
	rows.add_theme_constant_override("h_separation",24)
	rows.add_theme_constant_override("v_separation",10)
	column.add_child(rows)
	Folio.button(proceed)
	column.add_child(proceed)
	proceed.pressed.connect(vote)

	center.add_child(shop)
	shop.setup(chapter)
	shop.continued.connect(vote)
	shop.order_requested.connect(_ask)
	shop.order_confirmed.connect(_buy)
	shop.hide()

func _get_vendor():
	if not vendor:
		vendor=preload("res://campaign/ch01_vendor.gd").new()
		vendor.setup(game)
	return vendor

func begin()->void:
	if not phase.is_empty():return
	counts=game.hud.ch01_totals(game.quests.snapshot())
	phase="summary"
	ready_members.clear()
	apply()

func _role(id:int)->String:
	var companion:String=game.players[id].companion
	return "bilbo" if companion.is_empty() else companion

func _ready_count()->int:
	var n:=0
	for id in game.players:
		if ready_members.has(_role(id)):n+=1
	return n

func vote()->void:
	if phase.is_empty():return
	if multiplayer.is_server():_vote(1,phase)
	else:send_vote.rpc_id(1,phase)

@rpc("any_peer","reliable")
func send_vote(page:String)->void:
	if multiplayer.is_server():_vote(multiplayer.get_remote_sender_id(),page)

func _vote(id:int,page:String)->void:
	if not game.players.has(id) or phase!=page or phase.is_empty():return
	ready_members[_role(id)]=true
	members_changed()

func members_changed()->void:
	if phase.is_empty():return
	if multiplayer.is_server() and not game.continuity.migrating and not game.players.is_empty() and _ready_count()==game.players.size():
		ready_members.clear()
		if phase=="vendor":
			reset()
			game._change_chapter("ch02")
			return
		phase="vendor"
	apply()
	if multiplayer.is_server():game._share_story()

func _ask(id:String)->void:
	if phase=="vendor" and multiplayer.is_server() and not game.continuity.migrating:
		shop.ask(id)

func _buy(id:String, quoted_price:int)->void:
	if not multiplayer.is_server() or game.continuity.migrating or phase!="vendor":return
	for offer:Dictionary in _get_vendor().offers():
		if offer.id!=id:continue
		if offer.enabled and int(offer.price)==quoted_price:
			var order:Dictionary=vendor.buy(id)
			shop.result=str(order.get("text",""))
			if order.get("ok",false):ready_members.erase(_role(1))
			game._share_story()
		apply()
		return

func _add_row(title:String, amount:int, maximum:int)->void:
	var label:=Label.new()
	label.text=title
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var value:=Label.new()
	value.text="%d / %d" % [amount,maximum]
	value.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	for item in [label,value]:
		item.add_theme_font_override("font",Folio.serif())
		item.add_theme_font_size_override("font_size",21)
		rows.add_child(item)

func apply()->void:
	if phase.is_empty():return
	var was_visible:=visible
	show()
	game._sync_pause()
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	var at_shop:=phase=="vendor"
	var was_shop:=shop.visible
	backdrop.color=Color(.023,.021,.018) if at_shop else Color(.055,.043,.035,.78)
	summary_frame.visible=not at_shop
	shop.visible=at_shop
	heading.text="Хоббитон · Итоги главы"
	if at_shop:
		shop.refresh(_get_vendor().offers(),vendor.balance(),multiplayer.is_server() and not game.continuity.migrating)
	else:
		shop.clear()
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		_add_row("Серебряные пенни",counts.get("coins",0),100)
		_add_row("Очки смелости",counts.get("courage",0),1400)
		_add_row("Сундуки",counts.get("chests",0),3)
		_add_row("Задания",counts.get("quests",0),24)
	var action:Button=shop.proceed if at_shop else proceed
	action.text="В путь" if at_shop else "К торговцу"
	if game.players.size()>1:action.text+="   %d / %d" % [_ready_count(),game.players.size()]
	var local_id:=multiplayer.get_unique_id()
	action.disabled=game.players.has(local_id) and ready_members.has(_role(local_id))
	if at_shop and (not was_shop or not was_visible):
		shop.tiles[shop.selected].button.grab_focus()
	elif not was_visible:action.grab_focus()

func reset()->void:
	var was_visible:=visible
	phase=""
	counts={}
	ready_members={}
	shop.clear()
	hide()
	if was_visible:
		game._sync_pause()
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func snapshot()->Dictionary:
	if phase.is_empty():return {}
	return {"phase":phase,"counts":counts.duplicate(),"ready":ready_members.duplicate()}

func restore(data:Dictionary)->void:
	var stage:String=data.get("phase","")
	if stage not in ["summary","vendor"]:
		if not phase.is_empty():reset()
		return
	if stage!=phase:shop.clear()
	phase=stage
	counts=data.get("counts",{}).duplicate()
	ready_members=data.get("ready",{}).duplicate()
	apply()
