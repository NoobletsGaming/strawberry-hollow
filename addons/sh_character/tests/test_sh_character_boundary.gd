extends "res://tests/sandboxed_test.gd"

const CHARACTER_DIR := "res://addons/sh_character/"
const FSM_DIR := "res://addons/sh_fsm/"
const FOREIGN_NAMES := [
	"ParkourController", "StateChart", "AnimationTree", "WorldClock", "SaveHub",
	"GameSettings", "ColonyLan", "WorldEvents", "LivingWorld", "ShCharacterPreset",
]

var _failures: Array[String] = []


func _initialize() -> void:
	_self_check()
	var files := _gd_files(CHARACTER_DIR)
	if files.is_empty():
		_failures.append("No GDScript files under %s, so nothing was checked." % CHARACTER_DIR)
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for index in lines.size():
			for problem in _line_problems(lines[index]):
				_failures.append("%s:%d: %s" % [path, index + 1, problem])
	if not FileAccess.file_exists(CHARACTER_DIR + "README.md"):
		_failures.append("%sREADME.md is missing." % CHARACTER_DIR)
	if _failures.is_empty():
		print("PASS sh_character boundary: %d addon scripts clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _gd_files(directory: String) -> PackedStringArray:
	var paths := PackedStringArray()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		return paths
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".gd"):
			paths.append(directory + file)
	for subdirectory in DirAccess.get_directories_at(directory):
		if subdirectory == "tests":
			continue
		paths.append_array(_gd_files(directory + subdirectory + "/"))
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
	var path_regex := RegEx.create_from_string("res://[^\\s\\\"'\\),\\]]+")
	for path_match in path_regex.search_all(code):
		var path := path_match.get_string()
		if (not path.begins_with(CHARACTER_DIR) and not path.begins_with(FSM_DIR)) \
				or path.split("/").has(".."):
			problems.append("names a path outside the addon and its declared sh_fsm dependency")
			break
	var parent_regex := RegEx.create_from_string("(^|[^\\w])\\.\\.(/|$|[\\\"'])")
	if parent_regex.search(code) != null:
		problems.append("contains a parent-directory path")
	if code.contains("/root/"):
		problems.append("names a scene-tree singleton path")
	for name in FOREIGN_NAMES:
		var name_regex := RegEx.create_from_string("(^|[^\\w])" + name + "($|[^\\w])")
		if name_regex.search(code) != null:
			problems.append("names " + name)
	return problems


func _self_check() -> void:
	for line in [
		"var controller: ParkourController",
		"var tree: StateChart",
		"var time := WorldClock.world_minutes",
		"load(\"res://features/character/model.gd\")",
		"preload(\"res://addons/sh_character/../sh_sim/session.gd\")",
		"get_node(\"/root/GameSettings\")",
	]:
		if _line_problems(line).is_empty():
			_failures.append("self-check: should reject: " + line)
	for line in [
		"var motor: ShCharacter3D",
		"var machine: ShFsmMachine",
		"preload(\"res://addons/sh_character/sh_character_3d.gd\")",
		"preload(\"res://addons/sh_fsm/sh_fsm_machine.gd\")",
		"## No game code belongs in this portable motor.",
	]:
		if not _line_problems(line).is_empty():
			_failures.append("self-check: should allow: " + line)
