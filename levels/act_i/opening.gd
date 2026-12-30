extends Node3D
## Act I timing and marks. The stage presents these decisions; the runner owns
## movement while the player is outside and after the doorway handoff.

## Small pictures identify nearby actions on both mouse and touch.
class InteractionButton extends Button:
	var kind: StringName = &""
	var shortcut_key := KEY_NONE
	var can_activate: Callable

	func _unused_pad_button() -> int:
		# Context actions must never take over an already mapped game action.
		for button: JoyButton in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var probe := InputEventJoypadButton.new()
			probe.button_index = button
			probe.pressed = true
			var used := false
			for action: StringName in InputMap.get_actions():
				if not str(action).begins_with("ui_") and probe.is_action_pressed(action):
					used = true
					break
			if not used:
				return button
		return -1

	func _alternate_key() -> Key:
		for code: Key in [KEY_Q, KEY_F, KEY_G]:
			var probe := InputEventKey.new()
			probe.keycode = code
			probe.physical_keycode = code
			probe.pressed = true
			var used := false
			for action: StringName in InputMap.get_actions():
				if not str(action).begins_with("ui_") and probe.is_action_pressed(action):
					used = true
					break
			if not used:
				return code
		return KEY_NONE

	func _primary_hint(pad: bool) -> String:
		for binding: InputEvent in InputMap.action_get_events("pick_up"):
			if pad and binding is InputEventJoypadButton:
				match binding.button_index:
					JOY_BUTTON_A: return "A"
					JOY_BUTTON_B: return "B"
					JOY_BUTTON_X: return "X"
					JOY_BUTTON_Y: return "Y"
					JOY_BUTTON_LEFT_SHOULDER: return "L1"
					JOY_BUTTON_RIGHT_SHOULDER: return "R1"
					_: return "Pad"
			elif not pad and binding is InputEventKey:
				var code: Key = binding.keycode if binding.keycode != KEY_NONE else binding.physical_keycode
				return OS.get_keycode_string(code)
		return "Pad" if pad else "Enter"

	func _input(event: InputEvent) -> void:
		if not is_visible_in_tree() or disabled:
			return
		if can_activate.is_valid() and not can_activate.call():
			return
		var hit := false
		if event is InputEventScreenTouch and event.pressed and not event.canceled:
			var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
			hit = Rect2(Vector2.ZERO, size).has_point(local)
		elif shortcut_key == KEY_E:
			# The configured action works on keyboard and gamepad, including remaps.
			hit = event.is_action_pressed("pick_up") or (event is InputEventKey
				and event.pressed and not event.echo and event.keycode == KEY_ENTER)
		elif shortcut_key == KEY_Q:
			if event is InputEventKey and event.pressed and not event.echo:
				hit = event.keycode == _alternate_key() and not event.is_action_pressed("pick_up")
			elif event is InputEventJoypadButton and event.pressed:
				hit = event.button_index == _unused_pad_button() and not event.is_action_pressed("pick_up")
		if hit:
			get_viewport().set_input_as_handled()
			pressed.emit()

	func _draw() -> void:
		var show_key := (
			shortcut_key != KEY_NONE and not OS.has_feature("mobile")
			and "--mobile-menu" not in OS.get_cmdline_user_args()
		)
		var c := size * 0.5 + (Vector2(0, -5) if show_key else Vector2.ZERO)
		var ink := Color("f8e8bd")
		if show_key:
			var pad := not Input.get_connected_joypads().is_empty()
			var hint := _primary_hint(pad) if shortcut_key == KEY_E else OS.get_keycode_string(_alternate_key())
			if pad and shortcut_key == KEY_Q:
				var button := _unused_pad_button()
				hint = "L1" if button == JOY_BUTTON_LEFT_SHOULDER else ("R1" if button == JOY_BUTTON_RIGHT_SHOULDER else hint)
			draw_string(ThemeDB.fallback_font, Vector2(0, size.y - 5), hint,
				HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, ink)
		var line := func(a: Vector2, b: Vector2):
			draw_line(c + a, c + b, ink, 2.5, true)
		draw_arc(c, 19, 0, TAU, 32, ink, 1.5, true)
		match kind:
			&"kick":
				draw_arc(c, 12., 0., TAU, 32, ink, 2., true)
				var patch := PackedVector2Array()
				for i in 5:
					var ray := Vector2.UP.rotated(TAU * i / 5.)
					patch.append(c + ray * 5.6)
					line.call(ray * 5., ray * 12.)
				draw_colored_polygon(patch, ink)
			&"trainers":
				line.call(Vector2(-12, 4), Vector2(-8, -6))
				line.call(Vector2(-8, -6), Vector2(-2, -1))
				line.call(Vector2(-2, -1), Vector2(10, 2))
				line.call(Vector2(10, 2), Vector2(12, 7))
				line.call(Vector2(12, 7), Vector2(-12, 7))
			&"scarf":
				line.call(Vector2(-10, -9), Vector2(9, -9))
				line.call(Vector2(9, -9), Vector2(5, 11))
				line.call(Vector2(5, 11), Vector2(-2, 8))
				line.call(Vector2(-2, 8), Vector2(1, -3))
				line.call(Vector2(1, -3), Vector2(-10, -9))
			&"map", &"fold_map":
				for x in [-10, -3, 4]:
					line.call(Vector2(x, -8), Vector2(x + 6, -5))
					line.call(Vector2(x + 6, -5), Vector2(x + 6, 9))
					line.call(Vector2(x + 6, 9), Vector2(x, 6))
					line.call(Vector2(x, 6), Vector2(x, -8))
			&"door":
				line.call(Vector2(-8, 10), Vector2(-8, -10))
				line.call(Vector2(-8, -10), Vector2(7, -7))
				line.call(Vector2(7, -7), Vector2(7, 8))
				line.call(Vector2(7, 8), Vector2(-8, 10))
				draw_circle(c + Vector2(3, 1), 2, ink)
			&"replay":
				draw_arc(c, 10, -PI * 0.8, PI * 0.8, 24, ink, 2.5, true)
				line.call(Vector2(-8, -8), Vector2(-13, -7))
				line.call(Vector2(-13, -7), Vector2(-12, -13))
			&"remote":
				draw_rect(Rect2(c + Vector2(-6, -12), Vector2(12, 24)), ink, false, 2)
				draw_circle(c + Vector2(0, -6), 2.5, ink)
				draw_circle(c + Vector2(0, 2), 2, ink)
			_:
				# A simple open hand for the box and the early requests.
				line.call(Vector2(-10, 1), Vector2(-5, 10))
				line.call(Vector2(-5, 10), Vector2(7, 10))
				line.call(Vector2(7, 10), Vector2(11, -2))
				for x in [-5, 0, 5, 10]:
					line.call(Vector2(x, 1), Vector2(x - 1, -9))

## Handle raw touch and Escape before the runner HUD consumes them.
class AtlasExitButton extends Button:
	var can_exit: Callable

	func _input(event: InputEvent) -> void:
		if not is_visible_in_tree() or not can_exit.is_valid() or not can_exit.call():
			return
		var escape: bool = event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_ESCAPE
		var touch: bool = event is InputEventScreenTouch and event.pressed and not event.canceled \
			and get_global_rect().has_point(event.position)
		if escape or touch:
			get_viewport().set_input_as_handled()
			pressed.emit()

const RIDE := preload("res://features/act_opening/ride.gd")
const SCORE := preload("res://features/act_opening/arrival_score.gd")
const STAGE := preload("res://features/act_opening/arrival_stage.gd")
const ADAPTIVE_ACTOR := preload("res://features/act_opening/adaptive_actor.gd")
const PHOTO_PERFORMANCE := preload("res://features/act_opening/photo_performance.gd")
const HOME := preload("res://features/act_opening/home_discovery.gd")
const GEAR := preload("res://features/act_opening/gear.gd")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
const QUIET := preload("res://features/act_opening/quiet_house.gd")
const DEPARTURE := preload("res://features/act_opening/departure.gd")
const FIELD_TRAIL := preload("res://features/act_opening/field_trail.gd")
const BANK_RECOVERY := preload("res://features/act_opening/bank_recovery.gd")
const MEETING := preload("res://features/act_opening/meeting.gd")
const HOLLOW := preload("res://features/hollow/adventure.gd")
const LUNCH := preload("res://features/act_opening/lunch.gd")
const DOOR_SQUEAK := preload("res://features/act_opening/bedroom_door_squeak.gd")
const WAIT_SECONDS := 38.0
const CALL_RADIUS := 3.0
const CALL_CENTER := Vector3(-5, 0, 7.5)
const EXIT_MARK := Vector3(-6, 0.18, 6.5)
const PHOTO_MARK := Vector3(0, -0.45, 3.5)
const DOOR_MARK := Vector3(3, 0.12, 2.7)
const INSIDE_MARK := Vector3(3, 0.12, -1.4)
const DURATIONS := {&"arrival": 7.0, &"photo": 5.0, &"departure": 8.0, &"dash": 3.5}

signal phase_changed(next: StringName)
signal photograph_taken(lens: Transform3D, fov: float)
signal entered_house

var adaptive_actor
var footfalls := preload("res://features/hollow/art/footfalls.gd").new()
var automatic := true
var phase: StringName = &"ride"
var elapsed := 0.0
var phase_time := 0.0
var wait_elapsed := 0.0
var request_count := 0
var shutter_count := 0
var recall_count := 0
var recalling := false
var photo_lens := Transform3D.IDENTITY
var photo_fov := 58.0
var photo_frame: ImageTexture
var runner
var ride
var stage
var photo_camera: Camera3D
var gameplay_camera: Camera3D
var sequence_camera: Camera3D
var score
var home
var lunch
var door_squeak
var gear
var quiet
var departure
var trail
var bank
var meeting
var hollow
const TRIP := preload("res://features/hollow/morning/checkpoint.gd")
const ALBUM := preload("res://features/hollow/album/album.gd")
var album := ALBUM.new()
const BOOK := preload("res://features/hollow/book/binding.gd")
const THOUGHTS := preload("res://features/hollow/book/thoughts.gd")
const COMPASS := preload("res://features/hollow/book/wayfinder.gd")
var book: BOOK
var thoughts: THOUGHTS
var compass: COMPASS
var world_session: WorldSession
var rounds
var trip = TRIP.new()
var _read_problem := false
var continue_story := not OS.get_cmdline_user_args().has("--hollow-demo")
var _mini_world := false
var map_taken := false
var map_pickup_count := 0
var _brochure: Node3D
var _parked_car_collision: CollisionShape3D
var _interaction: StringName = &""
var _alternate: StringName = &""
var _alternate_button: Button
var _focus_kind: StringName = &""
var _focus_time := 0.0
var _focus_blocked := false
var _beeps_played := 0
var _catch_played := false
var _scrape_played := false
var _request: Button
var _restart: Button
var _last_request := -10.0
var _caption: Label
var _overlay: CanvasLayer
var _photo_start := Vector3.ZERO
var photo_pose: StringName = &"smile"
var photo_ready := false
var photo_choices: Control
var _invitation_frozen := false
var _context_label: Label
var _previous_scripted_pos := Vector3.ZERO
var _leaving := false

func _ready() -> void:
	process_priority = 100
	# On return from the Atlas, the mobile renderer requests a second
	# mip that the 2 px terrain picking pass cannot provide.
	# Leave the camera, projection, native update schedule and terrain alone.
	if RenderingServer.get_current_rendering_method() == "mobile":
		var pick := get_node_or_null("Terrain/MouseViewport") as SubViewport
		if pick and pick.size == Vector2i(2,2):
			pick.size = Vector2i(4,4)
	var clock := get_node_or_null("/root/WorldClock")
	# The Atlas already chose the owner. Do not acquire a practice, guest,
	# unselected or demo save. Bind time before SimService takes its epoch.
	if continue_story and trip.can_open(self):
		if album.prepare(self):
			var identity := get_node("/root/AdventureIdentity")
			clock.bind_adventure(identity.adventure_id())
			rounds = preload("res://features/hollow/rounds/rounds.gd").new()
			world_session = LivingWorld.open(self, &"act_i", null, true, [rounds])
			_read_problem = not trip.mount(world_session) or not album.mount()
		else:
			_read_problem = true
	elif not trip.problem.is_empty():
		_read_problem = true
	if clock:
		clock.set_presentation_time(10.5)
	_build_overlay()
	_build_cameras()
	_build_stage()
	# A settled return hides the survey before the first draw. Keep the
	# ordinary entry order for a new ride, a demo or an unreadable save.
	if _read_problem or not trip.enabled or trip.read().is_empty():
		_ensure_homestead()
	_build_runner()
	home = HOME.new()
	home.name = "Home"
	add_child(home)
	home.setup(self)
	door_squeak = DOOR_SQUEAK.new()
	door_squeak.name = "BedroomDoorSqueak"
	add_child(door_squeak)
	gear = GEAR.new()
	gear.name = "Gear"
	add_child(gear)
	gear.setup(self)
	quiet = QUIET.new()
	quiet.name = "QuietHouse"
	add_child(quiet)
	quiet.setup(self)
	departure = DEPARTURE.new()
	departure.name = "Departure"
	add_child(departure)
	departure.setup(self)
	trail = FIELD_TRAIL.new()
	trail.name = "FieldTrail"
	add_child(trail)
	trail.setup(self)
	bank = BANK_RECOVERY.new()
	bank.name = "BankRecovery"
	add_child(bank)
	bank.setup(self, trail)
	meeting = MEETING.new()
	meeting.name = "Meeting"
	add_child(meeting)
	meeting.setup(self, trail)
	hollow = HOLLOW.new()
	hollow.name = "Hollow"
	add_child(hollow)
	hollow.setup(self, meeting)
	# The performer, breezes and movement spring share this one skeleton.
	# Add a little drag only at the loose tips beyond the collar.
	var rig := player_skeleton()
	if is_instance_valid(rig):
		var scarf := preload("res://features/character/finishes/story_scarf_follow.gd").new()
		scarf.name = "LooseEnds"
		scarf.configure(adaptive_actor.player)
		rig.add_child(scarf)
	var record: Dictionary = trip.read() if trip.enabled else {}
	if _read_problem:
		# Do not turn an unreadable or newer record into a new adventure.
		_change_phase(&"shelved")
		sequence_camera.make_current()
		if album.can_restore():
			_caption.hide()
			_overlay.get_node("ReturnToAtlas").hide()
			var return_book := preload("res://features/hollow/book/garden_return.gd").new()
			_overlay.add_child(return_book)
			return_book.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			return_book.setup(self)
		else:
			_caption.text = "This journey couldn't be opened safely.\nReturn to the Atlas to try again."
			_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
			_caption.offset_left = -319.0
			_caption.offset_right = 319.0
			_caption.offset_top = -42.0
			_caption.offset_bottom = 48.0
			_caption.show()
	elif album.enabled:
		album.reopen(self,record)
	else:
		_start_ride()
	# The overlay receives input before the runner's HUD in reverse tree order.
	move_child(_overlay, -1)
	if continue_story and not _read_problem:
		thoughts = THOUGHTS.new()
		thoughts.setup(self)
		compass = COMPASS.new()
		compass.name = "KeepMyPlace"
		add_child(compass)
		compass.setup(self,thoughts)
		book = BOOK.new()
		book.name = "StoryBook"
		add_child(book)
		book.setup(self,thoughts)
	_wait_for_the_road()


var _entry_covered := false

# The Atlas removes the clouds *after* the bank has finished preparing.
# Hold even a resumed walk still until a clear image exists. The shared
# clock only counts while this adventure is in world_time_level.
func _wait_for_the_road() -> void:
	var card := get_tree().get_first_node_in_group(&"hollow_entry_cover")
	if card == null:
		return
	_entry_covered = true
	var old_mode := process_mode
	var running := is_in_group(&"world_time_level")
	if running:
		remove_from_group(&"world_time_level")
	process_mode = Node.PROCESS_MODE_DISABLED
	await card.tree_exited
	if not is_inside_tree() or _leaving:
		return
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	if not is_inside_tree() or _leaving:
		return
	process_mode = old_mode
	if running:
		add_to_group(&"world_time_level")
	_entry_covered = false

func _build_cameras() -> void:
	photo_camera = Camera3D.new()
	photo_camera.name = "PhotoCamera"
	photo_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	photo_camera.fov = 40.0
	photo_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	add_child(photo_camera)
	# Put the lens inside the low garden wall so it cannot hide the shoes.
	photo_camera.position = Vector3(0, 0.65, 7.25)
	photo_camera.rotation.x = -atan2(0.20, 3.75)
	sequence_camera = Camera3D.new()
	sequence_camera.name = "SequenceCamera"
	sequence_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	sequence_camera.fov = 62
	add_child(sequence_camera)

func _build_stage() -> void:
	stage = STAGE.new()
	stage.name = "ArrivalStage"
	stage.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(stage)
	_add_road_support()
	score = SCORE.new()
	add_child(score)
	# Replace the survey's parked car with the animated arrival proxy.
	for child in $Survey/Street.get_children():
		if child.name in [&"Part072", &"Part073"]:
			child.visible = false
	# Keep the jamb and lintel; the staged leaf moves on the same hinge.
	var leaf: Node3D = $Survey/House/FrontDoor
	for name_to_hide in ["Solid001", "Part002", "Part003", "Part004"]:
		var piece := leaf.get_node_or_null(name_to_hide) as Node3D
		if piece:
			piece.visible = false
			var collision := piece.get_node_or_null("Collision") as CollisionShape3D
			if collision:
				collision.set_deferred("disabled", true)

var _neighbourhood: Node3D

func _ensure_homestead() -> void:
	if DisplayServer.get_name() == "headless" or $Survey.has_node("Homestead"):
		return
	var garden = preload("res://levels/act_i/sunlit_hollow/homestead.gd").new()
	garden.name = "Homestead"
	$Survey.add_child(garden)
	garden.build(self)
	var facade := preload("res://features/hollow/art/cottage/cottage.gd").new()
	facade.name = "PippinCottage"
	$Survey.add_child(facade)
	facade.build(self)
	_neighbourhood = preload("res://features/hollow/art/mint_street.gd").new()
	_neighbourhood.name = "MintStreet"
	$Survey.add_child(_neighbourhood)
	_neighbourhood.build(self)

func _build_runner() -> void:
	adaptive_actor = ADAPTIVE_ACTOR.new()
	adaptive_actor.name = "AdaptiveActor"
	add_child(adaptive_actor)
	adaptive_actor.attach(self)
	# The opening uses its own wordless gestures. The shared desktop picker
	# has a separate CanvasLayer trigger from the touch HUD's Expressions circle.
	var picker := adaptive_actor.hud.get_node_or_null("EmojiPicker") as CanvasLayer
	if picker:
		picker.visible = false
		picker.process_mode = Node.PROCESS_MODE_DISABLED
	runner = adaptive_actor.body
	add_child(footfalls)
	footfalls.setup(self)
	preload("res://features/character/finishes/sleeve_weights.gd").apply(runner)
	gameplay_camera = adaptive_actor.player.camera
	adaptive_actor.hud.pause_atlas_return_destination = &"intro"
	# Survey limits keep players inside the story. Never launch into a
	# wall run against the invisible side of a trail.
	var travel := adaptive_actor.body.get_node("TraversalController") as ShTraversalController
	travel.wall_run_enabled = false
	_configure_adaptive_appearance()
	runner.visible = false

func _start_ride() -> void:
	# Replay can be the first time the player needs the family house.
	_ensure_homestead()
	_request.hide()
	_alternate_button.hide()
	_restart.hide()
	_interaction = &""
	_alternate = &""
	_parked_car_collision.set_deferred("disabled", true)
	stage.visible = true
	stage.set_ride_mode(true)
	score.update_stage(&"ride", 0, stage.truck.position, stage.trolley.position)
	runner.visible = false
	ride = RIDE.new()
	ride.name = "Ride"
	ride.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	ride.route_curve = preload("res://levels/act_i/ride_route.gd").make_curve()
	ride.automatic = false
	add_child(ride)
	ride.finished.connect(_on_ride_finished)
	phase = &"ride"
	ride.get_node("Vehicle/Camera").make_current()

func _on_ride_finished(skip_arrival_pose := false) -> void:
	if phase != &"ride":
		return
	if is_instance_valid(ride):
		# Remove the old viewport camera before selecting the next one. A queued
		# camera can otherwise trigger viewport fallback when it exits later.
		var old_ride: Node = ride
		old_ride.queue_free()
		remove_child(old_ride)
	ride = null
	_change_phase(&"arrival")
	$Terrain.visible = true
	$Survey.visible = true
	$NaturalBoundaries.visible = true
	stage.visible = true
	stage.set_ride_mode(false)
	_parked_car_collision.set_deferred("disabled", false)
	runner.visible = true
	runner.global_position = EXIT_MARK
	_previous_scripted_pos = EXIT_MARK
	runner.rotation.y = PI
	# Loading a later chapter uses the same handoff, without assembling
	# the parked car's door or posing a single frame of the arrival.
	if not skip_arrival_pose:
		_update_stage()

func _change_phase(next: StringName) -> void:
	if phase == &"photo" and next != &"photo" and is_instance_valid(runner):
		PHOTO_PERFORMANCE.clear_face(runner)
	phase = next
	phase_time = 0.0
	_request.visible = next == &"wait"
	if is_instance_valid(_alternate_button):
		_alternate_button.hide()
	_request.text = ""
	_request.set("kind", &"ask")
	_request.queue_redraw()
	if next == &"wait":
		_request.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		_request.offset_left = -82
		_request.offset_right = -20
		_request.offset_top = 20
		_request.offset_bottom = 72
	elif next == &"inside":
		_request.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		_request.offset_left = -82
		_request.offset_right = -20
		_request.offset_top = -82
		_request.offset_bottom = -30
	_restart.visible = (
		not continue_story and (OS.has_feature("mobile") or "--mobile-menu" in OS.get_cmdline_user_args())
		and next in [&"home_complete", &"porch", &"departed", &"small"]
	)
	_caption.visible = false
	if is_instance_valid(_context_label):
		_context_label.hide()
	phase_changed.emit(next)

## Advance the story clock; automatic=false permits repeatable review drives.
func advance(seconds: float) -> void:
	if _entry_covered or _preparing_bank or _read_problem or _is_paused() or seconds <= 0:
		return
	var remaining := seconds
	while remaining > 0.00001:
		var step := minf(remaining, 0.05)
		remaining -= step
		elapsed += step
		phase_time += step
		# The curtain and sunlight run independently of the optional idle.
		quiet.advance(step, phase == &"home_complete", runner.global_position, _is_moving())
		if phase == &"log_climb":
			if trail.advance_climb(step):
				_change_phase(&"departed")
				_enable_runner()
			_update_stage()
			continue
		if phase == &"bank":
			bank.advance(step)
			bank.update_camera(sequence_camera)
			if bank.control_restored:
				_change_phase(&"small")
				_enable_runner()
			continue
		if phase == &"small":
			bank.advance_free(step, runner.global_position)
			_refresh_small_context()
			if bank.at_meeting(runner.global_position):
				_disable_runner()
				_change_phase(&"meeting")
				_overlay.hide()
				meeting.begin()
			continue
		if phase == &"hollow":
			hollow.advance(step)
			continue
		if phase in [&"meeting", &"card"]:
			meeting.advance(step, continue_story)
			if meeting.finished and phase == &"meeting" and meeting.phase == &"clearing":
				_change_phase(&"hollow")
				hollow.begin()
			elif meeting.finished and phase != &"card":
				_change_phase(&"card")
			continue
		if phase == &"ride":
			if is_instance_valid(ride):
				ride.advance(step)
				if is_instance_valid(ride):
					stage.set_gate_closed(smoothstep(2.8, 7.2, ride.car_frame.origin.z))
			continue
		if phase == &"box":
			home.advance(step, phase)
			if not home.opening_box:
				_change_phase(&"inside")
				_enable_runner()
			continue
		if phase == &"home_complete" and gear.preparing:
			gear.advance_prepare(step)
			if not gear.preparing:
				_enable_runner()
			continue
		if phase == &"lunch":
			lunch.advance(step)
			continue
		if phase == &"wait":
			wait_elapsed += step
			stage.advance_ball(step, runner, phase)
			if wait_elapsed >= WAIT_SECONDS and not photo_ready:
				_ready_for_photo()
		elif phase == &"arrival" and phase_time >= DURATIONS[&"arrival"]:
			_change_phase(&"wait")
			_enable_runner()
		elif phase == &"photo":
			if _beeps_played < 3 and phase_time >= float(_beeps_played) + 0.05:
				score.cue("beep", 1.0 + _beeps_played * 0.08)
				_beeps_played += 1
			if phase_time >= 3.0 and shutter_count == 0:
				_take_photo()
			if phase_time >= DURATIONS[&"photo"]:
				_change_phase(&"departure")
		elif phase == &"departure" and phase_time >= DURATIONS[&"departure"]:
			_change_phase(&"dash")
		elif phase == &"dash" and phase_time >= DURATIONS[&"dash"]:
			_update_stage()
			_finish_inside()
		_update_stage()
		if phase in [&"inside", &"home_complete"]:
			home.advance(step, phase)
			_refresh_home_request()
		if phase in [&"home_complete", &"porch", &"departed"]:
			var pos: Vector3 = runner.global_position
			var moving := _is_moving()
			gear.advance(step, pos)
			departure.advance(step, pos, moving)
			if phase in [&"porch", &"departed"]:
				if phase == &"departed":
					# Reuse the bedroom window view on a return visit.
					home.advance(step, &"inside")
				trail.advance(step, pos)
				if trail.inviting:
					if not _invitation_frozen:
						_invitation_frozen = true
						_disable_runner()
						runner.velocity = Vector3.ZERO
						_previous_scripted_pos = pos
					_place_scripted_runner(pos, pos - runner.global_basis.z, step)
					trail.update_invitation_camera(sequence_camera)
				elif _invitation_frozen:
					_invitation_frozen = false
					_enable_runner()
				_sync_objective()
				if phase == &"departed" and trail.at_slip(pos):
					_start_bank()
					continue
			if phase == &"home_complete":
				door_squeak.advance(step, pos, runner.velocity)
			if phase == &"porch" and pos.z > 1.5:
				_change_phase(&"departed")
			_refresh_context()
			_update_focus(step, pos, moving)

# Atlas owns the opaque clouds and the draw count. Hold the ride at its
# current pose while a temporary lens submits the first-clover meshes.
var _preparing_bank := false
var _bank_eye: Camera3D

func prepare_covered_bank(part: int) -> bool:
	if _leaving or _read_problem or not is_inside_tree() or _is_paused() \
			or phase != &"ride" or not is_instance_valid(ride) or bank.is_miniature:
		return false
	if part != 0 and not _preparing_bank:
		return false
	match part:
		0:
			_preparing_bank = true
			bank.prepare_study()
		1:
			bank.prepare_slope()
		2:
			if not is_instance_valid(bank.study) or is_instance_valid(_bank_eye):
				return false
			_bank_eye = Camera3D.new()
			_bank_eye.name = "CoveredBankEye"
			_bank_eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			add_child(_bank_eye)
			bank.draw_covered_study(_bank_eye)
		_:
			return false
	return true

func finish_covered_bank() -> void:
	if not _preparing_bank:
		return
	_preparing_bank = false
	if is_instance_valid(bank) and not bank.is_miniature and is_instance_valid(bank.study):
		bank.study.hide()
	if is_instance_valid(_bank_eye):
		if is_inside_tree() and not _leaving:
			_ensure_phase_camera()
		_bank_eye.free()
		_bank_eye = null

# Keep the woodland local to the trail and share the opening actor.
var _woodland
var _slip := preload("res://levels/act_i/sunlit_hollow/slip.gd").new()
var _slope_light: Environment
var _before_slope: Environment

func _update_woodland(delta: float) -> void:
	if not is_instance_valid(runner):
		return
	# At the slip, a metre becomes twenty scene units. Match the airborne
	# haze to the lens and ease out again as Chibi reaches the landing.
	if phase==&"bank" and _woodland:
		if not _slope_light:
			_before_slope=sequence_camera.environment
			_slope_light=$Environment.environment.duplicate()
			sequence_camera.environment=_slope_light
		var weight:=1.-smoothstep(3.48,5.18,float(bank.elapsed))
		_slope_light.fog_density=lerpf($Environment.environment.fog_density,.00124,weight)
		_slope_light.ambient_light_color=$Environment.environment.ambient_light_color.lerp(Color("#aecaf0"),weight)
	elif _slope_light:
		sequence_camera.environment=_before_slope
		_slope_light=null
		_before_slope=null
	var in_trail := phase in [&"departed", &"log_climb"]
	var distance: float = runner.global_position.distance_to(Vector3(115, 0, -2))
	var near_log: bool = in_trail and distance < (55.0 if _woodland and _woodland.active else 48.0)
	# Reveal the finished backdrop at the arrival cut. The doorway and the
	# bedroom then look onto the same field without a new visibility swap.
	var rendered := DisplayServer.get_name() != "headless"
	var home_view := rendered and phase in [
		&"arrival", &"wait", &"photo", &"departure", &"dash",
		&"inside", &"box", &"lunch", &"home_complete", &"porch"
	]
	# Advance just one hidden construction step per frame, never per physics
	# substep. A replay reuses the same scenery, even midway through loading.
	var prepare := rendered and phase == &"ride" and phase_time >= 0.25
	if (prepare or in_trail or home_view) and not _woodland:
		_woodland = preload("res://levels/act_i/sunlit_hollow/hollow_woodland.gd").new()
		_woodland.name = "SunlitHollow"
		add_child(_woodland)
		_woodland.mount(self, not in_trail, prepare)
	elif _woodland and _woodland.building:
		_woodland.next_batch.emit()
	if _woodland and not _woodland.building:
		if not _leaving and not _is_paused() and not bank.is_miniature \
				and is_instance_valid(bank._bank_ground) and not _slip.complete:
			_slip.prepare_next(_woodland)
		# At lunch the small kitchen window looks on the nearby survey trees.
		# Keep the distant trail out of this reverse angle.
		_woodland.set_backdrop(in_trail or (home_view and phase!=&"lunch"), in_trail)
		if phase == &"porch":
			_woodland.park.approach_door(phase_time)
		elif not in_trail:
			_woodland.park.finish_door()
		if in_trail:
			_woodland.guide.update(trail,delta)
		# Continue the same camera environment and brush contacts to the slip.
		if in_trail and not near_log:
			var p: Vector3 = runner.global_position
			if p.x>120. and p.x<222. and p.z< -10. and p.z> -93.:
				near_log=absf(_woodland.reach.offset(p))<(15. if _woodland.active else 13.)
		_woodland.set_active(near_log)
		if near_log:
			_woodland.step(delta)
		if in_trail:
			_woodland.park.advance(delta)

func _process(delta: float) -> void:
	if _preparing_bank:
		return
	if (OS.has_feature("mobile") or "--mobile-menu" in OS.get_cmdline_user_args()):
		# During the car ride the normal touch HUD is hidden. Keep access
		# to the same pause book and explicit return confirmation as Escape.
		if continue_story and not _read_problem:
			var pause_button := _overlay.get_node("ReturnToAtlas") as Button
			pause_button.text = "Options"
			pause_button.accessibility_name = "Open story options"
			pause_button.visible = not _entry_covered and not _is_paused() and phase == &"ride"
		if phase == &"wait":
			_request.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
			_request.offset_left = -31
			_request.offset_right = 31
			_request.offset_top = 20
			_request.offset_bottom = 72
	# Keep the shared movement controls, while removing unrelated adventure HUD.
	if is_instance_valid(runner) and phase in [&"wait", &"inside", &"home_complete", &"porch", &"departed", &"small"]:
		var hud_root: Control = adaptive_actor.hud.get_node_or_null("HUDRoot")
		if hud_root:
			for widget in ["Expressions", "InventoryHotbarHUD", "PauseGear"]:
				if widget == "PauseGear":
					continue
				var item := hud_root.get_node_or_null(widget) as CanvasItem
				if item:
					item.hide()
					item.modulate.a = 0.0
					if item is Control:
						item.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if automatic:
		advance(delta)
	_ensure_phase_camera()
	if compass:
		compass.advance(delta)
	if automatic:
		album.advance(delta)
	_update_woodland(delta)
	# The pose modifiers run in the skeleton's own update pass.
	if phase == &"home_complete" and _is_moving():
		quiet.cancel_idle()

func _ensure_phase_camera() -> void:
	if phase == &"wait" and is_instance_valid(photo_choices) and photo_choices.has_method("previewing") and photo_choices.previewing():
		photo_camera.make_current()
		return
	if phase == &"home_complete" and is_instance_valid(gear) and gear.preparing:
		sequence_camera.make_current()
		return
	if phase == &"departed" and is_instance_valid(trail) and trail.inviting:
		sequence_camera.make_current()
		return
	var expected: Camera3D
	match phase:
		&"arrival", &"departure", &"dash", &"box", &"lunch", &"log_climb", &"bank":
			expected = sequence_camera
		&"small":
			if bank.reading_map():
				bank.read_map(sequence_camera)
				return
			expected = gameplay_camera
		&"meeting", &"card", &"hollow":
			return
		&"photo":
			expected = photo_camera
		&"wait", &"home_complete", &"porch", &"departed":
			if home.window_view:
				expected = sequence_camera
			elif _focus_kind != &"" and _focus_time >= 0.65 and not _focus_blocked:
				expected = sequence_camera
			else:
				expected = photo_camera if departure.look_weight > 0.95 else gameplay_camera
		&"inside":
			expected = sequence_camera if home.window_view or home.room_view else gameplay_camera
		&"ride":
			if is_instance_valid(ride):
				expected = ride.get_node_or_null("Vehicle/Camera") as Camera3D
	if is_instance_valid(expected) and expected.is_inside_tree() \
			and get_viewport().get_camera_3d() != expected:
		expected.make_current()

func request_enter() -> void:
	if _is_paused():
		return
	if phase != &"wait" or recalling or photo_ready or elapsed - _last_request < 0.8:
		return
	_last_request = elapsed
	request_count += 1
	score.cue("ask", 0.95 + request_count * 0.17)
	if request_count >= 3:
		_ready_for_photo()

func _ready_for_photo() -> void:
	if phase != &"wait" or photo_ready:
		return
	photo_ready = true
	score.cue("call", 1.14)

func request_photo_join() -> void:
	if phase == &"wait" and photo_ready and can_join_photo():
		_begin_photo()

func can_join_photo() -> bool:
	if not is_instance_valid(runner):
		return false
	var pos: Vector3 = runner.global_position
	return Vector2(pos.x - PHOTO_MARK.x, pos.z - PHOTO_MARK.z).length() < 2.25 \
		and absf(pos.y - PHOTO_MARK.y) < 0.75

func _begin_photo() -> void:
	if phase != &"wait":
		return
	_change_phase(&"photo")
	_disable_runner()
	runner.visible = true
	_photo_start = runner.global_position
	_previous_scripted_pos = _photo_start
	PHOTO_PERFORMANCE.frame_camera(photo_camera, get_viewport().get_visible_rect().size)

func _take_photo() -> void:
	if shutter_count != 0:
		return
	shutter_count = 1
	score.cue("shutter")
	photo_lens = photo_camera.global_transform
	photo_fov = photo_camera.fov
	photograph_taken.emit(photo_lens, photo_fov)
	# Preserve the rendered frame for a later look back when rendering is available.
	if DisplayServer.get_name() != "headless":
		_capture_photo_frame()

func _capture_photo_frame() -> void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var image := get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		photo_frame = ImageTexture.create_from_image(image)
		album.keep_photo(image)

func _disable_runner() -> void:
	adaptive_actor.set_scripted(true)


func _enable_runner() -> void:
	PHOTO_PERFORMANCE.clear_face(runner)
	runner.reset_physics_interpolation()
	adaptive_actor.set_scripted(false)


func _finish_inside() -> void:
	if phase != &"dash":
		return
	runner.global_position = INSIDE_MARK
	runner.rotation.y = 0
	runner.visible = true
	_change_phase(&"inside")
	_enable_runner()
	home.enter()
	entered_house.emit()

func request_home_box() -> void:
	if _is_paused():
		return
	if phase != &"inside" or not home.begin_box(runner.global_position):
		return
	_change_phase(&"box")
	_disable_runner()
	runner.visible = true
	_previous_scripted_pos = runner.global_position
	sequence_camera.make_current()

func _refresh_home_request() -> void:
	if phase != &"inside":
		return
	_refresh_context()

func can_lunch(pos: Vector3) -> bool:
	return home.return_called and absf(pos.y) < 0.65 \
		and Vector2(pos.x - 3.56, pos.z + 4.23).length() < 1.15

## Frame short performances from the side until the player takes the view.
func _update_focus(delta: float, pos: Vector3, moving: bool) -> void:
	if home.window_view:
		_focus_time = 0.
		return
	var kind: StringName = &""
	if phase == &"home_complete":
		if quiet.remote_time >= 0:
			kind = &"remote"
		elif quiet.idle_time >= 4.5:
			kind = &"bed"
		elif (home.revealed and not gear.ready_to_leave() and absf(pos.y - 3.0) < 0.65
				and Vector2(pos.x - 0.81, pos.z + 1.68).length() < 1.15):
			kind = &"gear"
	if kind != _focus_kind:
		_focus_kind = kind
		_focus_time = 0
		_focus_blocked = false
	if moving:
		if _focus_time > 0:
			_focus_blocked = true
		_focus_time = 0
		return
	if kind == &"" or _focus_blocked:
		return
	_focus_time += delta
	var cam: Camera3D = sequence_camera
	match kind:
		&"remote":
			cam.global_position = Vector3(-3.25, 2.3, -2.1)
			cam.fov = 60
			cam.look_at(Vector3(-3.54, 0.86, -4.22))
		&"bed":
			cam.global_position = Vector3(4.4, 3.8, -1.3)
			cam.fov = 60
			cam.look_at(Vector3(3.05, 3.51, -1.55))
		&"gear":
			cam.global_position = Vector3(1.85, 4.25, -2.85)
			cam.fov = 71
			cam.look_at(Vector3(1.42, 3.61, -1.68))

## Return the available actions at a position, in display order.
func interactions_at(pos: Vector3) -> Array[StringName]:
	var actions: Array[StringName] = []
	if phase == &"inside":
		if home.can_open(pos):
			actions.append(&"box")
		if home.can_look_window(pos):
			actions.append(&"look_window")
		if can_lunch(pos):
			actions.append(&"lunch")
	elif phase in [&"home_complete", &"porch", &"departed"]:
		if phase == &"home_complete":
			if home.window_view: return actions
			if gear.can_prepare(pos):
				actions.append(&"prepare")
			if quiet.can_sit_with_toy(pos):
				actions.append(&"sit_toy")
			if home.can_look_window(pos):
				actions.append(&"look_window")
			if quiet.can_use_remote(pos):
				actions.append(&"remote")
		var at_door := absf(pos.y) < 0.65 and Vector2(pos.x - 3.0, pos.z + 1.0).length() < 1.25
		var outside_door := (
			phase in [&"porch", &"departed"] and absf(pos.y) < 0.65
			and Vector2(pos.x - 3.0, pos.z - 0.8).length() < 1.1
		)
		if phase == &"departed":
			if trail.kick_target(pos):
				actions.append(&"kick")
			elif trail.can_climb(pos):
				actions.append(&"log")
			elif trail.can_brush(pos):
				actions.append(&"rail")
			elif trail.can_inspect_dew(pos):
				actions.append(&"dew")
			elif trail.can_offer_at_window(pos):
				actions.append(&"window")
		if at_door:
			if not map_taken and is_instance_valid(_brochure):
				actions.append(&"map")
			if not departure.door_opened:
				actions.append(&"door")
		elif outside_door and not departure.door_opened:
			actions.append(&"door")
	elif phase == &"small":
		if bank.holding_map():
			actions.append(&"fold_map")
		elif bank.can_check_map(pos):
			actions.append(&"map")
	return actions

func interaction_at(pos: Vector3) -> StringName:
	var actions := interactions_at(pos)
	return actions[0] if not actions.is_empty() else &""

func _refresh_context() -> void:
	var actions := interactions_at(runner.global_position)
	_interaction = actions[0] if actions.size() > 0 else &""
	_alternate = actions[1] if actions.size() > 1 else &""
	_show_interactions()

func _show_interactions() -> void:
	if not is_instance_valid(_context_label):
		_context_label = Label.new()
		_context_label.name = "ContextAction"
		_context_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_context_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_context_label.add_theme_font_size_override("font_size", 17)
		_context_label.add_theme_color_override("font_color", Color("fff0cf"))
		_context_label.add_theme_color_override("font_shadow_color", Color("493b31"))
		_context_label.add_theme_constant_override("shadow_offset_x", 2)
		_context_label.add_theme_constant_override("shadow_offset_y", 2)
		_overlay.add_child(_context_label)
		_context_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_context_label.offset_left = -220
		_context_label.offset_right = 220
		_context_label.offset_top = -118
		_context_label.offset_bottom = -84
	var labels := {&"box": "Open my strawberry box", &"look_window": "Look outside",
		&"lunch": "Sit down for lunch", &"prepare": "Get ready for an adventure",
		&"sit_toy": "Sit with my dormouse", &"remote": "Try the telly",
		&"door": "Open the front door", &"fold_map": "Fold the map",
		&"map": "Unfold Mum's map" if phase == &"small" else "Take Mum's map",
		&"kick": "Kick the ball", &"log": "Climb over the log", &"rail": "Brush the rail",
		&"dew": "Inspect the dew", &"window": "Look at the window"}
	_context_label.visible = _interaction != &""
	_context_label.text = str(labels.get(_interaction, str(_interaction).capitalize()))
	_request.visible = _interaction != &""
	if _request.visible:
		_request.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_request.offset_left = 6 if _alternate != &"" else -30
		_request.offset_right = 66 if _alternate != &"" else 30
		_request.offset_top = -82
		_request.offset_bottom = -22
		_request.set("kind", _interaction)
		_request.accessibility_name = _context_label.text
		_request.queue_redraw()
	_alternate_button.visible = _alternate != &""
	if _alternate_button.visible:
		_alternate_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
		_alternate_button.offset_left = -66
		_alternate_button.offset_right = -6
		_alternate_button.offset_top = -82
		_alternate_button.offset_bottom = -22
		_alternate_button.set("kind", _alternate)
		_alternate_button.accessibility_name = str(_alternate).capitalize()
		_alternate_button.queue_redraw()

## Request one of the nearby actions. Door feedback remains available when locked.
func request_interaction(item: StringName = &"") -> bool:
	if _is_paused():
		return false
	var actions := interactions_at(runner.global_position)
	# Keep the earlier item API usable by scripted callers. The player sees a
	# single preparation action and the complete dressing performance.
	if item in [&"trainers", &"scarf"] and phase == &"home_complete" and gear.can_pick(item, runner.global_position):
		return gear.pick(item)
	if item == &"" and not actions.is_empty():
		item = actions[0]
	if item not in actions:
		return false
	match item:
		&"look_window":
			return home.look_window(runner.global_position)
		&"lunch":
			_start_lunch()
			return phase == &"lunch"
		&"prepare":
			if gear.begin_prepare(runner.global_position):
				_previous_scripted_pos = runner.global_position
				_disable_runner()
				_request.hide()
				_context_label.hide()
				return true
			return false
		&"sit_toy":
			return quiet.sit_with_toy(runner.global_position)
		&"kick":
			var kicked: bool = trail.kick_from_rest()
			_refresh_context()
			return kicked
		&"rail", &"dew", &"window":
			trail.gesture(item)
			return true
		&"log":
			if trail.begin_climb(runner.global_position):
				_previous_scripted_pos = runner.global_position
				_disable_runner()
				_change_phase(&"log_climb")
				sequence_camera.make_current()
				return true
			return false
		&"box":
			request_home_box()
			return phase == &"box"
		&"trainers", &"scarf":
			return gear.pick(item)
		&"remote":
			return quiet.use_remote(runner.global_position)
		&"fold_map":
			return bank.fold_map()
		&"map":
			if phase == &"small":
				return bank.check_map()
			return _take_map()
		&"door":
			if not gear.ready_to_leave():
				var state: StringName = gear.door_state()
				departure.door_feedback(state)
				return false
			if not map_taken:
				_take_map()
			departure.begin()
			if phase == &"home_complete":
				_change_phase(&"porch")
			return true
	return false

func _refresh_small_context() -> void:
	_interaction = &"fold_map" if bank.holding_map() else (&"map" if bank.can_check_map(runner.global_position) else &"")
	_alternate = &""
	_show_interactions()

func _sync_objective() -> void:
	if trail.objective_visible and compass==null:
		_caption.text = "Follow the butterfly"
		_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_caption.offset_left = -180
		_caption.offset_right = 180
		_caption.offset_top = 18
		_caption.offset_bottom = 55
		_caption.show()
	else:
		_caption.hide()

func _start_bank() -> void:
	trail.clear_invitation()
	_caption.hide()
	_request.hide()
	_alternate_button.hide()
	_disable_runner()
	_change_phase(&"bank")
	_set_mini_world(true)
	bank.begin()
	if _woodland and not _woodland.building:
		_slip.build(_woodland)
	bank.update_camera(sequence_camera)
	sequence_camera.make_current()

func _set_mini_world(mini: bool) -> void:
	_mini_world = mini
	if is_instance_valid(_neighbourhood):
		_neighbourhood.miniature(mini)
	for node in [$Terrain, $Survey, $NaturalBoundaries, stage, home, quiet, departure]:
		node.visible = not mini

func _take_map() -> bool:
	if map_taken or not is_instance_valid(_brochure):
		return false
	map_taken = true
	map_pickup_count += 1
	_brochure.hide()
	gear.set_map_carried(true)
	return true

func _is_moving() -> bool:
	var direction := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var touch: Vector2 = adaptive_actor.player._touch_move
	return (
		direction.length_squared() > 0.001 or touch.length_squared() > 0.001
		or Vector2(runner.velocity.x, runner.velocity.z).length() > 0.15
	)

func _start_lunch() -> void:
	if phase != &"inside":
		return
	_change_phase(&"lunch")
	_disable_runner()
	home.leave_for_lunch()
	lunch = LUNCH.new()
	lunch.name = "Lunch"
	add_child(lunch)
	lunch.finished.connect(_finish_lunch)
	lunch.start(self)

func _finish_lunch() -> void:
	_parked_car_collision.set_deferred("disabled", true)
	# The family, movers and vehicles have left the property.
	for item in [stage.mother, stage.father, stage.mover, stage.second_mover,
			stage.car, stage.truck, stage.dog, stage.walker, stage.trolley, stage.camera_prop]:
		item.hide()
	runner.global_position = Vector3(3, 0.12, -1)
	runner.rotation = Vector3.ZERO
	runner.visible = true
	_change_phase(&"home_complete")
	_enable_runner()
	# Face into the hall so the third-person camera starts clear of the wall.
	adaptive_actor.player.orient_camera_to(Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO))
	_brochure = lunch.get_node_or_null("Brochure") as Node3D
	lunch.attach_brochure_to_door()
	_refresh_context()

func _update_recall(delta: float) -> void:
	var here: Vector3 = runner.global_position
	var flat := Vector2(here.x - CALL_CENTER.x, here.z - CALL_CENTER.z)
	if not recalling and flat.length() > CALL_RADIUS:
		recalling = true
		recall_count += 1
		score.cue("call")
		adaptive_actor.player.set_controls_enabled(false)
		adaptive_actor.set_scripted(true)
	if recalling:
		var target := Vector3(CALL_CENTER.x + flat.normalized().x * 1.8, here.y,
			CALL_CENTER.z + flat.normalized().y * 1.8)
		runner.global_position = here.move_toward(target, delta * 2.4)
		runner.velocity = Vector3.ZERO
		if runner.global_position.distance_to(target) < 0.05:
			recalling = false
			_enable_runner()

## Review controls share the live look and movement paths.
func look_by(delta: Vector2) -> void:
	if phase == &"ride" and is_instance_valid(ride):
		ride.look_by(delta)
	elif phase in [&"wait", &"inside", &"home_complete", &"porch", &"departed", &"small"]:
		adaptive_actor.player.look_by(delta / 0.0055)

func set_player_position(pos: Vector3) -> void:
	if is_instance_valid(runner):
		runner.global_position = pos
		runner.velocity = Vector3.ZERO
		runner.reset_physics_interpolation()
		adaptive_actor.player.refresh_camera_target()

func replay() -> void:
	if _read_problem:
		return
	finish_covered_bank()
	if is_in_group(&"world_time_level"):
		remove_from_group(&"world_time_level")
	album.detach()
	if thoughts:
		album.notes = {"tracked":"","memories":[],"map":{},"seen":{}}
		album.photo = ""
		thoughts._notes = album.notes
		thoughts.field.setup(self)
	trip.disable()
	hollow.reset()
	var clock := get_node_or_null("/root/WorldClock")
	if clock:
		clock.set_presentation_time(10.5)
	_overlay.show()
	_set_mini_world(false)
	bank.reset()
	meeting.reset()
	runner.scale = Vector3.ONE
	runner.rotation = Vector3.ZERO
	trail.reset()
	_caption.hide()
	door_squeak.reset()
	quiet.reset()
	gear.reset()
	departure.reset()
	map_taken = false
	map_pickup_count = 0
	_interaction = &""
	_alternate = &""
	_focus_kind = &""
	_focus_time = 0
	_focus_blocked = false
	if is_instance_valid(_brochure):
		_brochure.hide()
		_brochure.queue_free()
	_brochure = null
	if is_instance_valid(lunch):
		lunch.queue_free()
		remove_child(lunch)
		lunch = null
	home.reset()
	if is_instance_valid(ride):
		ride.queue_free()
		ride = null
	_disable_runner()
	request_count = 0
	shutter_count = 0
	recall_count = 0
	recalling = false
	elapsed = 0
	wait_elapsed = 0
	phase_time = 0
	_last_request = -10
	photo_frame = null
	photo_pose = &"smile"
	photo_ready = false
	_invitation_frozen = false
	if is_instance_valid(photo_choices):
		photo_choices.reset_picker()
	_beeps_played = 0
	_catch_played = false
	_scrape_played = false
	photo_lens = Transform3D.IDENTITY
	stage.close_door(0)
	_start_ride()

func _update_stage() -> void:
	if phase == &"log_climb":
		var cam: Camera3D = sequence_camera
		var p: Vector3 = runner.global_position
		cam.global_position = p + Vector3(0.8, 1.1, 3.2)
		cam.fov = 62
		cam.look_at(p + Vector3.UP * 0.8)
		cam.make_current()
		return
	if phase in [&"ride", &"home_complete", &"porch", &"departed", &"log_climb", &"bank", &"small", &"meeting", &"card", &"hollow"]:
		return
	stage.photo_ready = photo_ready
	stage.photo_pose = photo_pose
	stage.animate(elapsed, phase, request_count, phase_time, elapsed - _last_request)
	# Chibi leans into her third request only while standing near Mum. Rotate
	# the visual pivot so the player’s collision and movement stay unchanged.
	var visual_pivot := runner.get_node_or_null("VisualPivot") as Node3D
	if visual_pivot:
		var lean := 0.0
		if phase == &"wait" and request_count >= 3:
			var age := elapsed - _last_request
			var speed := Vector2(runner.velocity.x, runner.velocity.z).length()
			var delta: Vector3 = runner.global_position - stage.mother.global_position
			var distance := Vector2(delta.x, delta.z).length()
			lean = 0.075 * smoothstep(0.0, 0.22, age) * (1.0 - smoothstep(0.70, 1.35, age)) \
				* (1.0 - smoothstep(0.12, 0.50, speed)) * (1.0 - smoothstep(1.1, 1.7, distance))
		visual_pivot.rotation.x = lean
	score.update_stage(phase, phase_time, stage.truck.position, stage.trolley.position)
	if phase == &"arrival" and phase_time > 1.0 and not _scrape_played:
		_scrape_played = true
		score.cue("scrape")
	if phase == &"arrival":
		stage.ride_exit.place(self, stage, phase_time)
	elif phase == &"photo":
		var u := smoothstep(0.0, 1.9, phase_time)
		var pos := _photo_start.lerp(PHOTO_MARK, u)
		var target := Vector3(0, 0, 9) if u >= 1.0 else PHOTO_MARK
		_place_scripted_runner(pos, target, 0.05)
		runner.rotation.z = sin(phase_time * 5) * 0.035 if u >= 1.0 else 0.0
		var pose_weight := smoothstep(1.55, 2.18, phase_time)
		PHOTO_PERFORMANCE.apply_face(runner, photo_pose, pose_weight)
		PHOTO_PERFORMANCE.pose_hands(player_skeleton(), photo_camera, photo_pose, pose_weight)
		photo_camera.make_current()
	elif phase == &"departure":
		runner.rotation.z = 0
		_place_scripted_runner(PHOTO_MARK, Vector3(0, 0, 9), 0.05)
		var cam: Camera3D = $SequenceCamera
		var side := smoothstep(0.3, 1.4, phase_time) * (1.0 - smoothstep(3.0, 4.2, phase_time))
		cam.position = Vector3(-1.5, 1.6, 8.0).lerp(Vector3(1.7, 1.25, 8.0), side)
		cam.look_at(Vector3(0, 1.1, 2.0).lerp(Vector3(1.9, 0.65, 4.25), side))
		cam.make_current()
	elif phase == &"dash":
		var u := smoothstep(0.0, 1.7, phase_time)
		var pos := stage.path_point([PHOTO_MARK, Vector3(2.8, -0.45, 3.5),
			Vector3(3, -0.30, 2.45), Vector3(3, -0.15, 2.15),
			Vector3(3, 0, 1.8), Vector3(3, 0, -0.2), INSIDE_MARK], u) as Vector3
		var target := Vector3(3, 0, 1.8) if u < 0.6 else INSIDE_MARK
		_place_scripted_runner(pos, target, 0.05)
		var cam: Camera3D = $SequenceCamera
		var cam_pos := stage.path_point([Vector3(0.4, 1.55, 6.6), Vector3(2.7, 1.5, 2.7),
			Vector3(2.9, 1.45, -0.7)], smoothstep(0.4, 2.0, phase_time)) as Vector3
		cam.position = cam_pos
		cam.look_at(runner.global_position + Vector3.UP * 0.85)
		cam.make_current()
		if phase_time > 3.1:
			stage.close_door((phase_time - 3.1) / 0.4)
	elif phase == &"inside":
		stage.close_door(1.0)
	if phase == &"dash" and phase_time > 3.1 and not _catch_played:
		_catch_played = true
		score.cue("catch")

func _place_scripted_runner(pos: Vector3, target: Vector3, dt: float) -> void:
	var speed := _previous_scripted_pos.distance_to(pos) / dt
	runner.global_position = pos
	_previous_scripted_pos = pos
	var direction := target - pos
	if Vector2(direction.x, direction.z).length_squared() > 0.001:
		runner.rotation.y = atan2(-direction.x, -direction.z)
	adaptive_actor.stage_walk(speed, dt)


func _exit_tree() -> void:
	album.detach()
	var clock := get_node_or_null("/root/WorldClock")
	if clock:
		clock.reset_presentation_overrides()

## Return to the same postcard from any point in the opening.
func return_to_atlas() -> void:
	if _leaving or not is_inside_tree():
		return
	if album.owns():
		if not _is_paused():
			album.preview_frame()
		if not album.capture(false,true):
			_caption.text = album.problem
			_caption.show()
			return
	_leaving = true
	adaptive_actor.hud.return_to_atlas(&"intro")

func _is_paused() -> bool:
	return (is_inside_tree() and get_tree().paused) or (
		is_instance_valid(adaptive_actor) and adaptive_actor.hud != null and adaptive_actor.hud.menu_open
	)

func _request_atlas_or_options() -> void:
	if not continue_story or _read_problem:
		return_to_atlas()
	elif is_instance_valid(book) and book.can_open() and not photo_choices.previewing():
		book.open_to(BOOK.BOOK.Page.OPTIONS)

func _can_exit_to_atlas() -> bool:
	return not _entry_covered and not _leaving and is_instance_valid(runner) and not adaptive_actor.hud.menu_open

func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.name = "Overlay"
	add_child(_overlay)
	var exit_button := AtlasExitButton.new()
	exit_button.name = "ReturnToAtlas"
	# The preview card and a protected, unreadable adventure may still
	# leave directly. A playing adventure goes through the pause book.
	exit_button.visible = not continue_story or _read_problem
	exit_button.text = "Atlas  •  Esc"
	exit_button.custom_minimum_size = Vector2(120, 48)
	exit_button.focus_mode = Control.FOCUS_NONE
	exit_button.accessibility_name = "Return to Atlas"
	exit_button.can_exit = _can_exit_to_atlas
	exit_button.pressed.connect(_request_atlas_or_options)
	_overlay.add_child(exit_button)
	exit_button.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	exit_button.offset_left = 16
	exit_button.offset_top = 16
	exit_button.offset_right = 136
	exit_button.offset_bottom = 64
	_caption = Label.new()
	_caption.name = "Caption"
	_caption.text = "Change can be scary..."
	_caption.add_theme_font_size_override("font_size", 26)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.position = Vector2(0, 70)
	_caption.size = Vector2(500, 44)
	_caption.add_theme_color_override("font_shadow_color", Color(0.12, 0.12, 0.1, 0.9))
	_caption.add_theme_constant_override("shadow_offset_x", 2)
	_caption.add_theme_constant_override("shadow_offset_y", 2)
	_overlay.add_child(_caption)
	# Anchor once in the viewport after parenting.
	_caption.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_caption.offset_left = -250
	_caption.offset_right = 250
	_caption.offset_top = 70
	_caption.offset_bottom = 114
	_request = InteractionButton.new()
	_request.name = "Request"
	_request.accessibility_name = "Ask to go in"
	_request.focus_mode = Control.FOCUS_NONE
	_request.set("shortcut_key", KEY_E)
	_request.set("can_activate", _can_activate_interaction)
	_request.custom_minimum_size = Vector2(60, 60)
	_overlay.add_child(_request)
	_request.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_request.offset_left = -204
	_request.offset_right = -20
	_request.offset_top = 20
	_request.offset_bottom = 72
	_request.pressed.connect(_on_request_pressed)
	_request.hide()
	_alternate_button = InteractionButton.new()
	_alternate_button.name = "AlternateRequest"
	_alternate_button.custom_minimum_size = Vector2(60, 60)
	_alternate_button.focus_mode = Control.FOCUS_NONE
	_alternate_button.set("shortcut_key", KEY_Q)
	_alternate_button.set("can_activate", _can_activate_interaction)
	_overlay.add_child(_alternate_button)
	_alternate_button.pressed.connect(func(): request_interaction(_alternate))
	_alternate_button.hide()
	_restart = InteractionButton.new()
	_restart.name = "Replay"
	_restart.set("kind", &"replay")
	_restart.set("can_activate", _can_activate_interaction)
	_restart.accessibility_name = "Replay opening"
	_restart.custom_minimum_size = Vector2(48, 48)
	_restart.add_theme_font_size_override("font_size", 24)
	_restart.focus_mode = Control.FOCUS_NONE
	_overlay.add_child(_restart)
	_restart.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_restart.offset_left = 16
	_restart.offset_right = 64
	_restart.offset_top = 76
	_restart.offset_bottom = 124
	_restart.pressed.connect(replay)
	_restart.hide()
	_caption.hide()
	photo_choices = preload("res://features/act_opening/photo_choices.gd").new()
	photo_choices.setup(self, _overlay)

func _can_activate_interaction() -> bool:
	return not _is_paused() and not _leaving

func _on_request_pressed() -> void:
	if not _can_activate_interaction():
		return
	if phase == &"wait":
		if photo_ready:
			photo_choices.open_picker()
		else:
			request_enter()
	else:
		request_interaction(_interaction)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if _is_paused():
		return
	if event is InputEventKey and event.pressed and (
		event.is_action_pressed("move_left") or event.is_action_pressed("move_right")
		or event.is_action_pressed("move_forward") or event.is_action_pressed("move_back")
	):
		if is_instance_valid(quiet):
			quiet.cancel_idle()
		if is_instance_valid(departure) and departure.look_weight > 0:
			departure.cancel_look()
			gameplay_camera.make_current()
	if event is InputEventMouseMotion or event is InputEventScreenDrag:
		if _focus_kind != &"" and _focus_time >= 0.65:
			_focus_blocked = true
			gameplay_camera.make_current()
		if is_instance_valid(departure) and departure.look_weight > 0:
			departure.cancel_look()
			gameplay_camera.make_current()
	if event is InputEventKey and event.pressed and not event.echo:
		if not continue_story and phase in [&"inside", &"home_complete", &"porch", &"departed"] and event.keycode == KEY_R:
			replay()
			get_viewport().set_input_as_handled()


func _add_road_support() -> void:
	var body := StaticBody3D.new()
	body.name = "DrivewaySupport"
	add_child(body)
	preload("res://levels/act_i/sunlit_hollow/paving.gd").support(body)
	for oval in [
		[Vector3(-11.77, 0.092, 11.78), Vector3(4.88, 0.10, 3.64)],
		[Vector3(-8, 0.12, 6), Vector3(5.4, 0.10, 4.9)],
		[Vector3(-1, 0.12, 10), Vector3(3.25, 0.10, 3.25)]
	]:
		var shape := CollisionShape3D.new()
		var hull := ConvexPolygonShape3D.new()
		var points := PackedVector3Array()
		for j in 32:
			var angle := TAU * j / 32
			for y in [-0.05, 0.05]:
				points.append(Vector3(cos(angle) * oval[1].x, y, sin(angle) * oval[1].z))
		hull.points = points
		shape.shape = hull
		shape.position = oval[0]
		body.add_child(shape)
	var car_shape := CollisionShape3D.new()
	var car_box := BoxShape3D.new()
	car_box.size = Vector3(1.9, 1.35, 4.1)
	car_shape.shape = car_box
	car_shape.position = Vector3(-8, 0.84, 5)
	body.add_child(car_shape)
	_parked_car_collision = car_shape

## Shared access to the actor during the home performance.
func player_position() -> Vector3:
	return runner.global_position

func player_transform() -> Transform3D:
	return runner.global_transform

func player_yaw() -> float:
	return runner.rotation.y

func player_skeleton() -> Skeleton3D:
	var skeletons: Array[Node] = runner.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null

func _configure_adaptive_appearance() -> void:
	var presenter := runner.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	if presenter and presenter.dive_gear:
		# Act I owns the native wardrobe visibility and never uses the dive set.
		var eyewear: Array[Node] = []
		presenter.dive_gear.use_wardrobe_eyewear(eyewear)
		presenter.dive_gear.hide()
	OUTFIT.hide_adventure_gear(runner)

	_add_adaptive_slip_ons()

func _add_adaptive_slip_ons() -> void:
	var rig: Skeleton3D = adaptive_actor.rig
	if rig == null:
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("a77a58")
	for side in ["_l", "_r"]:
		var idx := rig.find_bone("foot" + side)
		if idx < 0:
			continue
		var socket := BoneAttachment3D.new()
		rig.add_child(socket)
		socket.bone_name = "foot" + side
		var shoe := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.5
		mesh.height = 1.0
		shoe.mesh = mesh
		shoe.material_override = material
		shoe.name = "TravelShoe" + side
		socket.add_child(shoe)
		var rest := rig.get_bone_global_rest(idx)
		shoe.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0, -0.018, 0.038))
		shoe.scale = Vector3(0.19, 0.13, 0.32)
