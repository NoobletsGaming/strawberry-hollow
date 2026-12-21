extends "res://tests/sandboxed_test.gd"

## Balance beam and rope gameplay, with and without a pose receiver.
const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const BEAM_SCENE := preload("res://features/stations/balance/beam/parkour_balance_beam.tscn")
const ROPE_SCENE := preload("res://features/stations/balance/rope/balance_rope.tscn")
const POST_SCENE := preload("res://features/stations/balance/rope/balance_rope_post.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const InteractorScript := preload("res://features/stations/core/chibi_station_interactor.gd")

var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	print("=== CHIBI STATION BALANCE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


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

	await _test_bare_beam_automatic_entry_and_crossing(fixture, character, interactor, beam)
	await _test_bare_beam_mid_release_jump_obstacle_and_reset(fixture, character, interactor, beam)
	await _test_bare_beam_rejections_and_support_loss(fixture, character, interactor, beam)
	await _test_bare_rope_endpoint_bend_reversal_and_release(character, interactor, rope)

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_bare_beam_automatic_entry_and_crossing(
	_fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	beam: ParkourBalanceBeam
) -> void:
	var events := _attach_event_log(interactor)
	var beam_mid := beam.to_global(Vector3(0.0, beam.beam_radius, -4.0))

	# A slow approach mounts without Grip.
	interactor.set_perch_hold_override(false)
	_reset_bare(character, Vector3(0.0, 1.62, -2.55))
	await _ticks(4)
	events.clear()
	character.set_intent(Vector3.FORWARD * 0.20, false, false)
	var mounted := false
	for _tick in 65:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM:
			mounted = true
			break
	var reached_mid := false
	var stepped_off := false
	if mounted:
		character.set_intent(Vector3.FORWARD, false, false)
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
		"Slow approach without Grip mounts BalanceBeam and steps onto BeamEndPad (z=%.2fm)"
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

	# Slide exits after the latch, even after Grip is released.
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
	await _ticks(5)
	var stayed := interactor.has_balance_footing() and character.is_external_control_active() \
		and events.released.is_empty()
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	await _ticks(45)
	_check(was_balancing and stayed and not interactor.has_active_station()
		and not character.is_external_control_active() and events.released.size() == 1
		and events.released[0].reason == &"dropped",
		"Slide drops from the beam without immediately reattaching")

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

	# A valid offer needs no Grip.
	interactor.set_perch_hold_override(false)
	_reset_bare(character, beam_mid)
	var c_free := interactor.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -1.0, false)
	var r_free := interactor.request_station_entry(beam_cap.make_landing_offer(c_free))
	_check(r_free.accepted, "A valid BALANCE_BEAM offer is accepted without Grip")
	interactor.release_active_station(&"cancelled")
	_reset_bare(character, Vector3(4.0, 0.1, 0.0))
	await _ticks(1)
	_reset_bare(character, beam_mid)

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

	# Approach the endpoint slowly without Grip.
	interactor.set_perch_hold_override(false)
	_reset_bare(character, Vector3(-8.57, 0.88, -4.45))
	await _ticks(5)
	events.clear()
	character.set_intent(Vector3.FORWARD * 0.20, false, false)
	var mounted := false
	for _tick in 70:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			mounted = true
			break
	var crossed_bend := false
	if mounted:
		character.set_intent(Vector3.FORWARD, false, false)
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
		"Slow approach without Grip mounts BalanceRope, rounds the bend, and steps off ('completed')")

	# Grip release retains rope balance until Slide.
	var mid_bend := (bend.start + bend.end) * 0.5
	var mid_pos := rope.feet_at(mid_bend)
	interactor.set_perch_hold_override(true)
	_reset_bare(character, mid_pos + Vector3.UP * 0.08)
	await _ticks(1)
	events.clear()
	for _tick in 30:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE:
			break
	var on_rope := interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_ROPE
	interactor.set_perch_hold_override(false)
	await _ticks(5)
	var stayed := interactor.has_balance_footing() and events.released.is_empty()
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	_check(on_rope and stayed and not interactor.has_active_station()
		and events.released.size() == 1 and events.released[0].reason == &"dropped",
		"Grip release retains rope balance until Slide drops")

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
		"rooftop_parkour_gym.tscn exposes Player, StationInteractor, BalanceRopePractice, and BalanceBeam_01")
	if player == null or interactor == null or rope == null or beam == null:
		gym.queue_free()
		current_scene = null
		await process_frame
		return

	for with_receiver: bool in [true, false]:
		if not with_receiver:
			interactor.set_pose_receiver(null)
		var label := "live receiver" if with_receiver else "no receiver"
		await _test_gym_rope_crossing(player, interactor, rope, false, label)
		await _test_gym_rope_crossing(player, interactor, rope, true, label)
		await _test_gym_beam_crossing(player, interactor, beam, beam_start, beam_end, label)
	interactor.clear_pose_receiver_override()
	await _test_gym_release_jump_and_reset(player, interactor, beam, rope)

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_gym_rope_crossing(
	player: ChibiPlayer,
	interactor: InteractorScript,
	rope: BalanceRope,
	reverse: bool,
	label: String
) -> void:
	label = "%s %s" % ["reverse" if reverse else "forward", label]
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

	var target_after_bend := bend.start - 0.30 if reverse else bend.end + 0.30
	var crossed_bend := false
	for _tick in 280:
		await _ticks(1)
		if (interactor.balance_progress <= target_after_bend if reverse else interactor.balance_progress >= target_after_bend):
			crossed_bend = true
			break
	_check(crossed_bend and interactor.has_active_station(),
		"BalanceRopePractice %s rounds the bend" % label)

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
	_check(stepped_off and player.chibi.is_on_floor(),
		"BalanceRopePractice %s steps cleanly onto far pad" % label)

	interactor.clear_perch_hold_override()


func _test_gym_beam_crossing(
	player: ChibiPlayer,
	interactor: InteractorScript,
	beam: ParkourBalanceBeam,
	beam_start: StaticBody3D,
	beam_end: StaticBody3D,
	label: String
) -> void:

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

	if mounted:
		player.set_touch_move(Vector2.ZERO)
		await _ticks(12)
		_check(interactor.has_active_station(), "Beam stays mounted while idle %s" % label)
		player.set_touch_move(Vector2.UP)
		for _tick in 360:
			await _ticks(1)
			if not interactor.has_active_station():
				break
	player.set_touch_move(Vector2.ZERO)
	await _ticks(8)
	_check(mounted and not interactor.has_active_station()
		and player.chibi.is_on_floor()
		and player.chibi.global_position.z < beam.global_position.z - beam.beam_length + 0.35,
		"BalanceBeam_01 %s steps onto BeamEndPad (z=%.2fm)"
		% [label, player.chibi.global_position.z])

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
	interactor: InteractorScript,
	beam: ParkourBalanceBeam,
	rope: BalanceRope
) -> void:
	var events := _attach_event_log(interactor)

	# Grip release preserves formation and locks until Slide.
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
	var in_formation := interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_BALANCE_BEAM
	interactor.set_perch_hold_override(false)
	await _ticks(3)
	await process_frame
	var stayed: bool = interactor.has_active_station()
	player.set_touch_actions(false, true)
	await _ticks(2)
	player.set_touch_actions(false, false)
	await process_frame
	var exited_formation: bool = not interactor.has_active_station() \
		and events.released.size() == 1 \
		and events.released[0].reason == &"dropped"
	_check(in_formation and stayed and exited_formation,
		"Grip release retains beam balance and Slide drops")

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
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	await _ticks(2)
	await process_frame
	_check(not interactor.has_active_station()
		and player.chibi.velocity.y > 1.0
		and events.released.size() == 1
		and events.released[0].reason == &"jumped",
		"Jumping from BalanceRopePractice post bend releases the station")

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
