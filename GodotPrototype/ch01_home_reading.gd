extends Node
## Native Bag End photographs and the private reading UI. Only bookmarks travel over ENet.
const LanguageSettings := preload("res://campaign/interface/language_settings.gd")
const Folio=preload("res://campaign/interface/folio.gd")
const Spread=preload("res://campaign/interface/home_folio.gd")
const FAMILY:="CA3DDD11_C437D400"
const PARENTS:="CA3DDD11_C43A9400"
const BOOK:="bagend_read"
# The single red volume lies flat on the upholstered bench under the parents’ portrait. Three bookshelves in the same native mesh offer another copy.
const SEAT_BOOK:=Vector3(-53,-1670,-152)
const SHELVES:=[Vector3(-613,-1595,-190),Vector3(-154,-1595,-639),Vector3(-130,-1625,451),SEAT_BOOK]
# Centres of the six textured picture faces on the 'misc3' surface, in source units.
const PHOTOS:={
	"Parents_Pic":[Vector3(-99,-1601,-162),Vector3(.49,0,-.87),1.55],
	"Portrait_Belba":[Vector3(-653,-1603,-605),Vector3(.40,0,.92),1.0],
	"Portrait_Bingo":[Vector3(-742,-1603,-544),Vector3(.68,0,.73),1.0],
	"Portrait_Falco":[Vector3(-701,-1603,-577),Vector3(.57,0,.82),1.0],
	"Portrait_Laura":[Vector3(-678,-1575,-593),Vector3(.57,0,.82),.86],
	"Portrait_Linda":[Vector3(-722,-1575,-561),Vector3(.57,0,.82),.86]
}
var game
var journal_view:=Spread.new()
var desk_view:=Spread.new()
var book_button:Button
var letter_button:Button
var portrait:=Window.new()
var portrait_camera:=Camera3D.new()
var preview:=SubViewport.new()
var caption:=Label.new()
var narration:=AudioStreamPlayer.new()
var film:=""
var elapsed:=0.
var duration:=0.
var _from_world:=false

func setup(chapter)->void:
	game=chapter
	name="HomeReading"
	game.add_child(self)
	add_to_group("spoken_language_observers")
	var book:AcceptDialog=game.hud.journal
	game.hud.add_child(desk_view)
	book.add_child(journal_view)
	journal_view.ok_button_text="К дневнику"
	for view in [desk_view,journal_view]:
		view.bookmarked.connect(_bookmark)
	book_button=book.add_button("Домашняя книга",true,"home_book")
	letter_button=book.add_button("Почтовое письмо",true,"post_letter")
	for button in [book_button,letter_button]:Folio.button(button,17)
	letter_button.hide()
	game.hud.field_album.opener.visibility_changed.connect(func():sync_journal(game.hud.field_album.opener.visible))
	book.custom_action.connect(func(action):
		if action==&"home_book" and book_button.visible:journal_view.open(bookmark(),-1)
		if action==&"post_letter" and letter_button.visible:journal_view.open(0,game.post.letter))
	book.visibility_changed.connect(func():if not book.visible:journal_view.hide())
	desk_view.visibility_changed.connect(_closed)
	_setup_portrait()

func _setup_portrait()->void:
	portrait.title="Семейные портреты"
	portrait.borderless=true
	portrait.unresizable=true
	portrait.hide()
	game.hud.add_child(portrait)
	Folio.make_modal(portrait)
	var frame:=TextureRect.new()
	portrait.add_child(frame)
	frame.texture=Folio.FRAME
	frame.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.stretch_mode=TextureRect.STRETCH_SCALE
	var heading:=Label.new()
	portrait.add_child(heading)
	heading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	heading.anchor_top=.039;heading.anchor_bottom=.115
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	heading.text="Семейные портреты"
	heading.add_theme_font_override("font",Folio.FACE)
	heading.add_theme_color_override("font_color",Color("#f4ce81"))
	heading.add_theme_font_size_override("font_size",22)
	heading.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var canvas:=SubViewportContainer.new()
	portrait.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.anchor_left=.064;canvas.anchor_right=.936;canvas.anchor_top=.152;canvas.anchor_bottom=.747
	canvas.stretch=true
	canvas.add_child(preview)
	preview.world_3d=game.get_world_3d()
	preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
	preview.add_child(portrait_camera)
	portrait_camera.near=.03
	portrait_camera.fov=40.
	portrait_camera.make_current()
	var strip:=PanelContainer.new()
	portrait.add_child(strip)
	strip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	strip.anchor_left=.064;strip.anchor_right=.936;strip.anchor_top=.752;strip.anchor_bottom=.933
	var backing:=StyleBoxFlat.new()
	backing.bg_color=Color("#201d19dc")
	backing.border_color=Color("#a58c57")
	backing.border_width_top=1
	backing.content_margin_left=15;backing.content_margin_right=15
	strip.add_theme_stylebox_override("panel",backing)
	var actions:=HBoxContainer.new()
	strip.add_child(actions)
	actions.add_theme_constant_override("separation",14)
	actions.add_child(caption)
	caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	caption.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_override("font",Folio.FACE)
	caption.add_theme_font_size_override("font_size",23)
	caption.add_theme_color_override("font_color",Color("#f4e6c7"))
	var back:=Button.new()
	actions.add_child(back)
	back.text="Вернуться"
	Folio.button(back,17)
	back.pressed.connect(portrait.hide)
	portrait.close_requested.connect(portrait.hide)
	portrait.window_input.connect(func(e):
		if (e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ESCAPE,KEY_E,KEY_ENTER,KEY_SPACE]) or (e is InputEventJoypadButton and e.pressed and e.button_index in [JOY_BUTTON_A,JOY_BUTTON_B]):
			portrait.set_input_as_handled()
			portrait.hide())
	portrait.visibility_changed.connect(func():
		if not portrait.visible:
			film=""
			narration.stop()
			preview.render_target_update_mode=SubViewport.UPDATE_DISABLED
			_closed())
	add_child(narration)

func role_for(id:int)->String:
	var companion:String=game.players[id].companion
	return "bilbo" if companion.is_empty() else companion

func bookmark()->int:
	var id:int=multiplayer.get_unique_id()
	if not game.players.has(id):return 0
	return int(game.quests._flags.get("bookmarks",{}).get(role_for(id),0))

func _bookmark(page:int)->void:
	if multiplayer.is_server():save_bookmark(1,page)
	else:bookmark_request.rpc_id(1,page)

@rpc("any_peer","reliable")
func bookmark_request(page:int)->void:
	if multiplayer.is_server():save_bookmark(multiplayer.get_remote_sender_id(),page)

func save_bookmark(id:int,page:int)->void:
	if not game.players.has(id) or not (game.zones.get(id) in [game.INDOORS,game.OUTDOORS]) or page<0 or page>=Spread.LEAVES.size():return
	var marks:Dictionary=game.quests._flags.get("bookmarks",{})
	if marks.get(role_for(id),0)==page:return
	marks[role_for(id)]=page
	game.quests._flags["bookmarks"]=marks
	game._share_story()

func envelope()->String:
	if game.post.carrier.is_empty() or not game.post._active():return ""
	return Spread.MESSAGES[game.post.letter][0]

func sync_journal(is_shire:bool)->void:
	book_button.visible=is_shire
	var carries_letter:=is_shire and not envelope().is_empty()
	letter_button.visible=carries_letter
	if journal_view.visible and (not is_shire or (journal_view.letter>=0 and (not carries_letter or journal_view.letter!=game.post.letter))):
		journal_view.hide()

func book_distance(at:Vector3,limit:float)->float:
	var best:=INF
	for source:Vector3 in SHELVES:
		var surface:Vector3=game.ROOM_OFFSET+source*.017
		var offset:=at-surface
		var flat:=Vector2(offset.x,offset.z).length()
		var reach:=.90 if source==SEAT_BOOK else 1.55
		if flat >= minf(limit,reach) or absf(offset.y)>2.3:continue
		var eye:=at+Vector3.UP*1.0
		var excluded:Array[RID]=[]
		for member in game.players.values():excluded.append(member.get_rid())
		var query:=PhysicsRayQueryParameters3D.create(eye,surface,1,excluded)
		var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty() or hit.position.distance_to(surface)<.43:best=minf(best,flat)
	return best

func examine(id:int,target:String)->void:
	var result:Dictionary={}
	if target==BOOK:result["open_home_book"]=true
	else:
		var choices:Array=game.outdoor_targets[target].cinema_options
		var cursors:Dictionary=game.quests._flags.get("portrait_visits",{})
		var key:=role_for(id)+"/"+target
		var index:int=int(cursors.get(key,game.quests._flags.get(target,0)))%choices.size()
		cursors[key]=(index+1)%choices.size()
		game.quests._flags["portrait_visits"]=cursors
		result["photo"]=choices[index]
	game._deliver(id,result)
	game._share_story()

func present(result:Dictionary)->void:
	var id:int=multiplayer.get_unique_id()
	var player=game.players.get(id)
	if not player or player.menu_open or game.zones.get(id)!=game.INDOORS:return
	_from_world=true
	player.menu_open=true
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	if result.has("open_home_book"):
		desk_view.open(bookmark())
		return
	film=result.photo
	var cue:Dictionary=game.quests._cinema(film)
	elapsed=0.
	_portrait_line(str(cue.voices[0]),true)
	preview.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	portrait.popup_centered_clamped(Vector2i(900,540),.94)
	_shot()

func _portrait_line(voice:String, start:bool) -> void:
	var body:=LanguageSettings.subtitle(str(game.subtitles.get(voice,"")),voice)
	caption.text=LanguageSettings.speaker("Бильбо")+": "+body if not body.is_empty() else ""
	var path:=LanguageSettings.voice_path("res://ch01_voice/"+voice+".ogg")
	if not start and narration.stream and narration.stream.resource_path==path:return
	narration.stream=load(path)
	duration=narration.stream.get_length()+.7
	if game.local_audio and elapsed<narration.stream.get_length():narration.play(elapsed)

func refresh_spoken_language() -> void:
	if film.is_empty() or not portrait.visible:return
	var cue:Dictionary=game.quests._cinema(film)
	_portrait_line(str(cue.voices[0]),false)

func _process(delta:float)->void:
	if not _from_world:return
	var id:int=multiplayer.get_unique_id()
	if not game.players.has(id) or game.zones.get(id)!=game.INDOORS or game._intro_active or game._conversation_active or game.load_in_progress:
		desk_view.hide()
		portrait.hide()
		return
	if not portrait.visible:return
	elapsed+=delta
	if elapsed>=duration:portrait.hide()
	else:_shot()

func _shot()->void:
	var picture:Array=PHOTOS[film]
	var center:Vector3=game.ROOM_OFFSET+picture[0]*.017
	var scale_:float=.76 if film=="Parents_Pic" else .93
	var distance:float=picture[2]*lerpf(scale_+.09,scale_,smoothstep(0.,1.25,elapsed))
	portrait_camera.position=center+Vector3(picture[1]).normalized()*distance
	portrait_camera.look_at(center,Vector3.UP)

func _closed()->void:
	if not _from_world or desk_view.visible or portrait.visible:return
	_from_world=false
	var p=game.players.get(multiplayer.get_unique_id())
	if not p:return
	var hud=game.hud
	if hud.journal.visible or hud.journal_lesson.visible or hud.lobby.visible or (hud.pause_menu and hud.pause_menu.visible) or (hud.chapter_menu and hud.chapter_menu.visible):return
	game._close_menu()


