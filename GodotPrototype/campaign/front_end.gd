extends Control

const Folio := preload("res://campaign/interface/folio.gd")
const Languages := preload("res://campaign/interface/language_settings.gd")
const LanguagePage := preload("res://campaign/interface/language_page.gd")
const CAMPAIGN := "res://campaign/campaign.tscn"
const Entry:=preload("res://campaign/interface/entry.gd")
const SAVE_PATH:=Entry.SAVE_PATH
var save_path:=SAVE_PATH
const Travel:=preload("res://campaign/interface/travel.gd")
const MOVIE:="res://campaign/interface/writing_desk.ogv"
var wants_motion:=false
var entering := false
var menu: VBoxContainer
var language_page: VBoxContainer
var desk_film := VideoStreamPlayer.new()

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var prefs:=Folio.preferences()
	Folio.apply_volume(float(prefs.get_value("audio","volume",100)))
	var desk := Folio.texture(self,preload("res://campaign/interface/writing_desk.jpg"))
	desk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The Bink master is 640 by 320. Keep its proportions on both 4:3 and
	# ultrawide displays, with the menu and mouse targets fixed to the viewport.
	var film_frame := AspectRatioContainer.new()
	film_frame.ratio = 2.0
	film_frame.stretch_mode = AspectRatioContainer.STRETCH_COVER
	film_frame.clip_contents = true
	film_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(film_frame)
	film_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk_film.name = "WritingDeskFilm"
	desk_film.expand = true
	desk_film.loop = true
	desk_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	film_frame.add_child(desk_film)
	desk_film.hide()
	if not Languages.needs_selection():
		_set_menu_motion(bool(prefs.get_value("display", "menu_motion", true)))
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 25
	# Soft ink behind the lettering keeps the choices legible over pale map pages.
	var shade := GradientTexture2D.new()
	shade.width = 256
	shade.height = 192
	shade.fill = GradientTexture2D.FILL_RADIAL
	shade.fill_from = Vector2(0.5, 0.55)
	shade.fill_to = Vector2(0.5, 0.99)
	shade.gradient = Gradient.new()
	shade.gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	shade.gradient.colors = PackedColorArray([Color(0.06, 0.026, 0.01, 0.77), Color(0.06, 0.026, 0.01, 0.64), Color(0.06, 0.026, 0.01, 0.0)])
	var ink := Folio.texture(center, shade)
	ink.custom_minimum_size = Vector2(540, 385)
	ink.stretch_mode = TextureRect.STRETCH_SCALE
	menu = VBoxContainer.new()
	center.add_child(menu)
	menu.add_theme_constant_override("separation",0)
	var title := Folio.texture(menu,preload("res://campaign/interface/title_rus.webp"))
	title.custom_minimum_size = Vector2(415,141)
	title.stretch_mode = TextureRect.STRETCH_SCALE
	title.accessibility_name = "Хоббит"
	var resume := _choice("Продолжить","resume")
	resume.disabled = not FileAccess.file_exists(save_path)
	var start := _choice("Новая игра","new")
	_choice("Загрузка","load").disabled = resume.disabled
	_choice("Настройка","settings")
	_choice("Титры","credits")
	_choice("Совместная игра","network")
	_choice("Выход","exit")
	if Languages.needs_selection():
		_open_language(true)
	else:
		(start if resume.disabled else resume).grab_focus()

func _open_language(first_run: bool) -> void:
	if is_instance_valid(language_page):
		return
	menu.hide()
	var page := LanguagePage.new()
	language_page = page
	menu.get_parent().add_child(page)
	page.applied.connect(_close_language.bind(first_run))
	page.cancelled.connect(_close_language.bind(first_run))
	page.build(first_run)

func _close_language(first_run: bool) -> void:
	language_page.hide()
	language_page.queue_free()
	language_page = null
	menu.show()
	if first_run:
		_set_menu_motion(bool(Folio.preferences().get_value("display", "menu_motion", true)))
		var resume := menu.get_node("Resume") as Button
		(menu.get_node("New") if resume.disabled else resume).grab_focus()
	else:
		_choose("settings")


func _set_menu_motion(enabled: bool) -> void:
	wants_motion=enabled
	desk_film.visible = enabled and desk_film.stream!=null
	if enabled:
		if desk_film.stream:desk_film.play()
		else:ResourceLoader.load_threaded_request(MOVIE)
	else:
		desk_film.stop()

func _process(_dt:float)->void:
	if wants_motion and not entering and not desk_film.stream and ResourceLoader.load_threaded_get_status(MOVIE)==ResourceLoader.THREAD_LOAD_LOADED:
		desk_film.stream=ResourceLoader.load_threaded_get(MOVIE)
		_set_menu_motion(true)

func _choice(caption: String, action: String) -> Button:
	var button := Button.new()
	button.name = action.capitalize()
	button.text = caption
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size = Vector2(210,20)
	Folio.button(button,18)
	menu.add_child(button)
	button.pressed.connect(_choose.bind(action))
	return button

func _window(caption: String) -> AcceptDialog:
	var dialog := AcceptDialog.new()
	dialog.title = caption
	dialog.ok_button_text = "Назад"
	add_child(dialog)
	Folio.frame_window(dialog)
	menu.hide()
	dialog.close_requested.connect(dialog.hide)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			menu.show()
			dialog.queue_free())
	return dialog

func _choose(action: String) -> void:
	if entering: return
	match action:
		"settings":
			var prefs:=Folio.preferences()
			var dialog := _window("Настройка")
			var choices := VBoxContainer.new()
			choices.alignment = BoxContainer.ALIGNMENT_CENTER
			choices.add_theme_constant_override("separation",16)
			dialog.add_child(choices)
			var volume := Label.new()
			volume.text = "Громкость звука"
			volume.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			volume.add_theme_font_override("font",Folio.FACE)
			choices.add_child(volume)
			var slider := HSlider.new()
			choices.add_child(slider)
			slider.value = float(prefs.get_value("audio","volume",100))
			slider.value_changed.connect(func(value: float):
				Folio.apply_volume(value)
				Folio.save_preference("audio","volume",value))
			var languages := Button.new()
			languages.name = "Languages"
			languages.text = "Озвучка и субтитры / Languages"
			Folio.button(languages)
			choices.add_child(languages)
			languages.pressed.connect(func():
				dialog.hide()
				_open_language(false))
			var motion := CheckButton.new()
			motion.text = "Анимация главного меню"
			motion.add_theme_font_override("font", Folio.FACE)
			motion.button_pressed = wants_motion
			choices.add_child(motion)
			motion.toggled.connect(func(active: bool):
				_set_menu_motion(active)
				Folio.save_preference("display", "menu_motion", active))
			get_tree().root.get_node("GameWindow").add_fullscreen_control(choices)
			dialog.popup_centered(Vector2i(440,350))
			return
		"credits":
			var dialog := _window("Титры")
			var names := RichTextLabel.new()
			dialog.add_child(names)
			names.bbcode_enabled = true
			names.add_theme_font_override("normal_font",Folio.FACE)
			names.add_theme_font_size_override("normal_font_size",20)
			names.text = "[center]"+str(preload("res://campaign/interface/credits.json").data)+"[/center]"
			dialog.popup_centered(Vector2i(530,480))
			return
		"load":
			var dialog := _window("Загрузка")
			var load_slot := Button.new()
			dialog.add_child(load_slot)
			load_slot.text = "Последнее сохранение"
			Folio.button(load_slot)
			load_slot.pressed.connect(func():
				dialog.hide()
				_choose("resume"))
			dialog.popup_centered(Vector2i(420,245))
			return
		"exit":
			get_tree().quit()
			return
	entering = true
	var travel=Travel.for_tree(get_tree())
	var next_id:=Entry.saved_chapter(save_path) if action=="resume" else ("ch01" if action=="network" else "ch00")
	travel.request(next_id,true,_enter_loaded.bind(action,travel),_cancel_entry)

func _enter_loaded(action:String,travel)->void:
	get_tree().root.set_meta("campaign_entry",action)
	var next:=ResourceLoader.load(CAMPAIGN) as PackedScene
	get_tree().root.set_meta("campaign_slot_path",save_path)
	var error:=get_tree().change_scene_to_packed(next) if next else ERR_CANT_OPEN
	if error!=OK:
		get_tree().root.remove_meta("campaign_slot_path")
		get_tree().root.remove_meta("campaign_entry")
		travel.failed(error_string(error))

func _cancel_entry()->void:
	entering=false
	menu.show()
	menu.get_node("New").grab_focus()
