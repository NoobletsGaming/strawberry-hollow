extends "res://tests/sandboxed_test.gd"
## The movers carry, set down and release their loads. The lead reaches Dad.

const STAGE := preload("res://features/act_opening/arrival_stage.gd")
const CREW := preload("res://features/act_opening/moving_crew.gd")
const DOG := preload("res://features/act_opening/street_dog.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var stage := STAGE.new()
	host.add_child(stage)
	_check(stage.mover.get("role") == CREW.LEAD and stage.second_mover.get("role") == CREW.BOX
		and stage.third_mover.get("role") == CREW.BLANKET, "The three workers have distinct roles")
	for carrier in [stage.second_mover, stage.third_mover]:
		_check(carrier.get("shoulders").size() == 2 and carrier.get("ankles").size() == 2,
			"Each carrier has articulated arms and feet")
	stage._carry_worker(stage.second_mover, stage.box_load, 2.0, 0.0, -1.0)
	var in_hands: Vector3 = stage.box_load.global_position
	_check(in_hands.distance_to(stage.second_mover.global_position) < 1.5, "The box travels with its carrier")
	stage._carry_worker(stage.second_mover, stage.box_load, 6.15, 0.0, -1.0)
	var on_porch: Vector3 = stage.box_load.global_position
	_check(on_porch.distance_to(Vector3(2.40, 0.04, 2.15)) < 0.01, "The box reaches its porch spot")
	stage._carry_worker(stage.second_mover, stage.box_load, 8.0, 0.0, -1.0)
	_check(stage.box_load.global_position.is_equal_approx(on_porch), "The box stays after release")
	stage._carry_worker(stage.second_mover, stage.box_load, 9.2, 0.0, -1.0)
	_check(not stage.second_mover.visible, "The carrier clears the doorway")
	stage._carry_worker(stage.third_mover, stage.blanket_load, 6.70, 0.55, 1.0)
	_check(stage.blanket_load.global_position.distance_to(Vector3(3.60, 0.02, 2.15)) < 0.01,
		"The blanket is placed separately")
	for i in 21:
		var bend := float(i) / 20.0
		stage.second_mover.call("pose_at", Vector3.ZERO, Vector3.FORWARD, 0.0, bend)
		for ankle: Node3D in stage.second_mover.get("ankles"):
			_check(absf(ankle.global_position.y - 0.10) < 0.002, "Feet remain grounded during a set-down")
	stage._animate_crew(100.0, &"arrival", 0.0)
	stage._animate_crew(106.8, &"wait", 0.0)
	_check(stage.mover.visible and stage.second_mover.visible, "The lead and carriers remain visible while working")
	stage._animate_crew(111.0, &"wait", 0.0)
	_check(not stage.second_mover.visible and not stage.third_mover.visible, "The doorway clears before the photo")
	var dog := stage.dog
	dog.call("pose_walk", Vector3(2, 0, 1), Vector3.RIGHT, 1.0, 0.25)
	var ring: Vector3 = dog.call("collar_point")
	_check(ring.distance_to(dog.global_position) < 0.6, "The lead clips to the harness")
	stage._place_street_walk(2.0)
	var hand: Vector3 = stage.walker.call("hand_socket", 1)
	_check(stage._lead_handle.global_position.distance_to(hand) < 0.04, "The walker holds the lead")
	var collar: Vector3 = stage.dog.call("collar_point")
	_check(stage._lead[2].global_position.distance_to(collar) < 0.5, "The lead reaches the dog")
	host.queue_free()
	print("MOVING_DAY_CREW ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
