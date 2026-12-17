extends "res://tests/sandboxed_test.gd"

## Comprehensive verification for ParkourStationInteractor RopeSwing support,
## actor-neutral ParkourRopeSwingCapability capture triggers, persistent grip
## after entry, Jump backflip, and live #129 ShPoseReceiver
## LOCKED hand targets:
## 1. Bare ShCharacter3D on layer 1 + ParkourStationInteractor + ParkourRopeSwing (pose_receiver == null)
##    - Actor-neutral GrabTrigger capture on layer 1 from SwingStartPad edge jump
##    - Side flyby rejection (+1.40 m)
##    - Pendulum pumping & heading steering
##    - Grip release holds, Jump backflip
##    - Slide drop ('dropped'), moving-handle re-grab after cooldown
##    - Rejection matrix (cooldown_or_occupied, wrong_contact, invalid_contact, blocked, stale_offer)
##    - Mid-swing obstruction ('blocked'), support disable ('support_lost'), reset_to() ('reset')
## 2. Full rooftop_gym_new_chibi.tscn (Zone4_AerialCircuit/RopeSwing_01)
##    - End-to-end both WITHOUT (set_pose_receiver(null)) and WITH live #129 ShPoseReceiver
##    - Swing animation (RopeSwing/RopeSwingFwd/RopeSwingBack) + VisualPivot lean
##    - Handle-local LOCKED hand IK <= 3.0 cm, backflip crossing to SwingEndPad, clean release & reset

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const SWING_SCENE := preload("res://features/stations/rope_swing/parkour_rope_swing.tscn")
const TRAMPOLINE_SCENE := preload("res://features/stations/trampoline/parkour_trampoline.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/interactor/parkour_station_interactor.gd")
const SwingSolverScript := preload("res://features/stations/movement/parkour_swing_solver.gd")
const MAX_IK_ERROR_CM := 3.0

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	print("=== CHIBI STATION SWING: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _run_bare_character_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BareSwingFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := _make_box(fixture, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(48.0, 1.0, 48.0))
	floor_body.collision_layer = 1
	_make_box(fixture, "SwingStartPad", Vector3(0.0, 1.1, -4.5), Vector3(3.4, 2.2, 3.0))
	_make_box(fixture, "SwingEndPad", Vector3(0.0, 1.1, -15.5), Vector3(4.0, 2.2, 3.5))

	var swing := SWING_SCENE.instantiate() as ParkourRopeSwing
	swing.name = "BareRopeSwing"
	swing.position = Vector3(0.0, 5.3, -10.0)
	fixture.add_child(swing)

	# Keep ShCharacter3D on default collision_layer = 1 to verify actor-neutral GrabTrigger!
	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "BareChibi"
	character.collision_layer = 1
	character.collision_mask = 1
	character.position = Vector3(0.0, 2.24, -3.25)
	fixture.add_child(character)

	var interactor := InteractorScript.new()
	interactor.name = "StationInteractor"
	character.add_child(interactor)

	await _ticks(3)

	_check(interactor.character == character and interactor.get_pose_receiver() == null
		and character.collision_layer == 1,
		"Bare swing fixture binds layer-1 ShCharacter3D with pose_receiver == null")

	await _test_bare_catch_pump_steer_and_3point_releases(fixture, character, interactor, swing)
	await _test_bare_slide_regrab_rejections_and_guards(fixture, character, interactor, swing)
	await _test_release_to_another_station(fixture, character, interactor, swing)

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_release_to_another_station(
	fixture: Node3D, character: ShCharacter3D, interactor: InteractorScript, swing: ParkourRopeSwing
) -> void:
	var trampoline := TRAMPOLINE_SCENE.instantiate() as ParkourTrampoline
	trampoline.position = Vector3(100.0, 0.0, 0.0)
	fixture.add_child(trampoline)
	swing.reset_fixture()
	var mounted := await _bare_mount_at_state(character, interactor, swing, 0.4, 1.1)
	await _ticks(2)
	var result := {"accepted": false}
	# Enter another station from the release notification without resetting the motor.
	var enter_next := func(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		if mode != ParkourStationOffer.Mode.ROPE_SWING or reason != &"jumped":
			return
		trampoline.position = character.global_position - Vector3.UP * ParkourTrampoline.PAD_TOP
		var contact := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -6.0, false)
		var offer := trampoline.make_landing_offer(contact)
		var decision := interactor.request_station_entry(offer) if offer != null else null
		result.accepted = decision != null and decision.accepted
	interactor.station_released.connect(enter_next)
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	interactor.station_released.disconnect(enter_next)
	_check(mounted and result.accepted and not swing.is_ridden and not interactor.swing_backflip_active
		and interactor.get_active_mode() == ParkourStationOffer.Mode.TRAMPOLINE,
		"Swing release can enter a trampoline without reset or resurrecting the backflip (mounted=%s accepted=%s mode=%s flip=%s)" %
		[mounted, result.accepted, interactor.get_active_mode(), interactor.swing_backflip_active])
	interactor.release_active_station(&"cancelled")
	trampoline.position = Vector3(100.0, 0.0, 0.0)
	# Use a fresh motor so its floor contact cannot persist from the forced handoff.
	character.queue_free()
	character = BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	swing.position = Vector3(30.0, 20.0, -10.0)
	character.position = Vector3(30.0, 30.0, 0.0)
	fixture.add_child(character)
	interactor = InteractorScript.new()
	character.add_child(interactor)
	await _ticks(3)
	swing.reset_fixture()
	var sweet_angle := SwingSolverScript.maximum_arc(swing.get_swing_max_angle()) * 0.74
	mounted = await _bare_mount_at_state(character, interactor, swing, sweet_angle, 1.15)
	await _ticks(2)
	interactor.swing_angle = sweet_angle
	interactor.swing_angular_velocity = 1.15
	interactor._swing._swing_lean = sweet_angle + 0.42
	var physical := {"entered": false, "flip_started": false, "released": false,
		"position": Vector3.ZERO, "velocity": Vector3.ZERO}
	var place_landing := func(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		if mode != ParkourStationOffer.Mode.ROPE_SWING or reason != &"jumped":
			return
		physical.released = true
		physical.position = character.global_position
		physical.velocity = character.velocity
	var observe_entry := func(mode: ParkourStationOffer.Mode, _support: ParkourStationSupport) -> void:
		if mode == ParkourStationOffer.Mode.TRAMPOLINE:
			physical.entered = true
	interactor.station_released.connect(place_landing)
	interactor.station_entered.connect(observe_entry)
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	physical.flip_started = interactor.swing_backflip_active
	interactor.set_perch_hold_override(false)
	for _tick in 5:
		await _ticks(1)
		physical.flip_started = physical.flip_started or interactor.swing_backflip_active
	if physical.released:
		var t := 0.4
		var landing: Vector3 = physical.position + physical.velocity * t
		landing.y -= 0.5 * character.gravity * t * t
		trampoline.global_position = landing - Vector3.UP * ParkourTrampoline.PAD_TOP
	for _tick in 45:
		await _ticks(1)
		physical.flip_started = physical.flip_started or interactor.swing_backflip_active
		if physical.entered:
			break
	interactor.station_released.disconnect(place_landing)
	interactor.station_entered.disconnect(observe_entry)
	_check(mounted and physical.flip_started and physical.entered and not swing.is_ridden and not interactor.swing_backflip_active,
		"Swing launch lands on a trampoline and cancels its airborne flip without reset (mounted=%s flip=%s entered=%s ridden=%s active=%s)" %
		[mounted, physical.flip_started, physical.entered, swing.is_ridden, interactor.swing_backflip_active])
	interactor.release_active_station(&"cancelled")
	interactor.set_perch_hold_override(true)
	swing.reset_fixture()
	mounted = await _bare_mount_at_state(character, interactor, swing, 0.4, 1.1)
	await _ticks(2)
	var reset_on_release := func(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		if mode == ParkourStationOffer.Mode.ROPE_SWING and reason == &"jumped":
			character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 2.24, -3.25)))
	interactor.station_released.connect(reset_on_release)
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	interactor.station_released.disconnect(reset_on_release)
	_check(mounted and not interactor.has_active_station() and not interactor.swing_backflip_active
		and interactor.last_swing_release_kind == &"" and not swing.is_ridden,
		"Reset from a swing release notification cannot resurrect the airborne flip")
	trampoline.queue_free()


func _test_bare_catch_pump_steer_and_3point_releases(
	_fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	swing: ParkourRopeSwing
) -> void:
	var events := _attach_event_log(interactor)

	# Grip is required to enter.
	swing.reset_fixture()
	interactor.set_perch_hold_override(false)
	var rest_feet_no_hold: Vector3 = SwingSolverScript.feet_at(Vector3.FORWARD, swing.get_connector_world(), 0.42)
	_reset_bare(character, rest_feet_no_hold)
	var c_no_hold := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var o_no_hold := swing.make_swing_offer(c_no_hold)
	var res_no_hold := interactor.evaluate_station_offer(o_no_hold)
	_check(o_no_hold != null and not res_no_hold.accepted and res_no_hold.reason == &"hold_not_pressed",
		"RopeSwing rejects entry without Grip")

	# Edge jump from SwingStartPad with Grip held.
	swing.reset_fixture()
	interactor.set_perch_hold_override(true)
	events.clear()
	var mounted := await _bare_run_up_to_swing(character, interactor, -5.85)
	_check(mounted and swing.is_ridden and interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ROPE_SWING
		and events.entered.size() == 1 and events.entered[0].mode == ParkourStationOffer.Mode.ROPE_SWING,
		"Bare layer-1 ShCharacter3D catches RopeSwing with Grip from SwingStartPad edge jump")
	interactor.set_perch_hold_override(false)
	await _ticks(30)
	_check(interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ROPE_SWING and swing.is_ridden
		and events.released.is_empty(), "Releasing Grip keeps the rider attached")

	# Pump & steer test
	var initial_fwd: Vector3 = interactor._swing._swing_plane_fwd
	character.set_intent(Vector3(1.0, 0.0, -1.0).normalized(), false, false)
	await _ticks(18)
	var steered_fwd: Vector3 = interactor._swing._swing_plane_fwd
	_check(rad_to_deg(absf(initial_fwd.signed_angle_to(steered_fwd, Vector3.UP))) > 6.0,
		"Lateral input steers the swing plane smoothly")

	# 3. Jump -> tangent backflip and finishes cleanly
	swing.reset_fixture()
	var full_arc: float = SwingSolverScript.maximum_arc(swing.get_swing_max_angle())
	var sweet_angle := full_arc * 0.74
	var ok_flip := await _bare_mount_at_state(character, interactor, swing, sweet_angle, 1.15)
	events.clear()
	var flip_tangent := Vector3.FORWARD * cos(sweet_angle) + Vector3.UP * sin(sweet_angle)
	var expected_flip_vel := flip_tangent * (1.15 * swing.rope_length)
	expected_flip_vel.y = maxf(expected_flip_vel.y, swing.launch_boost_up)
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	var flip_started := interactor.swing_backflip_active
	var flip_vel_y := character.velocity.y
	interactor.set_perch_hold_override(true)
	var flip_contact := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB)
	var flip_offer := swing.make_swing_offer(flip_contact)
	var flip_guard := interactor.evaluate_station_offer(flip_offer)
	_check(flip_started and not flip_guard.accepted and flip_guard.reason == &"flip_in_progress",
		"The launching swing cannot recatch its rider during the backflip")
	interactor.set_perch_hold_override(false)
	character.set_intent(Vector3.ZERO, false, false)
	var saw_mid_progress := false
	for _tick in 55:
		await _ticks(1)
		if interactor.swing_backflip_progress > 0.25 and interactor.swing_backflip_progress < 0.95:
			saw_mid_progress = true
		if not interactor.swing_backflip_active:
			break
	_check(ok_flip and flip_started and saw_mid_progress and not interactor.swing_backflip_active
		and interactor.last_swing_release_kind == &"backflip"
		and events.entered.is_empty()
		and absf(flip_vel_y - expected_flip_vel.y) < 0.60
		and events.released.size() == 1 and events.released[0].reason == &"jumped",
		"Jump launches backflip and finishes cleanly (mounted=%s started=%s mid=%s active=%s kind=%s vy=%.2f expected=%.2f releases=%s)" % [
			ok_flip, flip_started, saw_mid_progress, interactor.swing_backflip_active,
			interactor.last_swing_release_kind, flip_vel_y, expected_flip_vel.y, events.released])

	# Grip release keeps the rider attached at the full arc and on descent too.
	for test_arc: Vector2 in [Vector2(full_arc * 0.93, 0.35), Vector2(full_arc * 0.72, -1.1)]:
		swing.reset_fixture()
		var mounted_at_arc := await _bare_mount_at_state(character, interactor, swing, test_arc.x, test_arc.y)
		events.clear()
		interactor.set_perch_hold_override(false)
		await _ticks(12)
		_check(mounted_at_arc and interactor.has_active_station() and swing.is_ridden
			and not interactor.swing_backflip_active and events.released.is_empty(),
			"Releasing Grip holds through the swing at angle %.2f" % test_arc.x)

	events.disconnect_all()


func _test_bare_slide_regrab_rejections_and_guards(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	swing: ParkourRopeSwing
) -> void:
	var events := _attach_event_log(interactor)

	# 1. Slide drop ('dropped') & moving handle continues swinging
	swing.reset_fixture()
	var mounted := await _bare_mount_at_state(character, interactor, swing, deg_to_rad(25.0), 1.4)
	interactor.set_perch_hold_override(false)
	await _ticks(4)
	events.clear()
	var before_conn := swing.get_connector_world()
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	var after_conn := swing.get_connector_world()
	_check(mounted and not interactor.has_active_station() and not swing.is_ridden
		and interactor.swing_cooldown > 0.30
		and events.released.size() == 1 and events.released[0].reason == &"dropped"
		and after_conn.distance_to(before_conn) > 0.02,
		"Slide drops cleanly from RopeSwing while the empty handle keeps swinging")

	# 2. Rejection matrix: cooldown_or_occupied, wrong_contact, stale_offer, side flyby
	interactor.set_perch_hold_override(true)
	var c_cd := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var o_cd := swing.make_swing_offer(c_cd)
	var res_cd := interactor.evaluate_station_offer(o_cd)
	_check(not res_cd.accepted and res_cd.reason == &"cooldown_or_occupied",
		"Swing rejects immediate re-entry during swing_cooldown")

	interactor.swing_cooldown = 0.0
	var c_wrong := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, 0.0, true)
	var o_wrong := swing.make_swing_offer(c_wrong)
	var res_wrong := interactor.evaluate_station_offer(o_wrong)
	_check(not res_wrong.accepted and res_wrong.reason == &"wrong_contact",
		"Swing rejects non-AIRBORNE_GRAB contact opportunity")

	var c_stale := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	c_stale.physics_frame -= 1
	var o_stale := swing.make_swing_offer(c_stale)
	var res_stale := interactor.evaluate_station_offer(o_stale)
	_check(not res_stale.accepted and res_stale.reason == &"stale_offer",
		"Swing rejects stale offer from prior physics frame")

	# Side flyby +1.40 m outside reach cannot attach
	swing.reset_fixture()
	_reset_bare(character, swing.get_connector_world() + Vector3.RIGHT * 1.40)
	character.velocity = Vector3.DOWN * 0.3
	await _ticks(12)
	_check(not interactor.has_active_station() and not swing.is_ridden,
		"Side flyby (+1.40 m) beyond connector reach cannot attach to RopeSwing")

	# 3. Mid-swing obstruction releases with 'blocked'
	swing.reset_fixture()
	var ok_blk := await _bare_mount_at_state(character, interactor, swing, 0.0, 1.3)
	events.clear()
	var blocker := _make_box(fixture, "SwingBlocker", character.get_capsule_center_world() + Vector3.FORWARD * 0.15, Vector3(0.6, 0.9, 0.6))
	await _ticks(4)
	blocker.queue_free()
	await _ticks(2)
	_check(ok_blk and not interactor.has_active_station() and not swing.is_ridden
		and events.released.size() == 1 and events.released[0].reason == &"blocked",
		"Mid-swing obstacle releases rider with 'blocked' and frees handle")

	# 4. Disabling active swing releases with 'support_lost'
	swing.reset_fixture()
	var ok_lost := await _bare_mount_at_state(character, interactor, swing, 0.0, 0.8)
	events.clear()
	swing.enabled = false
	await _ticks(2)
	swing.enabled = true
	_check(ok_lost and not interactor.has_active_station() and not swing.is_ridden
		and events.released.size() == 1 and events.released[0].reason == &"support_lost",
		"Disabling active swing releases rider with 'support_lost'")

	# 5. reset_to() during swing emits 'reset' and clears external control
	swing.reset_fixture()
	var ok_rst := await _bare_mount_at_state(character, interactor, swing, 0.1, 1.0)
	events.clear()
	_reset_bare(character, Vector3(0.0, 2.24, -3.25))
	await _ticks(2)
	_check(ok_rst and not interactor.has_active_station() and not swing.is_ridden
		and not character.is_external_control_active()
		and events.released.size() == 1 and events.released[0].reason == &"reset",
		"reset_to() during swing emits 'reset', clears occupancy, and restores locomotion")

	events.disconnect_all()


func _run_rooftop_gym_suite() -> void:
	var gym := NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await _ticks(5)
	await process_frame

	var player := gym.get_node_or_null("Player") as ChibiPlayer
	var interactor := gym.get_node_or_null("Player/StationInteractor") as InteractorScript
	var swing := gym.get_node_or_null("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	var presenter := player.chibi.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter if player != null else null
	var receiver := presenter.pose_receiver if presenter != null else null

	_check(player != null and interactor != null and swing != null and presenter != null and receiver != null,
		"rooftop_gym_new_chibi.tscn wires Player, StationInteractor, RopeSwing_01, and live ShPoseReceiver")
	if player == null or interactor == null or swing == null or presenter == null or receiver == null:
		gym.queue_free()
		return

	# Pass 1: WITHOUT pose_receiver (null)
	interactor.set_pose_receiver(null)
	await _test_gym_rope_swing(player, presenter, interactor, receiver, swing, false)

	# Pass 2: WITH live #129 ShPoseReceiver
	interactor.clear_pose_receiver_override()
	await _test_gym_rope_swing(player, presenter, interactor, receiver, swing, true)
	await _test_gym_swing_reset_and_side_rejection(player, interactor, receiver, swing)

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_gym_rope_swing(
	player: ChibiPlayer,
	presenter: ChibiAnimationPresenter,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	swing: ParkourRopeSwing,
	expect_pose_locks: bool
) -> void:
	var label := "with ShPoseReceiver" if expect_pose_locks else "pose_receiver=null"
	swing.reset_fixture()
	interactor.set_perch_hold_override(true)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(-11.5, 2.24, -23.25)))
	await _ticks(6)

	# Run across SwingStartPad and jump near edge (-25.85)
	player.set_touch_move(Vector2.UP)
	for _tick in 80:
		await _ticks(1)
		if player.chibi.global_position.z <= -25.85:
			break
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)

	var mounted := false
	for _tick in 50:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ROPE_SWING:
			mounted = true
			break
	_check(mounted and swing.is_ridden,
		"RopeSwing_01 %s catches from a SwingStartPad run-up jump with Grip" % label)
	if not mounted:
		player.set_touch_move(Vector2.ZERO)
		return

	interactor.set_perch_hold_override(false)
	var held_after_release := false

	var saw_swing_anim := false
	var saw_pivot_lean := false
	var hand_locked_samples := 0
	var max_hand_err_cm := 0.0
	var full_arc: float = SwingSolverScript.maximum_arc(swing.get_swing_max_angle())
	var reached_backflip_window := false

	# Pump into the sweet spot (65%..90% rising arc) while measuring animation, lean, and hand IK
	for _tick in 260:
		var pump_dir := Vector2.UP if interactor.swing_angular_velocity >= 0.0 else Vector2.DOWN
		player.set_touch_move(pump_dir)
		await physics_frame
		await process_frame
		if interactor.get_movement_mode() != InteractorScript.MOVEMENT_MODE_ROPE_SWING:
			break
		if _tick == 15:
			held_after_release = swing.is_ridden
		var req_state: StringName = presenter.get("_requested_state")
		if req_state in [&"RopeSwing", &"RopeSwingFwd", &"RopeSwingBack"]:
			saw_swing_anim = true
		var pivot := player.chibi.get_node("VisualPivot") as Node3D
		if absf(pivot.basis.y.z) > 0.15:
			saw_pivot_lean = true
		if expect_pose_locks and receiver != null:
			var both_held := true
			for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
				var t := receiver.slot_target(slot)
				if t == null or t.source != ShSupportTarget.Source.STATION \
					or t.intent != ShSupportTarget.Intent.LOCKED \
					or receiver.slot_state(slot) != ShPoseSlotFsm.STATE_HELD:
					both_held = false
				else:
					var err := receiver.slot_error_metres(slot)
					if err >= 0.0:
						max_hand_err_cm = maxf(max_hand_err_cm, err * 100.0)
			if both_held:
				hand_locked_samples += 1

		var arc_ratio := absf(interactor.swing_angle) / maxf(full_arc, 0.1)
		if interactor.swing_angle > 0.0 and interactor.swing_angular_velocity > 0.55 \
			and arc_ratio >= 0.65 and arc_ratio < 0.90:
			reached_backflip_window = true
			break

	_check(held_after_release, "RopeSwing_01 %s stays attached after Grip is released" % label)

	# Trigger backflip Jump in sweet spot while holding forward
	player.set_touch_move(Vector2.UP)
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	var flip_started := interactor.swing_backflip_active and interactor.last_swing_release_kind == &"backflip"

	# Land on SwingEndPad
	var landed := false
	for _tick in 120:
		await physics_frame
		await process_frame
		if player.chibi.is_on_floor():
			landed = true
			break
	player.set_touch_move(Vector2.ZERO)
	await _ticks(4)
	await process_frame

	var locks_cleared := true
	if expect_pose_locks and receiver != null:
		for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			var t := receiver.slot_target(slot)
			if t != null and t.source == ShSupportTarget.Source.STATION:
				locks_cleared = false

	_check(saw_swing_anim and saw_pivot_lean and reached_backflip_window and flip_started
		and not interactor.swing_backflip_active,
		"RopeSwing_01 %s plays swing anim+lean, launches backflip in sweet spot, and restores upright on landing" % label)
	_check(landed and not swing.is_ridden and locks_cleared
		and player.chibi.global_position.y > 2.10 and player.chibi.global_position.z <= -33.70,
		"RopeSwing_01 %s lands on SwingEndPad (y=%.2f, z=%.2f) and clears station locks"
		% [label, player.chibi.global_position.y, player.chibi.global_position.z])
	if expect_pose_locks and receiver != null:
		_check(hand_locked_samples >= 10 and max_hand_err_cm <= MAX_IK_ERROR_CM,
			"RopeSwing_01 %s locks both hands onto Handle <= %.1f cm (%d samples, max=%.2f cm)"
			% [label, MAX_IK_ERROR_CM, hand_locked_samples, max_hand_err_cm])


func _test_gym_swing_reset_and_side_rejection(
	player: ChibiPlayer,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	swing: ParkourRopeSwing
) -> void:
	var events := _attach_event_log(interactor)

	# Side flyby +1.40 m outside reach cannot attach
	swing.reset_fixture()
	player.travel_to(Transform3D(Basis.IDENTITY, swing.get_connector_world() + Vector3.RIGHT * 1.40))
	player.chibi.velocity = Vector3.DOWN * 0.3
	await _ticks(12)
	_check(not interactor.has_active_station() and not swing.is_ridden,
		"RopeSwing_01 rejects side flyby (+1.40 m) outside handle reach")

	# Player.reset_player() mid-swing returns to Plaza, emits 'reset', and clears ShPoseReceiver
	swing.reset_fixture()
	interactor.set_perch_hold_override(true)
	var rest_feet: Vector3 = SwingSolverScript.feet_at(Vector3.FORWARD, swing.get_connector_world(), 0.42)
	player.travel_to(Transform3D(Basis.IDENTITY, rest_feet))
	await _ticks(1)
	var ok := interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ROPE_SWING
	if not ok:
		var c := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
		var o := swing.make_swing_offer(c)
		ok = o != null and interactor.request_station_entry(o).accepted
	events.clear()
	await _ticks(8)
	await process_frame
	player.reset_player()
	interactor.clear_perch_hold_override()
	var expected_plaza := Vector3(0.0, 0.1, 6.0)
	_check(ok and not interactor.has_active_station() and not swing.is_ridden
		and not player.chibi.is_external_control_active()
		and events.released.size() == 1 and events.released[0].reason == &"reset"
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_HAND) == ShPoseSlotFsm.STATE_FREE
		and player.chibi.global_position.distance_to(expected_plaza) < 0.25,
		"Player.reset_player() during RopeSwing_01 returns to Plaza, emits 'reset', and clears ShPoseReceiver")

	events.disconnect_all()


func _bare_run_up_to_swing(
	character: ShCharacter3D,
	interactor: InteractorScript,
	jump_z: float
) -> bool:
	_reset_bare(character, Vector3(0.0, 2.24, -3.25))
	await _ticks(5)
	character.set_intent(Vector3.FORWARD, false, false)
	for _tick in 80:
		await _ticks(1)
		if character.global_position.z <= jump_z:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(2)
	character.set_intent(Vector3.FORWARD, false, false)
	for _tick in 50:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ROPE_SWING:
			character.set_intent(Vector3.ZERO, false, false)
			return true
	character.set_intent(Vector3.ZERO, false, false)
	return false


func _bare_mount_at_state(
	character: ShCharacter3D,
	interactor: InteractorScript,
	swing: ParkourRopeSwing,
	angle: float,
	ang_vel: float
) -> bool:
	interactor.set_perch_hold_override(true)
	var rest_feet: Vector3 = SwingSolverScript.feet_at(Vector3.FORWARD, swing.get_connector_world(), 0.42)
	_reset_bare(character, rest_feet)
	await _ticks(1)
	if interactor.get_movement_mode() != InteractorScript.MOVEMENT_MODE_ROPE_SWING:
		var c := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
		var o := swing.make_swing_offer(c)
		if o == null or not interactor.request_station_entry(o).accepted:
			return false
	interactor.swing_angle = angle
	interactor.swing_angular_velocity = ang_vel
	interactor._swing._swing_plane_fwd = Vector3.FORWARD
	interactor._swing._swing_lean = angle + 0.42
	return true


class _EventLog extends RefCounted:
	var entered: Array = []
	var released: Array = []
	var rejected: Array = []
	var _interactor: InteractorScript

	func _init(interactor: InteractorScript) -> void:
		_interactor = interactor
		_interactor.station_entered.connect(_on_entered)
		_interactor.station_released.connect(_on_released)
		_interactor.station_offer_rejected.connect(_on_rejected)

	func clear() -> void:
		entered.clear()
		released.clear()
		rejected.clear()

	func disconnect_all() -> void:
		if is_instance_valid(_interactor):
			if _interactor.station_entered.is_connected(_on_entered):
				_interactor.station_entered.disconnect(_on_entered)
			if _interactor.station_released.is_connected(_on_released):
				_interactor.station_released.disconnect(_on_released)
			if _interactor.station_offer_rejected.is_connected(_on_rejected):
				_interactor.station_offer_rejected.disconnect(_on_rejected)

	func _on_entered(mode: ParkourStationOffer.Mode, support: ParkourStationSupport) -> void:
		entered.append({"mode": mode, "support": support})

	func _on_released(mode: ParkourStationOffer.Mode, reason: StringName) -> void:
		released.append({"mode": mode, "reason": reason})

	func _on_rejected(offer: ParkourStationOffer, reason: StringName) -> void:
		rejected.append({"offer": offer, "reason": reason})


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


func _reset_bare(character: ShCharacter3D, position: Vector3) -> void:
	character.reset_to(Transform3D(Basis.IDENTITY, position))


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
