extends CanvasLayer

const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const Folio := preload("res://campaign/interface/folio.gd")
const JOURNAL_SIZE := Vector2i(860,500)
const QUEST_ITEM_NAMES := {
	"HAMMER": "Молоток", "NAILS": "Гвозди", "SEWING NEEDLE": "Иголка",
	"WHEAT_SACK": "Мешок пшеницы", "WHEAT": "Пшеница", "FLOUR": "Мука",
	"QUILT": "Колбаски", "TEA_CAKES": "Кексы", "SUGAR": "Сахар", "SPICE": "Специи",
	"APPLE": "Яблоко", "BERRY": "Гроздь ягод", "EGG": "Яйцо"
}
var enemy_vitals := preload("res://campaign/interface/enemy_vitals.gd").new()
var speaker: Label
var meters := preload("res://campaign/interface/native_meters.gd").new()
var subtitles_enabled := LanguageSettings.subtitles_enabled()
var _source_line := ""
var _source_cue := ""
var journal_heading: Label
var summary_scroll := ScrollContainer.new()
var journal_summary: Label
var pause_menu: AcceptDialog
signal return_to_title
signal save_requested
signal load_requested
signal host_requested
signal join_requested(address: String)
signal leave_requested
signal closed

var panel: PanelContainer
var skip_text:Label
var skip_key:Label
var _cinematic:=false
var skip: HBoxContainer
var place: Label
var objective: Label
var hint: Label
var dialogue: PanelContainer
var speech: Label
var lobby: AcceptDialog
var address: LineEdit
var field_album:=preload("res://campaign/interface/field_album.gd").new()
var journal: AcceptDialog
var journal_lesson:=AcceptDialog.new()
var entries: RichTextLabel
var lobby_status: Label
var chapter_menu: AcceptDialog
signal chapter_selected(id: String)

func _ready() -> void:
	add_to_group("spoken_language_observers")
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(meters)
	meters.add_child(enemy_vitals)
	meters.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	meters.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The original displays objectives in the journal. Action notices leave room for the corner meters.
	panel = PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	panel.anchor_left = .16
	panel.anchor_right = .84
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_top = -66
	panel.offset_bottom = -24
	panel.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	place = _label(self,18)
	place.hide()
	objective = _label(self,18)
	objective.hide()
	hint = _label(panel,24)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue = PanelContainer.new()
	add_child(dialogue)
	dialogue.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	dialogue.anchor_left = .07
	dialogue.anchor_right = .93
	dialogue.offset_top = -110
	dialogue.offset_bottom = -28
	dialogue.grow_vertical = Control.GROW_DIRECTION_BEGIN
	dialogue.add_theme_stylebox_override("panel",StyleBoxEmpty.new())
	speech = _label(dialogue,27)
	speech.size_flags_vertical = Control.SIZE_EXPAND_FILL
	speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speech.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue.hide()
	speaker = Folio.speaker_label(self)
	speaker.hide()
	dialogue.visibility_changed.connect(func(): speaker.visible = dialogue.visible and not speaker.text.is_empty())
	skip = HBoxContainer.new()
	add_child(skip)
	skip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	skip.offset_top = 8
	skip.alignment = BoxContainer.ALIGNMENT_CENTER
	skip_key=_label(skip,16)
	skip_key.text="Enter"
	skip_key.modulate=Color(.42,1.2,.47)
	skip_text=_label(skip,16)
	skip_text.text="— пропустить"
	skip.hide()
	lobby = AcceptDialog.new()
	lobby.title = "Совместная игра по сети"
	lobby.ok_button_text = "Закрыть"
	add_child(lobby)
	var settings := VBoxContainer.new()
	lobby.add_child(settings)
	lobby_status = _label(settings, 16)
	lobby_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	lobby_status.text = "До четырёх игроков · UDP 40100"
	_label(settings, 15).text = "Нажмите колесо мыши в игре, чтобы позвать отряд к себе."
	var host := Button.new()
	host.text = "Открыть текущую игру для друзей"
	settings.add_child(host)
	host.pressed.connect(func(): lobby.hide(); host_requested.emit())
	address = LineEdit.new()
	address.placeholder_text = "IP-адрес компьютера ведущего"
	address.text = "127.0.0.1"
	settings.add_child(address)
	var join := Button.new()
	join.text = "Подключиться"
	settings.add_child(join)
	join.pressed.connect(_join)
	address.text_submitted.connect(func(_s): _join())
	var leave := Button.new()
	leave.text = "Завершить сетевой сеанс"
	settings.add_child(leave)
	leave.pressed.connect(func(): lobby.hide(); leave_requested.emit())
	for button in [host,join,leave]: Folio.button(button,18)
	journal = AcceptDialog.new()
	journal.title = "Дневник Бильбо"
	journal.ok_button_text = "Закрыть"
	add_child(journal)
	var pages := Control.new()
	journal.add_child(pages)
	pages.custom_minimum_size = Vector2(790,404)
	var paper := Folio.texture(pages,preload("res://campaign/interface/bookbckground.webp"))
	paper.stretch_mode = TextureRect.STRETCH_SCALE
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var left_page := VBoxContainer.new()
	pages.add_child(left_page)
	left_page.anchor_right = 0.46
	left_page.anchor_bottom = 0.84
	left_page.offset_left = 75
	left_page.offset_top = 52
	left_page.add_theme_constant_override("separation",20)
	journal_heading = _ink_label(left_page,32)
	summary_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	summary_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_page.add_child(summary_scroll)
	journal_summary = _ink_label(summary_scroll,23)
	journal_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	journal_summary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	entries = RichTextLabel.new()
	pages.add_child(entries)
	entries.anchor_left = 0.53
	entries.anchor_right = 0.95
	entries.anchor_bottom = 0.90
	entries.offset_top = 45
	entries.offset_right = -12
	entries.add_theme_font_override("normal_font",Folio.serif())
	entries.add_theme_font_size_override("normal_font_size",22)
	entries.add_theme_color_override("default_color",Folio.INK)
	for book_window in [journal,lobby]: _style_window(book_window)
	journal_lesson.title="Подсказка"
	journal_lesson.ok_button_text="Продолжить"
	add_child(journal_lesson)
	_style_window(journal_lesson)
	var prompt:=_label(journal_lesson,22)
	prompt.custom_minimum_size=Vector2(360,128)
	prompt.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	prompt.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	prompt.text="Нажмите Q, чтобы открыть\nсписок заданий. В нём указано,\nчто делать дальше."
	field_album.bind(journal)
	for window in [lobby, journal, journal_lesson]:
		window.visibility_changed.connect(func(): if not window.visible: closed.emit())

func show_skip_ballot(b:Dictionary) -> void:
	var mine:bool=b.get("mine",false)
	skip_key.visible=not mine
	skip_text.text="— пропустить"
	if int(b.get("total",0))>1:
		var tally:="  %d/%d"%[b.votes,b.total]
		skip_text.text=("Ваш голос за пропуск" if mine else "— голосовать за пропуск")+tally
	skip.visible=_cinematic or not b.is_empty()

func set_cinematic(active: bool) -> void:
	_cinematic=active
	if active and not meters.pickup_text.is_empty(): meters.clear_pickup()
	panel.visible = not active
	meters.visible = not active
	if active:enemy_vitals.clear()
	skip.visible = active

func _join() -> void:
	if not address.text.strip_edges().is_empty():
		lobby.hide()
		join_requested.emit(address.text.strip_edges())

func set_field_album(mask:int) -> void:
	field_album.set_progress(mask)

func ch01_totals(state:Dictionary)->Dictionary:
	return {"coins":int(state.inventory.get("SILVER",0)),"courage":int(state.inventory.get("COURAGE",0)),
		"chests":int(state.done.has("WALKING_STICK"))+int(state.flags.has("chest_SUGAR"))+int(state.flags.has("chest_SPICE")),"quests":state.done.size()}

func open_journal(rows: Array, state: Dictionary, leads := PackedStringArray(), album_mask := 0, open_book := true, letter_to := "") -> void:
	field_album.opener.show()
	if field_album.mask != album_mask: set_field_album(album_mask)
	var totals:=ch01_totals(state)
	journal_heading.text = "Незваные гости"
	var summary := "Задания  %d / 24\nСундуки  %d / 3\nСмелость  %d / 1400\nСеребряные пенни  %d / 100" % [totals.quests,totals.chests,totals.courage,totals.coins]
	var bag := PackedStringArray()
	for item in QUEST_ITEM_NAMES:
		var count := int(state.inventory.get(item, 0))
		if count > 0:
			bag.append(QUEST_ITEM_NAMES[item] + (" ×%d" % count if count > 1 else ""))
	if not letter_to.is_empty():bag.append("Почтовое письмо · "+letter_to)
	if not bag.is_empty():
		var caption := "Общая сумка" if multiplayer.multiplayer_peer is ENetMultiplayerPeer else "Сумка"
		summary += "\n\n" + caption + "\n" + "\n".join(bag)
	if not leads.is_empty():
		summary += "\n\nСлухи в Хоббитоне\n" + "\n".join(leads)
	if journal_summary.text != summary: journal_summary.text = summary
	var lines := PackedStringArray()
	for row in rows:
		var prefix := "✓ " if str(row.get("status", "")) == "completed" else "• "
		lines.append(prefix + str(row.get("title", "")) + "\n" + str(row.get("description", "")))
	var contents := "\n\n".join(lines) if not lines.is_empty() else "Поговорите с Гэндальфом в Бэг-Энде."
	if entries.text != contents:
		var scroll := entries.get_v_scroll_bar()
		var previous_position := scroll.value
		entries.text = contents
		if not open_book: scroll.set_value.call_deferred(previous_position)
	if open_book:
		summary_scroll.scroll_vertical = 0
		journal.popup_centered(JOURNAL_SIZE)

func setup_campaign() -> void:
	_build_pause_menu()
	chapter_menu=AcceptDialog.new()
	chapter_menu.title="Главы"
	chapter_menu.ok_button_text="Закрыть"
	add_child(chapter_menu)
	var choices := VBoxContainer.new()
	chapter_menu.add_child(choices)
	var titles:Dictionary=preload("res://campaign/labels.json").data.titles
	for entry in [["ch00","Пролог · "+str(titles.ch00)],["ch01","Хоббитон · "+str(titles.ch01)],["ch02",str(titles.ch02)],["ch02a",str(titles.ch02a)],["ch04",str(titles.ch04)]]:
		var button := Button.new()
		button.text=entry[1]
		Folio.button(button,19)
		choices.add_child(button)
		button.pressed.connect(func(): chapter_selected.emit(entry[0]); chapter_menu.hide())
	_style_window(chapter_menu)
	chapter_menu.visibility_changed.connect(func(): if not chapter_menu.visible: closed.emit())

func open_mission_journal(title_: String, rows: Array, objective_: String, inventory: String = "") -> void:
	field_album.hide()
	field_album.opener.hide()
	journal_heading.text = title_
	journal_summary.text = objective_ + ("\n\n" + inventory if inventory != "" else "")
	var lines := PackedStringArray()
	for item in rows:
		if item is Dictionary:
			var title_text:=str(item.get("title",""))
			var description:=str(item.get("description",""))
			var marker:="✓ " if item.get("status","")=="completed" else "• "
			lines.append(marker+title_text+("\n"+description if description!=title_text and description!="" else ""))
		else: lines.append(str(item))
	entries.text="\n\n".join(lines)
	summary_scroll.scroll_vertical = 0
	journal.popup_centered(JOURNAL_SIZE)

func _label(parent: Node, font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font",Folio.FACE)
	label.add_theme_color_override("font_color",Color.WHITE)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 3)
	parent.add_child(label)
	return label

func clear_line() -> void:
	_source_line=""
	_source_cue=""
	dialogue.hide()

func refresh_spoken_language() -> void:
	subtitles_enabled=LanguageSettings.subtitles_enabled()
	if not _source_line.is_empty() or not _source_cue.is_empty():
		show_line(_source_line,_source_cue)

func show_line(message: String, id := "") -> void:
	_source_line=message
	_source_cue=id
	var split := message.find(":")
	var named := split > 0 and split < 38 and not "\n" in message.left(split)
	speaker.visible = named and subtitles_enabled
	speaker.text = LanguageSettings.speaker(message.left(split).strip_edges()) if named else ""
	var body := message.substr(split + 1).strip_edges() if named else message
	speech.text = LanguageSettings.subtitle(body,id)
	dialogue.visible = subtitles_enabled and not speech.text.is_empty()

func set_equipment(sting: bool, equipped: bool) -> void:
	meters.equipment(sting,equipped)

func set_vitals(value: int, capacity: int, courage: int, coins: int, flasks: int, vigour:=0) -> void:
	meters.inventory(value,capacity,courage,coins,flasks,vigour)

func _ink_label(parent: Control, size_: int) -> Label:
	var label := _label(parent,size_)
	label.add_theme_font_override("font",Folio.serif())
	label.add_theme_color_override("font_color",Folio.INK)
	label.add_theme_constant_override("outline_size",0)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label

func _style_window(window: AcceptDialog) -> void:
	Folio.frame_window(window)

var _pause_controls: VBoxContainer
var _language_page: VBoxContainer
var _language_shortcut := false

func open_languages(shortcut := false) -> void:
	if is_instance_valid(_language_page):
		return
	_language_shortcut = shortcut
	_pause_controls.hide()
	pause_menu.get_ok_button().hide()
	var page := preload("res://campaign/interface/language_page.gd").new()
	_language_page = page
	pause_menu.add_child(page)
	page.applied.connect(_leave_languages)
	page.cancelled.connect(_leave_languages)
	if shortcut:
		pause_menu.popup_centered(Vector2i(550, 325))
	page.build(false, false)

func _clear_language_page() -> void:
	if is_instance_valid(_language_page):
		_language_page.hide()
		_language_page.queue_free()
		_language_page = null
	_pause_controls.show()
	pause_menu.get_ok_button().show()

func _leave_languages() -> void:
	_clear_language_page()
	if _language_shortcut:
		pause_menu.hide()
	else:
		_pause_controls.get_node("Languages").grab_focus()

func _build_pause_menu() -> void:
	pause_menu = AcceptDialog.new()
	pause_menu.title = "Меню игры"
	pause_menu.ok_button_text = "Вернуться в игру"
	add_child(pause_menu)
	_style_window(pause_menu)
	var controls := VBoxContainer.new()
	_pause_controls = controls
	pause_menu.add_child(controls)
	var languages := Button.new()
	languages.name = "Languages"
	languages.text = "Озвучка и субтитры / Languages (F10)"
	Folio.button(languages, 18)
	controls.add_child(languages)
	languages.pressed.connect(open_languages)
	get_tree().root.get_node("GameWindow").add_fullscreen_control(controls)
	var legend := _label(controls,17)
	legend.visible = false
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.text = "\n".join([
		"WASD / стрелки — бежать     V — идти     Shift / Ctrl — красться",
		"Пробел — прыгнуть     E / Enter — взаимодействовать",
		"На бегу с посохом — Shift / Ctrl + Пробел для прыжка с упором",
		"Колесо мыши / Page Up и Page Down — сменить оружие",
		"1 — посох     2 — камни     3 — Жало",
		"С камнями в руке — F для прицела, ПКМ для захвата цели",
		"ЛКМ / Alt — ударить или бросить камень",
		"Нажатие колеса — позвать отряд к себе",
		"I / Back — сумка     Q / Tab — дневник     F2 — сеть     F3 — главы"
	])
	var keys := Button.new()
	keys.text = "Управление"
	Folio.button(keys,19)
	controls.add_child(keys)
	keys.pressed.connect(func():
		legend.visible = not legend.visible
		pause_menu.popup_centered(Vector2i(690, 450) if legend.visible else Vector2i(550, 325))
	)
	controls.alignment = BoxContainer.ALIGNMENT_CENTER
	for item in [["Сохранить игру",save_requested],["Загрузить игру",load_requested],["В главное меню",return_to_title]]:
		var button := Button.new()
		button.text = item[0]
		Folio.button(button,18)
		controls.add_child(button)
		button.pressed.connect(func(): pause_menu.hide(); item[1].emit())
	pause_menu.visibility_changed.connect(func():
		if not pause_menu.visible:
			_clear_language_page()
			closed.emit())
