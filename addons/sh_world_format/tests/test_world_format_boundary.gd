extends "res://tests/sandboxed_test.gd"
## Keeps sh_world_format generic and data-only: no Chibi references, project
## content paths, scene nodes, tree lookups, or resource loading.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_format/tests/test_world_format_boundary.gd

const ADDON_DIR := "res://addons/sh_world_format/"
const GAME_NAMES := ["WorldClock", "SaveHub", "GameSettings", "ColonyLan", "LanRegionSession",
	"WorldSession", "WorldService", "SimWorld", "SimService", "LivingWorld", "WorldChunkStreamer",
	"AuthoredWorldLoader", "ParkourController", "Terrain3D", "/root/"]
const BANNED_TEXT := ["Node", "Node3D", "Control", "get_tree(", "ResourceLoader", "load(", "preload("]

var _failures: Array[String] = []


func _initialize() -> void:
	_self_check()
	var files := _gd_files(ADDON_DIR)
	if files.is_empty():
		_failures.append("No GDScript files under %s." % ADDON_DIR)
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for index in lines.size():
			for problem in _line_problems(lines[index]):
				_failures.append("%s:%d: %s" % [path, index + 1, problem])
	if not FileAccess.file_exists(ADDON_DIR + "README.md"):
		_failures.append("sh_world_format README.md is missing.")
	if _failures.is_empty():
		print("PASS sh_world_format boundary: %d addon scripts clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _gd_files(directory: String) -> PackedStringArray:
	var paths := PackedStringArray()
	if not DirAccess.dir_exists_absolute(directory):
		return paths
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".gd"):
			paths.append(directory + file)
	for child in DirAccess.get_directories_at(directory):
		if child == "tests":
			continue
		paths.append_array(_gd_files(directory + child + "/"))
	return paths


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
	for banned in BANNED_TEXT:
		if code.contains(banned):
			problems.append("uses forbidden scene or resource API %s" % banned)
	var position := code.find("res://")
	while position != -1:
		if not code.substr(position).begins_with(ADDON_DIR):
			problems.append("names a path outside the addon")
			break
		position = code.find("res://", position + 1)
	for name in GAME_NAMES:
		var pattern := RegEx.create_from_string("(^|[^\\w])" + name.replace("/", "\\/") + "($|[^\\w])")
		if pattern.search(code) != null:
			problems.append("names game dependency " + name)
	return problems


func _self_check() -> void:
	for line in ["var clock = WorldClock.day", "load(\"res://features/rose.tscn\")",
			"var node: Node3D", "get_tree().quit()", "ResourceLoader.load(\"res://x\")"]:
		if _line_problems(line).is_empty():
			_failures.append("self-check should reject: " + line)
	for line in ["var x = 4", "## Node3D is not part of this codec", "const C = \"chunks/example.json\""]:
		if not _line_problems(line).is_empty():
			_failures.append("self-check should allow: " + line)
