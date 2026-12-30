extends "res://tests/sandboxed_test.gd"
## The little work above the clearing can be watched on a second visit. It
## needs no story flag, and the reed stays in the carriers' hands en route.

const VILLAGE := preload("res://features/hollow/trail/scenery/bough_village.gd")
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
	if not _check_scope():
		quit(1)
		return
	var village := VILLAGE.new()
	root.add_child(village)
	village.grow()
	_check(village._actors.size() == 2, "Two carriers share the bridge")
	_check(village._reed.visible and not village._stored.visible, "A fresh reed waits at the near rack")
	# Halfway along the bridge, both gripping palms meet the stem.
	village._clock = 5.5
	village.advance(0.0)
	for actor: Dictionary in village._actors:
		var body: Node3D = actor.root
		var palm: Node3D = actor.hands[1]
		var local_grip: Vector3 = village._reed.to_local(body.to_global(palm.position))
		_check(Vector2(local_grip.x, local_grip.y).length() < 0.035 and absf(local_grip.z) < 0.58,
			"A carrier's palm is on the moving reed")
	village._clock = 13.0
	village.advance(0.0)
	_check(not village._reed.visible and village._stored.visible, "The reed is left on the far rack")
	var far: Node3D = village._actors[0].root
	var far_pos := far.position
	village._clock = 18.0
	village.advance(0.0)
	_check(far.position.distance_to(far_pos) > 0.6, "The pair returns along the bridge")
	village._clock = 22.0
	village.advance(0.0)
	_check(village._reed.visible and not village._stored.visible, "The next reed is ready to carry")
	var courier: Node3D = village._courier.root
	village._air_time = 0.0
	village.advance(0.0)
	var lower := courier.position
	village._air_time = 4.5
	village.advance(0.0)
	_check(courier.position.y > lower.y + 1.0, "The courier flies to the upper bough")
	village._air_time = 8.0
	village.advance(0.0)
	var upper := courier.position
	village._air_time = 17.0
	village.advance(0.0)
	_check(courier.position.distance_to(lower) < 0.01 and upper.y > lower.y + 2.0,
		"The courier returns to the lower landing")
	# The workers notice someone watching from the clearing, pause, then
	# continue without needing an interaction or a saved progress flag.
	var lens := Camera3D.new()
	root.add_child(lens)
	lens.position = Vector3(-3.0,3.5,-30.0)
	lens.look_at(Vector3(-5.3,6.7,-35.4),Vector3.UP)
	lens.make_current()
	village._clock = 4.0
	village.advance(0.0)
	village.advance(0.4)
	_check(village._watch >= 0.0 and village._gaze > 0.8 and is_equal_approx(village._clock,4.0),
		"The carriers pause and glance at the visitor")
	village.advance(1.4)
	village.advance(0.2)
	_check(village._clock > 4.0, "Their work resumes after the glance")
	village.set_hour(12.0)
	var daylight: float = village._window_light.emission_energy_multiplier
	village.set_hour(22.0)
	_check(village._window_light.emission_energy_multiplier > daylight, "Windows glow more brightly at night")
	lens.queue_free()
	village.queue_free()
	quit(0 if failures == 0 else 1)

func _check_scope() -> bool:
	var hub := root.get_node("SaveHub")
	var ok := DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty() \
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV))
	_check(ok, "Disposable test scope")
	return ok
