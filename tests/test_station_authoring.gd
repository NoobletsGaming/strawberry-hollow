extends "res://tests/sandboxed_test.gd"

## Saves and reloads the Inspector-authored fixture, then exercises the actual
## Chibi runner's perch and overlapping trampoline/perch offers with desktop
## and simulated landscape touch input.

const FIXTURE := preload("res://tests/fixtures/station_capabilities/station_authoring_playtest.tscn")
const RUNNER_SCENE_PATH := "res://features/character/chibi_player.tscn"
const PERCH_SCRIPT := preload("res://addons/sh_stations/perch/parkour_perch_capability.gd")
const TRAMPOLINE_SCRIPT := preload("res://addons/sh_stations/trampoline/parkour_trampoline_capability.gd")
const REGISTRY_SCRIPT := preload("res://addons/sh_stations/core/parkour_station_registry.gd")
const ROUND_TRIP_PATH := "user://station_authoring_playtest_round_trip.tscn"
const START_POSITION := Vector3(0.0, 0.64, 1.1)
const MULTI_START_POSITION := Vector3(4.0, 0.64, 1.1)
const BACK_START_POSITION := Vector3(0.0, 0.64, -2.4)
const FRONT_BRAKE_Z := 0.65
const BACK_BRAKE_Z := -1.65
const FRONT_JUMP_APPROACH_FRAMES := 15
const BACK_JUMP_APPROACH_FRAMES := 7
const PERCH_STATE := "PolePerch"

var _fixture: Node3D
var _runner: ChibiPlayer
var _interactor: ChibiStationInteractor
var _hud: TouchControlsHUD
var _failures := 0
var _initial_window_size := Vector2i(1280, 720)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_initial_window_size = root.size
	var save_error := ResourceSaver.save(FIXTURE, ROUND_TRIP_PATH)
	if not _check(save_error == OK, "The authoring fixture can be saved to user://."):
		quit(1)
		return

	var saved_scene := ResourceLoader.load(
		ROUND_TRIP_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE
	) as PackedScene
	if not _check(saved_scene != null, "The saved fixture reloads as a PackedScene."):
		quit(1)
		return

	_fixture = saved_scene.instantiate() as Node3D
	if not _check(_fixture != null, "The reloaded fixture instantiates."):
		quit(1)
		return
	root.add_child(_fixture)
	current_scene = _fixture
	await process_frame
	await physics_frame
	await physics_frame

	_runner = _fixture.get_node_or_null("Player") as ChibiPlayer
	if not _check(_runner != null, "The fixture uses the production ChibiPlayer scene."):
		_finish()
		return
	_interactor = ChibiStationInteractor.new()
	_interactor.name = "StationInteractor"
	_interactor.character_path = NodePath("../Chibi")
	_runner.add_child(_interactor)
	_hud = TouchControlsHUD.new()
	_fixture.add_child(_hud)
	_hud.bind_adaptive_player(_runner)
	_check(_runner.scene_file_path == RUNNER_SCENE_PATH,
		"The playtest uses the actual ChibiPlayer scene without a test runner substitute.")
	_check(_runner.get_node("../OrdinaryPerchBody") is StaticBody3D,
		"The single perch is attached to ordinary StaticBody3D geometry.")
	_check(_fixture.get_node("OrdinaryPerchBody").get_script() == null,
		"The ordinary perch body has no station root script.")
	_check(_fixture.get_node("MultiCapabilityBody").get_script() == null,
		"The multi-capability body also has no station root script.")
	_check_authored_configuration()
	_check_registry_and_supports()

	await _exercise_rejected_direction(false)
	await _exercise_rejected_direction(true)
	await _exercise_perch_route(false)
	await _exercise_perch_route(true)
	await _exercise_multi_capability_route(false)
	await _exercise_multi_capability_route(true)
	_finish()


func _check_authored_configuration() -> bool:
	var ordinary := _fixture.get_node("OrdinaryPerchBody/PerchCapability") as ParkourPerchCapability
	var multi_perch := _fixture.get_node("MultiCapabilityBody/PerchCapability") as ParkourPerchCapability
	var multi_trampoline := _fixture.get_node(
		"MultiCapabilityBody/TrampolineCapability"
	) as ParkourTrampolineCapability
	if not _check(ordinary != null and multi_perch != null and multi_trampoline != null,
		"The reloaded scene contains the authored perch and trampoline capability nodes."):
		return false
	return _check(is_equal_approx(ordinary.usable_radius, 0.36)
		and is_equal_approx(ordinary.height_tolerance, 0.12)
		and ordinary.allowed_approach_directions == ParkourPerchCapability.ApproachDirection.FRONT
		and ordinary.position.distance_to(Vector3(0.0, 0.6, 0.0)) < 0.001
		and is_equal_approx(absf(ordinary.rotation.y), PI)
		and ordinary.allow_hop_to and ordinary.allow_hop_from
		and multi_trampoline.priority == 10
		and multi_perch.priority < multi_trampoline.priority,
		"Saved anchor transform, dimensions, direction, hop settings and overlap priority are restored.")


func _check_registry_and_supports() -> bool:
	var ordinary_body := _fixture.get_node("OrdinaryPerchBody") as StaticBody3D
	var multi_body := _fixture.get_node("MultiCapabilityBody") as StaticBody3D
	var ordinary := _fixture.get_node("OrdinaryPerchBody/PerchCapability") as ParkourPerchCapability
	var multi_perch := _fixture.get_node("MultiCapabilityBody/PerchCapability") as ParkourPerchCapability
	var multi_trampoline := _fixture.get_node(
		"MultiCapabilityBody/TrampolineCapability"
	) as ParkourTrampolineCapability
	var registry: ParkourStationRegistry = REGISTRY_SCRIPT.get_for_scene(_fixture)
	var ordinary_bound: Array[Node] = []
	var multi_bound: Array[Node] = []
	if registry != null:
		ordinary_bound = registry.get_capabilities_for_body(ordinary_body)
		multi_bound = registry.get_capabilities_for_body(multi_body)
	return _check(registry != null and registry.get_capabilities().size() == 3,
		"All three capability nodes join the loaded scene's registry automatically.") \
		and _check(ordinary_bound.has(ordinary) and multi_bound.has(multi_perch)
			and multi_bound.has(multi_trampoline) and multi_bound.size() == 2
			and ordinary_bound.size() == 1,
		"The scene registry maps each capability to its nearest ancestor body without PackedScene metadata.")


func _exercise_perch_route(use_touch: bool) -> void:
	var label := "touch" if use_touch else "desktop"
	_set_layout(use_touch)
	await _reset_runner(START_POSITION)
	if not await _walk_and_brake(use_touch, Vector2.UP, FRONT_BRAKE_Z):
		_check(false, "%s input walks Chibi to the front of the approach step." % label)
		return
	_check(_runner.chibi.is_on_floor(), "%s braking leaves Chibi on the approach step." % label)

	_set_grip(use_touch, true)
	_set_move(use_touch, Vector2.UP)
	await _press_jump(use_touch)
	await _ticks(FRONT_JUMP_APPROACH_FRAMES)
	_set_move(use_touch, Vector2.ZERO)
	var perched := await _wait_for_state(PERCH_STATE, 100)
	await _ticks(12)
	var anchor := _fixture.get_node("OrdinaryPerchBody/PerchCapability") as Node3D
	_check(perched and _interactor.get_active_mode() == ParkourStationOffer.Mode.PERCH
		and _runner.chibi.global_position.distance_to(anchor.global_position) < 0.18,
		"%s approach enters and holds the Inspector-authored perch on ordinary geometry." % label)
	if not perched:
		return

	await _press_jump(use_touch)
	var left_perch := await _wait_until_not_state(PERCH_STATE, 20)
	_check(left_perch, "%s Jump leaves the perch through Chibi's existing controls." % label)
	await _ticks(3)


func _exercise_rejected_direction(use_touch: bool) -> void:
	var label := "touch" if use_touch else "desktop"
	_set_layout(use_touch)
	await _reset_runner(BACK_START_POSITION)
	if not await _walk_and_brake(use_touch, Vector2.DOWN, BACK_BRAKE_Z):
		_check(false, "%s input reaches the restricted side." % label)
		return

	_set_grip(use_touch, true)
	_set_move(use_touch, Vector2.DOWN)
	await _press_jump(use_touch)
	await _ticks(BACK_JUMP_APPROACH_FRAMES)
	_set_move(use_touch, Vector2.ZERO)
	var entered := false
	for _frame in 90:
		await physics_frame
		entered = entered or _interactor.get_active_mode() == ParkourStationOffer.Mode.PERCH
	_set_move(use_touch, Vector2.ZERO)
	_check(not entered,
		"%s approach from the unconfigured side cannot enter the front-only perch." % label)
	await _ticks(3)


func _exercise_multi_capability_route(use_touch: bool) -> void:
	var label := "touch" if use_touch else "desktop"
	_set_layout(use_touch)
	await _reset_runner(MULTI_START_POSITION)
	if not await _walk_and_brake(use_touch, Vector2.UP, FRONT_BRAKE_Z):
		_check(false, "%s input reaches the multi-capability approach step." % label)
		return
	# Drop onto the shared surface so both landing capabilities receive the
	# same contact. Holding Grip during the jump would allow an airborne perch
	# to attract before the landing offers are generated.
	_clear_input()
	_runner.travel_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 1.8, -0.5)))
	_runner.chibi.velocity = Vector3.DOWN * 4.0
	# Let the previous floor contact expire before arming Grip. Both offers
	# become eligible just before the first landing collision.
	for _frame in 12:
		await physics_frame
		var body := _runner.chibi
		var dt := 1.0 / Engine.physics_ticks_per_second
		var next_y := body.global_position.y + (body.velocity.y - body.gravity * dt) * dt
		if not body.is_on_floor() and next_y <= 1.2:
			break
	_set_grip(use_touch, true)
	var perch := _fixture.get_node("MultiCapabilityBody/PerchCapability") as ParkourPerchCapability
	var trampoline := _fixture.get_node("MultiCapabilityBody/TrampolineCapability") as ParkourTrampolineCapability
	var contact := _interactor.capture_station_contact(
		ParkourStationContact.Opportunity.LANDING, -4.0, false
	)
	# Sample the expected landing position for the two offer checks.
	contact.actor_position.y = 1.2
	contact.support_body = _fixture.get_node("MultiCapabilityBody") as PhysicsBody3D
	_check(_interactor.is_grip_hold_pressed() and perch.make_landing_offer(contact) != null
		and trampoline.make_landing_offer(contact) != null,
		"%s landing presents both authored offers while Grip is held." % label)
	var entered_modes: Array[int] = []
	var on_enter := func(mode: ParkourStationOffer.Mode, _support: ParkourStationSupport):
		entered_modes.append(mode)

	_interactor.station_entered.connect(on_enter)
	var bounced := [false]
	var on_bounce := func(): bounced[0] = true
	trampoline.bounce_accepted.connect(on_bounce)
	for _frame in 90:
		await physics_frame
		if bounced[0]:
			break
	_interactor.station_entered.disconnect(on_enter)
	trampoline.bounce_accepted.disconnect(on_bounce)
	_check(bounced[0] and not entered_modes.has(ParkourStationOffer.Mode.PERCH),
		"%s overlapping perch and trampoline offers choose the authored higher-priority trampoline." % label)
	await _ticks(3)


func _walk_and_brake(use_touch: bool, direction: Vector2, threshold_z: float) -> bool:
	_set_move(use_touch, direction)
	var reached := false
	for _frame in 100:
		await physics_frame
		if (direction.y < 0.0 and _runner.chibi.global_position.z <= threshold_z) \
			or (direction.y > 0.0 and _runner.chibi.global_position.z >= threshold_z):
			reached = true
			break
	if not reached or not _runner.chibi.is_on_floor():
		_set_move(use_touch, Vector2.ZERO)
		return false
	_set_move(use_touch, Vector2.ZERO)
	for _frame in 30:
		await physics_frame
		var planar_speed := Vector2(_runner.chibi.velocity.x, _runner.chibi.velocity.z).length()
		if planar_speed <= 0.8:
			return _runner.chibi.is_on_floor()
	return false


func _press_jump(use_touch: bool) -> void:
	_set_jump(use_touch, true)
	await _ticks(2)
	_set_jump(use_touch, false)


func _set_layout(use_touch: bool) -> void:
	if use_touch:
		root.size = Vector2i(844, 390)
		_hud.set_touch_visible(true)
	else:
		root.size = _initial_window_size
		_hud.set_touch_visible(false)


func _reset_runner(position: Vector3) -> void:
	_clear_input()
	_interactor.release_active_station()
	_runner.travel_to(Transform3D(Basis.IDENTITY, position))
	_runner.orient_camera_to(Transform3D.IDENTITY)
	await _ticks(4)


func _set_move(use_touch: bool, value: Vector2) -> void:
	if use_touch:
		_runner.set_touch_move(value)
		return
	for action: StringName in [&"move_left", &"move_right", &"move_forward", &"move_back"]:
		Input.action_release(action)
	if value.y < -0.1:
		Input.action_press(&"move_forward")
	elif value.y > 0.1:
		Input.action_press(&"move_back")
	if value.x < -0.1:
		Input.action_press(&"move_left")
	elif value.x > 0.1:
		Input.action_press(&"move_right")


func _set_grip(use_touch: bool, pressed: bool) -> void:
	if use_touch:
		_hud.chibi_input.call("set_touch_grip", pressed)
	else:
		var event := InputEventKey.new()
		event.keycode = KEY_SHIFT
		event.physical_keycode = KEY_SHIFT
		event.location = KEY_LOCATION_LEFT
		event.pressed = pressed
		root.push_input(event)


func _set_jump(use_touch: bool, pressed: bool) -> void:
	if use_touch:
		_runner.set_touch_actions(pressed, false)
	elif pressed:
		Input.action_press(&"jump")
	else:
		Input.action_release(&"jump")


func _clear_input() -> void:
	if _interactor != null:
		_interactor.set_touch_perch_hold(false)
		var event := InputEventKey.new()
		event.keycode = KEY_SHIFT
		event.physical_keycode = KEY_SHIFT
		event.location = KEY_LOCATION_LEFT
		event.pressed = false
		root.push_input(event)
	if _runner != null:
		_runner.set_touch_move(Vector2.ZERO)
		_runner.set_touch_actions(false, false)
	for action: StringName in [
		&"move_left", &"move_right", &"move_forward", &"move_back", &"jump",
	]:
		Input.action_release(action)


func _wait_for_state(state: String, frame_limit: int) -> bool:
	for _frame in frame_limit:
		if _interactor.get_active_mode() == ParkourStationOffer.Mode.PERCH:
			return true
		await physics_frame
	return _interactor.get_active_mode() == ParkourStationOffer.Mode.PERCH


func _wait_until_not_state(state: String, frame_limit: int) -> bool:
	for _frame in frame_limit:
		if _interactor.get_active_mode() != ParkourStationOffer.Mode.PERCH:
			return true
		await physics_frame
	return _interactor.get_active_mode() != ParkourStationOffer.Mode.PERCH


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame


func _finish() -> void:
	_clear_input()
	root.size = _initial_window_size
	if is_instance_valid(_fixture):
		_fixture.queue_free()
	await process_frame
	if FileAccess.file_exists(ROUND_TRIP_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ROUND_TRIP_PATH))
	print("test_station_authoring finished with %d failures" % _failures)
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	_failures += 1
	push_error(message)
	return false
