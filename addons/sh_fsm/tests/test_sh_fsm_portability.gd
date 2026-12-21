extends "res://tests/sandboxed_test.gd"
## Copies only sh_fsm, its console examples, and its boundary check into fresh
## Godot projects. It imports and runs them, then proves the boundary scan with
## a seeded forbidden dependency in a separate disposable copy.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_fsm/tests/test_sh_fsm_portability.gd

const ADDON_SOURCE := "res://addons/sh_fsm"
const EXAMPLES_SOURCE := "res://addons/sh_fsm/tests/examples"
const BOUNDARY_SOURCE := "res://addons/sh_fsm/tests/test_sh_fsm_boundary.gd"
const BOUNDARY_UID_SOURCE := "res://addons/sh_fsm/tests/test_sh_fsm_boundary.gd.uid"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_fsm portability fixture\"\n"

var _checks := 0
var _failures := 0
var _temp_root := ""
var _owns_temp_root := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-fsm-portability-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "Unique temporary root does not already exist"):
		quit(1)
		return
	if not _check(DirAccess.make_dir_absolute(_temp_root) == OK, "Create unique temporary root"):
		quit(1)
		return
	_owns_temp_root = true
	var clean_project := _temp_root.path_join("clean")
	var negative_project := _temp_root.path_join("negative")
	if _prepare_project(clean_project):
		_run_clean_project(clean_project)
	if _prepare_project(negative_project):
		_run_negative_control(negative_project)
	var cleaned := _owns_temp_root and _remove_tree(_temp_root)
	_owns_temp_root = false
	_check(cleaned and not DirAccess.dir_exists_absolute(_temp_root),
		"Cleanup removes the disposable projects, including hidden import cache")
	print("=== SH_FSM PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
		"Create disposable project folder: %s" % project_path):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	var addon_dest := project_path.path_join("addons/sh_fsm")
	var examples_dest := project_path.path_join("addons/sh_fsm/tests/examples")
	if not _copy_tree(ADDON_SOURCE, addon_dest):
		return false
	if not _copy_tree(EXAMPLES_SOURCE, examples_dest):
		return false
	if not _copy_file("res://tests/sandboxed_test.gd", project_path.path_join("tests/sandboxed_test.gd")):
		return false
	if not _copy_file(BOUNDARY_SOURCE, project_path.path_join("addons/sh_fsm/tests/test_sh_fsm_boundary.gd")):
		return false
	if FileAccess.file_exists(BOUNDARY_UID_SOURCE):
		if not _copy_file(BOUNDARY_UID_SOURCE, project_path.path_join("addons/sh_fsm/tests/test_sh_fsm_boundary.gd.uid")):
			return false
	return _check(not DirAccess.dir_exists_absolute(project_path.path_join(".godot")),
		"Fresh project starts without an import cache")


func _run_clean_project(project_path: String) -> void:
	var import_args := PackedStringArray(["--headless", "--editor", "--import", "--path", project_path])
	var imported := _execute(import_args)
	_check(imported.code == 0, "Fresh project clean import exits successfully: %s" % imported.output)
	_check(not _has_script_error(imported.output), "Clean import has no script errors: %s" % imported.output)
	var cache_path := project_path.path_join(".godot/global_script_class_cache.cfg")
	_check(FileAccess.file_exists(cache_path)
		and FileAccess.get_file_as_string(cache_path).contains("ShFsmMachine"),
		"Clean import registers the addon's global classes")
	_check(not FileAccess.file_exists(project_path.path_join("settings/game_settings.gd"))
		and not DirAccess.dir_exists_absolute(project_path.path_join("features")),
		"Disposable project contains no Strawberry Hollow game files")

	_run_example(project_path, "res://addons/sh_fsm/tests/examples/timed_gate.gd", [
		"TRANSITION start -> closed",
		"REJECT closed --request_open--> rejected (gate_locked)",
		"TRANSITION closed --request_open/open_gate--> opening",
		"TRANSITION opening --opening_elapsed/finish_opening--> open",
		"TRANSITION open --hold_elapsed/close_gate--> closing",
		"TRANSITION closing --closing_elapsed/finish_closing--> closed",
		"Timed gate history (oldest first):",
		"rev=5 closing --closing_elapsed/finish_closing--> closed",
	])
	_run_example(project_path, "res://addons/sh_fsm/tests/examples/two_workers.gd", [
		"TRANSITION maple: start -> idle",
		"TRANSITION kiln: start -> idle",
		"TRANSITION maple: idle --order_requested/assign_order--> assigned",
		"REJECT kiln: idle --order_requested--> rejected (tool_unavailable)",
		"TRANSITION kiln: idle --order_requested/assign_order--> assigned",
		"TRANSITION maple: assigned --begin_work/begin_order--> working",
		"TRANSITION kiln: assigned --begin_work/begin_order--> working",
		"TRANSITION maple: working --order_completed/complete_order--> completed",
		"TRANSITION kiln: working --order_completed/complete_order--> completed",
		"Maple history (oldest first):",
		"rev=4 working --order_completed/complete_order--> completed",
		"Kiln history (oldest first):",
		"rev=4 working --order_completed/complete_order--> completed",
	])
	var boundary := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script",
		"res://addons/sh_fsm/tests/test_sh_fsm_boundary.gd",
	]))
	_check(boundary.code == 0 and boundary.output.contains("PASS sh_fsm boundary:"),
		"Copied addon passes its boundary test: %s" % boundary.output)
	_check(not _has_script_error(boundary.output), "Boundary test has no script errors: %s" % boundary.output)


func _run_example(project_path: String, script_path: String, expected_lines: Array[String]) -> void:
	var result := _execute(PackedStringArray(["--headless", "--path", project_path, "--script", script_path]))
	_check(result.code == 0, "%s exits successfully: %s" % [script_path, result.output])
	_check(not _has_script_error(result.output), "%s has no script errors: %s" % [script_path, result.output])
	_check(_contains_in_order(result.output, expected_lines),
		"%s prints the expected ordered outcomes: %s" % [script_path, result.output])


func _run_negative_control(project_path: String) -> void:
	var machine_path := project_path.path_join("addons/sh_fsm/sh_fsm_machine.gd")
	var machine_source := FileAccess.get_file_as_string(machine_path)
	if not _check(not machine_source.is_empty(), "Read disposable machine source for the negative control"):
		return
	var probe := "\nfunc _boundary_probe() -> Node:\n\treturn Engine.get_main_loop().root.get_node(\"/root/WorldClock\")\n"
	if not _write_text(machine_path, machine_source + probe):
		return
	var result := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script",
		"res://addons/sh_fsm/tests/test_sh_fsm_boundary.gd",
	]))
	_check(result.code != 0 and result.output.contains("names WorldClock")
		and result.output.contains("names a scene-tree singleton path"),
		"Seeded game dependency makes the boundary test fail for that dependency: %s" % result.output)
	_check(not _has_script_error(result.output),
		"Negative control fails in the boundary scanner, not during script parsing: %s" % result.output)


func _execute(args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") or lower.contains("failed to load script")


func _contains_in_order(output: String, expected_lines: Array[String]) -> bool:
	var cursor := 0
	for expected in expected_lines:
		var found_at := output.find(expected, cursor)
		if found_at < 0:
			return false
		cursor = found_at + expected.length()
	return true


func _copy_tree(source_path: String, destination_path: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source_path)
	if not DirAccess.dir_exists_absolute(source_absolute):
		return _check(false, "Source directory exists: %s" % source_path)
	if DirAccess.make_dir_recursive_absolute(destination_path) != OK:
		return _check(false, "Create copied directory: %s" % destination_path)
	for file in DirAccess.get_files_at(source_absolute):
		if DirAccess.copy_absolute(source_absolute.path_join(file), destination_path.path_join(file)) != OK:
			return _check(false, "Copy %s/%s" % [source_path, file])
	for subdirectory in DirAccess.get_directories_at(source_absolute):
		if subdirectory == "tests":
			continue
		if not _copy_tree(source_absolute.path_join(subdirectory), destination_path.path_join(subdirectory)):
			return false
	return true


func _copy_file(source_path: String, destination_path: String) -> bool:
	var source_absolute := ProjectSettings.globalize_path(source_path)
	if not FileAccess.file_exists(source_absolute):
		return _check(false, "Source file exists: %s" % source_path)
	var parent := destination_path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(parent) != OK:
		return _check(false, "Create copied file directory: %s" % parent)
	return _check(DirAccess.copy_absolute(source_absolute, destination_path) == OK,
		"Copy %s" % source_path)


func _write_text(path: String, contents: String) -> bool:
	var parent := path.get_base_dir()
	if DirAccess.make_dir_recursive_absolute(parent) != OK:
		return _check(false, "Create output directory: %s" % parent)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "Open output file: %s" % path):
		return false
	file.store_string(contents)
	return _check(file.get_error() == OK, "Write output file: %s" % path)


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
