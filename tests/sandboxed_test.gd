extends SceneTree
## The base of every standalone test. It stops a test that was started
## without a throwaway `user://` folder before the test can touch a save.
##
## Start tests through the runner, which gives each one its own home folder
## and sets CHIBI_TEST_SANDBOX to it:
##
##     godot --headless --path . --script res://tests/run_all.gd -- --only <name>
##
## A test that extends this script (directly or through another base) runs
## this check first. It is a static initializer, so it runs when the script
## loads: before the test's `_init` (a test's own `_init` replaces a base
## `_init` unless it calls `super()`) and before the game's autoloads exist.
## If CHIBI_TEST_SANDBOX is missing, or `user://` is not inside the folder it
## names, the process prints why and how to run the test safely, then stops at
## once, so no test code, autoload or exit save runs. The engine's own log in `user://logs/` is the
## only thing such a launch can write.
##
## Name a new test `test_*.gd` and start it with
## `extends "res://tests/sandboxed_test.gd"`; tests/test_sandboxed_tests.gd
## fails on any test that does not.
##
## This file stands alone (no preloads) so addon portability tests can copy it
## into a clean project next to the tests they copy.

const SANDBOX_ENV := "CHIBI_TEST_SANDBOX"


static var _sandbox_checked := _check_sandbox()


static func _check_sandbox() -> bool:
	# The editor and the import step load scripts too; never stop those.
	if Engine.is_editor_hint():
		return true
	var problem := sandbox_problem(OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir())
	if problem.is_empty():
		return true
	var script_path := _main_script_path()
	printerr("\nREFUSED: %s would run against the real save folder.\n  %s\n" % [script_path, problem]
		+ "  Run it through the test runner, which gives it a throwaway user:// folder:\n"
		+ "    godot --headless --path . --script res://tests/run_all.gd -- --only %s\n" % script_path
		+ "  Probes and playtests go through res://tools/launch.gd instead.\n")
	# quit() would still let the test's own _init, the autoloads and their exit
	# saves run. Stopping the process here leaves nothing to write.
	OS.kill(OS.get_process_id())
	return false


static func _main_script_path() -> String:
	var args := OS.get_cmdline_args()
	for i in args.size() - 1:
		if args[i] == "--script" or args[i] == "-s":
			return args[i + 1]
	return "this test"


## Why `user_dir` is not safe to use for a test, or "" when it is. `sandbox` is
## the value of CHIBI_TEST_SANDBOX.
static func sandbox_problem(sandbox: String, user_dir: String) -> String:
	if sandbox.strip_edges().is_empty():
		return "%s is not set, so user:// is the real save folder (%s)." % [SANDBOX_ENV, user_dir]
	if not is_inside(user_dir, sandbox):
		return "user:// (%s) is outside the sandbox %s names (%s)." % [user_dir, SANDBOX_ENV, sandbox]
	return ""


## True when `path` is `root` or a folder or file under it. Compares with `/`
## separators, and without case on Windows.
static func is_inside(path: String, root: String) -> bool:
	var normal_path := _normal(path)
	var normal_root := _normal(root).trim_suffix("/")
	if normal_root.is_empty():
		return false
	return normal_path == normal_root or normal_path.begins_with(normal_root + "/")


static func _normal(path: String) -> String:
	var normal := path.strip_edges().replace("\\", "/").simplify_path()
	return normal.to_lower() if OS.has_feature("windows") else normal
