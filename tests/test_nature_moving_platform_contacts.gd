extends SceneTree

## Samples final visible soles on the matched moving and fixed course platforms.

const COURSE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const CONTACT_WEIGHT := 0.85
const MAX_CONTACT_ERROR := 0.03

var _course: Node3D
var _runner: ParkourController
var _support: Node3D
var _tracking := false
var _samples := 0
var _worst_error := 0.0
var _floor_contacts := 0
var _velocity_comparisons := 0
var _worst_platform_velocity_error := 0.0
var _sampled_floor_collider: Object
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_course = (load(COURSE_SCENE) as PackedScene).instantiate() as Node3D
	root.add_child(_course)
	current_scene = _course
	await _ticks(3)
	_runner = _course.get_node("Runner") as ParkourController
	_support = _course.get_node("FixtureRoutes/Moving/MovingPlatform") as Node3D
	var checkpoint_index := _checkpoint_index(&"wind_and_motion")
	_check(checkpoint_index >= 0, "The moving-support case has a stable Wind and Motion checkpoint")
	if checkpoint_index < 0:
		_course.queue_free()
		_finish()
		return

	# The course's live +X crosswind pushes against this station's initial
	# leftward travel. Isolate the support regression from that separate W3 test.
	_runner.wind_field = null
	_course.restart_from_checkpoint(checkpoint_index)
	await _ticks(4)
	_check(_runner.is_on_floor() and _runner.current_state == "Locomotion",
		"Wind-free moving-support route starts grounded after checkpoint reset")
	var binder := _runner.get_node("ChibiRigBinder") as ChibiRigBinder
	binder.skeleton.skeleton_updated.connect(_sample_loaded_shoes)
	var stride_start := _support.to_local(_runner.global_position)
	var support_start := _support.global_position
	_samples = 0
	_worst_error = 0.0
	_floor_contacts = 0
	_velocity_comparisons = 0
	_worst_platform_velocity_error = 0.0
	_sampled_floor_collider = null
	_tracking = true
	_runner.chibi_input.set_touch_move(Vector2(-0.35, 0.0))
	await _ticks(24)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	var coast_start := _support.to_local(_runner.global_position)
	var coast_support_start := _support.global_position
	var previous_support_position := coast_support_start
	for tick in 18:
		await _ticks(1)
		var support_step_velocity := (_support.global_position - previous_support_position) \
			* float(Engine.physics_ticks_per_second)
		previous_support_position = _support.global_position
		var floor_collider := _floor_collider()
		if floor_collider == _support:
			_floor_contacts += 1
			_sampled_floor_collider = floor_collider
			var velocity_error := (_runner.get_platform_velocity() - support_step_velocity).length()
			_worst_platform_velocity_error = maxf(_worst_platform_velocity_error, velocity_error)
			_velocity_comparisons += 1
	_tracking = false
	binder.skeleton.skeleton_updated.disconnect(_sample_loaded_shoes)
	var coast_end := _support.to_local(_runner.global_position)
	var moving_support := _support as AnimatableBody3D
	print("Moving support: default priorities support=%d/runner=%d, floor=%s contacts=%d, velocity comparisons=%d max error=%.3f m/s, loaded shoe samples=%d max error=%.4f m"
		% [moving_support.process_physics_priority, _runner.process_physics_priority, str(_sampled_floor_collider),
			_floor_contacts, _velocity_comparisons, _worst_platform_velocity_error, _samples, _worst_error])
	_check(_support.global_position.distance_to(support_start) > 0.15,
		"The support translates during the stride and neutral carry window")
	_check(stride_start.distance_to(coast_start) > 0.15,
		"Touch movement produces a measurable stride on the support")
	_check(_runner.current_state == "Locomotion" and _runner.is_on_floor()
		and coast_start.distance_to(coast_end) < 0.08,
		"The engine carries the runner with the support after a short stride")
	_check(_floor_contacts > 0 and _velocity_comparisons > 0
		and _worst_platform_velocity_error <= 0.20,
		"The grounded floor collider and reported platform velocity match support motion")
	_check(_samples >= 4 and _worst_error <= MAX_CONTACT_ERROR,
		"Loaded visible shoes stay within 3 cm of their moving support targets")

	var fixed_support := _course.get_node("FixtureRoutes/Moving/FixedPlatform") as StaticBody3D
	_support = fixed_support
	_runner.reset_for_respawn(fixed_support.global_position + Vector3.UP * 0.1)
	await _ticks(4)
	_check(_runner.is_on_floor() and _runner.current_state == "Locomotion",
		"The matched fixed-platform route starts grounded after a direct runner reset")
	_samples = 0
	_worst_error = 0.0
	_tracking = true
	binder.skeleton.skeleton_updated.connect(_sample_loaded_shoes)
	var fixed_start := fixed_support.to_local(_runner.global_position)
	_runner.chibi_input.set_touch_move(Vector2(-0.35, 0.0))
	await _ticks(24)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	await _ticks(18)
	_tracking = false
	binder.skeleton.skeleton_updated.disconnect(_sample_loaded_shoes)
	var fixed_end := fixed_support.to_local(_runner.global_position)
	var fixed_floor := _floor_collider()
	print("Fixed support: floor=%s, shoe samples=%d, max error=%.4f m, local stride=%.3f m"
		% [str(fixed_floor), _samples, _worst_error, fixed_start.distance_to(fixed_end)])
	_check(fixed_floor == fixed_support and _runner.is_on_floor()
		and fixed_start.distance_to(fixed_end) > 0.15,
		"The fixed counterpart accepts and retains the same short stride")
	_check(_samples >= 4 and _worst_error <= MAX_CONTACT_ERROR,
		"Loaded visible shoes stay within 3 cm of the matched fixed support")
	_course.queue_free()
	await _ticks(2)
	_finish()


func _sample_loaded_shoes() -> void:
	if not _tracking or _runner.current_state != "Locomotion":
		return
	var pose := _runner.pose_mod
	var support_frame := _support.get_global_transform_interpolated()
	var support_inverse := support_frame.affine_inverse()
	for side in 2:
		if pose.get_ground_foot_contact_weight(side) < CONTACT_WEIGHT:
			continue
		var foot: Object = pose._ground_feet[side]
		if not foot.planted or foot.support != _support:
			continue
		var target_world: Vector3 = pose.get_ground_contact_target_world(side)
		var visible_sole_world: Vector3 = pose.get_visible_sole_world(side)
		var target_local := support_inverse * target_world
		var visible_sole_local := support_inverse * visible_sole_world
		_samples += 1
		_worst_error = maxf(_worst_error, target_local.distance_to(visible_sole_local))


func _checkpoint_index(checkpoint_id: StringName) -> int:
	for index in _course.get_checkpoint_count():
		if _course.get_checkpoint_id(index) == checkpoint_id:
			return index
	return -1


func _floor_collider() -> Object:
	for collision_index in _runner.get_slide_collision_count():
		var collision := _runner.get_slide_collision(collision_index)
		if collision.get_normal().dot(Vector3.UP) > 0.65:
			return collision.get_collider()
	return null


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _check(condition: bool, description: String) -> void:
	print("PASS: " + description if condition else "FAIL: " + description)
	if not condition:
		_failures += 1


func _finish() -> void:
	print("Moving platform contact failures: %d" % _failures)
	quit(1 if _failures > 0 else 0)
