extends "res://tests/sandboxed_test.gd"

const ADDON := "res://addons/sh_stations/"
const ALLOWED := [ADDON, "res://addons/sh_character/", "res://addons/sh_fsm/"]
const GAME_NAMES := ["ParkourController", "ChibiPlayer", "ChibiAnimationPresenter", "WorldClock", "GameSettings", "SaveHub"]
var _failures: Array[String] = []
var _foreign_classes: Array[String] = []
var _name_pattern := RegEx.new()
var _path_pattern := RegEx.create_from_string("res://[^\\s\\\"'\\),\\]]+")
var _parent_pattern := RegEx.create_from_string("(^|[^\\w])\\.\\.(/|$|[\\\"'])")


func _initialize() -> void:
	# The project registry also catches newly introduced game classes.
	for entry: Dictionary in ProjectSettings.get_global_class_list():
		var path := str(entry.get("path", ""))
		if not _allowed_path(path):
			_foreign_classes.append(str(entry.get("class", "")))
	for property: Dictionary in ProjectSettings.get_property_list():
		var key := str(property.get("name", ""))
		if key.begins_with("autoload/"):
			_foreign_classes.append(key.trim_prefix("autoload/"))
	var names := PackedStringArray()
	for name: String in GAME_NAMES + _foreign_classes:
		if not name.is_empty() and not names.has(name):
			names.append(name)
	_name_pattern.compile("\\b(?:" + "|".join(names) + ")\\b")
	_self_check()
	var files := _files(ADDON)
	if files.is_empty():
		_failures.append("No addon source files found")
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for index in lines.size():
			for problem in _problems(lines[index]):
				_failures.append("%s:%d: %s" % [path, index + 1, problem])
	if not FileAccess.file_exists(ADDON + "README.md"):
		_failures.append("Missing addon README")
	if _failures.is_empty():
		print("PASS sh_stations boundary: %d source files clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL ", failure)
	quit(1)


func _allowed_path(path: String) -> bool:
	if path.split("/").has(".."):
		return false
	for prefix: String in ALLOWED:
		if path.begins_with(prefix):
			return true
	return false


func _files(directory: String) -> PackedStringArray:
	var result := PackedStringArray()
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(directory)):
		return result
	for file in DirAccess.get_files_at(directory):
		if file.get_extension() in ["gd", "tscn", "tres", "gdshader", "gdshaderinc"]:
			result.append(directory + file)
	for subdirectory in DirAccess.get_directories_at(directory):
		if subdirectory == "tests":
			continue
		result.append_array(_files(directory + subdirectory + "/"))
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


func _problems(line: String) -> PackedStringArray:
	var result := PackedStringArray()
	var code := _strip_comment(line)
	for match_path in _path_pattern.search_all(code):
		if not _allowed_path(match_path.get_string()):
			result.append("names a path outside the addon and declared dependencies")
	if _parent_pattern.search(code) != null:
		result.append("contains a parent-directory path")
	if code.contains("/root/"):
		result.append("names a scene-tree singleton path")
	for match_name in _name_pattern.search_all(_without_strings(code)):
		result.append("names " + match_name.get_string())
	return result


func _without_strings(line: String) -> String:
	var result := ""
	var quote := ""
	var escaped := false
	for index in line.length():
		var character := line[index]
		if quote != "":
			result += " "
			if escaped:
				escaped = false
			elif character == "\\":
				escaped = true
			elif character == quote:
				quote = ""
		elif character == "\"" or character == "'":
			quote = character
			result += " "
		else:
			result += character
	return result


func _self_check() -> void:
	for line in [
		'preload("res://features/character/chibi_player.gd")',
		'preload("res://addons/sh_stations/../sh_sim/session.gd")',
		'get_node("/root/WorldClock")',
		"var player: ChibiPlayer",
		"var controller: ParkourController",
	]:
		if _problems(line).is_empty():
			_failures.append("Negative control missed: " + line)
	for line in [
		'preload("res://addons/sh_character/sh_character_3d.gd")',
		'preload("res://addons/sh_fsm/sh_fsm_machine.gd")',
		"var motor: ShCharacter3D",
		"var behavior: ParkourTrampolineBehavior",
		'return &"BalanceRope"',
	]:
		if not _problems(line).is_empty():
			_failures.append("Positive control rejected: " + line)
