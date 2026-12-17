extends "res://tests/sandboxed_test.gd"

## Comprehensive verification for ParkourStationInteractor BalanceBeam & BalanceRope
## support and live #129 ShPoseReceiver foot + post-grip hand handoff:
## 1. Bare ShCharacter3D + ParkourStationInteractor + ParkourBalanceBeam & BalanceRope (pose_receiver == null)
##    - Without Left Shift / GRIP: no auto-latch; walking/stepping easily falls off narrow beam/rope
##    - With Left Shift / GRIP held: enters BalanceBeam / BalanceRope, walks, reverses, steps off ('completed'),
##      jumps off ('jumped'), guides around 90-deg rope bend, blocks cleanly on obstacle
##    - Releasing Left Shift mid-beam/mid-rope: immediately releases ('released') to normal standing locomotion -> falls off
##    - Rejection matrix (hold_not_pressed, cooldown, wrong_contact, blocked, stale_offer, wrong_state)
##    - Support removal ('support_lost') and reset_to() ('reset')
## 2. Full rooftop_gym_new_chibi.tscn (Zone4_AerialCircuit/BalanceRopePractice + BalanceBeam_01)
##    - End-to-end both WITH live #129 ShPoseReceiver and WITHOUT (set_pose_receiver(null))
##    - BeamIdle / BeamWalk balance formation on ChibiAnimationPresenter while holding Shift, cleared on release
##    - Live #129 IK checks: <= 3.0 cm foot sole error on rounded beam/rope against ShGroundFootSensor,
##      <= 3.0 cm inside-hand palm error on BalanceRopePost_2 collar (left forward, right reverse, opposite hand free),
##      clean release on bend exit, Shift-release, jump-off, step-off, and Player.reset_player()

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const BEAM_SCENE := preload("res://features/stations/balance_beam/parkour_balance_beam.tscn")
const ROPE_SCENE := preload("res://features/stations/balance_rope/balance_rope.tscn")
const POST_SCENE := preload("res://features/stations/balance_rope/balance_rope_post.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/interactor/parkour_station_interactor.gd")
const MAX_IK_ERROR_CM := 3.0

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_shared_footing_isolation()
	_test_contacts_on_moving_support()
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	print("=== CHIBI STATION BALANCE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_shared_footing_isolation() -> void:
	var footing_script := preload("res://features/stations/movement/balance_footing.gd")
	var first := footing_script.new()
	var second := footing_script.new()
	first.reset(2.0, 1.0, 8.0)
	second.reset(5.0, -1.0, 8.0)
	var second_foot := second.foot_at(0, 1.0)
	first.advance(2.0, 2.1, 0.06)
	_check(first.foot_at(1, 1.0).y > 0.0 or first.foot_at(0, 1.0).y > 0.0,
		"Shared footing advances a swinging foot")
	_check(second.foot_at(0, 1.0).is_equal_approx(second_foot),
		"Separate actors keep independent footing")


func _test_contacts_on_moving_support() -> void:
	var contacts := ParkourStationContacts.new()
	var receiver := ShPoseReceiver.new()
	contacts.set_receiver(receiver)
	var support := Node3D.new()
	root.add_child(support)
	var slot := ShSupportTarget.SLOT_LEFT_FOOT
	var local_pose := Transform3D(Basis.IDENTITY, Vector3(0.4, 0.0, 0.0))
	contacts.set_target(slot, support, local_pose)
	var token := receiver.slot_token(slot)
	support.global_transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(2.0, 1.0, 3.0))
	receiver.validate_and_advance(0.1, Engine.get_physics_frames(), 0.06, 0.10, false)
	_check(token > 0 and receiver.slot_world_transform(slot).origin.is_equal_approx(
		(support.global_transform * local_pose).origin), "Station contact follows moving support")
	contacts.release_all()
	_check(receiver.slot_token(slot) == 0, "Station contacts release owned targets")
	support.free()


func _run_bare_character_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BareBalanceFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := _make_box(fixture, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(48.0, 1.0, 48.0))
	floor_body.collision_layer = 1

	# Elevated BalanceBeam with start/end pads
	_make_box(fixture, "BeamStartPad", Vector3(0.0, 0.8, -1.5), Vector3(3.0, 1.6, 2.8))
	var beam := BEAM_SCENE.instantiate() as ParkourBalanceBeam
	beam.name = "BareBeam"
	beam.position = Vector3(0.0, 1.6, -3.0)
	beam.beam_length = 8.0
	fixture.add_child(beam)
	_make_box(fixture, "BeamEndPad", Vector3(0.0, 0.8, -12.5), Vector3(3.0, 1.6, 2.8))

	# 3-post 90-degree BalanceRope with start/end pads
	var rope_root := Node3D.new()
	rope_root.name = "BareRopePractice"
	fixture.add_child(rope_root)
	var posts: Array[BalanceRopePost] = []
	for pt in [Vector3(-9.0, 0.0, -5.0), Vector3(-9.0, 0.0, -9.0), Vector3(-13.0, 0.0, -9.0)]:
		var post := POST_SCENE.instantiate() as BalanceRopePost
		post.name = "Post_%d" % (posts.size() + 1)
		rope_root.add_child(post)
		post.position = pt
		posts.append(post)
	var rope := ROPE_SCENE.instantiate() as BalanceRope
	rope.name = "BareRope"
	rope_root.add_child(rope)
	rope.set_posts(posts)
	_make_box(rope_root, "RopeStartPad", Vector3(-8.57, 0.426, -4.10), Vector3(1.7, 0.852, 1.8))
	_make_box(rope_root, "RopeEndPad", Vector3(-13.90, 0.426, -9.43), Vector3(1.8, 0.852, 1.7))

	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "BareChibi"
	character.collision_layer = 2
	character.collision_mask = 1
	character.position = Vector3(4.0, 0.1, 0.0)
	fixture.add_child(character)

	var interactor := InteractorScript.new()
	interactor.name = "StationInteractor"
	character.add_child(interactor)

	await _ticks(3)

	_check(interactor.character == character and interactor.get_pose_receiver() == null,
		"Bare balance fixture binds ShCharacter3D with pose_receiver == null")

	await _test_bare_beam_no_shift_and_shift_crossing(fixture, character, interactor, beam)
	await _test_bare_beam_mid_release_jump_obstacle_and_reset(fixture, character, interactor, beam)
	await _test_bare_beam_rejections_and_support_loss(fixture, character, interactor, beam)
	await _test_bare_rope_endpoint_bend_reversal_and_release(character, interactor, rope)

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_bare_beam_no_shift_and_shift_crossing(
	_fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	beam: ParkourBalanceBeam
) -> void:
	var events := _attach_event_log(interactor)
	var beam_mid := beam.to_global(Vector3(0.0, beam.beam_radius, -4.0))

	# 1. Landing on beam WITHOUT Shift stays in normal locomotion and easily falls off sideways
	interactor.set_perch_hold_override(false)
	_reset_bare(character, beam_mid + Vector3.UP * 0.25)
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if character.is_on_floor():
			break
	var stayed_normal := character.is_on_floor() \
		and not interactor.has_active_station() \
		and not interactor.has_balance_footing() \
		and events.entered.is_empty()
	for _tick in 30:
		character.set_intent(Vector3.RIGHT, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	_check(stayed_normal and character.global_position.y < beam_mid.y - 0.25,
		"Without Left Shift, landing on BalanceBeam stays in normal locomotion and falls off sideways (y=%.2fm)"
		% character.global_position.y)

	# 2. Walking from BeamStartPad onto BalanceBeam WITH Left Shift crosses and steps off onto BeamEndPad
	_reset_bare(character, Vector3(0.0, 1.62, -2.55))
	await _ticks(4)
	events.clear()
	interactor.set_perch_hold_override(true)
	character.set_intent(Vector3.FORWARD, false, false)
	var mounted := false
	for _tick in 65:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			mounted = true
			break
	var reached_mid := false
	var stepped_off := false
	if mounted:
		for _tick in 360:
			await _ticks(1)
			if interactor.balance_progress >= 4.0:
				reached_mid = true
			if not interactor.has_active_station():
				stepped_off = true
				break
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(8)
	_check(mounted and reached_mid and stepped_off
		and character.is_on_floor()
		and character.global_position.z < beam.global_position.z - beam.beam_length + 0.35
		and events.entered.size() == 1
		and events.released.size() == 1
		and events.released[0].reason == &"completed",
		"Holding Left Shift crosses BalanceBeam and steps off cleanly onto BeamEndPad (z=%.2fm)"
		% character.global_position.z)

	# 3. Reversal mid-beam via BalanceFooting.prepare_turn()
	_reset_bare(character, beam_mid + Vector3.UP * 0.08)
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			break
	var start_prog := interactor.balance_progress
	for _tick in 45:
		character.set_intent(Vector3.FORWARD, false, false)
		await _ticks(1)
	var after_fwd := interactor.balance_progress
	for _tick in 85:
		character.set_intent(Vector3.BACK * 0.65, false, false)
		await _ticks(1)
	var after_rev := interactor.balance_progress
	character.set_intent(Vector3.ZERO, false, false)
	_check(after_fwd > start_prog + 0.70 and after_rev < after_fwd - 0.50
		and absf(angle_difference(character.global_rotation.y, PI)) < 0.08
		and interactor.has_balance_footing(),
		"BalanceBeam walks forward and reverses smoothly at partial speed (%.2f -> %.2f -> %.2f)"
		% [start_prog, after_fwd, after_rev])

	interactor.release_active_station(&"cancelled")
	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_beam_mid_release_jump_obstacle_and_reset(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	beam: ParkourBalanceBeam
) -> void:
	var events := _attach_event_log(interactor)
	var beam_mid := beam.to_global(Vector3(0.0, beam.beam_radius, -4.0))

	# 1. Releasing Left Shift in the middle of the beam returns to normal locomotion and falls off
	interactor.set_perch_hold_override(true)
	_reset_bare(character, beam_mid + Vector3.UP * 0.08)
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			break
	var was_balancing := interactor.has_balance_footing()
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	var released_ok: bool = not interactor.has_active_station() \
		and not character.is_external_control_active() \
		and is_zero_approx(interactor.beam_cooldown) \
		and events.released.size() == 1 \
		and events.released[0].reason == &"released"
	# Re-pressing Left Shift immediately re-enters BalanceBeam without a walk delay
	interactor.set_perch_hold_override(true)
	await _ticks(2)
	var reentered_immediately := interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	for _tick in 30:
		character.set_intent(Vector3.LEFT, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	_check(was_balancing and released_ok and reentered_immediately and character.global_position.y < beam_mid.y - 0.25,
		"Releasing Left Shift mid-beam exits cleanly, re-pressing re-enters immediately, and staying released falls off (y=%.2fm)"
		% character.global_position.y)

	# 2. Pressing Jump mid-beam launches cleanly ('jumped')
	interactor.set_perch_hold_override(true)
	_reset_bare(character, beam_mid + Vector3.UP * 0.08)
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.has_balance_footing():
			break
	character.set_intent(Vector3.ZERO, true, false)
	await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(2)
	_check(not interactor.has_active_station()
		and not character.is_external_control_active()
		and interactor.beam_cooldown > 0.20
		and character.velocity.y > 3.0
		and events.released.size() == 1
		and events.released[0].reason == &"jumped",
		"Jump on BalanceBeam launches off and releases cleanly ('jumped')")

	# 3. Obstacle on beam blocks advance without detaching
	_reset_bare(character, beam_mid + Vector3.UP * 0.08)
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.has_balance_footing():
			break
	var blocker := _make_box(fixture, "BeamBlocker", beam_mid + Vector3(0.0, 0.7, -0.9), Vector3(1.2, 1.4, 0.3))
	await _ticks(2)
	var before_block := interactor.balance_progress
	for _tick in 35:
		character.set_intent(Vector3.FORWARD, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	var blocked_prog := interactor.balance_progress
	blocker.queue_free()
	await _ticks(2)
	_check(interactor.has_balance_footing() and blocked_prog < before_block + 0.75,
		"Obstacle on BalanceBeam stops advance without detaching (prog %.2f -> %.2f)"
		% [before_block, blocked_prog])

	# 4. reset_to() during BalanceBeam releases ('reset') and clears beam_cooldown
	interactor.beam_cooldown = 0.25
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.1, 0.0)))
	_check(not interactor.has_active_station()
		and not character.is_external_control_active()
		and is_zero_approx(interactor.beam_cooldown)
		and events.released.size() == 1
		and events.released[0].reason == &"reset",
		"reset_to() during BalanceBeam emits 'reset' and clears beam_cooldown")

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_beam_rejections_and_support_loss(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	beam: ParkourBalanceBeam
) -> void:
	var events := _attach_event_log(interactor)
	var beam_cap := beam.get_node("StationCapability") as ParkourBalanceBeamCapability
	var beam_mid := beam.to_global(Vector3(0.0, beam.beam_radius, -4.0))

	# 1. hold_not_pressed
	interactor.set_perch_hold_override(false)
	_reset_bare(character, beam_mid)
	var c_hold := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	var r_hold := interactor.request_station_entry(beam_cap.make_landing_offer(c_hold))
	_check(not r_hold.accepted and r_hold.reason == &"hold_not_pressed",
		"BALANCE_BEAM offer without Left Shift is rejected with 'hold_not_pressed'")

	# 2. cooldown
	interactor.set_perch_hold_override(true)
	interactor.beam_cooldown = 0.25
	var c_cd := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	var r_cd := interactor.request_station_entry(beam_cap.make_landing_offer(c_cd))
	interactor.beam_cooldown = 0.0
	_check(not r_cd.accepted and r_cd.reason == &"cooldown",
		"BALANCE_BEAM offer during beam_cooldown is rejected with 'cooldown'")

	# 3. wrong_contact (rising velocity.y > 1.5)
	character.velocity = Vector3(0.0, 2.5, 0.0)
	var c_up := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -0.5, false)
	var r_up := interactor.request_station_entry(beam_cap.make_landing_offer(c_up))
	character.velocity = Vector3.ZERO
	_check(not r_up.accepted and r_up.reason == &"wrong_contact",
		"BALANCE_BEAM offer while moving up (>1.5 m/s) is rejected with 'wrong_contact'")

	# 4. blocked (overhead collider)
	var ceiling := _make_box(fixture, "BeamCeiling", beam_mid + Vector3(0.0, 0.7, 0.0), Vector3(1.5, 0.4, 1.5))
	await _ticks(2)
	_reset_bare(character, beam_mid)
	var c_blk := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -0.5, false)
	var r_blk := interactor.request_station_entry(beam_cap.make_landing_offer(c_blk))
	ceiling.queue_free()
	await _ticks(2)
	_check(not r_blk.accepted and r_blk.reason == &"blocked",
		"BALANCE_BEAM offer with blocked headroom is rejected with 'blocked'")

	# 5. stale_offer
	_reset_bare(character, beam_mid)
	var c_stale := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -0.5, false)
	c_stale.physics_frame = Engine.get_physics_frames() - 1
	var r_stale := interactor.request_station_entry(beam_cap.make_landing_offer(c_stale))
	_check(not r_stale.accepted and r_stale.reason == &"stale_offer",
		"Stale BALANCE_BEAM offer is rejected with 'stale_offer'")

	# 6. wrong_state while already balancing + support_lost when capability disabled
	_reset_bare(character, beam_mid)
	events.clear()
	var c_ok := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -0.5, false)
	var r_ok := interactor.request_station_entry(beam_cap.make_landing_offer(c_ok))
	await _ticks(1)
	var c_ws := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -0.5, false)
	var o_ws := beam_cap.make_offer(c_ws, beam_mid, 0.0)
	var r_ws := interactor.request_station_entry(o_ws)
	_check(r_ok.accepted and not r_ws.accepted and r_ws.reason == &"wrong_state",
		"BALANCE_BEAM offer while already balancing is rejected with 'wrong_state'")

	beam_cap.enabled = false
	await _ticks(2)
	beam_cap.enabled = true
	_check(not interactor.has_active_station()
		and not character.is_external_control_active()
		and events.released.size() == 1
		and events.released[0].reason == &"support_lost",
		"Disabling active BalanceBeam capability releases once ('support_lost')")

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _test_bare_rope_endpoint_bend_reversal_and_release(
	character: ShCharacter3D,
	interactor: InteractorScript,
	rope: BalanceRope
) -> void:
	var events := _attach_event_log(interactor)
	var bend := rope.geometry.bends[0]

	# 1. Walking toward rope endpoint WITHOUT Left Shift does NOT auto-latch
	interactor.set_perch_hold_override(false)
	_reset_bare(character, Vector3(-8.57, 0.88, -4.45))
	await _ticks(5)
	events.clear()
	for _tick in 30:
		character.set_intent(Vector3.FORWARD, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	_check(not interactor.has_active_station() and events.entered.is_empty(),
		"Walking onto BalanceRope without Left Shift does not auto-latch")

	# 2. Holding Left Shift mounts endpoint, guides around 90-deg bend, and steps off onto far pad
	_reset_bare(character, Vector3(-8.57, 0.88, -4.45))
	await _ticks(5)
	events.clear()
	interactor.set_perch_hold_override(true)
	character.set_intent(Vector3.FORWARD, false, false)
	var mounted := false
	for _tick in 70:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			mounted = true
			break
	var crossed_bend := false
	if mounted:
		for _tick in 260:
			await _ticks(1)
			if interactor.balance_progress >= bend.end + 0.30:
				crossed_bend = true
				break
	# Steer along exit span (-X) to step off onto RopeEndPad
	var stepped_off := false
	if crossed_bend:
		character.set_intent(Vector3.LEFT, false, false)
		for _tick in 260:
			await _ticks(1)
			if not interactor.has_active_station():
				stepped_off = true
				break
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(8)
	_check(mounted and crossed_bend and stepped_off
		and character.is_on_floor()
		and events.entered.size() == 1
		and events.released.size() == 1
		and events.released[0].reason == &"completed",
		"Bare BalanceRope mounts endpoint, rounds 90-deg bend holding approach, and steps off ('completed')")

	# 3. Releasing Left Shift mid-rope exits ('released') and falls off narrow rope
	var mid_bend := (bend.start + bend.end) * 0.5
	var mid_pos := rope.feet_at(mid_bend)
	_reset_bare(character, mid_pos + Vector3.UP * 0.08)
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			break
	var on_rope := interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	var released_rope: bool = not interactor.has_active_station() \
		and events.released.size() == 1 \
		and events.released[0].reason == &"released"
	for _tick in 30:
		character.set_intent(Vector3.RIGHT, false, false)
		await _ticks(1)
	character.set_intent(Vector3.ZERO, false, false)
	_check(on_rope and released_rope and character.global_position.y < mid_pos.y - 0.25,
		"Releasing Left Shift mid-BalanceRope exits immediately and lets Chibi fall off (y=%.2fm)"
		% character.global_position.y)

	interactor.clear_perch_hold_override()
	events.disconnect_all()


func _run_rooftop_gym_suite() -> void:
	var gym := NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await _ticks(3)

	var player := gym.get_node_or_null("Player") as ChibiPlayer
	var interactor := gym.get_node_or_null("Player/StationInteractor") as InteractorScript
	var rope := gym.get_node_or_null("Zone4_AerialCircuit/BalanceRopePractice/BalanceRope") as BalanceRope
	var beam := gym.get_node_or_null("Zone4_AerialCircuit/BalanceBeam_01") as ParkourBalanceBeam
	var beam_start := gym.get_node_or_null("Zone4_AerialCircuit/BeamStartPad") as StaticBody3D
	var beam_end := gym.get_node_or_null("Zone4_AerialCircuit/BeamEndPad") as StaticBody3D

	_check(player != null and interactor != null and rope != null and beam != null
		and beam_start != null and beam_end != null,
		"rooftop_gym_new_chibi.tscn exposes Player, StationInteractor, BalanceRopePractice, and BalanceBeam_01")
	if player == null or interactor == null or rope == null or beam == null:
		gym.queue_free()
		current_scene = null
		await process_frame
		return

	var presenter := player.chibi.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var receiver := presenter.pose_receiver
	_check(modifier != null and receiver != null and interactor.get_pose_receiver() == receiver,
		"Rooftop Gym StationInteractor resolves live #129 ShPoseReceiver on Chibi")
	modifier.use_physics_interpolation = false

	# 1. Full BalanceRopePractice + BalanceBeam_01 WITH live #129 ShPoseReceiver
	await _test_gym_rope_crossing(player, presenter, interactor, receiver, rope, false, true)
	await _test_gym_rope_crossing(player, presenter, interactor, receiver, rope, true, true)
	await _test_gym_beam_crossing_and_ik(player, presenter, interactor, receiver, beam, beam_start, beam_end, true)

	# 2. Full BalanceRopePractice + BalanceBeam_01 WITHOUT pose_receiver (null)
	interactor.set_pose_receiver(null)
	_check(interactor.get_pose_receiver() == null,
		"set_pose_receiver(null) disables IK receiver for no-receiver balance verification")
	await _test_gym_rope_crossing(player, presenter, interactor, null, rope, false, false)
	await _test_gym_beam_crossing_and_ik(player, presenter, interactor, null, beam, beam_start, beam_end, false)
	interactor.clear_pose_receiver_override()
	_check(interactor.get_pose_receiver() == receiver,
		"clear_pose_receiver_override() restores live ShPoseReceiver")

	# 3. Shift-release mid-beam, jump from rope bend, and Player.reset_player()
	await _test_gym_release_jump_and_reset(player, presenter, interactor, receiver, beam, rope)

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_gym_rope_crossing(
	player: ChibiPlayer,
	presenter: ChibiAnimationPresenter,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	rope: BalanceRope,
	reverse: bool,
	expect_pose_locks: bool
) -> void:
	var label := "%s (%s)" % [
		"reverse" if reverse else "forward",
		"with ShPoseReceiver" if expect_pose_locks else "pose_receiver=null",
	]
	var bend := rope.geometry.bends[0]
	var start_pos := Vector3(-13.55, 0.88, -39.43) if reverse else Vector3(-8.57, 0.88, -34.45)
	var start_yaw := -PI * 0.5 if reverse else 0.0
	var approach_move := Vector2.RIGHT if reverse else Vector2.UP
	var exit_move := Vector2.DOWN if reverse else Vector2.LEFT

	interactor.set_perch_hold_override(false)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis(Vector3.UP, start_yaw), start_pos))
	await _ticks(6)

	interactor.set_perch_hold_override(true)
	player.set_touch_move(approach_move)
	var mounted := false
	for _tick in 80:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			mounted = true
			break
	_check(mounted, "BalanceRopePractice %s mounts from pad with Left Shift held" % label)
	if not mounted:
		player.set_touch_move(Vector2.ZERO)
		interactor.clear_perch_hold_override()
		return

	var expected_hand := ShSupportTarget.SLOT_RIGHT_HAND if reverse else ShSupportTarget.SLOT_LEFT_HAND
	var other_hand := ShSupportTarget.SLOT_LEFT_HAND if reverse else ShSupportTarget.SLOT_RIGHT_HAND
	var target_after_bend := bend.start - 0.30 if reverse else bend.end + 0.30
	var saw_beam_anim := false
	var hand_locked_samples := 0
	var wrong_hand_samples := 0
	var max_hand_err_cm := 0.0
	var max_foot_err_cm := 0.0
	var foot_station_preserved := true

	var crossed_bend := false
	for _tick in 280:
		await physics_frame
		await process_frame
		if presenter.get("_requested_state") in [&"BeamIdle", &"BeamWalk"]:
			saw_beam_anim = true
		if expect_pose_locks and receiver != null:
			for foot_slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
				var ft := receiver.slot_target(foot_slot)
				if ft == null or ft.source != ShSupportTarget.Source.STATION:
					foot_station_preserved = false
				if receiver.slot_state(foot_slot) == ShPoseSlotFsm.STATE_HELD:
					var ferr := receiver.slot_error_metres(foot_slot)
					if ferr >= 0.0:
						max_foot_err_cm = maxf(max_foot_err_cm, ferr * 100.0)
			if receiver.slot_target(other_hand) != null:
				wrong_hand_samples += 1
			var ht := receiver.slot_target(expected_hand)
			if ht != null and ht.source == ShSupportTarget.Source.STATION \
				and ht.intent == ShSupportTarget.Intent.LOCKED \
				and receiver.slot_state(expected_hand) == ShPoseSlotFsm.STATE_HELD:
				var herr := receiver.slot_error_metres(expected_hand)
				if herr >= 0.0:
					hand_locked_samples += 1
					max_hand_err_cm = maxf(max_hand_err_cm, herr * 100.0)
		if (interactor.balance_progress <= target_after_bend if reverse else interactor.balance_progress >= target_after_bend):
			crossed_bend = true
			break

	_check(crossed_bend and saw_beam_anim,
		"BalanceRopePractice %s rounds 90-deg bend in BeamWalk/BeamIdle formation" % label)

	if expect_pose_locks and receiver != null:
		_check(foot_station_preserved and max_foot_err_cm <= MAX_IK_ERROR_CM,
			"BalanceRopePractice %s feet resist ShGroundFootSensor <= %.1f cm (max=%.2f cm)"
			% [label, MAX_IK_ERROR_CM, max_foot_err_cm])
		_check(hand_locked_samples >= 6 and wrong_hand_samples == 0 and max_hand_err_cm <= MAX_IK_ERROR_CM,
			"BalanceRopePractice %s inside hand (%s) grips post collar <= %.1f cm (%d samples, max=%.2f cm, wrong=%d)"
			% [label, String(expected_hand), MAX_IK_ERROR_CM, hand_locked_samples, max_hand_err_cm, wrong_hand_samples])
		# After clearing the bend, the hand target should be released while feet stay held
		_check(receiver.slot_target(expected_hand) == null,
			"BalanceRopePractice %s releases post-grip hand after exiting the bend" % label)

	# Steer along exit span onto far pad
	player.set_touch_move(exit_move)
	var stepped_off := false
	for _tick in 260:
		await _ticks(1)
		if not interactor.has_active_station():
			stepped_off = true
			break
	player.set_touch_move(Vector2.ZERO)
	await _ticks(8)
	await process_frame
	var locks_cleared := true
	if expect_pose_locks and receiver != null:
		for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT,
			ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			var t := receiver.slot_target(slot)
			if t != null and t.source == ShSupportTarget.Source.STATION:
				locks_cleared = false
	_check(stepped_off and player.chibi.is_on_floor() and locks_cleared,
		"BalanceRopePractice %s steps cleanly onto far pad and releases station pose locks" % label)

	interactor.clear_perch_hold_override()


func _test_gym_beam_crossing_and_ik(
	player: ChibiPlayer,
	presenter: ChibiAnimationPresenter,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	beam: ParkourBalanceBeam,
	beam_start: StaticBody3D,
	beam_end: StaticBody3D,
	expect_pose_locks: bool
) -> void:
	var label := "with ShPoseReceiver" if expect_pose_locks else "pose_receiver=null"

	# 1. Cross BeamStartPad -> BalanceBeam_01 -> BeamEndPad with Left Shift held
	interactor.set_perch_hold_override(false)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, beam_start.global_position + Vector3(0.0, 0.82, -1.08)))
	await _ticks(6)

	interactor.set_perch_hold_override(true)
	player.set_touch_move(Vector2.UP)
	var mounted := false
	for _tick in 75:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			mounted = true
			break

	var saw_beam_idle := false
	var saw_beam_walk := false
	var max_foot_err_cm := 0.0
	var foot_station_preserved := true
	if mounted:
		# Pause briefly on beam to verify BeamIdle + both feet locked on rounded beam
		player.set_touch_move(Vector2.ZERO)
		for _tick in 12:
			await physics_frame
			await process_frame
			if presenter.get("_requested_state") == &"BeamIdle":
				saw_beam_idle = true
			if expect_pose_locks and receiver != null:
				for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
					var ft := receiver.slot_target(slot)
					if ft == null or ft.source != ShSupportTarget.Source.STATION:
						foot_station_preserved = false
					if receiver.slot_state(slot) == ShPoseSlotFsm.STATE_HELD:
						var err := receiver.slot_error_metres(slot)
						if err >= 0.0:
							max_foot_err_cm = maxf(max_foot_err_cm, err * 100.0)

		# Walk across to BeamEndPad
		player.set_touch_move(Vector2.UP)
		for _tick in 360:
			await physics_frame
			await process_frame
			if not interactor.has_active_station():
				break
			if presenter.get("_requested_state") == &"BeamWalk":
				saw_beam_walk = true
			if expect_pose_locks and receiver != null:
				for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
					var ft := receiver.slot_target(slot)
					if ft == null or ft.source != ShSupportTarget.Source.STATION:
						foot_station_preserved = false
					if receiver.slot_state(slot) == ShPoseSlotFsm.STATE_HELD:
						var err := receiver.slot_error_metres(slot)
						if err >= 0.0:
							max_foot_err_cm = maxf(max_foot_err_cm, err * 100.0)
	player.set_touch_move(Vector2.ZERO)
	await _ticks(8)
	_check(mounted and saw_beam_idle and saw_beam_walk
		and not interactor.has_active_station()
		and player.chibi.is_on_floor()
		and player.chibi.global_position.z < beam.global_position.z - beam.beam_length + 0.35,
		"BalanceBeam_01 %s enters BeamIdle/BeamWalk and steps onto BeamEndPad (z=%.2fm)"
		% [label, player.chibi.global_position.z])

	if expect_pose_locks and receiver != null:
		_check(foot_station_preserved and max_foot_err_cm <= MAX_IK_ERROR_CM,
			"BalanceBeam_01 %s feet stay locked <= %.1f cm against ShGroundFootSensor (max=%.2f cm)"
			% [label, MAX_IK_ERROR_CM, max_foot_err_cm])

	# 2. Reverse crossing BeamEndPad -> BalanceBeam_01 -> BeamStartPad
	player.travel_to(Transform3D(Basis(Vector3.UP, PI), beam_end.global_position + Vector3(0.0, 0.82, 1.08)))
	await _ticks(6)
	player.set_touch_move(Vector2.DOWN)
	var mounted_rev := false
	for _tick in 75:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			mounted_rev = true
			break
	var crossed_rev := false
	if mounted_rev:
		for _tick in 360:
			await _ticks(1)
			if not interactor.has_active_station():
				crossed_rev = true
				break
	player.set_touch_move(Vector2.ZERO)
	await _ticks(8)
	_check(mounted_rev and crossed_rev and player.chibi.is_on_floor()
		and player.chibi.global_position.z > beam.global_position.z - 0.35,
		"BalanceBeam_01 %s crosses in reverse onto BeamStartPad (z=%.2fm)"
		% [label, player.chibi.global_position.z])

	# 3. Side flyby outside beam width does not mount
	player.travel_to(Transform3D(Basis.IDENTITY, beam_start.global_position + Vector3(0.88, 0.82, -1.08)))
	await _ticks(4)
	player.set_touch_move(Vector2.UP)
	var side_mounted := false
	for _tick in 60:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			side_mounted = true
			break
	player.set_touch_move(Vector2.ZERO)
	_check(not side_mounted,
		"BalanceBeam_01 %s rejects parallel side flyby outside beam width" % label)

	interactor.clear_perch_hold_override()


func _test_gym_release_jump_and_reset(
	player: ChibiPlayer,
	presenter: ChibiAnimationPresenter,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	beam: ParkourBalanceBeam,
	rope: BalanceRope
) -> void:
	var events := _attach_event_log(interactor)

	# 1. Release Left Shift in the middle of BalanceBeam_01 -> exits formation, releases IK, falls off
	var beam_mid := beam.to_global(Vector3(0.0, beam.beam_radius, -4.0))
	interactor.set_perch_hold_override(true)
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, beam_mid + Vector3.UP * 0.08))
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			break
	await _ticks(6)
	await process_frame
	var in_formation: bool = presenter.get("_requested_state") in [&"BeamIdle", &"BeamWalk"]
	interactor.set_perch_hold_override(false)
	await _ticks(2)
	await process_frame
	var exited_formation: bool = not interactor.has_active_station() \
		and presenter.get("_requested_state") == &"Locomotion" \
		and events.released.size() == 1 \
		and events.released[0].reason == &"released"
	var lt := receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT)
	var rt := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT)
	var station_locks_gone := (lt == null or lt.source != ShSupportTarget.Source.STATION) \
		and (rt == null or rt.source != ShSupportTarget.Source.STATION)
	player.set_touch_move(Vector2.RIGHT)
	await _ticks(28)
	player.set_touch_move(Vector2.ZERO)
	_check(in_formation and exited_formation and station_locks_gone
		and player.chibi.global_position.y < beam_mid.y - 0.25,
		"Releasing Left Shift mid-BalanceBeam_01 exits formation, clears IK locks, and falls off (y=%.2fm)"
		% player.chibi.global_position.y)

	# 2. Jump from BalanceRopePractice post bend releases both foot and hand locks immediately
	var bend := rope.geometry.bends[0]
	var middle := (bend.start + bend.end) * 0.5
	var axis := rope.axis_at(middle)
	interactor.set_perch_hold_override(true)
	player.travel_to(Transform3D(Basis(Vector3.UP, atan2(-axis.x, -axis.z)), rope.feet_at(middle) + Vector3.UP * 0.08))
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			break
	await _ticks(8)
	await process_frame
	var had_hand := receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND) != null \
		or receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND) != null
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	await _ticks(2)
	await process_frame
	var all_cleared := true
	for slot in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT,
		ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
		var t := receiver.slot_target(slot)
		if t != null and t.source == ShSupportTarget.Source.STATION:
			all_cleared = false
	_check(had_hand and not interactor.has_active_station() and all_cleared
		and player.chibi.velocity.y > 1.0
		and events.released.size() == 1
		and events.released[0].reason == &"jumped",
		"Jumping from BalanceRopePractice post bend releases foot & hand locks cleanly ('jumped')")

	# 3. Player.reset_player() during BalanceRopePractice clears interactor & ShPoseReceiver immediately
	player.travel_to(Transform3D(Basis(Vector3.UP, atan2(-axis.x, -axis.z)), rope.feet_at(middle) + Vector3.UP * 0.08))
	await _ticks(1)
	events.clear()
	for _tick in 25:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			break
	await _ticks(6)
	await process_frame
	player.reset_player()
	interactor.set_perch_hold_override(false)
	var expected_plaza := Vector3(0.0, 0.1, 6.0)
	_check(not interactor.has_active_station()
		and not player.chibi.is_external_control_active()
		and events.released.size() == 1
		and events.released[0].reason == &"reset"
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_HAND) == ShPoseSlotFsm.STATE_FREE
		and player.chibi.global_position.distance_to(expected_plaza) < 0.25,
		"Player.reset_player() during BalanceRopePractice returns to Plaza, emits 'reset', and clears ShPoseReceiver")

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
