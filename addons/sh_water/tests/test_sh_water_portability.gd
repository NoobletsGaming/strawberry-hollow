extends "res://tests/sandboxed_test.gd"
## Copies only sh_water into a clean Godot project and runs its portable demo.

const ADDON_SOURCE := "res://addons/sh_water"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_water portability fixture\"\n"

var _checks := 0
var _failures := 0
var _temp_root := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-water-portability-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	_check(not DirAccess.dir_exists_absolute(_temp_root), "Temporary project path is unique")
	if _failures == 0:
		_check(DirAccess.make_dir_absolute(_temp_root) == OK, "Create temporary project root")
		var project_path := _temp_root.path_join("portable")
		if _prepare_project(project_path):
			_run_fresh_project(project_path)
	_check(_remove_tree(_temp_root), "Temporary project and import cache are removed")
	print("=== SH_WATER_PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
			"Create clean Godot project"):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	return _copy_tree(ADDON_SOURCE, project_path.path_join("addons/sh_water"))


func _run_fresh_project(project_path: String) -> void:
	var imported := _execute(["--headless", "--editor", "--import", "--path", project_path])
	_check(imported.code == 0 and not _has_script_error(imported.output),
		"Fresh Godot project imports sh_water without script errors: %s" % imported.output)
	var smoke := _execute(["--headless", "--path", project_path, "--script",
		"res://addons/sh_water/examples/water_model_smoke.gd"])
	_check(smoke.code == 0 and smoke.output.contains("sh_water smoke passed")
		and not _has_script_error(smoke.output),
		"Portable water-model example runs without Strawberry Hollow: %s" % smoke.output)
	_check(not DirAccess.dir_exists_absolute(project_path.path_join("features"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("levels")),
		"Clean project contains no game-owned feature or level files")


func _execute(arguments: Array) -> Dictionary:
	var packed := PackedStringArray()
	for argument in arguments:
		packed.append(str(argument))
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), packed, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") \
		or lower.contains("failed to load script")


func _copy_tree(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not _check(DirAccess.make_dir_recursive_absolute(destination) == OK,
			"Create %s" % destination):
		return false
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
	if not _check(DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) == OK,
			"Create destination %s" % destination.get_base_dir()):
		return false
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
	if directory == null or directory.list_dir_begin() != OK:
		return false
	directory.include_hidden = true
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


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
