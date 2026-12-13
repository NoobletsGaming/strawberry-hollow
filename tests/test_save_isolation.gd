extends "res://tests/sandboxed_test.gd"

## Issue #146: no way of starting a test, probe or playtest from this project
## changes an existing save folder. Builds a disposable parent home, seeds its
## save folder, then, with that parent as the launching environment:
##
## - runs one test through the runner (`--only`), and one that writes and fails,
## - runs two runners and the launcher at the same time,
## - starts the launcher with a throwaway profile and twice with a named one,
## - starts a test directly with no sandbox marker, and with a stale one.
##
## Afterwards the parent's save folder must be byte-identical (the engine's
## own logs/ folder aside). Runs on every desktop platform the suite runs on,
## so the release workflow checks Windows.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only test_save_isolation

const UserDirSandbox := preload("res://tools/sandbox/user_dir_sandbox.gd")
const SaveIsolationFiles := preload("res://tests/fixtures/save_isolation/save_isolation_files.gd")
const SEED := "res://tests/fixtures/save_isolation/seed_saves.gd"
const WRITER := "res://tests/fixtures/save_isolation/fixture_writer.gd"
const RUNNER := "res://tests/run_all.gd"
const LAUNCHER := "res://tools/launch.gd"
const LAUNCH_TIMEOUT_MSEC := 180000
const READ_CHUNK := 65536

var _failures := 0
var _checks := 0
var _parent := ""


func _initialize() -> void:
	_parent = OS.get_temp_dir().path_join("chibi-save-isolation-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_parent)
	var user_dir := _seed()
	if user_dir != "":
		var before := _snapshot(user_dir)
		_expect(before.size() >= SaveIsolationFiles.PATHS.size(), "the parent save folder is seeded (%d files)" % before.size())
		_run_launches()
		var changes := _diff(before, _snapshot(user_dir))
		_expect(changes.is_empty(), "the parent save folder is byte-identical; changed:\n  " + "\n  ".join(changes))
	UserDirSandbox.remove_tree(_parent)
	print("test_save_isolation: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Seeds the parent's user:// with a direct launch and returns its path.
func _seed() -> String:
	var seeded: Dictionary = _wait([_spawn([SEED], "seed", false)])[0]
	var user_dir := ""
	for line in seeded.text.split("\n"):
		if line.begins_with("USER_DIR="):
			user_dir = line.trim_prefix("USER_DIR=").strip_edges()
	_expect(seeded.code == 0 and user_dir != "", "seed the parent save folder: %s" % seeded.text)
	_expect(is_inside(user_dir, _parent), "the seeded folder is under the disposable parent: %s" % user_dir)
	return user_dir


func _run_launches() -> void:
	var single: Dictionary = _wait([_runner(["--only", WRITER])])[0]
	_expect(single.code == 0 and single.text.contains("WRITER_RUNS=1"), "a single runner launch passes: %s" % single.text)

	var failing: Dictionary = _wait([_runner(["--only", WRITER, "--", "--fail"])])[0]
	_expect(failing.code != 0 and failing.text.contains("WRITER_RUNS=1"), "a failing runner launch fails: %s" % failing.text)

	var overlapping: Array = _wait([
		_runner(["--only", WRITER]),
		_runner(["--only", WRITER, "--", "--fail"]),
		_launcher(["--", "--headless", "--script", WRITER]),
	])
	_expect(overlapping[0].code == 0 and overlapping[1].code != 0 and overlapping[2].code == 0,
		"overlapping runners and launcher finish as expected: %s" % [overlapping.map(func(r): return r.code)])

	var throwaway: Dictionary = _wait([_launcher(["--", "--headless", "--script", WRITER])])[0]
	_expect(throwaway.code == 0 and throwaway.text.contains("WRITER_RUNS=1"), "a throwaway launch starts clean: %s" % throwaway.text)
	var failing_launch: Dictionary = _wait([_launcher(["--", "--headless", "--script", WRITER, "--", "--fail"])])[0]
	_expect(failing_launch.code == 1, "the launcher returns the child's exit code: %s" % failing_launch.text)

	var profile := "save-isolation-%d" % OS.get_process_id()
	var first: Dictionary = _wait([_launcher(["--save-profile", profile, "--", "--headless", "--script", WRITER])])[0]
	var second: Dictionary = _wait([_launcher(["--save-profile", profile, "--", "--headless", "--script", WRITER])])[0]
	_expect(first.text.contains("WRITER_RUNS=1") and second.text.contains("WRITER_RUNS=2"),
		"a named profile keeps its saves between launches: %s / %s" % [first.text, second.text])

	var direct: Dictionary = _wait([_spawn([WRITER], "direct", false)])[0]
	_expect(direct.text.contains("REFUSED") and not direct.text.contains("WRITER_RUNS"),
		"a direct launch without the marker is refused: %s" % direct.text)
	var stale: Dictionary = _wait([_spawn([WRITER], "stale", true)])[0]
	_expect(stale.text.contains("REFUSED") and not stale.text.contains("WRITER_RUNS"),
		"a direct launch with a marker for another folder is refused: %s" % stale.text)


func _runner(args: Array) -> Dictionary:
	return _spawn([RUNNER, "--"] + args, "runner", false)


func _launcher(args: Array) -> Dictionary:
	return _spawn([LAUNCHER, "--"] + args, "launcher", false)


## Starts `godot --headless --path <project> --script <args...>` with the
## disposable parent as its home. `stale_marker` leaves CHIBI_TEST_SANDBOX
## naming another folder; otherwise it is unset, as in a fresh shell.
func _spawn(script_and_args: Array, label: String, stale_marker: bool) -> Dictionary:
	var saved := UserDirSandbox.save_env()
	UserDirSandbox.point_at(_parent)
	if stale_marker:
		OS.set_environment(UserDirSandbox.SANDBOX_ENV, _parent.path_join("some-other-run"))
	else:
		OS.unset_environment(UserDirSandbox.SANDBOX_ENV)
	var args := PackedStringArray(["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script"])
	args.append_array(PackedStringArray(script_and_args))
	var pipe := OS.execute_with_pipe(OS.get_executable_path(), args, false)
	UserDirSandbox.restore(saved)
	_expect(not pipe.is_empty(), "start %s" % label)
	return {label = label, pipe = pipe, output = PackedByteArray(), started = Time.get_ticks_msec()}


## Waits for every job and returns {code, text} for each, in order.
func _wait(jobs: Array) -> Array:
	var results := []
	var running := true
	while running:
		running = false
		for job: Dictionary in jobs:
			if job.pipe.is_empty():
				continue
			_drain(job)
			if OS.is_process_running(job.pipe.pid):
				if Time.get_ticks_msec() - int(job.started) > LAUNCH_TIMEOUT_MSEC:
					OS.kill(job.pipe.pid)
					_expect(false, "%s finished in time" % job.label)
				else:
					running = true
		OS.delay_msec(20)
	for job: Dictionary in jobs:
		if job.pipe.is_empty():
			results.append({code = -1, text = ""})
			continue
		_drain(job)
		results.append({code = OS.get_process_exit_code(job.pipe.pid), text = job.output.get_string_from_utf8()})
	return results


func _drain(job: Dictionary) -> void:
	for stream: FileAccess in [job.pipe.stdio, job.pipe.stderr]:
		var chunk := stream.get_buffer(READ_CHUNK)
		while not chunk.is_empty():
			job.output.append_array(chunk)
			chunk = stream.get_buffer(READ_CHUNK)


## Every file under `root` (logs/ aside) with its size and MD5.
func _snapshot(root: String) -> Dictionary:
	var entries := {}
	_snapshot_dir(root, "", entries)
	return entries


func _snapshot_dir(root: String, rel: String, entries: Dictionary) -> void:
	var dir := DirAccess.open(root.path_join(rel))
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		if rel == "" and sub == "logs":
			continue
		_snapshot_dir(root, rel.path_join(sub) if rel != "" else sub, entries)
	for file in dir.get_files():
		var file_rel := rel.path_join(file) if rel != "" else file
		var full := root.path_join(file_rel)
		entries[file_rel] = "%d:%s" % [FileAccess.get_size(full), FileAccess.get_md5(full)]


func _diff(before: Dictionary, after: Dictionary) -> PackedStringArray:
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


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)
