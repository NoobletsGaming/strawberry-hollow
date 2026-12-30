extends "res://tests/sandboxed_test.gd"
## Check exact codes, safe fitting and every shape and marking at journal scale.

const INK := preload("res://features/hollow/glen/rain/print_ink.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _run() -> void:
	for code: String in ["", "rain:garden:1111", "rain:garden:1111:1111:", "rain:Garden:1111:1111",
			"rain:garden:1116:1111", "rain:garden:1111:11a1", "rain:garden:1111:11111",
			"rain:garden:1111: 1111", "rain:0:1111:1111"]:
		_check(INK.parse(code).is_empty(), "Rejects " + code)
	var parsed: Dictionary = INK.parse("rain:garden:0123:5432")
	_check(parsed.get("left") == "0123" and parsed.get("right") == "5432", "Preserves both lines")
	for box: Rect2 in [Rect2(Vector2.INF, Vector2.ONE), Rect2(Vector2.ZERO, Vector2(INF, 50)),
			Rect2(0, 0, -1, 48), Rect2(0, 0, 23, 48), Rect2(0, 0, 48, 0)]:
		_check(INK.square(box).size == Vector2.ZERO, "Rejects invalid or tiny boxes")
	INK.draw_keepsake(null, "rain:garden:0000:5555", Rect2(0, 0, 48, 48))
	var all_fit := true
	for shape in range(6):
		for marks in range(6):
			for habit in range(6):
				var left := "%d%d%d%d" % [shape, habit, (shape + marks) % 6, marks]
				var right := "%d%d%d%d" % [5 - shape, (habit + 2) % 6, habit, 5 - marks]
				var info: Dictionary = INK.parse("rain:garden:%s:%s" % [left, right])
				if info.is_empty():
					all_fit = false
					continue
				var painter := INK.Painter.new(null, Vector2.ZERO, 1.0, info)
				painter.tracking = true
				painter.draw_study()
				var bounds: Rect2 = painter.bounds
				all_fit = all_fit and painter.has_ink and bounds.position.is_finite() and bounds.end.is_finite() \
					and Rect2(0, 0, 100, 100).encloses(bounds)
				for size: float in [48.0, 128.0, 240.0]:
					var area: Rect2 = INK.square(Rect2(7, 11, size * 1.3, size))
					var projected := Rect2(area.position + bounds.position * (size / 100.0), bounds.size * (size / 100.0))
					all_fit = all_fit and area.encloses(projected)
	_check(all_fit, "Both flowers, markings and habits fit at 48, 128 and 240 pixels")
	if failures == 0:
		print("PASS: Glen rain print ink")
	quit(1 if failures else 0)
