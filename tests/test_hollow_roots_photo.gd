extends "res://tests/sandboxed_test.gd"
## A photograph is carried by the open notebook through the first night.
## Use a small generated picture so the test never reads a personal image.
const OPEN := preload("res://levels/act_i/opening.tscn")
var failures := 0
var scene

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)
	return ok

func _run() -> void:
	var hub := root.get_node("SaveHub")
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(
			OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
			"Disposable test scope"):
		quit(1)
		return
	var identity := root.get_node("AdventureIdentity")
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	var record := {
		"stage": "home", "chibi_id": identity.chibi_id(), "home_adventure_id": identity.home_adventure_id(),
		"took_dipper": false, "returned_with": 0, "beads": [[1.76, 0.6552, 0.036]],
		"gestures": {"climbed": true, "balanced": false, "swung": true,
			"stood_beside": true, "heard_elders": true},
		"deferred": false, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": false
	}
	if not _check(scene.trip.enabled and scene.trip.read().is_empty()
			and scene.trip._check(record) == "" and scene.trip._save_world() and scene.trip._store(record),
			"Store a first-night checkpoint"):
		scene.queue_free()
		quit(1)
		return
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	current_scene = scene
	var route = scene.hollow.route
	var day = route.day
	var image := Image.create_empty(32, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color("d48462"))
	scene.photo_frame = ImageTexture.create_from_image(image)
	day.bed.prepare_photo(day)
	_check(is_instance_valid(day.bed._photo) and not day.bed._photo.visible,
		"The notebook waits for the first night")
	route.traversal.at_mark(Vector3(26.61, 2.24, -42.4), PI)
	for i in 24:
		await physics_frame
		scene.advance(1.0 / 60.0)
	day.bed.begin(day)
	for i in 130:
		day.bed.act(1.0 / 60.0, &"down", i / 60.0)
	_check(day.bed._look_time > 0.0 and day.bed._photo.visible and day.bed.photo_view(2.0),
		"Chibi sits and holds the open notebook")
	for i in 130:
		day.bed.act(1.0 / 60.0, &"down", 2.2 + i / 60.0)
	_check(day.bed._photo.position.distance_to(day.bed.PHOTO_AT) < 0.01
		and not day.bed.photo_view(5.0), "The notebook stays by the pillow")
	_check(day.bed._photo.basis.z.normalized().dot(Vector3.UP) > 0.999
		and day.bed._photo.basis.get_scale().is_equal_approx(Vector3.ONE * 0.76)
		and absf(day.bed._photo.position.x + 0.48) < 0.01
		and absf(day.bed._photo.position.z + 3.35) < 0.01,
		"The open pages rest face up on the bedside table")
	day.bed.release(route, false)
	scene.queue_free()
	for i in 4:
		await process_frame
	print("HOLLOW_ROOTS_PHOTO ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
