extends SceneTree

## Characterizes a refused station entry using state visible outside the swing guard.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const OPEN_DECK := Vector3(4.0, 0.08, 21.0)

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	var runner := gym.get_node("ChibiRunner") as ParkourController
	var swing := gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	await physics_frame
	runner.reset_for_respawn(OPEN_DECK)
	runner.velocity = Vector3(1.8, 0.0, -0.45)

	var before_position := runner.global_position
	var before_velocity := runner.velocity
	var before_flow := runner.flow_level
	var before_swing_position := swing.get_connector_world()
	var accepted := runner.try_enter_rope_swing(swing)
	_check(not accepted, "A distant rope swing refuses a direct entry request")
	_check(runner.current_state == "Locomotion"
		and runner.global_position.is_equal_approx(before_position)
		and runner.velocity.is_equal_approx(before_velocity)
		and is_equal_approx(runner.flow_level, before_flow),
		"A refused entry leaves the runner's current state, position, velocity, and flow unchanged")
	_check(not swing.is_ridden
		and swing.get_connector_world().is_equal_approx(before_swing_position),
		"A refused entry does not mark the swing ridden or reposition its connector")

	gym.queue_free()
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
