extends "res://player.gd"

# Character authority identifies the camera owner. Only the host integrates physics.
const PARTY_COLLISION_LAYER := 8
const COMPANIONS := {
	"dwarf": ["Балин","res://ch01_actors/party_balin.glb"],
	"gardener": ["Кили","res://campaign/ch02a_data/actors/char_kili_bind.glb"],
	"miller": ["Фили","res://campaign/ch02a_data/actors/char_fili_bind.glb"]
}
# Distance from the deformed foot vertices to the physical sole of each
# costume, measured on the pond bed and the rigid sluice planks.
const SOLE_LIFT := {"":0.092, "gardener":0.127, "miller":0.127, "dwarf":0.127}
# The native water rest cycle raises the soles by 13–16 cm relative to the wading gait.
const WATER_IDLE_SOLE_RISE := .145
var _water_visual_offset := 0.
var companion := ""
var direction := Vector2.ZERO
var running := false
var vault_ready := false
var _sneak_was_down := false
var _pole_ready_left := 0.0
const POLE_READY_WINDOW := 0.50
var traversal := preload("res://chapter_traversal.gd").new()
var sneaking := false
var climb_axis := 0.0
var climb_side := 0.0
var jump_pending := false
var last_input_ms := 0
var snapshot_position := Vector3.ZERO
var snapshot_yaw := 0.0
var sampled_speed := 0.0
var grounded := true
var menu_open := false
var _previous_eye_target := Vector3.INF
var _jump_eye_offset := 0.0
var _jump_view_pitch := 0.0
var _followed_airborne := false
var _landing_camera_time := INF
var _landing_camera_pitch := 0.0
const LANDING_CAMERA_RETURN := .20

func _ready() -> void:
	super()
	# A teammate is a solid character, but never a moving floor. Otherwise Godot
	# transfers the velocity of another player's movement/relocation on takeoff.
	collision_layer=PARTY_COLLISION_LAYER
	collision_mask |= 4 | PARTY_COLLISION_LAYER
	platform_floor_layers &= ~PARTY_COLLISION_LAYER
	floor_snap_length=0.26
	snapshot_position = global_position
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.visible = not is_multiplayer_authority()
	set_appearance("bilbo" if companion.is_empty() else companion)

func set_appearance(role:String)->void:
	companion="" if role=="bilbo" else role
	_label.text="Бильбо" if companion.is_empty() else COMPANIONS[companion][0]
	preload("res://campaign/interface/wardrobe.gd").set_body(get_node("BilboOriginalMesh"),role)

func _bilbo_asset() -> String:
	return "res://ch01_actors/bilbo.glb"

# The two original stationary takes show the eye lagging behind the feet while
# the view turns toward Bilbo. A fast dive reverses the pitch before contact.
func _camera_air_follow(delta: float) -> Vector2:
	var feet := global_position
	var previous := _previous_eye_target
	_previous_eye_target = feet
	var ballistic := traversal.mode.is_empty() or traversal.is_striking()
	var chapter := get_parent()
	if ballistic and not grounded:
		ballistic = not (chapter.on_native_ladder(peer_id) or chapter.is_on_rope(peer_id) or chapter.is_on_cliff(peer_id))
	if not previous.is_finite() or feet.distance_squared_to(previous)>4.0 or not controls_enabled or not _camera.current or not ballistic:
		_jump_eye_offset = 0.0
		_jump_view_pitch = 0.0
		_followed_airborne = false
		_landing_camera_time = INF
		return Vector2.ZERO
	if not grounded or _followed_airborne:
		_jump_eye_offset -= feet.y - previous.y
	_jump_eye_offset = clampf(_jump_eye_offset*exp(-14.0*delta),-1.1,1.1)
	var diving := traversal.mode.ends_with("_jump_strike") or traversal.mode.ends_with("_jump_strike_land")
	var target_pitch := clampf(-.215*_jump_eye_offset,-.145 if diving else -.094,.110)
	var response := 26.0 if diving and target_pitch<0.0 else 22.0
	if grounded and not _followed_airborne: target_pitch=0.0
	_jump_view_pitch = lerpf(_jump_view_pitch,target_pitch,1.0-exp(-response*delta))
	if grounded and _followed_airborne:
		# The dive can reach the floor between camera samples. Keep the held
		# landing angle consistent across input and render frame boundaries.
		if diving: _jump_view_pitch = maxf(_jump_view_pitch,-.105)
		_landing_camera_time = 0.0
		_landing_camera_pitch = _jump_view_pitch
	elif grounded and _landing_camera_time < LANDING_CAMERA_RETURN:
		# At touchdown the original camera holds its downward angle briefly
		# and returns to the normal orbit within six recorded 30 Hz frames.
		_landing_camera_time = minf(_landing_camera_time+delta,LANDING_CAMERA_RETURN)
		var t := _landing_camera_time/LANDING_CAMERA_RETURN
		_jump_view_pitch = _landing_camera_pitch*(1.0-t*t)
	_followed_airborne = not grounded
	return Vector2(_jump_eye_offset,_jump_view_pitch)

func _camera_horizontal_speed() -> float:
	return sampled_speed

func _bilbo_scale() -> float:
	return 1.0

func _stick_motion(stick: Vector2, scaled_gait: bool) -> Vector2:
	var amount := stick.length()
	if amount < 0.325: return Vector2.ZERO
	if not scaled_gait: return stick
	# The PC controller changes gait at a threshold. Each gait has its own
	# stride and speed curve, including the slow first step outside the dead zone.
	var speed := 0.25 + 1.95 * amount
	if amount >= 0.815:
		speed = lerpf(3.946, traversal.ARMED_RUN_SPEED, (amount - 0.85) / 0.15)
	return stick.normalized() * (speed / traversal.ARMED_RUN_SPEED)

func read_controls() -> void:
	if menu_open or not controls_enabled or get_parent().ranged.aiming and is_multiplayer_authority() or get_parent().golf.controls_locked(peer_id) or get_parent().pebbles.controls_locked(peer_id):
		direction = Vector2.ZERO
		running = false
		vault_ready = false
		sneaking = false
		_sneak_was_down = Input.is_action_pressed("sneak")
		_pole_ready_left = 0.0
		climb_axis = 0.0
		jump_pending = false
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var stick := Input.get_vector("stick_left", "stick_right", "stick_up", "stick_down", 0.0) if input.is_zero_approx() else Vector2.ZERO
	if not stick.is_zero_approx(): input = _stick_motion(stick, false)
	climb_axis = input.y
	var modifier := Input.is_action_pressed("sneak")
	var selected: bool = get_parent().staff_is_selected(peer_id)
	if modifier and not _sneak_was_down and selected and grounded and sampled_speed > 2.65 and input.length_squared() > 0.24:
		_pole_ready_left = POLE_READY_WINDOW
	elif modifier:
		_pole_ready_left = maxf(0.0, _pole_ready_left - get_physics_process_delta_time())
	else:
		_pole_ready_left = 0.0
	_sneak_was_down = modifier
	vault_ready = selected and (_pole_ready_left > 0.0 or Input.is_action_pressed("vault_ready"))
	sneaking = modifier and not vault_ready
	running = not sneaking and (Input.is_action_pressed("sprint") or not Input.is_action_pressed("walk"))
	if not stick.is_zero_approx(): input = _stick_motion(stick, running and not vault_ready and not traversal.wet and traversal.mode.is_empty())
	if get_parent().quests.carrier()==peer_id:
		input=Vector2(0,minf(input.y,0))
	var world_dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, _camera_yaw)
	direction = Vector2(world_dir.x, world_dir.z)
	jump_pending = jump_pending or Input.is_action_just_pressed("jump")

func accept_input(move: Vector2, run: bool, jump: bool, sneak := false, climb := 0.0, ready_staff := false) -> void:
	direction = move.limit_length(1) if move.is_finite() else Vector2.ZERO
	sneaking = sneak
	vault_ready = ready_staff and not sneak
	climb_axis = clampf(climb,-1,1) if is_finite(climb) else 0.0
	running = run and not sneak
	jump_pending = jump_pending or jump
	last_input_ms = Time.get_ticks_msec()

func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		read_controls()
	if multiplayer.is_server():
		if not is_multiplayer_authority() and Time.get_ticks_msec() - last_input_ms > 450:
			direction = Vector2.ZERO
			climb_axis = 0.0
			jump_pending = false
		climb_side=0.0
		if controls_enabled and get_parent().advance_climb(peer_id,self,delta):
			_place_feet(false)
			if is_multiplayer_authority():
				_sync_camera_pivot()
				_update_camera_distance(delta)
				_resolve_camera_collision(delta)
			return
		if controls_enabled:
			traversal.advance(self,delta,get_parent().staff_is_selected(peer_id),get_parent().water_for(peer_id,global_position))
		else:
			jump_pending = false
			sampled_speed = 0.0
			grounded = true
	else:
		if traversal.timeline_clip(): traversal.elapsed+=delta
		if is_multiplayer_authority():
			_send_clock += delta
			if _send_clock >= 0.033 or jump_pending:
				get_parent().send_controls(direction, running, jump_pending, sneaking, climb_axis, vault_ready)
				_send_clock = 0.0
				jump_pending = false
		global_position = global_position.lerp(snapshot_position, 1.0 - exp(-22.0 * delta))
		rotation.y = lerp_angle(rotation.y, snapshot_yaw, 1.0 - exp(-18.0 * delta))
	var chapter = get_parent().get("chapter_id")
	var standing := controls_enabled and grounded
	var wading:bool = standing and traversal.mode=="water_wade" and chapter in [null,"ch01"]
	var sluice := false
	if standing and chapter == "ch02":
		var stage = get_parent().get("mission")
		sluice = stage != null and stage.has_method("standing_on_sluice") and stage.standing_on_sluice(self)
	_place_feet(wading,sluice)
	if is_multiplayer_authority():
		_sync_camera_pivot()
		_update_camera_distance(delta)
		_resolve_camera_collision(delta)

func _place_feet(wading:bool,sluice:=false) -> void:
	var offset:=0.
	if wading or sluice:
		offset=SOLE_LIFT.get(companion,SOLE_LIFT[""])
		var motion=get_parent().actor_motion.get(peer_id)
		if wading and motion and motion.active_clip.begins_with("idle_water"):
			offset-=WATER_IDLE_SOLE_RISE
		offset=move_toward(_water_visual_offset,offset,(WATER_IDLE_SOLE_RISE/.12)*get_physics_process_delta_time())
	if is_equal_approx(offset,_water_visual_offset):return
	var skin:Node3D=get_node("BilboOriginalMesh")
	skin.position.y+=offset-_water_visual_offset
	_water_visual_offset=offset

func receive_pose(pos: Vector3, yaw: float, speed: float, on_ground: bool) -> void:
	grounded = on_ground
	if pos.distance_squared_to(global_position) > 36.0:
		global_position = pos
	snapshot_position = pos
	snapshot_yaw = yaw
	sampled_speed = speed

func _unhandled_input(event: InputEvent) -> void:
	if is_multiplayer_authority() and get_parent().ranged.aiming and not menu_open and event is InputEventMouseMotion:
		_camera_yaw=wrapf(_camera_yaw-event.relative.x*.003,-PI,PI)
		_camera_pitch=clampf(_camera_pitch-event.relative.y*.0025,-1.25,1.25)
		return
	if not menu_open:
		super(event)

# Legacy prototype's peer-owned transform route is disabled on chapter players.
@rpc("any_peer", "unreliable_ordered")
func sync_state(_pos: Vector3, _yaw: float) -> void:
	pass


