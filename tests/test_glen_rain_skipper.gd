extends "res://tests/sandboxed_test.gd"
## The splash game borrows the resident frog and returns it to its bindings.

const SKIP := preload("res://features/hollow/glen/visitors/rain/skipper.gd")
const FROG := preload("res://features/hollow/glen/visitors/rain/acorn_frog.gd")
const LAND := preload("res://features/hollow/glen/rain/landings.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var land := LAND.new()
	root.add_child(land)
	land.setup()
	land.present(1.0, 0.0, 1.0, 0.0)
	var frog := FROG.new()
	root.add_child(frog)
	frog.setup()
	var home := Transform3D(Basis(Vector3.UP, -0.96), Vector3(0.0, 0.198, -3.73))
	frog.transform = home
	frog.visible = false
	var old_land := frog.landing_mark()
	var old_end := frog.swim_mark()
	var game := SKIP.new()
	root.add_child(game)
	game.setup(frog, land)
	_check(not game.visible and not game.quiet(), "Setup does not take over the frog")
	for level: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		for tick in 12:
			var raft := LAND._raft_pose(-1, level, float(tick) * 0.37)
			for i in SKIP.MARKS.size():
				var p := SKIP.site(i, level)
				_check(SKIP.clear_site(p, raft), "Every mark clears the raft, pegs and beach")
				_check(RILL._pool_bank(Vector2(p.x, p.z), -1) < p.y - 0.035,
					"Every resting mark is in deep enough water")
	_check(game.begin(0.75, 2), "The resident can join the game")
	_check(game.quiet() and frog.visible and frog.transform.is_equal_approx(Transform3D.IDENTITY),
		"The same frog is presented in hollow coordinates")
	_check(game.mark().distance_to(SKIP.site(1, 0.75)) < 0.0001, "The first ripple is selectable")
	var view: Dictionary = game.camera()
	var eye: Vector3 = view.eye
	var aim: Vector3 = view.aim
	var forward := (aim - eye).normalized()
	for i in SKIP.MARKS.size():
		var ray := (SKIP.site(i, 0.75) - eye).normalized()
		_check(acos(clampf(forward.dot(ray), -1.0, 1.0)) < deg_to_rad(float(view.fov) * 0.5),
			"Every mark fits the camera's vertical field")
	_check(game.tap() and not game.quiet(), "A tap invites a response")
	_check(not game.tap(), "An in-flight response cannot be duplicated")
	var peak := -INF
	for tick in 180:
		game.advance(1.0 / 60.0)
		var frame := frog.frog_frame()
		peak = maxf(peak, frame.origin.y)
		_check(frame.origin.is_finite(), "The frog stays in a finite pose")
	_check(game.quiet() and peak > RILL.water_mark(-1, 0.75).y + 0.10, "The frog arcs and settles")
	game.choose(-1)
	_check(game.mark().distance_to(SKIP.site(0, 0.75)) < 0.0001, "Marks cycle in both directions")
	game.choose(1)
	_check(game.tap(), "The frog's own mark accepts a friendly bob")
	game.advance(1.0)
	_check(game.quiet(), "The bob settles without a score or penalty")
	game.finish()
	_check(not game.visible and not frog.visible and frog.transform.is_equal_approx(home),
		"The original frog transform and visibility return")
	_check(frog.landing_mark().is_equal_approx(old_land) and frog.swim_mark().is_equal_approx(old_end),
		"Original landing and swim bindings return")
	_check(frog.cup_mount().is_equal_approx(Transform3D.IDENTITY) and not bool(frog.get("_ride_blend")),
		"Cup and ride bindings return")
	_check(not game.mark().is_finite() and not game.tap(), "Finished games release their input marks")
	game.free()
	frog.free()
	land.free()
	print("Rain skipper checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
