extends "res://tests/sandboxed_test.gd"

## Checks that one successful station request commits at most once per tick.

class FixtureTrampolineCapability extends ParkourStationTrampolineSupport:
	func get_station_mode() -> ParkourStationOffer.Mode:
		return ParkourStationOffer.Mode.TRAMPOLINE


const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const OPEN_DECK := Vector3(4.0, 0.08, 21.0)

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await physics_frame
	var player := gym.get_node("Player") as ChibiPlayer
	var runner := player.get_node("StationInteractor") as ChibiStationInteractor
	runner.release_active_station()
	player.travel_to(Transform3D(Basis.IDENTITY, OPEN_DECK))
	runner.trampoline_cooldown = 0.0
	var capability := FixtureTrampolineCapability.new()
	capability.name = "EntryContractTrampoline"
	var support_body := StaticBody3D.new()
	var support_shape := CollisionShape3D.new()
	support_shape.shape = BoxShape3D.new()
	support_body.add_child(support_shape)
	support_body.add_child(capability)
	gym.add_child(support_body)
	await process_frame

	var contact := runner.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -2.0)
	var offer := capability.make_landing_offer(contact)
	_check(offer != null, "An eligible trampoline contact produces a typed offer")
	var first_result := runner.request_station_entry(offer)
	_check(first_result.accepted, "The first valid request commits its trampoline entry")
	var accepted_velocity := player.chibi.velocity
	var accepted_position := player.chibi.global_position
	var accepted_cooldown := runner.trampoline_cooldown
	var accepted_bounce_velocity := runner.last_trampoline_velocity
	var accepted_frame := runner._last_station_entry_physics_frame

	var duplicate_result := runner.request_station_entry(offer)
	_check(not duplicate_result.accepted and duplicate_result.reason == &"already_accepted",
		"A repeated accepted request in the same physics frame is rejected explicitly")
	_check(runner.get_active_mode() == ParkourStationOffer.Mode.TRAMPOLINE
		and player.chibi.global_position.is_equal_approx(accepted_position)
		and player.chibi.velocity.is_equal_approx(accepted_velocity)
		and is_equal_approx(runner.trampoline_cooldown, accepted_cooldown)
		and is_equal_approx(runner.last_trampoline_velocity, accepted_bounce_velocity)
		and runner._last_station_entry_physics_frame == accepted_frame,
		"The duplicate request leaves the committed actor state unchanged")

	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
