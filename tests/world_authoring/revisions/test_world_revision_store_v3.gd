extends "res://tests/sandboxed_test.gd"

const Store := preload("res://features/world_authoring/revisions/world_revision_store.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")

var _failed := false
var _checks := 0
var _root_path := "user://authored_worlds/local/water_v3_%d" % OS.get_process_id()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_remove_tree(ProjectSettings.globalize_path(_root_path))
	var codec := {
		&"read_manifest": Callable(Format, "read_manifest"),
		&"read_level": Callable(Format, "read_level"),
		&"encode_manifest": Callable(Format, "encode_manifest"),
		&"encode_chunk": Callable(Format, "encode_chunk"),
		&"required_schema_version_for_chunk": Callable(Format, "required_schema_version_for_chunk"),
	}
	var catalog := {
		"id": "water.fixture",
		"major": 1,
		"minor": 0,
		"environments": {"environment.test": true},
		"assets": {},
	}
	var store := Store.new(codec, catalog, Callable(self, "_authorize"),
		Callable(self, "_path_guard"), _root_path)
	var heights: Array[float] = []
	heights.resize(Format.HEIGHT_SAMPLE_COUNT)
	heights.fill(0.0)
	var seed := store.create_local({
		"format": "sh_world",
		"schema_version": Format.LEGACY_SCHEMA_VERSION,
		"display_name": "Water Baseline",
		"catalog": {"id": catalog.id, "major": 1, "min_minor": 0},
		"bounds_cells": {"min": [0, 0], "max": [0, 0]},
		"spawn": {"position_m": [1.0, 1.0, 1.0], "yaw_deg": 0.0},
		"environment": {"preset_id": "environment.test"},
	}, {Vector2i.ZERO: {"cell": [0, 0], "height_samples_m": heights, "placements": []}})
	_check(seed.ok, "create a v1 terrain baseline: %s" % seed.detail)
	if not seed.ok:
		_finish()
		return
	var seed_manifest_path := ProjectSettings.globalize_path(_root_path.path_join(
		seed.head.level_id).path_join("world.json"))
	var seed_manifest_bytes := FileAccess.get_file_as_bytes(seed_manifest_path)
	var water_chunk: Dictionary = seed.details.data.chunks[Vector2i.ZERO].duplicate(true)
	var volumes: Array[float] = []
	volumes.resize(Format.HEIGHT_SAMPLE_COUNT)
	volumes.fill(0.0)
	volumes[1] = 0.125
	volumes[4094] = 321.75
	water_chunk["water_volume_samples_m3"] = volumes
	var edited_snapshot := {
		"manifest": seed.details.data.manifest.duplicate(true),
		"chunks": {Vector2i.ZERO: water_chunk},
	}
	var saved := store.save_local(seed.head.level_id, seed.head, edited_snapshot,
		[Vector2i.ZERO], Store.SaveKind.AUTOSAVE)
	_check(saved.ok, "save water data promotes the working schema to v3: %s" % saved.detail)
	if saved.ok:
		var reopened := store.inspect_local(seed.head.level_id)
		var reopened_chunk: Dictionary = {}
		if reopened.ok:
			reopened_chunk = reopened.details.data.chunks[Vector2i.ZERO]
		var reopened_water: Array = reopened_chunk.get("water_volume_samples_m3", [])
		_check(reopened.ok and reopened.details.data.manifest.schema_version \
			== Format.SCHEMA_VERSION_WITH_WATER_VOLUME,
			"reopened water revision retains schema v3")
		_check(reopened.ok and reopened_water.size() == Format.HEIGHT_SAMPLE_COUNT
			and is_equal_approx(float(reopened_water[1]), 0.125)
			and is_equal_approx(float(reopened_water[4094]), 321.75),
			"reopened revision preserves exact water samples")
		var resolved_seed := store.resolve_local(seed.head.level_id, saved.head,
			seed.head.revision_id)
		_check(resolved_seed.ok and resolved_seed.details.data.manifest.schema_version \
			== Format.LEGACY_SCHEMA_VERSION
			and not resolved_seed.details.data.chunks[Vector2i.ZERO].has(
				"water_volume_samples_m3"),
			"baseline resolution remains v1 and has no authored water")
		_check(FileAccess.get_file_as_bytes(seed_manifest_path) == seed_manifest_bytes,
			"water schema promotion leaves the immutable seed manifest unchanged")
	_finish()


func _authorize(_operation: StringName, _level_id: String) -> bool:
	return true


func _path_guard(root_path: String, candidate_path: String, _for_write: bool) -> bool:
	return candidate_path == root_path or candidate_path.begins_with(
		root_path.trim_suffix("/") + "/")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _finish() -> void:
	_remove_tree(ProjectSettings.globalize_path(_root_path))
	print("World revision v3 water promotion: %d checks, %s" % [
		_checks, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var directory := DirAccess.open(path)
	if directory == null:
		return
	directory.include_hidden = true
	if directory.list_dir_begin() != OK:
		return
	var child := directory.get_next()
	while child != "":
		if child != "." and child != "..":
			var child_path := path.path_join(child)
			if directory.current_is_dir():
				_remove_tree(child_path)
			else:
				DirAccess.remove_absolute(child_path)
		child = directory.get_next()
	directory.list_dir_end()
	directory = null
	DirAccess.remove_absolute(path)
