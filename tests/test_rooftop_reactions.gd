extends "res://tests/sandboxed_test.gd"
## Exercise the Adaptive face's automatic movement reactions and manual override.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
var _failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL ", message)

func _run() -> void:
	var gym := GYM.instantiate()
	root.add_child(gym)
	for _tick in 8:
		await physics_frame
	var player := gym.get_node("Player") as ChibiPlayer
	var face = player.chibi.get_node("HeroFace")
	player.travel_to(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.15, 21.0)))
	for _tick in 12:
		await physics_frame
	player.set_touch_actions(true, false)
	var saw_jump := false
	var saw_fall := false
	var saw_landing := false
	for _tick in 120:
		await physics_frame
		var state := player.chibi.snapshot()
		saw_jump = saw_jump or state.just_jumped or face._automatic_pose == "excited"
		saw_fall = saw_fall or face._automatic_pose in ["surprised", "scared"]
		saw_landing = saw_landing or (saw_fall and state.grounded and face._automatic_pose == "happy")
	player.set_touch_actions(false, false)
	_check(saw_jump and saw_fall and saw_landing, "Jump, fall and landing produce automatic expressions")
	face.set_expression("sad")
	face.set_gameplay_state(ShCharacterSnapshot.new(false, 0.0, -8.0), 1.0 / 60.0)
	_check(face.get_expression() == "sad", "Manual expressions survive a fall")
	face.clear_expression_override()
	_check(face.get_expression() == "scared", "Clearing the override restores the current fall reaction")
	face.set_gameplay_state(ShCharacterSnapshot.new(true, 4.0), 1.0 / 60.0)
	_check(face._automatic_pose == "happy", "Running on the ground produces a smile")
	gym.queue_free()
	print("Rooftop reaction failures: ", _failures)
	quit(1 if _failures else 0)
