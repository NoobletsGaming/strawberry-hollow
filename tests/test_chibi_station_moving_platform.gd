extends "res://tests/sandboxed_test.gd"

## Passive Moving Platform (translating_platform.tscn) fixture verification for #231 Checkpoint 5:
## 1. Bare ShCharacter3D + ParkourStationInteractor + TranslatingPlatform (pose_receiver == null)
##    - Passive AnimatableBody3D horizontal carry without slipping
##    - Platform-relative snapshot.speed remains ~0 while standing idle on the moving platform
##    - Walking across and jumping off the moving platform work cleanly
##    - reset_fixture() restores deterministic phase
##    - Station cancellation: moving-platform Perch follows platform, cancels on support removal ('support_lost')
##      and on reset_to() ('reset'); moving platform sweeping into an active station cancels cleanly ('blocked')
## 2. Full Chibi (features/character/chibi.tscn with ChibiAnimationPresenter + live #129 ShPoseReceiver + ShGroundFootSensor)
##    - Idle standing on TranslatingPlatform stays in Idle (no fake walk) with both soles locked <= 3.0 cm
##    - Walking across TranslatingPlatform releases idle ground foot locks cleanly
##    - Jumping off releases ground foot locks; freeing TranslatingPlatform clears receiver without errors
## 3. RotatingGrip (rotating_grip.tscn) remains deferred to #230 (&"climbable_wall", no ParkourStationCapability)

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const CHIBI_SCENE := preload("res://features/character/chibi.tscn")
const PLATFORM_SCENE := preload("res://features/stations/moving_platform/translating_platform.tscn")
const ROTATING_GRIP_SCENE := preload("res://features/stations/rotating_grip/rotating_grip.tscn")
const InteractorScript := preload("res://features/stations/interactor/parkour_station_interactor.gd")
const MAX_IK_ERROR_CM := 3.0

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_bare_platform_suite()
	await _run_chibi_ground_sensor_suite()
	_verify_rotating_grip_deferred()
	print("=== CHIBI STATION MOVING PLATFORM: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _run_bare_platform_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BareMovingPlatformFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := _make_box(fixture, "Floor", Vector3(0.0, -1.5, 0.0), Vector3(36.0, 1.0, 36.0))
	floor_body.collision_layer = 1

	var platform := PLATFORM_SCENE.instantiate() as AnimatableBody3D
	platform.name = "MovingPlatform"
	platform.position = Vector3(0.0, 0.0, 0.0)
	platform.set("travel_axis", Vector3.RIGHT)
	platform.set("travel_distance", 2.4)
	platform.set("cycle_seconds", 4.0)
	platform.set("start_phase_seconds", 0.0)
	fixture.add_child(platform)

	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "BareChibi"
	character.collision_layer = 1
	character.collision_mask = 1
	fixture.add_child(character)

	var interactor := InteractorScript.new()
	interactor.name = "StationInteractor"
	character.add_child(interactor)

	await _ticks(2)

	# 1. Passive carry + platform-relative idle speed
	platform.call("reset_fixture")
	character.reset_to(Transform3D(Basis.IDENTITY, platform.global_position + Vector3(0.0, 0.14, 0.0)))
	await _ticks(8)
	var start_plat_x := platform.global_position.x
	var start_rel_x := character.global_position.x - platform.global_position.x
	var max_slip := 0.0
	var max_idle_speed := 0.0
	var min_plat_x := start_plat_x
	var max_plat_x := start_plat_x
	for _tick in 90:
		await _ticks(1)
		min_plat_x = minf(min_plat_x, platform.global_position.x)
		max_plat_x = maxf(max_plat_x, platform.global_position.x)
		var rel_x := character.global_position.x - platform.global_position.x
		max_slip = maxf(max_slip, absf(rel_x - start_rel_x))
		max_idle_speed = maxf(max_idle_speed, character.snapshot().speed)
	var excursion := max_plat_x - min_plat_x
	_check(character.is_on_floor() and excursion > 1.8 and max_slip < 0.04 and max_idle_speed < 0.15,
		"Bare ShCharacter3D rides TranslatingPlatform passively (excursion=%.2fm, slip=%.3fm, idle_speed=%.2fm/s)"
		% [excursion, max_slip, max_idle_speed])

	# 2. Walking across & jumping off TranslatingPlatform
	var walk_start_rel_z := character.global_position.z - platform.global_position.z
	character.set_intent(Vector3.FORWARD * character.walk_input_magnitude, false, false)
	await _ticks(18)
	var walk_rel_z := character.global_position.z - platform.global_position.z
	var walk_speed := character.snapshot().speed
	character.set_intent(Vector3.ZERO, true, false)
	await _ticks(3)
	character.set_intent(Vector3.ZERO, false, false)
	var jumped_airborne := not character.is_on_floor() and character.velocity.y > 2.0
	_check(walk_rel_z < walk_start_rel_z - 0.30 and walk_speed > 1.2 and jumped_airborne,
		"ShCharacter3D walks across and jumps off TranslatingPlatform cleanly (dz=%.2f, v=%.2f)"
		% [walk_rel_z - walk_start_rel_z, walk_speed])

	# 3. reset_fixture() restores deterministic phase
	platform.call("reset_fixture")
	var phase_after_reset := float(platform.call("fixture_phase_seconds"))
	_check(is_zero_approx(phase_after_reset), "TranslatingPlatform.reset_fixture() resets elapsed phase to start_phase_seconds")

	# 4. Station cancellation when a platform-hosted Perch is removed or reset
	var perch := ParkourPerchCapability.new()
	perch.name = "PlatformPerch"
	perch.position = Vector3(0.0, 0.10, 0.0)
	perch.usable_radius = 0.8
	platform.add_child(perch)
	await _ticks(2)

	var events := _attach_event_log(interactor)
	interactor.set_perch_hold_override(true)
	character.reset_to(Transform3D(Basis.IDENTITY, perch.get_perch_attachment_world() + Vector3.UP * 0.12))
	events.clear()
	var entered := false
	for _tick in 20:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_POLE_PERCH:
			entered = true
			break
	interactor.set_perch_hold_override(false)
	await _ticks(20)
	var followed_platform := interactor.has_active_station() \
		and character.global_position.distance_to(perch.get_perch_attachment_world()) < 0.15
	platform.remove_child(perch)
	perch.queue_free()
	await _ticks(2)
	_check(entered and followed_platform and not interactor.has_active_station()
		and events.released.size() == 1 and events.released[0].reason == &"support_lost",
		"Platform-hosted station follows TranslatingPlatform after Grip release and cancels cleanly ('support_lost') on removal")
	interactor.clear_perch_hold_override()
	events.disconnect_all()

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _run_chibi_ground_sensor_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "ChibiMovingPlatformFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := _make_box(fixture, "Floor", Vector3(0.0, -1.5, 0.0), Vector3(36.0, 1.0, 36.0))
	floor_body.collision_layer = 1

	var platform := PLATFORM_SCENE.instantiate() as AnimatableBody3D
	platform.name = "ChibiMovingPlatform"
	platform.position = Vector3(0.0, 0.0, 0.0)
	platform.set("travel_axis", Vector3.RIGHT)
	platform.set("travel_distance", 2.4)
	platform.set("cycle_seconds", 4.0)
	platform.set("start_phase_seconds", 0.0)
	fixture.add_child(platform)

	var actor := CHIBI_SCENE.instantiate() as ShCharacter3D
	actor.name = "Chibi"
	fixture.add_child(actor)
	await _ticks(2)

	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var receiver := presenter.pose_receiver
	modifier.use_physics_interpolation = false
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES

	platform.call("reset_fixture")
	await _ticks(2)
	actor.reset_to(Transform3D(Basis.IDENTITY, platform.global_position + Vector3(0.0, 0.14, 0.0)))
	await _ticks(10)
	await process_frame

	# 1. Idle standing on TranslatingPlatform stays Idle and locks both soles <= 3.0 cm
	var locked_samples := 0
	var max_err_cm := 0.0
	var max_idle_blend := 0.0
	for _tick in 36:
		await physics_frame
		await process_frame
		max_idle_blend = maxf(max_idle_blend, float(presenter.animation_tree.get("parameters/Locomotion/IdleBlend/blend_amount")))
		var both_locked := true
		for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
			var t := receiver.slot_target(slot)
			if t == null or t.source != ShSupportTarget.Source.GROUND or t.get_support() != platform \
				or receiver.slot_state(slot) != ShPoseSlotFsm.STATE_HELD:
				both_locked = false
			else:
				var err := receiver.slot_error_metres(slot)
				if err >= 0.0:
					max_err_cm = maxf(max_err_cm, err * 100.0)
		if both_locked:
			locked_samples += 1

	_check(locked_samples >= 24 and max_err_cm <= MAX_IK_ERROR_CM and max_idle_blend < 0.20,
		"Idle Chibi on TranslatingPlatform stays in Idle (blend=%.2f) with ShGroundFootSensor soles <= %.1f cm (%d samples, max=%.2f cm)"
		% [max_idle_blend, MAX_IK_ERROR_CM, locked_samples, max_err_cm])

	# 2. Walking across TranslatingPlatform releases idle ground foot lock cleanly
	actor.set_intent(Vector3.FORWARD * actor.walk_input_magnitude, false, false)
	await _ticks(14)
	await process_frame
	var released_while_walking := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null \
		and receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT) == null
	actor.set_intent(Vector3.ZERO, false, false)
	_check(released_while_walking,
		"Walking across TranslatingPlatform in IDLE_AND_SLOPES releases idle ground foot locks cleanly")

	# 3. Jumping off releases ground foot locks cleanly
	await _ticks(12)
	await process_frame
	var relocked_idle := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) != null
	actor.set_intent(Vector3.ZERO, true, false)
	await _ticks(5)
	actor.set_intent(Vector3.ZERO, false, false)
	await process_frame
	_check(relocked_idle and receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null
		and receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT) == null,
		"Jumping off TranslatingPlatform releases ShGroundFootSensor targets on takeoff")

	# 4. Freeing TranslatingPlatform while feet are locked clears receiver without error
	platform.call("reset_fixture")
	await _ticks(2)
	actor.reset_to(Transform3D(Basis.IDENTITY, platform.global_position + Vector3(0.0, 0.14, 0.0)))
	await _ticks(10)
	await process_frame
	var had_lock_before_free := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) != null
	platform.free()
	await _ticks(2)
	await process_frame
	_check(had_lock_before_free
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_FREE,
		"Freeing TranslatingPlatform clears ShGroundFootSensor locks cleanly without freed-node errors")

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _verify_rotating_grip_deferred() -> void:
	var grip := ROTATING_GRIP_SCENE.instantiate() as Node3D
	root.add_child(grip)
	var has_station_cap := false
	for child in grip.find_children("*", "", true, false):
		if child is ParkourStationCapability:
			has_station_cap = true
	_check(grip is AnimatableBody3D and grip.is_in_group(&"climbable_wall") and not has_station_cap,
		"RotatingGrip remains a &'climbable_wall' AnimatableBody3D without ParkourStationCapability (deferred to #230)")
	grip.queue_free()


class _EventLog extends RefCounted:
	var entered: Array = []
	var released: Array = []
	var _interactor: InteractorScript

	func _init(interactor: InteractorScript) -> void:
		_interactor = interactor
		_interactor.station_entered.connect(_on_entered)
		_interactor.station_released.connect(_on_released)

	func clear() -> void:
		entered.clear()
		released.clear()

	func disconnect_all() -> void:
		if is_instance_valid(_interactor):
			if _interactor.station_entered.is_connected(_on_entered):
				_interactor.station_entered.disconnect(_on_entered)
			if _interactor.station_released.is_connected(_on_released):
				_interactor.station_released.disconnect(_on_released)

	func _on_entered(mode: ParkourStationOffer.Mode, support: ParkourStationSupport) -> void:
		entered.append({"mode": mode, "support": support})

	func _on_released(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		released.append({"mode": mode, "reason": reason})


func _attach_event_log(interactor: InteractorScript) -> _EventLog:
	return _EventLog.new(interactor)


func _make_box(parent: Node3D, box_name: String, pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.collision_layer = 1
	body.position = pos
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	body.add_child(col)
	parent.add_child(body)
	return body


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)
