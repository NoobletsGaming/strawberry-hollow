extends "res://tests/sandboxed_test.gd"
## Keeps res://addons/sh_sim/core/ pure: no scene nodes, no UI or level
## references, no global randomness. Also keeps the whole sh_sim addon
## self-contained: nothing in it may name a path outside the addon or one of
## the game's own autoloads and classes. Scans every .gd file line by line.

const SIM_DIR := "res://addons/sh_sim/core/"
const GLOBAL_RANDOM := ["randf", "randi", "randf_range", "randi_range", "randomize"]
const BANNED_TEXT := ["Node3D", "res://ui/", "res://levels/", "get_tree("]
const ADDON_DIR := "res://addons/sh_sim/"
## The game's own names, and sh_save's: the addon receives these through its
## interfaces (WorldTime, WorldSession.save) from features/living_world/
## instead, which is also where the world save scope is joined to a session.
const GAME_NAMES := ["ParkourController", "WorldClock", "SaveHub", "GameSettings", "ColonyLan",
	"LanRegionSession", "SaveScope", "SaveParticipant", "TouchControlsHUD", "EventBus", "WorldEvents", "/root/"]

var _failures: Array[String] = []
var _sim_classes: Dictionary = {}


func _initialize() -> void:
	_self_check()
	var files := _gd_files(SIM_DIR)
	if files.is_empty():
		_failures.append("No .gd files under %s, so nothing was checked." % SIM_DIR)
	for path in files:
		var name := _declared_class(path)
		if name != "":
			_sim_classes[name] = true
	for path in files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for problem in _line_problems(lines[i]):
				_failures.append("%s:%d: %s" % [path, i + 1, problem])
	var addon_files := _gd_files(ADDON_DIR)
	for path in addon_files:
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			for problem in _addon_line_problems(lines[i]):
				_failures.append("%s:%d: %s" % [path, i + 1, problem])
	if _failures.is_empty():
		print("PASS sim boundary: %d core files and %d addon files clean" % [files.size(), addon_files.size()])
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


func _declared_class(path: String) -> String:
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var text := _strip_comment(line).strip_edges()
		if text.begins_with("class_name "):
			return text.trim_prefix("class_name ").split(" ")[0]
	return ""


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


## Returns what is wrong with one line, empty when it is fine. Class names the
## sim declares itself count as allowed `extends` targets.
func _line_problems(line: String) -> PackedStringArray:
	var problems := PackedStringArray()
	var code := _strip_comment(line)
	for banned in BANNED_TEXT:
		if code.contains(banned):
			problems.append("uses " + banned)
	for fn in GLOBAL_RANDOM:
		var regex := RegEx.create_from_string("(^|[^.\\w])" + fn + "\\s*\\(")
		if regex.search(code) != null:
			problems.append("calls global " + fn + "()")
	var text := code.strip_edges()
	if text.begins_with("extends "):
		var base := text.trim_prefix("extends ").strip_edges()
		var allowed := base == "RefCounted" or _sim_classes.has(base) \
				or (base.begins_with("\"res://addons/sh_sim/core/") and base.ends_with("\""))
		if not allowed:
			problems.append("extends %s (must be RefCounted or a sim class)" % base)
	return problems


## What makes a line anywhere in the addon reach outside it.
func _addon_line_problems(line: String) -> PackedStringArray:
	var problems := PackedStringArray()
	var code := _strip_comment(line)
	var at := code.find("res://")
	while at != -1:
		if not code.substr(at).begins_with(ADDON_DIR):
			problems.append("names a path outside the addon")
			break
		at = code.find("res://", at + 1)
	for name in GAME_NAMES:
		var regex := RegEx.create_from_string("(^|[^\\w])" + name.replace("/", "\\/") + "($|[^\\w])")
		if regex.search(code) != null:
			problems.append("names the game's " + name)
	return problems


func _self_check() -> void:
	for line in ["var c := WorldClock.world_minutes", "load(\"res://features/x.gd\")",
			"get_node(\"/root/SaveHub\")", "var r: ParkourController"]:
		if _addon_line_problems(line).is_empty():
			_failures.append("self-check: addon should flag: " + line)
	for line in ["preload(\"res://addons/sh_sim/core/sim_world.gd\")", "var t: WorldTime",
			"## WorldClock drives this through WorldTime", "var my_world_clock := 1"]:
		if not _addon_line_problems(line).is_empty():
			_failures.append("self-check: addon should allow: " + line)
	var bad := ["var x := randf()", "randomize()", "x = randi_range(1, 2)", "extends Node3D",
		"extends Node", "extends Control", "var n: Node3D", "get_tree().quit()",
		"const A = \"res://ui/x.tscn\"", "load(\"res://levels/a.tscn\")", "extends \"res://ui/a.gd\""]
	var good := ["var x := _rng.randf()", "extends RefCounted", "extends \"res://addons/sh_sim/core/a.gd\"",
		"## Node3D is not allowed here", "var x := 1 # randf() later", "func randf_seeded() -> void:",
		"var y := other.randi_range(1, 2)", "extends Rng"]
	_sim_classes["Rng"] = true
	for line in bad:
		if _line_problems(line).is_empty():
			_failures.append("self-check: should flag: " + line)
	for line in good:
		if not _line_problems(line).is_empty():
			_failures.append("self-check: should allow: " + line)
	_sim_classes.erase("Rng")
