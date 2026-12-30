extends "res://tests/sandboxed_test.gd"
## The Tree's spring planting is decorative, repeatable and batched. This test
## creates no opening, save slot, physics body or personal data.
const SPRING := preload("res://features/hollow/trail/scenery/spring_growth.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _on_bank(p: Vector3) -> bool:
	# The level shelves in terraces.gd, expressed as x and positive depth.
	var banks := [
		Rect2(-2.35, 26.75, 4.70, 3.75), Rect2(-4.8, 30.5, 9.6, 5.5),
		Rect2(4.8, 31.15, 5.2, 3.2), Rect2(10, 29, 8, 7),
		Rect2(18, 29.7, 6, 2.6), Rect2(24, 29.7, 7.5, 15.8),
		Rect2(-7, 36, 14, 9),
	]
	for bank: Rect2 in banks:
		if bank.has_point(Vector2(p.x, -p.z)):
			return true
	return false

func _run() -> void:
	var hub := root.get_node("SaveHub")
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
		"Disposable test scope")
	if failures:
		quit(1)
		return
	var previous := OS.get_environment(SPRING.REVIEW_SWITCH)
	OS.set_environment(SPRING.REVIEW_SWITCH, "0")
	var first := SPRING.new()
	root.add_child(first)
	first.grow()
	# The headless renderer does not retain MultiMesh transforms. Check the exact
	# CPU placements fed to the renderer, then check the batches' counts below.
	var layout := SPRING.placements()
	_check(layout == SPRING.placements(), "The same sites return on a new visit")
	_check(first.get_child_count() > 0 and first.get_child_count() <= 15, "Growth uses at most fifteen batches")
	var count := 0
	for area in layout.size():
		for model in layout[area].size():
			var points: Array = layout[area][model]
			if points.is_empty():
				continue
			var patch := first.get_node_or_null("Spring%d_%d" % [area, model]) as MultiMeshInstance3D
			_check(patch != null and patch.multimesh.mesh.get_surface_count() == 1,
				"Each patch has one mesh surface")
			if patch:
				_check(patch.multimesh.instance_count == points.size(), "Each plant has an instance")
			for placement: Transform3D in points:
				var p := placement.origin
				count += 1
				_check(absf(p.y - 2.205) < 0.001 and _on_bank(p), "Plant roots meet the upper bank at %s" % p)
	_check(count > 50, "Several small clusters dress the route")
	var second := SPRING.new()
	root.add_child(second)
	second.grow()
	_check(second.get_child_count() == first.get_child_count(), "The same patches return on a new visit")
	OS.set_environment(SPRING.REVIEW_SWITCH, "1")
	var hidden := SPRING.new()
	root.add_child(hidden)
	hidden.grow()
	_check(hidden.get_child_count() == 0, "The review switch removes the growth")
	if previous.is_empty():
		OS.unset_environment(SPRING.REVIEW_SWITCH)
	else:
		OS.set_environment(SPRING.REVIEW_SWITCH, previous)
	first.free()
	second.free()
	hidden.free()
	print("HOLLOW_ROOTS_SPRING ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
