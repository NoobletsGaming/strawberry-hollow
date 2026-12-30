extends "res://tests/sandboxed_test.gd"
## Third-request acting must leave the player's movement and pose clean.

const OPEN := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	scene._on_ride_finished()
	scene.advance(7.1)
	var pivot := scene.runner.get_node_or_null("VisualPivot") as Node3D
	_check(pivot != null, "The player has a visual pivot")
	if pivot:
		var near: Vector3 = scene.stage.mother.global_position + Vector3(-0.7, 0.01, 0.0)
		scene.set_player_position(near)
		var towards: Vector3 = scene.stage.mother.global_position - near
		scene.runner.rotation.y = atan2(-towards.x, -towards.z)
		for i in 3:
			scene.request_enter()
			scene.advance(0.9 if i < 2 else 0.30)
		var lean: Vector3 = scene.runner.global_basis * (pivot.basis * Vector3.UP) - Vector3.UP
		lean.y = 0.0
		towards.y = 0.0
		_check(lean.length() > 0.045 and lean.normalized().dot(towards.normalized()) > 0.95,
			"The third request leans the visual body towards Mum")
		var position_before: Vector3 = scene.runner.global_position
		scene.runner.velocity = Vector3(1.0, 0.0, 0.0)
		scene._update_stage()
		_check(is_zero_approx(pivot.rotation.x) and scene.runner.global_position.is_equal_approx(position_before),
			"Movement releases the lean without changing collision position")
		scene.runner.velocity = Vector3.ZERO
		scene._change_phase(&"photo")
		scene._update_stage()
		_check(is_zero_approx(pivot.rotation.x), "The photo begins with a clean pivot")
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	print("MOVING DAY TUG LEAN ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
