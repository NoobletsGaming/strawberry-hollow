extends "res://tests/sandboxed_test.gd"
## Check the watercolour's code, bounds and scaling without a renderer.

const INK := preload("res://features/hollow/glen/rain/ink.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	for code: String in ["", "rain:0:1111:0:none", "rain:2:1111:0:none:0", "rain:0:1116:0:none:0",
			"rain:0:1111:3:none:0", "rain:0:1111:01:none:0", "rain:0:1111:0:red:0", "rain:0:1111:0:none:2"]:
		_check(INK.parse(code).is_empty(), "Rejects " + code)
	_check(INK.square(Rect2(Vector2.INF, Vector2.ONE)).size == Vector2.ZERO, "Rejects nonfinite boxes")
	_check(INK.square(Rect2(0, 0, -1, 48)).size == Vector2.ZERO, "Rejects negative boxes")
	INK.draw_keepsake(null, "rain:0:1111:0:none:0", Rect2(0, 0, 128, 128))
	var fit := true
	for side in range(2):
		for shape in range(6):
			for emblem in range(3):
				for dye: String in ["none", "bilberry", "lilac", "marigold"]:
					for watched in range(2):
						var line := "%d%d%d%d" % [shape, (shape + side) % 6, (shape + emblem) % 6, (shape + 2 * emblem) % 6]
						var info: Dictionary = INK.parse("rain:%d:%s:%d:%s:%d" % [side, line, emblem, dye, watched])
						if info.is_empty():
							fit = false
							continue
						var painter := INK.Painter.new(null, Vector2.ZERO, 1.0, info)
						painter.tracking = true
						painter.draw_study()
						var b: Rect2 = painter.bounds
						fit = fit and painter.has_ink and b.position.is_finite() and Rect2(0, 0, 100, 100).encloses(b)
						for size: float in [48.0, 128.0, 240.0]:
							var area: Rect2 = INK.square(Rect2(7, 11, size * 1.3, size))
							var scaled := Rect2(area.position + b.position * size / 100.0, b.size * size / 100.0)
							fit = fit and area.encloses(scaled)
	_check(fit, "All branches, marks, dyes and cup choices fit at 48px, 128px and 240px")
	if failures == 0:
		print("PASS: Glen rain ink")
	quit(1 if failures else 0)
