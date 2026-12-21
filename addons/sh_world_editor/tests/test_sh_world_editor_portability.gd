extends "res://tests/sandboxed_test.gd"
## Imports and exercises only sh_world_editor in fresh, game-free Godot projects.
## Run with: godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_editor/tests/test_sh_world_editor_portability.gd

const ADDON_SOURCE := "res://addons/sh_world_editor"
const BOUNDARY_SOURCE := "res://addons/sh_world_editor/tests/test_sh_world_editor_boundary.gd"
const RUNTIME_SOURCE := "res://addons/sh_world_editor/tests/test_sh_world_editor_runtime.gd"
const EXAMPLE_SOURCE := "res://addons/sh_world_editor/tests/examples"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_world_editor portability fixture\"\n\n[input_devices]\npointing/emulate_touch_from_mouse=true\npointing/emulate_mouse_from_touch=false\n"

var _checks: int = 0
var _failures: int = 0
var _temp_root: String = ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-world-editor-portability-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()
	])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "temporary root is unique"):
		quit(1)
		return
	if not _check(DirAccess.make_dir_absolute(_temp_root) == OK, "create temporary root"):
		quit(1)
		return
	var clean_project := _temp_root.path_join("clean")
	var negative_project := _temp_root.path_join("negative")
	if _prepare_project(clean_project):
		_run_clean_project(clean_project)
	if _prepare_project(negative_project):
		_run_negative_control(negative_project)
	var cleaned := _remove_tree(_temp_root)
	_check(cleaned and not DirAccess.dir_exists_absolute(_temp_root),
		"remove both disposable projects and hidden import caches")
	print("=== SH_WORLD_EDITOR PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
	return condition


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
		"create disposable project %s" % project_path):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	if not _copy_tree(ADDON_SOURCE, project_path.path_join("addons/sh_world_editor")):
		return false
	if not _copy_tree(EXAMPLE_SOURCE, project_path.path_join("addons/sh_world_editor/tests/examples")):
		return false
	if not _copy_file("res://tests/sandboxed_test.gd", project_path.path_join("tests/sandboxed_test.gd")):
		return false
	for source in [BOUNDARY_SOURCE, RUNTIME_SOURCE]:
		var relative: String = str(source).trim_prefix("res://")
		if not _copy_file(source, project_path.path_join(relative)):
			return false
	return _check(not DirAccess.dir_exists_absolute(project_path.path_join(".godot")),
		"fresh fixture starts without an import cache")


func _run_clean_project(project_path: String) -> void:
	var imported := _execute(PackedStringArray(["--headless", "--editor", "--import", "--path", project_path]))
	_check(imported.code == 0, "fresh addon-only import succeeds: %s" % imported.output)
	_check(not _has_script_error(imported.output), "fresh import has no parse/load errors: %s" % imported.output)
	var class_cache := project_path.path_join(".godot/global_script_class_cache.cfg")
	_check(FileAccess.file_exists(class_cache)
		and FileAccess.get_file_as_string(class_cache).contains("ShWorldEditorSession"),
		"clean project registers the public addon classes")
	_check(not DirAccess.dir_exists_absolute(project_path.path_join("features"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("levels")),
		"fixture contains no Strawberry Hollow content")
	_run_script(project_path, "res://addons/sh_world_editor/tests/examples/basic_session.gd", [
		"PASS: the portable session scene loads",
		"PASS: session begins",
		"OPERATION PREVIEW",
		"OPERATION APPLY",
		"PASS: close restores the camera that was current before entry",
	])
	_run_script(project_path, "res://addons/sh_world_editor/tests/test_sh_world_editor_runtime.gd", [
		"PASS: camera centre ray hits its focus pivot",
		"PASS: native screen touch reaches the default toolbar Focus button",
		"PASS: second contact over toolbar immediately cancels the active preview token",
		"PASS: third contact cannot acquire or reassign tool capture",
		"PASS: two-finger navigation pans, pinches, and twists the camera",
	])
	_run_script(project_path, "res://addons/sh_world_editor/tests/test_sh_world_editor_boundary.gd", [
		"PASS sh_world_editor boundary:",
	])


func _run_script(project_path: String, script_path: String, expected: Array[String]) -> void:
	var result := _execute(PackedStringArray(["--headless", "--path", project_path, "--script", script_path]))
	_check(result.code == 0, "%s exits successfully: %s" % [script_path, result.output])
	_check(not _has_script_error(result.output), "%s has no script errors: %s" % [script_path, result.output])
	_check(_contains_in_order(result.output, expected),
		"%s reports each expected outcome in order: %s" % [script_path, result.output])


func _run_negative_control(project_path: String) -> void:
	var script_path := project_path.path_join("addons/sh_world_editor/sh_world_editor_session.gd")
	var original := FileAccess.get_file_as_string(script_path)
	if not _check(not original.is_empty(), "read disposable session for boundary negative control"):
		return
	var probe := "\nfunc _boundary_probe() -> Node:\n\treturn Engine.get_main_loop().root.get_node(\"/root/WorldClock\")\n"
	if not _write_text(script_path, original + probe):
		return
	var boundary := _execute(PackedStringArray([
		"--headless", "--path", project_path,
		"--script", "res://addons/sh_world_editor/tests/test_sh_world_editor_boundary.gd",
	]))
	_check(boundary.code != 0 and boundary.output.contains("names WorldClock")
		and boundary.output.contains("names a scene-tree singleton path"),
		"seeded game dependency fails the boundary check: %s" % boundary.output)
	_check(not _has_script_error(boundary.output),
		"negative control fails in the scanner, not in script parsing: %s" % boundary.output)


func _execute(arguments: PackedStringArray) -> Dictionary:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), arguments, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var value := output.to_lower()
	return value.contains("script error") or value.contains("parse error") or value.contains("failed to load script")


func _contains_in_order(output: String, expected: Array[String]) -> bool:
	var cursor := 0
	for line in expected:
		var found := output.find(line, cursor)
		if found < 0:
			return false
		cursor = found + line.length()
	return true


func _copy_tree(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not DirAccess.dir_exists_absolute(source_absolute):
		return _check(false, "source directory exists: %s" % source)
	if DirAccess.make_dir_recursive_absolute(destination) != OK:
		return _check(false, "create destination directory %s" % destination)
	for file in DirAccess.get_files_at(source_absolute):
		if DirAccess.copy_absolute(source_absolute.path_join(file), destination.path_join(file)) != OK:
			return _check(false, "copy %s/%s" % [source, file])
	for subdirectory in DirAccess.get_directories_at(source_absolute):
		if subdirectory == "tests":
			continue
		if not _copy_tree(source_absolute.path_join(subdirectory), destination.path_join(subdirectory)):
			return false
	return true


func _copy_file(source: String, destination: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source)
	if not FileAccess.file_exists(source_absolute):
		return _check(false, "source file exists: %s" % source)
	if DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) != OK:
		return _check(false, "create destination parent for %s" % destination)
	return _check(DirAccess.copy_absolute(source_absolute, destination) == OK,
		"copy %s" % source)


func _write_text(path: String, contents: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _check(false, "create parent directory for %s" % path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "open %s for writing" % path):
		return false
	file.store_string(contents)
	return _check(file.get_error() == OK, "write %s" % path)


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
