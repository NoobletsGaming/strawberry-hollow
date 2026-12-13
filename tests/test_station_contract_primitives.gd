extends "res://tests/sandboxed_test.gd"

## Exercises the reusable offer ordering and scene-scoped capability lifetime.

class FixtureSupport extends ParkourStationSupport:
	var available := true

	func is_available() -> bool:
		return available


class FixtureCapability extends ParkourStationCapability:
	var fixture_support: ParkourStationSupport

	func get_station_support() -> ParkourStationSupport:
		return fixture_support


var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _exercise_fixture()
	# Let queued deletion and references held by the fixture helper settle.
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _exercise_fixture() -> void:
	var fixture_scene := Node3D.new()
	fixture_scene.name = "StationContractFixture"
	root.add_child(fixture_scene)
	current_scene = fixture_scene
	var registry := ParkourStationRegistry.get_for_scene(fixture_scene)
	var second_scene := Node3D.new()
	second_scene.name = fixture_scene.name
	root.add_child(second_scene)
	var second_registry := ParkourStationRegistry.get_for_scene(second_scene)
	var isolated := _add_capability(second_scene, "Isolated", 0)
	await process_frame
	_check(registry == ParkourStationRegistry.get_for_scene(fixture_scene)
		and second_registry != registry and second_registry.get_capabilities() == [isolated]
		and not fixture_scene.has_meta("parkour_station_registry"),
		"Same-named scene instances retain isolated registries without scene metadata")
	second_scene.queue_free()
	await process_frame

	var score_first := _add_capability(fixture_scene, "ScoreFirst", 1)
	var priority_first := _add_capability(fixture_scene, "PriorityFirst", 2)
	var tie_z := _add_capability(fixture_scene, "TieZ", 3)
	var tie_a := _add_capability(fixture_scene, "TieA", 3)
	var case_upper := _add_capability(fixture_scene, "CaseTie", 3)
	var case_lower := _add_capability(fixture_scene, "casetie", 3)
	var invalid := _add_capability(fixture_scene, "Invalid", 99)
	await process_frame
	await _test_support_shape_binding(fixture_scene)

	var contact := ParkourStationContact.new()
	var score_offer := score_first.make_offer(contact, Vector3.ZERO, 100.0)
	var priority_offer := priority_first.make_offer(contact, Vector3.ZERO, -100.0)
	_check(ParkourStationArbitrator.select_winner([score_offer, priority_offer]) == priority_offer,
		"Authored priority sorts ahead of candidate score")

	var tie_z_offer := tie_z.make_offer(contact, Vector3.ZERO, 10.0)
	var tie_a_offer := tie_a.make_offer(contact, Vector3.ZERO, 10.0)
	var tie_forward := ParkourStationArbitrator.select_winner([tie_z_offer, tie_a_offer])
	var tie_reverse := ParkourStationArbitrator.select_winner([tie_a_offer, tie_z_offer])
	_check(tie_forward == tie_a_offer and tie_reverse == tie_a_offer,
		"Equal-priority and equal-score offers use their stable scene key")

	var case_upper_offer := case_upper.make_offer(contact, Vector3.ZERO, 10.0)
	var case_lower_offer := case_lower.make_offer(contact, Vector3.ZERO, 10.0)
	var case_input_reversed := ParkourStationArbitrator.select_winner([case_lower_offer, case_upper_offer])
	var case_input_forward := ParkourStationArbitrator.select_winner([case_upper_offer, case_lower_offer])
	_check(case_input_reversed == case_upper_offer and case_input_forward == case_upper_offer,
		"Stable keys that differ only by case still have deterministic order")
	var first_registered_winner := ParkourStationArbitrator.select_winner(
		_case_offers_in_registry_order(registry, contact))
	fixture_scene.remove_child(case_upper)
	await process_frame
	fixture_scene.add_child(case_upper)
	await process_frame
	var reordered_winner := ParkourStationArbitrator.select_winner(
		_case_offers_in_registry_order(registry, contact))
	_check(first_registered_winner.source == case_upper and reordered_winner.source == case_upper,
		"Registration order changes do not affect case-distinct stable-key selection")

	var invalid_support := invalid.fixture_support as FixtureSupport
	var invalid_offer := invalid.make_offer(contact, Vector3.ZERO, 1000.0)
	invalid_support.available = false
	_check(ParkourStationArbitrator.select_winner([invalid_offer, priority_offer]) == priority_offer,
		"An unavailable high-ranked offer does not mask a valid offer")
	await _test_offer_registration(registry, fixture_scene, score_first, priority_first)

	var capability_count := registry.get_capabilities().size()
	registry.register_capability(tie_a)
	_check(registry.get_capabilities().size() == capability_count,
		"A capability registers once with its scene-scoped registry")

	var removed := _add_capability(fixture_scene, "Removed", 20)
	await process_frame
	var removed_offer := removed.make_offer(contact)
	fixture_scene.remove_child(removed)
	await process_frame
	_check(not registry.get_capabilities().has(removed)
		and ParkourStationArbitrator.select_winner([removed_offer, priority_offer]) == priority_offer,
		"A removed capability unregisters and its stale offer cannot win")
	fixture_scene.add_child(removed)
	await process_frame
	_check(registry.get_capabilities().count(removed) == 1,
		"Re-adding a capability registers it once again")
	fixture_scene.remove_child(removed)
	removed.queue_free()

	var old_registry := registry
	current_scene = null
	fixture_scene.queue_free()
	await process_frame
	_check(old_registry.get_capabilities().is_empty(), "Scene exit clears its registry's capability lifetime")


func _test_offer_registration(
	registry: ParkourStationRegistry,
	scene: Node3D,
	first_source: FixtureCapability,
	second_source: FixtureCapability
) -> void:
	var actor := Node3D.new()
	actor.name = "OfferActor"
	scene.add_child(actor)
	var physics_frame := Engine.get_physics_frames()
	var contact := ParkourStationContact.new()
	contact.physics_frame = physics_frame
	var first_offer := first_source.make_offer(contact)
	var repeated_contact := ParkourStationContact.new()
	repeated_contact.physics_frame = physics_frame
	var repeated_offer := first_source.make_offer(repeated_contact, Vector3.RIGHT)
	var second_source_offer := second_source.make_offer(contact)
	var accepted_first := registry.register_offer(actor, first_offer)
	var accepted_repeat := registry.register_offer(actor, repeated_offer)
	var accepted_second_source := registry.register_offer(actor, second_source_offer)
	var batch := registry.take_offers_for_actor(actor, physics_frame)
	_check(accepted_first and accepted_repeat and accepted_second_source and batch.size() == 2,
		"Repeated same-source contacts collapse while distinct capabilities remain candidates")
	_check(registry.take_offers_for_actor(actor, physics_frame).is_empty(),
		"An actor's current-frame offer batch is consumed only once")
	var stale_contact := ParkourStationContact.new()
	stale_contact.physics_frame = physics_frame - 1
	var stale_offer := first_source.make_offer(stale_contact)
	_check(not registry.register_offer(actor, stale_offer),
		"A stale contact cannot enter the current-frame batch")
	actor.queue_free()
	await process_frame


func _add_capability(scene: Node, node_name: String, priority: int) -> FixtureCapability:
	var capability := FixtureCapability.new()
	capability.name = node_name
	capability.priority = priority
	var support := FixtureSupport.new()
	capability.fixture_support = support
	capability.add_child(support)
	scene.add_child(capability)
	return capability


func _test_support_shape_binding(scene: Node) -> void:
	var body := StaticBody3D.new()
	body.name = "SupportShapeFixture"
	var shape_a := CollisionShape3D.new()
	shape_a.name = "ContactA"
	shape_a.shape = BoxShape3D.new()
	var shape_b := CollisionShape3D.new()
	shape_b.name = "ContactB"
	shape_b.shape = SphereShape3D.new()
	body.add_child(shape_a)
	body.add_child(shape_b)
	var any_shape := _add_body_capability(body, "AnySupportShape", null)
	var exact_shape := _add_body_capability(body, "ExactSupportShape", shape_a)
	scene.add_child(body)
	await process_frame
	var shape_a_index := _shape_index_for(body, shape_a)
	var shape_b_index := _shape_index_for(body, shape_b)
	_check(any_shape.has_valid_support_collision()
		and any_shape.owns_support_contact(body, shape_a_index)
		and any_shape.owns_support_contact(body, shape_b_index),
		"Omitting Support Shape accepts contacts from any enabled shape on its body")
	_check(exact_shape.has_valid_support_collision()
		and exact_shape.owns_support_contact(body, shape_a_index)
		and not exact_shape.owns_support_contact(body, shape_b_index),
		"An assigned Support Shape accepts only that shape on the body")
	shape_a.disabled = true
	_check(not exact_shape.refresh_support_collision() and any_shape.refresh_support_collision(),
		"A disabled selected shape invalidates only the capability that selected it")
	var other_body := StaticBody3D.new()
	_check(not exact_shape.owns_support_contact(other_body, shape_a_index),
		"A capability rejects a contact from a different physics body")
	other_body.free()
	body.queue_free()
	await process_frame


func _add_body_capability(
	body: StaticBody3D, node_name: String, selected_shape: CollisionShape3D
) -> FixtureCapability:
	var capability := FixtureCapability.new()
	capability.name = node_name
	capability.support_body = body
	capability.support_shape = selected_shape
	var support := FixtureSupport.new()
	capability.fixture_support = support
	capability.add_child(support)
	body.add_child(capability)
	return capability


func _shape_index_for(body: CollisionObject3D, shape: CollisionShape3D) -> int:
	for owner_id in body.get_shape_owners():
		if body.shape_owner_get_owner(owner_id) != shape:
			continue
		if body.shape_owner_get_shape_count(owner_id) > 0:
			return body.shape_owner_get_shape_index(owner_id, 0)
	return -1


func _case_offers_in_registry_order(
	registry: ParkourStationRegistry,
	contact: ParkourStationContact
) -> Array[ParkourStationOffer]:
	var offers: Array[ParkourStationOffer] = []
	for node in registry.get_capabilities():
		var capability := node as FixtureCapability
		if capability != null and capability.name.to_lower() == "casetie":
			offers.append(capability.make_offer(contact, Vector3.ZERO, 10.0))
	return offers


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
