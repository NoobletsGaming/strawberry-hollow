extends "res://tests/sandboxed_test.gd"
## Import only the addon and run its checks in a fresh Godot project.

const Sandbox := preload("res://tools/sandbox/user_dir_sandbox.gd")
const PROJECT := 'config_version=5\n\n[application]\nconfig/name="Grass portability"\n'
const SUPPORT := [
	"tests/sandboxed_test.gd",
	"tests/run_all.gd",
	"tools/sandbox/user_dir_sandbox.gd",
	"addons/sh_grass/tests/test_sh_grass_boundary.gd",
	"addons/sh_grass/tests/test_sh_grass_renderer.gd",
]

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var temp := OS.get_temp_dir().path_join("grass-portability-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if DirAccess.dir_exists_absolute(temp) or DirAccess.make_dir_absolute(temp) != OK:
		printerr("FAIL: Could not create fresh temporary folder")
		quit(1)
		return
	var project := temp.path_join("project")
	var home := temp.path_join("home")
	var ready := DirAccess.make_dir_recursive_absolute(project) == OK \
		and DirAccess.make_dir_recursive_absolute(home) == OK
	_check(ready, "Create isolated project and home")
	if ready:
		ready = _write(project.path_join("project.godot"), PROJECT) \
			and _copy_tree("res://addons/sh_grass", project.path_join("addons/sh_grass"))
		for path: String in SUPPORT:
			var dest := project.path_join(path)
			if DirAccess.make_dir_recursive_absolute(dest.get_base_dir()) != OK \
					or DirAccess.copy_absolute(ProjectSettings.globalize_path("res://" + path), dest) != OK:
				ready = false
				_check(false, "Copy " + path)
		ready = ready and _write(project.path_join("tests/run_all.json"), '{"diagnostics": []}')
		_check(ready, "Copy addon and test support")
	if ready:
		_check(not DirAccess.dir_exists_absolute(project.path_join(".godot")), "Import cache starts empty")
		var env := Sandbox.save_env()
		Sandbox.point_at(home)
		var imported := _execute(PackedStringArray(["--headless", "--editor", "--import", "--path", project]))
		_check(imported.code == 0 and not _has_error(imported.output), "Fresh import: " + imported.output)
		# Only the two explicitly copied tests are discovered in the clean project.
		var result := _execute(PackedStringArray(["--headless", "--path", project,
			"--script", "res://tests/run_all.gd", "--", "--filter", "sh_grass", "--jobs", "1"]))
		_check(result.code == 0 and result.output.contains("test_sh_grass_boundary.gd")
			and result.output.contains("test_sh_grass_renderer.gd")
			and result.output.contains("Summary: 2 PASS") and not _has_error(result.output),
			"Clean project boundary and renderer checks: " + result.output)
		Sandbox.restore(env)
	Sandbox.remove_tree(temp)
	_check(not DirAccess.dir_exists_absolute(temp), "Remove temporary project and home")
	print("=== SH_GRASS PORTABILITY: %d failures ===" % _failures)
	quit(1 if _failures else 0)


func _execute(args: PackedStringArray) -> Dictionary:
	var lines: Array = []
	var code := OS.execute(OS.get_executable_path(), args, lines, true)
	var output := ""
	for line in lines:
		output += str(line)
	return {"code": code, "output": output}


func _has_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") \
		or lower.contains("failed to load script") or lower.contains("error:")


func _copy_tree(source: String, destination: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(destination) != OK:
		return false
	for file in DirAccess.get_files_at(source):
		if DirAccess.copy_absolute(ProjectSettings.globalize_path(source.path_join(file)),
				destination.path_join(file)) != OK:
			return false
	for sub in DirAccess.get_directories_at(source):
		if sub == "tests":
			continue
		if not _copy_tree(source.path_join(sub), destination.path_join(sub)):
			return false
	return true


func _write(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(contents)
	return file.get_error() == OK


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL " + message)
