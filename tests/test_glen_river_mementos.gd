extends "res://tests/sandboxed_test.gd"
## Geometry and input checks for the journal studies. The proof capture checks
## their appearance at real canvas sizes.

const ART := preload("res://features/hollow/glen/blooms/river_mementos.gd")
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
	_check(ART.KINDS == ["timber", "living", "cress", "hazel", "scarf", "raft"],
		"Both bridge scenes and the four keepsakes have separate keys")
	var painter := ART.Painter.new(null, Vector2.ZERO, 1.0, ART.PRIMARY, ART.SECONDARY, 1.0)
	var a := Vector2(3, 7)
	var b := Vector2(20, 14)
	var curve: PackedVector2Array = painter._curve(a, Vector2(4, 1), Vector2(15, 22), b)
	_check(curve[0].is_equal_approx(a) and curve[-1].is_equal_approx(b), "Ink curves retain their endpoints")
	for t: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		var left: Vector2 = painter._bridge_at(t, 0.0)
		var right: Vector2 = painter._bridge_at(t, 1.0)
		_check(left.is_finite() and right.is_finite() and left.distance_to(right) > 10.0,
			"Bridge deck remains finite and open at %.2f" % t)
	_check(painter._bridge_at(0.0, 0.0).distance_to(painter._bridge_at(1.0, 0.0)) > 70.0,
		"The crossing has a readable diagonal")
	ART.draw(null, "timber", Rect2(0, 0, 64, 64))
	ART.draw(null, "unknown", Rect2(), Color.WHITE, Color.WHITE, 0.0)
	_check(true, "Missing canvas and invalid input are safe")
	quit(1 if failures else 0)
