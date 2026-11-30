extends CanvasLayer

const Entry:=preload("res://campaign/interface/entry.gd")
const Folio:=preload("res://campaign/interface/folio.gd")
const ART:={"ch00":"dream","ch01":"hobbiton","ch02":"trolls","ch02a":"troll_hole","ch04":"mountains"}
const LABELS:=preload("res://campaign/labels.json")
const TIPS:=["I — открыть сумку и надеть капюшон.","Q — открыть дневник. У каждого игрока своя страница.","В замке подожмите отмычку в момент щелчка.","У постамента можно сохранить путь всей компании."]
var active:=false
var busy:=false
var painted:=false
var initial_load:=false
var party_destination:=""
var prepared_world:Node3D
var prepared_actors:Node3D
var retained:Array[Resource]=[]
var sources:=PackedStringArray()
var pending:=PackedStringArray()
var abandoned:=PackedStringArray()
var queued:=0
var done:=0
var tip_index:=0
var callback:Callable
var cancel_call:Callable
var sheet:=ColorRect.new()
var panorama:=TextureRect.new()
var title:=Label.new()
var status:=Label.new()
var tip:=Label.new()
var bar:=ProgressBar.new()
var cancel:=Button.new()
var next:=Button.new()

static func for_tree(tree:SceneTree):
	var existing=tree.root.get_node_or_null("ExpeditionTravel")
	if existing:return existing
	var node=load("res://campaign/interface/travel.gd").new()
	node.name="ExpeditionTravel"
	tree.root.add_child(node)
	return node

func _ready()->void:
	layer=123
	process_mode=Node.PROCESS_MODE_ALWAYS
	add_child(sheet)
	sheet.color=Color("#17160f")
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin:=MarginContainer.new()
	sheet.add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for k in ["left","right"]:margin.add_theme_constant_override("margin_"+k,52)
	for k in ["top","bottom"]:margin.add_theme_constant_override("margin_"+k,28)
	var box:=VBoxContainer.new()
	margin.add_child(box)
	box.alignment=BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation",14)
	for label in [title,status,tip]:
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_override("font",Folio.serif())
		label.add_theme_color_override("font_color",Color("#eee3c5"))
	title.add_theme_font_size_override("font_size",36)
	box.add_child(title)
	panorama.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	panorama.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	panorama.size_flags_vertical=Control.SIZE_EXPAND_FILL
	panorama.mouse_filter=Control.MOUSE_FILTER_IGNORE
	box.add_child(panorama)
	var center:=CenterContainer.new()
	box.add_child(center)
	bar.custom_minimum_size=Vector2(330,5)
	bar.show_percentage=false
	var bg:=StyleBoxFlat.new();bg.bg_color=Color("#453e30")
	var fill:=StyleBoxFlat.new();fill.bg_color=Color("#caad72")
	bar.add_theme_stylebox_override("background",bg)
	bar.add_theme_stylebox_override("fill",fill)
	center.add_child(bar)
	box.add_child(status)
	tip.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	box.add_child(tip)
	var buttons:=HBoxContainer.new()
	buttons.alignment=BoxContainer.ALIGNMENT_CENTER
	box.add_child(buttons)
	next.text="Следующая подсказка"
	cancel.text="Назад"
	for b in [next,cancel]:
		buttons.add_child(b);Folio.button(b,17)
	next.pressed.connect(cycle_tip)
	cancel.pressed.connect(abort)
	hide()

func cycle_tip()->void:
	tip_index=(tip_index+1)%TIPS.size()
	tip.text=TIPS[tip_index]

func _scan(path:String)->void:
	for file in ResourceLoader.list_directory(path):
		if file.ends_with(".glb"):sources.append(path.path_join(file))

func request(chapter_id:String,initial:bool,complete:Callable,on_cancel:=Callable())->void:
	if active:return
	active=true;busy=false;painted=false;initial_load=initial
	callback=complete;cancel_call=on_cancel
	queued=0;done=0;sources.clear();pending.clear();retained.clear()
	if initial:
		sources.append(Entry.CAMPAIGN)
		var interior:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://legacy_import/BAGEND_INTERIOR.json"))
		sources.append("res://legacy_import/"+str(interior.asset))
		sources.append("res://legacy_import/BAGENDINTERIOR_BE_BAGEND.obj")
		_scan("res://ch01_world/meshes")
		_scan("res://ch01_actors")
	if chapter_id in ["ch00","ch02","ch02a","ch04"]:
		sources.append("res://campaign/"+chapter_id+"_mission.gd")
		var base:="res://campaign/"+("ch00" if chapter_id=="ch00" else chapter_id+"_data")
		_scan(base+"/meshes");_scan(base+"/actors")
	var art_path:="res://campaign/interface/travel/%s.webp"%ART.get(chapter_id,"hobbiton")
	panorama.texture=load(art_path)
	title.text=LABELS.data.titles.get(chapter_id,"Хоббитон")
	tip.text=TIPS[tip_index]
	status.text="Открываем главу…"
	bar.value=0
	cancel.text="Назад"
	cancel.visible=cancel_call.is_valid()
	next.disabled=false
	show()
	next.grab_focus()

func follow_party(id:String)->void:
	if active:return
	party_destination=id
	request(id,false,func():status.text="Ждём спутников…")

func stop_following()->void:
	if not party_destination.is_empty():_close()

func _input(event:InputEvent)->void:
	if not active:return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_ESCAPE and cancel.visible:abort()
		elif event.keycode in [KEY_LEFT,KEY_RIGHT,KEY_SPACE]:cycle_tip()
		else:return
		get_viewport().set_input_as_handled()

func abort()->void:
	if busy:return
	if not cancel_call.is_valid():
		_close();get_tree().paused=false;get_tree().change_scene_to_file("res://campaign/front_end.tscn");return
	var back:=cancel_call
	_close()
	back.call()

func failed(reason:String)->void:
	status.text="Не удалось открыть главу: "+reason
	busy=false
	next.disabled=true
	cancel.text="Назад" if cancel_call.is_valid() else "В главное меню"
	cancel.show()
	cancel.grab_focus()
	set_process(false)

func _process(_dt:float)->void:
	for path in abandoned.duplicate():
		if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
		if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_LOADED:ResourceLoader.load_threaded_get(path)
		abandoned.erase(path)
	if not active or busy:return
	if not painted:painted=true;return
	for path:String in pending.duplicate():
		var state:=ResourceLoader.load_threaded_get_status(path)
		if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
		pending.erase(path)
		if state!=ResourceLoader.THREAD_LOAD_LOADED:failed(path.get_file());return
		retained.append(ResourceLoader.load_threaded_get(path))
		done+=1
	# The dedicated server uses Godot's dummy rendering device. Its mesh RID
	# allocator is single-threaded. Keep resource construction on that thread.
	var headless:=DisplayServer.get_name()=="headless"
	var batch_end:=mini(queued+7,sources.size()) if headless else sources.size()
	while queued<batch_end and pending.size()<7:
		var path:=sources[queued]
		queued+=1
		if ResourceLoader.has_cached(path):
			done+=1
			continue
		if headless:
			var asset:=ResourceLoader.load(path)
			if not asset:failed(path.get_file());return
			retained.append(asset)
			done+=1
			continue
		if abandoned.has(path):abandoned.erase(path)
		elif ResourceLoader.load_threaded_request(path)!=OK:failed(path.get_file());return
		pending.append(path)
	bar.value=(82. if initial_load else 100.)*done/maxi(1,sources.size())
	status.text="Загрузка · %d %%"%int(bar.value)
	if done!=sources.size():return
	busy=true
	cancel.hide()
	status.text="Подготовка сцены…"
	await get_tree().process_frame
	if initial_load:
		prepared_world=load("res://ch01_world.gd").new()
		prepared_world.streamed_build=true
		prepared_world.name="HobbitonExterior"
		prepared_world.hide()
		prepared_world.process_mode=Node.PROCESS_MODE_DISABLED
		add_child(prepared_world)
		await prepared_world.prepare_streamed()
		bar.value=90
		prepared_actors=load("res://ch01_actors.gd").new()
		prepared_actors.streamed_build=true
		prepared_actors.name="Inhabitants"
		prepared_world.add_child(prepared_actors)
		await prepared_actors.prepare_streamed()
		bar.value=97
		await get_tree().process_frame
	if is_inside_tree() and active and callback.is_valid():callback.call()

func _unhandled_input(_event:InputEvent)->void:
	if active:get_viewport().set_input_as_handled()

func settled()->void:
	await get_tree().process_frame
	if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
	_close()

func _close()->void:
	active=false;busy=false;party_destination=""
	if is_instance_valid(prepared_world) and prepared_world.get_parent()==self:prepared_world.queue_free()
	prepared_world=null;prepared_actors=null
	hide()
	for path in pending:abandoned.append(path)
	retained.clear();sources.clear();pending.clear()
	callback=Callable();cancel_call=Callable()
	set_process(true)
