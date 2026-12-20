extends "res://tests/sandboxed_test.gd"

const TerrainAdapter := preload("res://features/terrain/authoring/terrain_authoring_adapter.gd")

var _failed := false
var _checks := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var root_script: Script = load("res://features/world_loading/authored_world_root.gd")
	_check(root_script != null and root_script.can_instantiate(),
		"authored world root script loads")
	if root_script == null or not root_script.can_instantiate():
		quit(1)
		return
	var root := root_script.new() as Node
	get_root().add_child(root)
	var seed_snapshot := _snapshot(10.0)
	var authored_snapshot := _snapshot(10.0)
	root.set("_terrain_baseline_snapshot", seed_snapshot)
	root.set("_render_snapshot", authored_snapshot)
	var manifest := {"spawn": {"position_m": [-0.5, 11.5, 0.5]}}
	var original_spawn: Vector3 = root.call("_spawn_position", manifest)
	_check(original_spawn.is_equal_approx(Vector3(-0.5, 11.5, 0.5)),
		"an undeformed world keeps the manifest spawn and its seed clearance")
	root.set("_render_snapshot", _snapshot(12.0))
	var sculpted_spawn: Vector3 = root.call("_spawn_position", manifest)
	_check(sculpted_spawn.is_equal_approx(Vector3(-0.5, 13.5, 0.5)),
		"a reopened sculpted world follows terrain while preserving seed-relative clearance")
	var sculpted_snapshot: Dictionary = root.get("_render_snapshot")
	_check(bool(root.call("_snapshot_world_matches", sculpted_snapshot)),
		"playtest snapshot compatibility keeps fixed world identity while allowing sculpted heights")
	var changed_cells: Array = root.call("_terrain_cells_changed", seed_snapshot, sculpted_snapshot)
	_check(changed_cells.size() == 4,
		"snapshot reset detects every changed terrain region for collision and render refresh")
	var runner_root := TestRunnerRoot.new()
	get_root().add_child(runner_root)
	var runner := TestRunner.new()
	runner_root.add_child(runner)
	runner.global_position = Vector3(-0.5, 11.5, 0.5)
	runner.read_view = TestRunnerReadView.new(runner.global_position)
	runner_root.runner = runner
	var runner_adjustment := TerrainAdapter.prepare_runner_adjustment(
		runner_root, seed_snapshot, sculpted_snapshot)
	_check(bool(runner_adjustment.get("adjust", false))
		and runner_adjustment.after.is_equal_approx(Vector3(-0.5, 13.5, 0.5)),
		"a grounded runner keeps its clearance when playtest terrain changes")
	_check(TerrainAdapter.apply_runner_adjustment(runner_adjustment)
		and runner.global_position.is_equal_approx(Vector3(-0.5, 13.5, 0.5)),
		"terrain replacement moves a grounded runner only after staging succeeds")
	_check(TerrainAdapter.restore_runner_adjustment(runner_adjustment)
		and runner.global_position.is_equal_approx(Vector3(-0.5, 11.5, 0.5)),
		"failed snapshot replacement restores the runner transform")
	runner_root.free()
	root.free()
	print("=== TERRAIN_SPAWN_ANCHOR: %d checks, %s ===" % [
		_checks, "FAILED" if _failed else "passed",
	])
	quit(1 if _failed else 0)


func _snapshot(height: float) -> Dictionary:
	var chunks: Dictionary = {}
	for cell in [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(0, -1), Vector2i(0, 0)]:
		var heights: Array[float] = []
		heights.resize(4096)
		heights.fill(height)
		chunks[cell] = {"cell": [cell.x, cell.y], "height_samples_m": heights,
			"placements": []}
	return {"manifest": {"bounds_cells": {"min": [-1, -1], "max": [0, 0]}},
		"chunks": chunks}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


class TestRunner extends Node3D:
	var read_view: TestRunnerReadView

	func get_read_view() -> TestRunnerReadView:
		return read_view


class TestRunnerRoot extends Node:
	var runner: Node3D


class TestRunnerReadView extends RefCounted:
	var _position: Vector3

	func _init(position: Vector3) -> void:
		_position = position

	func is_grounded() -> bool:
		return true

	func get_world_position() -> Vector3:
		return _position
