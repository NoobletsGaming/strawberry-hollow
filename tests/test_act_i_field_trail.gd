extends "res://tests/sandboxed_test.gd"
## The invitation survives a home detour and the same log works both ways.

const OPENING := preload("res://levels/act_i/opening.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _step(scene: Node, seconds: float) -> void:
	var remaining := seconds
	while remaining > 0.00001:
		var delta := minf(remaining, 0.05)
		scene.call("advance", delta)
		remaining -= delta

func _run() -> void:
	var scene: Node = OPENING.instantiate()
	scene.set("automatic", false)
	root.add_child(scene)
	current_scene = scene
	_step(scene, 57.2)
	for _i in 3:
		scene.call("request_enter")
		_step(scene, 1.5)
	_step(scene, 20)
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_home_box")
	_step(scene, 6)
	scene.call("set_player_position", Vector3(3, 0.12, -1))
	_step(scene, 0.2)
	_step(scene, 36)
	scene.call("set_player_position", Vector3(1.65, 3.1, -1.68))
	scene.call("request_interaction", &"trainers")
	scene.call("request_interaction", &"scarf")
	_step(scene, 2)
	scene.call("set_player_position", Vector3(3, 0.12, -1))
	scene.call("request_interaction", &"door")
	scene.call("set_player_position", Vector3(3, 0.12, 3))
	_step(scene, 0.2)
	var trail: Node = scene.get("trail")
	_check(scene.get("phase") == &"departed", "Porch hands movement to the park")
	scene.call("set_player_position", Vector3(65, 0.15, 5))
	_step(scene, 1)
	_check(bool(trail.get("inviting")) and not bool(trail.get("objective_visible")),
		"Butterfly approaches before the objective")
	_step(scene, 2.5)
	_check(bool(trail.get("invited")) and int(trail.get("invitation_count")) == 1,
		"Invitation appears once")
	scene.call("set_player_position", Vector3(4.2, 3.1, -2))
	_step(scene, 10)
	var butterfly: Node3D = trail.get("butterfly")
	_check(butterfly.global_position.distance_to(Vector3(5.6, 4.3, -2)) < 0.5,
		"Visitor waits outside the bedroom window")
	scene.call("set_player_position", Vector3(65, 0.15, 5))
	_step(scene, 3)
	_check(int(trail.get("invitation_count")) == 1 and bool(trail.get("objective_visible")),
		"Returning keeps the same invitation")
	var forward := Vector3(0.894427, 0, -0.447214)
	scene.call("set_player_position", Vector3(115, 0.12, -2) - forward * 1.6)
	_check(bool(scene.call("request_interaction", &"log")), "Log can be climbed from the approach")
	_step(scene, 2)
	var runner: Node3D = scene.get("runner")
	_check(scene.get("phase") == &"departed" and bool(trail.get("dirt"))
		and int(trail.get("log_count")) == 1
		and (runner.global_position - Vector3(115, 0, -2)).dot(forward) > 1.4,
		"Climb crosses the crown and leaves a scuff")
	scene.call("set_player_position", Vector3(115, 0.12, -2) + forward * 1.6)
	_check(bool(scene.call("request_interaction", &"log")), "Log can be climbed on the return")
	_step(scene, 2)
	_check(int(trail.get("log_count")) == 2 and bool(trail.get("dirt")), "Return preserves dirt")
	scene.call("set_player_position", Vector3(211, 0.1, -79))
	_step(scene, 0.05)
	_check(scene.get("phase") == &"bank" and not bool(trail.get("objective_visible")),
		"Slip clears the objective and hands off to the bank")
	scene.call("replay")
	_check(scene.get("phase") == &"ride" and not bool(trail.get("invited"))
		and not bool(trail.get("dirt")) and int(trail.get("invitation_count")) == 0,
		"Replay resets invitation and trail")
	scene.queue_free()
	for _i in 3:
		await process_frame
	print("ACT_I_FIELD_TRAIL ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
