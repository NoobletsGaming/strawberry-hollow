extends "res://tests/sandboxed_test.gd"

## The game read view follows the live Adaptive body and optional water provider.

const PLAYER := preload("res://features/character/chibi_player.tscn")
var failures := 0
var water_state := {"in_water": false, "swimming": false}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var player := PLAYER.instantiate() as ChibiPlayer
	var view := player.get_read_view()
	_expect(view != null and not view.is_available(), "Detached actor is unavailable")
	_expect(view.get_world_position() == Vector3.ZERO, "Unavailable position is neutral")
	_expect(view.get_interpolated_world_transform() == Transform3D.IDENTITY, "Unavailable transform is identity")
	_expect(view.get_capsule_center_world() == Vector3.ZERO and not view.is_grounded(), "Unavailable body has no contact")
	_expect(is_zero_approx(view.get_planar_speed()) and view.get_movement_mode().is_empty()
		and not view.has_active_water(), "Unavailable telemetry is neutral")

	root.add_child(player)
	await physics_frame
	var body := player.chibi
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(2, 3, -4)))
	_expect(view == player.get_read_view() and view.is_available(), "Player caches a live view")
	_expect(view.get_world_position() == body.global_position, "Position follows the body")
	_expect(view.get_interpolated_world_transform().is_equal_approx(body.get_global_transform_interpolated()),
		"Interpolated transform follows the body")
	_expect(view.get_capsule_center_world().is_equal_approx(body.get_capsule_center_world()), "Capsule center follows the body")
	_expect(view.is_grounded() == body.snapshot().grounded, "Ground contact follows the motor")
	_expect(is_equal_approx(view.get_planar_speed(), body.snapshot().speed), "Speed follows the motor")
	_expect(view.get_movement_mode() == String(body.get_locomotion_state_key()), "Mode follows the motor")
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(-1, 5, 7)))
	_expect(view.get_world_position() == body.global_position, "Position updates after travel")
	view.set_water_state_provider(func() -> Dictionary: return water_state)
	water_state = {"in_water": true, "swimming": true}
	_expect(view.has_active_water() and view.get_movement_mode() == "PoolSwim", "Water provider reports swimming")
	water_state = {"in_water": false, "swimming": false}
	_expect(not view.has_active_water() and view.get_movement_mode() == String(body.get_locomotion_state_key()),
		"Water provider clears the swim mode")
	root.remove_child(player)
	_expect(not view.is_available() and view.get_world_position() == Vector3.ZERO, "Detached view becomes neutral")
	player.free()
	_expect(not view.is_available() and view.get_movement_mode().is_empty(), "Destroyed body leaves a neutral view")
	quit(1 if failures else 0)


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)
