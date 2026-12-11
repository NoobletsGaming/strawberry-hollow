extends SceneTree
## Keeps res://features/sim/ pure: no scene nodes, no UI or level references,
## no global randomness. Scans every .gd file there line by line.

const SIM_DIR := "res://features/sim/"
const GLOBAL_RANDOM := ["randf", "randi", "randf_range", "randi_range", "randomize"]
const BANNED_TEXT := ["Node3D", "res://ui/", "res://levels/", "get_tree("]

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
	if _failures.is_empty():
		print("PASS sim boundary: %d files clean" % files.size())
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
				or (base.begins_with("\"res://features/sim/") and base.ends_with("\""))
		if not allowed:
			problems.append("extends %s (must be RefCounted or a sim class)" % base)
	return problems


func _self_check() -> void:
	var bad := ["var x := randf()", "randomize()", "x = randi_range(1, 2)", "extends Node3D",
		"extends Node", "extends Control", "var n: Node3D", "get_tree().quit()",
		"const A = \"res://ui/x.tscn\"", "load(\"res://levels/a.tscn\")", "extends \"res://ui/a.gd\""]
	var good := ["var x := _rng.randf()", "extends RefCounted", "extends \"res://features/sim/a.gd\"",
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
