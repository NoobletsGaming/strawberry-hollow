class_name WoodlandWorldTemplate
extends RefCounted
## Provides fresh starter data for a local Woodland world.
##
## This is a game-side template definition. It does not assign world or
## revision IDs, validate or encode the v1 format, or write authored data.

enum Size {
	SMALL = 0,
	STANDARD = 1,
}

const TEMPLATE_LABEL := "Woodland Starter"

const CELL_SIZE_METERS := 64
const HEIGHT_SAMPLES_PER_CELL := 4096
const HEIGHT_SAMPLE_METERS := 2.35

const FORMAT_ID := "sh_world"
const SCHEMA_VERSION := 1
const CATALOG_ID := "sh.chibi"
const CATALOG_MAJOR := 1
const CATALOG_MIN_MINOR := 0
const ENVIRONMENT_PRESET_ID := "environment.woodland"

# Matches the approved authored-world fixture's 1.5 m clearance above its
# ground. The shared loader remains responsible for checking support and
# headroom before it publishes a playable world.
const SPAWN_CLEARANCE_METERS := 1.5
const SMALL_SPAWN_XZ_METERS := 32.0
const STANDARD_SPAWN_XZ_METERS := 4.0


## Returns fresh option records. Bounds use Vector2i(x, z), inclusive.
static func size_options() -> Array[Dictionary]:
	return [
		{
			"id": Size.SMALL,
			"label": "Small",
			"description": "One 64 × 64 m cell",
			"min_cell": Vector2i(0, 0),
			"max_cell": Vector2i(0, 0),
			"cell_count": 1,
			"width_m": CELL_SIZE_METERS,
			"depth_m": CELL_SIZE_METERS,
			"is_default": false,
		},
		{
			"id": Size.STANDARD,
			"label": "Standard",
			"description": "Four 64 × 64 m cells",
			"min_cell": Vector2i(-1, -1),
			"max_cell": Vector2i(0, 0),
			"cell_count": 4,
			"width_m": CELL_SIZE_METERS * 2,
			"depth_m": CELL_SIZE_METERS * 2,
			"is_default": true,
		},
	]


## Builds template-owned inputs for the #162 local creation operation.
##
## The result has `seed_manifest` and `chunks` keys. The manifest intentionally
## omits level, revision, parent, and chunk-index fields; the revision store
## supplies those. Chunk records are keyed by signed Vector2i cell coordinates
## and use the v1 JSON-shaped payload fields consumed by SHWorldFormat.
## Unknown size IDs return an empty Dictionary.
static func build_initial_snapshot(size_id: int, display_name: String) -> Dictionary:
	var option := _option_for_size(size_id)
	if option.is_empty():
		return {}

	var min_cell: Vector2i = option["min_cell"]
	var max_cell: Vector2i = option["max_cell"]
	var spawn_xz := SMALL_SPAWN_XZ_METERS if size_id == Size.SMALL else STANDARD_SPAWN_XZ_METERS
	var seed_manifest := {
		"format": FORMAT_ID,
		"schema_version": SCHEMA_VERSION,
		"display_name": display_name,
		"catalog": {
			"id": CATALOG_ID,
			"major": CATALOG_MAJOR,
			"min_minor": CATALOG_MIN_MINOR,
		},
		"bounds_cells": {
			"min": [min_cell.x, min_cell.y],
			"max": [max_cell.x, max_cell.y],
		},
		"spawn": {
			"position_m": [
				spawn_xz,
				HEIGHT_SAMPLE_METERS + SPAWN_CLEARANCE_METERS,
				spawn_xz,
			],
			"yaw_deg": 0.0,
		},
		"environment": {"preset_id": ENVIRONMENT_PRESET_ID},
	}

	var chunks: Dictionary[Vector2i, Dictionary] = {}
	for cell_x in range(min_cell.x, max_cell.x + 1):
		for cell_z in range(min_cell.y, max_cell.y + 1):
			var cell := Vector2i(cell_x, cell_z)
			chunks[cell] = {
				"cell": [cell.x, cell.y],
				"height_samples_m": _flat_height_samples(),
				"placements": [],
			}

	return {
		"seed_manifest": seed_manifest,
		"chunks": chunks,
	}


static func _option_for_size(size_id: int) -> Dictionary:
	for option: Dictionary in size_options():
		if option["id"] == size_id:
			return option
	return {}


static func _flat_height_samples() -> Array[float]:
	var samples: Array[float] = []
	samples.resize(HEIGHT_SAMPLES_PER_CELL)
	samples.fill(HEIGHT_SAMPLE_METERS)
	return samples
