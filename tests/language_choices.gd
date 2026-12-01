extends SceneTree

const Languages := preload("res://campaign/interface/language_settings.gd")
const Folio := preload("res://campaign/interface/folio.gd")
const VOICE := "res://ch01_voice/GANDALF_01_01.ogg"
var failed := false

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, action: String) -> void:
	print("LANG ", ok, " ", action)
	if not ok:
		failed = true

func open_settings(menu) -> void:
	menu.menu.get_node("Settings").pressed.emit()
	var button: Button = menu.find_child("Languages", true, false)
	check(button != null, "Language choices are reachable from Settings")
	if button:
		button.pressed.emit()

func run() -> void:
	var mode := OS.get_cmdline_user_args()[0]
	if mode == "legacy":
		Folio.save_preference("display", "subtitles", false)
		Folio.save_preference("audio", "volume", 42)
	change_scene_to_file("res://campaign/front_end.tscn")
	await scene_changed
	var front = current_scene
	if mode == "reload":
		check(front.language_page == null and front.menu.visible, "Confirmed profile starts at title menu")
		check(Languages.voice_language() == "en" and Languages.subtitle_language() == "ru", "Independent selection survives a new process")
		open_settings(front)
	else:
		check(front.language_page != null and not front.menu.visible, "Show first-run choices before gameplay")
	if not is_instance_valid(front.language_page):
		quit(1)
		return
	var page: Control = front.language_page
	if mode == "legacy":
		check(page.get_node("Subtitles/off").button_pressed, "Old subtitles-off preference is preselected")
	if mode == "reload":
		page.get_node("Subtitles/off").button_pressed = true
		page.find_child("Back", true, false).pressed.emit()
		check(Languages.subtitle_language() == "ru", "Back leaves the saved preference intact")
		await process_frame
		var dialog: AcceptDialog = front.find_children("*", "AcceptDialog", true, false).back()
		dialog.find_child("Languages", true, false).pressed.emit()
		page = front.language_page
	else:
		check(Languages.needs_selection(), "Viewing choices alone is not confirmation")
		check(not front.wants_motion and not front.desk_film.is_playing() and front.desk_film.stream == null, "Movie is held until the first selection is confirmed")
	if mode == "fresh":
		page.get_node("Voice/ru").button_pressed = true
		check(page.get_node("Voice/ru").text == "Русский" and page.get_node("Voice/ru/Selected").visible, "Selected Russian voice uses an underline and plain text")
		page.get_node("Voice/en").button_pressed = true
		check(page.get_node("Voice/en/Selected").visible and not page.get_node("Voice/ru/Selected").visible, "Underline follows the selected voice")
		page.get_node("Subtitles/ru").button_pressed = true
	elif mode == "reload":
		page.get_node("Voice/ru").button_pressed = true
		page.get_node("Subtitles/en").button_pressed = true
	page.find_child("Apply", true, false).pressed.emit()
	check(not Languages.needs_selection(), "Selection was saved")
	if mode != "reload":
		check(front.wants_motion, "Menu movie is enabled after confirmation")
	if mode == "fresh":
		check(Languages.voice_path(VOICE).begins_with(Languages.ENGLISH_ROOT), "English voice resolves to the English recording")
		check(Languages.speaker("Гэндальф") == "Гэндальф", "Russian captions keep the Russian speaker")
	elif mode == "reload":
		check(Languages.voice_path(VOICE) == VOICE, "Russian voice resolves to the original port recording")
		var english := Languages.subtitle("", "gandalf_01_01")
		check(english.length() > 5 and english != Languages.subtitle("", "missing-id"), "English captions come from the dialogue ID")
		check(Languages.speaker("Гэндальф") == "Gandalf", "Speaker names follow the subtitle language")
	else:
		check(not Languages.subtitles_enabled() and Languages.subtitle("dialogue", "GANDALF_01_01").is_empty() and Languages.speaker("Гэндальф").is_empty(), "Off hides lines and speakers")
		check(Languages.voice_language() == "ru" and Folio.preferences().get_value("audio", "volume") == 42, "Legacy voice and volume preserved")
	if front.wants_motion:
		var deadline := Time.get_ticks_msec() + 5000
		while not front.desk_film.is_playing() and Time.get_ticks_msec() < deadline:
			await process_frame
		check(front.desk_film.is_playing(), "Title movie plays after confirmation")
	print("LANG RESULT ", mode, " ", not failed)
	quit(1 if failed else 0)
