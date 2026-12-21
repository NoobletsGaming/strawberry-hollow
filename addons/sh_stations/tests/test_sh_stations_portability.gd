extends "res://tests/sandboxed_test.gd"
## Copies only sh_stations and its declared dependencies into clean
## Godot projects, imports their class cache, and runs the example and scanner.

const STATIONS_SOURCE := "res://addons/sh_stations"
const CHARACTER_SOURCE := "res://addons/sh_character"
const FSM_SOURCE := "res://addons/sh_fsm"
const EXAMPLE_PATH := "res://addons/sh_stations/examples/standalone_stations.gd"
const BOUNDARY_SOURCE := "res://addons/sh_stations/tests/test_sh_stations_boundary.gd"
const BOUNDARY_UID_SOURCE := "res://addons/sh_stations/tests/test_sh_stations_boundary.gd.uid"
const PROJECT_CONTENTS := "config_version=5\n\n[application]\nconfig/name=\"sh_stations portability fixture\"\nconfig/features=PackedStringArray(\"4.7\", \"Mobile\")\n"

var _checks: int = 0
var _failures: int = 0
var _temp_root: String = ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_temp_root = OS.get_temp_dir().path_join("sh-stations-portability-%d-%d" % [
		OS.get_process_id(), Time.get_ticks_usec(),
	])
	if not _check(not DirAccess.dir_exists_absolute(_temp_root), "Temporary root is unique"):
		quit(1)
		return
	_check(DirAccess.make_dir_absolute(_temp_root) == OK, "Create disposable project root")
	var clean_project := _temp_root.path_join("clean")
	var negative_project := _temp_root.path_join("negative")
	if _prepare_project(clean_project):
		_run_clean_project(clean_project)
	if _prepare_project(negative_project):
		_run_negative_control(negative_project)
	var cleaned := _remove_tree(_temp_root)
	_check(cleaned and not DirAccess.dir_exists_absolute(_temp_root),
		"Cleanup removes disposable projects and hidden import caches")
	print("=== SH_STATIONS PORTABILITY: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _prepare_project(project_path: String) -> bool:
	if not _check(DirAccess.make_dir_recursive_absolute(project_path) == OK,
		"Create project folder: %s" % project_path):
		return false
	if not _write_text(project_path.path_join("project.godot"), PROJECT_CONTENTS):
		return false
	if not _copy_tree(STATIONS_SOURCE, project_path.path_join("addons/sh_stations")):
		return false
	if not _copy_tree(CHARACTER_SOURCE, project_path.path_join("addons/sh_character")):
		return false
	if not _copy_tree(FSM_SOURCE, project_path.path_join("addons/sh_fsm")):
		return false
	if not _copy_file("res://tests/sandboxed_test.gd", project_path.path_join("tests/sandboxed_test.gd")):
		return false
	if not _copy_file(BOUNDARY_SOURCE, project_path.path_join("tests/test_sh_stations_boundary.gd")):
		return false
	if FileAccess.file_exists(BOUNDARY_UID_SOURCE):
		if not _copy_file(BOUNDARY_UID_SOURCE, project_path.path_join("tests/test_sh_stations_boundary.gd.uid")):
			return false
	return _check(not DirAccess.dir_exists_absolute(project_path.path_join(".godot")),
		"Disposable project starts without a Godot cache")


func _run_clean_project(project_path: String) -> void:
	var imported := _execute(PackedStringArray([
		"--headless", "--editor", "--import", "--path", project_path,
	]))
	_check(imported.code == 0, "Clean project import succeeds: %s" % imported.output)
	_check(not _has_script_error(imported.output), "Clean import has no script errors: %s" % imported.output)
	var cache_path := project_path.path_join(".godot/global_script_class_cache.cfg")
	var cache := FileAccess.get_file_as_string(cache_path) if FileAccess.file_exists(cache_path) else ""
	_check(cache.contains("ShCharacter3D") and cache.contains("ShPoseReceiver")
		and cache.contains("ShFsmMachine") and cache.contains("ParkourStationInteractor")
		and cache.contains("ParkourTrampolineBehavior"),
		"Clean import registers the motor, snapshot, traversal, and dependency classes")
	_check(not DirAccess.dir_exists_absolute(project_path.path_join("features"))
		and not FileAccess.file_exists(project_path.path_join("settings/game_settings.gd")),
		"Clean project contains no Strawberry Hollow game code")
	var example := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script", EXAMPLE_PATH,
	]))
	_check(example.code == 0 and example.output.contains("EXAMPLE: stations failures=0"),
		"Standalone example exercises stations in a clean project: %s" % example.output)
	_check(not _has_script_error(example.output), "Standalone example has no script errors")
	var boundary := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script", "res://tests/test_sh_stations_boundary.gd",
	]))
	_check(boundary.code == 0 and boundary.output.contains("PASS sh_stations boundary:"),
		"Copied addon passes its boundary test: %s" % boundary.output)
	_check(not _has_script_error(boundary.output), "Boundary check has no script errors")


func _run_negative_control(project_path: String) -> void:
	var script_path := project_path.path_join("addons/sh_stations/core/parkour_station_interactor.gd")
	var source := FileAccess.get_file_as_string(script_path)
	if not _check(not source.is_empty(), "Read copied interactor for the negative control"):
		return
	var probe := "\nfunc _boundary_probe() -> Node:\n\tvar ChibiPlayer := \"res://features/character/chibi_player.gd\"\n\tvar minutes := WorldClock.world_minutes\n\treturn Engine.get_main_loop().root.get_node(\"/root/WorldClock\") if not ChibiPlayer.is_empty() and minutes > 0 else null\n"
	if not _write_text(script_path, source + probe):
		return
	var result := _execute(PackedStringArray([
		"--headless", "--path", project_path, "--script", "res://tests/test_sh_stations_boundary.gd",
	]))
	_check(result.code != 0 and result.output.contains("names WorldClock") and result.output.contains("names ChibiPlayer")
		and result.output.contains("names a scene-tree singleton path")
		and result.output.contains("names a path outside"),
		"Seeded game dependency makes the boundary test fail: %s" % result.output)
	_check(not _has_script_error(result.output), "Negative control fails in the boundary scanner")


func _execute(args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var code := OS.execute(OS.get_executable_path(), args, output, true)
	var lines := PackedStringArray()
	for line in output:
		lines.append(str(line))
	return {"code": code, "output": "\n".join(lines)}


func _has_script_error(output: String) -> bool:
	var lower := output.to_lower()
	return lower.contains("script error") or lower.contains("parse error") \
		or lower.contains("failed to load script")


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
	if DirAccess.make_dir_recursive_absolute(destination_path.get_base_dir()) != OK:
		return _check(false, "Create copied file directory: %s" % destination_path)
	return _check(DirAccess.copy_absolute(source_absolute, destination_path) == OK,
		"Copy %s" % source_path)


func _write_text(path: String, contents: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return _check(false, "Create output directory: %s" % path.get_base_dir())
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


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
	return condition
