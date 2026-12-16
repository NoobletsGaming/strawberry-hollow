extends "res://tests/sandboxed_test.gd"

const CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")

var _checks: int = 0
var _failures: int = 0
var _sync_launch_signals: int = 0
var _reentrant_callbacks: int = 0
var _reentrant_launch_result: bool = true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	root.add_child(world)
	_add_floor(world)
	await _ticks(3)

	await _test_grounded_upward_launch(world)
	await _test_launch_from_slide_and_roll(world)
	await _test_airborne_upward_and_downward_launch(world)
	await _test_reset_cancels_pending_launch(world)
	await _test_rejections(world)
	await _test_telemetry_getters(world)
	await _test_external_control_and_launch(world)
	await _test_external_control_end_and_reset(world)
	await _test_dampen_upward_velocity(world)

	world.queue_free()
	await process_frame

	print("=== SH_CHARACTER LAUNCH: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_grounded_upward_launch(world: Node3D) -> void:
	var character := _add_character(world, Vector3(0.0, 0.0, 0.0))
	await _ticks(4)
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY,
		"Grounded launch fixture starts in grounded locomotion state")
	_sync_launch_signals = 0
	var signal_probe := func(_state: ShCharacterSnapshot) -> void:
		_sync_launch_signals += 1
	character.motion_updated.connect(signal_probe)

	var start_y := character.global_position.y
	var launch_velocity := Vector3(3.2, 8.5, -1.5)
	var accepted := character.launch(launch_velocity)
	_check(accepted, "Upward launch from grounded state is accepted")
	_check(character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"Grounded launch transitions immediately to airborne state")
	_check(_sync_launch_signals == 0,
		"launch() does not emit motion_updated synchronously")
	character.motion_updated.disconnect(signal_probe)

	await physics_frame
	var launch_snap := character.snapshot()
	_check(not launch_snap.grounded and not character.is_on_floor(),
		"Upward launch lifts cleanly off the floor on the next physics tick")
	_check(character.global_position.y > start_y + 0.1,
		"Upward launch produces upward displacement on the launch tick")
	_check(absf(launch_snap.vertical_speed - launch_velocity.y) < 0.01,
		"Upward launch preserves full initial vertical speed without floor clamping or early gravity")
	_check(absf(character.last_pre_move_vertical_speed() - launch_velocity.y) < 0.01,
		"Pre-move vertical speed telemetry records the full launch vertical speed")
	_check(launch_snap.just_jumped,
		"Upward launch sets snapshot().just_jumped on the launch tick")
	_check(character.was_grounded_before_last_move(),
		"Launch tick from grounded still records was_grounded_before_last_move() == true")

	await physics_frame
	var follow_snap := character.snapshot()
	_check(not follow_snap.just_jumped,
		"just_jumped clears on the tick after the launch tick")
	_check(follow_snap.vertical_speed < launch_velocity.y - 0.1,
		"Gravity resumes normally on the tick after the launch tick")
	character.queue_free()


func _test_launch_from_slide_and_roll(world: Node3D) -> void:
	var slider := _add_character(world, Vector3(12.0, 0.0, 0.0))
	await _ticks(4)
	var standing_height := slider.get_standing_capsule_height()
	await _drive(slider, Vector3.RIGHT, false, false, 40)
	slider.set_intent(Vector3.RIGHT, false, true)
	await physics_frame
	_check(slider.get_locomotion_state_key() == ShCharacter3D.SLIDING_KEY and slider.snapshot().sliding,
		"Slide launch fixture enters sliding state")
	_check(absf(_capsule(slider).height - slider.slide_capsule_height) < 0.001,
		"Slide launch fixture starts with lowered capsule")

	var slide_launched := slider.launch(Vector3(0.0, 7.2, 0.0))
	_check(slide_launched, "launch() from sliding is accepted")
	_check(slider.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"launch() from sliding transitions immediately to airborne")
	_check(not slider.snapshot().sliding,
		"launch() from sliding cancels active slide")
	_check(absf(_capsule(slider).height - standing_height) < 0.001,
		"launch() from sliding restores standing capsule height when headroom is clear")
	var slide_y := slider.global_position.y
	await physics_frame
	_check(not slider.snapshot().grounded and slider.snapshot().just_jumped
		and slider.global_position.y > slide_y + 0.08,
		"launch() from sliding lifts upward cleanly on the next tick")
	slider.queue_free()

	var roller := _add_character(world, Vector3(24.0, 3.5, 0.0))
	roller.roll_buffer_window = 0.4
	await physics_frame
	for _tick in 60:
		if roller.global_position.y < 1.2 and roller.snapshot().vertical_speed < -4.0:
			break
		roller.set_intent(Vector3.FORWARD * 0.2, false, false)
		await physics_frame
	roller.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	var entered_roll := false
	for _tick in 30:
		if roller.get_locomotion_state_key() == ShCharacter3D.ROLLING_KEY:
			entered_roll = true
			break
		roller.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(entered_roll and roller.snapshot().rolling,
		"Roll launch fixture enters rolling state")
	_check(absf(_capsule(roller).height - roller.slide_capsule_height) < 0.001,
		"Roll launch fixture uses lowered capsule before launch")

	var roll_launched := roller.launch(Vector3(0.0, 7.6, 0.0))
	_check(roll_launched, "launch() from rolling is accepted")
	_check(roller.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"launch() from rolling transitions immediately to airborne")
	_check(not roller.snapshot().rolling,
		"launch() from rolling cancels active roll")
	_check(absf(_capsule(roller).height - roller.get_standing_capsule_height()) < 0.001,
		"launch() from rolling restores standing capsule height when headroom is clear")
	var roll_y := roller.global_position.y
	await physics_frame
	_check(not roller.snapshot().grounded and roller.snapshot().just_jumped
		and roller.global_position.y > roll_y + 0.08,
		"launch() from rolling lifts upward cleanly on the next tick")
	roller.queue_free()


func _test_airborne_upward_and_downward_launch(world: Node3D) -> void:
	var flyer := _add_character(world, Vector3(-12.0, 6.0, 0.0))
	await _ticks(6)
	_check(flyer.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY
		and flyer.snapshot().vertical_speed < 0.0,
		"Airborne launch fixture is falling in midair")

	var boost_accepted := flyer.launch(Vector3(2.0, 6.4, 0.0))
	_check(boost_accepted and flyer.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"Midair upward launch is accepted while airborne")
	await physics_frame
	var boost_snap := flyer.snapshot()
	_check(boost_snap.just_jumped and absf(boost_snap.vertical_speed - 6.4) < 0.01,
		"Midair upward launch sets just_jumped and applies full upward boost velocity")

	var down_accepted := flyer.launch(Vector3(0.0, -5.0, 0.0))
	_check(down_accepted and flyer.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"Midair downward launch is accepted while airborne")
	await physics_frame
	var down_snap := flyer.snapshot()
	_check(not down_snap.just_jumped,
		"Midair downward launch leaves just_jumped == false")
	_check(down_snap.vertical_speed < -5.0,
		"Midair downward launch applies downward velocity plus gravity")
	flyer.queue_free()


func _test_reset_cancels_pending_launch(world: Node3D) -> void:
	var character := _add_character(world, Vector3(-24.0, 0.0, 0.0))
	await _ticks(4)
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY,
		"Reset-cancel fixture starts grounded")
	character.set_intent(Vector3.FORWARD, true, true)
	await physics_frame
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(-24.0, 0.0, 0.0)))
	await _ticks(4)

	var launched := character.launch(Vector3(4.0, 9.0, 0.0))
	_check(launched, "Launch before immediate reset is accepted")
	var reset_pose := Transform3D(Basis.IDENTITY, Vector3(-24.0, 0.0, 0.0))
	character.reset_to(reset_pose)
	_check(character.velocity.is_zero_approx(),
		"reset_to() immediately after launch clears velocity")
	_check(not character.was_grounded_before_last_move()
		and is_zero_approx(character.last_pre_move_vertical_speed())
		and not character.was_jump_pressed_last_tick()
		and not character.was_slide_pressed_last_tick(),
		"reset_to() immediately after launch clears physics-tick telemetry")

	await physics_frame
	_check(not character.snapshot().just_jumped,
		"reset_to() cancels pending launch just_jumped flag before next tick")
	_check(absf(character.global_position.y) < 0.03 and character.snapshot().vertical_speed <= 0.01,
		"reset_to() cancels pending upward launch lift on the next tick")
	character.queue_free()


func _test_rejections(world: Node3D) -> void:
	var unready := CHARACTER_SCENE.instantiate() as ShCharacter3D
	_check(not unready.launch(Vector3(0.0, 5.0, 0.0)),
		"launch() rejects calls before the locomotion machine is initialized")
	_check(not unready.begin_external_control(),
		"begin_external_control() rejects calls before the locomotion machine is initialized")
	unready.free()

	var character := _add_character(world, Vector3(-36.0, 0.0, 0.0))
	await _ticks(4)
	var before_vel := character.velocity
	_check(not character.launch(Vector3(NAN, 5.0, 0.0)),
		"launch() rejects NAN vector components")
	_check(not character.launch(Vector3(0.0, INF, 0.0)),
		"launch() rejects +INF vector components")
	_check(not character.launch(Vector3(0.0, 0.0, -INF)),
		"launch() rejects -INF vector components")
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY
		and character.velocity.is_equal_approx(before_vel),
		"Rejected non-finite launches leave locomotion state and velocity unchanged")

	_reentrant_callbacks = 0
	_reentrant_launch_result = true
	character.motion_updated.connect(_on_reentrant_motion.bind(character), CONNECT_ONE_SHOT)
	await physics_frame
	_check(_reentrant_callbacks == 1,
		"Reentrant launch probe ran inside motion_updated")
	_check(not _reentrant_launch_result,
		"launch() rejects reentrant calls from inside a motion_updated callback")
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY
		and character.velocity.y <= 0.01,
		"Rejected reentrant launch does not mutate locomotion state or velocity")
	character.queue_free()


func _test_telemetry_getters(world: Node3D) -> void:
	var character := _add_character(world, Vector3(36.0, 0.0, 0.0))
	await _ticks(4)
	_check(absf(character.get_standing_capsule_radius() - 0.34) < 0.001,
		"get_standing_capsule_radius() reports the standing capsule radius")
	_check(absf(character.get_standing_capsule_height() - 1.36) < 0.001,
		"get_standing_capsule_height() reports the standing capsule height")
	var expected_standing_center := character.global_position + Vector3.UP * (character.get_standing_capsule_height() * 0.5)
	_check(character.get_capsule_center_world().is_equal_approx(expected_standing_center),
		"get_capsule_center_world() matches standing capsule midpoint")

	# Jump press edge and held telemetry
	var intent_dir := Vector3(0.6, 0.0, -0.8).normalized()
	character.set_intent(intent_dir, true, false)
	await physics_frame
	_check(character.was_grounded_before_last_move(),
		"was_grounded_before_last_move() is true on the jump takeoff tick")
	_check(absf(character.last_pre_move_vertical_speed() - character.jump_velocity) < 0.01,
		"last_pre_move_vertical_speed() matches jump_velocity on takeoff tick")
	_check(character.is_jump_held(),
		"is_jump_held() is true while jump input is held")
	_check(character.was_jump_pressed_last_tick(),
		"was_jump_pressed_last_tick() is true on the tick the jump edge was consumed")
	_check(not character.is_slide_held() and not character.was_slide_pressed_last_tick(),
		"Slide telemetry stays false when slide is not pressed")
	_check(character.get_intent_direction().is_equal_approx(intent_dir),
		"get_intent_direction() returns the queued horizontal intent direction")

	# Next tick with jump still held: edge clears, held stays true, grounded-before becomes false
	character.set_intent(intent_dir, true, true)
	await physics_frame
	_check(not character.was_grounded_before_last_move(),
		"was_grounded_before_last_move() is false on the airborne tick after takeoff")
	_check(character.is_jump_held() and not character.was_jump_pressed_last_tick(),
		"Held jump keeps is_jump_held() true while clearing was_jump_pressed_last_tick()")
	_check(character.is_slide_held() and character.was_slide_pressed_last_tick(),
		"Fresh slide press sets both is_slide_held() and was_slide_pressed_last_tick()")

	character.set_intent(Vector3.ZERO, false, true)
	await physics_frame
	_check(not character.is_jump_held() and not character.was_jump_pressed_last_tick(),
		"Releasing jump clears is_jump_held()")
	_check(character.is_slide_held() and not character.was_slide_pressed_last_tick(),
		"Holding slide keeps is_slide_held() true while clearing was_slide_pressed_last_tick()")

	# clear_intent() clears input telemetry immediately
	character.set_intent(Vector3.RIGHT, true, true)
	await physics_frame
	_check(character.was_jump_pressed_last_tick() and character.is_jump_held(),
		"Fresh jump press before clear_intent() sets telemetry")
	character.clear_intent()
	_check(not character.is_jump_held() and not character.was_jump_pressed_last_tick()
		and not character.is_slide_held() and not character.was_slide_pressed_last_tick()
		and character.get_intent_direction().is_zero_approx(),
		"clear_intent() clears held and last-tick button telemetry and intent direction")

	# Landing telemetry: falling from height captures pre-move vertical impact speed and was_grounded == false
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(36.0, 2.5, 0.0)))
	var landed := false
	var impact_pre_move_vy := 0.0
	var impact_was_grounded_before := true
	for _tick in 120:
		await physics_frame
		if character.is_on_floor():
			landed = true
			impact_pre_move_vy = character.last_pre_move_vertical_speed()
			impact_was_grounded_before = character.was_grounded_before_last_move()
			break
	_check(landed, "Telemetry fall fixture lands on the floor")
	_check(not impact_was_grounded_before,
		"On the landing tick, was_grounded_before_last_move() is false while is_on_floor() is true")
	_check(impact_pre_move_vy < -5.0,
		"On the landing tick, last_pre_move_vertical_speed() captures the pre-collision fall speed")

	# Capsule center tracks lowered slide capsule height
	await _drive(character, Vector3.RIGHT, false, false, 40)
	character.set_intent(Vector3.RIGHT, false, true)
	await physics_frame
	var expected_slide_center := character.global_position + Vector3.UP * (character.slide_capsule_height * 0.5)
	_check(character.snapshot().sliding
		and character.get_capsule_center_world().is_equal_approx(expected_slide_center),
		"get_capsule_center_world() tracks the lowered capsule center during a slide")

	# Reset clears all telemetry
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(36.0, 0.0, 0.0)))
	_check(not character.was_grounded_before_last_move()
		and is_zero_approx(character.last_pre_move_vertical_speed())
		and not character.is_jump_held()
		and not character.was_jump_pressed_last_tick()
		and not character.is_slide_held()
		and not character.was_slide_pressed_last_tick()
		and character.get_intent_direction().is_zero_approx()
		and character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"reset_to() clears all physics-tick and input telemetry and resets state to airborne")
	character.queue_free()


func _test_external_control_and_launch(world: Node3D) -> void:
	var character := _add_character(world, Vector3(48.0, 0.0, 0.0))
	await _ticks(4)
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY
		and not character.is_external_control_active(),
		"External control fixture starts grounded and inactive")

	_check(not character.step_external_motion(Vector3(48.0, -0.2, 0.0)),
		"step_external_motion() rejects calls when external control is inactive")
	_check(not character.end_external_control(),
		"end_external_control() returns false when external control is inactive")

	_check(character.begin_external_control(true),
		"begin_external_control() enters external control from grounded state")
	_check(character.is_external_control_active()
		and character.get_locomotion_state_key() == ShCharacter3D.EXTERNAL_KEY,
		"is_external_control_active() and state key report EXTERNAL_KEY")

	# Push below floor surface (y = -0.22) and verify no gravity or floor ejection occurs,
	# preparation_load and supported publish to snapshot, and button telemetry stays live.
	var dipped_pos := Vector3(48.0, -0.22, 0.0)
	var vel_hint := Vector3(0.0, -1.5, 0.0)
	var target_facing := Vector3.RIGHT
	_check(character.step_external_motion(dipped_pos, vel_hint, target_facing, 0.65, true),
		"step_external_motion() accepts valid target pose, hint, facing, load, and support")
	character.set_intent(Vector3.FORWARD, true, false)
	await physics_frame

	var ext_snap := character.snapshot()
	_check(character.global_position.is_equal_approx(dipped_pos),
		"External physics tick moves global_position directly without gravity or floor ejection")
	_check(absf(ext_snap.jump_anticipation - 0.65) < 0.001,
		"External physics tick publishes preparation_load as snapshot().jump_anticipation")
	_check(ext_snap.grounded,
		"External physics tick publishes snapshot().grounded == supported (true)")
	_check(absf(ext_snap.vertical_speed - vel_hint.y) < 0.001,
		"External physics tick publishes velocity_hint.y as vertical_speed")
	_check(not ext_snap.just_jumped,
		"External physics tick keeps just_jumped == false")
	_check(character.was_jump_pressed_last_tick() and character.is_jump_held(),
		"External control keeps jump press edge and held telemetry live")

	# Hold jump on second tick, toggle supported = false, verify edge clears while held stays true.
	var second_pos := Vector3(48.0, 1.4, 0.0)
	_check(character.step_external_motion(second_pos, Vector3.ZERO, Vector3.ZERO, 0.9, false),
		"step_external_motion() updates supported to false and preparation_load to 0.9")
	character.set_intent(Vector3.ZERO, true, false)
	await physics_frame
	var ext_snap_2 := character.snapshot()
	_check(character.global_position.is_equal_approx(second_pos),
		"External control holds arbitrary midair position without gravity")
	_check(not ext_snap_2.grounded and absf(ext_snap_2.jump_anticipation - 0.9) < 0.001,
		"External control updates snapshot().grounded == false and new preparation_load")
	_check(character.is_jump_held() and not character.was_jump_pressed_last_tick(),
		"External control clears jump press edge on the following tick while keeping held true")

	# Reject non-finite external motion inputs without corrupting stored values
	_check(not character.step_external_motion(Vector3(NAN, 0.0, 0.0)),
		"step_external_motion() rejects non-finite target_position")
	_check(not character.step_external_motion(second_pos, Vector3(0.0, INF, 0.0)),
		"step_external_motion() rejects non-finite velocity_hint")
	_check(not character.step_external_motion(second_pos, Vector3.ZERO, Vector3.ZERO, NAN),
		"step_external_motion() rejects non-finite preparation_load")

	# launch(vel, launch_pos) from EXTERNAL_KEY exits external control, repositions, clears anticipation, lifts
	var launch_pos := Vector3(48.0, 0.05, 0.0)
	var launch_vel := Vector3(1.5, 8.2, 0.0)
	character.set_intent(Vector3.ZERO, false, false)
	_check(character.launch(launch_vel, launch_pos),
		"launch(vel, launch_pos) from EXTERNAL_KEY is accepted")
	_check(not character.is_external_control_active()
		and character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"launch() from EXTERNAL_KEY exits external control into airborne")
	_check(character.global_position.is_equal_approx(launch_pos),
		"launch(vel, launch_pos) places body immediately at launch_pos")
	_check(is_zero_approx(character.snapshot().jump_anticipation),
		"launch() from EXTERNAL_KEY clears jump_anticipation immediately")

	await physics_frame
	var launch_snap := character.snapshot()
	_check(launch_snap.just_jumped and not launch_snap.grounded,
		"launch() from EXTERNAL_KEY sets just_jumped == true and leaves support")
	_check(character.global_position.y > launch_pos.y + 0.1
		and absf(launch_snap.vertical_speed - launch_vel.y) < 0.01,
		"launch() from EXTERNAL_KEY lifts upward from launch_pos with full vertical velocity")
	_check(is_zero_approx(launch_snap.jump_anticipation),
		"launch() from EXTERNAL_KEY keeps jump_anticipation cleared on launch tick")
	character.queue_free()


func _test_external_control_end_and_reset(world: Node3D) -> void:
	var character := _add_character(world, Vector3(-48.0, 0.0, 0.0))
	await _ticks(4)
	_check(character.begin_external_control(true),
		"end_external_control fixture enters external control")
	_check(character.step_external_motion(Vector3(-48.0, -0.15, 0.0), Vector3.ZERO, Vector3.ZERO, 0.5, true),
		"end_external_control fixture compresses below floor with preparation_load")
	await physics_frame

	var release_pos := Vector3(-48.0, 0.02, 0.0)
	_check(not character.end_external_control(Vector3(NAN, 0.0, 0.0), release_pos),
		"end_external_control() rejects non-finite release_velocity")
	_check(character.is_external_control_active(),
		"Rejected end_external_control() leaves external control active")

	_check(character.end_external_control(Vector3.ZERO, release_pos),
		"end_external_control(Vector3.ZERO, release_pos) exits external control")
	_check(not character.is_external_control_active()
		and character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"end_external_control() transitions to airborne before next physics resolution")
	_check(character.global_position.is_equal_approx(release_pos)
		and is_zero_approx(character.snapshot().jump_anticipation),
		"end_external_control() applies release_pos and clears jump_anticipation")

	await _ticks(3)
	var settled_snap := character.snapshot()
	_check(not settled_snap.just_jumped and settled_snap.grounded
		and character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY,
		"end_external_control() settles cleanly back onto floor without launching")

	# begin_external_control(true, start_pos) repositions immediately without a tick-1 speed spike
	var centered_pos := Vector3(-47.6, 0.25, 0.15)
	_check(character.begin_external_control(true, centered_pos),
		"begin_external_control(true, start_pos) enters external control with optional centering")
	_check(character.global_position.is_equal_approx(centered_pos),
		"begin_external_control(true, start_pos) repositions immediately on entry")
	_check(character.step_external_motion(centered_pos, Vector3.ZERO, Vector3.ZERO, 0.35, true),
		"step_external_motion() holds centered start_pos cleanly")
	await physics_frame
	var centered_snap := character.snapshot()
	_check(character.global_position.is_equal_approx(centered_pos)
		and is_zero_approx(centered_snap.speed)
		and centered_snap.grounded
		and absf(centered_snap.jump_anticipation - 0.35) < 0.001,
		"begin_external_control(true, start_pos) keeps first external tick speed at zero (speed=%.4f)" % centered_snap.speed)
	_check(character.end_external_control(Vector3.ZERO, Vector3(-48.0, 0.02, 0.0)),
		"end_external_control() exits cleanly after start_pos check")
	await _ticks(3)

	# begin_external_control() optional capsule_height + launch() compact_hold_seconds
	_check(character.begin_external_control(false, Vector3(-48.0, 0.5, 0.0), 0.92),
		"begin_external_control() accepts optional compact capsule_height")
	_check(absf(_capsule(character).height - 0.92) < 0.005,
		"begin_external_control() applies requested compact capsule_height (%.2f)" % _capsule(character).height)
	_check(character.launch(Vector3(0.0, 2.0, -3.0), Vector3.INF, 0.15),
		"launch() accepts optional compact_hold_seconds from external control")
	await _ticks(3)
	_check(absf(_capsule(character).height - 0.92) < 0.005,
		"launch(compact_hold_seconds) preserves compact capsule during hold window")
	await _ticks(12)
	_check(absf(_capsule(character).height - character.get_standing_capsule_height()) < 0.005,
		"launch(compact_hold_seconds) restores standing capsule once hold expires in clear space")
	await _ticks(4)

	# reset_to() during EXTERNAL_KEY clears external control and jump_anticipation
	_check(character.begin_external_control(true),
		"reset_to fixture enters external control")
	_check(character.step_external_motion(Vector3(-48.0, 0.5, 0.0), Vector3.ZERO, Vector3.ZERO, 0.8, true),
		"reset_to fixture sets non-zero preparation_load")
	await physics_frame
	_check(absf(character.snapshot().jump_anticipation - 0.8) < 0.001,
		"reset_to fixture observes preparation_load before reset")

	var reset_pose := Transform3D(Basis.IDENTITY, Vector3(-48.0, 0.0, 0.0))
	character.reset_to(reset_pose)
	_check(not character.is_external_control_active()
		and character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"reset_to() during EXTERNAL_KEY exits external control to airborne")
	_check(is_zero_approx(character.snapshot().jump_anticipation)
		and not character.snapshot().grounded,
		"reset_to() during EXTERNAL_KEY clears jump_anticipation and support flag")
	await _ticks(3)
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY
		and is_zero_approx(character.snapshot().jump_anticipation),
		"After reset_to() from EXTERNAL_KEY, standard physics settles cleanly on floor")
	character.queue_free()


func _test_dampen_upward_velocity(world: Node3D) -> void:
	var character := _add_character(world, Vector3(0.0, 0.0, 24.0))
	await _ticks(4)
	_check(character.get_locomotion_state_key() == ShCharacter3D.GROUNDED_KEY,
		"dampen_upward_velocity fixture starts grounded")
	_check(not character.dampen_upward_velocity(0.35),
		"dampen_upward_velocity() returns false when grounded")

	# Launch upward off the floor, then dampen while airborne and rising
	_check(character.launch(Vector3(0.0, 10.0, 0.0)),
		"dampen_upward_velocity fixture launches upward")
	await physics_frame
	_check(character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY
		and not character.is_on_floor() and absf(character.velocity.y - 10.0) < 0.01,
		"dampen_upward_velocity fixture is airborne and rising after launch tick")
	_check(not character.dampen_upward_velocity(NAN),
		"dampen_upward_velocity() rejects non-finite scale")
	_check(character.dampen_upward_velocity(0.35),
		"dampen_upward_velocity(0.35) succeeds while airborne and rising")
	_check(absf(character.velocity.y - 3.5) < 0.001,
		"dampen_upward_velocity(0.35) scales velocity.y from 10.0 to 3.5")

	# Midair launch followed immediately by dampen clears _jump_lift_pending_motion so gravity acts next tick
	_check(character.launch(Vector3(0.0, 8.0, 0.0)),
		"Midair launch before immediate dampen is accepted")
	_check(character.dampen_upward_velocity(0.5),
		"Immediate dampen after midair launch succeeds")
	_check(absf(character.velocity.y - 4.0) < 0.001,
		"Immediate dampen scales midair launch velocity.y from 8.0 to 4.0")
	await physics_frame
	_check(character.snapshot().vertical_speed < 3.95 and character.snapshot().vertical_speed > 0.0,
		"dampen_upward_velocity() clears pending lift so gravity acts on the next physics tick")

	# Wait until falling, then confirm dampen_upward_velocity returns false
	for _tick in 40:
		if character.velocity.y < -0.5:
			break
		await physics_frame
	var falling_vy := character.velocity.y
	_check(falling_vy < -0.5 and character.get_locomotion_state_key() == ShCharacter3D.AIRBORNE_KEY,
		"dampen_upward_velocity fixture is airborne and falling")
	_check(not character.dampen_upward_velocity(0.35),
		"dampen_upward_velocity() returns false when airborne and falling")
	_check(absf(character.velocity.y - falling_vy) < 0.001,
		"Rejected dampen_upward_velocity() leaves falling velocity unchanged")
	character.queue_free()


func _on_reentrant_motion(_state: ShCharacterSnapshot, character: ShCharacter3D) -> void:
	_reentrant_callbacks += 1
	_reentrant_launch_result = character.launch(Vector3(0.0, 9.0, 0.0))


func _drive(character: ShCharacter3D, direction: Vector3, jump: bool, slide: bool, count: int) -> void:
	for _tick in count:
		character.set_intent(direction, jump, slide)
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _add_character(parent: Node3D, pose: Vector3) -> ShCharacter3D:
	var character := CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.position = pose
	parent.add_child(character)
	return character


func _capsule(character: ShCharacter3D) -> CapsuleShape3D:
	return (character.get_node("CollisionShape3D") as CollisionShape3D).shape as CapsuleShape3D


func _add_floor(parent: Node3D) -> void:
	var floor_body := StaticBody3D.new()
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(120.0, 1.0, 120.0)
	collision.shape = shape
	floor_body.add_child(collision)
	parent.add_child(floor_body)
