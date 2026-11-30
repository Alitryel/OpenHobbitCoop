extends RefCounted

const INK := Color("#352319")
const FRAME := preload("res://campaign/interface/ui_mainframe512.webp")
const FACE := preload("res://campaign/interface/hobbit.fnt")
const PREFS := "user://presentation.cfg"

static func serif() -> SystemFont:
	var face := SystemFont.new()
	face.font_names = PackedStringArray(["Georgia", "Times New Roman", "Liberation Serif"])
	return face

static func preferences() -> ConfigFile:
	var prefs := ConfigFile.new()
	if FileAccess.file_exists(PREFS):
		prefs.load(PREFS)
	return prefs

static func save_preference(section:String,key:String,value:Variant)->void:
	var prefs:=preferences()
	prefs.set_value(section,key,value)
	prefs.save(PREFS)

static func apply_volume(percent: float) -> void:
	AudioServer.set_bus_mute(0,percent <= 0)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(percent / 100.0,0.001)))

static func button(control: Button, point_size: int = 19) -> void:
	control.flat = true
	control.add_theme_font_override("font",FACE)
	control.add_theme_font_size_override("font_size",point_size)
	for state in ["normal","hover","pressed","disabled","hover_pressed","focus"]:
		control.add_theme_stylebox_override(state,StyleBoxEmpty.new())
	control.add_theme_color_override("font_color",Color(.84,.77,.65))
	control.add_theme_color_override("font_disabled_color",Color(.61,.57,.51))
	for state in ["font_hover_color","font_pressed_color","font_focus_color"]:
		control.add_theme_color_override(state,Color(1.28,1.22,.91))
	control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

static func texture(parent: Control, resource: Texture2D) -> TextureRect:
	var art := TextureRect.new()
	art.texture = resource
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(art)
	return art

static func speaker_label(parent: Node) -> Label:
	var label := Label.new()
	parent.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	label.offset_top = 30
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font",FACE)
	label.add_theme_font_size_override("font_size",21)
	return label

static func make_modal(window: Window) -> void:
	window.transient = true
	if not window.is_inside_tree():
		window.tree_entered.connect(make_modal.bind(window), CONNECT_ONE_SHOT)
		return
	# A native owner with an exclusive child ignores even Windows' title-bar X.
	# Keep exclusivity for nested journal pages. Block the game canvas underneath
	# top-level dialogs while leaving the owner's system commands available.
	var owner := window.get_parent().get_window()
	window.exclusive = owner != window.get_tree().root
	if not window.exclusive:
		window.get_tree().root.get_node("GameWindow").guard_dialog(window)

static func frame_window(window: AcceptDialog) -> void:
	make_modal(window)
	window.borderless = true
	window.transparent = true
	window.transparent_bg = true
	var panel := StyleBoxTexture.new()
	panel.texture = FRAME
	panel.content_margin_left = 32
	panel.content_margin_top = 48
	panel.content_margin_right = 32
	panel.content_margin_bottom = 22
	window.add_theme_stylebox_override("panel",panel)
	var overlay := CanvasLayer.new()
	window.add_child(overlay)
	var heading := Label.new()
	overlay.add_child(heading)
	heading.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	heading.offset_top = 8
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heading.add_theme_font_override("font",FACE)
	heading.add_theme_font_size_override("font_size",20)
	heading.text = window.title
	button(window.get_ok_button(),18)
