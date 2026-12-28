extends "res://tests/sandboxed_test.gd"
## Imports and runs the example and boundary test in a fresh Godot project.
## The fixture has only the addon and the minimum test/launcher scaffolding.
## Every child receives a disposable user folder. A seeded forbidden dependency
## proves the copied boundary test can detect a violation.

const UserDirSandbox := preload("res://tools/sandbox/user_dir_sandbox.gd")
const ADDON_SOURCE := "res://addons/sh_perf_recorder"
const BOUNDARY := "res://addons/sh_perf_recorder/tests/test_sh_perf_recorder_boundary.gd"
const EXAMPLE := "res://addons/sh_perf_recorder/examples/synthetic_timeline.gd"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_perf_recorder portability fixture\"\n"
const SUPPORT_FILES := [
	"res://tests/sandboxed_test.gd",
	"res://tools/launch.gd",
	"res://tools/sandbox/user_dir_sandbox.gd",
	BOUNDARY,
]

var _checks := 0
var _failures := 0
var _temp_root := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-perf-recorder-portability-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec()
	])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "Temporary root is unique"):
		quit(1)
		return
	if not _check(DirAccess.make_dir_absolute(_temp_root) == OK, "Create temporary root"):
		quit(1)
		return
	var project := _temp_root.path_join("project")
	if _prepare_project(project):
		_run_clean_project(project)
		_run_negative_control(project)
	UserDirSandbox.remove_tree(_temp_root)
	_check(not DirAccess.dir_exists_absolute(_temp_root), "Remove the disposable project and user data")
	print("=== SH_PERF_RECORDER PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition


func _prepare_project(project: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project) == OK, "Create clean project"):
		return false
	if not _write_text(project.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	if not _copy_tree(ADDON_SOURCE, project.path_join("addons/sh_perf_recorder")):
		return false
	for source: String in SUPPORT_FILES:
		if not _copy_file(source, project.path_join(source.trim_prefix("res://"))):
			return false
		var uid := source + ".uid"
		if FileAccess.file_exists(uid):
			if not _copy_file(uid, project.path_join(uid.trim_prefix("res://"))):
				return false
	return _check(not DirAccess.dir_exists_absolute(project.path_join(".godot")),
		"Clean project starts without an import cache")


func _run_clean_project(project: String) -> void:
	var imported := _execute(PackedStringArray(["--headless", "--editor", "--import", "--path", project]))
	_check(imported.code == 0, "Clean import succeeds: %s" % imported.output)
	_check(not _has_script_error(imported.output), "Clean import has no script errors: %s" % imported.output)
	_check(not DirAccess.dir_exists_absolute(project.path_join("features"))
		and not DirAccess.dir_exists_absolute(project.path_join("levels"))
		and not DirAccess.dir_exists_absolute(project.path_join("settings")),
		"Fixture contains no game directories")
	var example := _launch(project, EXAMPLE)
	_check(example.code == 0, "Standalone example succeeds: %s" % example.output)
	_check(not _has_script_error(example.output), "Standalone example has no script errors: %s" % example.output)
	_check(example.output.contains("measured overlap scene_attach")
		and example.output.contains("cause unknown"),
		"Standalone example distinguishes measured overlap from unknown: %s" % example.output)
	var boundary := _launch(project, BOUNDARY)
	_check(boundary.code == 0 and boundary.output.contains("PASS sh_perf_recorder boundary:"),
		"Copied addon passes its boundary test: %s" % boundary.output)
	_check(not _has_script_error(boundary.output), "Boundary has no script errors: %s" % boundary.output)


func _run_negative_control(project: String) -> void:
	var core_path := project.path_join("addons/sh_perf_recorder/perf_recorder.gd")
	var source := FileAccess.get_file_as_string(core_path)
	if not _check(not source.is_empty(), "Read copied recorder for negative control"):
		return
	var probe := "\nfunc _boundary_probe() -> void:\n\tget_node(\"/root/WorldClock\")\n"
	if not _write_text(core_path, source + probe):
		return
	var boundary := _launch(project, BOUNDARY)
	_check(boundary.code != 0 and boundary.output.contains("names WorldClock")
		and boundary.output.contains("names a scene-tree singleton path"),
		"Seeded game dependency fails the copied boundary test: %s" % boundary.output)
	_check(not _has_script_error(boundary.output),
		"Negative control fails in the scanner without script errors: %s" % boundary.output)


## Use the launcher in the fixture so the example and test never touch a real
## user folder. The outer process also has its own disposable home.
func _launch(project: String, script: String) -> Dictionary:
	return _execute(PackedStringArray([
		"--headless", "--path", project, "--script", "res://tools/launch.gd",
		"--", "--", "--headless", "--script", script,
	]))


func _execute(args: PackedStringArray) -> Dictionary:
	var home := _temp_root.path_join("home")
	DirAccess.make_dir_recursive_absolute(home)
	var saved := UserDirSandbox.save_env()
	UserDirSandbox.point_at(home)
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	UserDirSandbox.restore(saved)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") or lower.contains("failed to load script")


func _copy_tree(source: String, destination: String) -> bool:
	var absolute := ProjectSettings.globalize_path(source)
	if not _check(DirAccess.dir_exists_absolute(absolute), "Source directory exists: %s" % source):
		return false
	if not _check(DirAccess.make_dir_recursive_absolute(destination) == OK, "Create %s" % destination):
		return false
	for file in DirAccess.get_files_at(absolute):
		if not _copy_file(source.path_join(file), destination.path_join(file)):
			return false
	for subdirectory in DirAccess.get_directories_at(absolute):
		if subdirectory == "tests":
			continue
		if not _copy_tree(source.path_join(subdirectory), destination.path_join(subdirectory)):
			return false
	return true


func _copy_file(source: String, destination: String) -> bool:
	var absolute := ProjectSettings.globalize_path(source)
	if not _check(FileAccess.file_exists(absolute), "Source file exists: %s" % source):
		return false
	if not _check(DirAccess.make_dir_recursive_absolute(destination.get_base_dir()) == OK,
			"Create destination directory"):
		return false
	return _check(DirAccess.copy_absolute(absolute, destination) == OK, "Copy %s" % source)


func _write_text(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "Open output file: %s" % path):
		return false
	file.store_string(contents)
	return _check(file.get_error() == OK, "Write output file: %s" % path)
