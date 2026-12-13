class_name AuthoredWorldCatalog
extends RefCounted
## Chibi's trusted registry for the portable authored-world catalog.
## Manifest IDs resolve through this game-owned table; the manifest itself
## cannot name a resource path, script, or adapter.

const CATALOG_ID := "sh.chibi"
const CATALOG_MAJOR := 1
const CATALOG_MINOR := 0

const TERRAIN_RESOURCE_PATHS: Dictionary = {
	"assets": "res://features/terrain/woodland/woodland_terrain_assets.tres",
	"material": "res://features/terrain/woodland/woodland_terrain_material.tres",
}

const ASSET_SCENE_PATHS: Dictionary = {
	"scenery.fungus_block": "res://features/vegetation/fungus_block/fungus_block.tscn",
	"station.balance_beam": "res://features/stations/balance_beam/parkour_balance_beam.tscn",
}

const ASSET_DEFINITIONS: Dictionary = {
	"scenery.fungus_block": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"overrides": {},
	},
	"station.balance_beam": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"overrides": {
			"beam_length": {"type": "number", "min": 1.0, "max": 32.0},
		},
	},
}

## Conservative local-space footprints used by move validation. These bounds
## are intentionally independent of a loaded preview node: transactions stay
## data-only until their staged chunk handoff. Uniform placement scale and
## rotation are applied by WorldAuthoringEdits.
const ASSET_FOOTPRINTS: Dictionary = {
	"scenery.fungus_block": {
		"origin": Vector3(-0.75, 0.0, -0.75),
		"size": Vector3(1.5, 1.1, 1.5),
	},
	"station.balance_beam": {
		"radius": 0.18,
	},
}

const ENVIRONMENT_PRESETS: Dictionary = {
	"environment.woodland": {"id": "environment.woodland"},
}


## Returns the plain-data portion required by SHWorldFormat.read_level().
## Every call returns fresh containers so a caller cannot change the registry.
static func format_catalog() -> Dictionary:
	var assets: Dictionary = {}
	for asset_id: String in ASSET_DEFINITIONS:
		var definition: Dictionary = ASSET_DEFINITIONS[asset_id]
		assets[asset_id] = {
			"scale_min": definition.scale_min,
			"scale_max": definition.scale_max,
			"overrides": definition.overrides.duplicate(true),
		}
	return {
		"id": CATALOG_ID,
		"major": CATALOG_MAJOR,
		"minor": CATALOG_MINOR,
		"environments": ENVIRONMENT_PRESETS.duplicate(true),
		"assets": assets,
	}


## Returns trusted game resources by stable ID. Resource paths are never read
## from world data.
static func resolve_asset_scenes(asset_ids: Array[String]) -> Dictionary:
	var resolved: Dictionary = {}
	for asset_id in asset_ids:
		if not ASSET_SCENE_PATHS.has(asset_id):
			return {"ok": false, "code": &"missing_asset", "detail": "No game adapter is registered for %s." % asset_id}
		var scene_path: String = ASSET_SCENE_PATHS[asset_id]
		if not ResourceLoader.exists(scene_path, "PackedScene"):
			return {"ok": false, "code": &"missing_game_asset", "detail": "Registered scene resource is missing: %s." % scene_path}
		var resource := ResourceLoader.load(scene_path, "PackedScene") as PackedScene
		if resource == null:
			return {"ok": false, "code": &"missing_game_asset", "detail": "Registered scene resource could not be loaded: %s." % scene_path}
		resolved[asset_id] = resource
	return {"ok": true, "assets": resolved}


static func asset_ids() -> Array[String]:
	var ids: Array[String] = []
	for asset_id: String in ASSET_SCENE_PATHS:
		ids.append(asset_id)
	ids.sort()
	return ids


## Game-owned placement bounds in asset-local metres. A balance beam runs from
## local Z 0 to -beam_length, matching its reusable feature scene.
static func footprint_local_bounds(placement: Dictionary) -> AABB:
	var asset_id := str(placement.get("asset_id", ""))
	if not ASSET_FOOTPRINTS.has(asset_id):
		return AABB(Vector3.ZERO, Vector3(-1.0, -1.0, -1.0))
	if asset_id == "station.balance_beam":
		var radius := float(ASSET_FOOTPRINTS[asset_id].radius)
		var overrides: Dictionary = placement.get("overrides", {})
		var length := float(overrides.get("beam_length", 8.0))
		if not is_finite(length) or length <= 0.0:
			return AABB(Vector3.ZERO, Vector3(-1.0, -1.0, -1.0))
		return AABB(Vector3(-radius, -radius, -length),
			Vector3(radius * 2.0, radius * 2.0, length))
	var footprint: Dictionary = ASSET_FOOTPRINTS[asset_id]
	return AABB(footprint.origin, footprint.size)


static func has_environment(preset_id: String) -> bool:
	return ENVIRONMENT_PRESETS.has(preset_id)


static func environment_ids() -> Array[String]:
	var ids: Array[String] = []
	for preset_id: String in ENVIRONMENT_PRESETS:
		ids.append(preset_id)
	ids.sort()
	return ids


## Loads only the game-owned resources needed for a validated environment ID.
static func resolve_environment(preset_id: String) -> Dictionary:
	if not ENVIRONMENT_PRESETS.has(preset_id):
		return {"ok": false, "code": &"missing_environment", "detail": "Environment preset is not registered: %s." % preset_id}
	for resource_key: String in TERRAIN_RESOURCE_PATHS:
		var path: String = TERRAIN_RESOURCE_PATHS[resource_key]
		if not ResourceLoader.exists(path):
			return {"ok": false, "code": &"missing_environment_asset", "detail": "Registered terrain resource is missing: %s." % path}
	var terrain_assets := ResourceLoader.load(TERRAIN_RESOURCE_PATHS.assets)
	var terrain_material := ResourceLoader.load(TERRAIN_RESOURCE_PATHS.material)
	if terrain_assets == null or terrain_assets.get_class() != "Terrain3DAssets" \
			or terrain_material == null or terrain_material.get_class() != "Terrain3DMaterial":
		return {"ok": false, "code": &"missing_environment_asset", "detail": "Registered woodland terrain resources could not be loaded."}
	return {
		"ok": true,
		"code": &"ok",
		"resources": {
			"terrain_assets": terrain_assets,
			"terrain_material": terrain_material,
		},
	}
