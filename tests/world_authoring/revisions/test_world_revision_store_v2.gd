extends "res://tests/sandboxed_test.gd"

const Store := preload("res://features/world_authoring/revisions/world_revision_store.gd")
const Format := preload("res://addons/sh_world_format/world_format.gd")
const ROUTE_KIND := "station.balance_rope_route"
const ROUTE_CATALOG_MINOR := 2

var _failed := false
var _checks := 0
var _root_path := "user://authored_worlds/local/terrain_v2_%d" % OS.get_process_id()
var _test_catalog: Dictionary = {}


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
		&"required_catalog_minor_for_chunk": Callable(self, "_required_catalog_minor_for_chunk"),
	}
	var catalog := {
		"id": "terrain.fixture",
		"major": 1,
		"minor": ROUTE_CATALOG_MINOR,
		"environments": {"environment.test": true},
		"assets": {
			"station.balance_rope": {
				"scale_min": 1.0,
				"scale_max": 1.0,
				"min_catalog_minor": ROUTE_CATALOG_MINOR,
				"overrides": {},
				"feature_data": {
					ROUTE_KIND: {
						"type": "ordered_refs",
						"min_count": 2,
						"max_count": 32,
						"target_asset_ids": ["station.balance_rope_post"],
						"min_catalog_minor": ROUTE_CATALOG_MINOR,
					},
				},
			},
			"station.balance_rope_post": {
				"scale_min": 0.5,
				"scale_max": 2.0,
				"min_catalog_minor": ROUTE_CATALOG_MINOR,
				"overrides": {},
			},
		},
	}
	_test_catalog = catalog
	var store := Store.new(codec, catalog, Callable(self, "_authorize"),
		Callable(self, "_path_guard"), _root_path)
	var heights: Array[float] = []
	heights.resize(4096)
	heights.fill(0.0)
	var seed := store.create_local({
		"format": "sh_world",
		"schema_version": Format.LEGACY_SCHEMA_VERSION,
		"display_name": "Terrain Baseline",
		"catalog": {"id": catalog.id, "major": 1, "min_minor": 0},
		"bounds_cells": {"min": [0, 0], "max": [0, 0]},
		"spawn": {"position_m": [1.0, 1.0, 1.0], "yaw_deg": 0.0},
		"environment": {"preset_id": "environment.test"},
	}, {Vector2i.ZERO: {"cell": [0, 0], "height_samples_m": heights, "placements": []}})
	_check(seed.ok, "create v1 material baseline seed: %s" % seed.detail)
	if not seed.ok:
		_finish()
		return
	var seed_manifest_path := ProjectSettings.globalize_path(_root_path.path_join(seed.head.level_id).path_join("world.json"))
	var seed_manifest_bytes := FileAccess.get_file_as_bytes(seed_manifest_path)
	var edited: Dictionary = seed.details.data.chunks[Vector2i.ZERO].duplicate(true)
	var controls: Array[int] = []
	controls.resize(4096)
	controls.fill(0)
	controls[0] = 0xF8000001
	edited["control_samples_u32"] = controls
	var save_snapshot := {
		"manifest": seed.details.data.manifest.duplicate(true),
		"chunks": {Vector2i.ZERO: edited},
	}
	var saved := store.save_local(seed.head.level_id, seed.head, save_snapshot,
		[Vector2i.ZERO], Store.SaveKind.AUTOSAVE)
	_check(saved.ok, "save material paint promotes the local manifest to v2: %s" % saved.detail)
	if saved.ok:
		var reopened := store.inspect_local(seed.head.level_id)
		_check(reopened.ok and reopened.details.data.manifest.schema_version \
			== Format.SCHEMA_VERSION_WITH_TERRAIN_CONTROLS,
			"reopened local revision keeps the promoted v2 schema")
		_check(reopened.ok and reopened.details.data.chunks[Vector2i.ZERO].control_samples_u32[0] == 0xF8000001,
			"reopened local revision preserves high-bit material words")
		_check(FileAccess.get_file_as_bytes(seed_manifest_path) == seed_manifest_bytes,
			"material promotion leaves generation-zero baseline bytes unchanged")
		var resolved_seed := store.resolve_local(seed.head.level_id, saved.head, seed.head.revision_id)
		_check(resolved_seed.ok and resolved_seed.details.data.manifest.schema_version == Format.LEGACY_SCHEMA_VERSION
			and not resolved_seed.details.data.chunks[Vector2i.ZERO].has("control_samples_u32"),
			"explicit baseline resolution still returns the exact legacy seed")
		var route_chunk: Dictionary = reopened.details.data.chunks[Vector2i.ZERO].duplicate(true)
		var route_id := "50000000-0000-4000-8000-000000000001"
		var post_a_id := "50000000-0000-4000-8000-000000000002"
		var post_b_id := "50000000-0000-4000-8000-000000000003"
		route_chunk.placements = [
			{"placement_id": route_id, "asset_id": "station.balance_rope", "position_m": [2.0, 0.0, 2.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0], "scale": 1.0, "overrides": {},
				"feature_data": {"kind": ROUTE_KIND, "ordered_refs": [
					{"level_id": seed.head.level_id, "placement_id": post_a_id, "expected_asset_id": "station.balance_rope_post"},
					{"level_id": seed.head.level_id, "placement_id": post_b_id, "expected_asset_id": "station.balance_rope_post"},
				]}},
			{"placement_id": post_a_id, "asset_id": "station.balance_rope_post", "position_m": [4.0, 0.0, 4.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0], "scale": 1.0, "overrides": {}},
			{"placement_id": post_b_id, "asset_id": "station.balance_rope_post", "position_m": [8.0, 0.0, 8.0],
				"rotation_xyzw": [0.0, 0.0, 0.0, 1.0], "scale": 1.0, "overrides": {}},
		]
		var route_snapshot := {
			"manifest": reopened.details.data.manifest.duplicate(true),
			"chunks": {Vector2i.ZERO: route_chunk},
		}
		var route_saved := store.save_local(seed.head.level_id, saved.head, route_snapshot,
			[Vector2i.ZERO], Store.SaveKind.AUTOSAVE)
		_check(route_saved.ok, "saving a typed route promotes the catalog minimum: %s" % route_saved.detail)
		if route_saved.ok:
			var route_reopened := store.inspect_local(seed.head.level_id)
			_check(route_reopened.ok
				and route_reopened.details.data.manifest.catalog.min_minor == ROUTE_CATALOG_MINOR,
				"reopened route data retains its catalog policy requirement")
			_check(route_reopened.ok
				and route_reopened.details.data.chunks[Vector2i.ZERO].placements[0].feature_data.kind \
					== ROUTE_KIND,
				"reopened route data preserves its typed feature record")
	_finish()


func _authorize(_operation: StringName, _level_id: String) -> bool:
	return true


func _required_catalog_minor_for_chunk(chunk: Dictionary) -> int:
	return Format.required_catalog_minor_for_chunk(chunk, _test_catalog)


func _path_guard(root_path: String, candidate_path: String, _for_write: bool) -> bool:
	return candidate_path == root_path or candidate_path.begins_with(root_path.trim_suffix("/") + "/")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _finish() -> void:
	_remove_tree(ProjectSettings.globalize_path(_root_path))
	print("World revision v2 promotion: %d checks, %s" % [_checks, "FAILED" if _failed else "passed"])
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
