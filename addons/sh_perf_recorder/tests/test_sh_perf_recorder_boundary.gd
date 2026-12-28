extends "res://tests/sandboxed_test.gd"
## Checks that the recorder and its examples only depend on Godot and the addon.
## Self-checks exercise the guard with game, singleton, and file I/O references.

const ADDON_DIR := "res://addons/sh_perf_recorder/"
const FOREIGN_NAMES := [
	"WorldClock", "SaveHub", "GameSettings", "WorldEvents", "WorldSession",
	"LivingWorld", "Chibi", "ChibiAnimController", "ShFsmMachine", "SimWorld",
]

var _failures: Array[String] = []


func _initialize() -> void:
	_self_check()
	var files := _gd_files(ADDON_DIR)
	if files.is_empty():
		_failures.append("No addon scripts were found")
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for problem in _line_problems(lines[i]):
				_failures.append("%s:%d: %s" % [path, i + 1, problem])
	if not FileAccess.file_exists(ADDON_DIR + "README.md"):
		_failures.append("Addon README is missing")
	if _failures.is_empty():
		print("PASS sh_perf_recorder boundary: %d addon files clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _gd_files(dir: String) -> PackedStringArray:
	var paths := PackedStringArray()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(dir)):
		return paths
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			paths.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		if sub != "tests":
			paths.append_array(_gd_files(dir + sub + "/"))
	return paths


## Ignore comments, including comments after code, while preserving quoted paths.
func _strip_comment(line: String) -> String:
	var quote := ""
	for i in line.length():
		var c := line[i]
		if quote != "":
			if c == quote and (i == 0 or line[i - 1] != "\\"):
				quote = ""
		elif c == "\"" or c == "'":
			quote = c
		elif c == "#":
			return line.substr(0, i)
	return line


func _line_problems(line: String) -> PackedStringArray:
	var problems := PackedStringArray()
	var code := _strip_comment(line)
	var path_regex := RegEx.create_from_string("res://[^\\s\\\"'\\),\\]]+")
	for path_match in path_regex.search_all(code):
		var path := path_match.get_string()
		if not path.begins_with(ADDON_DIR) or path.split("/").has(".."):
			problems.append("names a path outside the addon")
			break
	var escape_regex := RegEx.create_from_string("(^|[^\\w])\\.\\.(/|$|[\\\"'])")
	if escape_regex.search(code) != null:
		problems.append("contains a parent-directory path")
	if code.contains("/root/"):
		problems.append("names a scene-tree singleton path")
	for name in FOREIGN_NAMES + ["FileAccess", "DirAccess"]:
		var regex := RegEx.create_from_string("(^|[^\\w])" + name + "($|[^\\w])")
		if regex.search(code) != null:
			problems.append("names " + name)
	return problems


func _self_check() -> void:
	for line in [
		"var clock := WorldClock.world_minutes",
		"preload(\"res://features/world.gd\")",
		"preload(\"res://addons/sh_perf_recorder/../sh_fsm/machine.gd\")",
		"load(\"../features/world.gd\")",
		"get_node(\"/root/UnknownSingleton\")",
		"var f := FileAccess.open(path, FileAccess.WRITE)",
		"DirAccess.make_dir_absolute(path)",
		"var machine: ShFsmMachine",
	]:
		if _line_problems(line).is_empty():
			_failures.append("self-check should flag: " + line)
	for line in [
		"preload(\"res://addons/sh_perf_recorder/perf_recorder.gd\")",
		"## WorldClock and FileAccess are outside the addon",
		"var world_clockhouse := 1",
	]:
		if not _line_problems(line).is_empty():
			_failures.append("self-check should allow: " + line)
