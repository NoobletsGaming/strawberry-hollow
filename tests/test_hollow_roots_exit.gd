extends "res://tests/sandboxed_test.gd"
## A restored twig binds the live runner rig. Both replay and removal of the
## whole scene must release the exact signal while that rig still exists.
const OPEN := preload("res://levels/act_i/opening.tscn")
var scene
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

func _open() -> void:
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene

func _run() -> void:
	var hub := root.get_node("SaveHub")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(
			OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
			"Disposable test scope"):
		quit(1)
		return
	var identity := root.get_node("AdventureIdentity")
	_open()
	var record := {
		"stage": "twig", "chibi_id": identity.chibi_id(), "home_adventure_id": identity.home_adventure_id(),
		"took_dipper": false, "returned_with": 0, "beads": [[1.76, 0.6552, 0.036]],
		"gestures": {"climbed": true, "balanced": false, "swung": true,
			"stood_beside": true, "heard_elders": true},
		"deferred": false, "gathered": 0, "spent": 0, "seams": 0, "helped": false, "delegated": false
	}
	if not _check(scene.trip.enabled and scene.trip.read().is_empty()
			and scene.trip._check(record) == "" and scene.trip._save_world() and scene.trip._store(record),
			"Store a valid twig checkpoint"):
		scene.queue_free()
		quit(1)
		return
	for cycle in 2:
		scene.queue_free()
		await scene.tree_exited
		await process_frame
		_open()
		var work = scene.hollow.route.moss
		var rig: Skeleton3D = scene.player_skeleton()
		if not _check(work.beat == &"twig" and rig.skeleton_updated.is_connected(work._keep_twig),
				"Restored twig is attached to the live rig"):
			break
		if cycle == 0:
			scene.replay()
		else:
			root.remove_child(scene)
		_check(not rig.skeleton_updated.is_connected(work._keep_twig),
			"Replay releases the rig" if cycle == 0 else "Scene removal releases the rig")
	if is_instance_valid(scene):
		scene.free()
	for i in 4:
		await process_frame
	print("HOLLOW_ROOTS_EXIT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
