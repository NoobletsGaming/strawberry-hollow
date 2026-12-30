extends "res://tests/sandboxed_test.gd"
## The compass accepts camera-relative bearings and never changes the route.

const NEEDLE := preload("res://features/hollow/book/needle.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		printerr("FAIL: ", detail)

func _run() -> void:
	var needle := NEEDLE.new()
	root.add_child(needle)
	needle.size = Vector2(560, 86)
	needle.orient(0.4, false, false, "Water the web", false, "Dew 2/4", 0.0)
	_check(needle._marker_x() > 280.0 and needle._marker_x() < 484.0, "Positive bearings point right")
	_check(is_zero_approx(needle._heading) and needle.accessibility_description.contains("Dew 2/4"), "Heading and remaining materials are retained")
	needle.orient(-0.4, false, false, "Water the web", false, "Dew 2/4")
	_check(needle._marker_x() < 280.0 and is_zero_approx(needle._heading), "Relative bearings preserve an independently supplied heading")
	needle.orient(PI * 0.9, false, false, "Find Pip", true, "")
	_check(is_equal_approx(needle._marker_x(), 484.0) and needle.accessibility_description.contains("urgent"), "An off-plate target stays at the right edge")
	needle.orient(-2.0, true, false, "Gather hazel", false, "Hazel 2/3", PI * 0.5)
	_check(is_equal_approx(needle._marker_x(), 280.0) and needle.accessibility_description.contains("search area"), "Inside the search area the icon stays at the centre")
	needle.orient(-1.0, false, true, "Gather hazel", false, "")
	_check(is_equal_approx(needle._marker_x(), 280.0) and needle.accessibility_description.contains("reached"), "Arrival is distinct from an approach")
	needle.orient(-2.0, false, false, "Find Pip", false, "")
	_check(is_equal_approx(needle._marker_x(), 76.0) and not needle.is_processing(), "Leaving the search area restores the direction cue")
	needle.queue_free()
	await process_frame
	print("HOLLOW NEEDLE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
