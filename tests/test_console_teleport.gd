extends "res://tests/sandboxed_test.gd"

const HANDLER := preload("res://features/console/teleport_handler.gd")
const STREAMER_SCRIPT := preload("res://features/world_streaming/world_chunk_streamer.gd")
const TERRAIN_FIXTURE := preload("res://tests/fixtures/chunk_streaming/terrain.tscn")
const RUNNER_SCENE := preload("res://features/character/chibi_player.tscn")
const WEST_CHUNK := "res://tests/fixtures/chunk_streaming/chunks/chunk_west.tscn"


class TestStreamingLevel extends Node3D:
	## Test-only copy of the level boundary needed by the teleport handler.
	## The real streamer and terrain fixture remain in the integration coverage.
	var terrain_path: NodePath = NodePath("GroveTerrain")
	var _runner: ChibiPlayer
	var _chunk_streamer: Node
	var _chunk_paths: Dictionary[Vector2i, String] = {}

	func _get_terrain() -> Terrain3D:
		return get_node_or_null(terrain_path) as Terrain3D

	func is_teleport_destination_available(position: Vector3, footprint_radius: float) -> Dictionary:
		if not position.is_finite() or not is_finite(footprint_radius) or footprint_radius < 0.0:
			return {"ok": false, "reason": "The destination coordinates are unavailable."}
		var terrain := _get_terrain()
		if terrain == null or terrain.data == null:
			return {"ok": false, "reason": "The test terrain is unavailable."}
		var region_locations: Array[Vector2i] = terrain.data.get_region_locations()
		var radius := maxf(footprint_radius, 0.0)
		for x_offset in [-radius, 0.0, radius]:
			for z_offset in [-radius, 0.0, radius]:
				var point := Vector3(position.x + float(x_offset), 0.0, position.z + float(z_offset))
				var region: Vector2i = terrain.data.get_region_location(point)
				if not region_locations.has(region):
					return {"ok": false, "reason": "That destination is outside the available test terrain."}
		return {"ok": true, "reason": ""}

	func begin_teleport_destination(position: Vector3, footprint_radius: float) -> Dictionary:
		if not position.is_finite() or not is_finite(footprint_radius) or footprint_radius < 0.0:
			return {"ok": false, "reason": "The destination coordinates are unavailable."}
		var availability := is_teleport_destination_available(position, footprint_radius)
		if not bool(availability.get("ok", false)):
			return availability
		if _chunk_streamer == null:
			return {"ok": true, "cells": []}
		var radius := maxf(footprint_radius, 0.0)
		var minimum: Vector2i = _chunk_streamer.call("cell_for_position", position - Vector3(radius, 0.0, radius))
		var maximum: Vector2i = _chunk_streamer.call("cell_for_position", position + Vector3(radius, 0.0, radius))
		var cells: Array[Vector2i] = []
		for x in range(minimum.x, maximum.x + 1):
			for z in range(minimum.y, maximum.y + 1):
				var cell := Vector2i(x, z)
				if _chunk_paths.has(cell):
					cells.append(cell)
		for cell in cells:
			_chunk_streamer.call("retain_cell", cell)
		_chunk_streamer.call("update_interest", _runner.chibi.global_position if _runner != null else global_position)
		return {"ok": true, "cells": cells}

	func wait_for_teleport_destination(cells: Array[Vector2i], max_frames: int = 240) -> bool:
		if cells.is_empty():
			return true
		if _chunk_streamer == null or max_frames <= 0:
			return false
		for cell in cells:
			if not _chunk_paths.has(cell):
				return false
		for _frame in range(max_frames):
			var all_ready := true
			for cell in cells:
				if bool(_chunk_streamer.call("has_chunk_failed", cell)):
					return false
				if not bool(_chunk_streamer.call("is_chunk_ready", cell)):
					all_ready = false
			if all_ready:
				return true
			await get_tree().process_frame
		for cell in cells:
			if not bool(_chunk_streamer.call("is_chunk_ready", cell)):
				return false
		return true

	func finish_teleport_destination(cells: Array[Vector2i], runner_position: Vector3) -> void:
		if _chunk_streamer == null:
			return
		_chunk_streamer.call("update_interest", runner_position)
		for cell in cells:
			_chunk_streamer.call("release_cell", cell)
		_chunk_streamer.call("update_interest", runner_position)


class FakeContext extends RefCounted:
	var enabled := true
	var solo := true

	func can_run_teleport() -> bool:
		return enabled and solo

	func teleport_denial_reason() -> String:
		if not enabled:
			return "Developer mode is off."
		if not solo:
			return "Teleport is only available in a solo session."
		return ""


class FakeLevel extends Node3D:
	var ready_result := true
	var finish_count := 0
	var last_finish_position := Vector3.ZERO
	var context_to_disable: Object
	var policy_to_disable: Dictionary = {}
	var replacement_scene: Node
	var runner_to_detach: Node

	func begin_teleport_destination(_position: Vector3, _footprint_radius: float) -> Dictionary:
		var cells: Array[Vector2i] = [Vector2i(0, 0)]
		return {"ok": true, "cells": cells}

	func wait_for_teleport_destination(_cells: Array[Vector2i], _max_frames: int) -> bool:
		await get_tree().process_frame
		if is_instance_valid(context_to_disable):
			context_to_disable.set("enabled", false)
		if not policy_to_disable.is_empty():
			policy_to_disable.enabled = false
		if is_instance_valid(replacement_scene):
			get_tree().current_scene = replacement_scene
		if is_instance_valid(runner_to_detach) and runner_to_detach.get_parent() == self:
			remove_child(runner_to_detach)
		return ready_result

	func finish_teleport_destination(_cells: Array[Vector2i], position: Vector3) -> void:
		finish_count += 1
		last_finish_position = position


var _passed := 0
var _failed := 0
var _level: FakeLevel
var _streaming_level: TestStreamingLevel
var _streamer: Node
var _runner: ChibiPlayer
var _streaming_runner: ChibiPlayer
var _context: FakeContext
var _handler


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_level = FakeLevel.new()
	_level.name = "TeleportFixture"
	root.add_child(_level)
	current_scene = _level
	_add_box("Ground", Vector3(0, -0.1, 0), Vector3(40, 0.2, 40))
	_add_box("UpperPlatform", Vector3(0, 4.1, 0), Vector3(2, 0.2, 2))
	_add_box("NarrowPlatform", Vector3(8, 3.1, 0), Vector3(0.2, 0.2, 0.2))
	_add_box("BlockedDestination", Vector3(12, 1.0, 0), Vector3(1, 2, 1))
	_runner = RUNNER_SCENE.instantiate() as ChibiPlayer
	_runner.capture_pointer_on_ready = false
	_level.add_child(_runner)
	# This fixture tests authorization and stream cancellation across frames.
	# Hold the motor still so ordinary falling cannot change the position.
	_runner.set_physics_process(false)
	_runner.chibi.set_physics_process(false)
	_runner.travel_to(Transform3D(Basis(Vector3.UP, 0.63), Vector3(2, 8, 2)))
	_context = FakeContext.new()
	_handler = HANDLER.new()
	_handler.bind(_level, _runner)
	await physics_frame
	await physics_frame

	var result: Variant = await _handler.execute(_context, PackedStringArray(["0", "0"]))
	_check(result.succeeded and _runner.chibi.global_position.y > 4.0,
		"X/Z teleport chooses the highest safe surface in a stacked column")
	_check(is_equal_approx(_runner.chibi.global_rotation.y, 0.63)
		and _runner.chibi.velocity == Vector3.ZERO,
		"successful teleport preserves heading and resets runner motion and camera")
	_check(_level.finish_count == 1 and _level.last_finish_position == _runner.chibi.global_position,
		"successful teleport refreshes the destination before releasing its stream scope")

	result = await _handler.execute(_context, PackedStringArray(["8", "0"]))
	_check(result.succeeded and _runner.chibi.global_position.y < 0.1 ,
		"X/Z teleport skips a too-narrow upper surface and finds supported ground below")

	result = await _handler.execute(_context, PackedStringArray(["20", "10", "20"]))
	_check(result.succeeded and _runner.chibi.global_position == Vector3(20, 10, 20),
		"explicit X/Y/Z teleport preserves an exact clear airborne destination")
	var before_failure := _runner.chibi.global_position
	var finish_count_before_failure := _level.finish_count
	result = await _handler.execute(_context, PackedStringArray(["12", "1", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"blocked explicit coordinates report failure without moving or resetting Chibi")
	_check(_level.finish_count == finish_count_before_failure + 1,
		"blocked explicit coordinates release the destination stream scope")

	result = await _handler.execute(_context, PackedStringArray(["60", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"X/Z coordinates without a floor leave Chibi in place")
	result = await _handler.execute(_context, PackedStringArray(["NaN", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"malformed or non-finite coordinates leave Chibi in place")
	result = await _handler.execute(_context, PackedStringArray(["1e50", "10", "2"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"coordinates that overflow Vector3 are rejected before streaming")
	result = await _handler.execute(_context, PackedStringArray(["1", "2", "3", "4"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"commands with the wrong coordinate count leave Chibi in place")

	_level.ready_result = false
	var finish_count_before_load_failure := _level.finish_count
	result = await _handler.execute(_context, PackedStringArray(["20", "10", "20"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure
		and _level.finish_count == finish_count_before_load_failure + 1,
		"stream readiness failure releases its scope without moving Chibi")
	_level.ready_result = true

	_context.enabled = true
	_level.context_to_disable = _context
	var finish_count_before_permission_change := _level.finish_count
	result = await _handler.execute(_context, PackedStringArray(["20", "10", "20"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"permission is checked again after streamed readiness and before commit")
	_check(_level.finish_count == finish_count_before_permission_change + 1,
		"a permission change while waiting still releases the retained stream scope")
	_level.context_to_disable = null
	_context.enabled = true
	_level.runner_to_detach = _runner
	var finish_count_before_runner_detach := _level.finish_count
	result = await _handler.execute(_context, PackedStringArray(["20", "10", "20"]))
	_check(not result.succeeded and _runner.chibi.position == before_failure,
		"a runner detached during streamed readiness cancels before commit")
	_check(_level.finish_count == finish_count_before_runner_detach + 1,
		"a stale runner binding still releases the retained stream scope")
	_level.runner_to_detach = null
	_level.add_child(_runner)
	await physics_frame
	var replacement := Node3D.new()
	replacement.name = "NextScene"
	root.add_child(replacement)
	_level.replacement_scene = replacement
	var finish_count_before_scene_change := _level.finish_count
	result = await _handler.execute(_context, PackedStringArray(["20", "10", "20"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"a level change while waiting cancels the teleport before commit")
	_check(_level.finish_count == finish_count_before_scene_change + 1,
		"a cancelled level transition releases the retained stream scope")
	current_scene = _level
	_level.replacement_scene = null
	replacement.queue_free()

	_context.enabled = false
	var denied: Variant = _handler.permission(_context, &"teleport", PackedStringArray(["0", "0"]))
	_check(not denied.allowed and denied.reason == "Developer mode is off.",
		"console permission callback returns the developer-mode denial")
	result = await _handler.execute(_context, PackedStringArray(["0", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"direct command calls cannot bypass developer opt-in")
	_context.enabled = true
	_context.solo = false
	denied = _handler.permission(_context, &"teleport", PackedStringArray(["0", "0"]))
	_check(not denied.allowed and denied.reason == "Teleport is only available in a solo session.",
		"console permission callback returns the solo-session denial")
	result = await _handler.execute(_context, PackedStringArray(["0", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"direct command calls cannot bypass the solo-session restriction")
	_context.solo = true
	var policy := {"enabled": true, "solo": true}
	_handler.bind(_level, _runner, func() -> bool: return bool(policy.enabled),
		func() -> bool: return bool(policy.solo))
	policy.enabled = false
	result = await _handler.execute(_context, PackedStringArray(["0", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"direct calls cannot bypass the developer policy provider")
	policy.enabled = true
	policy.solo = false
	result = await _handler.execute(_context, PackedStringArray(["0", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure,
		"direct calls cannot bypass the solo policy provider")
	policy.solo = true
	result = await _handler.execute(_context, PackedStringArray(["20", "10", "20"]))
	_check(result.succeeded and _runner.chibi.global_position == before_failure,
		"both policy providers permit an unchanged safe destination")
	_level.policy_to_disable = policy
	var finish_before_provider_change := _level.finish_count
	result = await _handler.execute(_context, PackedStringArray(["0", "0"]))
	_check(not result.succeeded and _runner.chibi.global_position == before_failure
		and _level.finish_count == finish_before_provider_change + 1,
		"a policy provider revoked during streaming cancels and releases its scope")
	_level.policy_to_disable = {}
	policy.enabled = true
	await _exercise_real_streaming()

	print("CONSOLE_TELEPORT %s: %d passed, %d failed" % [
		"PASS" if _failed == 0 else "FAIL", _passed, _failed])
	var exit_code := 0 if _failed == 0 else 1
	_handler = null
	_context = null
	_runner = null
	_streaming_runner = null
	current_scene = null
	if is_instance_valid(_streaming_level):
		_streaming_level.queue_free()
	if is_instance_valid(_level):
		_level.queue_free()
	await process_frame
	_streaming_level = null
	_streamer = null
	_level = null
	call_deferred("_quit_after_cleanup", exit_code)


func _quit_after_cleanup(exit_code: int) -> void:
	quit(exit_code)


func _add_box(label: String, position: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = position
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	_level.add_child(body)


func _exercise_real_streaming() -> void:
	var controller := TestStreamingLevel.new()
	controller.name = "TeleportStreamingFixture"
	controller.terrain_path = NodePath("GroveTerrain")
	var clipmap_camera := Camera3D.new()
	clipmap_camera.name = "ClipmapCamera"
	clipmap_camera.current = true
	controller.add_child(clipmap_camera)
	var terrain := TERRAIN_FIXTURE.instantiate() as Terrain3D
	terrain.name = "GroveTerrain"
	terrain.clipmap_target = clipmap_camera
	controller.add_child(terrain)
	var base_ground := StaticBody3D.new()
	base_ground.name = "ResidentTerrainCollision"
	base_ground.collision_layer = 1
	base_ground.position = Vector3(0.0, -0.1, 0.0)
	var base_collider := CollisionShape3D.new()
	var base_shape := BoxShape3D.new()
	base_shape.size = Vector3(128.0, 0.2, 128.0)
	base_collider.shape = base_shape
	base_ground.add_child(base_collider)
	controller.add_child(base_ground)
	var chunk_root := Node3D.new()
	chunk_root.name = "RuntimeChunks"
	controller.add_child(chunk_root)
	var destination_cell := Vector2i(-1, 0)
	var source_cell := Vector2i(2, 2)
	var paths: Dictionary[Vector2i, String] = {
		destination_cell: WEST_CHUNK,
		source_cell: WEST_CHUNK,
	}
	_streamer = STREAMER_SCRIPT.new()
	_streamer.set("load_distance", 1.0)
	_streamer.set("unload_distance", 2.0)
	_streamer.name = "WorldChunkStreamer"
	controller.add_child(_streamer)
	root.add_child(controller)
	_streaming_level = controller
	current_scene = controller
	await physics_frame
	_streamer.call("configure", chunk_root, paths, 64.0)
	controller._chunk_streamer = _streamer
	controller._chunk_paths = paths
	_level.remove_child(_runner)
	_runner.queue_free()
	_runner = null
	_streaming_runner = RUNNER_SCENE.instantiate() as ChibiPlayer
	controller.add_child(_streaming_runner)
	_streaming_runner.capture_pointer_on_ready = false
	_streaming_runner.set_physics_process(false)
	_streaming_runner.chibi.set_physics_process(false)
	_streaming_runner.chibi.collision_mask = 3
	_streaming_runner.chibi.global_position = Vector3(160.0, 8.0, 160.0)
	controller._runner = _streaming_runner
	_context.enabled = true
	_level.queue_free()
	_level = null
	_handler.bind(controller, _streaming_runner)
	await physics_frame

	var lease_on_activation: Dictionary = {}
	_streamer.connect(
		"chunk_activated",
		Callable(self, "_record_activation_lease").bind(_streamer, lease_on_activation)
	)
	_streamer.call("update_interest", _streaming_runner.chibi.global_position)
	var source_ready := await _wait_for_streamer_cell_ready(source_cell, 240)
	_check(source_ready, "the real streamer keeps the runner source cell ready before teleport begins")
	var result: Variant = await _handler.execute(_context, PackedStringArray(["-32", "32"]))
	_check(result.succeeded and _streaming_runner.chibi.global_position.y >= 4.0
		and bool(_streamer.call("is_chunk_ready", destination_cell)),
		"teleport waits for the real destination chunk collision and lands on its fixture platform")
	_check(int(lease_on_activation.get("destination_lease", 0)) == 1,
		"the destination lease remains active when physics readiness is published")
	_check(bool(lease_on_activation.get("source_ready", false)),
		"the source cell stays ready while the destination is loading")
	var active_leases: Dictionary = _streamer.get("_cell_leases")
	_check(not active_leases.has(destination_cell),
		"successful teleport releases the real destination lease after committing runner interest")

	result = await _handler.execute(_context, PackedStringArray(["10", "10"]))
	_check(result.succeeded and _streaming_runner.chibi.global_position.x == 10.0
		and _streaming_runner.chibi.global_position.z == 10.0
		and not bool(_streamer.call("is_chunk_ready", Vector2i(0, 0))),
		"a valid resident terrain cell with no authored gameplay chunk remains teleportable")
	await _ticks(4)
	_check(not bool(_streamer.call("is_chunk_ready", destination_cell))
		and not bool(_streamer.call("is_chunk_ready", source_cell))
		and chunk_root.get_child_count() == 0,
		"source and destination chunks retire after interest moves to an unstreamed cell")

	controller.queue_free()
	await _ticks(2)
	_streaming_level = null
	_streamer = null


func _record_activation_lease(cell: Vector2i, _chunk: Node3D, streamer: Node, observations: Dictionary) -> void:
	if cell != Vector2i(-1, 0):
		return
	var leases: Dictionary = streamer.get("_cell_leases")
	observations["destination_lease"] = int(leases.get(cell, 0))
	observations["source_ready"] = bool(streamer.call("is_chunk_ready", Vector2i(2, 2)))


func _wait_for_streamer_cell_ready(streamer_cell: Vector2i, max_frames: int) -> bool:
	for _frame in range(max_frames):
		if bool(_streamer.call("is_chunk_ready", streamer_cell)):
			return true
		if bool(_streamer.call("has_chunk_failed", streamer_cell)):
			return false
		await process_frame
	return bool(_streamer.call("is_chunk_ready", streamer_cell))


func _ticks(count: int) -> void:
	for _tick in range(count):
		await physics_frame


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("PASS: %s" % description)
	else:
		_failed += 1
		push_error("FAIL: %s" % description)
