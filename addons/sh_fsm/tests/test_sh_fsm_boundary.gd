extends "res://tests/sandboxed_test.gd"
## Keeps res://addons/sh_fsm/ portable: core scripts may only depend on Godot
## and their own addon. Detects paths outside the addon and known game or
## first-party addon names. The self-check proves both kinds of guard work.

const ADDON_DIR := "res://addons/sh_fsm/"
const FOREIGN_NAMES := ["ParkourController", "StateChart", "ParkourState", "ChibiAnimController",
	"ChibiPoseModifier", "AnimationTree", "WorldClock", "SaveHub", "GameSettings", "ColonyLan",
	"LanRegionSession", "WorldEvents", "WorldEventsService", "WorldSession", "WorldService",
	"SimWorld", "SimService", "SaveScope", "SaveParticipant", "LivingWorld", "EventBus"]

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
		print("PASS sh_fsm boundary: %d addon files clean" % files.size())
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
	for name in FOREIGN_NAMES:
		var regex := RegEx.create_from_string("(^|[^\\w])" + name.replace("/", "\\/") + "($|[^\\w])")
		if regex.search(code) != null:
			problems.append("names " + name)
	return problems


func _self_check() -> void:
	for line in ["var c := WorldClock.world_minutes", "load(\"res://features/x.gd\")",
			"preload(\"res://addons/sh_sim/sim_world.gd\")", "preload(\"res://addons/sh_fsm/../sh_sim/sim_world.gd\")",
			"load(\"../features/x.gd\")", "get_node(\"/root/GameSettings\")",
			"get_node(\"/root/UnknownSingleton\")", "var s: WorldSession",
			"var chart: StateChart", "var anim: ChibiAnimController"]:
		if _line_problems(line).is_empty():
			_failures.append("self-check: should flag: " + line)
	for line in ["preload(\"res://addons/sh_fsm/sh_fsm_machine.gd\")", "var b: ShFsmMachine",
			"## WorldSession owns its own world bus", "var my_world_clock := 1",
			"var animation_treehouse := 1"]:
		if not _line_problems(line).is_empty():
			_failures.append("self-check: should allow: " + line)
