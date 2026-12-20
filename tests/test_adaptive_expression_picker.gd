extends "res://tests/sandboxed_test.gd"

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", message)


func _run() -> void:
	for path in ["res://levels/intro_home/intro_home.tscn",
			"res://levels/rooftop_gym/rooftop_parkour_gym.tscn"]:
		var scene := (load(path) as PackedScene).instantiate() as Node3D
		if path.contains("intro_home"):
			scene.set("save_path", "")
		root.add_child(scene)
		current_scene = scene
		await process_frame
		var pickers := scene.find_children("EmojiPicker", "CanvasLayer", true, false)
		_check(pickers.size() == 1, "One picker is bound for %s" % path)
		if pickers.size() == 1:
			var picker := pickers[0]
			var face := scene.find_child("HeroFace", true, false)
			var director := scene.find_child("ExpressionDirector", true, false)
			_check(face != null and director != null, "Actor has a face and director")
			picker.call("open_picker")
			_check(bool(picker.call("is_open")), "Picker opens")
			picker.call("_apply_expression", 4, false)
			_check(face != null and str(face.call("get_expression")) == "excited",
				"Selection reaches HeroFace")
			picker.call("close_picker")
			_check(not bool(picker.call("is_open")), "Picker closes")
			picker.call("_clear_active_expression")
			_check(face != null and str(face.call("get_expression")) != "excited",
				"Clearing selection restores automatic face")
		root.remove_child(scene)
		scene.free()
		await process_frame
	print("Adaptive expression picker: %d failures" % _failures)
	quit(1 if _failures else 0)
