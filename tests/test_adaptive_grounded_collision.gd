extends "res://tests/sandboxed_test.gd"

## Focused collision checks for Adaptive stepping and clearance-gated ducking.
## Run with: godot --headless --path . --script res://tests/test_adaptive_grounded_collision.gd

const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")

var _world: Node3D
var _runner: ParkourController
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_world = Node3D.new()
	_world.name = "AdaptiveGroundedCollisionTest"
	root.add_child(_world)
	current_scene = _world
	_add_box(Vector3(0.0, -0.1, 0.0), Vector3(20.0, 0.2, 40.0))
	_runner = RUNNER_SCENE.instantiate() as ParkourController
	_world.add_child(_runner)
	_runner.adaptive_grounded_movement = true
	_runner.camera_ctrl.yaw = 0.0
	await _ticks(6)

	await _test_step_height(0.20, true)
	await _test_step_height(0.35, true)
	await _test_step_height(0.40, false)
	await _test_clearance_lane(1.30, false, true)
	await _test_clearance_lane(0.90, true, true)
	await _test_clearance_lane(0.50, false, false)
	await _test_slide_handoff_under_low_roof()
	await _test_steep_support_rejects_ducking()

	if _failures == 0:
		print("Adaptive grounded collision checks passed (%d checks)." % _checks)
	else:
		push_error("Adaptive grounded collision checks failed (%d/%d)." % [_failures, _checks])
	_world.queue_free()
	await process_frame
	await process_frame
	quit(0 if _failures == 0 else 1)


func _test_step_height(height: float, should_pass: bool) -> void:
	var step := _add_box(
		Vector3(0.0, height * 0.5, -0.20), Vector3(2.0, height, 0.40)
	)
	await _reset_runner(Vector3(0.0, 0.35, 2.0))
	_runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	await _ticks(140)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	if should_pass:
		_check(_runner.global_position.z < -0.75,
			"Adaptive clears the %.2f m rise using the shared standing step rule" % height)
	else:
		_check(_runner.global_position.z > 0.05 and _runner.global_position.y < 0.18,
			"Adaptive rejects the %.2f m rise above its configured step limit" % height)
	step.queue_free()
	await physics_frame


func _test_clearance_lane(
	clearance: float, expect_duck: bool, expect_pass: bool
) -> void:
	var lane_floor := _add_box(Vector3(0.0, 0.10, -2.0), Vector3(3.0, 0.20, 4.0))
	var roof_bottom := 0.20 + clearance
	var lane_roof := _add_box(
		Vector3(0.0, roof_bottom + 0.10, -2.0), Vector3(2.0, 0.20, 4.0)
	)
	await _reset_runner(Vector3(0.0, 0.35, 2.5))
	_runner.flow_level = 1.0
	_runner.chibi_input.set_touch_move(Vector2(0.0, -1.0))
	var duck_ticks := 0
	var max_duck_speed := 0.0
	for _frame in 160:
		await physics_frame
		if _runner.is_adaptive_ducking():
			duck_ticks += 1
			max_duck_speed = maxf(max_duck_speed, _runner.resolved_planar_speed)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	if expect_duck:
		_check(duck_ticks >= 20,
			"Adaptive ducks through %.2f m overhead clearance (%d grounded duck ticks)" % [clearance, duck_ticks])
		_check(max_duck_speed <= _runner.config.base_run_speed + 0.02,
			"Adaptive duck speed respects the %.2f m/s base run cap (%.3f m/s)"
			% [_runner.config.base_run_speed, max_duck_speed])
	if expect_pass:
		_check(_runner.global_position.z < -4.25,
			"The %.2f m clearance route completes without leaving its support" % clearance)
	else:
		_check(_runner.global_position.z > 0.0,
			"The %.2f m clearance rejects the reduced capsule and remains blocked" % clearance)
	if not expect_duck:
		_check(duck_ticks == 0,
			"Adaptive does not duck in the %.2f m clearance case" % clearance)
	lane_floor.queue_free()
	lane_roof.queue_free()
	await physics_frame


func _test_slide_handoff_under_low_roof() -> void:
	var clearance := 0.5 * (
		_runner.config.slide_capsule_height + _runner.config.adaptive_duck_capsule_height
	)
	var roof := _add_box(Vector3(0.0, clearance + 0.10, -2.0), Vector3(2.0, 0.20, 2.0))
	await _reset_runner(Vector3(0.0, 0.10, 1.0))
	_runner._set_capsule_slide(true)
	_runner.transition_to("Slide")
	_runner.global_position = Vector3(0.0, 0.001, -2.0)
	_runner.transition_to("Locomotion")
	var capsule := _runner.collision_shape.shape as CapsuleShape3D
	_check(is_equal_approx(capsule.height, _runner.config.slide_capsule_height),
		"Leaving Slide underneath a lower roof keeps the slide-sized capsule")
	_runner.global_position = Vector3(0.0, 0.001, 1.0)
	await _ticks(15)
	_check(is_equal_approx(capsule.height, _runner.config.capsule_height),
		"Leaving the roof after a Slide handoff safely restores standing clearance")
	roof.queue_free()
	await physics_frame


func _test_steep_support_rejects_ducking() -> void:
	var ramp := _add_box(
		Vector3(4.0, 1.5, 0.0), Vector3(2.0, 0.12, 4.0), Vector3(deg_to_rad(50.0), 0.0, 0.0)
	)
	var roof := _add_box(
		Vector3(4.0, 1.5, 0.5), Vector3(2.0, 0.20, 4.0)
	)
	_runner.adaptive_grounded_movement = false
	await _reset_runner(Vector3(4.0, 0.48, 1.5))
	_runner.adaptive_grounded_movement = true
	_runner.global_position = Vector3(4.0, 0.48, 1.5)
	var support_clear := _runner._adaptive_support_path_clear(Vector3(0.0, 0.0, -0.30))
	_runner._update_adaptive_duck_state(Vector3(0.0, 0.0, -1.0), Vector3.ZERO, 4.8, true)
	_check(not support_clear,
		"Adaptive support sampling rejects a 50 degree path beyond the configured 45 degree floor angle")
	_check(not _runner.is_adaptive_ducking(),
		"Overhead clearance does not enable ducking without a walkable support path")
	ramp.queue_free()
	roof.queue_free()
	await physics_frame


func _reset_runner(spawn: Vector3) -> void:
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_runner.flow_level = 0.0
	_runner.velocity = Vector3.ZERO
	_runner.reset_for_respawn(spawn)
	_runner.camera_ctrl.yaw = 0.0
	await _ticks(12)


func _add_box(position: Vector3, size: Vector3, rotation: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = position
	body.rotation = rotation
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	_world.add_child(body)
	return body


func _ticks(count: int) -> void:
	for _frame in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
