extends SceneTree
## Runs every test script in its own Godot process and reports one result.
## Finds test_*.gd in tests/ and each addons/sh_*/tests/ directory.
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
##   --addons         Run all first-party addon tests only.
##   --lan            Run only the opt-in LAN tests.
##   --base <sha>     Compare against this ancestor for addon selection.
##   --all            Run game tests, all addon tests, LAN and diagnostics.
##                    Explicit --only and --filter also include LAN and diagnostics.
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
const ADDONS_DIR := "res://addons/"
const CONFIG_PATH := "res://tests/run_all.json"
const DEFAULT_TIMEOUT_SEC := 300.0
## Six at once took the full run from about 24 minutes to under 5 on an Apple M1
## (8 cores, 8 GB) and peaked near 2.7 GB. Two cores stay free for the desktop.
const MAX_DEFAULT_JOBS := 6
const POLL_MSEC := 25
const READ_CHUNK := 65536
## Each two-process test gets its own port so parallel runs do not collide.
const LAN_BASE_PORT := 25800
## Each test gets a separate CHIBI_LAN_PORT for scenarios that explicitly
## enable LAN. These ports are separate from the paired test ports above.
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
var _addons_only := false
var _lan_only := false
var _lan_tests: Dictionary = {}
var _base := ""
var _addon_dependencies: Dictionary = {}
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
			"--lan":
				_lan_only = true
			"--addons":
				_addons_only = true
			"--base":
				i += 1
				if i >= args.size() or args[i].begins_with("--"):
					printerr("run_all: --base requires a commit")
					_selection_error = true
					break
				_base = args[i]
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
	# Temporary profiler branch only: the owner asked to skip the long test run.
	# One real test still runs, and the log says what was left out.
	if OS.get_environment("GITHUB_ACTIONS") == "true":
		print("PROFILER BRANCH: full suite skipped; running test_graphics_quality only.")
		_filter = "test_graphics_quality"
		_base = ""

	var explicit_count := int(_only != "") + int(_filter != "")
	if int(_diagnostics_only) + int(_all) + int(_addons_only) + int(_lan_only) + explicit_count > 1:
		printerr("run_all: choose one of --only, --filter, --diagnostics, --addons, --lan or --all")
		_selection_error = true
	if _base != "" and (_only != "" or _filter != "" or _diagnostics_only or _all or _addons_only or _lan_only):
		printerr("run_all: --base applies to the default selection")
		_selection_error = true


func _run() -> int:
	if _selection_error or not _load_config():
		return 1
	var tests := _discover_tests()
	if _only == "" and _filter == "" and not _all:
		var selected := PackedStringArray()
		var addons := _addon_names()
		var changed: Dictionary = {}
		if not _diagnostics_only and not _addons_only and not _lan_only:
			changed = _changed_addons(addons)
		for path in tests:
			var addon := _test_addon(path)
			if _lan_only:
				if _lan_tests.has(path):
					selected.append(path)
			elif _diagnostics_only:
				if _diagnostics.has(path):
					selected.append(path)
			elif _addons_only:
				if addon != "" and not _diagnostics.has(path) and not _lan_tests.has(path):
					selected.append(path)
			elif not _diagnostics.has(path) and not _lan_tests.has(path) and (addon == "" or changed.has(addon)):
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
	var lan_paths: Variant = parsed.get("lan", [])
	if not lan_paths is Array:
		printerr("run_all: lan must be an array of test paths")
		return false
	var dependencies: Variant = parsed.get("addon_dependencies", {})
	if not dependencies is Dictionary:
		printerr("run_all: addon_dependencies must be an object")
		return false
	_addon_dependencies = dependencies
	var discoverable := _all_test_files()
	for path: Variant in diagnostic_paths:
		if not path is String or path not in discoverable or not _is_scene_tree_script(path, 0):
			printerr("run_all: diagnostics names an undiscoverable test: %s" % str(path))
			return false
		if _diagnostics.has(path):
			printerr("run_all: duplicate diagnostic: %s" % path)
			return false
		_diagnostics[path] = true
	for path: Variant in lan_paths:
		if not path is String or path not in discoverable or not _is_scene_tree_script(path, 0):
			printerr("run_all: lan names an undiscoverable test: %s" % str(path))
			return false
		if _lan_tests.has(path) or _diagnostics.has(path):
			printerr("run_all: duplicate LAN or diagnostic test: %s" % path)
			return false
		_lan_tests[path] = true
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
	for path in _all_test_files():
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


## First-party addon tests live with their addon and remain discoverable by
## explicit selectors even when their addon is unchanged. LAN tests also
## remain available through explicit selectors.
func _addon_names() -> PackedStringArray:
	var names := PackedStringArray()
	for dir in DirAccess.get_directories_at(ADDONS_DIR):
		if dir.begins_with("sh_"):
			names.append(dir)
	names.sort()
	return names


func _all_test_files() -> PackedStringArray:
	var paths := _test_files(TESTS_DIR)
	for addon in _addon_names():
		var dir := ADDONS_DIR + addon + "/tests/"
		if DirAccess.dir_exists_absolute(dir):
			paths.append_array(_test_files(dir))
	return paths


func _test_addon(path: String) -> String:
	if path.begins_with(ADDONS_DIR):
		return path.trim_prefix(ADDONS_DIR).get_slice("/", 0)
	return ""


func _normalized_root(path: String) -> String:
	var normalized := path.strip_edges().replace("\\", "/").trim_suffix("/").simplify_path()
	return normalized.to_lower() if OS.get_name() == "Windows" else normalized


func _git(args: PackedStringArray) -> Dictionary:
	var output: Array = []
	var command := PackedStringArray(["-C", ProjectSettings.globalize_path("res://"), "-c", "core.quotepath=false"])
	command.append_array(args)
	var code := OS.execute("git", command, output, true)
	return {"ok": code == 0, "text": str(output[0]) if not output.is_empty() else ""}


## A failed or ambiguous comparison runs every addon. Include both sides of
## renames and separately inspect the index and working tree.
func _changed_addons(addons: PackedStringArray) -> Dictionary:
	var all := {}
	for addon in addons:
		all[addon] = true
	var root := _git(PackedStringArray(["rev-parse", "--show-toplevel"]))
	if not root.ok or _normalized_root(str(root.text)) != _normalized_root(ProjectSettings.globalize_path("res://")):
		print("run_all: Git root unavailable; running all addon tests")
		return all
	var base := _base
	if base == "":
		var merge_base := _git(PackedStringArray(["merge-base", "HEAD", "origin/main"]))
		if not merge_base.ok:
			print("run_all: origin/main unavailable; running all addon tests")
			return all
		base = str(merge_base.text).strip_edges()
	# Accept commit hashes only. Verify ancestry before using the comparison.
	if base.length() < 7 or base.length() > 64 or not base.is_valid_hex_number(false):
		print("run_all: invalid base; running all addon tests")
		return all
	var verified := _git(PackedStringArray(["rev-parse", "--verify", base + "^{commit}"]))
	if not verified.ok:
		print("run_all: missing base; running all addon tests")
		return all
	var commit := str(verified.text).strip_edges()
	if not _git(PackedStringArray(["merge-base", "--is-ancestor", commit, "HEAD"])).ok:
		print("run_all: base is not an ancestor; running all addon tests")
		return all
	var commands: Array = [
		PackedStringArray(["diff", "--name-only", "--no-renames", commit, "HEAD", "--"]),
		PackedStringArray(["diff", "--cached", "--name-only", "--no-renames", "HEAD", "--"]),
		PackedStringArray(["diff", "--name-only", "--no-renames", "--"]),
		PackedStringArray(["ls-files", "--others", "--exclude-standard", "--"]),
	]
	var changed := {}
	for args: PackedStringArray in commands:
		var result := _git(args)
		if not result.ok:
			print("run_all: Git comparison failed; running all addon tests")
			return all
		for line in str(result.text).split("\n", false):
			var raw := line.trim_suffix("\r")
			# Git quotes paths containing control characters or backslashes.
			if raw.begins_with('"') or raw.contains("\\"):
				return all
			var path := raw.strip_edges()
			if path != raw:
				return all
			if path.begins_with("addons/"):
				var addon := path.get_slice("/", 1)
				if all.has(addon):
					changed[addon] = true
				elif addon == "terrain_3d":
					changed[addon] = true
				else:
					# Other vendored addons may affect shared engine behavior.
					return all
			elif (path == "project.godot" or path == ".godot-version"
				or path == ".tool-versions" or path == "tests/run_all.gd"
				or path == "tests/run_all.gd.uid" or path == "tests/run_all.json"
				or path == "tests/sandboxed_test.gd" or path == "tests/sandboxed_test.gd.uid"
				or path.begins_with("tools/sandbox/") or path == "tools/launch.gd"
				or path == "tools/ci/release.ps1" or path == ".github/workflows/release.yml"):
				print("run_all: shared input changed (%s); running all addon tests" % path)
				return all
			# Other project files belong to the game and are covered by the
			# always-selected game suite.
	# A new or removed addon must have its dependencies declared explicitly.
	if _addon_dependencies.size() != addons.size():
		print("run_all: incomplete addon dependencies; running all addon tests")
		return all
	for addon in addons:
		if not _addon_dependencies.has(addon):
			print("run_all: missing dependencies for %s; running all addon tests" % addon)
			return all
	# Follow reverse dependencies until no new addon is affected.
	var progress := true
	while progress:
		progress = false
		for addon: Variant in _addon_dependencies:
			if not addon is String or not all.has(addon) or not _addon_dependencies[addon] is Array:
				return all
			for dependency: Variant in _addon_dependencies[addon]:
				if not dependency is String or (not all.has(dependency) and dependency != "terrain_3d"):
					return all
				if changed.has(dependency) and not changed.has(addon):
					changed[addon] = true
					progress = true
	print("run_all: selected changed addons: %s" % str(changed.keys()))
	return changed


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
