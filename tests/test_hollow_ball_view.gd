extends "res://tests/sandboxed_test.gd"
## Rehearse ordinary and set shots. Only the rendered spring arm may move.
const VIEW := preload("res://features/hollow/park/ball_view.gd")
const RAIL := Vector3(65.84, 0., 1.98)
const GATE := Vector3(42., 0., .5)
const EAST := Vector2(-PI / 2., -.22)
var _errors := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		printerr("FAIL ", message)
		_errors += 1

func _both_sides(fps: int) -> void:
	# Approach either ball on the ground from opposite directions. Stop at
	# the edge of a standing kick before any follow-through takes over.
	var frame := 1.0 / fps
	for centre: Vector3 in [GATE, RAIL]:
		var mate := RAIL if centre == GATE else GATE
		for side: float in [-1., 1.]:
			var view := VIEW.new()
			var heading := Vector2(EAST.x * side, EAST.y)
			var near_feet := centre - Vector3.RIGHT * (side * .45)
			var clear := true
			for i in fps * 2:
				var feet := near_feet - Vector3.RIGHT * (side * maxf(0., 5.4 - 3.3 * frame * i))
				var prior := view.offset
				var move := view.advance(frame, feet, heading, mate, centre, -1.)
				clear = clear and move.distance_to(prior) < 2.01 * frame and move.x * side >= 0.
				if feet.distance_to(centre) >= 3.65:
					clear = clear and absf(move.x) <= VIEW.SHOULDER and move.y >= -.25001
			_check(clear, "Both approaches preserve the distant view and angular speed")
			_check(view.offset.x * side > .60 and view.offset.y <= -.245,
					"Standing close gives the boot room on both shoulders")
			var manual := heading + Vector2(0., -.035)
			for i in fps:
				view.advance(frame, near_feet, manual, mate, centre, .13)
			_check(view.offset == Vector2.ZERO, "A pitch change during the strike keeps control")
			for i in fps:
				view.advance(frame, near_feet, manual, mate, centre, -1.)
			_check(view.offset == Vector2.ZERO, "A close ball cannot reclaim the chosen view")

func _run() -> void:
	for fps: int in [24, 30, 60, 120]:
		_both_sides(fps)
		var view := VIEW.new()
		var frame := 1. / float(fps)
		var delta := Vector2.ZERO
		var largest_step := 0.0
		var flips := 0
		for n in fps * 2:
			var feet := RAIL - Vector3.RIGHT * (5.1 - 2.4 * n * frame)
			feet.z += .009 * sin(17.0 * n * frame)
			var next := view.advance(frame, feet, EAST, GATE, RAIL, -1.)
			largest_step = maxf(largest_step, next.distance_to(delta))
			if next.x < -.0001 or next.y > .0001:
				flips += 1
			delta = next
		_check(flips == 0 and largest_step <= frame * 2.01, "Bounded, stable shoulder")
		_check(delta.x > .46 and delta.y < -.19, "Ball visible beside leading boot")
		var carried := view.advance(frame, RAIL, EAST, GATE, RAIL+Vector3.RIGHT*.9, .17)
		_check(carried.is_equal_approx(delta), "Strike keeps its framing")
		for n in fps:
			view.advance(frame, RAIL, EAST, GATE, RAIL+Vector3.RIGHT*6., .55)
		_check(view.offset == Vector2.ZERO, "Normal view after a shot")
		for n in fps:
			view.advance(frame, Vector3(RAIL.x, .0, 5.), Vector2(0., -.2), GATE, RAIL, -1.)
		_check(view.offset == Vector2.ZERO, "Ball beyond rail ignored from path")
		for n in fps:
			view.advance(frame, GATE - Vector3.RIGHT, EAST, GATE, RAIL, -1.)
		_check(view.offset.x > .46, "Gate ball also readable")
		for n in fps:
			view.advance(frame, GATE - Vector3.RIGHT, EAST + Vector2(.025,.01), GATE, RAIL, -1.)
		_check(view.offset == Vector2.ZERO, "Explicit look control wins")
		view.reset()
		for n in fps:
			view.advance(frame, GATE - Vector3.RIGHT, Vector2(EAST.x,-1.), GATE, RAIL, -1.)
		_check(view.offset == Vector2.ZERO, "No adjustment when looking down")
		view.reset()
		for n in fps:
			view.advance(frame, GATE - Vector3.RIGHT, EAST + Vector2(.54,0.), GATE, RAIL, -1.)
		_check(view.offset == Vector2.ZERO, "Already looking across the ball")
		view.reset()
		_check(view.offset == Vector2.ZERO, "No inheritance from replay")
	print("BALL VIEW ", "PASS" if not _errors else "FAIL ", _errors)
	quit(1 if _errors else 0)
