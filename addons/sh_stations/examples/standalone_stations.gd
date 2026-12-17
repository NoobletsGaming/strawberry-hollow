extends SceneTree
## Run in a project with sh_stations, sh_character and sh_fsm installed.

class Actor:
	var motor: ShCharacter3D
	var stations: ParkourStationInteractor


var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var world := Node3D.new()
	world.name = "StationExample"
	root.add_child(world)
	current_scene = world

	# A plain body with one capability, then a body offering two capabilities.
	var single := _make_pad(world, "Single", 0.0)
	var multi := _make_pad(world, "Multi", 4.0)
	var single_bounce := _add_bounce(single, 0)
	var multi_bounce := _add_bounce(multi, 10)
	var perch := ParkourPerchCapability.new()
	perch.name = "Perch"
	perch.position.y = 0.1
	multi.add_child(perch)
	perch.priority = 2

	var first := _make_actor(world, Vector3(0.0, 0.02, 0.0))
	var second := _make_actor(world, Vector3(4.0, 0.02, 0.0))
	var receiver := ShPoseReceiver.new()
	first.stations.set_pose_receiver(receiver)
	second.stations.set_grip_pressed(true)
	await physics_frame

	var first_offer := _landing(first, single_bounce)
	var bounce_offer := _landing(second, multi_bounce)
	var perch_offer := _landing(second, perch)
	_check(first_offer != null and bounce_offer != null and perch_offer != null, "capabilities produce offers")
	if failures > 0:
		quit(1)
		return

	_check(second.stations.evaluate_station_offer(bounce_offer).accepted
		and second.stations.evaluate_station_offer(perch_offer).accepted,
		"both overlapping capabilities are eligible")
	var offers: Array[ParkourStationOffer] = [perch_offer, bounce_offer]
	var winner := second.stations.choose_station_offer(offers)
	offers.reverse()
	_check(winner == bounce_offer and second.stations.choose_station_offer(offers) == winner,
		"priority selection is independent of offer order")
	_check(first.stations.request_station_entry(first_offer).accepted, "single capability enters")
	_check(second.stations.request_station_entry(winner).accepted, "multi-capability winner enters")
	_check(first.stations.has_active_station() and second.stations.has_active_station(),
		"both actors own independent sessions")

	# Optional receiver accepts support-local targets without a rig.
	var slot := ShSupportTarget.SLOT_LEFT_HAND
	first.stations.contacts.set_target(slot, single, Transform3D.IDENTITY)
	_check(receiver.slot_token(slot) > 0, "optional contact acquired")
	_check(first.stations.release_active_station(&"cancelled"), "cancel first session")
	_check(receiver.slot_token(slot) == 0 and second.stations.has_active_station(),
		"cancel clears only the first actor's contacts")

	var reset_reasons: Array[StringName] = []
	second.stations.station_released.connect(func(_mode, reason): reset_reasons.append(reason))
	second.motor.reset_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.02, 0.0)))
	_check(not second.stations.has_active_station() and reset_reasons == [&"reset"], "reset releases once")
	var retry := _landing(second, multi_bounce)
	var retried := second.stations.request_station_entry(retry)
	_check(retry != null and retried.accepted, "re-entry after reset: %s" % retried.reason)
	second.stations.release_active_station(&"example_done")

	print("EXAMPLE: stations failures=", failures)
	current_scene = null
	world.queue_free()
	await process_frame
	quit(0 if failures == 0 else 1)


func _make_actor(world: Node3D, at: Vector3) -> Actor:
	var actor := Actor.new()
	actor.motor = (load("res://addons/sh_character/sh_character_3d.tscn") as PackedScene).instantiate() as ShCharacter3D
	actor.motor.position = at
	actor.stations = ParkourStationInteractor.new()
	# Register only the families this game uses, with a fresh behavior per actor.
	_check(actor.stations.register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, ParkourTrampolineBehavior.new()),
		"register trampoline")
	_check(actor.stations.register_behavior(ParkourStationOffer.Mode.PERCH, ParkourPerchBehavior.new()),
		"register perch")
	actor.motor.add_child(actor.stations)
	world.add_child(actor.motor)
	return actor


func _make_pad(world: Node3D, label: String, x: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = Vector3(x, -0.1, 0.0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 0.2, 2.0)
	collision.shape = shape
	body.add_child(collision)
	world.add_child(body)
	return body


func _add_bounce(body: StaticBody3D, priority: int) -> ParkourTrampolineCapability:
	var capability := ParkourTrampolineCapability.new()
	capability.name = "Bounce"
	capability.position.y = 0.1
	capability.priority = priority
	body.add_child(capability)
	return capability


func _landing(actor: Actor, capability: ParkourStationCapability) -> ParkourStationOffer:
	var contact := actor.stations.capture_station_contact(ParkourStationContact.Opportunity.LANDING, -3.0, false)
	return capability.make_landing_offer(contact)
