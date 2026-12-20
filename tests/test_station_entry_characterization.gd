extends "res://tests/sandboxed_test.gd"

## Characterizes a refused swing entry without treating its guard as a commit.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const OPEN_DECK := Vector3(4.0, 0.08, 21.0)

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	var player := gym.get_node("Player") as ChibiPlayer
	var runner := player.get_node("StationInteractor") as ChibiStationInteractor
	var swing := gym.get_node("Zone4_AerialCircuit/RopeSwing_01") as ParkourRopeSwing
	await physics_frame
	runner.release_active_station()
	player.travel_to(Transform3D(Basis.IDENTITY, OPEN_DECK))
	player.chibi.velocity = Vector3(1.8, 0.0, -0.45)

	var before_position := player.chibi.global_position
	var before_velocity := player.chibi.velocity
	var before_swing_position := swing.get_connector_world()
	var contact := runner.capture_station_contact(ParkourStationContact.Opportunity.AIRBORNE_GRAB)
	var offer := swing.make_swing_offer(contact)
	_check(offer != null and offer.mode == ParkourStationOffer.Mode.ROPE_SWING,
		"A distant swing produces a typed rope-swing contact offer")
	var result := runner.request_station_entry(offer)
	_check(not result.accepted and result.reason != &"",
		"A distant rope swing refuses the typed entry request with a reason")
	_check(not runner.has_active_station()
		and player.chibi.global_position.is_equal_approx(before_position)
		and player.chibi.velocity.is_equal_approx(before_velocity),
		"A refused entry leaves the runner's current state, position and velocity unchanged")
	_check(not swing.is_ridden
		and swing.get_connector_world().is_equal_approx(before_swing_position),
		"A refused entry does not mark the swing ridden or reposition its connector")
	_check(not runner.has_active_station(), "A refused entry retains no station session")

	gym.queue_free()
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
