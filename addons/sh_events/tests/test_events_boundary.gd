extends "res://tests/sandboxed_test.gd"
## Keeps res://addons/sh_events/ self-contained: nothing in it may name a path
## outside the addon, one of the game's autoloads or classes, or another
## first-party addon's classes. The game declares its events and owns each bus
## in features/. Scans every .gd file line by line.

const ADDON_DIR := "res://addons/sh_events/"
## The game's own names, and sh_sim's and sh_save's: the world bus is joined
## to the world session in features/living_world/, never inside this addon.
const FOREIGN_NAMES := ["ParkourController", "WorldClock", "SaveHub", "GameSettings", "ColonyLan",
	"LanRegionSession", "WorldEvents", "WorldEventsService", "WorldSession", "WorldService",
	"SimWorld", "SimService", "SaveScope", "SaveParticipant", "LivingWorld", "/root/"]

var _failures: Array[String] = []


func _initialize() -> void:
	_self_check()
	var files := _gd_files(ADDON_DIR)
	if files.is_empty():
		_failures.append("No .gd files under %s, so nothing was checked." % ADDON_DIR)
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for problem in _line_problems(lines[i]):
				_failures.append("%s:%d: %s" % [path, i + 1, problem])
	if not FileAccess.file_exists(ADDON_DIR + "README.md"):
		_failures.append("%sREADME.md is missing: every first-party addon documents its API" % ADDON_DIR)
	if _failures.is_empty():
		print("PASS events boundary: %d addon files clean" % files.size())
		quit(0)
		return
	for failure in _failures:
		printerr("FAIL " + failure)
	quit(1)


func _gd_files(dir: String) -> PackedStringArray:
	var paths := PackedStringArray()
	if not DirAccess.dir_exists_absolute(dir):
		return paths
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			paths.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		if sub == "tests":
			continue
		paths.append_array(_gd_files(dir + sub + "/"))
	return paths


## Drops everything from the first `#`, unless it sits inside a quoted string.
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
	var at := code.find("res://")
	while at != -1:
		if not code.substr(at).begins_with(ADDON_DIR):
			problems.append("names a path outside the addon")
			break
		at = code.find("res://", at + 1)
	for name in FOREIGN_NAMES:
		var regex := RegEx.create_from_string("(^|[^\\w])" + name.replace("/", "\\/") + "($|[^\\w])")
		if regex.search(code) != null:
			problems.append("names " + name)
	return problems


func _self_check() -> void:
	for line in ["var c := WorldClock.world_minutes", "load(\"res://features/x.gd\")",
			"get_node(\"/root/GameSettings\")", "var s: WorldSession"]:
		if _line_problems(line).is_empty():
			_failures.append("self-check: should flag: " + line)
	for line in ["preload(\"res://addons/sh_events/event_bus.gd\")", "var b: EventBus",
			"## WorldSession owns a bus", "var my_world_clock := 1"]:
		if not _line_problems(line).is_empty():
			_failures.append("self-check: should allow: " + line)
