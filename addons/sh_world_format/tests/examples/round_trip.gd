extends SceneTree
## Minimal standalone use of sh_world_format with an in-memory reader.
##
## godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_world_format/tests/examples/round_trip.gd

const Format = preload("res://addons/sh_world_format/world_format.gd")

var _files: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var factory_result: SHWorldFormat.Result = SHWorldFormat.Result.success({"portable": true})
	if not factory_result.ok or not factory_result.data.portable:
		printerr("FAIL Result factory API")
		quit(1)
		return
	var chunk := {
		"cell": [0, 0],
		"height_samples_m": _flat_heights(),
		"placements": [{
			"placement_id": "00000000-0000-4000-8000-000000000003",
			"asset_id": "scenery.fungus_block",
			"position_m": [12.0, 3.5, 6.0],
			"rotation_xyzw": [0.0, 0.0, 0.0, 1.0],
			"scale": 1.0,
			"overrides": {"saturation": 0.6},
		}],
	}
	var chunk_bytes := Format.encode_chunk(chunk)
	var digest := Format.sha256_hex(chunk_bytes)
	var chunk_path := "chunks/%s.json" % digest
	_files[chunk_path] = chunk_bytes
	var manifest := {
		"format": "sh_world",
		"schema_version": 1,
		"level_id": "00000000-0000-4000-8000-000000000001",
		"revision_id": "00000000-0000-4000-8000-000000000002",
		"parent_revision_id": null,
		"display_name": "Sample Woodland",
		"catalog": {"id": "sample.worldassets", "major": 1, "min_minor": 0},
		"bounds_cells": {"min": [0, 0], "max": [0, 0]},
		"spawn": {"position_m": [0.0, 0.0, 0.0], "yaw_deg": 0.0},
		"environment": {"preset_id": "woodland.spring"},
		"chunks": [{"cell": [0, 0], "file": chunk_path, "sha256": digest}],
	}
	var catalog := {
		"id": "sample.worldassets",
		"major": 1,
		"minor": 0,
		"environments": {"woodland.spring": true},
		"assets": {
			"scenery.fungus_block": {
				"scale_min": 0.5,
				"scale_max": 2.0,
				"overrides": {"saturation": {"type": "number", "min": 0.0, "max": 1.0}},
			},
			"station.balance_beam": {
				"scale_min": 0.5,
				"scale_max": 2.0,
				"overrides": {},
			},
		},
	}
	var manifest_bytes := Format.encode_manifest(manifest)
	var result := Format.read_level(manifest_bytes, Callable(self, "_read_chunk"), catalog)
	if not chunk_bytes.is_empty() and not manifest_bytes.is_empty() and result.ok:
		var loaded_cell: Vector2i = result.data.chunks.keys()[0]
		print("PASS portable round trip: %s, revision %s, cell %s, placement %s" % [
			result.data.manifest.display_name,
			result.data.manifest.revision_id,
			str(loaded_cell),
			result.data.chunks[loaded_cell].placements[0].placement_id,
		])
		quit(0)
		return
	printerr("FAIL portable round trip (%s): %s" % [result.code, result.detail])
	quit(1)


func _flat_heights() -> Array:
	var values: Array = []
	values.resize(Format.HEIGHT_SAMPLE_COUNT)
	values.fill(0.0)
	return values


func _read_chunk(relative_path: String) -> PackedByteArray:
	var value: Variant = _files.get(relative_path, PackedByteArray())
	return value as PackedByteArray
