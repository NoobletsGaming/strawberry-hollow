extends "res://tests/sandboxed_test.gd"

## Characterizes a refused swing entry without treating its guard as a commit.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const OPEN_DECK := Vector3(4.0, 0.08, 21.0)

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := GYM.instantiate() as Node3D
	gym.set("legacy_gym", true)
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
	var before_swing_anchor: Vector3 = runner._swing_anchor
	var before_swing_length: float = runner._swing_length
	var before_swing_max_angle: float = runner._swing_max_angle
	var before_swing_plane: Vector3 = runner._swing_plane_fwd
	var before_swing_angle: float = runner._swing_angle
	var contact := runner.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB)
	var offer := swing.make_swing_offer(contact)
	_check(offer != null and offer.mode == ParkourStationOffer.Mode.ROPE_SWING,
		"A distant swing produces a typed rope-swing contact offer")
	var result := runner.request_station_entry(offer)
	_check(not result.accepted and result.reason != &"",
		"A distant rope swing refuses the typed entry request with a reason")
	_check(runner.current_state == "Locomotion"
		and runner.global_position.is_equal_approx(before_position)
		and runner.velocity.is_equal_approx(before_velocity)
		and is_equal_approx(runner.flow_level, before_flow),
		"A refused entry leaves the runner's current state, position, velocity, and flow unchanged")
	_check(not swing.is_ridden
		and swing.get_connector_world().is_equal_approx(before_swing_position),
		"A refused entry does not mark the swing ridden or reposition its connector")
	_check(runner._swing_anchor.is_equal_approx(before_swing_anchor)
		and is_equal_approx(runner._swing_length, before_swing_length)
		and is_equal_approx(runner._swing_max_angle, before_swing_max_angle)
		and runner._swing_plane_fwd.is_equal_approx(before_swing_plane)
		and is_equal_approx(runner._swing_angle, before_swing_angle),
		"A refused entry does not retain candidate values in swing runtime state")

	gym.queue_free()
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
