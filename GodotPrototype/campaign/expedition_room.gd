extends CanvasLayer
## The room pauses the world. Multiplayer polling and these controls remain live.
const Folio := preload("res://campaign/interface/folio.gd")
const CHAPTERS := ["ch00","ch01","ch02","ch02a","ch04"]
var game
var panel := VBoxContainer.new()
var roster := Label.new()
var status := Label.new()
var choice := OptionButton.new()
var destination := LineEdit.new()
var create := Button.new()
var join := Button.new()
var start := Button.new()
var back := Button.new()
var pending: bool = false
var cached_save := {}
var cached_key := ""

func save_data(key:String) -> Dictionary:
	if cached_key == key and not cached_save.is_empty(): return cached_save.duplicate(true)
	var path:String
	if key=="save": path=game.save_path
	elif game.valid_slot(key): path=game.party_save_dir.path_join(key+".save")
	else: return {}
	var file:=FileAccess.open(path,FileAccess.READ)
	var state=file.get_var(false) if file else null
	return state if game.valid_chapter_save(state) else {}

func mirror(key:String,caption:String,state:Dictionary) -> void:
	cached_save=state
	cached_key=key
	for i in choice.item_count:
		if choice.get_item_metadata(i)==key:
			choice.set_item_text(i,caption)
			choice.set_item_disabled(i,false)
			choice.select(i)
			return
	choice.add_item(caption)
	choice.set_item_metadata(choice.item_count-1,key)
	choice.select(choice.item_count-1)

func setup(campaign) -> void:
	game = campaign
	name = "ExpeditionRoom"
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	game.add_child(self)
	hide()
	var layout := Control.new()
	add_child(layout)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := Folio.texture(layout,preload("res://campaign/interface/writing_desk.jpg"))
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.075,0.045,0.024,0.76)
	layout.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	layout.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(panel)
	panel.custom_minimum_size.x = 480
	panel.add_theme_constant_override("separation",10)
	var title := Label.new()
	title.text = "Совместная игра"
	title.add_theme_font_override("font",Folio.FACE)
	title.add_theme_font_size_override("font_size",32)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(title)
	for label in [roster,status]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font", Folio.serif())
		label.add_theme_font_size_override("font_size",19)
		panel.add_child(label)
	panel.add_child(choice)
	choice.accessibility_name = "Сохранение или глава"
	choice.item_selected.connect(func(_index): game._share_story(); refresh())
	_button(create,"Создать лобби",func(): game._host_game(); refresh())
	destination.placeholder_text = "Адрес ведущего"
	destination.text = "127.0.0.1"
	destination.alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(destination)
	_button(join,"Подключиться",connect_address)
	destination.text_submitted.connect(func(_value): connect_address())
	_button(start,"Начать путешествие",func(): game._launch_expedition(selection()))
	_button(back,"В главное меню",func(): game._return_to_title())

func _button(button:Button, caption:String, action:Callable) -> void:
	button.text = caption
	Folio.button(button,20)
	panel.add_child(button)
	button.pressed.connect(action)

func selection() -> String:
	return str(choice.get_item_metadata(choice.selected)) if choice.selected >= 0 else "ch00"

func change_selection(target:String) -> void:
	for i in choice.item_count:
		if choice.get_item_metadata(i) == target:
			choice.select(i)
			return

func open() -> void:
	if not pending:
		pending = true
		choice.clear()
		for id in CHAPTERS:
			choice.add_item("Глава · " + str(game.titles[id]))
			choice.set_item_metadata(choice.item_count-1,id)
		choice.add_item("Последнее сохранение")
		choice.set_item_metadata(choice.item_count-1,"save")
		var file := FileAccess.open(game.save_path,FileAccess.READ)
		var state = file.get_var(false) if file else null
		if game.valid_chapter_save(state):
			var id:String = state.get("campaign",{}).get("chapter","ch01")
			choice.set_item_text(choice.item_count-1,"Сохранение · "+str(game.titles.get(id,id)))
			choice.select(choice.item_count-1)
		else:
			choice.set_item_disabled(choice.item_count-1,true)
		var entries := Array(DirAccess.get_files_at(game.party_save_dir)) if DirAccess.dir_exists_absolute(game.party_save_dir) else []
		entries.sort_custom(func(a,b):return FileAccess.get_modified_time(game.party_save_dir.path_join(a))>FileAccess.get_modified_time(game.party_save_dir.path_join(b)))
		for entry:String in entries:
			var slot:=entry.get_basename()
			if entry.get_extension()!="save" or not game.valid_slot(slot):continue
			var data:=save_data(slot)
			if data.is_empty():continue
			var stamp:=FileAccess.get_modified_time(game.party_save_dir.path_join(entry))
			var date:=Time.get_datetime_dict_from_unix_time(stamp+Time.get_time_zone_from_system().bias*60)
			var title:String=game.titles.get(data.get("campaign",{}).get("chapter","ch01"),"Хоббитон")
			choice.add_item("Отряд · %s · %02d.%02d %02d:%02d" % [title,date.day,date.month,date.hour,date.minute])
			choice.set_item_metadata(choice.item_count-1,slot)
	show()
	choice.show()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	game._sync_pause()
	refresh()

func refresh(message := "") -> void:
	if not pending: return
	var online := game.multiplayer.multiplayer_peer is ENetMultiplayerPeer
	var host:bool = online and game.multiplayer.is_server()
	create.visible = not online
	join.visible = not online
	destination.visible = not online
	choice.disabled = online and not host
	start.visible = host
	var names := PackedStringArray()
	if online:
		for id in game.players:
			var actor = game.players[id]
			var title:String = "Бильбо" if actor.companion == "" else str(actor.COMPANIONS[actor.companion][0])
			names.append(title + (" (ведущий)" if id == 1 else ""))
	roster.text = " · ".join(names) if online else ""
	roster.visible = not roster.text.is_empty()
	if not message.is_empty(): status.text = message
	elif game.connecting: status.text = "Подключение к ведущему…"
	elif host: status.text = "Порт UDP %d · в отряде %d из 4" % [game.session_port,game.players.size()]
	elif online: status.text = "Ведущий выбирает, откуда начать путешествие."
	else: status.text = "Выберите сохранение или главу для вашего отряда."

func connect_address() -> void:
	if destination.text.strip_edges().is_empty(): return
	game._join_game(destination.text.strip_edges())
	refresh(game.feedback)

func close() -> void:
	if not pending:return
	pending = false
	hide()
	game._sync_pause()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
