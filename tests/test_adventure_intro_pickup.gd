extends "res://tests/sandboxed_test.gd"
## Intro and Gym use the normal scene entry and the same pickup adapter.

const INTRO := "res://levels/intro_home/intro_home.tscn"
const GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)


func _run() -> void:
	var identity := root.get_node("AdventureIdentity")
	if not _check_identity(identity):
		quit(1)
		return
	change_scene_to_file(INTRO)
	await scene_changed
	await physics_frame
	var intro := current_scene
	var pickup := intro.get("pickup") as ChibiPickupAdapter
	var item := intro.get_node("StrawberryPickup") as Node3D
	_check(pickup != null and pickup.adventure_record != null, "Intro binds the adventure")
	if pickup == null or pickup.adventure_record == null:
		quit(1)
		return
	var player := intro.get("player") as ChibiPlayer
	player.travel_to(Transform3D(Basis.IDENTITY, item.global_position + Vector3(0, 0.1, 0.5)))
	await physics_frame
	_check(pickup.try_pickup_nearest() == 1, "Collect the reachable strawberry")
	_check(pickup.try_pickup_nearest() == 0 and pickup.inventory.get_quantity(&"strawberry") == 1,
		"The source cannot be claimed twice")
	pickup.hotbar.assign(2, &"strawberry")
	pickup.hotbar.select(2)
	change_scene_to_file(GYM)
	await scene_changed
	await process_frame
	await process_frame
	var gym_session := current_scene.get_node("AdaptiveSession")
	var practice := gym_session.get("pickup_adapter") as ChibiPickupAdapter
	_check(practice != null and practice.adventure_record == null
		and practice.inventory.get_quantity(&"strawberry") == 0,
		"Gym starts with a fresh practice inventory")
	if practice != null:
		practice.inventory.try_add(preload("res://features/items/inventory/strawberry.tres"), 4)
	change_scene_to_file(INTRO)
	await scene_changed
	await process_frame
	await process_frame
	intro = current_scene
	pickup = intro.get("pickup") as ChibiPickupAdapter
	_check(pickup != null and pickup.inventory.get_quantity(&"strawberry") == 1
		and pickup.hotbar.selected_slot == 2 and pickup.hotbar.slots[2] == &"strawberry"
		and not intro.get_node("StrawberryPickup").visible,
		"Returning restores the adventure and leaves the source empty")
	quit(0 if _failures == 0 else 1)


func _check_identity(identity: Node) -> bool:
	var ok := bool(identity.call("select_character", "inventory-test-chibi"))
	_check(ok, "Select an isolated Chibi")
	return ok
