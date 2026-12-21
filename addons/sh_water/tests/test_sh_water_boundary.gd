extends "res://tests/sandboxed_test.gd"
## Ensures the generic water addon does not depend on Chibi project code.

const ADDON_DIR := "res://addons/sh_water/"
const FORBIDDEN_NAMES := [
	"WorldClock", "WorldSky", "SaveHub", "GameSettings", "WorldEvents",
	"WorldSession", "WorldService", "SimWorld", "SimService", "SaveScope",
	"SaveParticipant", "ChibiRunner", "AuthoredWorldRoot", "WorldAuthoringEdits",
]
var _failures: Array[String] = []


func _initialize() -> void:
	var files := _source_files(ADDON_DIR)
	if files.is_empty():
		_failures.append("No source files found under %s." % ADDON_DIR)
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for index in lines.size():
			for issue in _line_problems(lines[index]):
				_failures.append("%s:%d: %s" % [path, index + 1, issue])
	if not FileAccess.file_exists(ADDON_DIR + "README.md") \
			or not FileAccess.file_exists(ADDON_DIR + "VERSION"):
		_failures.append("Addon README.md or VERSION metadata is missing.")
	if _failures.is_empty():
		print("PASS sh_water boundary: %d source files clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _source_files(path: String) -> PackedStringArray:
	var result := PackedStringArray()
	for file in DirAccess.get_files_at(path):
		if file.ends_with(".gd"):
			result.append(path + file)
	for child in DirAccess.get_directories_at(path):
		if child == "tests":
			continue
		result.append_array(_source_files(path + child + "/"))
	return result


func _line_problems(line: String) -> PackedStringArray:
	var problems := PackedStringArray()
	var code := line.split("#", true, 1)[0]
	var paths := RegEx.create_from_string("res://[^\\s\\\"'\\),\\]]+")
	for result in paths.search_all(code):
		var path: String = result.get_string()
		if not path.begins_with(ADDON_DIR) or path.split("/").has(".."):
			problems.append("names a path outside the addon")
			break
	if code.contains("/root/") or RegEx.create_from_string("(^|[^\\w])autoload($|[^\\w])").search(code) != null:
		problems.append("reads a scene-tree singleton or autoload")
	for name in FORBIDDEN_NAMES:
		var regex := RegEx.create_from_string("(^|[^\\w])" + name + "($|[^\\w])")
		if regex.search(code) != null:
			problems.append("names game-specific type " + name)
	return problems
