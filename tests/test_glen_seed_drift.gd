extends "res://tests/sandboxed_test.gd"
## Fixed-step flight, moving guidance and contact are independent of the view.

const DRIFT := preload("res://features/hollow/glen/blooms/seed_drift.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	var a := DRIFT.new()
	var b := DRIFT.new()
	root.add_child(a)
	root.add_child(b)
	a.setup()
	a.setup()
	b.setup()
	_check(a.get_child_count() == 1, "The seeds use a single batch")
	var crown := Vector3(0, 0.92, 0)
	var target := Vector3(1.10, 0.0, 0.18)
	_check(not a.release(crown, target, "bad") and not a.release(Vector3.INF, target, "0100"),
		"Invalid releases leave the view unchanged")
	_check(a.release(crown, target, "0100", 7, 17) and b.release(crown, target, "0100", 7, 17),
		"A named hybrid releases seven seeds")
	_check(a.positions().size() == 7 and a.flying(0) and not a.flying(8), "Release order is stable")
	var wind := Vector3(0.16, 0.0, 0.08)
	a.advance(1.0, wind)
	for i in 60:
		b.advance(DRIFT.STEP, wind)
	var ap := a.positions()
	var bp := b.positions()
	for i in ap.size():
		_check(ap[i].distance_to(bp[i]) < 0.0001, "Flight %d is independent of frame size" % i)
	var arrivals: Array = []
	a.arrived.connect(func(index: int, point: Vector3): arrivals.append({"index": index, "point": point}))
	a.set_surface_sampler(func(_p: Vector3) -> float: return 0.0)
	_check(a.guide(0, target) and not a.guide(99, target), "Only a live seed can be guided")
	for i in 600:
		a.advance(DRIFT.STEP, wind)
	_check(arrivals.size() == 1 and arrivals[0].index == 0, "Guided contact signals once")
	if not arrivals.is_empty():
		_check((arrivals[0].point as Vector3).distance_to(target) < 0.0001,
			"The reported contact is the supplied surface mark")
	_check(not a.flying(0) and not a.guide(0, target), "A landed seed cannot be guided")
	var before := a.positions()
	a.advance(NAN, wind)
	a.advance(-1.0, wind)
	_check(before == a.positions(), "Invalid time steps do not change the flight")
	_check(a.release(crown, target, "2024", 99, 0) and a.positions().size() == 9,
		"A new release resets the batch and limits its size")
	a.free()
	b.free()
	quit(1 if failures else 0)
