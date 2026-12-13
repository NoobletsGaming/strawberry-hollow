extends "res://tests/sandboxed_test.gd"

const BinderScript := preload("res://features/world_editor/world_designer_level_binder.gd")
const RootScript := preload("res://features/world_loading/authored_world_root.gd")
const LibraryScript := preload("res://features/vegetation/brush_authoring/my_brushes_library.gd")
const SaveHubScript := preload("res://addons/sh_save/save_hub.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var save_hub := root.get_node_or_null(^"SaveHub") as SaveHubScript
	_check(save_hub != null and save_hub.app != null,
		"the app SaveHub scope exists before a world binds its brush library")
	if save_hub == null or save_hub.app == null:
		_finish()
		return
	var first_world := RootScript.new() as AuthoredWorldRoot
	var first_binder: Node = BinderScript.new()
	root.add_child(first_world)
	first_world.add_child(first_binder)
	_check(bool(first_binder.call("_bind_brush_library", first_world)),
		"the first authored-world binder registers My Brushes in the app scope")
	var first_library := first_binder.get("_brush_library") as MyBrushesLibrary
	if first_library == null:
		_finish()
		return
	var saved := first_library.save_as_new({
		"name": "World A Meadow",
		"favorite": false,
		"species": [{"asset_id": "nature.plant.moss_tuft", "share": 58}],
	})
	var saved_id := str(saved.get("id", ""))
	_check(not saved_id.is_empty() and first_library.toggle_favorite(saved_id)
		and first_library.save_now(),
		"a personal brush writes through the app scope while world A is open")
	first_world.remove_child(first_binder)
	await process_frame
	_check(save_hub.app.participants().has(first_library),
		"leaving a world keeps the participant registered for the app lifetime")
	first_binder.queue_free()
	first_world.queue_free()
	await process_frame
	var second_world := RootScript.new() as AuthoredWorldRoot
	var second_binder: Node = BinderScript.new()
	root.add_child(second_world)
	second_world.add_child(second_binder)
	_check(bool(second_binder.call("_bind_brush_library", second_world)),
		"a second authored-world binder resolves My Brushes")
	var second_library := second_binder.get("_brush_library") as MyBrushesLibrary
	if second_library == null:
		_finish()
		return
	_check(second_library == first_library \
		and second_library.recipe(saved_id).get("name", "") == "World A Meadow" \
		and bool(second_library.recipe(saved_id).get("favorite", false)),
		"world B reuses the same app recipe and favorite state")
	_check(second_library.save_now(), "world B can save the app-scoped library")

	var restarted_scope := SaveScope.new(save_hub.app.dir)
	var restarted_library := LibraryScript.new() as MyBrushesLibrary
	_check(restarted_scope.register(restarted_library)
		and restarted_library.recipe(saved_id).get("name", "") == "World A Meadow" \
		and bool(restarted_library.recipe(saved_id).get("favorite", false)),
		"a fresh app scope reopens the recipe after an app restart")
	restarted_scope.close()
	second_world.remove_child(second_binder)
	second_binder.queue_free()
	second_world.queue_free()
	await process_frame
	_finish()


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		printerr("FAIL: ", message)


func _finish() -> void:
	print("=== FOLIAGE APP LIFETIME: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)
