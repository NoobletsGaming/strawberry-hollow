extends "res://tests/sandboxed_test.gd"
## The retired grass plugin must stay out of project startup and exports.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var old_addon := "simple" + "grasstextured"
	var project := FileAccess.get_file_as_string("res://project.godot")
	var exports := FileAccess.get_file_as_string("res://export_presets.cfg")
	var config := ConfigFile.new()
	var failures := 0
	if config.load("res://project.godot") != OK:
		printerr("FAIL: Cannot read project settings")
		quit(1)
		return
	for condition: bool in [
		not DirAccess.dir_exists_absolute("res://addons/" + old_addon),
		not project.to_lower().contains(old_addon),
		not project.contains("SimpleGrass="),
		not project.contains("\nsgt_"),
		not exports.to_lower().contains(old_addon),
	]:
		if not condition:
			failures += 1
			printerr("FAIL: Retired grass dependency remains in project settings or exports")
	print("=== GRASS DEPENDENCY RETIREMENT: %d failures ===" % failures)
	quit(1 if failures else 0)
