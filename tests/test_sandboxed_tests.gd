extends "res://tests/sandboxed_test.gd"

## Every standalone test refuses to run against the real save folder: each
## test_*.gd the runner would start extends res://tests/sandboxed_test.gd,
## directly or through another base. Also checks the guard's own rules and
## that the shared sandbox helper sets the marker the guard reads.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only test_sandboxed_tests

const Sandboxed := preload("res://tests/sandboxed_test.gd")
const UserDirSandbox := preload("res://tools/sandbox/user_dir_sandbox.gd")
const BASE := "res://tests/sandboxed_test.gd"
const TESTS_DIR := "res://tests/"
const ADDONS_DIR := "res://addons/"

var _failures := 0
var _checks := 0


func _initialize() -> void:
	_check_every_test_uses_the_base()
	_check_rules()
	_check_this_process()
	_check_helper_sets_marker()
	print("test_sandboxed_tests: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_every_test_uses_the_base() -> void:
	var unguarded := PackedStringArray()
	var count := 0
	var paths := _test_files(TESTS_DIR)
	var addon_test_count := 0
	for addon in DirAccess.get_directories_at(ADDONS_DIR):
		if not addon.begins_with("sh_"):
			continue
		var test_dir := ADDONS_DIR.path_join(addon).path_join("tests") + "/"
		if DirAccess.dir_exists_absolute(test_dir):
			var addon_paths := _test_files(test_dir)
			addon_test_count += addon_paths.size()
			paths.append_array(addon_paths)
	for path in paths:
		var chain := _extends_chain(path)
		if chain.is_empty() or chain[-1] != "SceneTree":
			continue  # a helper the runner does not start
		count += 1
		if not chain.has(BASE):
			unguarded.append(path)
	_expect(addon_test_count > 0, "found first-party addon tests")
	_expect(count > 50, "found the standalone tests (%d)" % count)
	_expect(unguarded.is_empty(),
		"these tests can run against real saves; start them with extends \"%s\":\n  %s"
		% [BASE, "\n  ".join(unguarded)])


func _check_rules() -> void:
	var home := "/tmp/chibi-tests-1/test_x"
	var inside := home + "/Library/Application Support/Godot/app_userdata/Chibi"
	_expect(Sandboxed.sandbox_problem(home, inside) == "", "a user folder inside the sandbox is fine")
	_expect(Sandboxed.sandbox_problem("", inside) != "", "no marker is refused")
	_expect(Sandboxed.sandbox_problem("  ", inside) != "", "a blank marker is refused")
	_expect(Sandboxed.sandbox_problem(home, "/Users/someone/Library/Application Support/Godot/app_userdata/Chibi") != "",
		"a user folder outside the sandbox is refused")
	_expect(Sandboxed.sandbox_problem(home, home + "-other/Chibi") != "", "a sibling with the same prefix is refused")
	_expect(Sandboxed.sandbox_problem(home + "/", inside) == "", "a trailing slash on the marker is fine")
	_expect(Sandboxed.sandbox_problem(home, home + "/a/../../escape") != "", "a path that climbs out is refused")
	_expect(Sandboxed.is_inside("C:\\Temp\\run\\AppData\\Roaming\\Godot", "C:/Temp/run"), "Windows separators match")


func _check_this_process() -> void:
	var marker := OS.get_environment(SANDBOX_ENV)
	_expect(marker != "", "the runner set %s" % SANDBOX_ENV)
	_expect(Sandboxed.is_inside(OS.get_user_data_dir(), marker), "this test's user:// is inside the sandbox")


func _check_helper_sets_marker() -> void:
	var saved := UserDirSandbox.save_env()
	var home := OS.get_temp_dir().path_join("chibi-sandbox-helper-check")
	OS.set_environment(UserDirSandbox.SAVE_ROOT_ENV, "/somewhere")
	UserDirSandbox.point_at(home)
	_expect(OS.get_environment(SANDBOX_ENV) == home, "point_at sets the marker")
	_expect(OS.get_environment("HOME") == home and OS.get_environment("APPDATA").begins_with(home)
		and OS.get_environment("XDG_DATA_HOME").begins_with(home), "point_at moves every platform's data folder")
	_expect(not OS.has_environment(UserDirSandbox.SAVE_ROOT_ENV), "point_at clears the save root override")
	UserDirSandbox.restore(saved)
	_expect(OS.get_environment("HOME") == str(saved.HOME if saved.HOME != null else ""), "restore puts HOME back")


## The scripts `path` extends, nearest first, ending with the engine class.
func _extends_chain(path: String) -> PackedStringArray:
	var chain := PackedStringArray()
	var current := path
	for depth in 10:
		var base := _extends_of(current)
		if base == "":
			return chain
		chain.append(base)
		if not base.begins_with("res://"):
			return chain
		current = base
	return chain


func _extends_of(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var text := line.strip_edges()
		if text.begins_with("extends "):
			return text.trim_prefix("extends ").strip_edges().trim_prefix("\"").get_slice("\"", 0)
	return ""


## The files the runner finds: test_*.gd at any depth, not in fixtures/ or
## dot-folders.
func _test_files(dir: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and file.begins_with("test_"):
			paths.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		if sub != "fixtures" and not sub.begins_with("."):
			paths.append_array(_test_files(dir + sub + "/"))
	return paths


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
