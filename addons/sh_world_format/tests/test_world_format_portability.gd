extends "res://tests/sandboxed_test.gd"
## Copies only the addon and its API example/tests into fresh Godot projects,
## imports them, then runs the API and boundary checks without game files.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_format/tests/test_world_format_portability.gd

const ADDON_SOURCE := "res://addons/sh_world_format"
const TESTS_SOURCE := "res://addons/sh_world_format/tests"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_world_format portability fixture\"\n"

var _checks := 0
var _failures := 0
var _temp_root := ""
var _owns_temp_root := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-world-format-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "Temporary root is unique"):
		quit(1)
		return
	if not _check(DirAccess.make_dir_absolute(_temp_root) == OK, "Create temporary root"):
		quit(1)
		return
	_owns_temp_root = true
	var project_path := _temp_root.path_join("portable")
	if _prepare_project(project_path):
		_run_fresh_project(project_path)
	var cleaned := _owns_temp_root and _remove_tree(_temp_root)
	_owns_temp_root = false
	_check(cleaned and not DirAccess.dir_exists_absolute(_temp_root), "Remove temporary project and import cache")
	print("=== SH_WORLD_FORMAT PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK, "Create fresh portable project"):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	if not _copy_tree(ADDON_SOURCE, project_path.path_join("addons/sh_world_format")):
		return false
	if not _copy_file("res://tests/sandboxed_test.gd", project_path.path_join("tests/sandboxed_test.gd")):
		return false
	if not _copy_file(TESTS_SOURCE.path_join("test_world_format.gd"), project_path.path_join("addons/sh_world_format/tests/test_world_format.gd")):
		return false
	if not _copy_file(TESTS_SOURCE.path_join("test_world_format_boundary.gd"), project_path.path_join("addons/sh_world_format/tests/test_world_format_boundary.gd")):
		return false
	if not _copy_tree(TESTS_SOURCE.path_join("examples"), project_path.path_join("addons/sh_world_format/tests/examples")):
		return false
	return _check(not FileAccess.file_exists(project_path.path_join("features/living_world/living_world.gd"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("levels")),
		"Fresh project starts without Strawberry Hollow content")


func _run_fresh_project(project_path: String) -> void:
	var imported := _execute(PackedStringArray(["--headless", "--editor", "--import", "--path", project_path]))
	_check(imported.code == 0, "Fresh Godot project import succeeds: %s" % imported.output)
	_check(not _has_script_error(imported.output), "Import has no script errors: %s" % imported.output)
	var test_paths := [
		"res://addons/sh_world_format/tests/examples/round_trip.gd",
		"res://addons/sh_world_format/tests/test_world_format.gd",
		"res://addons/sh_world_format/tests/test_world_format_boundary.gd",
	]
	for script_path in test_paths:
		var result := _execute(PackedStringArray(["--headless", "--path", project_path, "--script", script_path]))
		_check(result.code == 0, "%s passes in the fresh project: %s" % [script_path, result.output])
		_check(not _has_script_error(result.output), "%s has no script errors: %s" % [script_path, result.output])
	_check(FileAccess.file_exists(project_path.path_join(".godot/global_script_class_cache.cfg")),
		"Fresh import registers addon classes")


func _execute(args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var exit_code := OS.execute(OS.get_executable_path(), args, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": exit_code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") or lower.contains("failed to load script")


func _copy_tree(source_path: String, destination_path: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source_path)
	if not _check(DirAccess.dir_exists_absolute(source_absolute), "Source directory exists: %s" % source_path):
		return false
	if not _check(DirAccess.make_dir_recursive_absolute(destination_path) == OK, "Create copied directory: %s" % destination_path):
		return false
	for file in DirAccess.get_files_at(source_absolute):
		if not _copy_file(source_path.path_join(file), destination_path.path_join(file)):
			return false
	for child in DirAccess.get_directories_at(source_absolute):
		if child == "tests":
			continue
		if not _copy_tree(source_path.path_join(child), destination_path.path_join(child)):
			return false
	return true


func _copy_file(source_path: String, destination_path: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source_path)
	if not FileAccess.file_exists(source_absolute):
		return _check(false, "Source file exists: %s" % source_path)
	if DirAccess.make_dir_recursive_absolute(destination_path.get_base_dir()) != OK:
		return _check(false, "Create destination directory: %s" % destination_path.get_base_dir())
	return _check(DirAccess.copy_absolute(source_absolute, destination_path) == OK,
		"Copy %s" % source_path)


func _write_text(path: String, contents: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _check(false, "Create project settings directory")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _check(false, "Open project settings")
	file.store_string(contents)
	file.close()
	return _check(FileAccess.file_exists(path), "Write project settings")


func _remove_tree(path: String) -> bool:
	if not DirAccess.dir_exists_absolute(path):
		return true
	var directory := DirAccess.open(path)
	if directory == null:
		return false
	directory.include_hidden = true
	if directory.list_dir_begin() != OK:
		return false
	var clean_ok := true
	var entry := directory.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child_path := path.path_join(entry)
			if directory.current_is_dir():
				if not _remove_tree(child_path):
					clean_ok = false
			elif DirAccess.remove_absolute(child_path) != OK:
				clean_ok = false
		entry = directory.get_next()
	directory.list_dir_end()
	directory = null
	return DirAccess.remove_absolute(path) == OK and clean_ok
