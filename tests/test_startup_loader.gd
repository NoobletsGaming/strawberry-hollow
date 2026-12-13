extends "res://tests/sandboxed_test.gd"

const STARTUP_SCENE_PATH := "res://ui/menu/startup/startup_loader.tscn"
const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const NON_SCENE_RESOURCE_PATH := "res://ui/menu/art/shared/title_berry.png"

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	root.size = Vector2i(1280, 720)
	var startup_scene := load(STARTUP_SCENE_PATH) as PackedScene
	if not _check(startup_scene != null, "The lightweight startup scene loads"):
		quit(1)
		return
	var startup := startup_scene.instantiate() as Control
	startup.set("title_scene_path", NON_SCENE_RESOURCE_PATH)
	root.add_child(startup)
	current_scene = startup
	if not await _wait_for_retry(startup, 240):
		_check(false, "A non-scene load shows a retry action")
		quit(1)
		return
	var retry := startup.get_node_or_null("ArtworkFrame/RibbonPanel/RibbonContents/ContentStack/RetryButton") as TextureButton
	var status := startup.get_node_or_null("ArtworkFrame/RibbonPanel/RibbonContents/ContentStack/StatusLabel") as Label
	if not _check(retry != null and retry.has_focus(), "The retry action receives keyboard focus"):
		quit(1)
		return
	if not _check(status != null and (status.text.contains("could not be loaded")
			or status.text.contains("could not be opened")),
			"The startup screen explains the load failure"):
		quit(1)
		return
	_touch_click(retry.get_global_rect().get_center())
	if not _check(not retry.visible and bool(startup.get("_loading")),
			"A real injected touch starts retry loading"):
		quit(1)
		return
	if not await _wait_for_retry(startup, 240):
		_check(false, "A touch retry returns to a readable failure state")
		quit(1)
		return
	startup.set("title_scene_path", TITLE_SCENE_PATH)
	var title_load_started_usec := Time.get_ticks_usec()
	_key_click(KEY_ENTER)
	if not _check(not retry.visible and bool(startup.get("_loading")),
			"Keyboard activation starts the title retry"):
		quit(1)
		return
	if not await _wait_for_scene(TITLE_SCENE_PATH, 900):
		_check(false, "Retry loads the stable Title scene")
		quit(1)
		return
	await process_frame
	var play := current_scene.get_node_or_null("ArtworkCanvas/TitleControls/PlayButton") as BaseButton
	if not _check(play != null and play.is_visible_in_tree() and play.has_focus(),
			"The loaded Title is interactive with Play focused"):
		quit(1)
		return
	var ready_msec := float(Time.get_ticks_usec() - title_load_started_usec) / 1000.0
	var loaded_title := current_scene
	current_scene = null
	root.remove_child(loaded_title)
	loaded_title.free()
	await process_frame
	play = null
	retry = null
	status = null
	startup = null
	startup_scene = null
	loaded_title = null
	print("Startup loader: retry, direct Title readiness, and focus passed; ready_ms=%.1f" % ready_msec)
	quit(0)


func _wait_for_retry(startup: Control, max_frames: int) -> bool:
	for _frame in range(max_frames):
		var retry := startup.get_node_or_null("ArtworkFrame/RibbonPanel/RibbonContents/ContentStack/RetryButton") as TextureButton
		if retry != null and retry.is_visible_in_tree():
			return true
		await process_frame
	return false


func _wait_for_scene(path: String, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if current_scene != null and current_scene.scene_file_path == path:
			return true
		await process_frame
	return current_scene != null and current_scene.scene_file_path == path


func _check(condition: bool, message: String) -> bool:
	if condition:
		return true
	push_error("FAIL: %s" % message)
	return false


func _touch_click(position: Vector2) -> void:
	for pressed in [true, false]:
		var finger := InputEventScreenTouch.new()
		finger.index = 1
		finger.position = position
		finger.pressed = pressed
		root.push_input(finger, true)


func _key_click(key: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		root.push_input(event, true)
