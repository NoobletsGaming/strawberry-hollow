extends SceneTree

## Characterizes the current ParkourController and StateChart observer order.
## These checks intentionally use the shipped runner and chart scene.

const RUNNER_SCENE: PackedScene = preload("res://features/runner/chibi_runner.tscn")
const TOWER_SCRIPT: Script = preload("res://levels/rooftop_gym/stations/rooftop_climb_tower.gd")

var _failures: Array[String] = []


class Observer extends RefCounted:
	var runner: ParkourController
	var chart: StateChart
	var timeline: Array[String] = []
	var controller_snapshots: Array[Dictionary] = []
	var chart_event_snapshots: Array[Dictionary] = []
	var nested_transition_result: ShFsmResult
	var nested_transition_snapshot: Dictionary = {}
	var trigger_nested_transition := false
	var nested_transition_triggered := false


	func bind(target: ParkourController) -> void:
		runner = target
		chart = target.state_chart
		runner.parkour_state_changed.connect(_on_controller_state_changed)
		chart.event_received.connect(_on_chart_event_received)
		for state_name in ["Locomotion", "Slide", "WallRun", "Climbing", "Climbing/ClimbWall"]:
			var state := chart.get_node("ParkourRoot/" + state_name) as StateChartState
			state.state_entered.connect(_on_chart_state_entered.bind(state_name))
			state.state_exited.connect(_on_chart_state_exited.bind(state_name))


	func clear() -> void:
		timeline.clear()
		controller_snapshots.clear()
		chart_event_snapshots.clear()
		nested_transition_result = null
		nested_transition_snapshot.clear()


	func _on_controller_state_changed(previous_state: String, new_state: String) -> void:
		timeline.append("controller:%s>%s" % [previous_state, new_state])
		var snapshot := _snapshot()
		snapshot["previous_state"] = previous_state
		snapshot["new_state"] = new_state
		controller_snapshots.append(snapshot)
		if trigger_nested_transition and new_state == "Slide" and not nested_transition_triggered:
			nested_transition_triggered = true
			nested_transition_result = runner.transition_to("WallRun")
			nested_transition_snapshot = _snapshot()


	func _on_chart_event_received(event: StringName) -> void:
		timeline.append("event:" + String(event))
		var snapshot := _snapshot()
		snapshot["event"] = event
		chart_event_snapshots.append(snapshot)


	func _on_chart_state_entered(state_name: String) -> void:
		timeline.append("enter:" + state_name)


	func _on_chart_state_exited(state_name: String) -> void:
		timeline.append("exit:" + state_name)


	func _snapshot() -> Dictionary:
		var capsule_height := -1.0
		if runner.collision_shape != null and runner.collision_shape.shape is CapsuleShape3D:
			capsule_height = (runner.collision_shape.shape as CapsuleShape3D).height
		return {
			"controller_state": runner.current_state,
			"locomotion_active": _state_active("Locomotion"),
			"slide_active": _state_active("Slide"),
			"wall_run_active": _state_active("WallRun"),
			"climb_wall_active": _state_active("Climbing/ClimbWall"),
			"land_timer": runner.land_anim_timer,
			"air_timer": runner._air_anim_timer,
			"wind_slide_latched": runner._wind_field_slide_latched,
			"capsule_height": capsule_height,
		}


	func _state_active(state_name: String) -> bool:
		var state := chart.get_node_or_null("ParkourRoot/" + state_name) as StateChartState
		return state != null and state.active


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	var test_root := Node3D.new()
	test_root.name = "RunnerMotionObserverTestRoot"
	root.add_child(test_root)
	_add_floor(test_root)
	var tower := Node3D.new()
	tower.set_script(TOWER_SCRIPT)
	test_root.add_child(tower)
	var runner := RUNNER_SCENE.instantiate() as ParkourController
	test_root.add_child(runner)
	var observer := Observer.new()
	observer.bind(runner)
	await _frames(12)

	var initial_motion_state := runner.get_motion_state_id()
	_expect(runner.current_state == "Locomotion"
		and initial_motion_state != null and initial_motion_state.key == &"Locomotion"
		and observer._state_active("Locomotion")
		and not observer._state_active("Slide"),
		"The runner FSM, compatibility getter, and chart initialize in Locomotion")
	_expect(observer.timeline.count("enter:Locomotion") == 1
		and not observer.timeline.any(func(item: String) -> bool: return item.begins_with("controller:")),
		"The initial chart state enters without a controller transition signal")

	observer.clear()
	runner.land_anim_timer = 0.29
	runner._air_anim_timer = 0.17
	var wrong_source_result := runner.request_motion_transition(
		ShFsmStateId.new(&"WallRun"), ShFsmStateId.new(&"Slide")
	)
	_expect(not wrong_source_result.accepted
		and wrong_source_result.code == ShFsmResult.Code.GUARD_REJECTED
		and wrong_source_result.reason == &"source_mismatch"
		and wrong_source_result.guard == &"motion_request_matches_edge"
		and observer.timeline.is_empty()
		and runner.current_state == "Locomotion"
		and is_equal_approx(runner.land_anim_timer, 0.29)
		and is_equal_approx(runner._air_anim_timer, 0.17)
		and observer._state_active("Locomotion") and not observer._state_active("Slide"),
		"A mismatched expected source is refused without mode, timer, signal, or chart effects")

	observer.clear()
	runner.land_anim_timer = 0.37
	var same_state_result := runner.transition_to("Locomotion")
	_expect(observer.timeline.is_empty()
		and same_state_result.accepted and same_state_result.reason == &"same_state"
		and is_equal_approx(runner.land_anim_timer, 0.37)
		and observer._state_active("Locomotion"),
		"A same-state request is accepted without callbacks, timer resets, or chart events")

	observer.clear()
	runner.land_anim_timer = 0.75
	runner._air_anim_timer = 0.50
	runner.transition_to("Slide")
	_expect(observer.timeline == [
		"controller:Locomotion>Slide",
		"event:to_slide",
		"exit:Locomotion",
		"enter:Slide",
	], "Controller signal, chart event, and chart state change keep their current order on entry")
	_expect(observer.controller_snapshots.size() == 1
		and is_equal_approx(float(observer.controller_snapshots[0].land_timer), 0.75)
		and is_equal_approx(float(observer.controller_snapshots[0].air_timer), 0.50)
		and bool(observer.controller_snapshots[0].locomotion_active)
		and not bool(observer.controller_snapshots[0].slide_active),
		"The controller signal sees committed controller state before entry timers clear and before the chart moves")
	_expect(observer.chart_event_snapshots.size() == 1
		and is_equal_approx(float(observer.chart_event_snapshots[0].land_timer), 0.0)
		and is_equal_approx(float(observer.chart_event_snapshots[0].air_timer), 0.0)
		and bool(observer.chart_event_snapshots[0].locomotion_active)
		and not bool(observer.chart_event_snapshots[0].slide_active)
		and runner.current_state == "Slide" and observer._state_active("Slide"),
		"The chart sees cleared entry timers after the controller commit but before its state transition")

	observer.clear()
	runner._wind_field_slide_latched = true
	runner._set_capsule_slide(true)
	var slide_capsule_height := (runner.collision_shape.shape as CapsuleShape3D).height
	runner.land_anim_timer = 0.62
	runner._air_anim_timer = 0.24
	runner.transition_to("Locomotion")
	var standing_capsule_height := runner.config.capsule_height
	_expect(slide_capsule_height < standing_capsule_height
		and observer.timeline == [
			"controller:Slide>Locomotion",
			"event:to_locomotion",
			"exit:Slide",
			"enter:Locomotion",
		], "Leaving Slide cleans its latch and capsule before publishing and then moves the chart")
	_expect(observer.controller_snapshots.size() == 1
		and not bool(observer.controller_snapshots[0].wind_slide_latched)
		and is_equal_approx(float(observer.controller_snapshots[0].capsule_height), standing_capsule_height)
		and bool(observer.controller_snapshots[0].slide_active)
		and is_equal_approx(float(observer.controller_snapshots[0].land_timer), 0.62)
		and is_equal_approx(float(observer.controller_snapshots[0].air_timer), 0.24),
		"Exit cleanup precedes the state signal while locomotion return timers remain untouched")
	_expect(observer.chart_event_snapshots.size() == 1
		and bool(observer.chart_event_snapshots[0].slide_active)
		and not bool(observer.chart_event_snapshots[0].locomotion_active),
		"The return event is delivered while the chart still reports Slide")

	observer.clear()
	runner.transition_to("Slide")
	runner._wind_field_slide_latched = true
	runner._set_capsule_slide(true)
	runner.global_position = Vector3(5.0, 4.0, -2.0)
	runner.velocity = Vector3(2.0, 1.0, -3.0)
	runner.land_anim_timer = 0.81
	runner._air_anim_timer = 0.43
	runner.coyote_timer = 0.22
	runner.jump_buffer_timer = 0.18
	observer.clear()
	var wind_reset_before := runner.wind_reset_serial
	var respawn_position := Vector3(-2.0, 1.5, 6.0)
	runner.reset_for_respawn(respawn_position)
	_expect(observer.timeline == [
		"controller:Slide>Locomotion",
		"event:to_locomotion",
		"exit:Slide",
		"enter:Locomotion",
	], "Respawn routes through the normal controller signal and chart transition")
	_expect(observer.controller_snapshots.size() == 1
		and not bool(observer.controller_snapshots[0].wind_slide_latched)
		and is_equal_approx(float(observer.controller_snapshots[0].capsule_height), standing_capsule_height)
		and is_equal_approx(float(observer.controller_snapshots[0].land_timer), 0.81)
		and is_equal_approx(float(observer.controller_snapshots[0].air_timer), 0.43),
		"Respawn performs Slide cleanup before the transition signal, then clears animation timers")
	_expect(runner.current_state == "Locomotion" and observer._state_active("Locomotion")
		and runner.global_position.is_equal_approx(respawn_position)
		and runner.velocity.is_zero_approx()
		and is_zero_approx(runner.land_anim_timer) and is_zero_approx(runner._air_anim_timer)
		and is_zero_approx(runner.coyote_timer) and is_zero_approx(runner.jump_buffer_timer)
		and not runner._wind_field_slide_latched and runner.wind_reset_serial == wind_reset_before + 1,
		"Respawn clears motion timers and velocity, restores location, and leaves the chart in Locomotion")

	observer.clear()
	observer.trigger_nested_transition = true
	observer.nested_transition_triggered = false
	runner._wind_field_slide_latched = true
	runner._set_capsule_slide(true)
	var nested_busy_capsule_height := (runner.collision_shape.shape as CapsuleShape3D).height
	runner.land_anim_timer = 0.21
	runner._air_anim_timer = 0.11
	runner.transition_to("Slide")
	_expect(observer.nested_transition_triggered
		and observer.nested_transition_result != null
		and observer.nested_transition_result.code == ShFsmResult.Code.BUSY
		and observer.nested_transition_snapshot.get("controller_state", "") == "Slide"
		and is_equal_approx(float(observer.nested_transition_snapshot.get("land_timer", -1.0)), 0.21)
		and is_equal_approx(float(observer.nested_transition_snapshot.get("air_timer", -1.0)), 0.11)
		and observer.nested_transition_snapshot.get("locomotion_active", false)
		and not observer.nested_transition_snapshot.get("slide_active", false)
		and not observer.nested_transition_snapshot.get("wall_run_active", false)
		and observer.nested_transition_snapshot.get("wind_slide_latched", false)
		and is_equal_approx(float(observer.nested_transition_snapshot.get("capsule_height", -1.0)), nested_busy_capsule_height)
		and observer.timeline == [
			"controller:Locomotion>Slide",
			"event:to_slide",
			"exit:Locomotion",
			"enter:Slide",
		], "A nested observer request returns BUSY without effects while the outer Slide publishes normally")
	_expect(runner.current_state == "Slide"
		and observer._state_active("Slide") and not observer._state_active("WallRun"),
		"The outer accepted mode remains in parity with the StateChart after nested rejection")
	observer.trigger_nested_transition = false
	var same_tick_wall_run := runner.request_motion_transition(
		runner.get_motion_state_id(), ShFsmStateId.new(&"WallRun")
	)
	_expect(same_tick_wall_run.accepted and runner.current_state == "WallRun"
		and observer._state_active("WallRun") and not observer._state_active("Slide")
		and observer.timeline.slice(4) == [
			"controller:Slide>WallRun",
			"event:to_wall_run",
			"exit:Slide",
			"enter:WallRun",
		], "A subsequent same-tick transition is accepted and keeps the controller and chart in parity")

	# Exercise the real wall mount so the extra `to_climb_wall` event is observed
	# after the generic `to_climbing` event that has no chart transition.
	runner.transition_to("Slide")
	observer.clear()
	runner.reset_for_respawn(Vector3(0.0, 0.035, -3.06))
	runner.rotation.y = 0.0
	runner.camera_ctrl.yaw = 0.0
	await _frames(4)
	observer.clear()
	var mounted := runner._try_mount_wall(Vector3(0.0, 0.0, 1.0), true)
	_expect(mounted and runner.current_state == "Climbing"
		and observer._state_active("Climbing/ClimbWall"),
		"The actual tower mount reaches the chart's ClimbWall substate")
	_expect(observer.timeline == [
		"controller:Locomotion>Climbing",
		"event:to_climbing",
		"event:to_climb_wall",
		"exit:Locomotion",
		"enter:Climbing",
		"enter:Climbing/ClimbWall",
	], "Wall mount preserves the additional climb-wall chart event after the generic event")
	_expect(observer.chart_event_snapshots.size() == 2
		and bool(observer.chart_event_snapshots[0].locomotion_active)
		and not bool(observer.chart_event_snapshots[0].climb_wall_active)
		and bool(observer.chart_event_snapshots[1].locomotion_active)
		and not bool(observer.chart_event_snapshots[1].climb_wall_active),
		"Both wall events are observed before the StateChart enters ClimbWall")

	for voice in test_root.find_children("*", "AudioStreamPlayer3D", true, false):
		(voice as AudioStreamPlayer3D).stop()
	for voice in test_root.find_children("*", "AudioStreamPlayer", true, false):
		(voice as AudioStreamPlayer).stop()
	test_root.free()
	observer = null
	runner = null
	tower = null
	test_root = null
	await _frames(2)
	if _failures.is_empty():
		print("PASS runner motion observer characterization")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _add_floor(parent: Node3D) -> void:
	var floor := StaticBody3D.new()
	floor.name = "TestGround"
	floor.collision_layer = 1
	var shape := BoxShape3D.new()
	shape.size = Vector3(80.0, 0.20, 80.0)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	floor.add_child(collision)
	floor.position.y = -0.10
	parent.add_child(floor)


func _frames(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS " + message)
	else:
		_failures.append(message)
		printerr("FAIL " + message)
