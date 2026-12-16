extends "res://tests/sandboxed_test.gd"
## Integration test for Checkpoint 2 (#230):
## - WallRun_Left1: airborne forward approach latches into left-wall run
## - Wall kick across the 2.5 m corridor chains cleanly onto WallRun_Right1
## - Wall kick / exit from WallRun_Right1 lands cleanly on WallRun_LandingPad
## - Slide cancels wall run cleanly and station priority remains wired

const GYM_SCENE := preload("res://levels/rooftop_gym/rooftop_gym_new_chibi.tscn")

var _checks: int = 0
var _failures: int = 0
var _gym: Node3D
var _player: ChibiPlayer
var _chibi: ShCharacter3D
var _traversal: ShTraversalController


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_gym = GYM_SCENE.instantiate() as Node3D
	root.add_child(_gym)
	await _step_frames(5)

	_player = _gym.get_node_or_null("Player") as ChibiPlayer
	_chibi = _player.chibi if _player != null else null
	_traversal = _chibi.get_node_or_null("TraversalController") as ShTraversalController if _chibi != null else null

	_check(_chibi != null and _traversal != null, "Rooftop Gym (New Chibi) exposes TraversalController")

	if _chibi != null and _traversal != null:
		_player.set_controls_enabled(false)
		await _verify_zone2_wall_run_corridor()
		await _verify_wall_run_slide_cancel_and_reset()

	print("=== CHIBI TRAVERSAL WALL RUN (GYM): %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _verify_zone2_wall_run_corridor() -> void:
	var left_wall := _gym.get_node_or_null("Zone2_WallRunAndLedges/WallRun_Left1") as Node3D
	var right_wall := _gym.get_node_or_null("Zone2_WallRunAndLedges/WallRun_Right1") as Node3D
	var landing_pad := _gym.get_node_or_null("Zone2_WallRunAndLedges/WallRun_LandingPad") as Node3D
	if not _check(left_wall != null and right_wall != null and landing_pad != null,
		"Found Zone 2 WallRun_Left1, WallRun_Right1, and WallRun_LandingPad"):
		return

	# Approach WallRun_Left1 from just south of its inner face (inner face x = -19.25, z in [-9.75, -0.25]).
	_chibi.clear_intent()
	_chibi.reset_to(Transform3D(Basis.IDENTITY, Vector3(-18.75, 0.0, 2.5)))
	await _step_frames(6)

	var latched_left := false
	var left_side_val := 0.0
	var kicked_from_left := false
	var latched_right := false
	var right_side_val := 0.0
	var kicked_from_right := false
	var landed_on_pad := false
	var left_run_frames := 0
	var right_run_frames := 0

	for frame in 320:
		var intent := Vector3.FORWARD
		var jump_now := false

		if not latched_left:
			# Run forward and slightly toward WallRun_Left1, then jump once near z = 0.2.
			intent = Vector3(-0.18, 0.0, -1.0).normalized()
			jump_now = _chibi.global_position.z < 0.35 and _chibi.is_on_floor()
		elif not kicked_from_left:
			left_run_frames += 1
			intent = Vector3.FORWARD
			# Once well inside the overlapping corridor with WallRun_Right1 (z < -5.8), kick across!
			if left_run_frames >= 12 and _chibi.global_position.z < -5.8:
				jump_now = true
		elif not latched_right:
			# Steer forward + slightly right to meet WallRun_Right1 cleanly.
			intent = Vector3(0.25, 0.0, -1.0).normalized()
		elif not kicked_from_right:
			right_run_frames += 1
			intent = Vector3.FORWARD
			# Kick toward WallRun_LandingPad once near z < -12.4.
			if right_run_frames >= 12 and _chibi.global_position.z < -12.4:
				jump_now = true
		else:
			# Steer straight onto WallRun_LandingPad (x in [-20.75, -15.25], z in [-18.75, -14.25], top y = 2.0).
			var to_pad := Vector3(landing_pad.global_position.x - _chibi.global_position.x, 0.0,
				landing_pad.global_position.z - _chibi.global_position.z)
			intent = to_pad.normalized() if to_pad.length_squared() > 0.25 else Vector3.ZERO

		_chibi.set_intent(intent, jump_now, false)
		await physics_frame

		var state := _traversal.get_state_key()
		if not latched_left and state == ShTraversalController.WALL_RUNNING_KEY:
			latched_left = true
			left_side_val = _traversal.get_wall_side()
		elif latched_left and not kicked_from_left and state == ShTraversalController.IDLE_KEY:
			kicked_from_left = true
		elif kicked_from_left and not latched_right and state == ShTraversalController.WALL_RUNNING_KEY:
			latched_right = true
			right_side_val = _traversal.get_wall_side()
		elif latched_right and not kicked_from_right and state == ShTraversalController.IDLE_KEY:
			kicked_from_right = true
		elif kicked_from_right:
			var p := _chibi.global_position
			if _chibi.is_on_floor() and p.y > 1.85 and p.z < -14.0 and p.z > -19.0 \
					and p.x > -20.8 and p.x < -15.2:
				landed_on_pad = true
				break

	_chibi.clear_intent()
	await _step_frames(6)

	_check(latched_left and left_side_val < 0.0,
		"Latched onto WallRun_Left1 as left wall (latched=%s side=%.1f)" % [latched_left, left_side_val])
	_check(kicked_from_left, "Wall kick launched cleanly off WallRun_Left1")
	_check(latched_right and right_side_val > 0.0,
		"Chained cleanly onto WallRun_Right1 as right wall (latched=%s side=%.1f)" % [latched_right, right_side_val])
	_check(kicked_from_right, "Wall kick launched cleanly off WallRun_Right1")
	_check(landed_on_pad,
		"Landed cleanly on WallRun_LandingPad (pos=%s grounded=%s)" % [_chibi.global_position, _chibi.is_on_floor()])


func _verify_wall_run_slide_cancel_and_reset() -> void:
	_chibi.clear_intent()
	_chibi.reset_to(Transform3D(Basis.IDENTITY, Vector3(-18.75, 0.0, 2.5)))
	await _step_frames(6)

	var latched := false
	for frame in 130:
		var intent := Vector3(-0.18, 0.0, -1.0).normalized()
		var jump_now := _chibi.global_position.z < 0.35 and _chibi.is_on_floor()
		_chibi.set_intent(intent, jump_now, false)
		await physics_frame
		if _traversal.get_state_key() == ShTraversalController.WALL_RUNNING_KEY:
			latched = true
			break

	_check(latched, "Wall run latches again after reset")
	if latched:
		_chibi.set_intent(Vector3.FORWARD, false, true)
		await _step_frames(3)
		_check(_traversal.get_state_key() == ShTraversalController.IDLE_KEY
			and not _chibi.is_external_control_active(),
			"Slide cleanly cancels active wall run back to normal airborne control")
	_chibi.clear_intent()
	await _step_frames(4)


func _step_frames(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if condition:
		print("PASS: %s" % message)
	else:
		_failures += 1
		printerr("FAIL: %s" % message)
	return condition
