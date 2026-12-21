extends "res://tests/sandboxed_test.gd"
## Imports the addon and exercises its public API in a game-free Godot project.
## Run with: godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_placement/tests/test_sh_placement_portability.gd

const ADDON_SOURCE := "res://addons/sh_placement"
const EXAMPLE_SOURCE := "res://addons/sh_placement/tests/examples"
const BOUNDARY_SOURCE := "res://addons/sh_placement/tests/test_sh_placement_boundary.gd"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_placement portability fixture\"\n"

var _checks := 0
var _failures := 0
var _temp_root := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-placement-portability-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "temporary root is unique"):
		quit(1)
		return
	if not _check(DirAccess.make_dir_absolute(_temp_root) == OK, "create temporary root"):
		quit(1)
		return
	var clean_project := _temp_root.path_join("clean")
	if _prepare_project(clean_project):
		_run_clean_project(clean_project)
	var cleaned := _remove_tree(_temp_root)
	_check(cleaned and not DirAccess.dir_exists_absolute(_temp_root),
		"remove the disposable project and import cache")
	print("=== SH_PLACEMENT PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
			"create a clean Godot project"):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	if not _copy_tree(ADDON_SOURCE, project_path.path_join("addons/sh_placement")):
		return false
	if not _copy_tree(EXAMPLE_SOURCE, project_path.path_join("addons/sh_placement/tests/examples")):
		return false
	if not _copy_file("res://tests/sandboxed_test.gd",
			project_path.path_join("tests/sandboxed_test.gd")):
		return false
	if not _copy_file(BOUNDARY_SOURCE,
			project_path.path_join("addons/sh_placement/tests/test_sh_placement_boundary.gd")):
		return false
	return _check(not DirAccess.dir_exists_absolute(project_path.path_join(".godot"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("features"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("levels")),
		"fixture starts without import cache or game content")


func _run_clean_project(project_path: String) -> void:
	var imported := _execute(["--headless", "--editor", "--import", "--path", project_path])
	_check(imported.code == 0 and not _has_script_error(imported.output),
		"the addon imports in a clean project: %s" % imported.output)
	var class_cache_path := project_path.path_join(".godot/global_script_class_cache.cfg")
	var class_cache := FileAccess.get_file_as_string(class_cache_path) \
		if FileAccess.file_exists(class_cache_path) else ""
	_check(class_cache.contains("ShPlacementMeshColliderBuilder")
		and class_cache.contains("ShPlacementSelection"),
		"clean import registers the public placement and collider APIs")
	var boundary := _execute(["--headless", "--path", project_path, "--script",
		"res://addons/sh_placement/tests/test_sh_placement_boundary.gd"])
	_check(boundary.code == 0 and not _has_script_error(boundary.output)
		and boundary.output.contains("SH_PLACEMENT BOUNDARY:")
		and boundary.output.contains("0 failures"),
		"the copied API and generic collider example pass without game files: %s" % boundary.output)


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
	return condition


func _execute(arguments: Array) -> Dictionary:
	var packed := PackedStringArray()
	for argument: Variant in arguments:
		packed.append(str(argument))
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), packed, output, true)
	var lines := PackedStringArray()
	for line: Variant in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") \
		or lower.contains("failed to load script")


func _copy_tree(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not DirAccess.dir_exists_absolute(source_absolute):
		return _check(false, "source directory exists: %s" % source)
	if DirAccess.make_dir_recursive_absolute(destination) != OK:
		return _check(false, "create copied directory: %s" % destination)
	for file: String in DirAccess.get_files_at(source_absolute):
		if not _copy_file(source.path_join(file), destination.path_join(file)):
			return false
	for child: String in DirAccess.get_directories_at(source_absolute):
		if child == "tests":
			continue
		if not _copy_tree(source.path_join(child), destination.path_join(child)):
			return false
	return true


func _copy_file(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not FileAccess.file_exists(source_absolute):
		return _check(false, "source file exists: %s" % source)
	if DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) != OK:
		return _check(false, "create copied file directory: %s" % destination.get_base_dir())
	return _check(DirAccess.copy_absolute(source_absolute, destination) == OK,
		"copy %s" % source)


func _write_text(path: String, contents: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _check(false, "create project file directory")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "open project file for writing"):
		return false
	file.store_string(contents)
	file.close()
	return _check(FileAccess.file_exists(path), "write project file")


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
				if not _remove_tree(child):
					clean = false
			elif DirAccess.remove_absolute(child) != OK:
				clean = false
		entry = directory.get_next()
	directory.list_dir_end()
	directory = null
	return DirAccess.remove_absolute(path) == OK and clean
