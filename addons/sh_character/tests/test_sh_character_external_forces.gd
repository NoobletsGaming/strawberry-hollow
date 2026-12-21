extends "res://tests/sandboxed_test.gd"

const CHARACTER_SCENE := preload("res://addons/sh_character/sh_character_3d.tscn")
const DT := 1.0 / 60.0

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_speed_cap()
	await _test_drift_velocity()
	await _test_external_velocity_collision()
	if _failures.is_empty():
		print("PASS sh_character external forces")
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _test_speed_cap() -> void:
	var rig := _build_floor_rig()
	var character: ShCharacter3D = rig.character
	await _step_ticks(8)
	_check(character.snapshot().grounded, "character should ground on floor before speed cap test")

	_check(not character.set_external_speed_cap(-1.0), "negative speed cap should be rejected")
	_check(not character.set_external_speed_cap(NAN), "NaN speed cap should be rejected")
	_check(character.set_external_speed_cap(1.6), "valid positive speed cap should be accepted")
	_check(is_equal_approx(character.get_external_speed_cap(), 1.6), "speed cap getter should match")

	for _tick in 45:
		character.set_intent(Vector3.FORWARD, false, false)
		await physics_frame
	var capped_speed := character.snapshot().speed
	_check(capped_speed > 1.2 and capped_speed <= 1.75, "grounded speed should respect 1.6 m/s cap, got %.3f" % capped_speed)

	character.clear_external_speed_cap()
	_check(character.get_external_speed_cap() == INF, "clear_external_speed_cap should restore INF")
	for _tick in 45:
		character.set_intent(Vector3.FORWARD, false, false)
		await physics_frame
	var uncapped_speed := character.snapshot().speed
	_check(uncapped_speed > 4.0, "clearing speed cap should restore jog speed, got %.3f" % uncapped_speed)

	character.set_external_speed_cap(1.5)
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0)))
	_check(character.get_external_speed_cap() == INF, "reset_to should clear external speed cap")
	rig.root.queue_free()
	await process_frame


func _test_drift_velocity() -> void:
	var rig := _build_floor_rig()
	var character: ShCharacter3D = rig.character
	await _step_ticks(8)
	var start_x := character.global_position.x

	_check(not character.set_external_drift_velocity(Vector3(NAN, 0.0, 0.0)), "non-finite drift should be rejected")
	_check(character.set_external_drift_velocity(Vector3(1.5, 4.0, 0.0)), "finite drift should be accepted")
	_check(is_equal_approx(character.get_external_drift_velocity().y, 0.0), "drift should drop vertical component")

	for _tick in 30:
		character.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(character.global_position.x - start_x > 0.35, "idle character should drift along +X")

	character.clear_external_drift_velocity()
	_check(character.get_external_drift_velocity().is_zero_approx(), "clear_external_drift_velocity should zero drift")
	for _tick in 30:
		character.set_intent(Vector3.ZERO, false, false)
		await physics_frame
	_check(character.snapshot().speed < 0.05, "clearing drift should let character settle to rest")

	character.set_external_drift_velocity(Vector3(2.0, 0.0, 0.0))
	character.reset_to(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.2, 0.0)))
	_check(character.get_external_drift_velocity().is_zero_approx(), "reset_to should clear drift")
	rig.root.queue_free()
	await process_frame


func _test_external_velocity_collision() -> void:
	var rig := _build_floor_rig()
	var character: ShCharacter3D = rig.character

	# Place a solid wall at z = -1.5 so move_and_slide() blocks forward external velocity.
	var wall := StaticBody3D.new()
	var wall_shape := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(6.0, 4.0, 0.5)
	wall_shape.shape = wall_box
	wall.add_child(wall_shape)
	wall.position = Vector3(0.0, 2.0, -1.5)
	rig.root.add_child(wall)
	await _step_ticks(6)

	_check(not character.step_external_velocity(Vector3.FORWARD), "step_external_velocity should reject outside external control")
	_check(character.begin_external_control(false), "begin_external_control should succeed")
	_check(not character.step_external_velocity(Vector3(INF, 0.0, 0.0)), "non-finite external velocity should be rejected")

	for _tick in 40:
		_check(character.step_external_velocity(Vector3(0.0, 0.0, -4.0), Vector3.FORWARD, false), "step_external_velocity should accept finite vector")
		await physics_frame

	# Wall near face is at z = -1.25; capsule radius is 0.34 so character must stop before z = -1.25.
	_check(character.global_position.z > -1.20, "step_external_velocity should respect wall collision, z=%.3f" % character.global_position.z)
	_check(character.end_external_control(Vector3.ZERO), "end_external_control should succeed")
	rig.root.queue_free()
	await process_frame


func _build_floor_rig() -> Dictionary:
	var root := Node3D.new()
	self.root.add_child(root)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(24.0, 1.0, 24.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(floor_body)

	var character := CHARACTER_SCENE.instantiate() as ShCharacter3D
	character.position = Vector3(0.0, 0.1, 0.0)
	root.add_child(character)
	return {"root": root, "character": character}


func _step_ticks(count: int) -> void:
	for _i in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
