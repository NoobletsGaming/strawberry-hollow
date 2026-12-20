extends "res://tests/sandboxed_test.gd"

## Two-region world streaming fixture. Run with:
## godot --headless --path . --script res://tests/run_all.gd -- --only tests/test_world_chunk_streaming.gd
## Add -- --eager to run the same route and collision checks as an eager control.

const FIXTURE := "res://tests/fixtures/chunk_streaming/world_fixture.tscn"
const INDEX := "res://tests/fixtures/chunk_streaming/index.json"
const FAILURE := "res://tests/fixtures/chunk_streaming/chunks/failure_control.tscn"
const MISSING := "res://tests/fixtures/chunk_streaming/chunks/missing_control.tscn"
const STREAMER_SCRIPT := "res://features/world_streaming/world_chunk_streamer.gd"
const CONTROLLED_STREAMER_SCRIPT := "res://tests/fixtures/chunk_streaming/controlled_streamer.gd"
const CELL_SIZE := 64.0
const TEST_LOAD_DISTANCE := 46.0
const TEST_UNLOAD_DISTANCE := 54.0
const REQUEST_DELAY_FRAMES := 36

var _passed := 0
var _failed := 0
var _peak_chunks := 0
var _save_path := "user://chunk_stream_fixture_%s.cfg" % OS.get_process_id()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fixture := await _instantiate_fixture()
	_check(fixture != null, "isolated fixture scene loads")
	if fixture == null:
		quit(1)
		return
	_check_fixture_contents(fixture)
	_check_cell_mapping()
	await _exercise_factory_source(fixture)

	if _has_user_arg("--eager"):
		await _run_eager_control(fixture)
	else:
		fixture = await _run_streaming(fixture)

	_remove_save_file()
	print("WORLD_CHUNK_STREAMING %s: %d passed, %d failed, peak_live_chunks=%d" % [
		"PASS" if _failed == 0 else "FAIL", _passed, _failed, _peak_chunks])
	if is_instance_valid(fixture):
		fixture.queue_free()
	await _ticks(2)
	quit(0 if _failed == 0 else 1)


func _instantiate_fixture() -> Node3D:
	var fixture_scene := load(FIXTURE) as PackedScene
	if fixture_scene == null:
		return null
	var fixture := fixture_scene.instantiate() as Node3D
	if fixture != null:
		root.add_child(fixture)
		await physics_frame
	return fixture


func _check_fixture_contents(fixture: Node3D) -> void:
	var runner := fixture.get_node_or_null("Player")
	var terrain := fixture.get_node_or_null("FixtureTerrain")
	_check(runner is ChibiPlayer and terrain is Terrain3D,
		"fixture has the playable runner and one continuous Terrain3D scene")
	if terrain is Terrain3D:
		var active_regions: Array = terrain.data.get_regions_active()
		_check(active_regions.size() == 2,
			"terrain residency is two active regions, separate from gameplay scene count")
		print("TERRAIN_RESIDENCY active_regions=%d" % active_regions.size())
	_check(FileAccess.file_exists("res://tests/fixtures/chunk_streaming/terrain_data/terrain3d-01_00.res")
		and FileAccess.file_exists("res://tests/fixtures/chunk_streaming/terrain_data/terrain3d_00_00.res"),
		"fixture keeps its two adjacent terrain-region files resident independently of gameplay chunks")
	var paths := _fixture_paths()
	var west_path: String = paths[Vector2i(-1, 0)]
	var east_path: String = paths[Vector2i(0, 0)]
	_check(FileAccess.file_exists(west_path) and FileAccess.file_exists(east_path),
		"the index resolves separate gameplay entry scenes without loading them eagerly")
	var west_text := FileAccess.get_file_as_string(west_path)
	var east_text := FileAccess.get_file_as_string(east_path)
	_check(west_text.contains("stable-stone-02") and west_text.contains("stable-west-seedling-01")
		and east_text.contains("stable-east-seedling-01"),
		"the two scene entries author stable tombstone and time-based object IDs")


func _check_cell_mapping() -> void:
	var script := load(STREAMER_SCRIPT)
	if script == null:
		_check(false, "WorldChunkStreamer script is available")
		return
	var probe = script.new()
	_check(probe.cell_for_position(Vector3(-0.001, 0, 0)) == Vector2i(-1, 0)
		and probe.cell_for_position(Vector3(0, 0, 0)) == Vector2i(0, 0)
		and probe.cell_for_position(Vector3(-64, 0, -64)) == Vector2i(-1, -1)
		and probe.cell_for_position(Vector3(64, 0, -64)) == Vector2i(1, -1),
		"cell mapping floors negative coordinates and assigns exact boundaries consistently")
	probe.free()


func _exercise_factory_source(fixture: Node3D) -> void:
	var script := load(STREAMER_SCRIPT)
	if script == null:
		_check(false, "in-memory source uses the production WorldChunkStreamer script")
		return
	var chunk_root := _new_chunk_root(fixture, "FactoryRoot")
	var build_frames: Array[int] = []
	var build_cells: Array[Vector2i] = []
	var factory := func(cell: Vector2i) -> Node3D:
		build_frames.append(Engine.get_process_frames())
		build_cells.append(cell)
		var chunk := Node3D.new()
		chunk.name = "FactoryChunk_%d_%d" % [cell.x, cell.y]
		return chunk
	var streamer = script.new()
	streamer.load_distance = 40.0
	streamer.unload_distance = 56.0
	fixture.add_child(streamer)
	var cells: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(0, 0)]
	streamer.configure_factory(chunk_root, cells, factory, CELL_SIZE)
	streamer.update_interest(Vector3(0.0, 3.0, 32.0))
	var west_ready := await _wait_ready(streamer, Vector2i(-1, 0), 120, chunk_root)
	var east_ready := await _wait_ready(streamer, Vector2i(0, 0), 120, chunk_root)
	var west_chunk: Node3D = streamer.get_chunk(Vector2i(-1, 0))
	var east_chunk: Node3D = streamer.get_chunk(Vector2i(0, 0))
	_check(west_ready and east_ready and west_chunk != null and east_chunk != null,
		"factory cells attach and publish after the normal physics readiness gate")
	_check(west_chunk != null and west_chunk.position == Vector3(-CELL_SIZE, 0.0, 0.0)
		and east_chunk != null and east_chunk.position == Vector3.ZERO,
		"factory chunks use the same signed-cell origin positioning as scene chunks")
	_check(build_cells.size() == 2 and build_cells.has(Vector2i(-1, 0)) and build_cells.has(Vector2i(0, 0))
		and build_frames.size() == 2 and build_frames[0] != build_frames[1],
		"factory construction is bounded to one cell per process frame")
	_check(chunk_root.get_child_count() == 2 and streamer.interested_cells(Vector3(0.0, 0.0, 32.0)).size() == 2,
		"factory cells share the same interest and transient residency view")
	streamer.update_interest(Vector3(512.0, 0.0, 512.0))
	await _ticks(8)
	_check(chunk_root.get_child_count() == 0,
		"factory chunks retire when streaming interest leaves their cells")
	streamer.queue_free()
	chunk_root.queue_free()
	await process_frame


func _run_streaming(fixture: Node3D) -> Node3D:
	await _run_boundary_cases(fixture)
	await _exercise_interest_reversal(fixture)
	await _exercise_cell_leases(fixture)
	await _exercise_real_request_drain(fixture)
	await _exercise_terminal_failures(fixture)
	await _exercise_transient_recovery_and_retry(fixture)
	return await _exercise_persistence_reopen(fixture)


func _run_boundary_cases(fixture: Node3D) -> void:
	var runner := fixture.get_node("Player") as ChibiPlayer
	var cases := [
		{"source": Vector2i(-1, 0), "target": Vector2i(0, 0), "action": &"move_right", "strength": 0.55, "label": "west-to-east walk"},
		{"source": Vector2i(0, 0), "target": Vector2i(-1, 0), "action": &"move_left", "strength": 0.55, "label": "east-to-west walk"},
		{"source": Vector2i(-1, 0), "target": Vector2i(0, 0), "action": &"move_right", "strength": 1.0, "label": "west-to-east fastest input"},
		{"source": Vector2i(0, 0), "target": Vector2i(-1, 0), "action": &"move_left", "strength": 1.0, "label": "east-to-west fastest input"},
	]
	for index in range(cases.size()):
		await _run_streamed_crossing(fixture, runner, cases[index], index == 0)


func _run_streamed_crossing(fixture: Node3D, runner: ChibiPlayer, case: Dictionary, capture: bool) -> void:
	var root_node := _new_chunk_root(fixture, "CrossingRoot_%d" % _passed)
	var streamer = _new_controlled_streamer(fixture, root_node, _fixture_paths())
	var source: Vector2i = case["source"]
	var target: Vector2i = case["target"]
	var target_path: String = _fixture_paths()[target]
	streamer.set_path_delay(target_path, REQUEST_DELAY_FRAMES)
	var counts: Dictionary = {}
	streamer.chunk_activated.connect(_record_activation.bind(counts))
	var start := _route_start_position(source, target)
	_prepare_runner(runner, start)
	streamer.update_interest(runner.chibi.global_position)
	var source_ready := await _wait_ready(streamer, source, 240, root_node)
	_check(source_ready and streamer.get_chunk(source) != null,
		"%s starts with its source gameplay scene physics-ready" % case["label"])
	_check(not streamer.is_chunk_ready(target) and root_node.get_child_count() == 1,
		"%s begins with only its source gameplay scene attached" % case["label"])
	var initial_probe := _probe_chunk_owned_collision(streamer.get_chunk(target), _boundary_probe(target))
	_check(not initial_probe,
		"%s distinguishes the resident terrain from missing destination-chunk collision" % case["label"])

	var route := await _drive_crossing(runner, streamer, root_node, source, target,
		StringName(case["action"]), float(case["strength"]), String(case["label"]))
	if not route.get("crossed_ready", false) or not route.get("kept_floor", false):
		print("STREAMED_ROUTE_DEBUG %s %s" % [case["label"], JSON.stringify(route)])
	_check(route.get("moved_before_ready", false),
		"%s movement begins before the destination finishes loading" % case["label"])
	_check(route.get("movement_continued_during_request", false),
		"%s keeps moving while the delayed request is in flight" % case["label"])
	_check(route.get("destination_collision_before_boundary", false),
		"%s probes the destination chunk's own collision before the boundary" % case["label"])
	_check(route.get("crossed_ready", false) and route.get("kept_floor", false),
		"%s crosses with destination collision ready and no floor gap" % case["label"])
	var readiness_margin_m := absf(float(route.get("ready_x", 0.0)))
	if float(case["strength"]) >= 1.0:
		print("STREAMED_FAST_CROSSING %s request_x=%.2f ready_x=%.2f readiness_margin_m=%.2f request_to_collision_frames=%d" % [
			case["label"], float(route.get("request_x", 0.0)), float(route.get("ready_x", 0.0)),
			readiness_margin_m, int(route.get("ready_frame", -1)) - int(route.get("request_frame", -1))])
		_check(readiness_margin_m > 0.5
			and int(route.get("ready_frame", -1)) > int(route.get("request_frame", -1)),
			"%s logs a positive collision-ready margin from the delayed request" % case["label"])
	_check(int(streamer.request_count(target_path)) == 1
		and int(streamer.status_poll_count(target_path)) >= REQUEST_DELAY_FRAMES,
		"%s exercises one deterministic delayed request" % case["label"])
	_check(root_node.get_child_count() <= 2,
		"%s keeps gameplay scene residency within the two-cell budget" % case["label"])
	if capture:
		await _capture_boundary()

	streamer.update_interest(Vector3(512.0, 0.0, 512.0))
	await _ticks(8)
	_check(root_node.get_child_count() == 0,
		"%s retires both transient gameplay scenes after interest leaves" % case["label"])
	_sample_peak(root_node)
	_check(int(counts.get(source, 0)) == 1 and int(counts.get(target, 0)) == 1,
		"%s publishes each cell once without duplicate registration" % case["label"])
	streamer.queue_free()
	root_node.queue_free()
	await process_frame


func _run_eager_control(fixture: Node3D) -> void:
	var chunk_root := fixture.get_node("ChunkRoot") as Node3D
	var paths := _fixture_paths()
	var eager_cells: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(0, 0)]
	for cell in eager_cells:
		var packed := load(paths[cell]) as PackedScene
		if packed == null:
			_check(false, "eager control loads the same indexed chunk scene")
			continue
		var chunk := packed.instantiate() as Node3D
		chunk.position = Vector3(float(cell.x) * CELL_SIZE, 0.0, float(cell.y) * CELL_SIZE)
		chunk_root.add_child(chunk)
	await _ticks(2)
	_check(chunk_root.get_child_count() == 2,
		"eager control attaches the same two gameplay scenes before movement")
	var west_chunk := _find_chunk_for_cell(chunk_root, Vector2i(-1, 0))
	var east_chunk := _find_chunk_for_cell(chunk_root, Vector2i(0, 0))
	_check(_probe_chunk_owned_collision(west_chunk, Vector3(-32.0, 8.0, 32.0))
		and _probe_chunk_owned_collision(east_chunk, Vector3(32.0, 8.0, 32.0)),
		"eager control has queryable chunk-owned collision on both cells")
	var runner := fixture.get_node("Player") as ChibiPlayer
	var cases := [
		{"source": Vector2i(-1, 0), "target": Vector2i(0, 0), "action": &"move_right", "strength": 0.55, "label": "west-to-east walk"},
		{"source": Vector2i(0, 0), "target": Vector2i(-1, 0), "action": &"move_left", "strength": 0.55, "label": "east-to-west walk"},
		{"source": Vector2i(-1, 0), "target": Vector2i(0, 0), "action": &"move_right", "strength": 1.0, "label": "west-to-east fastest input"},
		{"source": Vector2i(0, 0), "target": Vector2i(-1, 0), "action": &"move_left", "strength": 1.0, "label": "east-to-west fastest input"},
	]
	for index in range(cases.size()):
		var case: Dictionary = cases[index]
		var source: Vector2i = case["source"]
		var target: Vector2i = case["target"]
		_prepare_runner(runner, _route_start_position(source, target))
		await _ticks(8)
		var source_chunk := _find_chunk_for_cell(chunk_root, source)
		var target_chunk := _find_chunk_for_cell(chunk_root, target)
		_check(source_chunk != null and target_chunk != null,
			"eager %s uses the same source and destination scenes" % case["label"])
		_check(_probe_chunk_owned_collision(target_chunk, _boundary_probe(target)),
			"eager %s has destination-owned boundary collision before movement" % case["label"])
		var route := await _drive_crossing(runner, null, chunk_root, source, target,
			StringName(case["action"]), float(case["strength"]), "eager " + String(case["label"]))
		if not route.get("destination_collision_before_boundary", false) \
			or not route.get("crossed_ready", false) or not route.get("kept_floor", false):
			print("EAGER_ROUTE_DEBUG %s %s" % [case["label"], JSON.stringify(route)])
		_check(route.get("destination_collision_before_boundary", false)
			and route.get("crossed_ready", false) and route.get("kept_floor", false),
			"eager %s keeps the matched route and collision checks" % case["label"])
		if index == 0:
			await _capture_boundary()
	_sample_peak(chunk_root)
	_check(chunk_root.get_child_count() == 2,
		"eager control keeps the same bounded two-scene residency throughout its routes")
	for chunk in chunk_root.get_children():
		chunk.queue_free()
	await _ticks(2)


func _drive_crossing(runner: ChibiPlayer, streamer, chunk_root: Node3D,
		source: Vector2i, target: Vector2i, action: StringName, strength: float,
		label: String) -> Dictionary:
	var eastbound := target.x > source.x
	var boundary_x := 0.0
	var target_x := 5.0 if eastbound else -5.0
	var target_probe := Vector3(0.25 if eastbound else -0.25, 8.0, 32.0)
	var target_chunk: Node3D = _find_chunk_for_cell(chunk_root, target) if streamer == null else null
	var collision_before_boundary := streamer == null \
		and _probe_chunk_owned_collision(target_chunk, _boundary_probe(target))
	var first_motion_frame := -1
	var request_frame := -1
	var ready_frame := -1
	var request_x := runner.chibi.global_position.x
	var start_x := runner.chibi.global_position.x
	var ready_x := 0.0
	var crossed_ready := false
	var kept_floor := true
	var airborne_frames := 0
	var movement_continued_during_request := false
	var crossed := false
	var arrived := false
	var started_grounded := await _wait_for_grounded(runner, 120)
	_check(started_grounded, "%s begins on its source chunk collision" % label)
	if not started_grounded:
		return {"kept_floor": false, "crossed_ready": false}
	Input.action_press(action, strength)
	for frame in range(900):
		await physics_frame
		if streamer != null:
			streamer.update_interest(runner.chibi.global_position)
			var target_path: String = _fixture_paths()[target]
			if request_frame < 0 and int(streamer.request_count(target_path)) > 0:
				request_frame = frame
				request_x = runner.chibi.global_position.x
			var before_boundary := runner.chibi.global_position.x < boundary_x if eastbound \
				else runner.chibi.global_position.x > boundary_x
			if not collision_before_boundary and before_boundary and streamer.is_chunk_ready(target):
				target_chunk = streamer.get_chunk(target)
				if target_chunk != null:
					collision_before_boundary = _probe_chunk_owned_collision(target_chunk, target_probe)
					if collision_before_boundary:
						ready_frame = frame
						ready_x = runner.chibi.global_position.x
						crossed_ready = true
			if request_frame >= 0 and not crossed and absf(runner.chibi.global_position.x - request_x) > 0.25:
				movement_continued_during_request = true
		if streamer == null:
			target_chunk = _find_chunk_for_cell(chunk_root, target)
			var eager_before_boundary := runner.chibi.global_position.x < boundary_x if eastbound \
				else runner.chibi.global_position.x > boundary_x
			if not collision_before_boundary and eager_before_boundary and target_chunk != null:
				collision_before_boundary = _probe_chunk_owned_collision(target_chunk, target_probe)
				crossed_ready = collision_before_boundary
		var has_crossed := runner.chibi.global_position.x >= boundary_x + 0.5 if eastbound \
			else runner.chibi.global_position.x <= boundary_x - 0.5
		if has_crossed:
			crossed = true
			crossed_ready = crossed_ready or (streamer != null and streamer.is_chunk_ready(target)
				and _probe_chunk_owned_collision(streamer.get_chunk(target), target_probe))
			if streamer == null:
				crossed_ready = _probe_chunk_owned_collision(target_chunk, target_probe)
		if first_motion_frame < 0 and absf(runner.chibi.global_position.x - start_x) > 0.25:
			first_motion_frame = frame
		# A single contact classification can flicker on a flush box seam.
		# Actual loss of the floor lowers Chibi or lasts several physics ticks.
		airborne_frames = 0 if runner.chibi.is_on_floor() else airborne_frames + 1
		if airborne_frames > 2 or runner.chibi.global_position.y < 3.97:
			kept_floor = false
			break
		if crossed and runner.chibi.is_on_floor() and ((eastbound and runner.chibi.global_position.x >= target_x) \
			or (not eastbound and runner.chibi.global_position.x <= target_x)):
			arrived = true
			if streamer == null:
				crossed_ready = _probe_chunk_owned_collision(target_chunk, target_probe)
			else:
				crossed_ready = streamer.is_chunk_ready(target) \
					and _probe_chunk_owned_collision(streamer.get_chunk(target), target_probe)
			break
	Input.action_release(action)
	if streamer != null and request_frame >= 0 and ready_frame >= 0:
		movement_continued_during_request = movement_continued_during_request \
			or absf(ready_x - request_x) > 0.25
	return {
		"moved_before_ready": first_motion_frame >= 0 and (ready_frame < 0 or first_motion_frame < ready_frame),
		"movement_continued_during_request": movement_continued_during_request,
		"destination_collision_before_boundary": collision_before_boundary,
		"crossed_ready": arrived and crossed_ready,
		"kept_floor": kept_floor,
		"request_x": request_x,
		"ready_x": ready_x,
		"request_frame": request_frame,
		"ready_frame": ready_frame,
		"final_x": runner.chibi.global_position.x,
		"final_y": runner.chibi.global_position.y,
		"on_floor": runner.chibi.is_on_floor(),
	}


func _exercise_interest_reversal(fixture: Node3D) -> void:
	var paths := _fixture_paths()
	var east_path: String = paths[Vector2i(0, 0)]
	var short_root := _new_chunk_root(fixture, "ShortReversalRoot")
	var short_streamer = _new_controlled_streamer(fixture, short_root, paths)
	short_streamer.load_distance = TEST_LOAD_DISTANCE
	short_streamer.unload_distance = TEST_UNLOAD_DISTANCE
	short_streamer.set_path_delay(east_path, 36)
	var short_counts: Dictionary = {}
	short_streamer.chunk_activated.connect(_record_activation.bind(short_counts))
	short_streamer.update_interest(Vector3(-32.0, 0.0, 32.0))
	var source_ready := await _wait_ready(short_streamer, Vector2i(-1, 0), 240, short_root)
	short_streamer.update_interest(Vector3(-14.0, 0.0, 32.0))
	var request_started := await _wait_for_request(short_streamer, east_path, 60)
	short_streamer.update_interest(Vector3(-18.0, 0.0, 32.0))
	var survived_reversal := await _wait_ready(short_streamer, Vector2i(0, 0), 240, short_root)
	_check(source_ready and request_started and survived_reversal
		and short_root.get_child_count() == 2,
		"a short interest reversal inside the unload radius preserves the in-flight destination")
	_check(int(short_streamer.request_count(east_path)) == 1
		and int(short_counts.get(Vector2i(0, 0), 0)) == 1,
		"short reversal completes one request and publishes one destination instance")
	short_streamer.update_interest(Vector3(-128.0, 0.0, 128.0))
	await _ticks(8)
	_check(short_root.get_child_count() == 0,
		"short-reversal chunks retire after interest later leaves their retention radius")
	short_streamer.queue_free()
	short_root.queue_free()
	await process_frame

	var late_root := _new_chunk_root(fixture, "LateCompletionRoot")
	var late_streamer = _new_controlled_streamer(fixture, late_root, paths)
	late_streamer.load_distance = TEST_LOAD_DISTANCE
	late_streamer.unload_distance = TEST_UNLOAD_DISTANCE
	late_streamer.set_path_delay(east_path, 72)
	var late_counts: Dictionary = {}
	late_streamer.chunk_activated.connect(_record_activation.bind(late_counts))
	late_streamer.update_interest(Vector3(-32.0, 0.0, 32.0))
	var late_source_ready := await _wait_ready(late_streamer, Vector2i(-1, 0), 240, late_root)
	late_streamer.update_interest(Vector3(-14.0, 0.0, 32.0))
	var late_request_started := await _wait_for_request(late_streamer, east_path, 60)
	late_streamer.update_interest(Vector3(-128.0, 0.0, 128.0))
	await _ticks(100)
	_check(late_source_ready and late_request_started and int(late_streamer.take_count(east_path)) == 1,
		"the stale background request completes and is collected after far reversal")
	_check(late_root.get_child_count() == 0
		and not late_streamer.is_chunk_ready(Vector2i(0, 0))
		and int(late_counts.get(Vector2i(0, 0), 0)) == 0,
		"a late completion outside retention is discarded without attachment or activation")
	late_streamer.queue_free()
	late_root.queue_free()
	await process_frame


func _exercise_cell_leases(fixture: Node3D) -> void:
	var paths := _fixture_paths()
	var chunk_root := _new_chunk_root(fixture, "LeaseRoot")
	var streamer = _new_controlled_streamer(fixture, chunk_root, paths)
	streamer.update_interest(Vector3(512.0, 0.0, 512.0))
	streamer.retain_cell(Vector2i(-1, 0))
	streamer.retain_cell(Vector2i(-1, 0))
	var first_ready := await _wait_ready(streamer, Vector2i(-1, 0), 240, chunk_root)
	streamer.release_cell(Vector2i(-1, 0))
	await _ticks(4)
	_check(first_ready and chunk_root.get_child_count() == 1,
		"two retained leases keep a chunk alive after one release")
	streamer.release_cell(Vector2i(-1, 0))
	await _ticks(4)
	_check(chunk_root.get_child_count() == 0,
		"releasing the final lease retires a chunk outside runner and peer interest")
	streamer.queue_free()
	chunk_root.queue_free()
	await process_frame


func _exercise_terminal_failures(fixture: Node3D) -> void:
	await _exercise_terminal_failure_case(fixture, MISSING, "missing scene", true)
	await _exercise_terminal_failure_case(fixture, FAILURE, "invalid scene root", true)


func _exercise_terminal_failure_case(fixture: Node3D, failure_path: String, label: String,
		confirmed_unavailable: bool) -> void:
	var root_node := _new_chunk_root(fixture, "FailureRoot_%d" % _passed)
	var paths := {Vector2i(0, 0): _fixture_paths()[Vector2i(0, 0)], Vector2i(1, 0): failure_path}
	var streamer = _new_controlled_streamer(fixture, root_node, paths)
	var failures: Array[Vector2i] = []
	streamer.chunk_failed.connect(_record_failure.bind(failures))
	streamer.update_interest(Vector3(32.0, 0.0, 32.0))
	var safe_ready := await _wait_ready(streamer, Vector2i(0, 0), 240, root_node)
	streamer.update_interest(Vector3(68.0, 0.0, 32.0))
	var terminal := await _wait_failure(streamer, Vector2i(1, 0), 300)
	_check(safe_ready and terminal and streamer.is_chunk_ready(Vector2i(0, 0))
		and root_node.get_child_count() == 1,
		"terminal %s leaves the already-safe route active" % label)
	_check(streamer.has_chunk_failed(Vector2i(1, 0))
		and streamer.is_chunk_unavailable(Vector2i(1, 0)) == confirmed_unavailable,
		"terminal %s is classified as confirmed unavailable" % label)
	var failed_path_attempts := int(streamer.request_count(failure_path))
	streamer.retry_failed_cell(Vector2i(1, 0))
	streamer.retry_failed_cell(Vector2i(1, 0))
	await _ticks(8)
	_check(int(streamer.request_count(failure_path)) == failed_path_attempts
		and failures.count(Vector2i(1, 0)) == 1,
		"explicit retry does not loop on a confirmed missing or invalid asset")
	streamer.queue_free()
	root_node.queue_free()
	await process_frame


func _exercise_transient_recovery_and_retry(fixture: Node3D) -> void:
	var paths := _fixture_paths()
	var transient_path: String = paths[Vector2i(-1, 0)]
	var transient_paths := paths.duplicate()
	transient_paths[Vector2i(1, 0)] = transient_path
	var recovery_root := _new_chunk_root(fixture, "TransientRecoveryRoot")
	var recovery_streamer = _new_controlled_streamer(fixture, recovery_root, transient_paths)
	recovery_streamer.set_failures_before_success(transient_path, 1)
	var recovery_failures: Array[Vector2i] = []
	var recovery_counts: Dictionary = {}
	recovery_streamer.chunk_failed.connect(_record_failure.bind(recovery_failures))
	recovery_streamer.chunk_activated.connect(_record_activation.bind(recovery_counts))
	recovery_streamer.update_interest(Vector3(32.0, 0.0, 32.0))
	var source_ready := await _wait_ready(recovery_streamer, Vector2i(0, 0), 240, recovery_root)
	var safe_route = recovery_streamer.get_chunk(Vector2i(0, 0))
	recovery_streamer.update_interest(Vector3(68.0, 0.0, 32.0))
	var recovered := await _wait_for_retry_outcome(recovery_streamer, Vector2i(1, 0), true)
	_check(source_ready and recovered and is_instance_valid(safe_route)
		and recovery_streamer.is_chunk_ready(Vector2i(0, 0)),
		"a transient scene request recovers automatically while interest remains")
	_check(int(recovery_streamer.request_count(transient_path)) == 2
		and recovery_failures.is_empty()
		and int(recovery_counts.get(Vector2i(1, 0), 0)) == 1,
		"quiet transient recovery retries once and activates once without a terminal failure signal")
	recovery_streamer.queue_free()
	recovery_root.queue_free()
	await process_frame

	var retry_root := _new_chunk_root(fixture, "TransientExplicitRetryRoot")
	var retry_streamer = _new_controlled_streamer(fixture, retry_root, transient_paths)
	retry_streamer.set_failures_before_success(transient_path, 3)
	var retry_failures: Array[Vector2i] = []
	retry_streamer.chunk_failed.connect(_record_failure.bind(retry_failures))
	retry_streamer.update_interest(Vector3(32.0, 0.0, 32.0))
	var retry_source_ready := await _wait_ready(retry_streamer, Vector2i(0, 0), 240, retry_root)
	retry_streamer.update_interest(Vector3(68.0, 0.0, 32.0))
	var terminal := await _wait_for_retry_outcome(retry_streamer, Vector2i(1, 0), false)
	_check(retry_source_ready and terminal and retry_streamer.has_chunk_failed(Vector2i(1, 0))
		and not retry_streamer.is_chunk_unavailable(Vector2i(1, 0))
		and retry_streamer.is_chunk_ready(Vector2i(0, 0)),
		"an exhausted transient failure is terminal but does not mark the asset unavailable")
	_check(retry_failures.count(Vector2i(1, 0)) == 1,
		"an exhausted transient request emits one terminal failure after its bounded retry")
	retry_streamer.set_failures_before_success(transient_path, 0)
	var attempts_before_retry := int(retry_streamer.request_count(transient_path))
	retry_streamer.retry_failed_cell(Vector2i(1, 0))
	retry_streamer.retry_failed_cell(Vector2i(1, 0))
	var explicit_attempts_coalesced := int(retry_streamer.request_count(transient_path)) == attempts_before_retry + 1
	var explicit_recovered := await _wait_ready(retry_streamer, Vector2i(1, 0), 300, retry_root)
	_check(explicit_attempts_coalesced and explicit_recovered
		and retry_root.get_child_count() == 2,
		"two explicit retry calls coalesce into one fresh request and recover")
	retry_streamer.queue_free()
	retry_root.queue_free()
	await process_frame


func _exercise_real_request_drain(fixture: Node3D) -> void:
	var root_node := _new_chunk_root(fixture, "RealDrainRoot")
	var shared_path := FAILURE
	var script := load(CONTROLLED_STREAMER_SCRIPT)
	var streamer = script.new()
	streamer.load_distance = 1000.0
	streamer.unload_distance = 1200.0
	streamer.configure(root_node, {
		Vector2i(-1, 0): shared_path,
		Vector2i(0, 0): shared_path,
	}, CELL_SIZE)
	fixture.add_child(streamer)
	streamer.update_interest(Vector3(0.0, 0.0, 32.0))
	var began_real_request := int(streamer.request_count(shared_path)) > 0
	var status_before_exit := ResourceLoader.load_threaded_get_status(shared_path)
	var real_request_pending := status_before_exit in [
		ResourceLoader.THREAD_LOAD_IN_PROGRESS,
		ResourceLoader.THREAD_LOAD_LOADED,
	]
	# Exit in the same turn while both cells share one real ResourceLoader path.
	# The request drain must collect its token without attaching either view.
	streamer.free()
	var request_drained := false
	for _frame in range(180):
		if ResourceLoader.load_threaded_get_status(shared_path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			request_drained = true
			break
		await process_frame
	_check(root_node.get_child_count() == 0,
		"exiting with same-path real requests drains them without a late scene attachment")
	_check(began_real_request and request_drained,
		"the same-path exit drain leaves no outstanding ResourceLoader status token")
	_check(real_request_pending,
		"the shared-path drain starts from a real in-progress or completed loader request")
	root_node.queue_free()
	await process_frame


func _exercise_persistence_reopen(fixture: Node3D) -> Node3D:
	var paths := _fixture_paths()
	var chunk_root := fixture.get_node("ChunkRoot") as Node3D
	var script := load(STREAMER_SCRIPT)
	var streamer = script.new()
	streamer.load_distance = TEST_LOAD_DISTANCE
	streamer.unload_distance = TEST_UNLOAD_DISTANCE
	streamer.configure(chunk_root, paths, CELL_SIZE)
	fixture.add_child(streamer)
	var activations: Dictionary = {}
	streamer.chunk_activated.connect(_record_activation.bind(activations))
	streamer.update_interest(Vector3(-32.0, 0.0, 32.0))
	var initial_ready := await _wait_ready(streamer, Vector2i(-1, 0), 240, chunk_root)
	var initial_chunk = streamer.get_chunk(Vector2i(-1, 0))
	_check(initial_ready and initial_chunk != null and chunk_root.get_child_count() == 1,
		"persistence round-trip starts with the west gameplay chunk loaded")
	_check(_save_fixture_state(), "fixture edit, tombstone, and world clock save while the chunk is loaded")
	var saved_state_loaded := _apply_saved_state(initial_chunk)
	_check(saved_state_loaded,
		"the loaded view applies a stable placement, stable tombstone, and saved clock")
	_check(_find_object_by_id(initial_chunk, "stable-lantern-01") != null
		and _find_object_by_id(initial_chunk, "stable-stone-02") == null
		and _object_age(initial_chunk, "stable-west-seedling-01") == 20,
		"saved west records resolve to actual stable nodes, remove the authored ID, and derive time")

	streamer.update_interest(Vector3(32.0, 0.0, 32.0))
	var east_ready := await _wait_ready(streamer, Vector2i(0, 0), 240, chunk_root)
	var east_chunk = streamer.get_chunk(Vector2i(0, 0))
	_check(east_ready and _apply_saved_state(east_chunk)
		and _object_age(east_chunk, "stable-east-seedling-01") == 20,
		"the shared saved world clock derives the east chunk's time-based object too")
	streamer.update_interest(Vector3(512.0, 0.0, 512.0))
	await _ticks(8)
	_check(chunk_root.get_child_count() == 0,
		"saving and applying records does not keep transient chunk nodes alive")
	var after_unload := ConfigFile.new()
	_check(after_unload.load(_save_path) == OK
		and after_unload.get_value("world", "tick", 0) == 100,
		"the disk save remains available after both chunk views retire")

	streamer.update_interest(Vector3(-32.0, 0.0, 32.0))
	var reopened_ready := await _wait_ready(streamer, Vector2i(-1, 0), 240, chunk_root)
	var reopened_chunk = streamer.get_chunk(Vector2i(-1, 0))
	var reopened_applied := reopened_ready and _apply_saved_state(reopened_chunk)
	_check(reopened_applied and _count_object_id(reopened_chunk, "stable-lantern-01") == 1
		and _find_object_by_id(reopened_chunk, "stable-stone-02") == null
		and int(activations.get(Vector2i(-1, 0), 0)) == 2
		and chunk_root.get_child_count() == 1,
		"chunk reentry restores one stable edit, suppresses the tombstoned ID, and registers once")
	_check(_object_age(reopened_chunk, "stable-west-seedling-01") == 20,
		"chunk reentry derives the same time-based state from the saved clock")
	streamer.queue_free()
	await _ticks(2)
	fixture.queue_free()
	await _ticks(2)
	var new_fixture := await _instantiate_fixture()
	_check(new_fixture != null, "the fixture can be recreated from its original scene")
	if new_fixture == null:
		return fixture
	var fresh_root := new_fixture.get_node("ChunkRoot") as Node3D
	var fresh_streamer = script.new()
	fresh_streamer.load_distance = TEST_LOAD_DISTANCE
	fresh_streamer.unload_distance = TEST_UNLOAD_DISTANCE
	fresh_streamer.configure(fresh_root, paths, CELL_SIZE)
	new_fixture.add_child(fresh_streamer)
	var fresh_activations: Dictionary = {}
	fresh_streamer.chunk_activated.connect(_record_activation.bind(fresh_activations))
	fresh_streamer.update_interest(Vector3(-32.0, 0.0, 32.0))
	var fresh_ready := await _wait_ready(fresh_streamer, Vector2i(-1, 0), 240, fresh_root)
	var fresh_chunk = fresh_streamer.get_chunk(Vector2i(-1, 0))
	var fresh_applied := fresh_ready and _apply_saved_state(fresh_chunk)
	_check(fresh_applied and _count_object_id(fresh_chunk, "stable-lantern-01") == 1
		and _find_object_by_id(fresh_chunk, "stable-stone-02") == null
		and _object_age(fresh_chunk, "stable-west-seedling-01") == 20,
		"recreating the fixture from the same disk save restores the same IDs, tombstone, and age")
	_check(fresh_root.get_child_count() == 1
		and int(fresh_activations.get(Vector2i(-1, 0), 0)) == 1,
		"a fresh fixture registers exactly one west scene from its durable records")
	_sample_peak(fresh_root)
	fresh_streamer.queue_free()
	_remove_save_file()
	return new_fixture


func _save_fixture_state() -> bool:
	var save := ConfigFile.new()
	save.set_value("world", "tick", 100)
	save.set_value("records", "placed/stable-lantern-01", {
		"kind": "lantern", "cell_x": -1, "cell_z": 0, "placed_at": 80,
		"local_position": Vector3(4.0, 0.2, 5.0),
	})
	save.set_value("records", "deleted/stable-stone-02", {
		"cell_x": -1, "cell_z": 0, "deleted_at": 92,
	})
	return save.save(_save_path) == OK


func _apply_saved_state(chunk: Node3D) -> bool:
	if chunk == null or not is_instance_valid(chunk):
		return false
	var save := ConfigFile.new()
	if save.load(_save_path) != OK:
		return false
	var tick := int(save.get_value("world", "tick", 0))
	for child in chunk.get_children():
		var object_id := String(child.get_meta("object_id", ""))
		if object_id.is_empty():
			continue
		var tombstone: Dictionary = save.get_value("records", "deleted/" + object_id, {})
		if not tombstone.is_empty():
			child.free()
			continue
		if child.has_meta("planted_at"):
			child.set_meta("age_ticks", tick - int(child.get_meta("planted_at")))
	var placement: Dictionary = save.get_value("records", "placed/stable-lantern-01", {})
	if not placement.is_empty() and _find_object_by_id(chunk, "stable-lantern-01") == null:
		var lantern := Marker3D.new()
		lantern.name = "SavedLantern"
		lantern.position = placement.get("local_position", Vector3.ZERO)
		lantern.set_meta("object_id", "stable-lantern-01")
		lantern.set_meta("placed_at", int(placement.get("placed_at", 0)))
		lantern.set_meta("age_ticks", tick - int(placement.get("placed_at", tick)))
		chunk.add_child(lantern)
	return _count_object_id(chunk, "stable-lantern-01") == 1 \
		and _find_object_by_id(chunk, "stable-stone-02") == null


func _new_controlled_streamer(fixture: Node3D, chunk_root: Node3D, paths: Dictionary):
	var script := load(CONTROLLED_STREAMER_SCRIPT)
	if script == null:
		_check(false, "deterministic request fixture script is available")
		return null
	var streamer = script.new()
	streamer.load_distance = TEST_LOAD_DISTANCE
	streamer.unload_distance = TEST_UNLOAD_DISTANCE
	streamer.configure(chunk_root, paths, CELL_SIZE)
	fixture.add_child(streamer)
	return streamer


func _new_chunk_root(fixture: Node3D, node_name: String) -> Node3D:
	var chunk_root := Node3D.new()
	chunk_root.name = node_name
	fixture.add_child(chunk_root)
	return chunk_root


func _prepare_runner(runner: ChibiPlayer, position: Vector3) -> void:
	Input.action_release(&"move_left")
	Input.action_release(&"move_right")
	runner.travel_to(Transform3D(Basis.IDENTITY, position + Vector3.UP * 4.15))
	runner.chibi.collision_mask = 2
	# Keep ambient desktop mouse motion out of the scripted direction.
	runner.orient_camera_to(Transform3D.IDENTITY)


func _route_start_position(source: Vector2i, target: Vector2i) -> Vector3:
	var start_x := -18.0 if target.x > source.x else 18.0
	return Vector3(start_x, 0.0, 32.0)


func _wait_for_grounded(runner: ChibiPlayer, max_frames: int) -> bool:
	var stable_frames := 0
	for _frame in range(max_frames):
		await physics_frame
		stable_frames = stable_frames + 1 if runner.chibi.is_on_floor() else 0
		if stable_frames >= 6:
			return true
	return false


func _wait_ready(streamer, cell: Vector2i, max_frames: int, chunk_root: Node) -> bool:
	for _frame in range(max_frames):
		await physics_frame
		_sample_peak(chunk_root)
		if streamer.is_chunk_ready(cell):
			return true
	return false


func _wait_for_request(streamer, path: String, max_frames: int) -> bool:
	for _frame in range(max_frames):
		await process_frame
		if int(streamer.request_count(path)) > 0:
			return true
	return false


func _wait_failure(streamer, cell: Vector2i, max_frames: int) -> bool:
	for _frame in range(max_frames):
		await process_frame
		if streamer.has_chunk_failed(cell):
			return true
	return false


func _wait_for_retry_outcome(streamer: WorldChunkStreamer, cell: Vector2i, ready: bool) -> bool:
	# The retry cooldown uses wall time even during a fixed simulation capture.
	var deadline_msec := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < deadline_msec:
		if streamer.is_chunk_ready(cell) if ready else streamer.has_chunk_failed(cell):
			return true
		await process_frame
	return false


func _fixture_paths() -> Dictionary:
	var index: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
	var chunks: Dictionary = index["gameplay_chunks"]
	return {
		Vector2i(-1, 0): INDEX.get_base_dir().path_join(chunks["-1,0"]),
		Vector2i(0, 0): INDEX.get_base_dir().path_join(chunks["0,0"]),
	}


func _cell_center(cell: Vector2i) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * CELL_SIZE, 0.0, (float(cell.y) + 0.5) * CELL_SIZE)


func _boundary_probe(cell: Vector2i) -> Vector3:
	var probe_x := 0.25 if cell.x >= 0 else -0.25
	return Vector3(probe_x, 8.0, 32.0)


func _find_chunk_for_cell(chunk_root: Node3D, cell: Vector2i) -> Node3D:
	var expected_origin := Vector3(float(cell.x) * CELL_SIZE, 0.0, float(cell.y) * CELL_SIZE)
	for child in chunk_root.get_children():
		if child is Node3D and child.position.is_equal_approx(expected_origin):
			return child
	return null


func _probe_chunk_owned_collision(chunk: Node3D, position: Vector3) -> bool:
	if chunk == null or not is_instance_valid(chunk) or not chunk.is_inside_tree():
		return false
	var query := PhysicsRayQueryParameters3D.create(position, position + Vector3.DOWN * 16.0)
	query.collision_mask = 2
	var hit: Dictionary = chunk.get_world_3d().direct_space_state.intersect_ray(query)
	var collider := hit.get("collider") as Node
	return collider != null and chunk.is_ancestor_of(collider)


func _record_activation(cell: Vector2i, _chunk: Node3D, counts: Dictionary) -> void:
	counts[cell] = int(counts.get(cell, 0)) + 1


func _record_failure(cell: Vector2i, _reason: String, events: Array[Vector2i]) -> void:
	events.append(cell)


func _sample_peak(chunk_root: Node) -> void:
	_peak_chunks = maxi(_peak_chunks, chunk_root.get_child_count())


func _find_object_by_id(root_node: Node, object_id: String) -> Node:
	if root_node == null or not is_instance_valid(root_node):
		return null
	for child in root_node.get_children():
		if String(child.get_meta("object_id", "")) == object_id:
			return child
	return null


func _count_object_id(root_node: Node, object_id: String) -> int:
	if root_node == null or not is_instance_valid(root_node):
		return 0
	var count := 0
	for child in root_node.get_children():
		if String(child.get_meta("object_id", "")) == object_id:
			count += 1
	return count


func _object_age(root_node: Node, object_id: String) -> int:
	var object := _find_object_by_id(root_node, object_id)
	return int(object.get_meta("age_ticks", -1)) if object != null else -1


func _ticks(count: int) -> void:
	for _i in range(count):
		await physics_frame


func _capture_boundary() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture="):
			# Read the viewport from the process loop, outside the render callback.
			await process_frame
			await process_frame
			var image := root.get_texture().get_image()
			_check(image != null and not image.is_empty()
				and image.save_png(argument.trim_prefix("--capture=")) == OK,
				"saved the boundary camera capture")
			return


func _remove_save_file() -> void:
	if FileAccess.file_exists(_save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_save_path))


func _has_user_arg(value: String) -> bool:
	return value in OS.get_cmdline_user_args()


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", label)
	else:
		_failed += 1
		push_error("FAIL: " + label)
