extends "res://tests/sandboxed_test.gd"
## The workbench owns no input or save system. Exercise its transactions and
## geometry independently, using the same disposable scope as other tests.
const WORK := preload("res://features/hollow/workshop/workshop.gd")
const WOVEN := preload("res://features/hollow/workshop/woven.gd")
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
	var original: Dictionary = work.record()
	_check(work.position.is_equal_approx(WORK.SITE) and WORK.STAND.z > WORK.SITE.z,
		"The open workbench faces the path")
	_check(work.contacts != null and work.contacts.get_child_count() == 11
		and work.find_children("*", "CollisionObject3D", true, false).size() == 1,
		"The bench, posts, legs and roof share one static contact body")
	_check(work.find_children("*", "Control", true, false).is_empty(),
		"The helper does not intercept controls")
	var seat := work.seat_for_stool()
	root.add_child(seat)
	_check(not seat.visible and original == {"rack": -1, "stool": -1}, "No work has been claimed")
	_check(work.begin() and not work.begin() and work.cycle_pattern() and work.cycle_colour(),
		"Choices are available before the first pass")
	_check(work.view().code == 4 and work.view().progress == 0.0, "The chosen weave is visible before work")
	var first_point: Vector3 = work.work_point()
	_check(work.pull() and not work.pull() and not work.cycle_pattern(), "One shuttle pass at a time")
	work.advance(WORK.PULL_TIME * 0.5)
	_check(work.view().progress > 0.0 and work.view().progress < 0.25
		and not work.work_point().is_equal_approx(first_point), "The shuttle advances across the warp")
	_check(work.finish(true).is_empty() and work.record() == original, "Unfinished work changes no durable slot")
	work.cancel()
	_check(not work.active() and work.record() == original, "Cancel returns to an untouched bench")
	_check(work.begin(), "The bench may be used again immediately")
	work.cycle_pattern()
	work.cycle_pattern()
	work.cycle_colour()
	for pass_index in WORK.PASSES:
		_check(work.pull(), "Pass %d starts" % pass_index)
		if pass_index == WORK.PASSES - 1:
			work.advance(WORK.PULL_TIME * 0.75)
			var before_tuck: Vector3 = work.work_point()
			work.advance(WORK.PULL_TIME * 0.25 + 0.001)
			_check(work.work_point().y < before_tuck.y, "The last shuttle pass tucks beneath the rail")
		else:
			work.advance(WORK.PULL_TIME + 0.001)
		_check(work.view().pass == pass_index + 1, "Pass %d settles" % pass_index)
	_check(work.ready_to_finish() and work.view().progress == 1.0, "All strands have been drawn through")
	var home: Dictionary = work.finish(true)
	_check(home == {"rack": -1, "stool": 7} and seat.visible and not work.active(),
		"Taking the rose herringbone home updates the stool")
	_check((seat.get_node("Panel") as MeshInstance3D).mesh == WOVEN.mounted_for(7)
		and (seat.get_node("Binding") as MeshInstance3D).mesh == WOVEN.rim_for(1),
		"The mounted panel follows the cushion and has a bound edge")
	_check(WOVEN.mount_height(0.0, 0.0) > WOVEN.mount_height(0.28, 0.0),
		"The insert curves down from the centre towards the edge")
	work.begin()
	work.cycle_colour()
	work.cycle_colour()
	for pass_index in WORK.PASSES:
		work.pull()
		work.advance(WORK.PULL_TIME)
	var both: Dictionary = work.finish(false)
	_check(both == {"rack": 2, "stool": 7} and work._display.visible,
		"A rack panel and a home panel remain independently visible")
	_check(not work.restore({"rack": WOVEN.CODE_COUNT, "stool": 0}) and work.record() == both,
		"An invalid record cannot overwrite the finished work")
	_check(work.restore({"rack": 5.0, "stool": 0.0}) and seat.visible
		and work.record() == {"rack": 5, "stool": 0}, "Numeric JSON records restore the actual panels")
	var stool := work.make_stool()
	root.add_child(stool)
	_check(stool.has_node("WovenSeat/Panel") and (stool.get_node("WovenSeat") as Node3D).visible,
		"The freestanding stool supports the same mounted panel")
	for pattern in 3:
		var over_count := 0
		for warp in WOVEN.COUNT:
			for weft in WOVEN.COUNT:
				over_count += int(WOVEN.over(warp, weft, pattern))
		_check(over_count == 32, "Pattern %d balances over and under strands" % pattern)
	_check(WOVEN.mesh_for(0) != WOVEN.mesh_for(3) and WOVEN.mesh_for(3) != WOVEN.mesh_for(6),
		"Each pattern has its own interlaced geometry")
	stool.free()
	seat.free()
	work.free()
	print("HOLLOW_WORKSHOP ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
