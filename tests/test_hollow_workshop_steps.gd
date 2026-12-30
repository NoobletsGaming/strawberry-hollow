extends "res://tests/sandboxed_test.gd"
## The pull-out treads are purely visual outside the bench lesson.
const WORK := preload("res://features/hollow/workshop/workshop.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _run() -> void:
	var hub := root.get_node("SaveHub")
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
		"Disposable test scope")
	if failures:
		quit(1)
		return
	var work := WORK.new()
	root.add_child(work)
	work.setup()
	var tray := work.get_node("BriarsShelter/SlidingStepTray") as Node3D
	var guides := work.get_node("BriarsShelter/StepGuides") as Node3D
	_check(is_equal_approx(tray.position.z, -0.72) and is_zero_approx(guides.position.z),
		"The steps stow beneath the bench")
	work.step_slide(0.5)
	_check(is_equal_approx(tray.position.z, -0.36) and is_equal_approx(guides.position.z, 0.18),
		"The intermediate guides follow the half-extended tray")
	work.step_slide(2.0)
	_check(is_zero_approx(tray.position.z) and is_equal_approx(guides.position.z, 0.36),
		"The fully extended tray is supported by the guides")
	var tread := tray.get_node("TwoTreads") as MeshInstance3D
	var bounds := tread.mesh.get_aabb()
	_check(bounds.end.y >= 0.22 and bounds.end.y <= 0.223 and bounds.position.x <= -0.249
		and bounds.end.x >= 0.249, "The upper tread supports the raised stance")
	_check(WORK.STAND.is_equal_approx(WORK.SITE + Vector3(0, 0.22, 0.48))
		and WORK.STEP_LOW.is_equal_approx(WORK.SITE + Vector3(0, 0.11, 0.69)),
		"The stance and lower step agree with the treads")
	_check(tray.find_children("*", "CollisionObject3D", true, false).is_empty()
		and guides.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"The moving steps do not obstruct free movement")
	work.step_slide(-1.0)
	_check(is_equal_approx(tray.position.z, -0.72), "The tray retracts after the lesson")
	work.free()
	print("HOLLOW_WORKSHOP_STEPS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
