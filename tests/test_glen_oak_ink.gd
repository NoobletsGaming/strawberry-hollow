extends "res://tests/sandboxed_test.gd"
## Check the keepsake's input, square fitting and actual painted bounds.

const INK := preload("res://features/hollow/glen/visitors/hazel/oak_ink.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	_check(INK.square(Rect2(10,20,100,40)).is_equal_approx(Rect2(40,20,40,40)),
		"Wide boxes fit a centred square")
	_check(INK.square(Rect2(10,20,40,100)).is_equal_approx(Rect2(10,50,40,40)),
		"Tall boxes fit a centred square")
	_check(INK.square(Rect2(0,0,0,40)).size == Vector2.ZERO, "Empty boxes are safe")
	_check(INK.square(Rect2(Vector2(INF,0),Vector2.ONE)).size == Vector2.ZERO,
		"Nonfinite boxes are safe")
	for code: String in ["hazel:0000","hazel:1234","hazel:5555"]:
		_check(INK.valid_code(code), "Recognize " + code)
	for code: String in ["","hazel:","hazel:123","hazel:6666","mouse:0000","hazel:0000:extra"]:
		_check(not INK.valid_code(code), "Reject " + code)
	INK.draw_keepsake(null,"hazel:0000",Rect2(0,0,48,48))
	for i in range(6):
		var painter := INK.Painter.new(null,Vector2.ZERO,1.0,INK.DARKS[i],INK.LIGHTS[i])
		painter.tracking = true
		painter.draw_study()
		var bounds: Rect2 = painter.ink_bounds
		_check(painter.has_ink and Rect2(0,0,100,100).encloses(bounds),
			"All washes, strokes and dots stay within the square")
		var at_48 := Rect2(bounds.position*0.48,bounds.size*0.48)
		_check(Rect2(0,0,48,48).encloses(at_48) and at_48.size.x>38.0 and at_48.size.y>38.0,
			"The portrait and cloth remain visible at journal thumbnail size")
	if failures == 0:
		print("PASS: Hazel keepsake inputs, fitting and painted bounds")
	quit(1 if failures else 0)
