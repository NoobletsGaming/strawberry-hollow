extends "res://tests/sandboxed_test.gd"
## The drawing is measured in its 100-unit authoring space, then fitted to
## the small and large journal boxes without launching a renderer.

const INK := preload("res://features/hollow/glen/blooms/ferry_ink.gd")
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
	for invalid: String in ["", "ferry:1111", "ferry:1116:0:none", "ferry:1111:3:none",
			"ferry:1111:0:unknown", "ferry:1111:01:none", "other:1111:0:none"]:
		_check(INK.parse(invalid).is_empty(), "Rejects " + invalid)
	_check(INK.square(Rect2(Vector2.INF, Vector2.ONE)).size == Vector2.ZERO,
		"Rejects non-finite boxes")
	_check(INK.square(Rect2(0, 0, -1, 48)).size == Vector2.ZERO, "Rejects negative boxes")
	INK.draw_keepsake(null, "ferry:1111:0:none", Rect2(0, 0, 48, 48))
	var all_fit := true
	for shape in 6:
		for emblem in 3:
			for dye: String in ["none", "bilberry", "marigold", "lilac"]:
				var marks := (shape + emblem + ["none", "bilberry", "marigold", "lilac"].find(dye)) % 6
				var code := "%d%d%d%d" % [shape, emblem, marks, marks]
				var info: Dictionary = INK.parse("ferry:%s:%d:%s" % [code, emblem, dye])
				if info.is_empty():
					all_fit = false
					continue
				var painter := INK.Painter.new(null, Vector2.ZERO, 1.0, info)
				painter.tracking = true
				painter.draw_ferry()
				var bounds: Rect2 = painter.bounds
				all_fit = all_fit and painter.has_ink and bounds.position.is_finite() \
					and Rect2(0, 0, 100, 100).encloses(bounds)
				for size: float in [48.0, 240.0]:
					var area: Rect2 = INK.square(Rect2(7, 11, size * 1.3, size))
					var projected := Rect2(area.position + bounds.position * (size / 100.0),
						bounds.size * (size / 100.0))
					all_fit = all_fit and area.encloses(projected)
	_check(all_fit, "All six flower forms, three emblems and four dyes fit at 48px and 240px")
	quit(1 if failures else 0)
