extends "res://tests/sandboxed_test.gd"
## Verifies the portable editor shell has no game paths, autoloads, or classes.

const ADDON_DIR := "res://addons/sh_world_editor/"
const FORBIDDEN_NAMES := [
	"WorldClock", "WorldSky", "SaveHub", "GameSettings", "WorldEvents",
	"WorldSession", "WorldService", "SimWorld", "SimService", "SaveScope",
	"SaveParticipant", "ChibiRunner", "Chibi", "Terrain3D", "RunnerWindField3D",
]

var _failures: Array[String] = []


func _initialize() -> void:
	_self_check()
	var files := _source_files(ADDON_DIR)
	if files.is_empty():
		_failures.append("No source files found under %s." % ADDON_DIR)
	for path in files:
		var contents := FileAccess.get_file_as_string(path)
		for line_number in contents.split("\n").size():
			var line := contents.split("\n")[line_number]
			for problem in _line_problems(line):
				_failures.append("%s:%d: %s" % [path, line_number + 1, problem])
	if not FileAccess.file_exists(ADDON_DIR + "README.md"):
		_failures.append("Addon README.md is missing.")
	if not FileAccess.file_exists(ADDON_DIR + "VERSION"):
		_failures.append("Independent VERSION metadata is missing.")
	if _failures.is_empty():
		print("PASS sh_world_editor boundary: %d source files clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _source_files(path: String) -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return result
	for file in DirAccess.get_files_at(path):
		if file.ends_with(".gd") or file.ends_with(".tscn"):
			result.append(path + file)
	for subdirectory in DirAccess.get_directories_at(path):
		if subdirectory == "tests":
			continue
		result.append_array(_source_files(path + subdirectory + "/"))
	return result


func _strip_comment(line: String) -> String:
	var quote := ""
	for index in line.length():
		var character := line[index]
		if quote != "":
			if character == quote and (index == 0 or line[index - 1] != "\\"):
				quote = ""
		elif character == "\"" or character == "'":
			quote = character
		elif character == "#":
			return line.substr(0, index)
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
	if RegEx.create_from_string("(^|[^\\w])\\.\\.(/|$|[\\\"'])").search(code) != null:
		problems.append("contains a parent-directory path")
	if code.contains("/root/"):
		problems.append("names a scene-tree singleton path")
	for name in FORBIDDEN_NAMES:
		var regex := RegEx.create_from_string("(^|[^\\w])" + name.replace("/", "\\/") + "($|[^\\w])")
		if regex.search(code) != null:
			problems.append("names " + name)
	return problems


func _self_check() -> void:
	for line in [
		"load(\"res://features/world.tscn\")",
		"preload(\"res://addons/sh_save/save_hub.gd\")",
		"var clock: WorldClock",
		"get_node(\"/root/GameSettings\")",
		"var host: ChibiRunner",
		"var terrain: Terrain3D",
	]:
		if _line_problems(line).is_empty():
			_failures.append("self-check should reject: " + line)
	for line in [
		"preload(\"res://addons/sh_world_editor/types/sh_world_editor_operation.gd\")",
		"## The player remains visible while editing.",
		"var player_preview = true",
	]:
		if not _line_problems(line).is_empty():
			_failures.append("self-check should allow: " + line)
