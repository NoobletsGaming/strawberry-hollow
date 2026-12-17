extends "res://tests/sandboxed_test.gd"

## Comprehensive verification for ParkourStationInteractor Pole perch/hop support
## and the live #129 ShPoseReceiver foot-lock handoff:
## 1. Bare ShCharacter3D + ParkourStationInteractor + ParkourPole / ParkourPerchCapability (pose_receiver == null)
##    - Strictly Left Shift (KEY_LOCATION_LEFT), gamepad LB, and touch GRIP hold routing (Right Shift ignored)
##    - Landing without Left Shift stays in normal locomotion and easily walks/falls off the narrow cap
##    - Mid-air Left Shift magnetic attraction -> landing crunch -> steady small crouch
##    - Mid-attraction Left Shift release -> immediate return to airborne locomotion
##    - Staying planted in place while holding Shift + pressing A / S / D / W to rotate & aim
##    - Releasing Left Shift on perch -> immediate normal stance -> easy fall off cap
##    - Smooth slick pole-to-pole PoleHop chaining & directional Jump dismount
##    - Releasing Left Shift mid-hop -> immediate tangent airborne motion (no auto-latch)
##    - Rejection matrix (hold_not_pressed, cooldown, impact_too_fast, moving_up, blocked,
##      allowed_approach_directions, wrong_state, stale_offer, allow_hop_to/from)
##    - Support removal during perch & hop, mid-hop obstruction, reset_to() during perch & hop
## 2. Full rooftop_gym_new_chibi.tscn integration (Zone4_AerialCircuit/ParkourPole_01..05 -> PoleEndDeck)
##    - End-to-end both WITH live #129 ShPoseReceiver and WITHOUT (set_pose_receiver(null))
##    - Live #129 foot-lock verification: Source.STATION LOCKED tokens, <= 3.0 cm sole contact error,
##      orbit update_local_transform while aiming, ShGroundFootSensor non-interference,
##      release on PoleHop / Shift release / Player.reset_player()
##    - Touch GRIP button wiring on PracticeTouchControls alongside JUMP & MOVE

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const POLE_SCENE := preload("res://features/stations/pole/parkour_pole.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/interactor/parkour_station_interactor.gd")
const MAX_FOOT_ERROR_CM := 3.0

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	await _test_new_chibi_overlap()
	print("=== CHIBI STATION POLE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_new_chibi_overlap() -> void:
	# Reuse the authored ordinary body with both capabilities on one shape.
	var authored := (load("res://tests/fixtures/station_capabilities/station_authoring_playtest.tscn") as PackedScene).instantiate()
	var body := authored.get_node("MultiCapabilityBody") as StaticBody3D
	authored.remove_child(body)
	authored.free()
	var fixture := Node3D.new()
	root.add_child(fixture)
	current_scene = fixture
	body.position = Vector3(0.0, 0.6, 0.0)
	fixture.add_child(body)
	var perch := body.get_node("PerchCapability") as ParkourPerchCapability
	var trampoline := body.get_node("TrampolineCapability") as ParkourTrampolineCapability
	var player := (load("res://features/character/chibi_player.tscn") as PackedScene).instantiate() as ChibiPlayer
	player.capture_pointer_on_ready = false
	fixture.add_child(player)
	player.set_process(false)
	player.set_physics_process(false)
	var interactor := InteractorScript.new()
	interactor.character_path = NodePath("../Chibi")
	player.add_child(interactor)
	var character := player.get_node("Chibi") as ShCharacter3D
	await _ticks(3)
	var receiver := interactor.get_pose_receiver()
	_check(receiver != null, "New Chibi overlap fixture resolves its live pose receiver")
	var events := _attach_event_log(interactor)
	for with_receiver: bool in [true, false]:
		if with_receiver:
			interactor.clear_pose_receiver_override()
		else:
			interactor.set_pose_receiver(null)
		for prefer_perch: bool in [false, true]:
			perch.priority = 20 if prefer_perch else 0
			trampoline.priority = 10
			interactor.set_perch_hold_override(true)
			character.reset_to(Transform3D(Basis.IDENTITY, perch.get_perch_attachment_world() + Vector3.UP * 0.015))
			character.velocity = Vector3.DOWN * 5.0
			events.clear()
			for _frame in 12:
				await physics_frame
				if not events.entered.is_empty():
					break
			var expected := ParkourStationOffer.Mode.PERCH if prefer_perch else ParkourStationOffer.Mode.TRAMPOLINE
			var label := "live receiver" if with_receiver else "no receiver"
			_check(events.entered.size() == 1 and events.entered[0].mode == expected,
				"New Chibi selects the higher-priority overlapping capability (%s, %s)" % [label, "perch" if prefer_perch else "trampoline"])
			if with_receiver and prefer_perch:
				await _ticks(3)
				var original_token := receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT)
				interactor.set_pose_receiver(null)
				var released := receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) == 0
				await _ticks(2)
				interactor.clear_pose_receiver_override()
				await _ticks(3)
				var new_token := receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT)
				_check(original_token > 0 and released and new_token > 0 and new_token != original_token,
					"Perch reacquires its foot target when the live receiver is restored")
			interactor.release_active_station(&"reset")
			character.reset_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 2.0, 0.0)))
			await _ticks(3)
	events.disconnect_all()
	fixture.queue_free()
	current_scene = null
	await process_frame


func _run_bare_character_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BarePoleFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	var floor_col := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(36.0, 1.0, 36.0)
	floor_col.shape = floor_box
	floor_col.position = Vector3(0.0, -0.5, 0.0)
	floor_body.add_child(floor_col)
	fixture.add_child(floor_body)

	var pole_1 := POLE_SCENE.instantiate() as ParkourPole
	pole_1.name = "Pole_01"
	pole_1.position = Vector3(0.0, 0.0, -2.0)
	fixture.add_child(pole_1)

	var pole_2 := POLE_SCENE.instantiate() as ParkourPole
	pole_2.name = "Pole_02"
	pole_2.position = Vector3(0.4, 0.3, -5.0)
	fixture.add_child(pole_2)

	var pole_3 := POLE_SCENE.instantiate() as ParkourPole
	pole_3.name = "Pole_03"
	pole_3.position = Vector3(-0.3, 0.6, -8.0)
	fixture.add_child(pole_3)

	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "BareChibi"
	character.collision_layer = 2
	character.collision_mask = 1
	character.position = Vector3(4.0, 0.1, 0.0)
	fixture.add_child(character)

	var interactor := InteractorScript.new()
	interactor.name = "StationInteractor"
	character.add_child(interactor)

	await _ticks(2)

	_check(interactor.character == character and interactor.get_pose_receiver() == null,
		"Bare pole fixture binds ShCharacter3D with pose_receiver == null")

	_test_bare_hold_input_routing(interactor)
	await _test_bare_no_shift_landing_and_fall_off(character, interactor, pole_1)
	await _test_bare_midair_attract_crunch_crouch_and_aim(character, interactor, pole_1)
	await _test_bare_shift_release_mid_attract_and_on_perch(character, interactor, pole_1)
	await _test_bare_pole_hop_chain_and_dismount(character, interactor, pole_1, pole_2, pole_3)
	await _test_bare_shift_release_mid_hop(character, interactor, pole_1, pole_2)
	await _test_bare_rejection_matrix_and_approach_flags(fixture, character, interactor, pole_1, pole_2)
	await _test_bare_support_loss_obstruction_and_reset(fixture, character, interactor, pole_1, pole_2)

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_bare_hold_input_routing(interactor: InteractorScript) -> void:
	interactor.clear_perch_hold_override()
	_check(not interactor.is_perch_hold_pressed(), "Perch hold starts false by default")

	# Right Shift must NOT activate perch hold
	var rshift_down := InputEventKey.new()
	rshift_down.keycode = KEY_SHIFT
	rshift_down.physical_keycode = KEY_SHIFT
	rshift_down.location = KEY_LOCATION_RIGHT
	rshift_down.pressed = true
	interactor._input(rshift_down)
	_check(not interactor.is_perch_hold_pressed(), "Right Shift does not activate perch hold")
	rshift_down.pressed = false
	interactor._input(rshift_down)

	# Left Shift activates and deactivates perch hold
	var lshift_down := InputEventKey.new()
	lshift_down.keycode = KEY_SHIFT
	lshift_down.physical_keycode = KEY_SHIFT
	lshift_down.location = KEY_LOCATION_LEFT
	lshift_down.pressed = true
	interactor._input(lshift_down)
	_check(interactor.is_perch_hold_pressed(), "Left Shift activates perch hold")
	lshift_down.pressed = false
	interactor._input(lshift_down)
	_check(not interactor.is_perch_hold_pressed(), "Releasing Left Shift clears perch hold")

	# Gamepad Left Shoulder (LB) activates and deactivates perch hold
	var lb_down := InputEventJoypadButton.new()
	lb_down.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb_down.pressed = true
	interactor._input(lb_down)
	_check(interactor.is_perch_hold_pressed(), "Gamepad Left Shoulder (LB) activates perch hold")
	lb_down.pressed = false
	interactor._input(lb_down)
	_check(not interactor.is_perch_hold_pressed(), "Releasing Gamepad LB clears perch hold")

	# Touch GRIP hold
	interactor.set_touch_perch_hold(true)
	_check(interactor.is_perch_hold_pressed(), "Touch GRIP activates perch hold")
	interactor.set_touch_perch_hold(false)
	_check(not interactor.is_perch_hold_pressed(), "Releasing Touch GRIP clears perch hold")


func _test_bare_no_shift_landing_and_fall_off(
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	interactor.set_perch_hold_override(false)
	var top := pole_1.get_top_world_position()
	_reset_bare(character, top + Vector3.UP * 0.45)
	await _ticks(1)
	events.clear()

	for _tick in 35:
		await _ticks(1)
		if character.is_on_floor():
			break

	var landed_normal := character.is_on_floor() \
		and not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and events.entered.is_empty()
	_check(landed_normal,
		"Landing on a pole cap without Left Shift stays in normal locomotion (no auto-latch)")

	# Walking sideways easily falls off the narrow cap
	for _tick in 30:
		character.set_intent(Vector3.RIGHT, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	_check(character.global_position.y < top.y - 0.25 and not interactor.has_active_station(),
		"Without Left Shift, directional input easily walks/falls off the narrow pole cap (y=%.2fm)" % character.global_position.y)

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_midair_attract_crunch_crouch_and_aim(
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	var top := pole_1.get_top_world_position()
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top + Vector3(0.0, 0.25, 0.95))
	character.velocity = Vector3(0.0, 0.5, -2.5)
	await _ticks(1)
	events.clear()

	# Press Left Shift in mid-air near Pole_01
	interactor.set_perch_hold_override(true)
	var saw_attracting := false
	var saw_perching := false
	var peak_crunch := 0.0
	for _tick in 40:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.ATTRACTING \
			and interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_POLE_ATTRACT:
			saw_attracting = true
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			saw_perching = true
			peak_crunch = maxf(peak_crunch, character.snapshot().jump_anticipation)
			if interactor.perch_hold_time > 0.22:
				break

	var steady_crouch := character.snapshot().jump_anticipation
	_check(saw_attracting and saw_perching
		and interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_POLE_PERCH
		and interactor.get_active_support() == pole_1
		and character.global_position.distance_to(top) < 0.02
		and events.entered.size() == 1,
		"Mid-air Left Shift attracts Chibi cleanly onto Pole_01 and latches into PolePerch")
	_check(peak_crunch >= 0.55 and steady_crouch >= 0.30 and steady_crouch <= 0.40 and peak_crunch > steady_crouch + 0.15,
		"Perch touchdown produces a brief crunch pulse settling into a small crouch (peak=%.2f steady=%.2f)"
		% [peak_crunch, steady_crouch])

	# Pressing A (left) and S (back) keeps Chibi anchored in place on the pole cap while turning to aim
	var initial_yaw := character.global_rotation.y
	var max_drift := 0.0
	for _tick in 18:
		character.set_intent(Vector3.LEFT * 0.375, false, false)
		await _ticks(1)
		max_drift = maxf(max_drift, character.global_position.distance_to(top))
	var yaw_after_a := character.global_rotation.y
	for _tick in 18:
		character.set_intent(Vector3.BACK * 0.375, false, false)
		await _ticks(1)
		max_drift = maxf(max_drift, character.global_position.distance_to(top))
	var yaw_after_s := character.global_rotation.y
	character.set_intent(Vector3.ZERO, false, false)

	_check(max_drift < 0.01
		and absf(angle_difference(initial_yaw, yaw_after_a)) > 0.5
		and absf(angle_difference(yaw_after_a, yaw_after_s)) > 0.5
		and interactor.perch_phase == InteractorScript.PerchPhase.PERCHING,
		"Pressing A and S while holding Shift stays planted in place and rotates aim (drift=%.4fm)" % max_drift)

	interactor.set_perch_hold_override(false)
	await _ticks(2)
	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_shift_release_mid_attract_and_on_perch(
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	var top := pole_1.get_top_world_position()

	# (a) Release Shift mid-attraction -> immediate airborne return
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top + Vector3(0.0, 0.20, 1.15))
	await _ticks(1)
	events.clear()
	interactor.set_perch_hold_override(true)
	await _ticks(2)
	var was_attracting := interactor.perch_phase == InteractorScript.PerchPhase.ATTRACTING
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	_check(was_attracting
		and not interactor.has_active_station()
		and not character.is_external_control_active()
		and events.released.size() == 1
		and events.released[0].reason == &"released",
		"Releasing Left Shift mid-attraction cancels cleanly back to normal airborne motion")

	# (b) Release Shift while perched -> returns to normal stance and easily falls off
	_reset_bare(character, top + Vector3.UP * 0.35)
	await _ticks(1)
	events.clear()
	interactor.set_perch_hold_override(true)
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	var was_crouched := interactor.perch_phase == InteractorScript.PerchPhase.PERCHING \
		and character.snapshot().jump_anticipation > 0.25
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	var returned_to_normal: bool = not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and is_zero_approx(character.snapshot().jump_anticipation) \
		and events.released.size() == 1 \
		and events.released[0].reason == &"released"
	for _tick in 28:
		character.set_intent(Vector3.LEFT, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	_check(was_crouched and returned_to_normal and character.global_position.y < top.y - 0.25,
		"Releasing Left Shift on perch exits crouch to normal stance and lets Chibi easily fall off (y=%.2fm)"
		% character.global_position.y)

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_pole_hop_chain_and_dismount(
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole,
	pole_2: ParkourPole,
	pole_3: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	var top_1 := pole_1.get_top_world_position()
	var top_2 := pole_2.get_top_world_position()
	var top_3 := pole_3.get_top_world_position()
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	interactor.set_perch_hold_override(true)

	# Land/attract onto Pole_01
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	_check(interactor.get_active_support() == pole_1,
		"Hop chain starts perched on Pole_01")

	# Tap Jump facing -Z -> smooth hop to Pole_02
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	var saw_hopping := interactor.perch_phase == InteractorScript.PerchPhase.HOPPING \
		and interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_POLE_HOP
	var peak_hop_y := character.global_position.y
	for _tick in 60:
		await _ticks(1)
		peak_hop_y = maxf(peak_hop_y, character.global_position.y)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING \
			and interactor.get_active_support() == pole_2:
			break
	_check(saw_hopping
		and interactor.perch_phase == InteractorScript.PerchPhase.PERCHING
		and interactor.get_active_support() == pole_2
		and character.global_position.distance_to(top_2) < 0.02
		and peak_hop_y > maxf(top_1.y, top_2.y) + 0.30,
		"Jump while holding Shift smoothly arcs from Pole_01 to Pole_02 (peak_y=%.2fm)" % peak_hop_y)

	# Tap Jump again -> hop to Pole_03
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	for _tick in 60:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING \
			and interactor.get_active_support() == pole_3:
			break
	_check(interactor.get_active_support() == pole_3
		and character.global_position.distance_to(top_3) < 0.02,
		"Second Jump chains smoothly from Pole_02 to Pole_03")

	# On Pole_03 with no pole ahead along -Z, Jump launches a directional dismount
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(2)
	_check(not interactor.has_active_station()
		and not character.is_external_control_active()
		and interactor.pole_cooldown > 0.25
		and character.velocity.y > 3.5
		and character.velocity.z < -4.0
		and events.entered.size() == 3
		and events.released.size() == 3
		and events.released[0].reason == &"hopped"
		and events.released[1].reason == &"hopped"
		and events.released[2].reason == &"jumped",
		"Jump off final pole launches directional dismount with 1:1 enter/release pairing (e=%d r=%d)"
		% [events.entered.size(), events.released.size()])

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_shift_release_mid_hop(
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole,
	pole_2: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	var top_1 := pole_1.get_top_world_position()
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	interactor.set_perch_hold_override(true)
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break

	# Start hop to Pole_02, then release Shift mid-flight
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(8)
	var mid_hop := interactor.perch_phase == InteractorScript.PerchPhase.HOPPING
	interactor.set_perch_hold_override(false)
	await _ticks(1)
	var tangent_vel := character.velocity
	var released_mid_hop: bool = not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and events.released.size() == 1 \
		and events.released[0].reason == &"released" \
		and tangent_vel.z < -2.0
	for _tick in 45:
		await _ticks(1)
	_check(mid_hop and released_mid_hop and not interactor.has_active_station(),
		"Releasing Left Shift mid-hop converts immediately to tangent airborne motion without latching Pole_02 (vz=%.2f)"
		% tangent_vel.z)

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_rejection_matrix_and_approach_flags(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole,
	pole_2: ParkourPole
) -> void:
	var top_1 := pole_1.get_top_world_position()

	# 1. hold_not_pressed
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top_1)
	var c_hold := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -2.0, false)
	var o_hold := pole_1.make_landing_offer(c_hold)
	var r_hold := interactor.request_station_entry(o_hold)
	_check(o_hold != null and not r_hold.accepted and r_hold.reason == &"hold_not_pressed",
		"PERCH offer without Left Shift held is rejected with 'hold_not_pressed'")

	# 2. cooldown
	interactor.set_perch_hold_override(true)
	interactor.pole_cooldown = 0.25
	var c_cd := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -2.0, false)
	var r_cd := interactor.request_station_entry(pole_1.make_landing_offer(c_cd))
	interactor.pole_cooldown = 0.0
	_check(not r_cd.accepted and r_cd.reason == &"cooldown",
		"PERCH offer during pole_cooldown is rejected with 'cooldown'")

	# 3. impact_too_fast
	var c_fast := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, 2.5, false)
	var r_fast := interactor.request_station_entry(pole_1.make_landing_offer(c_fast))
	_check(not r_fast.accepted and r_fast.reason == &"impact_too_fast",
		"PERCH landing with impact_velocity > 1.8 is rejected with 'impact_too_fast'")

	# 4. moving_up
	character.velocity = Vector3(0.0, 2.4, 0.0)
	var c_up := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	var r_up := interactor.request_station_entry(pole_1.make_landing_offer(c_up))
	character.velocity = Vector3.ZERO
	_check(not r_up.accepted and r_up.reason == &"moving_up",
		"PERCH landing while velocity.y > 1.8 is rejected with 'moving_up'")

	# 5. blocked by overhead solid collider
	interactor.set_perch_hold_override(false)
	var ceiling := StaticBody3D.new()
	ceiling.collision_layer = 1
	var ceil_col := CollisionShape3D.new()
	var ceil_box := BoxShape3D.new()
	ceil_box.size = Vector3(1.5, 0.4, 1.5)
	ceil_col.shape = ceil_box
	ceiling.add_child(ceil_col)
	ceiling.position = top_1 + Vector3(0.0, 0.7, 0.0)
	fixture.add_child(ceiling)
	await _ticks(2)
	_reset_bare(character, top_1)
	interactor.set_perch_hold_override(true)
	var c_blk := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	var r_blk := interactor.request_station_entry(pole_1.make_landing_offer(c_blk))
	interactor.set_perch_hold_override(false)
	ceiling.queue_free()
	await _ticks(2)
	_check(not r_blk.accepted and r_blk.reason == &"blocked",
		"PERCH offer with blocked headroom is rejected with 'blocked'")
	interactor.set_perch_hold_override(true)

	# 6. stale_offer
	var c_stale := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	c_stale.physics_frame = Engine.get_physics_frames() - 1
	var r_stale := interactor.request_station_entry(pole_1.make_landing_offer(c_stale))
	_check(not r_stale.accepted and r_stale.reason == &"stale_offer",
		"Stale PERCH offer is rejected with 'stale_offer'")

	# 7. Front-only ParkourPerchCapability on ordinary StaticBody3D rejects rear approach & allows front
	var branch := StaticBody3D.new()
	branch.name = "OrdinaryPerchBlock"
	branch.collision_layer = 1
	branch.position = Vector3(8.0, 0.6, 0.0)
	var b_col := CollisionShape3D.new()
	var b_box := BoxShape3D.new()
	b_box.size = Vector3(1.0, 0.4, 1.0)
	b_col.shape = b_box
	branch.add_child(b_col)
	var cap := ParkourPerchCapability.new()
	cap.position = Vector3(0.0, 0.2, 0.0)
	cap.usable_radius = 0.36
	cap.allowed_approach_directions = ParkourPerchCapability.ApproachDirection.FRONT
	branch.add_child(cap)
	fixture.add_child(branch)
	await _ticks(2)

	# Rear (+Z) approach rejected
	_reset_bare(character, cap.get_perch_attachment_world() + Vector3(0.0, 0.0, 0.25))
	var c_rear := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false, Vector3.FORWARD)
	var o_rear := cap.make_landing_offer(c_rear)
	_check(o_rear == null, "Front-only ParkourPerchCapability rejects rear approach")

	# Front (-Z) approach accepted
	_reset_bare(character, cap.get_perch_attachment_world() + Vector3(0.0, 0.0, -0.25))
	var c_front := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false, Vector3.BACK)
	var o_front := cap.make_landing_offer(c_front)
	var r_front := interactor.request_station_entry(o_front)
	_check(o_front != null and r_front.accepted and interactor.get_active_support() == cap,
		"Front-only ParkourPerchCapability on ordinary StaticBody3D accepts front approach")

	# 8. wrong_state while already perched
	await _ticks(1)
	var c_ws := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	var o_ws := pole_1.make_offer(c_ws, top_1, 0.0)
	var r_ws := interactor.request_station_entry(o_ws)
	_check(not r_ws.accepted and r_ws.reason == &"wrong_state",
		"PERCH offer while already in PolePerch is rejected with 'wrong_state'")
	interactor.release_active_station(&"cancelled")
	branch.queue_free()
	await _ticks(2)

	# 9. allow_hop_from = false prevents hopping from Pole_01 (dismounts instead),
	#    and allow_hop_to = false on Pole_02 skips Pole_02 cleanly
	pole_1.allow_hop_from = false
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	interactor.set_perch_hold_override(true)
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	var dismounted_when_hop_from_false := interactor.perch_phase != InteractorScript.PerchPhase.HOPPING \
		and not interactor.has_active_station()
	pole_1.allow_hop_from = true
	_check(dismounted_when_hop_from_false,
		"Source perch with allow_hop_from=false dismounts instead of hopping")

	pole_2.allow_hop_to = false
	interactor.set_perch_hold_override(false)
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	interactor.set_perch_hold_override(true)
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	for _tick in 65:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	var skipped_pole_2 := interactor.get_active_support() != pole_2 \
		and interactor.perch_phase == InteractorScript.PerchPhase.PERCHING
	pole_2.allow_hop_to = true
	interactor.release_active_station(&"cancelled")
	_check(skipped_pole_2,
		"Target perch with allow_hop_to=false is skipped cleanly in favor of the next valid perch")

	interactor.clear_perch_hold_override()


func _test_bare_support_loss_obstruction_and_reset(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	pole_1: ParkourPole,
	pole_2: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	var top_1 := pole_1.get_top_world_position()
	var top_2 := pole_2.get_top_world_position()
	interactor.set_perch_hold_override(true)

	# (a) Disabling active perch releases once with 'support_lost'
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	pole_1.enabled = false
	await _ticks(2)
	pole_1.enabled = true
	_check(not interactor.has_active_station()
		and not character.is_external_control_active()
		and events.released.size() == 1
		and events.released[0].reason == &"support_lost",
		"Disabling active perch releases once ('support_lost') and exits external control")

	# (b) Disabling target pole mid-hop releases once with 'support_lost'
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(4)
	pole_2.enabled = false
	await _ticks(2)
	pole_2.enabled = true
	_check(not interactor.has_active_station()
		and not character.is_external_control_active()
		and events.released.size() == 1
		and events.released[0].reason == &"support_lost",
		"Disabling target pole mid-hop releases once ('support_lost')")

	# (c) Mid-hop obstruction releases once with 'blocked'
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(4)
	var blocker := StaticBody3D.new()
	blocker.collision_layer = 1
	var blk_col := CollisionShape3D.new()
	var blk_box := BoxShape3D.new()
	blk_box.size = Vector3(2.4, 3.0, 0.5)
	blk_col.shape = blk_box
	blocker.add_child(blk_col)
	blocker.position = top_1.lerp(top_2, 0.65) + Vector3.UP * 1.0
	fixture.add_child(blocker)
	for _tick in 25:
		await _ticks(1)
		if not interactor.has_active_station():
			break
	blocker.queue_free()
	await _ticks(2)
	_check(not interactor.has_active_station()
		and events.released.size() == 1
		and events.released[0].reason == &"blocked",
		"Obstruction spawned mid-hop aborts cleanly with 'blocked'")

	# (d) reset_to() during PolePerch and during PoleHop
	_reset_bare(character, top_1 + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	character.reset_to(Transform3D(Basis.IDENTITY, top_1 + Vector3.UP * 0.25))
	var reset_perch_ok: bool = not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and is_zero_approx(interactor.pole_cooldown) \
		and events.released.size() == 1 \
		and events.released[0].reason == &"reset"
	await _ticks(1)
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(4)
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.1, 0.0)))
	var reset_hop_ok: bool = not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and is_zero_approx(interactor.pole_cooldown) \
		and events.released.size() == 2 \
		and events.released[1].reason == &"reset"
	_check(reset_perch_ok and reset_hop_ok,
		"reset_to() during PolePerch and PoleHop releases once ('reset') and clears cooldown")

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _run_rooftop_gym_suite() -> void:
	var gym := NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await _ticks(3)

	var player := gym.get_node_or_null("Player") as ChibiPlayer
	var interactor := gym.get_node_or_null("Player/StationInteractor") as InteractorScript
	var touch := gym.get_node_or_null("PracticeHUD/TouchControls") as CharacterPracticeTouchControls
	var poles: Array[ParkourPole] = []
	for i in range(1, 6):
		var pole := gym.get_node_or_null("Zone4_AerialCircuit/ParkourPole_%02d" % i) as ParkourPole
		if pole != null:
			poles.append(pole)
	var end_deck := gym.get_node_or_null("Zone4_AerialCircuit/PoleEndDeck") as StaticBody3D

	_check(player != null and interactor != null and touch != null
		and poles.size() == 5 and end_deck != null,
		"rooftop_gym_new_chibi.tscn contains Player, StationInteractor, TouchControls, ParkourPole_01..05, and PoleEndDeck")
	if player == null or interactor == null or touch == null or poles.size() < 5 or end_deck == null:
		gym.queue_free()
		current_scene = null
		await process_frame
		return

	# Touch GRIP button wiring on Rooftop Gym
	_check(touch.is_grip_enabled(), "Rooftop Gym enables the GRIP button on PracticeTouchControls")
	touch.set_touch_enabled(true)
	var grip_pos: Vector2 = touch.call("_button_center", CharacterPracticeTouchControls.Role.GRIP)
	var jump_pos: Vector2 = touch.call("_button_center", CharacterPracticeTouchControls.Role.JUMP)
	_send_touch(touch, 10, true, grip_pos)
	_send_touch(touch, 11, true, jump_pos)
	_check(interactor.is_perch_hold_pressed() and bool(player.get("_touch_jump")),
		"Touch GRIP and JUMP work simultaneously on separate fingers in Rooftop Gym")
	_send_touch(touch, 11, false, jump_pos)
	_check(interactor.is_perch_hold_pressed() and not bool(player.get("_touch_jump")),
		"Releasing touch JUMP keeps touch GRIP active")
	_send_touch(touch, 10, false, grip_pos)
	_check(not interactor.is_perch_hold_pressed(), "Releasing touch GRIP clears perch hold")
	touch.set_touch_enabled(false)

	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var receiver := presenter.pose_receiver
	_check(modifier != null and receiver != null and interactor.get_pose_receiver() == receiver,
		"Rooftop Gym StationInteractor resolves live #129 ShPoseReceiver on Chibi")
	modifier.use_physics_interpolation = false

	# 1. Full ParkourPole_01..05 -> PoleEndDeck pass WITH live #129 ShPoseReceiver
	await _test_gym_pole_circuit(player, interactor, modifier, receiver, poles, true)

	# 2. Full ParkourPole_01..05 -> PoleEndDeck pass WITHOUT pose_receiver (null)
	interactor.set_pose_receiver(null)
	_check(interactor.get_pose_receiver() == null,
		"set_pose_receiver(null) disables IK receiver on Rooftop Gym for no-receiver verification")
	await _test_gym_pole_circuit(player, interactor, modifier, null, poles, false)
	interactor.clear_pose_receiver_override()
	_check(interactor.get_pose_receiver() == receiver,
		"clear_pose_receiver_override() restores live ShPoseReceiver")

	# 3. Live #129 ShPoseReceiver foot-lock accuracy, orbit update_local_transform,
	#    ShGroundFootSensor priority, and release on Shift-release & Player.reset_player()
	await _test_gym_live_pose_handoff(player, interactor, modifier, receiver, poles[0], poles[1])

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_gym_pole_circuit(
	player: ChibiPlayer,
	interactor: InteractorScript,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver,
	poles: Array[ParkourPole],
	expect_pose_locks: bool
) -> void:
	var label := "with ShPoseReceiver" if expect_pose_locks else "with pose_receiver=null"
	var events := _attach_event_log(interactor)

	# Start on PoleStartStep (Y=0.60, Z=-23.0), run forward (-Z), jump, press Left Shift mid-air
	interactor.set_perch_hold_override(false)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.62, -22.45)))
	await _ticks(6)
	events.clear()

	# Run forward across PoleStartStep and jump near edge
	player.set_touch_move(Vector2.UP)
	for _tick in 25:
		await _ticks(1)
		if player.chibi.global_position.z <= -22.95:
			break
	player.set_touch_actions(true, false)
	await _ticks(5)
	player.set_touch_actions(false, false)
	# Keep running forward for a few air ticks, then press Left Shift mid-air to attract to Pole_01
	await _ticks(12)
	player.set_touch_move(Vector2.ZERO)
	interactor.set_perch_hold_override(true)

	var landed_pole_1 := false
	for _tick in 55:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING \
			and interactor.get_active_support() == poles[0]:
			landed_pole_1 = true
			break

	_check(landed_pole_1
		and player.chibi.global_position.distance_to(poles[0].get_top_world_position()) < 0.03,
		"PoleStartStep jump + mid-air Left Shift catches ParkourPole_01 %s" % label)

	if expect_pose_locks and receiver != null and landed_pole_1:
		await _ticks(6)
		await process_frame
		var lt := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT)
		var rt := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT)
		_check(lt != null and rt != null
			and lt.source == ShSupportTarget.Source.STATION
			and rt.source == ShSupportTarget.Source.STATION
			and lt.intent == ShSupportTarget.Intent.LOCKED
			and rt.intent == ShSupportTarget.Intent.LOCKED,
			"ParkourPole_01 acquires Source.STATION LOCKED foot targets %s" % label)

	# Chain hops ParkourPole_01 -> 02 -> 03 -> 04 -> 05
	var all_poles_reached := landed_pole_1
	for next_idx in range(1, 5):
		if not all_poles_reached:
			break
		player.set_touch_move(Vector2.UP)
		await _ticks(2)
		player.set_touch_actions(true, false)
		await _ticks(2)
		player.set_touch_actions(false, false)
		player.set_touch_move(Vector2.ZERO)

		var saw_hop := false
		var reached_next := false
		for _tick in 65:
			await _ticks(1)
			if interactor.perch_phase == InteractorScript.PerchPhase.HOPPING:
				saw_hop = true
			if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING \
				and interactor.get_active_support() == poles[next_idx]:
				reached_next = true
				break
		if not (saw_hop and reached_next):
			all_poles_reached = false
			break

	_check(all_poles_reached
		and interactor.get_active_support() == poles[4]
		and player.chibi.global_position.distance_to(poles[4].get_top_world_position()) < 0.03,
		"Slick PoleHop chains all 5 poles (ParkourPole_01..05) %s" % label)

	# Dismount Jump from ParkourPole_05 onto PoleEndDeck (Y=2.40, Z in [-42.75, -39.25])
	player.set_touch_move(Vector2.UP)
	await _ticks(2)
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	interactor.set_perch_hold_override(false)

	var landed_end_deck := false
	for _tick in 75:
		await _ticks(1)
		if player.chibi.is_on_floor() and player.chibi.global_position.z < -39.20 \
			and absf(player.chibi.global_position.y - 2.40) < 0.12:
			landed_end_deck = true
			break
	player.set_touch_move(Vector2.ZERO)
	_check(landed_end_deck and not interactor.has_active_station(),
		"Jump dismount from ParkourPole_05 lands cleanly on PoleEndDeck %s (pos=%s)"
		% [label, str(player.chibi.global_position)])

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_gym_live_pose_handoff(
	player: ChibiPlayer,
	interactor: InteractorScript,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver,
	pole_1: ParkourPole,
	pole_2: ParkourPole
) -> void:
	var events := _attach_event_log(interactor)
	var top_1 := pole_1.get_top_world_position()

	# Latch onto Pole_01 with live ShPoseReceiver
	interactor.set_perch_hold_override(true)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, top_1 + Vector3.UP * 0.25))
	await _ticks(1)
	events.clear()

	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	await _ticks(8)
	await process_frame

	var tok_l := receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT)
	var tok_r := receiver.slot_token(ShSupportTarget.SLOT_RIGHT_FOOT)
	var state_l := receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT)
	var state_r := receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT)
	_check(tok_l > 0 and tok_r > 0
		and state_l == ShPoseSlotFsm.STATE_HELD
		and state_r == ShPoseSlotFsm.STATE_HELD,
		"Live #129 ShPoseReceiver settles both feet to STATE_HELD on ParkourPole_01")

	# Measure foot sole errors over 10 ticks while ShGroundFootSensor runs underneath
	var max_l_cm := 0.0
	var max_r_cm := 0.0
	var station_preserved := true
	for _tick in 10:
		await physics_frame
		await process_frame
		var lt := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT)
		var rt := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT)
		if lt == null or rt == null \
			or lt.source != ShSupportTarget.Source.STATION \
			or rt.source != ShSupportTarget.Source.STATION \
			or receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) != tok_l \
			or receiver.slot_token(ShSupportTarget.SLOT_RIGHT_FOOT) != tok_r:
			station_preserved = false
		var err_l := receiver.slot_error_metres(ShSupportTarget.SLOT_LEFT_FOOT)
		var err_r := receiver.slot_error_metres(ShSupportTarget.SLOT_RIGHT_FOOT)
		if err_l >= 0.0:
			max_l_cm = maxf(max_l_cm, err_l * 100.0)
		if err_r >= 0.0:
			max_r_cm = maxf(max_r_cm, err_r * 100.0)
	_check(station_preserved and max_l_cm <= MAX_FOOT_ERROR_CM and max_r_cm <= MAX_FOOT_ERROR_CM,
		"Held perch feet resist ShGroundFootSensor and stay <= %.1f cm (L=%.2f cm, R=%.2f cm)"
		% [MAX_FOOT_ERROR_CM, max_l_cm, max_r_cm])

	# Orbit aim with A (left) and S (back): tokens stay intact while local_transform orbits soles cleanly
	var before_left_world := receiver.slot_world_transform(ShSupportTarget.SLOT_LEFT_FOOT).origin
	player.set_touch_move(Vector2.LEFT)
	var orbit_max_l_cm := 0.0
	var orbit_max_r_cm := 0.0
	for _tick in 16:
		await physics_frame
		await process_frame
		var err_l := receiver.slot_error_metres(ShSupportTarget.SLOT_LEFT_FOOT)
		var err_r := receiver.slot_error_metres(ShSupportTarget.SLOT_RIGHT_FOOT)
		if err_l >= 0.0:
			orbit_max_l_cm = maxf(orbit_max_l_cm, err_l * 100.0)
		if err_r >= 0.0:
			orbit_max_r_cm = maxf(orbit_max_r_cm, err_r * 100.0)
	player.set_touch_move(Vector2.ZERO)
	var after_left_world := receiver.slot_world_transform(ShSupportTarget.SLOT_LEFT_FOOT).origin
	_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) == tok_l
		and receiver.slot_token(ShSupportTarget.SLOT_RIGHT_FOOT) == tok_r
		and before_left_world.distance_to(after_left_world) > 0.04
		and orbit_max_l_cm <= MAX_FOOT_ERROR_CM
		and orbit_max_r_cm <= MAX_FOOT_ERROR_CM,
		"Aiming on perch orbits foot targets via update_local_transform with <= %.1f cm error (L=%.2f cm, R=%.2f cm)"
		% [MAX_FOOT_ERROR_CM, orbit_max_l_cm, orbit_max_r_cm])

	# Hop to Pole_02: feet release during flight and acquire fresh tokens on Pole_02
	player.set_touch_move(Vector2.UP)
	await _ticks(12)
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	player.set_touch_move(Vector2.ZERO)
	await _ticks(3)
	await process_frame
	var free_during_hop := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null \
		and receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT) == null
	for _tick in 55:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING \
			and interactor.get_active_support() == pole_2:
			break
	await _ticks(8)
	await process_frame
	var tok_l2 := receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT)
	var tok_r2 := receiver.slot_token(ShSupportTarget.SLOT_RIGHT_FOOT)
	var hop_err_l_cm := receiver.slot_error_metres(ShSupportTarget.SLOT_LEFT_FOOT) * 100.0
	var hop_err_r_cm := receiver.slot_error_metres(ShSupportTarget.SLOT_RIGHT_FOOT) * 100.0
	_check(free_during_hop
		and tok_l2 > tok_l and tok_r2 > tok_r
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT) == ShPoseSlotFsm.STATE_HELD
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_HELD
		and hop_err_l_cm >= 0.0 and hop_err_l_cm <= MAX_FOOT_ERROR_CM
		and hop_err_r_cm >= 0.0 and hop_err_r_cm <= MAX_FOOT_ERROR_CM,
		"PoleHop releases feet in flight and locks fresh tokens on Pole_02 <= %.1f cm (L=%.2f cm, R=%.2f cm)"
		% [MAX_FOOT_ERROR_CM, hop_err_l_cm, hop_err_r_cm])

	# Releasing Left Shift releases station foot locks cleanly
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	await process_frame
	var lt_after_release := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT)
	var rt_after_release := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT)
	var released_station_locks := (lt_after_release == null or lt_after_release.source != ShSupportTarget.Source.STATION) \
		and (rt_after_release == null or rt_after_release.source != ShSupportTarget.Source.STATION)
	_check(released_station_locks and not interactor.has_active_station(),
		"Releasing Left Shift releases Source.STATION foot locks cleanly")

	# Re-perch on Pole_01, then call Player.reset_player(): clears interactor and ShPoseReceiver immediately
	interactor.set_perch_hold_override(true)
	player.travel_to(Transform3D(Basis.IDENTITY, top_1 + Vector3.UP * 0.25))
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.perch_phase == InteractorScript.PerchPhase.PERCHING:
			break
	await _ticks(6)
	await process_frame
	var locked_before_reset := receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) > 0 \
		and receiver.slot_token(ShSupportTarget.SLOT_RIGHT_FOOT) > 0
	player.reset_player()
	interactor.set_perch_hold_override(false)
	var expected_plaza := Vector3(0.0, 0.1, 6.0)
	_check(locked_before_reset
		and not interactor.has_active_station()
		and not player.chibi.is_external_control_active()
		and events.released.size() == 1
		and events.released[0].reason == &"reset"
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_FREE
		and player.chibi.global_position.distance_to(expected_plaza) < 0.25,
		"Player.reset_player() during PolePerch returns to Plaza, emits 'reset', and clears ShPoseReceiver immediately")

	interactor.clear_perch_hold_override()
	events.disconnect_all()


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


func _send_touch(touch_controls: Node, index: int, pressed: bool, position: Vector2) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	touch_controls.call("_input", event)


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
