extends "res://tests/sandboxed_test.gd"

## WorldClock day count: derived hours and days, forward-only time, counting
## only in playable levels and never while paused, saving through its own file,
## and local save ownership.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter world_clock

const ClockScript := preload("res://features/world_time/world_clock.gd")
const TEST_DIR := "user://test_world_clock"
const TEST_PORT := 24785
## Default day length: 24 game hours in 16 real minutes is 1.5 game minutes a second.
const MINUTES_PER_REAL_SECOND := 1.5

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	_reset_dir()
	_test_fresh_world()
	_test_two_days_and_day_signal()
	_test_forward_only()
	_test_presentation_overrides()
	_test_save_and_reload()
	_test_unreadable_file_is_set_aside()
	await _test_counts_only_in_playable_levels()
	await _test_pause_stops_time()
	_test_guest_never_saves()
	_reset_dir()
	print("=== WORLD CLOCK: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _new_clock(file: String) -> Node:
	var clock: Node = ClockScript.new()
	clock.save_path = TEST_DIR.path_join(file)
	clock.lan_runtime_path = NodePath()
	return clock


func _test_fresh_world() -> void:
	var clock := _new_clock("fresh.json")
	root.add_child(clock)
	_check(is_equal_approx(clock.world_minutes, 1050.0) and clock.day == 0
		and is_equal_approx(clock.time_of_day, 17.5), "A new world starts on day 0 at 17:30")
	_check(not FileAccess.file_exists(clock.save_path), "Loading a new world writes nothing")
	clock.free()


func _test_two_days_and_day_signal() -> void:
	var clock := _new_clock("days.json")
	root.add_child(clock)
	var started: Array[int] = []
	clock.day_started.connect(func(d: int) -> void: started.append(d))
	var before: float = clock.world_minutes
	for _second in int(2880.0 / MINUTES_PER_REAL_SECOND):
		clock.advance_minutes(MINUTES_PER_REAL_SECOND)
	_check(is_equal_approx(clock.world_minutes - before, 2880.0),
		"Two simulated days add 2,880 minutes (got %.3f)" % (clock.world_minutes - before))
	_check(started == [1, 2] and clock.day == 2, "day_started fires once for each new day: %s" % [started])
	clock.advance_minutes(ClockScript.MINUTES_PER_DAY * 3)
	_check(started == [1, 2, 3, 4, 5], "A jump of several days fires each day in turn: %s" % [started])
	clock.free()


func _test_forward_only() -> void:
	var clock := _new_clock("forward.json")
	root.add_child(clock)
	var before: float = clock.world_minutes
	clock.advance_to_hour(12.0)
	_check(is_equal_approx(clock.time_of_day, 12.0) and clock.world_minutes > before
		and clock.world_minutes - before < ClockScript.MINUTES_PER_DAY,
		"Setting an earlier hour moves forward to the next noon")
	before = clock.world_minutes
	clock.time_of_day = 6.0
	_check(is_equal_approx(clock.time_of_day, 6.0) and clock.world_minutes > before,
		"Assigning time_of_day also moves forward")
	before = clock.world_minutes
	clock.advance_to_hour(6.0)
	_check(is_equal_approx(clock.world_minutes, before), "Setting the current hour adds nothing")
	clock.advance_minutes(-30.0)
	clock.advance_minutes(NAN)
	_check(is_equal_approx(clock.world_minutes, before), "Negative or invalid advances are ignored")
	clock.free()


func _test_presentation_overrides() -> void:
	var clock := _new_clock("presentation.json")
	root.add_child(clock)
	clock.running = false
	clock.world_minutes = 1430.0
	var level := Node3D.new()
	level.add_to_group(ClockScript.LEVEL_GROUP)
	root.add_child(level)
	current_scene = level
	var day_events: Array[int] = []
	clock.day_started.connect(func(new_day: int) -> void: day_events.append(new_day))
	var original_moon: float = clock.moon_phase
	var original_minutes: float = clock.world_minutes
	_check(clock.set_presentation_time(23.5)
		and is_equal_approx(clock.presentation_time_of_day, 23.5)
		and is_equal_approx(clock.world_minutes, original_minutes),
		"Setting presentation time changes the sky readout without changing world minutes")
	_check(clock.adjust_presentation_time_minutes(90.0)
		and is_equal_approx(clock.presentation_time_of_day, 1.0)
		and is_equal_approx(clock.world_minutes, original_minutes),
		"Presentation durations wrap across midnight without moving the simulation clock")
	clock.advance_minutes(30.0)
	_check(is_equal_approx(clock.time_of_day, 0.3333333)
		and is_equal_approx(clock.presentation_time_of_day, 1.5)
		and day_events == [1],
		"The displayed offset advances with monotonic world time and midnight events still fire")
	_check(clock.freeze_presentation_time(), "Presentation time can be frozen")
	var frozen_hour: float = clock.presentation_time_of_day
	var before_frozen_tick: float = clock.world_minutes
	var before_cloud_tick: float = clock.cloud_time
	clock.running = true
	clock._process(1.0)
	_check(clock.world_minutes > before_frozen_tick and clock.presentation_time_of_day == frozen_hour
		and clock.cloud_time > before_cloud_tick,
		"Freezing holds only sky time while simulation minutes and cloud drift keep advancing")
	clock.running = false
	clock.advance_minutes(ClockScript.MINUTES_PER_DAY)
	_check(clock.presentation_time_of_day == frozen_hour and day_events == [1, 2],
		"Day events continue to emit while the presentation hour is frozen")
	_check(clock.resume_presentation_time() and clock.presentation_time_of_day == frozen_hour,
		"Resuming continues from the frozen display hour without snapping to simulation time")
	clock.advance_minutes(30.0)
	_check(is_equal_approx(clock.presentation_time_of_day, frozen_hour + 0.5),
		"Resumed presentation time advances at the normal world rate")
	_check(clock.set_presentation_moon_phase(1.0)
		and is_zero_approx(clock.presentation_moon_phase)
		and is_equal_approx(clock.moon_phase, original_moon),
		"A normalized presentation moon phase wraps 1 to 0 without mutating the saved phase")
	clock.set_presentation_multiplayer_active(true)
	_check(not clock.can_override_presentation()
		and is_equal_approx(clock.presentation_time_of_day, clock.time_of_day)
		and is_equal_approx(clock.presentation_moon_phase, clock.moon_phase)
		and not clock.set_presentation_time(12.0)
		and not clock.set_presentation_moon_phase(0.25),
		"The HUD's active multiplayer state blocks presentation overrides")
	clock.set_presentation_multiplayer_active(false)
	_check(clock.can_override_presentation()
		and is_zero_approx(clock.presentation_moon_phase),
		"Leaving multiplayer clears the policy gate without changing durable clock values")
	_check(clock.save(), "The world clock still saves while presentation overrides are active")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(clock.save_path))
	var record: Dictionary = saved.get("data", {})
	_check(record.keys().size() == 3 and not record.has("presentation_time_of_day")
		and not record.has("presentation_moon_phase")
		and is_equal_approx(float(record.get("moon_phase", -1.0)), original_moon),
		"The save record contains no transient presentation overrides")
	var saved_minutes: float = clock.world_minutes
	clock._following_host = true
	_check(not clock.can_override_presentation()
		and is_equal_approx(clock.presentation_time_of_day, clock.time_of_day)
		and is_equal_approx(clock.presentation_moon_phase, clock.moon_phase)
		and not clock.set_presentation_time(12.0)
		and not clock.set_presentation_moon_phase(0.25),
		"Presentation overrides are ignored and rejected while following a LAN host")
	clock._following_host = false
	current_scene = null
	level.free()
	clock.free()
	var reopened := _new_clock("presentation.json")
	root.add_child(reopened)
	_check(is_equal_approx(reopened.world_minutes, saved_minutes)
		and is_equal_approx(reopened.presentation_time_of_day, reopened.time_of_day)
		and is_equal_approx(reopened.presentation_moon_phase, original_moon)
		and not reopened.is_presentation_time_frozen(),
		"Transient presentation values reset after reopening the world clock")
	reopened.free()


func _test_save_and_reload() -> void:
	var clock := _new_clock("roundtrip.json")
	root.add_child(clock)
	clock.advance_minutes(5000.25)
	clock.moon_phase = 0.25
	_check(clock.save(), "The clock saves")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(clock.save_path))
	var record: Dictionary = saved.get("data", {})
	_check(saved.get("key") == "world_clock" and int(saved.get("version", 0)) == ClockScript.SAVE_VERSION
		and record.keys().size() == 3 and record.has("world_minutes") and not record.has("saved_at"),
		"The record holds only count, moon phase and day length; no real-world time")
	var expected: float = clock.world_minutes
	clock.free()
	OS.delay_msec(1200)
	var reopened := _new_clock("roundtrip.json")
	root.add_child(reopened)
	_check(is_equal_approx(reopened.world_minutes, expected) and is_equal_approx(reopened.moon_phase, 0.25),
		"Reopening after real time has passed shows the same day and time")
	reopened.free()


func _test_unreadable_file_is_set_aside() -> void:
	var path := TEST_DIR.path_join("damaged.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{ not json")
	file.close()
	var clock := _new_clock("damaged.json")
	root.add_child(clock)
	_check(is_equal_approx(clock.world_minutes, 1050.0), "An unreadable save starts a fresh count")
	clock.advance_minutes(10.0)
	_check(clock.save() and FileAccess.file_exists(path + ".damaged"),
		"Saving keeps the unreadable file aside instead of overwriting it")
	clock.free()


func _test_counts_only_in_playable_levels() -> void:
	var clock := _new_clock("levels.json")
	root.add_child(clock)
	var title := Node3D.new()
	title.name = "TitleLike"
	root.add_child(title)
	current_scene = title
	var before: float = clock.world_minutes
	clock._process(1.0)
	_check(is_equal_approx(clock.world_minutes, before), "Time on a non-level scene adds nothing")
	var level := Node3D.new()
	level.name = "LevelLike"
	level.add_to_group(ClockScript.LEVEL_GROUP)
	root.add_child(level)
	current_scene = level
	clock._process(1.0)
	_check(is_equal_approx(clock.world_minutes - before, MINUTES_PER_REAL_SECOND),
		"A real second in a playable level adds 1.5 game minutes")
	clock.running = false
	before = clock.world_minutes
	clock._process(1.0)
	_check(is_equal_approx(clock.world_minutes, before), "A stopped clock adds nothing")
	current_scene = null
	title.free()
	level.free()
	clock.free()
	for level_path in ["res://levels/rooftop_gym/rooftop_parkour_gym.tscn",
			"res://levels/intro_home/intro_home.tscn"]:
		var state := (load(level_path) as PackedScene).get_state()
		var groups := state.get_node_groups(0)
		_check(ClockScript.LEVEL_GROUP in groups, "%s counts world time" % level_path.get_file())
	await process_frame


func _test_pause_stops_time() -> void:
	var clock := _new_clock("pause.json")
	root.add_child(clock)
	var level := Node3D.new()
	level.add_to_group(ClockScript.LEVEL_GROUP)
	root.add_child(level)
	current_scene = level
	await process_frame
	paused = true
	var before: float = clock.world_minutes
	for _frame in 10:
		await process_frame
	_check(is_equal_approx(clock.world_minutes, before), "Pausing the game stops the count")
	paused = false
	for _frame in 3:
		await process_frame
	_check(clock.world_minutes > before, "Unpausing lets time pass again")
	current_scene = null
	level.free()
	clock.free()


func _test_guest_never_saves() -> void:
	var clock := _new_clock("guest.json")
	root.add_child(clock)
	clock.advance_minutes(100.0)
	clock.save()
	var original := FileAccess.get_file_as_string(clock.save_path)
	clock._following_host = true
	clock.world_minutes = 99999.0
	_check(not clock.save() and FileAccess.get_file_as_string(clock.save_path) == original,
		"While following a host, the clock never writes its save")
	clock._process(0.0)
	_check(not clock._following_host and is_equal_approx(clock.world_minutes, 1150.0),
		"When the visit ends, the clock goes back to its own saved count")
	clock.free()


func _reset_dir() -> void:
	var dir := DirAccess.open("user://")
	if dir != null and dir.dir_exists("test_world_clock"):
		for file in DirAccess.get_files_at(TEST_DIR):
			DirAccess.remove_absolute(TEST_DIR.path_join(file))
		DirAccess.remove_absolute(TEST_DIR)
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
