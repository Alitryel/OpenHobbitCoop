extends Node

const Folio := preload("res://campaign/interface/folio.gd")
signal fullscreen_changed(enabled:bool)

var _modal_layer:=CanvasLayer.new()
var _dialog_stack:Array[Window]=[]
var _closing:=false
var _last_toggle_frame:=-1
var _return_mode:=Window.MODE_WINDOWED

func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	_modal_layer.layer=120
	_modal_layer.hide()
	add_child(_modal_layer)
	var shield:=Control.new()
	_modal_layer.add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shield.gui_input.connect(func(event:InputEvent):
		if event is InputEventMouseButton and event.pressed and not _dialog_stack.is_empty():
			_dialog_stack.back().grab_focus())
	var tree:=get_tree()
	tree.auto_accept_quit=false
	tree.root.close_requested.connect(request_close)
	if DisplayServer.get_name()=="headless":return
	_watch_window(tree.root)
	tree.node_added.connect(_watch_window)
	var args:=OS.get_cmdline_args()
	if not ("--windowed" in args or "-w" in args or "--fullscreen" in args or "-f" in args):
		if Folio.preferences().get_value("display","fullscreen",false):
			_apply_fullscreen(true)

func guard_dialog(dialog:Window)->void:
	dialog.visibility_changed.connect(_dialog_visible.bind(dialog))
	dialog.tree_exiting.connect(_remove_dialog.bind(dialog))
	_dialog_visible(dialog)

func _dialog_visible(dialog:Window)->void:
	_remove_dialog(dialog)
	if dialog.visible:
		_dialog_stack.append(dialog)
		_modal_layer.show()

func _remove_dialog(dialog:Window)->void:
	_dialog_stack.erase(dialog)
	_modal_layer.visible=not _dialog_stack.is_empty()

func _watch_window(node:Node)->void:
	if node is Window:
		node.window_input.connect(_window_key.bind(node))

func _window_key(event:InputEvent,window:Window)->void:
	if event is InputEventKey and event.keycode==KEY_F11 and event.pressed and not event.echo:
		# An embedded modal and its owner can receive the same native key.
		var frame:=Engine.get_process_frames()
		if frame!=_last_toggle_frame:
			_last_toggle_frame=frame
			set_fullscreen(not is_fullscreen())
		window.set_input_as_handled()

func is_fullscreen()->bool:
	return get_tree().root.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]

func _apply_fullscreen(enabled:bool)->void:
	var main:=get_tree().root
	if enabled==is_fullscreen():return
	if enabled:
		_return_mode=Window.MODE_MAXIMIZED if main.mode==Window.MODE_MAXIMIZED else Window.MODE_WINDOWED
		main.mode=Window.MODE_FULLSCREEN
	else:
		main.mode=Window.MODE_WINDOWED
		if _return_mode==Window.MODE_MAXIMIZED:main.mode=Window.MODE_MAXIMIZED

func set_fullscreen(enabled:bool)->void:
	if DisplayServer.get_name()=="headless":return
	_apply_fullscreen(enabled)
	var actual:=is_fullscreen()
	Folio.save_preference("display","fullscreen",actual)
	fullscreen_changed.emit(actual)

func add_fullscreen_control(parent:Container)->void:
	var button:=CheckButton.new()
	button.text="Полный экран (F11)"
	button.name="Fullscreen"
	button.add_theme_font_override("font",Folio.FACE)
	parent.add_child(button)
	button.set_pressed_no_signal(is_fullscreen())
	button.toggled.connect(set_fullscreen)
	fullscreen_changed.connect(button.set_pressed_no_signal)

func request_close()->void:
	if _closing:return
	_closing=true
	var tree:=get_tree()
	var scene:=tree.current_scene
	if is_instance_valid(scene) and scene.has_method("_close_chapter"):
		# A pending scene change can free the chapter during its handoff.
		tree.create_timer(4.,true,false,true).timeout.connect(tree.quit)
		scene._close_chapter()
	else:
		tree.quit()
