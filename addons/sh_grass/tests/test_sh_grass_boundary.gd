extends "res://tests/sandboxed_test.gd"
## Keep sh_grass usable without the game or another addon.

const ROOT := "res://addons/sh_grass/"
const FOREIGN := ["WorldClock", "SaveHub", "GameSettings", "WorldSession",
	"WorldEvents", "SimWorld", "SaveParticipant", "ParkourController",
	"ChibiAnimController", "AmbientBreeze", "ShFlora", "WorldDesignerFoliageTool"]

var _failures: Array[String] = []


func _initialize() -> void:
	_self_check()
	var files := _files(ROOT)
	if files.is_empty():
		_failures.append("No addon files found")
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for problem in _problems(lines[i]):
				_failures.append("%s:%d: %s" % [path, i + 1, problem])
	if not FileAccess.file_exists(ROOT + "README.md"):
		_failures.append("Missing addon README")
	if _failures.is_empty():
		print("PASS sh_grass boundary: %d files clean" % files.size())
		quit()
	else:
		for failure in _failures:
			printerr("FAIL " + failure)
		quit(1)


func _files(dir: String) -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return result
	for file in DirAccess.get_files_at(dir):
		if file.get_extension() in ["gd", "gdshader", "gdshaderinc", "tscn", "tres"]:
			result.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		if sub == "tests":
			continue
		result.append_array(_files(dir + sub + "/"))
	return result


func _problems(line: String) -> PackedStringArray:
	var result := PackedStringArray()
	var code := _without_comment(line)
	var paths := RegEx.create_from_string("res://[^\\s\"'\\)\\],]+")
	for found in paths.search_all(code):
		var path := found.get_string()
		if not path.begins_with(ROOT) or path.split("/").has(".."):
			result.append("path outside addon")
	var escapes := RegEx.create_from_string("(^|[^\\w])\\.\\./")
	if escapes.search(code) != null or code.contains("/root/"):
		result.append("external path")
	for name in FOREIGN:
		var pattern := RegEx.create_from_string("(^|[^\\w])" + name + "($|[^\\w])")
		if pattern.search(code) != null:
			result.append("game dependency " + name)
	return result


func _without_comment(line: String) -> String:
	if line.strip_edges().begins_with("#include"):
		return line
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


func _self_check() -> void:
	for line in ["load(\"res://features/a.gd\")", "load(\"res://addons/sh_grass/../sh_sim/a.gd\")",
			"var a := WorldClock", "get_node(\"/root/GameSettings\")", "load(\"../features/a.gd\")",
			"#include \"res://features/a.gdshaderinc\""]:
		if _problems(line).is_empty():
			_failures.append("Failed to detect: " + line)
	for line in ["preload(\"res://addons/sh_grass/grass_patch_settings.gd\")",
			"## WorldClock is not used", "var player_position := Vector3.ZERO"]:
		if not _problems(line).is_empty():
			_failures.append("False positive: " + line)
