extends "res://tests/sandboxed_test.gd"

const Mount := preload("res://features/character/chibi_sloth_mount.gd")
const CHIBI := preload("res://features/character/chibi.tscn")
const LINE := preload("res://features/stations/line/parkour_line.tscn")
const Interactor := preload("res://features/stations/core/chibi_station_interactor.gd")

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_mount_sequence()
	await _test_station_motion()
	print("Chibi sloth mount: %d failures" % _failures)
	quit(1 if _failures else 0)


func _test_mount_sequence() -> void:
	var mount := Mount.new()
	mount.update(true, 0.0)
	_check(mount.is_active() and mount.get_sample().is_zero_approx(), "Grip begins before the legs tuck")
	for _tick in 12:
		mount.update(true, 1.0 / 60.0)
	var tuck := mount.get_sample()
	_check(tuck.x > 0.9 and tuck.y < 0.3 and tuck.z < 0.01, "Knees tuck before either hook completes")
	for _tick in 9:
		mount.update(true, 1.0 / 60.0)
	var left := mount.get_sample()
	_check(left.y > 0.9 and left.z < 0.5, "Left hook leads the right hook")
	for _tick in 20:
		mount.update(true, 1.0 / 60.0)
	var settled := mount.get_sample()
	_check(settled.x < 0.01 and settled.y > 0.99 and settled.z > 0.99, "Both legs settle into hooks")
	# The same active input spans hang/crawl changes.
	mount.update(true, 1.0 / 60.0)
	_check(mount.get_sample().is_equal_approx(settled), "Continued mount does not replay when presentation switches")
	mount.update(false, 0.0)
	_check(not mount.is_active() and mount.get_sample().is_zero_approx(), "Interruption clears the mount immediately")
	mount.update(true, 1.0 / 60.0)
	_check(mount.is_active() and mount.get_sample().is_zero_approx(), "Re-entry starts at grip")
	mount.update(true, 0.2)
	_check(mount.get_sample().x > 0.9, "Re-entry runs the tuck again")
	mount.reset()
	_check(not mount.is_active() and mount.get_sample().is_zero_approx(), "Reset clears the mount")


func _test_station_motion() -> void:
	var fixture := Node3D.new()
	root.add_child(fixture)
	current_scene = fixture
	var line := LINE.instantiate() as ParkourLine
	line.position = Vector3(0, 4, 0)
	line.end_offset = Vector3.FORWARD * 12.0
	fixture.add_child(line)
	var actor := CHIBI.instantiate() as ShCharacter3D
	actor.collision_layer = 2
	fixture.add_child(actor)
	var interactor := Interactor.new()
	actor.add_child(interactor)
	var presenter := actor.get_node("AnimationPresenter") as ChibiAnimationPresenter
	var modifier := presenter.pose_modifier
	var skeleton := modifier.get_skeleton()
	var pelvis := skeleton.find_bone("pelvis")
	var head := skeleton.find_bone("head")
	var hip_samples: Dictionary = {}
	var head_samples: Dictionary = {}
	var exit_samples: Dictionary = {"tracking": false}
	# Read the evaluated rig while the modifier owns the pose. Sampling the
	# presenter alone would miss a discontinuity in the skeleton itself.
	modifier.modification_processed.connect(func() -> void:
		if pelvis < 0 or head < 0:
			return
		var frame := Engine.get_physics_frames()
		var hip_world := skeleton.global_transform * skeleton.get_bone_global_pose(pelvis).origin
		var head_world := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
		var axis := (head_world - hip_world).normalized()
		if not bool(exit_samples["tracking"]):
			exit_samples["last_axis"] = axis
			exit_samples["last_frame"] = frame
			return
		if frame == int(exit_samples.get("last_frame", -1)):
			return
		if frame == int(exit_samples.get("last_frame", -2)) + 1:
			var previous: Vector3 = exit_samples["last_axis"]
			var step := previous.angle_to(axis)
			exit_samples["max_step"] = maxf(float(exit_samples.get("max_step", 0.0)), step)
			exit_samples["pairs"] = int(exit_samples.get("pairs", 0)) + 1
		if not interactor.has_active_station():
			exit_samples["released_samples"] = int(exit_samples.get("released_samples", 0)) + 1
			if int(exit_samples["released_samples"]) >= 18:
				exit_samples["recovery_up"] = maxf(float(exit_samples.get("recovery_up", -1.0)), axis.y)
		exit_samples["last_axis"] = axis
		exit_samples["last_frame"] = frame
	)
	# Skeleton modifiers restore the input pose after processing. Read the
	# evaluated bones from the modifier's completion signal.
	modifier.modification_processed.connect(func() -> void:
		if not presenter.sloth_mount.is_active() or not interactor.has_active_station() or pelvis < 0:
			return
		var hip := skeleton.global_transform * skeleton.get_bone_global_pose(pelvis).origin
		var rope := line.get_rope_world_pos_at_t(interactor.line_progress)
		var height := hip.y - rope.y
		if not hip_samples.has("first"):
			hip_samples["first"] = height
			hip_samples["first_frame"] = Engine.get_physics_frames()
		# Compare evaluated head positions in actor space once per physics
		# frame. A brief inverted pose can disappear before the final hook.
		var frame := Engine.get_physics_frames()
		if head >= 0 and (not head_samples.has("frame") or frame != int(head_samples["frame"])):
			var head_world := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
			var head_local := actor.to_local(head_world)
			var mode: StringName = presenter.get("_hang_pose_mode")
			if head_samples.has("frame") and frame == int(head_samples["frame"]) + 1:
				var previous: Vector3 = head_samples["position"]
				head_samples["max_step"] = maxf(float(head_samples.get("max_step", 0.0)), previous.distance_to(head_local))
				head_samples["pairs"] = int(head_samples.get("pairs", 0)) + 1
				if head_samples["mode"] == &"sloth_hang" and mode == &"sloth_crawl":
					head_samples["switched"] = true
			head_samples["frame"] = frame
			head_samples["position"] = head_local
			head_samples["mode"] = mode
		hip_samples["highest"] = maxf(float(hip_samples.get("highest", -INF)), height)
		var age := Engine.get_physics_frames() - int(hip_samples["first_frame"])
		if age >= 12 and age <= 18:
			hip_samples["middle"] = maxf(float(hip_samples.get("middle", -INF)), height)
		var receiver := presenter.pose_receiver
		var left_error := receiver.slot_error_metres(ShSupportTarget.SLOT_LEFT_HAND)
		var right_error := receiver.slot_error_metres(ShSupportTarget.SLOT_RIGHT_HAND)
		var left_target := receiver.slot_target(ShSupportTarget.SLOT_LEFT_HAND)
		var right_target := receiver.slot_target(ShSupportTarget.SLOT_RIGHT_HAND)
		if not hip_samples.has("grip") and left_target != null and right_target != null \
			and left_target.source == ShSupportTarget.Source.STATION \
			and right_target.source == ShSupportTarget.Source.STATION \
			and left_error >= 0.0 and right_error >= 0.0 \
			and left_error <= 0.03 and right_error <= 0.03:
			hip_samples["grip"] = height
		if presenter.sloth_mount.get_sample().z > 0.99:
			hip_samples["settled"] = height
	)
	await _ticks(4)
	actor.reset_to(Transform3D(Basis.IDENTITY, line.get_line_feet_at(0.5, false)))
	var contact := interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	var offer := line.make_grab_offer(contact)
	var entered := offer != null and interactor.request_station_entry(offer).accepted
	_check(entered and line.is_line_occupied(), "Real Chibi mounts the sloth line")
	if not entered:
		fixture.queue_free()
		current_scene = null
		return
	await _ticks(11)
	var tuck := presenter.sloth_mount.get_sample()
	_check(presenter.sloth_mount.is_active() and tuck.x > 0.5 and tuck.z < 0.01,
		"Live Chibi grips and tucks while hanging")
	actor.set_intent(Vector3.FORWARD, false)
	await _ticks(7)
	var hook := presenter.sloth_mount.get_sample()
	_check(hook.y > hook.z and hook.y > tuck.y,
		"Starting a crawl continues the staggered hooks")
	_check(int(head_samples.get("pairs", 0)) >= 10 and bool(head_samples.get("switched", false))
		and float(head_samples.get("max_step", INF)) < 0.30,
		"Head stays continuous through the early hang-to-crawl switch (%s m, %s pairs)" % [
			head_samples.get("max_step", "missing"), head_samples.get("pairs", 0)])
	actor.set_intent(Vector3.ZERO, false)
	await _ticks(30)
	var settled := presenter.sloth_mount.get_sample()
	_check(settled.y > 0.99 and settled.z > 0.99, "Live Chibi settles into both hooks")
	_check(hip_samples.has("first") and hip_samples.has("settled")
		and float(hip_samples["first"]) < float(hip_samples["settled"]) - 0.10,
		"Live hips rise toward the rope as the body inverts (%s)" % hip_samples)
	_check(hip_samples.has("grip") and hip_samples.has("settled")
		and float(hip_samples["grip"]) < float(hip_samples["settled"]) - 0.05,
		"Both hands grip before the hips rise (%s)" % hip_samples)
	_check(hip_samples.has("middle") and float(hip_samples["middle"]) < -0.01
		and float(hip_samples["highest"]) < -0.01,
		"Hips stay below the rope throughout the mount (%s)" % hip_samples)
	var initial_distance := interactor.line_distance
	actor.set_intent(Vector3.FORWARD, false)
	await _ticks(20)
	var forward_distance := interactor.line_distance
	var forward_yaw := actor.global_rotation.y
	actor.set_intent(Vector3.BACK, false)
	await _ticks(20)
	var reverse_distance := interactor.line_distance
	var reverse_yaw := actor.global_rotation.y
	actor.set_intent(Vector3.ZERO, false)
	await _ticks(8)
	_check(presenter.sloth_mount.get_sample().is_equal_approx(settled),
		"Switching between crawl, reverse and hang does not replay the mount")
	_check(forward_distance > initial_distance + 0.3 and reverse_distance < forward_distance - 0.3
		and absf(angle_difference(forward_yaw, reverse_yaw)) > 2.8, "Crawl and reversal retain station motion")
	_check(absf(interactor.line_distance - reverse_distance) < 0.02, "Hang holds position when input stops")
	var release_axis: Vector3 = exit_samples.get("last_axis", Vector3.UP)
	exit_samples["tracking"] = true
	var release_position := actor.global_position
	# A fresh direction on the jump frame must reach locomotion immediately.
	actor.set_intent(Vector3.RIGHT, true)
	await _ticks(2)
	actor.set_intent(Vector3.RIGHT, false)
	_check(not interactor.has_active_station() and not line.is_line_occupied(), "Jump interrupts the mount and frees the line")
	_check(not presenter.sloth_mount.is_active() and presenter.sloth_mount.get_sample().is_zero_approx(),
		"Jump clears the live mount immediately")
	await _ticks(5)
	_check(actor.global_position.x > release_position.x + 0.015,
		"Jump accepts a new lateral direction without waiting for the pose")
	actor.set_intent(Vector3.ZERO, false)
	await _ticks(43)
	exit_samples["tracking"] = false
	_check(release_axis.y < 0.0, "Jump starts from an inverted evaluated pose (up=%.3f)" % release_axis.y)
	_check(int(exit_samples.get("pairs", 0)) >= 15
		and float(exit_samples.get("max_step", INF)) < deg_to_rad(65.0),
		"Evaluated head-to-hip direction stays continuous through release (%s rad, %s pairs)" % [
			exit_samples.get("max_step", "missing"), exit_samples.get("pairs", 0)])
	_check(float(exit_samples.get("recovery_up", -1.0)) > 0.55,
		"The released body recovers upright (%s up)" % exit_samples.get("recovery_up", "missing"))
	actor.reset_to(Transform3D(Basis.IDENTITY, line.get_line_feet_at(0.5, false)))
	contact = interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	offer = line.make_grab_offer(contact)
	var reentered := offer != null and interactor.request_station_entry(offer).accepted
	await _ticks(3)
	_check(reentered and presenter.sloth_mount.is_active() and presenter.sloth_mount.get_sample().y < 0.01,
		"Re-entry starts a fresh grip before hooking")
	await _ticks(8)
	_check(presenter.sloth_mount.get_sample().x > 0.5 and presenter.sloth_mount.get_sample().z < 0.01,
		"Re-entry reaches the tuck before either hook")
	actor.set_intent(Vector3.ZERO, true)
	await _ticks(2)
	actor.set_intent(Vector3.ZERO, false)
	_check(not interactor.has_active_station() and not presenter.sloth_mount.is_active(),
		"Jump interrupts a live mid-tuck immediately")
	# Reset while the jump acting is still in progress. Subsequent mounting
	# must start cleanly and no old station state may return.
	actor.reset_to(Transform3D(Basis.IDENTITY, Vector3(30.0, 4.0, 0.0)))
	await _ticks(4)
	_check(not interactor.has_active_station() and not line.is_line_occupied()
		and not presenter.sloth_mount.is_active(), "Reset during the jump leaves no station attachment")
	await _ticks(50)
	actor.reset_to(Transform3D(Basis.IDENTITY, line.get_line_feet_at(0.5, false)))
	contact = interactor.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB, 0.0, false)
	offer = line.make_grab_offer(contact)
	var entered_again := offer != null and interactor.request_station_entry(offer).accepted
	await _ticks(3)
	_check(entered_again and presenter.sloth_mount.is_active(), "A second re-entry starts normally")
	interactor.release_active_station()
	_check(not presenter.sloth_mount.is_active(), "Cancellation clears the live mount immediately")
	fixture.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL: ", description)
	else:
		print("PASS: ", description)
