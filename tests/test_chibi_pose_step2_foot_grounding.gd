extends "res://tests/sandboxed_test.gd"

const CHIBI_SCENE := preload("res://features/character/chibi.tscn")
const MAX_ERROR_CM := 3.0

var _failed := false
var _rows: Array[String] = []


## Drive input before character physics, matching the repeatable slide trace.
class SlideTraceDriver extends Node:
	signal completed
	var actor: ShCharacter3D
	var spawn: Transform3D
	var receiver: ShPoseReceiver
	var tick := 0
	var warmup := 0
	var running := false

	func _physics_process(_delta: float) -> void:
		if not running:
			return
		if warmup > 0:
			warmup -= 1
			if warmup == 0:
				receiver.clear_all()
				actor.reset_to(spawn)
				actor.set_physics_process(true)
			return
		if tick >= 90:
			running = false
			completed.emit()
			return
		var direction := Vector3.ZERO if tick < 8 else Vector3.FORWARD
		actor.set_intent(direction, false, tick == 35)
		tick += 1


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var floor_body := _make_static_box(Vector3(40.0, 1.0, 40.0), Vector3(0.0, -0.5, 0.0))
	root.add_child(floor_body)

	var actor := CHIBI_SCENE.instantiate() as ShCharacter3D
	root.add_child(actor)
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(6)

	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var receiver := presenter.pose_receiver
	var skeleton := actor.get_node("VisualPivot/ChibiModel/Armature/Skeleton3D") as Skeleton3D
	modifier.use_physics_interpolation = false

	await _test_body_alignment_separately(actor, presenter, modifier, receiver, skeleton)
	await _test_one_planted_foot_on_moving_box(actor, presenter, modifier, receiver)
	await _test_both_feet_on_translating_and_rotating_box(actor, presenter, modifier, receiver)
	await _test_slope_idle_grounding(actor, presenter, modifier)
	await _test_soft_brace_vs_free_leg(actor, presenter, modifier, receiver, skeleton)
	await _test_takeoff_landing_and_support_loss(actor, presenter, modifier, receiver)
	await _test_ground_modes_and_station_priority(actor, presenter, receiver)
	await _test_uphill_slide_recovery()

	print("=== STEP 2 FOOT GROUNDING MEASUREMENTS ===")
	print("Case / limb / mode | Expected / captured | Max cm / worst tick | Result")
	for row in _rows:
		print(row)

	if _failed:
		quit(1)
		return
	print("PASS chibi_pose_step2_foot_grounding: all loaded contacts <= %.1f cm, 0 missing samples" % MAX_ERROR_CM)
	quit(0)


func _test_body_alignment_separately(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver,
	skeleton: Skeleton3D
) -> void:
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	receiver.clear_all()
	modifier.body_alignment_enabled = true
	modifier.foot_ik_enabled = false
	await _step_physics(3)
	await process_frame
	var base_pelvis_y := modifier.last_pelvis_pose_position().y

	var step_box := Node3D.new()
	root.add_child(step_box)
	step_box.global_position = actor.global_position + Vector3(0.0, -0.08, 0.0)

	# SOFT_BRACE must never pull pelvis.
	var soft_tok := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		step_box,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.SOFT_BRACE,
		ShSupportTarget.Source.FIXTURE
	))
	await _step_physics(6)
	await process_frame
	var soft_pelvis_y := modifier.last_pelvis_pose_position().y
	_check(absf(soft_pelvis_y - base_pelvis_y) < 0.005, "SOFT_BRACE foot target does not pull pelvis")
	receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, soft_tok)
	await _step_physics(2)

	# LOCKED target below sole drops pelvis within bounded limit.
	var lock_tok := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		step_box,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.FIXTURE
	))
	await _step_physics(6)
	await process_frame
	var dropped_pelvis_y := modifier.last_pelvis_pose_position().y
	var drop := base_pelvis_y - dropped_pelvis_y
	_check(drop > 0.04 and drop <= modifier.rig_profile.max_pelvis_drop + 0.005, "LOCKED lower foot drops pelvis within bounds (drop=%.3fm)" % drop)

	receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, lock_tok)
	step_box.queue_free()
	modifier.foot_ik_enabled = true
	await _step_physics(8)


func _test_one_planted_foot_on_moving_box(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	receiver.clear_all()
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(4)

	var base_sole := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_FOOT)
	_check(base_sole.get("valid", false), "baseline left sole position is valid")
	var start_pos: Vector3 = base_sole["position"]

	var box := AnimatableBody3D.new()
	box.sync_to_physics = true
	root.add_child(box)
	box.global_transform = Transform3D(Basis.IDENTITY, start_pos)

	var local_contact := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var token := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		box,
		local_contact,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.FIXTURE
	))
	_check(token > 0, "moving box acquires left foot")
	await _step_physics(6)

	var expected_ticks := 20
	var captured := 0
	var max_cm := 0.0
	var worst_tick := -1

	for tick in range(expected_ticks):
		var t := float(tick) / float(expected_ticks - 1)
		var offset := Vector3(sin(t * PI) * 0.07, sin(t * TAU) * 0.035, cos(t * PI) * 0.04 - 0.04)
		box.global_transform = Transform3D(Basis.IDENTITY, start_pos + offset)
		await physics_frame
		await process_frame

		var sample := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_FOOT)
		if sample.get("valid", false):
			captured += 1
			var expected_world := (box.global_transform * local_contact).origin
			var err_cm := (sample["position"] as Vector3).distance_to(expected_world) * 100.0
			if err_cm > max_cm:
				max_cm = err_cm
				worst_tick = tick
		_check(receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_FREE, "unloaded right foot stays free")

	var ok := captured == expected_ticks and max_cm <= MAX_ERROR_CM
	_rows.append("Moving box / left sole / idle | %d / %d | %.2f cm / tick %d | %s" % [
		expected_ticks, captured, max_cm, worst_tick, "PASS" if ok else "FAIL"
	])
	_check(captured == expected_ticks, "moving box captured all %d expected left sole samples" % expected_ticks)
	_check(max_cm <= MAX_ERROR_CM, "moving box left sole max error %.2f cm <= %.1f cm" % [max_cm, MAX_ERROR_CM])

	# Clean release fade back to free.
	_check(receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, token), "moving box releases left foot cleanly")
	await _step_physics(10)
	_check(receiver.slot_state(ShSupportTarget.SLOT_LEFT_FOOT) == ShPoseSlotFsm.STATE_FREE, "released left foot returns to free")
	box.queue_free()


func _test_both_feet_on_translating_and_rotating_box(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	receiver.clear_all()
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(4)

	var left_start: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_FOOT)["position"]
	var right_start: Vector3 = modifier.measure_slot_contact_world(ShSupportTarget.SLOT_RIGHT_FOOT)["position"]
	var mid := (left_start + right_start) * 0.5

	var platform := AnimatableBody3D.new()
	platform.sync_to_physics = true
	root.add_child(platform)
	platform.global_transform = Transform3D(Basis.IDENTITY, mid)

	var left_local := Transform3D(Basis.IDENTITY, left_start - mid)
	var right_local := Transform3D(Basis.IDENTITY, right_start - mid)
	var tok_l := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_LEFT_FOOT, platform, left_local, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	var tok_r := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_RIGHT_FOOT, platform, right_local, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE))
	await _step_physics(6)

	var expected_ticks := 20
	var cap_l := 0
	var cap_r := 0
	var max_l := 0.0
	var max_r := 0.0
	var worst_l := -1
	var worst_r := -1

	for tick in range(expected_ticks):
		var t := float(tick) / float(expected_ticks - 1)
		var yaw := sin(t * PI) * deg_to_rad(18.0)
		var tilt := sin(t * PI) * deg_to_rad(8.0)
		var shift := Vector3(sin(t * PI) * 0.04, -sin(t * PI) * 0.03, 0.0)
		platform.global_transform = Transform3D(Basis.from_euler(Vector3(tilt, yaw, 0.0)), mid + shift)
		await physics_frame
		await process_frame

		var sample_l := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_LEFT_FOOT)
		var sample_r := modifier.measure_slot_contact_world(ShSupportTarget.SLOT_RIGHT_FOOT)
		if sample_l.get("valid", false):
			cap_l += 1
			var err_l := (sample_l["position"] as Vector3).distance_to((platform.global_transform * left_local).origin) * 100.0
			if err_l > max_l:
				max_l = err_l
				worst_l = tick
		if sample_r.get("valid", false):
			cap_r += 1
			var err_r := (sample_r["position"] as Vector3).distance_to((platform.global_transform * right_local).origin) * 100.0
			if err_r > max_r:
				max_r = err_r
				worst_r = tick

	var ok_l := cap_l == expected_ticks and max_l <= MAX_ERROR_CM
	var ok_r := cap_r == expected_ticks and max_r <= MAX_ERROR_CM
	_rows.append("Rotating box / left sole / idle | %d / %d | %.2f cm / tick %d | %s" % [expected_ticks, cap_l, max_l, worst_l, "PASS" if ok_l else "FAIL"])
	_rows.append("Rotating box / right sole / idle | %d / %d | %.2f cm / tick %d | %s" % [expected_ticks, cap_r, max_r, worst_r, "PASS" if ok_r else "FAIL"])
	_check(ok_l, "rotating box left sole stayed <= %.1f cm (max %.2f cm)" % [MAX_ERROR_CM, max_l])
	_check(ok_r, "rotating box right sole stayed <= %.1f cm (max %.2f cm)" % [MAX_ERROR_CM, max_r])

	receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, tok_l)
	receiver.release(ShSupportTarget.SLOT_RIGHT_FOOT, tok_r)
	platform.queue_free()
	await _step_physics(8)


func _test_slope_idle_grounding(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	modifier: ShPoseModifier3D
) -> void:
	var ramp := _make_static_box(Vector3(6.0, 0.4, 6.0), Vector3(12.0, 0.5, 0.0), Vector3(0.0, 0.0, deg_to_rad(18.0)))
	root.add_child(ramp)
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(12.0, 0.9, 0.0)))
	await _step_physics(25)

	var expected_ticks := 10
	var cap_l := 0
	var cap_r := 0
	var max_l := 0.0
	var max_r := 0.0
	var worst_l := -1
	var worst_r := -1

	for tick in range(expected_ticks):
		await physics_frame
		await process_frame
		var err_l := presenter.pose_receiver.slot_error_metres(ShSupportTarget.SLOT_LEFT_FOOT)
		var err_r := presenter.pose_receiver.slot_error_metres(ShSupportTarget.SLOT_RIGHT_FOOT)
		if err_l >= 0.0:
			cap_l += 1
			if err_l * 100.0 > max_l:
				max_l = err_l * 100.0
				worst_l = tick
		if err_r >= 0.0:
			cap_r += 1
			if err_r * 100.0 > max_r:
				max_r = err_r * 100.0
				worst_r = tick

	var ok_l := cap_l == expected_ticks and max_l <= MAX_ERROR_CM
	var ok_r := cap_r == expected_ticks and max_r <= MAX_ERROR_CM
	_rows.append("Slope 18 deg / left sole / IDLE_AND_SLOPES | %d / %d | %.2f cm / tick %d | %s" % [expected_ticks, cap_l, max_l, worst_l, "PASS" if ok_l else "FAIL"])
	_rows.append("Slope 18 deg / right sole / IDLE_AND_SLOPES | %d / %d | %.2f cm / tick %d | %s" % [expected_ticks, cap_r, max_r, worst_r, "PASS" if ok_r else "FAIL"])
	_check(ok_l and ok_r, "18-deg slope soles locked <= %.1f cm (L=%.2f cm, R=%.2f cm)" % [MAX_ERROR_CM, max_l, max_r])
	ramp.queue_free()


func _test_soft_brace_vs_free_leg(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver,
	skeleton: Skeleton3D
) -> void:
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	receiver.clear_all()
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(4)

	var wall := Node3D.new()
	root.add_child(wall)
	# Place far beyond leg reach to verify SOFT_BRACE yields smoothly without pulling pelvis.
	wall.global_position = actor.global_position + Vector3(0.0, 0.2, -1.5)
	var pelvis_idx := skeleton.find_bone("pelvis")
	var base_pelvis := skeleton.get_bone_pose_position(pelvis_idx)

	var tok := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		wall,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.SOFT_BRACE,
		ShSupportTarget.Source.FIXTURE
	))
	await _step_physics(6)
	var braced_pelvis := skeleton.get_bone_pose_position(pelvis_idx)
	_check(braced_pelvis.distance_to(base_pelvis) < 0.005, "unreachable SOFT_BRACE yields without pulling pelvis")
	_check(receiver.slot_state(ShSupportTarget.SLOT_RIGHT_FOOT) == ShPoseSlotFsm.STATE_FREE, "opposite dangling leg stays free")
	receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, tok)
	wall.queue_free()
	await _step_physics(4)


func _test_takeoff_landing_and_support_loss(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	_modifier: ShPoseModifier3D,
	receiver: ShPoseReceiver
) -> void:
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(10)
	_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) > 0, "idle ground acquires left foot before jump")

	# Jump releases ground targets on preparation/takeoff.
	for _i in range(6):
		actor.set_intent(Vector3.ZERO, true, false)
		await physics_frame
	actor.set_intent(Vector3.ZERO, false, false)
	_check(receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null, "takeoff releases ground foot lock")

	# Wait for landing and re-acquire.
	for _i in range(90):
		await physics_frame
		if actor.snapshot().grounded:
			break
	await _step_physics(8)
	_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) > 0, "landing re-acquires idle ground foot lock")

	# Support loss (freed node) clears without error.
	var temp := Node3D.new()
	root.add_child(temp)
	var st_tok := receiver.acquire(ShSupportTarget.new(ShSupportTarget.SLOT_RIGHT_FOOT, temp, Transform3D.IDENTITY, ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.STATION))
	_check(st_tok > 0, "station foot target acquired before free")
	temp.free()
	await _step_physics(2)
	_check(receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT) == null or receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT).source == ShSupportTarget.Source.GROUND, "freed station support clears cleanly")


func _test_ground_modes_and_station_priority(
	actor: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	receiver: ShPoseReceiver
) -> void:
	# OFF leaves authored motion untouched.
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	await _step_physics(8)
	_check(receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null, "OFF mode emits zero ground foot targets")

	# IDLE_AND_SLOPES stays off during flat static walk so #229 sees pure authored gait.
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES
	for _i in range(20):
		actor.set_intent(Vector3.FORWARD * 0.375, false, false)
		await physics_frame
	_check(receiver.slot_target(ShSupportTarget.SLOT_LEFT_FOOT) == null and receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT) == null, "IDLE_AND_SLOPES keeps flat static walk purely authored")

	# FULL engages ground foot locks during flat walk, and never cancels a station lock.
	presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.FULL
	var station_box := Node3D.new()
	root.add_child(station_box)
	station_box.global_position = actor.global_position
	var st_tok := receiver.acquire(ShSupportTarget.new(
		ShSupportTarget.SLOT_LEFT_FOOT,
		station_box,
		Transform3D.IDENTITY,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.STATION
	))
	var saw_right_ground_plant := false
	for _i in range(40):
		actor.set_intent(Vector3.FORWARD * 0.375, false, false)
		await physics_frame
		_check(receiver.slot_token(ShSupportTarget.SLOT_LEFT_FOOT) == st_tok, "FULL ground stride never cancels active station lock")
		var rt := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_FOOT)
		if rt != null and rt.source == ShSupportTarget.Source.GROUND:
			saw_right_ground_plant = true
	_check(saw_right_ground_plant, "FULL mode plants right foot during flat walk stance")
	receiver.release(ShSupportTarget.SLOT_LEFT_FOOT, st_tok)
	station_box.queue_free()


func _test_uphill_slide_recovery() -> void:
	# Use the same spawn, warmup and slide input as the contact baseline. The
	# ungrounded run exposes the authored sole height independently of IK.
	var fixture := Node3D.new()
	root.add_child(fixture)
	var floor_body := _make_static_box(Vector3(24, 1, 80), Vector3.ZERO)
	fixture.add_child(floor_body)
	var actor := CHIBI_SCENE.instantiate() as ShCharacter3D
	fixture.add_child(actor)
	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	presenter.face_travel = true
	var modifier := presenter.pose_modifier
	modifier.use_physics_interpolation = false
	var receiver := presenter.pose_receiver
	var driver := SlideTraceDriver.new()
	driver.process_physics_priority = -100
	driver.actor = actor
	driver.receiver = receiver
	fixture.add_child(driver)
	var samples: Array = []
	var sampling := {"frame": -1}
	var record := func() -> void:
		if not driver.running or driver.tick == 0 or sampling.frame == Engine.get_physics_frames():
			return
		sampling.frame = Engine.get_physics_frames()
		var feet := {}
		for slot: StringName in [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]:
			var contact := modifier.measure_slot_contact_world(slot)
			var target := receiver.slot_target(slot)
			var height := INF
			if contact.get("valid", false):
				# Height above the actual support plane in its own coordinates.
				height = (floor_body.global_transform.affine_inverse() * (contact.position as Vector3)).y - 0.5
			feet[slot] = {"height": height, "planted": target != null and target.source == ShSupportTarget.Source.GROUND,
				"on_floor": target != null and target.get_support() == floor_body}
		var state := actor.snapshot()
		samples.append({"tick": driver.tick - 1, "sliding": state.sliding, "grounded": state.grounded, "feet": feet})
	modifier.modification_processed.connect(record)
	var runs := []
	for trace_name in ["uphill_free", "uphill_grounded", "flat_control"]:
		var angle := deg_to_rad(20.0) if trace_name != "flat_control" else 0.0
		var basis := Basis(Vector3.RIGHT, angle)
		floor_body.global_transform = Transform3D(basis, Vector3(50, 0, 0) - basis * Vector3(0, 0.5, 0))
		presenter.ground_foot_mode = ChibiPosePreset.GroundFootMode.OFF if trace_name == "uphill_free" else \
			(ChibiPosePreset.GroundFootMode.FULL if trace_name == "flat_control" else ChibiPosePreset.GroundFootMode.IDLE_AND_SLOPES)
		driver.spawn = Transform3D(Basis.IDENTITY, floor_body.global_transform * Vector3(0, 0.5, 4) + Vector3.UP * 0.04)
		actor.set_physics_process(false)
		receiver.clear_all()
		actor.reset_to(driver.spawn)
		actor.set_intent(Vector3.ZERO, false, false)
		driver.tick = 0
		driver.warmup = 3
		sampling.frame = -1
		samples.clear()
		# The callback closes over the array, so clear the same array each run.
		# Its contents are copied into the result before the next run.
		driver.running = true
		await driver.completed
		runs.append(samples.duplicate(true))
	modifier.modification_processed.disconnect(record)
	var uphill_free := _slide_samples_by_tick(runs[0])
	var uphill := _slide_samples_by_tick(runs[1])
	var flat := _slide_samples_by_tick(runs[2])
	var left := ShSupportTarget.SLOT_LEFT_FOOT
	_check(uphill_free.has(35) and uphill_free.has(38) and uphill_free.has(39) and uphill.has(35) and uphill.has(38) \
		and uphill.has(39) and flat.has(35), "Slide traces captured the required physics frames")
	if uphill_free.has(35) and uphill_free.has(38) and uphill_free.has(39) and uphill.has(35) \
		and uphill.has(37) and uphill.has(38) and uphill.has(39) and uphill.has(40) and flat.has(35):
		_check(uphill_free[35].sliding and uphill[35].sliding and flat[35].sliding, "Slide input enters sliding on both surfaces")
		var h38: float = uphill_free[38].feet[left].height
		var h39: float = uphill_free[39].feet[left].height
		_check(h38 > 0.04 and h39 > 0.12 and h39 > h38 + 0.08,
			"Unconstrained uphill left sole rises during recovery (%.3f, %.3f m)" % [h38, h39])
		var no_false_plant := true
		for tick in range(37, 41):
			for slot: StringName in [left, ShSupportTarget.SLOT_RIGHT_FOOT]:
				no_false_plant = no_false_plant and not uphill[tick].feet[slot].planted
		_check(no_false_plant, "Uphill recovery does not lock rising soles to the surface")
	_check(_slide_replants(uphill, left, 45, 80), "Uphill left stance replants on the ramp after recovery")
	_check(_slide_replants(flat, left, 45, 80), "Flat control retains normal left travel plants")
	fixture.queue_free()
	await process_frame


func _slide_samples_by_tick(samples: Array) -> Dictionary:
	var by_tick := {}
	for sample: Dictionary in samples:
		by_tick[sample.tick] = sample
	return by_tick


func _slide_replants(samples: Dictionary, slot: StringName, first: int, last: int) -> bool:
	for tick in range(first, last + 1):
		if not samples.has(tick) or not samples[tick].grounded or samples[tick].sliding:
			continue
		var foot: Dictionary = samples[tick].feet[slot]
		if foot.planted and foot.on_floor:
			return true
	return false


func _make_static_box(size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = pos
	body.rotation = rot
	return body


func _step_physics(ticks: int) -> void:
	for _i in range(ticks):
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		printerr("FAIL chibi_pose_step2_foot_grounding: " + message)
