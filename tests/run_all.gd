extends SceneTree
## Runs every test script in its own Godot process and reports one result.
## Finds test_*.gd in res://tests/ and its subfolders (not fixtures/).
##
## godot --headless --path . --script res://tests/run_all.gd [-- options]
##
## Options (after `--`):
##   --only <test>    Run one test and show its output as it runs. <test> is a
##                    res:// path (fixtures/ included) or text that matches
##                    one test's path, such as `intro_home`. Arguments after a
##                    second `--` go to the test.
##   --filter <text>  Only run tests whose path contains <text>.
##   --diagnostics    Run only the opt-in animation diagnostics.
##   --all            Run release tests and diagnostics.
##                    Explicit --only and --filter also include diagnostics.
##   --jobs <n>       Run up to <n> tests at once. The default is the number of
##                    CPU cores minus two, at most 6. Use 1 to run one at a time.
##   --keep           Keep every test's temporary home folder and log.
##   --stream         Show each test's output as it runs (best with --jobs 1).
##   --list           Print the tests that would run, then exit.
##
## Each test gets a fresh temporary home folder, so `user://` never points at
## the player's real save folder, and CHIBI_TEST_SANDBOX names that folder.
## Tests extend res://tests/sandboxed_test.gd, which refuses to run without
## it, so this runner is the way to start a test, even a single one (--only).
## A test fails when it exits non-zero, runs past its time limit, or prints a
## script error. Expected failures and per-test time limits live in
## res://tests/run_all.json, as do tests that need a host and a guest process
## running together. Tests listed under "slow" there start
## first, longest first, so a long test never starts last and holds up the run.

const UserDirSandbox := preload("res://tools/sandbox/user_dir_sandbox.gd")
const TESTS_DIR := "res://tests/"
const CONFIG_PATH := "res://tests/run_all.json"
const DEFAULT_TIMEOUT_SEC := 300.0
## Six at once took the full run from about 24 minutes to under 5 on an Apple M1
## (8 cores, 8 GB) and peaked near 2.7 GB. Two cores stay free for the desktop.
const MAX_DEFAULT_JOBS := 6
const POLL_MSEC := 25
const READ_CHUNK := 65536
## Each two-process test gets its own port so parallel runs do not collide.
const LAN_BASE_PORT := 25800
## Every test also gets its own game LAN port (CHIBI_LAN_PORT), because levels
## start a LAN host when they load and tests running side by side would
## otherwise all reach for the same one. Kept clear of the ports tests pick
## for themselves.
const GAME_BASE_PORT := 45100
## The runner's own engine log lands here; children never write here.
const GUARD_IGNORED_DIRS := ["logs"]

var _filter := ""
var _only := ""
var _stream := false
var _test_args := PackedStringArray()
var _jobs := clampi(OS.get_processor_count() - 2, 1, MAX_DEFAULT_JOBS)
var _keep := false
var _list_only := false
var _diagnostics_only := false
var _all := false
var _diagnostics: Dictionary = {}
var _selection_error := false
var _known_failures: Dictionary = {}
var _timeouts: Dictionary = {}
var _two_process: Dictionary = {}
var _slow: Dictionary = {}
var _pair_index := 0
var _job_index := 0
var _run_root := ""


func _init() -> void:
	_parse_args()
	var code := _run()
	quit(code)


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		match args[i]:
			"--filter":
				i += 1
				if i >= args.size() or args[i].begins_with("--"):
					printerr("run_all: --filter requires a value")
					_selection_error = true
					break
				_filter = args[i] if i < args.size() else ""
			"--jobs":
				i += 1
				if i >= args.size() or args[i].begins_with("--"):
					printerr("run_all: --jobs requires a value")
					_selection_error = true
					break
				_jobs = maxi(1, int(args[i])) if i < args.size() else 1
			"--only":
				i += 1
				if i >= args.size() or args[i].begins_with("--"):
					printerr("run_all: --only requires a value")
					_selection_error = true
					break
				_only = args[i] if i < args.size() else ""
				_jobs = 1
				_stream = true
			"--diagnostics":
				_diagnostics_only = true
			"--all":
				_all = true
			"--stream":
				_stream = true
			"--":
				_test_args = args.slice(i + 1)
				break
			"--keep":
				_keep = true
			"--list":
				_list_only = true
			_:
				push_warning("run_all: unknown option %s" % args[i])
		i += 1
	var explicit_count := int(_only != "") + int(_filter != "")
	if int(_diagnostics_only) + int(_all) + explicit_count > 1:
		printerr("run_all: choose one of --only, --filter, --diagnostics or --all")
		_selection_error = true


func _run() -> int:
	if _selection_error or not _load_config():
		return 1
	var tests := _discover_tests()
	if _only == "" and _filter == "" and not _all:
		var selected := PackedStringArray()
		for path in tests:
			if _diagnostics.has(path) == _diagnostics_only:
				selected.append(path)
		tests = selected
	if tests.is_empty():
		printerr("run_all: no tests matched")
		return 1
	if _only != "" and tests.size() > 1:
		tests = _exact_name_matches(tests)
	if _only != "" and tests.size() > 1:
		printerr("run_all: --only %s matches %d tests; give more of the path:" % [_only, tests.size()])
		for path in tests:
			printerr("  " + path)
		return 1
	if _list_only:
		for path in tests:
			print(path)
		return 0

	# The process id keeps two runners started in the same second apart.
	_run_root = OS.get_temp_dir().path_join("chibi-tests-%d-%d" % [Time.get_unix_time_from_system(), OS.get_process_id()])
	DirAccess.make_dir_recursive_absolute(_run_root)
	var real_user_dir := OS.get_user_data_dir()
	var before := _snapshot(real_user_dir)
	var saved_env := _save_env()

	print("Running %d test scripts (%d at a time). Logs: %s" % [tests.size(), _jobs, _run_root])
	var started_at := Time.get_ticks_msec()
	var results := _run_pool(tests)
	_restore_env(saved_env)

	var after := _snapshot(real_user_dir)
	var guard_changes := _diff_snapshots(before, after)
	return _report(results, guard_changes, (Time.get_ticks_msec() - started_at) / 1000.0)


# --- Configuration and discovery -------------------------------------------

func _load_config() -> bool:
	if not FileAccess.file_exists(CONFIG_PATH):
		printerr("run_all: missing configuration: %s" % CONFIG_PATH)
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		printerr("run_all: %s is not a JSON object" % CONFIG_PATH)
		return false
	_known_failures = parsed.get("known_failures", {})
	_timeouts = parsed.get("timeouts", {})
	_two_process = parsed.get("two_process", {})
	_slow = parsed.get("slow", {})
	var diagnostic_paths: Variant = parsed.get("diagnostics", null)
	if not diagnostic_paths is Array:
		printerr("run_all: diagnostics must be an array of test paths")
		return false
	var discoverable := _test_files(TESTS_DIR)
	for path: Variant in diagnostic_paths:
		if not path is String or path not in discoverable or not _is_scene_tree_script(path, 0):
			printerr("run_all: diagnostics names an undiscoverable test: %s" % str(path))
			return false
		if _diagnostics.has(path):
			printerr("run_all: duplicate diagnostic: %s" % path)
			return false
		_diagnostics[path] = true
	for path: String in _known_failures.keys() + _timeouts.keys() + _two_process.keys() + _slow.keys():
		if not FileAccess.file_exists(path):
			printerr("run_all: %s names a missing test: %s" % [CONFIG_PATH, path])
			return false
	return true


func _discover_tests() -> PackedStringArray:
	var found := PackedStringArray()
	var exact := _only if _only.begins_with("res://") else "res://" + _only.trim_prefix("./")
	if _only != "" and _only.ends_with(".gd") and FileAccess.file_exists(exact):
		found.append(exact)
		return found
	var text := _only if _only != "" else _filter
	for path in _test_files(TESTS_DIR):
		if _is_scene_tree_script(path, 0) and (text == "" or path.contains(text)):
			found.append(path)
	found.sort()
	return _longest_first(found)


## Narrows --only matches to the one whose file name is <test>, <test>.gd or
## test_<test>.gd, when there is one.
func _exact_name_matches(tests: PackedStringArray) -> PackedStringArray:
	var names := [_only, _only + ".gd", "test_" + _only + ".gd"]
	var exact := PackedStringArray()
	for path in tests:
		if path.get_file() in names:
			exact.append(path)
	return exact if exact.size() == 1 else tests


## Every test_*.gd under <dir>, at any depth. Skips fixtures/ and dot-folders.
func _test_files(dir: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".gd") and file.begins_with("test_"):
			paths.append(dir + file)
	for sub in DirAccess.get_directories_at(dir):
		if sub != "fixtures" and not sub.begins_with("."):
			paths.append_array(_test_files(dir + sub + "/"))
	return paths


## Puts the tests listed under "slow" first, longest first. The rest keep their
## name order.
func _longest_first(paths: PackedStringArray) -> PackedStringArray:
	var slow: Array = []
	var rest := PackedStringArray()
	for path in paths:
		if _slow.has(path):
			slow.append(path)
		else:
			rest.append(path)
	slow.sort_custom(func(a: String, b: String) -> bool: return float(_slow[a]) > float(_slow[b]))
	var ordered := PackedStringArray(slow)
	ordered.append_array(rest)
	return ordered


## Follows `extends "res://..."` chains so helpers named test_* that extend
## RefCounted or Node are left to the scripts that load them.
func _is_scene_tree_script(path: String, depth: int) -> bool:
	if depth > 8 or not FileAccess.file_exists(path):
		return false
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var text := line.strip_edges()
		if not text.begins_with("extends "):
			continue
		var base := text.trim_prefix("extends ").strip_edges()
		if base == "SceneTree":
			return true
		if base.begins_with("\""):
			return _is_scene_tree_script(base.trim_prefix("\"").get_slice("\"", 0), depth + 1)
		return false
	return false


# --- Running ----------------------------------------------------------------

func _run_pool(tests: PackedStringArray) -> Array[Dictionary]:
	var queue := Array(tests)
	var running: Array[Dictionary] = []
	var done: Array[Dictionary] = []
	while not queue.is_empty() or not running.is_empty():
		while running.size() < _jobs and not queue.is_empty():
			running.append(_start(queue.pop_front()))
		for job in running.duplicate():
			_drain(job)
			var elapsed: float = (Time.get_ticks_msec() - int(job.started)) / 1000.0
			var finished := _all_exited(job)
			if not finished and elapsed > job.timeout:
				for proc: Dictionary in job.procs:
					if OS.is_process_running(proc.pid):
						OS.kill(proc.pid)
				job.timed_out = true
				finished = true
			if finished:
				_drain(job)
				running.erase(job)
				var result := _finish(job, elapsed)
				done.append(result)
				_print_result(result)
		OS.delay_msec(POLL_MSEC)
	return done


## A job is one test. Most run as one process; a test listed under
## "two_process" in run_all.json runs as a host and a guest at the same time,
## each with its own home folder and a shared CHIBI_LAN_TEST_DIR.
func _start(path: String) -> Dictionary:
	var slug := path.get_file().get_basename()
	var job := {
		path = path, homes = [], procs = [], started = Time.get_ticks_msec(),
		timeout = float(_timeouts.get(path, DEFAULT_TIMEOUT_SEC)), timed_out = false,
		spawn_failed = false,
	}
	var roles := [{name = "", args = []}]
	_job_index += 1
	OS.set_environment("CHIBI_LAN_PORT", str(GAME_BASE_PORT + _job_index))
	if _two_process.has(path):
		_pair_index += 1
		var shared := _run_root.path_join(slug).path_join("shared")
		DirAccess.make_dir_recursive_absolute(shared)
		job.homes.append(_run_root.path_join(slug))
		OS.set_environment("CHIBI_LAN_TEST_DIR", shared)
		OS.set_environment("CHIBI_LAN_TEST_PORT", str(LAN_BASE_PORT + _pair_index))
		var guest_args: Array = _two_process[path].get("guest_args", [])
		roles = [{name = "host", args = []}, {name = "guest", args = guest_args}]
	for role: Dictionary in roles:
		var home := _run_root.path_join(slug)
		if role.name != "":
			home = home.path_join(role.name)
		DirAccess.make_dir_recursive_absolute(home)
		job.homes.append(home)
		UserDirSandbox.point_at(home)
		var args := PackedStringArray([
			"--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", path,
		])
		var child_args := PackedStringArray(role.args) + _test_args
		if not child_args.is_empty():
			args.append("--")
			args.append_array(child_args)
		var pipe := OS.execute_with_pipe(OS.get_executable_path(), args, false)
		if pipe.is_empty():
			job.spawn_failed = true
			break
		job.procs.append({
			role = role.name, pid = pipe.pid, stdio = pipe.stdio, stderr = pipe.stderr,
			output = PackedByteArray(),
		})
	OS.unset_environment("CHIBI_LAN_TEST_DIR")
	OS.unset_environment("CHIBI_LAN_TEST_PORT")
	OS.unset_environment("CHIBI_LAN_PORT")
	return job


func _all_exited(job: Dictionary) -> bool:
	for proc: Dictionary in job.procs:
		if OS.is_process_running(proc.pid):
			return false
	return true


## Reads whatever the children have written so a full pipe never blocks them.
func _drain(job: Dictionary) -> void:
	for proc: Dictionary in job.procs:
		for stream: FileAccess in [proc.stdio, proc.stderr]:
			var chunk := stream.get_buffer(READ_CHUNK)
			while not chunk.is_empty():
				proc.output.append_array(chunk)
				if _stream:
					printraw(chunk.get_string_from_utf8())
				chunk = stream.get_buffer(READ_CHUNK)


func _finish(job: Dictionary, elapsed: float) -> Dictionary:
	var output := ""
	var exit_codes := PackedStringArray()
	var any_nonzero := false
	for proc: Dictionary in job.procs:
		var text: String = proc.output.get_string_from_utf8()
		output += ("===== %s =====\n" % proc.role if proc.role != "" else "") + text
		if not job.timed_out:
			var code := OS.get_process_exit_code(proc.pid)
			if code != 0:
				any_nonzero = true
				exit_codes.append(("%s " % proc.role if proc.role != "" else "") + str(code))
	var script_errors := output.count("SCRIPT ERROR")
	var engine_errors := output.count("\nERROR:") + (1 if output.begins_with("ERROR:") else 0)

	var failure := ""
	if job.spawn_failed:
		failure = "could not start Godot"
	elif job.timed_out:
		failure = "timed out after %d s" % int(job.timeout)
		if script_errors > 0:
			failure += " after %d script error(s)" % script_errors
	elif any_nonzero:
		failure = "exit code " + ", ".join(exit_codes)
	elif script_errors > 0:
		failure = "%d script error(s)" % script_errors

	var known: bool = _known_failures.has(job.path)
	var status := "PASS"
	if failure != "":
		status = "KNOWN" if known else ("TIMEOUT" if job.timed_out else "FAIL")
	elif known:
		status = "UNEXPECTED PASS"
		failure = "listed as a known failure but passed; remove it from run_all.json"

	var log_path: String = _run_root.path_join(job.path.get_file().get_basename() + ".log")
	var keep_files := _keep or status != "PASS"
	if keep_files:
		var file := FileAccess.open(log_path, FileAccess.WRITE)
		if file:
			file.store_string(output)
	if not _keep:
		for home: String in job.homes:
			_remove_tree(home)

	return {
		path = job.path, status = status, detail = failure, seconds = elapsed,
		engine_errors = engine_errors, log = log_path if keep_files else "",
	}


func _print_result(result: Dictionary) -> void:
	var line := "%-16s %6.1fs  %s" % [result.status, result.seconds, result.path]
	if result.detail != "":
		line += "  (%s)" % result.detail
	if result.engine_errors > 0:
		line += "  [%d engine ERROR lines]" % result.engine_errors
	print(line)


# --- Reporting --------------------------------------------------------------

func _report(results: Array[Dictionary], guard_changes: PackedStringArray, total_sec: float) -> int:
	var counts := {}
	for result in results:
		counts[result.status] = counts.get(result.status, 0) + 1
	print("")
	print("Summary: %s in %.0f s" % [", ".join(counts.keys().map(func(k): return "%d %s" % [counts[k], k])), total_sec])
	for result in results:
		if result.status != "PASS" and result.status != "KNOWN":
			print("  %s %s: %s  log: %s" % [result.status, result.path, result.detail, result.log])
	for result in results:
		if result.status == "KNOWN":
			var entry: Dictionary = _known_failures[result.path]
			print("  KNOWN %s: %s (%s)" % [result.path, entry.get("reason", ""), entry.get("issue", "")])

	var ok := true
	for result in results:
		if result.status not in ["PASS", "KNOWN"]:
			ok = false
	if not guard_changes.is_empty():
		ok = false
		print("Real save folder changed during the run (%s):" % OS.get_user_data_dir())
		for change in guard_changes:
			print("  " + change)
	print("RESULT: %s" % ("PASS" if ok else "FAIL"))
	if not _keep and ok:
		_remove_tree(_run_root)
	return 0 if ok else 1


# --- Real save folder guard ---------------------------------------------------

func _snapshot(root: String) -> Dictionary:
	var entries := {}
	if DirAccess.dir_exists_absolute(root):
		_snapshot_dir(root, "", entries)
	return entries


func _snapshot_dir(root: String, rel: String, entries: Dictionary) -> void:
	var dir := DirAccess.open(root.path_join(rel))
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		var sub_rel := rel.path_join(sub) if rel != "" else sub
		if rel == "" and sub in GUARD_IGNORED_DIRS:
			continue
		_snapshot_dir(root, sub_rel, entries)
	for file in dir.get_files():
		var file_rel := rel.path_join(file) if rel != "" else file
		var full := root.path_join(file_rel)
		entries[file_rel] = "%d:%d" % [FileAccess.get_modified_time(full), FileAccess.get_size(full)]


func _diff_snapshots(before: Dictionary, after: Dictionary) -> PackedStringArray:
	var changes := PackedStringArray()
	for key in after:
		if not before.has(key):
			changes.append("added " + key)
		elif before[key] != after[key]:
			changes.append("changed " + key)
	for key in before:
		if not after.has(key):
			changes.append("removed " + key)
	return changes


# --- Helpers ----------------------------------------------------------------

const _ENV_KEYS := ["CHIBI_LAN_TEST_DIR", "CHIBI_LAN_TEST_PORT", "CHIBI_LAN_PORT"]


func _save_env() -> Dictionary:
	return UserDirSandbox.save_env(UserDirSandbox.ENV_KEYS + _ENV_KEYS)


func _restore_env(saved: Dictionary) -> void:
	UserDirSandbox.restore(saved)


func _remove_tree(path: String) -> void:
	UserDirSandbox.remove_tree(path)
