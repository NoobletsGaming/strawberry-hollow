extends "res://tests/sandboxed_test.gd"

## Walk the survey centreline using the same analog input as the touch HUD.
## Survey coordinates are east/north; Godot uses east/-north.
const LEVEL_PATH := "res://levels/act_i/act_i.tscn"
const RUNNER_PATH := "res://features/runner/chibi_runner.tscn"
const ROUTE := [
	Vector2(3, 0), Vector2(3, -5), Vector2(65, -5), Vector2(84, -5),
	Vector2(101, -5), Vector2(115, 2), Vector2(122, 15), Vector2(132, 22),
	Vector2(145, 23), Vector2(151, 38), Vector2(161, 49), Vector2(176, 53),
	Vector2(184, 66), Vector2(198, 77), Vector2(211, 79),
]
const WALK_SPEED := 1.2
const PHYSICS_RATE := 60

var _runner: ParkourController
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Accelerate wall clock while retaining 1/60 s physics steps.
	Engine.physics_ticks_per_second = PHYSICS_RATE * 8
	Engine.max_physics_steps_per_frame = 16
	Engine.time_scale = 8.0
	var level := (load(LEVEL_PATH) as PackedScene).instantiate() as Node3D
	root.add_child(level)
	current_scene = level
	for _i in 12:
		await physics_frame
	var trunk := level.get_node("Survey/Log/Trunk") as StaticBody3D
	var ray := PhysicsRayQueryParameters3D.create(Vector3(115, 3, -2), Vector3(115, -1, -2))
	var hit := trunk.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(not hit.is_empty() and hit.get("collider") == trunk,
		"Log has a collision surface at the surveyed centre")
	_runner = (load(RUNNER_PATH) as PackedScene).instantiate() as ParkourController
	level.add_child(_runner)
	_runner.global_position = Vector3(ROUTE[0].x, 0.35, -ROUTE[0].y)
	_runner.camera_ctrl.yaw = 0.0
	_runner.chibi_input.set_touch_mode(true)
	for _i in 12:
		await physics_frame

	var next := 1
	var ticks := 0
	var grounded := 0
	var max_drift := 0.0
	var max_drift_at := Vector2.ZERO
	var progress := 0.0
	var jump_requested := false
	var jump_released := false
	var log_air_ticks := 0
	var log_peak_height := 0.0
	var burst_ticks := 0
	var burst_distance := 0.0
	var previous := _point()
	var milestones := {}
	# Bound the run if an obstacle or input failure prevents progress.
	while next < ROUTE.size() and ticks < 18000:
		var point := _point()
		while next < ROUTE.size() and point.distance_to(ROUTE[next]) < (0.70 if next == 5 else 0.22):
			if next in [2, 3, 14]:
				milestones[next] = ticks / float(PHYSICS_RATE)
			next += 1
		if next >= ROUTE.size():
			break
		var target: Vector2 = ROUTE[next]
		if next == 5:
			# Lead the corner while crossing the trunk, rather than steering
			# toward a point directly under the moving capsule.
			var lead := clampf(2.0 - point.distance_to(target), 0.0, 1.0)
			target += (ROUTE[6] - ROUTE[5]).normalized() * lead
		var direction: Vector2 = (target - point).normalized()
		# Flow can raise the speed after a jump. Adjust the analog strength
		# against the current run limit to maintain the 1.2 m/s survey pace.
		var run_limit := lerpf(_runner.config.base_run_speed, _runner.config.max_flow_speed, _runner.flow_level)
		var strength := WALK_SPEED / run_limit
		var burst := point.x >= 110.0 and point.x < 118.0
		if burst:
			strength = 2.8 / run_limit
			burst_ticks += 1
		var log_distance := point.distance_to(Vector2(115, 2))
		if not jump_requested and point.x >= 110.0 and log_distance <= 1.05:
			_runner.chibi_input.set_touch_jump(true)
			jump_requested = true
		elif jump_requested and not jump_released:
			_runner.chibi_input.set_touch_jump(false)
			jump_released = true
		_runner.chibi_input.set_touch_move(Vector2(direction.x, -direction.y) * strength)
		await physics_frame
		ticks += 1
		var after := _point()
		if burst:
			burst_distance += after.distance_to(previous)
		var segment: Vector2 = ROUTE[next] - ROUTE[next - 1]
		var along := (after - previous).dot(segment.normalized())
		progress += along
		if _runner.is_on_floor():
			grounded += 1
		if after.distance_to(Vector2(115, 2)) < 0.8 and not _runner.is_on_floor():
			log_air_ticks += 1
			log_peak_height = maxf(log_peak_height, _runner.global_position.y)
		var closest := Geometry2D.get_closest_point_to_segment(after, ROUTE[next - 1], ROUTE[next])
		var drift := after.distance_to(closest)
		# At a corner either adjacent segment can be the closest.
		if next < ROUTE.size() - 1:
			drift = minf(drift, after.distance_to(
				Geometry2D.get_closest_point_to_segment(after, ROUTE[next], ROUTE[next + 1])))
		if next > 1:
			drift = minf(drift, after.distance_to(
				Geometry2D.get_closest_point_to_segment(after, ROUTE[next - 2], ROUTE[next - 1])))
		if drift > max_drift:
			max_drift = drift
			max_drift_at = after
		previous = after

	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_runner.chibi_input.set_touch_jump(false)
	_check(next == ROUTE.size(), "Reached bank approach without teleporting; next=%d point=%s" % [next, _point()])
	_check(progress > 248.0, "Forward progress %.2f m" % progress)
	_check(grounded > ticks * 0.98, "Ground contact %d/%d ticks" % [grounded, ticks])
	_check(max_drift < 0.6, "Maximum lateral deviation %.3f m at %s" %
		[max_drift, max_drift_at])
	_check(jump_requested and log_air_ticks > 0 and log_peak_height > 0.45,
		"Log jump: airborne ticks near centre=%d peak feet height=%.3f m" % [log_air_ticks, log_peak_height])
	for entry: Array in [[2, 67.0], [3, 86.0], [14, 165.43]]:
		var index: int = entry[0]
		_check(milestones.has(index), "Reached survey milestone %d" % index)
		if milestones.has(index):
			var elapsed: float = milestones[index]
			if index == 14:
				elapsed -= float(milestones.get(3, 0.0))
			var expected: float = float(entry[1]) / WALK_SPEED
			print("ACT_I_WALK distance=%.2f physics_seconds=%.3f expected=%.3f" % [entry[1], elapsed, expected])
			var pace_equivalent := elapsed
			if index == 14:
				pace_equivalent += burst_distance / WALK_SPEED - burst_ticks / float(PHYSICS_RATE)
				print("ACT_I_WALK log burst distance=%.3f m; pace equivalent=%.3f s" %
					[burst_distance, pace_equivalent])
			_check(absf(pace_equivalent - expected) < expected * 0.04 + 1.0, "Survey pace within tolerance")
	print("ACT_I_WALK ticks=%d grounded=%d max_drift=%.3f base_speed=%.2f initial_input=%.3f log_burst_seconds=%.3f" %
		[ticks, grounded, max_drift, _runner.config.base_run_speed, WALK_SPEED / _runner.config.base_run_speed,
		burst_ticks / float(PHYSICS_RATE)])
	# The door and butterfly are survey proxies. This measures locomotion and
	# a jump, not door interaction, butterfly AI, hand contact or bank recovery.
	level.queue_free()
	for _i in 4:
		await process_frame
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = PHYSICS_RATE
	Engine.max_physics_steps_per_frame = 8
	await process_frame
	quit(0 if _failures == 0 else 1)


func _point() -> Vector2:
	return Vector2(_runner.global_position.x, -_runner.global_position.z)


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
