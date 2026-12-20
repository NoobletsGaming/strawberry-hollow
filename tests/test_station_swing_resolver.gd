extends "res://tests/sandboxed_test.gd"

## Verifies real post-motion swing offers resolve together before the next tick.

class RejectingSwingCapability extends ParkourRopeSwingCapability:
	func accepts_contact(_contact: ParkourStationContact) -> bool:
		return false


class StaleSwingCapability extends ParkourRopeSwingCapability:
	func make_swing_offer(contact: ParkourStationContact) -> ParkourStationOffer:
		contact.physics_frame -= 1
		return super.make_swing_offer(contact)


const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const OPEN_DECK := Vector3(4.0, 0.08, 21.0)

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var highest_valid_wins := await _run_overlap_case(0, true)
	_check(highest_valid_wins,
		"The +2 resolver selects the higher-priority offer among overlapping swing triggers")
	var invalid_high_falls_through := await _run_overlap_case(1, false)
	_check(invalid_high_falls_through,
		"An invalid high-priority swing offer falls through to the lower valid offer")
	var stale_high_falls_through := await _run_overlap_case(2, false)
	_check(stale_high_falls_through,
		"A stale high-priority swing offer cannot mask a lower valid offer")
	await _test_standalone_capability_and_stock_adapter()
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _run_overlap_case(high_offer_kind: int, expect_high_winner: bool) -> bool:
	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	current_scene = gym
	await physics_frame
	var player := gym.get_node("Player") as ChibiPlayer
	var runner := player.get_node("StationInteractor") as ChibiStationInteractor
	runner.release_active_station()
	player.travel_to(Transform3D(Basis.IDENTITY, OPEN_DECK))
	runner.set_perch_hold_override(true)
	player.chibi.velocity = Vector3.ZERO
	runner.swing_cooldown = 0.0
	var anchor := player.chibi.global_position + Vector3.UP * 3.35
	var high: ParkourRopeSwingCapability
	match high_offer_kind:
		1:
			high = RejectingSwingCapability.new()
		2:
			high = StaleSwingCapability.new()
		_:
			high = ParkourRopeSwingCapability.new()
	high.name = "HigherPrioritySwing"
	high.priority = 100
	var low := ParkourRopeSwingCapability.new()
	low.name = "LowerPrioritySwing"
	low.priority = 0
	_add_swing_host(gym, "HighSwingStructure", anchor, high)
	_add_swing_host(gym, "LowSwingStructure", anchor, low)

	var selected := false
	for _frame in 12:
		await physics_frame
		if runner.get_active_mode() == ParkourStationOffer.Mode.ROPE_SWING:
			var expected := high if expect_high_winner else low
			selected = runner.get_active_support() == expected and expected.is_ridden
			break
	gym.queue_free()
	current_scene = null
	await process_frame
	return selected


func _test_standalone_capability_and_stock_adapter() -> void:
	var fixture_scene := Node3D.new()
	fixture_scene.name = "StandaloneSwingCapabilityFixture"
	root.add_child(fixture_scene)
	current_scene = fixture_scene
	var structure := StaticBody3D.new()
	structure.name = "OrdinarySwingSupport"
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 0.10, 0.65)
	collision.shape = shape
	structure.add_child(collision)
	var capability := ParkourRopeSwingCapability.new()
	structure.add_child(capability)
	fixture_scene.add_child(structure)
	var stock_root := ParkourRopeSwing.new()
	stock_root.position = Vector3(8.0, 0.0, 0.0)
	fixture_scene.add_child(stock_root)
	await physics_frame
	var trigger := capability.get_node_or_null("Handle/GrabTrigger") as Area3D
	var stock_trigger := stock_root.get_node_or_null("Handle/GrabTrigger") as Area3D
	_check(trigger != null and trigger.monitoring and capability._cable != null
		and capability.resolved_support_body() == structure,
		"A swing capability attaches to ordinary collision geometry with its own trigger and cable")
	_check(stock_root is ParkourRopeSwingCapability and stock_trigger != null
		and stock_root._cable != null,
		"The stock swing root inherits the reusable capability implementation")
	var scoring_contact := ParkourStationContact.new()
	scoring_contact.capsule_center = capability.get_swing_connector_world() + Vector3.RIGHT * 0.30
	var scoring_offer := capability.make_swing_offer(scoring_contact)
	_check(scoring_offer != null and scoring_offer.mode == ParkourStationOffer.Mode.ROPE_SWING
		and scoring_offer.target.is_equal_approx(capability.get_swing_connector_world())
		and is_equal_approx(scoring_offer.score, -0.30),
		"A swing offer targets and scores its sampled hand connector")
	var connector_before := capability.get_swing_connector_world()
	capability.set_swing_ridden(true)
	capability.set_swing_ridden_pose(
		capability.global_position + Vector3(0.25, -2.35, 0.10), Vector3.FORWARD
	)
	await physics_frame
	_check(capability.get_swing_connector_world().distance_to(connector_before) > 0.10,
		"The standalone capability advances its cable to the rider's driven connector")
	fixture_scene.queue_free()
	current_scene = null
	await process_frame


func _add_swing_host(
	parent: Node,
	node_name: String,
	anchor: Vector3,
	capability: ParkourRopeSwingCapability
) -> void:
	var structure := StaticBody3D.new()
	structure.name = node_name
	structure.position = anchor
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.65, 0.10, 0.65)
	collision.shape = shape
	structure.add_child(collision)
	structure.add_child(capability)
	parent.add_child(structure)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
