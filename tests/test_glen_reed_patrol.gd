extends "res://tests/sandboxed_test.gd"
## A reversible outing around the real raft's rail and two pots.

const PATROL := preload("res://features/hollow/glen/visitors/reed/patrol.gd")
const RAFT := preload("res://features/hollow/glen/blooms/raft_craft.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var perch := RAFT.perch()
	var friend := Vector3(0.65, 0.38, -1.55)
	var first := RAFT.mount(2, 0)
	var second := RAFT.mount(2, 1)
	for phase: float in [0.0, 0.09, 1.0]:
		var idle: Dictionary = PATROL.sample(perch, first * Vector3(0, 0.7, 0), friend, phase, 1.0)
		_check(idle.frame.is_equal_approx(perch) and idle.mode == "rest", "The rail is exact before and after flight")
	var flower := second * Vector3(0, 0.7, 0.05)
	var still: Dictionary = PATROL.sample(perch, flower, friend, 0.46, 1.0, 0.0)
	_check(still.frame.is_equal_approx(perch) and still.amount == 0.0, "A modal fade returns to the rail")
	var shy: Dictionary = PATROL.sample(perch, flower, friend, 0.46, 0.0)
	_check(shy.frame.is_equal_approx(perch) and shy.mode == "rest", "An unfamiliar rail remains undisturbed")
	var inspect: Dictionary = PATROL.sample(perch, flower, friend, 0.46, 1.0)
	var inspect_frame: Transform3D = inspect.frame
	_check(inspect.mode == "fly" and float(inspect.amount) > 0.99, "The guide opens its wings to inspect")
	_check(_near(inspect_frame * (inspect.look as Vector3), flower), "Inspection looks at the actual flower")
	_check(inspect_frame.origin.x > flower.x + 0.39, "The guide stays outside the flower")
	var greeting: Dictionary = PATROL.sample(perch, flower, friend, 0.78, 1.0)
	var greeting_frame: Transform3D = greeting.frame
	_check(_near(greeting_frame * (greeting.look as Vector3), friend), "The trusted guide turns to Chibi")
	var water: Dictionary = PATROL.sample(perch, Vector3.INF, Vector3.INF, 0.46, 1.0)
	_check((water.frame as Transform3D).origin.x > perch.origin.x + 0.60, "Without a flower the guide hovers over water")
	var reverse: Dictionary = PATROL.sample(perch, flower, friend, 0.46, 1.0)
	_check((reverse.frame as Transform3D).is_equal_approx(inspect_frame), "Sampling is deterministic")
	var minimum := INF
	var longest := 0.0
	for size in range(2):
		var bloom := (first if size == 0 else second) * Vector3(0, 0.7, 0.05)
		for weight: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
			var previous := perch.origin
			for i in range(401):
				var s: Dictionary = PATROL.sample(perch, bloom, friend, float(i) / 400.0, 1.0, weight)
				var f: Transform3D = s.frame
				var air := float(s.amount)
				longest = maxf(longest, f.origin.distance_to(previous))
				previous = f.origin
				_check(f.origin.is_finite() and absf(f.basis.determinant() - 1.0) < 0.001, "A rigid finite guide frame")
				for pot: Transform3D in [first, second]:
					var dx := f.origin.x - pot.origin.x
					var dz := f.origin.z - pot.origin.z
					# Conservative envelope for the opening wings or clearance above the rim.
					var horizontal := Vector2(dx, dz).length() - (0.35 + 0.195 * air)
					var vertical := f.origin.y + 0.05 - 0.11 * air - (pot.origin.y + 0.018)
					minimum = minf(minimum, maxf(horizontal, vertical))
	_check(minimum > 0.0, "The guide clears both pot rims throughout the fade")
	_check(longest < 0.065, "No discontinuous jumps along the path")
	if failures == 0:
		print("PASS: Glen reed patrol, minimum pot clearance %.4f m" % minimum)
	quit(1 if failures else 0)

func _near(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 0.0002
