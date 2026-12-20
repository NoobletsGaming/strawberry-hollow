extends "res://tests/sandboxed_test.gd"

## Covers capability configuration, support lifetime, and active release/reentry.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const OPEN_DECK := Vector3(4.0, 0.08, 21.0)

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_configuration_and_transform_guards()
	await _test_balance_support_lifetime()
	await _test_swing_disable_and_reentry()
	await process_frame
	await process_frame
	quit(1 if _failures > 0 else 0)


func _test_configuration_and_transform_guards() -> void:
	var fixture := Node3D.new()
	fixture.name = "StationCapabilityValidationFixture"
	root.add_child(fixture)
	current_scene = fixture

	var perch := ParkourPerchCapability.new()
	var perch_body := _add_body(fixture, "PerchBody", Vector3.ZERO, perch)
	var trampoline := ParkourTrampolineCapability.new()
	var trampoline_body := _add_body(fixture, "TrampolineBody", Vector3(4.0, 0.0, 0.0), trampoline)
	var beam := ParkourBalanceBeamCapability.new()
	var beam_body := _add_body(fixture, "BeamBody", Vector3(8.0, 0.0, 0.0), beam)

	var anchor_a := Marker3D.new()
	anchor_a.name = "RopeAnchorA"
	anchor_a.position = Vector3(12.0, 0.0, 0.0)
	fixture.add_child(anchor_a)
	var anchor_b := Marker3D.new()
	anchor_b.name = "RopeAnchorB"
	anchor_b.position = Vector3(12.0, 0.0, -4.0)
	fixture.add_child(anchor_b)
	var balance_rope := ParkourBalanceRopeCapability.new()
	balance_rope.ordered_post_paths = [NodePath("../../RopeAnchorA"), NodePath("../../RopeAnchorB")]
	var rope_body := _add_body(fixture, "BalanceRopeBody", Vector3(12.0, 0.0, 0.0), balance_rope)

	var line := ParkourLineCapability.new()
	fixture.add_child(line)
	var swing := ParkourRopeSwingCapability.new()
	fixture.add_child(swing)
	await physics_frame

	var capabilities: Array[ParkourStationCapability] = [
		perch, trampoline, beam, balance_rope, line, swing,
	]
	for capability in capabilities:
		_check(capability.is_available(), "%s starts available with valid Inspector configuration." % capability.get_class())
		capability.scale = Vector3(1.5, 1.0, 1.0)
		_check(not capability.is_available(), "%s rejects nonunit scale." % capability.get_class())
		_check(_warning_text(capability).contains("unit scale"),
			"%s reports its scale constraint in Inspector warnings." % capability.get_class())
		capability.scale = Vector3.ONE
		capability.rotation.x = 0.15
		var is_swing := capability == swing
		_check(capability.is_available() == is_swing,
			"%s accepts only its supported upright orientation." % capability.get_class())
		capability.rotation = Vector3.ZERO

	var old_radius := perch.usable_radius
	perch.usable_radius = 0.0
	_check(not perch.is_available() and _warning_text(perch).contains("Usable Radius"),
		"Perch rejects and reports an invalid usable radius.")
	perch.usable_radius = old_radius

	var old_bounce := trampoline.base_bounce_velocity
	trampoline.base_bounce_velocity = INF
	_check(not trampoline.is_available() and _warning_text(trampoline).contains("Base Bounce Velocity"),
		"Trampoline rejects and reports a nonfinite bounce velocity.")
	trampoline.base_bounce_velocity = old_bounce

	var old_beam_radius := beam.beam_radius
	beam.beam_radius = 0.0
	_check(not beam.is_available() and _warning_text(beam).contains("Beam Radius"),
		"Balance beam rejects and reports a zero beam radius.")
	beam.beam_radius = old_beam_radius

	var old_rope_radius := balance_rope.rope_radius
	balance_rope.rope_radius = 0.0
	_check(not balance_rope.is_available() and _warning_text(balance_rope).contains("Rope radius"),
		"Balance rope rejects and reports a zero rope radius.")
	balance_rope.rope_radius = old_rope_radius

	var old_line_offset := line.end_offset
	line.end_offset = Vector3.UP * 3.0
	_check(not line.is_available() and _warning_text(line).contains("horizontal travel"),
		"Line rejects and reports an unsupported vertical-only route.")
	line.end_offset = old_line_offset

	var old_swing_length := swing.rope_length
	swing.rope_length = INF
	_check(not swing.is_available() and swing.make_swing_offer(ParkourStationContact.new()) == null
		and _warning_text(swing).contains("Rope Length"),
		"Swing rejects and reports a nonfinite rope length without making an offer.")
	swing.rope_length = old_swing_length
	var old_angle := swing.max_swing_angle_deg
	swing.max_swing_angle_deg = 90.0
	_check(not swing.is_available() and _warning_text(swing).contains("Maximum Swing Angle"),
		"Swing rejects and reports a 90 degree maximum angle.")
	swing.max_swing_angle_deg = old_angle

	_check(not _warning_text(line).contains("Assign Support Body")
		and not _warning_text(swing).contains("Assign Support Body"),
		"Airborne line and swing triggers do not warn about a missing support body.")
	var actor := Node3D.new()
	fixture.add_child(actor)
	var queued_source := ParkourStationCapability.new()
	fixture.add_child(queued_source)
	var queued_contact := ParkourStationContact.new()
	queued_contact.physics_frame = Engine.get_physics_frames()
	var queued_offer := queued_source.make_offer(queued_contact)
	var registry := ParkourStationRegistry.get_for_scene(fixture)
	var queued_offer_registered := registry.register_offer(actor, queued_offer)
	queued_source.queue_free()
	var queued_offers := registry.take_offers_for_actor(actor, Engine.get_physics_frames())
	_check(queued_offer_registered and queued_offers.is_empty(),
		"The actor resolver discards an offer whose source is queued for deletion.")
	actor.queue_free()

	var stock_pole := ParkourPole.new()
	fixture.add_child(stock_pole)
	var stock_trampoline := ParkourTrampoline.new()
	fixture.add_child(stock_trampoline)
	await physics_frame
	_check(not _warning_text(stock_pole).contains("Assign Support Body")
		and not _warning_text(stock_trampoline).contains("Assign Support Body"),
		"Stock pole and trampoline roots are exempt from missing-body warnings.")

	_check(perch_body.get_child_count() > 1 and trampoline_body.get_child_count() > 1
		and beam_body.get_child_count() > 1 and rope_body.get_child_count() > 1,
		"All collision-backed capabilities retain their authored support bodies.")
	fixture.queue_free()
	current_scene = null
	await process_frame


func _test_balance_support_lifetime() -> void:
	var fixture := Node3D.new()
	fixture.name = "BalanceCapabilityLifetimeFixture"
	root.add_child(fixture)
	current_scene = fixture
	var body := _new_body("ExternalBalanceBody", Vector3.ZERO)
	fixture.add_child(body)
	var capability := ParkourBalanceBeamCapability.new()
	capability.support_body = body
	fixture.add_child(capability)
	await physics_frame
	_check(capability.is_available(), "Balance capability binds an explicit support body.")
	capability.enabled = false
	_check(not capability.is_available(), "Disabling balance support makes it unavailable immediately.")
	capability.enabled = true
	fixture.remove_child(body)
	_check(not capability.is_available(), "Removing the support body cancels balance availability.")
	fixture.add_child(body)
	await physics_frame
	_check(capability.is_available(), "Readding a live support body restores balance availability.")
	var collision := body.get_node("CollisionShape3D") as CollisionShape3D
	collision.disabled = true
	_check(not capability.is_available(), "Disabling the selected body collision invalidates balance support.")
	collision.disabled = false
	_check(capability.is_available(), "Reenabling body collision restores balance support.")
	fixture.queue_free()
	current_scene = null
	await process_frame


func _test_swing_disable_and_reentry() -> void:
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
	await physics_frame
	var anchor := player.chibi.global_position + Vector3.UP * 3.35
	var swing := ParkourRopeSwingCapability.new()
	var swing_host := _add_body(gym, "LifecycleSwingHost", anchor, swing)
	var entered := await _wait_for_swing(runner, 24)
	_check(entered and swing.is_ridden, "A valid swing can be entered before support is disabled.")
	if entered:
		swing.enabled = false
		await physics_frame
		_check(runner.get_active_mode() != ParkourStationOffer.Mode.ROPE_SWING and not swing.is_ridden,
			"Disabling an active swing releases the rider on the next physics tick.")
		swing.enabled = true
		runner.release_active_station()
		player.travel_to(Transform3D(Basis.IDENTITY, OPEN_DECK))
		runner.swing_cooldown = 0.0
		swing.reset_fixture()
		await physics_frame
		var reentered := await _wait_for_swing(runner, 24)
		_check(reentered and runner.get_active_support() == swing and swing.is_ridden,
			"Reenabling the same swing permits a fresh entry.")
	else:
		_check(false, "The lifecycle swing route must be established to verify cancellation and reentry.")

	runner.clear_perch_hold_override()
	_check(is_instance_valid(swing_host), "The swing remains attached to its ordinary host while toggled.")
	gym.queue_free()
	current_scene = null
	await process_frame
	await process_frame


func _add_body(parent: Node, node_name: String, position: Vector3, capability: ParkourStationCapability) -> StaticBody3D:
	var body := _new_body(node_name, position)
	body.add_child(capability)
	parent.add_child(body)
	return body


func _new_body(node_name: String, position: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = position
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 0.25, 2.0)
	collision.shape = shape
	body.add_child(collision)
	return body


func _wait_for_swing(runner: ChibiStationInteractor, frame_limit: int) -> bool:
	for _frame in frame_limit:
		await physics_frame
		if runner.get_active_mode() == ParkourStationOffer.Mode.ROPE_SWING:
			return true
	return runner.get_active_mode() == ParkourStationOffer.Mode.ROPE_SWING


func _warning_text(node: Node) -> String:
	var warnings := node.call("_get_configuration_warnings") as PackedStringArray
	return "\n".join(warnings)


func _check(condition: bool, description: String) -> void:
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
