extends "res://tests/sandboxed_test.gd"

## Comprehensive verification for ParkourStationInteractor ZipLine & SlothLine support,
## actor-neutral ParkourLineCapability capture triggers, zipline flying/paragliding leg swing,
## and live #129 ShPoseReceiver LOCKED hand targets:
## 1. Bare ShCharacter3D on layer 1 + ParkourStationInteractor + ParkourLine (pose_receiver == null)
##    - Actor-neutral LineTrigger capture on layer 1 for both ZipLine and SlothLine
##    - ZipLine: pulley travel, downhill acceleration, flying swing reaching 1.0 halfway,
##      end dismount ('completed'), jump-off ('jumped'), slide-drop ('dropped'),
##      obstruction ('blocked'), support loss ('support_lost'), reset_to() ('reset'), rejections
##    - SlothLine: under-line hang, spring-damped rope sag & rebound, bidirectional crawl,
##      end dismount ('completed'), jump-off ('jumped'), slide-drop ('dropped'),
##      support loss ('support_lost'), reset_to() ('reset')
## 2. Full rooftop_gym_new_chibi.tscn (Zone4_AerialCircuit/ZipLine_01 & SlothLine_01)
##    - End-to-end both WITHOUT (set_pose_receiver(null)) and WITH live #129 ShPoseReceiver
##    - ZipLine_01: ZipStartTower run-up -> catch -> ZipGlide + flying leg-swing back halfway
##      -> assigned handle grips LOCKED hand IK <= 3.0 cm -> clear ZipEndBar onto ZipEndTower -> locks cleared
##    - SlothLine_01: SlothStartTower jump -> catch -> SlothHang/SlothCrawl + reversal
##      -> sagging rope LOCKED hand IK <= 3.0 cm -> Jump/Slide/Player.reset_player() -> locks cleared

const BARE_CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const LINE_SCENE := preload("res://features/stations/line/parkour_line.tscn")
const NEW_CHIBI_GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")
const InteractorScript := preload("res://features/stations/core/chibi_station_interactor.gd")
const MAX_IK_ERROR_CM := 3.0

class FixtureBounce extends ParkourStationTrampolineSupport:
	var bounces := 0

	func get_station_mode() -> ParkourStationOffer.Mode:
		return ParkourStationOffer.Mode.TRAMPOLINE

	func on_bounce_accepted() -> void:
		bounces += 1


var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_generic_line_handoff()
	await _run_bare_character_suite()
	await _run_rooftop_gym_suite()
	print("=== CHIBI STATION LINE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_generic_line_handoff() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	current_scene = fixture
	# A plain body holds the anchor well below the rider. The landing body is
	# directly below the middle of the line.
	var anchor_body := _make_box(fixture, "AnchorBody", Vector3(20, -4, 0), Vector3.ONE)
	var anchor := ParkourLineCapability.new()
	anchor.position = Vector3(0, 7, 0)
	anchor.end_offset = Vector3.FORWARD * 8.0
	anchor_body.add_child(anchor)
	var landing := _make_box(fixture, "LandingBody", Vector3(20, 1.2, -4), Vector3(3, 1, 3))
	var bounce := FixtureBounce.new()
	bounce.position.y = 0.5
	landing.add_child(bounce)
	var actor := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	actor.collision_layer = 2
	actor.collision_mask = 1
	actor.position = Vector3(24, 5, 0)
	fixture.add_child(actor)
	var interactor := InteractorScript.new()
	actor.add_child(interactor)
	var events := _attach_event_log(interactor)
	await _ticks(2)
	_reset_bare(actor, anchor.get_line_feet_at(0.5, false))
	var contact := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB)
	var offer := anchor.make_grab_offer(contact)
	var entered := offer != null and interactor.request_station_entry(offer).accepted
	_check(entered and anchor.is_line_occupied() and interactor.get_pose_receiver() == null
		and anchor.resolved_support_body() == anchor_body,
		"A plain collision body accepts a line anchor without stock art or IK")
	await _ticks(3)
	actor.set_intent(Vector3.ZERO, false, true)
	await _ticks(1)
	actor.set_intent(Vector3.ZERO, false, false)
	var dropped := not anchor.is_line_occupied() and events.released.size() == 1 and not interactor.has_active_station()
	for _tick in 45:
		await _ticks(1)
		if bounce.bounces > 0:
			break
	_check(dropped and bounce.bounces == 1 and events.released.size() >= 1
		and events.released[0].reason == &"dropped",
		"An actor drops from the generic line onto a trampoline without a reset")
	events.disconnect_all()
	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _run_bare_character_suite() -> void:
	var fixture := Node3D.new()
	fixture.name = "BareLineFixture"
	root.add_child(fixture)
	current_scene = fixture

	var floor_body := _make_box(fixture, "Floor", Vector3(0.0, -0.5, 0.0), Vector3(48.0, 1.0, 48.0))
	floor_body.collision_layer = 1

	# ZipLine setup with start & end towers
	_make_box(fixture, "ZipStartTower", Vector3(0.0, 1.45, -2.0), Vector3(3.4, 2.90, 3.2))
	var zip_line := LINE_SCENE.instantiate() as ParkourLine
	zip_line.name = "BareZipLine"
	zip_line.is_zip_line = true
	zip_line.end_offset = Vector3(0.0, -2.30, -11.0)
	zip_line.position = Vector3(0.0, 4.50, -3.55)
	fixture.add_child(zip_line)
	_make_box(fixture, "ZipEndTower", Vector3(0.0, 0.25, -16.5), Vector3(4.4, 0.50, 4.4))

	# SlothLine setup with start & end towers
	_make_box(fixture, "SlothStartTower", Vector3(8.0, 1.1, -2.0), Vector3(3.0, 2.2, 2.8))
	var sloth_line := LINE_SCENE.instantiate() as ParkourLine
	sloth_line.name = "BareSlothLine"
	sloth_line.is_zip_line = false
	sloth_line.end_offset = Vector3(0.0, 0.0, -9.0)
	sloth_line.position = Vector3(8.0, 3.25, -3.4)
	fixture.add_child(sloth_line)
	_make_box(fixture, "SlothEndTower", Vector3(8.0, 1.1, -13.8), Vector3(3.0, 2.2, 2.8))

	# Keep ShCharacter3D on default collision_layer = 1 to verify actor-neutral LineTrigger!
	var character := BARE_CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.name = "BareChibi"
	character.collision_layer = 1
	character.collision_mask = 1
	character.position = Vector3(-4.0, 0.1, 0.0)
	fixture.add_child(character)

	var interactor := InteractorScript.new()
	interactor.name = "StationInteractor"
	character.add_child(interactor)

	await _ticks(3)

	_check(interactor.character == character and interactor.get_pose_receiver() == null
		and character.collision_layer == 1,
		"Bare line fixture binds layer-1 ShCharacter3D with pose_receiver == null")

	await _test_bare_zipline_full_ride_jump_drop_and_guards(fixture, character, interactor, zip_line)
	await _test_bare_sloth_crawl_sag_jump_drop_and_guards(fixture, character, interactor, sloth_line)

	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_bare_zipline_full_ride_jump_drop_and_guards(
	fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	zip_line: ParkourLine
) -> void:
	var events := _attach_event_log(interactor)

	# 1. Run-up jump from ZipStartTower -> actor-neutral LineTrigger catch -> downhill accel -> full swing halfway -> end launch onto ZipEndTower
	_reset_bare(character, Vector3(0.0, 2.92, -0.8))
	await _ticks(6)
	events.clear()
	character.set_intent(Vector3.FORWARD, false, false)
	for _tick in 60:
		await _ticks(1)
		if character.global_position.z <= -3.15:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(2)
	character.set_intent(Vector3.FORWARD, false, false)

	var caught := false
	for _tick in 45:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			caught = true
			break
	var start_speed := interactor.zip_speed
	var start_pulley := zip_line.get_pulley_handle_world_pos()
	var early_swing := interactor.zip_swing_amount
	var saw_full_swing_halfway := false
	var peak_speed := start_speed
	var completed := false
	var pulley_travel := 0.0
	if caught:
		for _tick in 220:
			await _ticks(1)
			if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
				peak_speed = maxf(peak_speed, interactor.zip_speed)
				pulley_travel = maxf(pulley_travel, start_pulley.distance_to(zip_line.get_pulley_handle_world_pos()))
				if interactor.line_progress >= 0.50 and interactor.zip_swing_amount >= 0.99:
					saw_full_swing_halfway = true
			else:
				completed = true
				break
	character.set_intent(Vector3.ZERO, false, false)
	for _tick in 60:
		await _ticks(1)
		if character.is_on_floor():
			break

	var pulley_reset_err := zip_line.get_pulley_handle_world_pos().distance_to(
		zip_line.get_rope_world_pos_at_t(0.0) - Vector3.UP * 0.76
	)
	_check(caught and completed and not zip_line.is_line_occupied()
		and peak_speed > start_speed + 0.5 and pulley_travel > 5.0
		and early_swing < 0.25 and saw_full_swing_halfway
		and pulley_reset_err < 0.02
		and events.entered.size() == 1 and events.released.size() == 1
		and events.released[0].reason == &"completed"
		and character.is_on_floor() and character.global_position.z < -14.3,
		"Bare layer-1 ZipLine catches via LineTrigger, accelerates (%.2f->%.2f), hits full swing halfway, and launches onto ZipEndTower (z=%.2f)"
		% [start_speed, peak_speed, character.global_position.z])

	# 2. Mid-ride Jump dismount ('jumped')
	_reset_bare(character, zip_line.get_line_feet_at(0.25, true))
	await _ticks(1)
	events.clear()
	var contact_j := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var offer_j := zip_line.make_grab_offer(contact_j)
	var ok_j := offer_j != null and interactor.request_station_entry(offer_j).accepted
	await _ticks(8)
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	_check(ok_j and not interactor.has_active_station() and not zip_line.is_line_occupied()
		and character.velocity.y > 2.5 and interactor.line_cooldown > 0.2
		and events.released.size() == 1 and events.released[0].reason == &"jumped",
		"Bare ZipLine Jump launches forward+up ('jumped') and arms line_cooldown")

	# 3. Mid-ride Slide drop ('dropped')
	_reset_bare(character, zip_line.get_line_feet_at(0.30, true))
	events.clear()
	var ok_d := false
	for _tick in 8:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			ok_d = true
			break
	await _ticks(8)
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	_check(ok_d and not interactor.has_active_station() and not zip_line.is_line_occupied()
		and character.velocity.z < -2.0 and character.velocity.y <= 0.1
		and events.released.size() == 1 and events.released[0].reason == &"dropped",
		"Bare ZipLine Slide drops with forward carry ('dropped') and clears rider occupancy")

	# 4. Rejection matrix: cooldown_or_occupied, stale_offer
	var c_cd := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var o_cd := zip_line.make_grab_offer(c_cd)
	var res_cd := interactor.evaluate_station_offer(o_cd) if o_cd != null else null
	_check(res_cd != null and not res_cd.accepted and res_cd.reason == &"cooldown_or_occupied",
		"ZipLine rejects entry during line_cooldown ('cooldown_or_occupied')")

	_reset_bare(character, zip_line.get_line_feet_at(0.45, true))
	var c_stale := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var o_stale := zip_line.make_grab_offer(c_stale)
	_reset_bare(character, Vector3(-4.0, 0.1, 0.0))
	await _ticks(2)
	var res_stale := interactor.evaluate_station_offer(o_stale) if o_stale != null else null
	_check(res_stale != null and not res_stale.accepted and res_stale.reason == &"stale_offer",
		"ZipLine rejects stale-frame offer ('stale_offer')")

	# Mid-ride obstruction -> 'blocked'
	var mid_feet := zip_line.get_line_feet_at(0.35, true)
	var blocker := _make_box(fixture, "ZipBlocker", mid_feet + Vector3(0.0, 0.45, -1.2), Vector3(1.5, 1.4, 0.35))
	_reset_bare(character, mid_feet)
	events.clear()
	var ok_blk := false
	for _tick in 8:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			ok_blk = true
			break
	for _tick in 30:
		await _ticks(1)
		if not interactor.has_active_station():
			break
	blocker.queue_free()
	await _ticks(2)
	_check(ok_blk and not interactor.has_active_station() and not zip_line.is_line_occupied()
		and events.released.size() == 1 and events.released[0].reason == &"blocked",
		"Bare ZipLine releases cleanly on mid-ride obstruction ('blocked')")

	# Support disable -> 'support_lost' and reset_to() -> 'reset'
	_reset_bare(character, zip_line.get_line_feet_at(0.30, true))
	events.clear()
	var ok_sl := false
	for _tick in 8:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			ok_sl = true
			break
	zip_line.enabled = false
	await _ticks(2)
	zip_line.enabled = true
	_check(ok_sl and not interactor.has_active_station() and not zip_line.is_line_occupied()
		and events.released.size() == 1 and events.released[0].reason == &"support_lost",
		"Disabling active ZipLine releases rider cleanly ('support_lost')")

	_reset_bare(character, zip_line.get_line_feet_at(0.30, true))
	events.clear()
	var ok_rst := false
	for _tick in 8:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			ok_rst = true
			break
	await _ticks(4)
	_reset_bare(character, Vector3(-4.0, 0.1, 0.0))
	_check(ok_rst and not interactor.has_active_station() and not zip_line.is_line_occupied()
		and not character.is_external_control_active()
		and events.released.size() == 1 and events.released[0].reason == &"reset",
		"reset_to() during ZipLine releases cleanly ('reset') and frees pulley")

	events.disconnect_all()


func _test_bare_sloth_crawl_sag_jump_drop_and_guards(
	_fixture: Node3D,
	character: ShCharacter3D,
	interactor: InteractorScript,
	sloth_line: ParkourLine
) -> void:
	var events := _attach_event_log(interactor)

	# 1. Run-up jump from SlothStartTower -> actor-neutral LineTrigger catch -> sag -> crawl forward & reverse
	_reset_bare(character, Vector3(8.0, 2.22, -1.0))
	await _ticks(6)
	events.clear()
	character.set_intent(Vector3.FORWARD, false, false)
	for _tick in 55:
		await _ticks(1)
		if character.global_position.z <= -3.05:
			break
	character.set_intent(Vector3.FORWARD, true, false)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)

	var caught := false
	for _tick in 45:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_SLOTH_LINE:
			caught = true
			break
	# Let rope sag under weight
	await _ticks(35)
	var loaded_sag := sloth_line._current_sag
	var start_dist := interactor.line_distance
	character.set_intent(Vector3.FORWARD, false, false)
	await _ticks(55)
	var fwd_dist := interactor.line_distance
	var fwd_yaw := character.global_rotation.y
	character.set_intent(Vector3.BACK, false, false)
	await _ticks(55)
	var rev_dist := interactor.line_distance
	var rev_yaw := character.global_rotation.y
	character.set_intent(Vector3.ZERO, false, false)
	var yaw_delta_deg := rad_to_deg(absf(angle_difference(fwd_yaw, rev_yaw)))
	_check(caught and loaded_sag > 0.30 and fwd_dist > start_dist + 0.55
		and rev_dist < fwd_dist - 0.55 and yaw_delta_deg > 165.0,
		"Bare layer-1 SlothLine catches via LineTrigger, sags (%.2fm), and crawls bidirectionally (%.2f->%.2f->%.2f, turn=%.0f deg)"
		% [loaded_sag, start_dist, fwd_dist, rev_dist, yaw_delta_deg])

	# 2. Crawl to end -> auto-dismount ('completed')
	events.clear()
	character.set_intent(Vector3.BACK, false, false)
	var exited_end := false
	for _tick in 260:
		await _ticks(1)
		if not interactor.has_active_station():
			exited_end = true
			break
	character.set_intent(Vector3.ZERO, false, false)
	_check(exited_end and not sloth_line.is_line_occupied()
		and events.released.size() == 1 and events.released[0].reason == &"completed",
		"Bare SlothLine end-of-line crawl dismounts cleanly ('completed')")

	# 3. Jump-off ('jumped') and rope rebound back to rest_sag
	_reset_bare(character, sloth_line.get_line_feet_at(0.55, false))
	events.clear()
	var ok_j := false
	for _tick in 8:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_SLOTH_LINE:
			ok_j = true
			break
	await _ticks(30)
	character.set_intent(Vector3.ZERO, true, false)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	var jumped_ok: bool = ok_j and not interactor.has_active_station() and not sloth_line.is_line_occupied() \
		and character.velocity.y > 1.5 and events.released.size() == 1 and events.released[0].reason == &"jumped"
	_reset_bare(character, Vector3(-4.0, 0.1, 0.0))
	await _ticks(180)
	_check(jumped_ok and absf(sloth_line._current_sag - sloth_line.rest_sag) < 0.01,
		"Bare SlothLine Jump launches ('jumped') and rope rebounds back to rest_sag (%.3f)" % sloth_line._current_sag)

	# 4. Slide drop ('dropped')
	_reset_bare(character, sloth_line.get_line_feet_at(0.50, false))
	await _ticks(1)
	events.clear()
	var c_d := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var o_d := sloth_line.make_grab_offer(c_d)
	var ok_d := o_d != null and interactor.request_station_entry(o_d).accepted
	await _ticks(8)
	character.set_intent(Vector3.ZERO, false, true)
	await _ticks(2)
	character.set_intent(Vector3.ZERO, false, false)
	_check(ok_d and not interactor.has_active_station() and not sloth_line.is_line_occupied()
		and events.released.size() == 1 and events.released[0].reason == &"dropped",
		"Bare SlothLine Slide drops cleanly ('dropped')")

	events.disconnect_all()


func _run_rooftop_gym_suite() -> void:
	var gym := NEW_CHIBI_GYM_SCENE.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await _ticks(5)
	await process_frame

	var player := gym.get_node_or_null("Player") as ChibiPlayer
	var interactor := gym.get_node_or_null("Player/StationInteractor") as InteractorScript
	var zip_line := gym.get_node_or_null("Zone4_AerialCircuit/ZipLine_01") as ParkourLine
	var sloth_line := gym.get_node_or_null("Zone4_AerialCircuit/SlothLine_01") as ParkourLine
	var presenter := player.chibi.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter if player != null else null
	var receiver := presenter.pose_receiver if presenter != null else null
	var skeleton := player.chibi.get_node_or_null("VisualPivot/ChibiModel/Armature/Skeleton3D") as Skeleton3D if player != null else null

	_check(player != null and interactor != null and zip_line != null and sloth_line != null
		and presenter != null and receiver != null and skeleton != null,
		"rooftop_gym_new_chibi.tscn wires Player, StationInteractor, ZipLine_01, SlothLine_01, and live ShPoseReceiver")
	if player == null or interactor == null or zip_line == null or sloth_line == null or presenter == null or receiver == null or skeleton == null:
		gym.queue_free()
		return

	# Verify ZipLine_01 cable segments span cleanly along end_offset (no stray vertical segment at top)
	var zip_seg_first := zip_line.get_node_or_null("RopeSeg_00") as MeshInstance3D
	var zip_seg_last := zip_line.get_node_or_null("RopeSeg_11") as MeshInstance3D
	var expected_first := zip_line.end_offset * (0.5 / float(ParkourLine.SEGMENTS))
	var expected_last := zip_line.end_offset * (11.5 / float(ParkourLine.SEGMENTS))
	_check(zip_seg_first != null and zip_seg_last != null
		and zip_seg_first.position.distance_to(expected_first) < 0.02
		and zip_seg_last.position.distance_to(expected_last) < 0.02,
		"ZipLine_01 initializes all cable segments along end_offset with no stray top segment")

	# Pass 1: WITHOUT pose_receiver (null)
	interactor.set_pose_receiver(null)
	_check(interactor.get_pose_receiver() == null,
		"set_pose_receiver(null) disables IK receiver for no-IK Gym line verification")
	await _test_gym_zipline(player, presenter, interactor, receiver, skeleton, zip_line, false)
	await _test_gym_sloth_line(player, presenter, interactor, receiver, sloth_line, false)

	# Pass 2: WITH live #129 ShPoseReceiver
	interactor.clear_pose_receiver_override()
	_check(interactor.get_pose_receiver() == receiver,
		"clear_pose_receiver_override() restores live ShPoseReceiver")
	await _test_gym_zipline(player, presenter, interactor, receiver, skeleton, zip_line, true)
	await _test_gym_sloth_line(player, presenter, interactor, receiver, sloth_line, true)
	await _test_gym_reset_and_side_rejection(player, interactor, receiver, zip_line, sloth_line)

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _test_gym_zipline(
	player: ChibiPlayer,
	presenter: ChibiAnimationPresenter,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	skeleton: Skeleton3D,
	zip_line: ParkourLine,
	expect_pose_locks: bool
) -> void:
	var label := "with ShPoseReceiver" if expect_pose_locks else "pose_receiver=null"
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(16.5, 2.92, -22.70)))
	await _ticks(6)

	player.set_touch_move(Vector2.UP)
	for _tick in 70:
		await _ticks(1)
		if player.chibi.global_position.z <= -25.15:
			break
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)

	var mounted := false
	for _tick in 45:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			mounted = true
			break
	_check(mounted and zip_line.is_line_occupied(),
		"ZipLine_01 %s catches cleanly from ZipStartTower run-up jump" % label)
	if not mounted:
		player.set_touch_move(Vector2.ZERO)
		return

	var pelvis_idx := skeleton.find_bone("pelvis")
	var foot_l_idx := skeleton.find_bone("foot_l")
	var foot_r_idx := skeleton.find_bone("foot_r")
	var saw_zip_anim := false
	var saw_full_swing_halfway := false
	var early_leg_trail_m := INF
	var max_leg_trail_m := -INF
	var hand_locked_samples := 0
	var max_hand_err_cm := 0.0
	var completed := false

	for _tick in 220:
		await physics_frame
		await process_frame
		if interactor.get_movement_mode() != InteractorScript.MOVEMENT_MODE_ZIP_LINE:
			completed = true
			break
		if presenter.get("_requested_state") == &"ZipGlide":
			saw_zip_anim = true
		if pelvis_idx >= 0 and foot_l_idx >= 0 and foot_r_idx >= 0:
			var skel_w := skeleton.global_transform
			var pel_w := (skel_w * skeleton.get_bone_global_pose(pelvis_idx)).origin
			var fl_w := (skel_w * skeleton.get_bone_global_pose(foot_l_idx)).origin
			var fr_w := (skel_w * skeleton.get_bone_global_pose(foot_r_idx)).origin
			var feet_mid := (fl_w + fr_w) * 0.5
			var trail_behind := feet_mid.z - pel_w.z
			if interactor.line_progress < 0.15:
				early_leg_trail_m = minf(early_leg_trail_m, trail_behind)
			if interactor.line_progress >= 0.50 and interactor.zip_swing_amount >= 0.99:
				saw_full_swing_halfway = true
				max_leg_trail_m = maxf(max_leg_trail_m, trail_behind)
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

	player.set_touch_move(Vector2.ZERO)
	for _tick in 60:
		await _ticks(1)
		if player.chibi.is_on_floor():
			break
	await process_frame

	var locks_cleared := true
	if expect_pose_locks and receiver != null:
		for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			var t := receiver.slot_target(slot)
			if t != null and t.source == ShSupportTarget.Source.STATION:
				locks_cleared = false

	_check(completed and saw_zip_anim and saw_full_swing_halfway
		and max_leg_trail_m > early_leg_trail_m + 0.10 and max_leg_trail_m > 0.16,
		"ZipLine_01 %s plays ZipGlide with flying/paragliding leg-swing back halfway (trail %.2f->%.2fm)"
		% [label, early_leg_trail_m, max_leg_trail_m])
	_check(player.chibi.is_on_floor() and player.chibi.global_position.z < -36.3
		and absf(player.chibi.global_position.y - 0.50) < 0.15 and locks_cleared,
		"ZipLine_01 %s clears ZipEndBar onto ZipEndTower (z=%.2f, y=%.2f) and clears station locks"
		% [label, player.chibi.global_position.z, player.chibi.global_position.y])
	if expect_pose_locks and receiver != null:
		_check(hand_locked_samples >= 10 and max_hand_err_cm <= MAX_IK_ERROR_CM,
			"ZipLine_01 %s locks both hands onto assigned grips <= %.1f cm (%d samples, max=%.2f cm)"
			% [label, MAX_IK_ERROR_CM, hand_locked_samples, max_hand_err_cm])


func _test_gym_sloth_line(
	player: ChibiPlayer,
	presenter: ChibiAnimationPresenter,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	sloth_line: ParkourLine,
	expect_pose_locks: bool
) -> void:
	var label := "with ShPoseReceiver" if expect_pose_locks else "pose_receiver=null"
	player.set_touch_move(Vector2.ZERO)
	player.set_touch_actions(false, false)
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(12.0, 2.22, -22.90)))
	await _ticks(6)

	player.set_touch_move(Vector2.UP)
	for _tick in 65:
		await _ticks(1)
		if player.chibi.global_position.z <= -25.00:
			break
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	player.set_touch_move(Vector2.ZERO)

	var mounted := false
	for _tick in 45:
		await _ticks(1)
		if interactor.get_movement_mode() == InteractorScript.MOVEMENT_MODE_SLOTH_LINE:
			mounted = true
			break
	_check(mounted and sloth_line.is_line_occupied(),
		"SlothLine_01 %s catches cleanly from SlothStartTower jump" % label)
	if not mounted:
		return

	var saw_hang := false
	var saw_crawl := false
	var hand_locked_samples := 0
	var max_hand_err_cm := 0.0

	# Hang briefly
	for _tick in 18:
		await physics_frame
		await process_frame
		if presenter.get("_requested_state") == &"SlothHang":
			saw_hang = true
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

	# Crawl forward then reverse
	var dist_before := interactor.line_distance
	player.set_touch_move(Vector2.UP)
	for _tick in 40:
		await physics_frame
		await process_frame
		if presenter.get("_requested_state") == &"SlothCrawl":
			saw_crawl = true
		if expect_pose_locks and receiver != null:
			for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
				if receiver.slot_state(slot) == ShPoseSlotFsm.STATE_HELD:
					var err := receiver.slot_error_metres(slot)
					if err >= 0.0:
						max_hand_err_cm = maxf(max_hand_err_cm, err * 100.0)
	var dist_fwd := interactor.line_distance
	var yaw_fwd := player.chibi.global_rotation.y

	player.set_touch_move(Vector2.DOWN)
	await _ticks(40)
	var dist_rev := interactor.line_distance
	var yaw_rev := player.chibi.global_rotation.y
	player.set_touch_move(Vector2.ZERO)

	_check(saw_hang and saw_crawl and dist_fwd > dist_before + 0.35 and dist_rev < dist_fwd - 0.35
		and rad_to_deg(absf(angle_difference(yaw_fwd, yaw_rev))) > 165.0,
		"SlothLine_01 %s enters SlothHang/SlothCrawl and reverses cleanly (%.2f->%.2f->%.2f)"
		% [label, dist_before, dist_fwd, dist_rev])
	if expect_pose_locks and receiver != null:
		_check(hand_locked_samples >= 8 and max_hand_err_cm <= MAX_IK_ERROR_CM,
			"SlothLine_01 %s locks both hands onto sagging rope <= %.1f cm (%d samples, max=%.2f cm)"
			% [label, MAX_IK_ERROR_CM, hand_locked_samples, max_hand_err_cm])

	# Jump off SlothLine_01
	player.set_touch_actions(true, false)
	await _ticks(2)
	player.set_touch_actions(false, false)
	await _ticks(3)
	await process_frame
	var locks_cleared := true
	if expect_pose_locks and receiver != null:
		for slot in [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]:
			var t := receiver.slot_target(slot)
			if t != null and t.source == ShSupportTarget.Source.STATION:
				locks_cleared = false
	_check(not interactor.has_active_station() and not sloth_line.is_line_occupied()
		and locks_cleared,
		"SlothLine_01 %s jump release clears rider and station hand locks" % label)


func _test_gym_reset_and_side_rejection(
	player: ChibiPlayer,
	interactor: InteractorScript,
	receiver: ShPoseReceiver,
	zip_line: ParkourLine,
	sloth_line: ParkourLine
) -> void:
	var events := _attach_event_log(interactor)

	# Side flyby outside ZipLine_01 handle reach cannot attach
	var mid_feet := zip_line.get_line_feet_at(0.45, true)
	player.travel_to(Transform3D(Basis.IDENTITY, mid_feet + Vector3.RIGHT * 1.40))
	player.chibi.velocity = Vector3.DOWN * 0.3
	await _ticks(12)
	_check(not interactor.has_active_station() and not zip_line.is_line_occupied(),
		"ZipLine_01 rejects side flyby outside handle reach")

	# Player.reset_player() while riding SlothLine_01 clears interactor, line occupancy & ShPoseReceiver
	player.travel_to(Transform3D(Basis.IDENTITY, sloth_line.get_line_feet_at(0.50, false)))
	await _ticks(1)
	events.clear()
	var c := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var o := sloth_line.make_grab_offer(c)
	var ok := o != null and interactor.request_station_entry(o).accepted
	await _ticks(8)
	await process_frame
	player.reset_player()
	var expected_plaza := Vector3(0.0, 0.1, 6.0)
	_check(ok and not interactor.has_active_station() and not sloth_line.is_line_occupied()
		and not player.chibi.is_external_control_active()
		and events.released.size() == 1 and events.released[0].reason == &"reset"
		and receiver.slot_state(ShSupportTarget.SLOT_LEFT_HAND) == ShPoseSlotFsm.STATE_FREE
		and receiver.slot_state(ShSupportTarget.SLOT_RIGHT_HAND) == ShPoseSlotFsm.STATE_FREE
		and player.chibi.global_position.distance_to(expected_plaza) < 0.25,
		"Player.reset_player() during SlothLine_01 returns to Plaza, emits 'reset', and clears ShPoseReceiver")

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
