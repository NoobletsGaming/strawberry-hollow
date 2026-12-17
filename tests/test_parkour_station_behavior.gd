extends "res://tests/sandboxed_test.gd"

## Exercise the coordinator with an independently registered behavior.

class ProbeBehavior extends ParkourStationBehavior:
	var allow_entry := true
	var allow_commit := true
	var commits := 0
	var exits := 0
	var updates := 0
	var ticks := 0
	var after_ticks := 0
	var resets := 0
	var inputs := 0
	var clears := 0

	func evaluate(_offer: ParkourStationOffer) -> ParkourStationEntryResult:
		return ParkourStationEntryResult.accept() if allow_entry else ParkourStationEntryResult.reject(&"probe_rejected")

	func enter(_offer: ParkourStationOffer) -> bool:
		return allow_commit

	func committed(_support: ParkourStationSupport) -> void:
		commits += 1

	func update(_delta: float, support: ParkourStationSupport) -> void:
		updates += 1
		if support == null:
			request_release(&"support_lost")

	func exit(_reason: StringName, _support: ParkourStationSupport) -> void:
		exits += 1

	func movement_mode() -> StringName:
		return &"Probe"

	func tick_cooldown(_delta: float) -> void:
		ticks += 1

	func after_motion(_delta: float) -> void:
		after_ticks += 1

	func handle_input(_event: InputEvent) -> void:
		inputs += 1

	func clear_input() -> void:
		clears += 1

	func reset() -> void:
		resets += 1


class ProbeCapability extends ParkourStationCapability:
	func get_station_mode() -> ParkourStationOffer.Mode:
		return ParkourStationOffer.Mode.TRAMPOLINE


var failures := 0
var entered := 0
var released := 0
var rejected := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", message)


func _run() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	current_scene = scene
	var character := preload("res://addons/sh_character/sh_character_3d.tscn").instantiate() as ShCharacter3D
	scene.add_child(character)
	character.set_physics_process(false)
	var interactor := ParkourStationInteractor.new()
	var probe := ProbeBehavior.new()
	_check(interactor.register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, probe, true), "replace default")
	var perch_probe := ProbeBehavior.new()
	_check(interactor.register_behavior(ParkourStationOffer.Mode.PERCH, perch_probe, true), "replace perch")
	var other := ParkourStationInteractor.new()
	_check(not other.register_behavior(ParkourStationOffer.Mode.TRAMPOLINE, probe, true), "behavior cannot be shared")
	other.free()
	character.add_child(interactor)
	interactor.set_physics_process(false)
	interactor.station_entered.connect(func(_mode, _support): entered += 1)
	interactor.station_released.connect(func(_mode, _reason): released += 1)
	interactor.station_offer_rejected.connect(func(_offer, _reason): rejected += 1)
	var capability := ProbeCapability.new()
	scene.add_child(capability)
	await physics_frame
	var contact := interactor.capture_station_contact()
	var offer := capability.make_offer(contact)
	probe.allow_entry = false
	_check(not interactor.evaluate_station_offer(offer).accepted and probe.commits == 0, "evaluation has no effects")
	probe.allow_entry = true
	probe.allow_commit = false
	_check(not interactor.request_station_entry(offer).accepted and not interactor.has_active_station()
		and entered == 0 and released == 0, "failed commit leaves no session")
	probe.allow_commit = true
	_check(interactor.request_station_entry(offer).accepted and entered == 1 and probe.commits == 1, "commit after failed attempt")
	_check(not interactor.request_station_entry(offer).accepted, "duplicate entry rejected")
	var stale_release := probe._release_callback
	interactor._physics_process(0.016)
	_check(probe.updates == 1 and probe.ticks == 1 and probe.after_ticks == 1, "update and post-motion routed once")
	var shift := InputEventKey.new()
	shift.physical_keycode = KEY_SHIFT
	shift.location = KEY_LOCATION_LEFT
	shift.pressed = true
	interactor._input(shift)
	_check(interactor.is_grip_hold_pressed(), "shared grip survives perch replacement")
	interactor._notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(not interactor.is_grip_hold_pressed(), "focus loss clears shared grip")
	_check(probe.inputs == 1 and probe.clears == 1 and perch_probe.inputs == 1
		and perch_probe.clears == 1, "input and focus routed once")
	_check(interactor.release_active_station() and not interactor.release_active_station()
		and released == 1 and probe.exits == 1, "release exactly once")
	await physics_frame
	offer = capability.make_offer(interactor.capture_station_contact())
	_check(interactor.request_station_entry(offer).accepted, "re-entry")
	if stale_release.is_valid():
		stale_release.call(&"stale")
	_check(interactor.has_active_station() and released == 1, "old session cannot release new session")
	capability.queue_free()
	interactor._physics_process(0.016)
	_check(not interactor.has_active_station() and released == 2 and probe.exits == 2, "removed support releases")
	_check(rejected >= 2, "rejections reported")
	current_scene = null
	scene.free()
	offer = null
	contact = null
	probe = null
	await process_frame
	print("=== PARKOUR STATION BEHAVIOR: %d failures ===" % failures)
	quit(1 if failures else 0)
