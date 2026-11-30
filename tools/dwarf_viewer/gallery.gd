extends HBoxContainer

const MODELS := {
	"Балин": "res://models/ch01_actors/party_balin.glb",
	"Кили": "res://models/campaign/ch02a_data/actors/char_kili_bind.glb",
	"Фили": "res://models/campaign/ch02a_data/actors/char_fili_bind.glb"
}

func _ready() -> void:
	for actor_name: String in MODELS:
		add_actor(actor_name, MODELS[actor_name])

func add_actor(actor_name: String, path: String) -> void:
	var panel := VBoxContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(panel)

	var view := SubViewportContainer.new()
	view.stretch = true
	view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(view)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.msaa_3d = Viewport.MSAA_2X
	view.add_child(viewport)
	setup_camera(viewport)

	var title := Label.new()
	title.text = actor_name
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	panel.add_child(title)
	if not ResourceLoader.exists(path):
		title.text += "\nНужен локальный импорт модели"
		title.tooltip_text = path
		return

	var actor := (load(path) as PackedScene).instantiate() as Node3D
	viewport.add_child(actor)
	var player := actor.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var clips := player.get_animation_list()
	var picker := OptionButton.new()
	picker.alignment = HORIZONTAL_ALIGNMENT_CENTER
	panel.add_child(picker)
	for clip in clips:
		picker.add_item(clip)
	var initial := clips.find("StandIdle3")
	picker.select(maxi(initial, 0))
	player.play(picker.get_item_text(picker.selected))
	picker.item_selected.connect(func(index: int): player.play(picker.get_item_text(index)))
	player.animation_finished.connect(func(clip: StringName): player.play(clip))
	view.tooltip_text = "Удерживайте левую кнопку мыши и поверните модель"
	view.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			actor.rotation.y += event.relative.x * 0.012
	)

func setup_camera(viewport: SubViewport) -> void:
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 2.85
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#404a47")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#f1e6d3")
	environment.ambient_light_energy = 0.9
	camera.environment = environment
	viewport.add_child(camera)
	camera.position = Vector3(-0.65, 1.48, -4.5)
	camera.look_at(Vector3(0, 1.06, 0))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 155, 0)
	light.light_energy = 1.25
	viewport.add_child(light)
