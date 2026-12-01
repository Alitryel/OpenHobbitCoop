extends VBoxContainer

signal applied
signal cancelled

const Folio := preload("res://campaign/interface/folio.gd")
const Languages := preload("res://campaign/interface/language_settings.gd")
const NAMES := {"ru": "Русский", "en": "English", "off": "Выкл. / Off"}

var _groups: Dictionary
var _error: Label
var _continue: Button

func build(first_run: bool, show_title := true) -> void:
	name = "LanguagePage"
	add_theme_constant_override("separation", 3)
	if show_title:
		var title := Folio.texture(self, preload("res://campaign/interface/title_rus.webp"))
		title.custom_minimum_size = Vector2(415,141)
		title.stretch_mode = TextureRect.STRETCH_SCALE
	_row("Voice", "Озвучка / Voice", ["ru", "en"], Languages.voice_language())
	_row("Subtitles", "Субтитры / Subtitles", ["ru", "en", "off"], Languages.subtitle_language())
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(actions)
	if not first_run:
		var back := _button("Назад / Back", actions)
		back.name = "Back"
		back.pressed.connect(func(): cancelled.emit())
	_continue = _button("Продолжить / Continue" if first_run else "Готово / Done", actions)
	_continue.name = "Apply"
	_continue.pressed.connect(_apply)
	_error = Label.new()
	_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error.add_theme_font_override("font", Folio.FACE)
	_error.hide()
	add_child(_error)
	_continue.grab_focus()

func _button(caption: String, parent: Control) -> Button:
	var button := Button.new()
	button.text = caption
	Folio.button(button, 19)
	var focus_line := StyleBoxFlat.new()
	focus_line.draw_center = false
	focus_line.set_border_width_all(1)
	focus_line.border_color = Color("#dcb26e99")
	button.add_theme_stylebox_override("focus", focus_line)
	button.custom_minimum_size.y = 25
	parent.add_child(button)
	return button

func _row(key: String, caption: String, codes: Array, selected: String) -> void:
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Folio.FACE)
	label.add_theme_font_size_override("font_size", 22)
	add_child(label)
	var row := HBoxContainer.new()
	row.name = key
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	var group := ButtonGroup.new()
	_groups[key] = group
	for code: String in codes:
		var option := _button(NAMES[code], row)
		option.name = code
		option.set_meta("language_code", code)
		option.accessibility_name = caption + " — " + NAMES[code]
		option.custom_minimum_size.x = 114
		option.toggle_mode = true
		option.button_group = group
		var underline := ColorRect.new()
		underline.name = "Selected"
		underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		underline.color = Color("#f1c778")
		option.add_child(underline)
		underline.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		underline.anchor_left = 0.22
		underline.anchor_right = 0.78
		underline.offset_top = -2
		underline.hide()
		option.toggled.connect(underline.set_visible)
		option.button_pressed = code == selected

func _apply() -> void:
	var voice: Button = _groups["Voice"].get_pressed_button()
	var subs: Button = _groups["Subtitles"].get_pressed_button()
	if Languages.choose(voice.get_meta("language_code"), subs.get_meta("language_code")) == OK:
		applied.emit()
	else:
		_error.text = "Не удалось сохранить / Could not save"
		_error.show()
