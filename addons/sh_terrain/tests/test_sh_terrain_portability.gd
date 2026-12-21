extends "res://tests/sandboxed_test.gd"
## Copies only the addon and standalone tests into a fresh Godot project.

const ADDON_SOURCE := "res://addons/sh_terrain"
const TEST_SOURCE := "res://addons/sh_terrain/tests"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_terrain portability fixture\"\n"

var _checks := 0
var _failures := 0
var _temp_root := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-terrain-portability-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_check(not DirAccess.dir_exists_absolute(_temp_root), "Temporary project path is unique")
	if not _failures:
		DirAccess.make_dir_absolute(_temp_root)
		var project_path := _temp_root.path_join("portable")
		if _prepare_project(project_path):
			_run_fresh_project(project_path)
		_check(_remove_tree(_temp_root), "Temporary project and import cache are removed")
	print("=== SH_TERRAIN PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK, "Create portable Godot project"):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	if not _copy_tree(ADDON_SOURCE, project_path.path_join("addons/sh_terrain")):
		return false
	if not _copy_file("res://tests/sandboxed_test.gd", project_path.path_join("tests/sandboxed_test.gd")):
		return false
	for test_name in ["test_sh_terrain_brush.gd", "test_sh_terrain_adapter.gd", "test_sh_terrain_boundary.gd"]:
		if not _copy_file(TEST_SOURCE.path_join(test_name), project_path.path_join("addons/sh_terrain/tests").path_join(test_name)):
			return false
	return _check(not FileAccess.file_exists(project_path.path_join("features/living_world/living_world.gd"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("levels")),
		"Portable fixture contains no Strawberry Hollow game files")


func _run_fresh_project(project_path: String) -> void:
	var imported := _execute(["--headless", "--editor", "--import", "--path", project_path])
	_check(imported.code == 0 and not _has_script_error(imported.output),
		"Fresh addon import succeeds without script errors: %s" % imported.output)
	for script_path in [
		"res://addons/sh_terrain/tests/test_sh_terrain_brush.gd",
		"res://addons/sh_terrain/tests/test_sh_terrain_adapter.gd",
		"res://addons/sh_terrain/tests/test_sh_terrain_boundary.gd",
	]:
		var run := _execute(["--headless", "--path", project_path, "--script", script_path])
		_check(run.code == 0 and not _has_script_error(run.output),
			"%s passes in a clean project: %s" % [script_path, run.output])
	_check(FileAccess.file_exists(project_path.path_join(".godot/global_script_class_cache.cfg")),
		"Fresh project registers the public addon classes")


func _execute(arguments: Array) -> Dictionary:
	var output: Array = []
	var packed := PackedStringArray()
	for argument in arguments:
		packed.append(str(argument))
	var code := OS.execute(OS.get_executable_path(), packed, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") or lower.contains("failed to load script")


func _copy_tree(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not DirAccess.make_dir_recursive_absolute(destination) == OK:
		return _check(false, "Create %s" % destination)
	for file in DirAccess.get_files_at(source_absolute):
		if not _copy_file(source.path_join(file), destination.path_join(file)):
			return false
	for child in DirAccess.get_directories_at(source_absolute):
		if child == "tests":
			continue
		if not _copy_tree(source.path_join(child), destination.path_join(child)):
			return false
	return true


func _copy_file(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not FileAccess.file_exists(source_absolute):
		return _check(false, "Source exists: %s" % source)
	if DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) != OK:
		return _check(false, "Create destination %s" % destination.get_base_dir())
	return _check(DirAccess.copy_absolute(source_absolute, destination) == OK,
		"Copy %s" % source)


func _write_text(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _check(false, "Open %s" % path)
	file.store_string(contents)
	file.close()
	return _check(FileAccess.file_exists(path), "Write %s" % path)


func _remove_tree(path: String) -> bool:
	if not DirAccess.dir_exists_absolute(path):
		return true
	var directory := DirAccess.open(path)
	if directory == null:
		return false
	directory.include_hidden = true
	if directory.list_dir_begin() != OK:
		return false
	var clean := true
	var entry := directory.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child := path.path_join(entry)
			if directory.current_is_dir():
				clean = _remove_tree(child) and clean
			else:
				clean = DirAccess.remove_absolute(child) == OK and clean
		entry = directory.get_next()
	directory.list_dir_end()
	return DirAccess.remove_absolute(path) == OK and clean
