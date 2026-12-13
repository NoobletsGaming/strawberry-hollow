class_name AuthoredWorldCatalog
extends RefCounted
## Chibi's trusted registry for the portable authored-world catalog.
## Manifest IDs resolve through this game-owned table; the manifest itself
## cannot name a resource path, script, or adapter.

const CATALOG_ID := "sh.chibi"
const CATALOG_MAJOR := 1
const CATALOG_MINOR := 2
const PLACEMENT_CATALOG_PATH := "res://config/designer_placement_catalog.json"
const BALANCE_ROPE_ROUTE_KIND := "station.balance_rope_route"
const BALANCE_ROPE_ROUTE_CATALOG_MINOR := 2
const TERRAIN_TEXTURE_NAMES: Array[String] = [
	"Meadow Grass", "Warm Path", "Creek Earth", "Mossy Stone", "Interactive Meadow",
]
const INTERACTIVE_MEADOW_TEXTURE_ID := 4

const TERRAIN_RESOURCE_PATHS: Dictionary = {
	"assets": "res://features/terrain/woodland/woodland_terrain_assets.tres",
	"material": "res://features/terrain/woodland/woodland_terrain_material.tres",
}

const ASSET_SCENE_PATHS: Dictionary = {
	"scenery.fungus_block": "res://features/vegetation/fungus_block/fungus_block.tscn",
	"scenery.autumn_leaf_bridge": "res://assets/environment/woodland/forest/autumn_leaf_bridge.glb",
	"station.balance_beam": "res://features/stations/balance_beam/parkour_balance_beam.tscn",
	"station.balance_rope": "res://features/stations/balance_rope/balance_rope.tscn",
	"station.balance_rope_post": "res://features/stations/balance_rope/balance_rope_post.tscn",
	"nature.tree.ancient_oak": "res://features/world_editor/placement_assets/life_oak_tree/life_oak_tree.tscn",
	"nature.tree.ancient_trunk": "res://assets/environment/woodland/life_oak/ancient_trunk.glb",
	"nature.tree.crown_lobes": "res://assets/environment/woodland/life_oak/crown_lobes.glb",
	"nature.tree.distant_a": "res://assets/environment/woodland/life_oak/distant_trunk_a.glb",
	"nature.tree.distant_b": "res://assets/environment/woodland/life_oak/distant_trunk_b.glb",
	"nature.tree.distant_c": "res://assets/environment/woodland/life_oak/distant_trunk_c.glb",
	"nature.flower.arching_bellflowers": "res://assets/environment/woodland/valley_flora/crossing_arching_bellflowers.glb",
	"nature.flower.bellflower_arch": "res://assets/environment/woodland/forest/bellflower_arch.glb",
	"nature.flower.mixed_bellflowers": "res://assets/environment/woodland/valley_flora/mixed_bellflower_cluster.glb",
	"nature.flower.rounded_blossoms": "res://assets/environment/woodland/valley_understory/crossing_rounded_blossoms.glb",
	"nature.flower.painted_mixed": "res://assets/environment/woodland/valley_understory/painted_mixed_blooms.glb",
	"nature.flower.painted_violets": "res://assets/environment/woodland/valley_understory/painted_violets.glb",
	"nature.flower.painted_woodland": "res://assets/environment/woodland/valley_understory/painted_woodland_blooms.glb",
	"nature.flower.violet_tussock": "res://assets/environment/woodland/valley_understory/violet_tussock.glb",
	"nature.flower.woodland_blossoms": "res://assets/environment/woodland/valley_understory/woodland_blossoms.glb",
	"nature.flower.lotus": "res://assets/environment/woodland/valley_lotus/lotus_bloom.glb",
	"nature.flower.forest_cluster": "res://assets/environment/woodland/forest/flower_cluster.glb",
	"nature.flower.wildflower_sprout": "res://assets/environment/woodland/forest/wildflower_sprout.glb",
	"nature.flower.floating_petals": "res://assets/environment/woodland/forest/floating_petals.glb",
	"nature.plant.arch_tuft": "res://assets/environment/woodland/clover_bank/bank_arch_tuft.glb",
	"nature.plant.clover": "res://assets/environment/woodland/clover_bank/bank_clover.glb",
	"nature.plant.satin_grass": "res://assets/environment/woodland/clover_bank/bank_satin_grass.glb",
	"nature.plant.leaf_shrub": "res://assets/environment/woodland/valley_flora/valley_leaf_shrub.glb",
	"nature.plant.painted_clover": "res://assets/environment/woodland/valley_understory/painted_clover.glb",
	"nature.plant.painted_shrub": "res://assets/environment/woodland/valley_understory/painted_shrub.glb",
	"nature.plant.clover_patch": "res://assets/environment/woodland/forest/clover_patch.glb",
	"nature.plant.moss_tuft": "res://assets/environment/woodland/forest/moss_tuft.glb",
	"nature.plant.moss_pillow": "res://assets/environment/woodland/valley_understory/moss_pillow.glb",
	"nature.plant.strawberry": "res://assets/environment/woodland/forest/strawberry_plant.glb",
	"nature.plant.strawberry_v2": "res://assets/environment/woodland/forest/strawberry_plant_v2.glb",
	"nature.plant.crossing_strawberry": "res://assets/environment/woodland/valley_flora/crossing_dimpled_strawberry.glb",
	"nature.plant.valley_strawberry": "res://assets/environment/woodland/valley_flora/valley_strawberry.glb",
	"nature.stone.bank_boulder": "res://assets/environment/woodland/boulder_variants/bank_boulder.glb",
	"nature.stone.creek_skimmer": "res://assets/environment/woodland/boulder_variants/creek_skimmer.glb",
	"nature.stone.olive_boulder": "res://assets/environment/woodland/boulder_variants/olive_cushion.glb",
	"nature.moss.creek_bank": "res://assets/environment/woodland/mound_variants/creek_bank_mat.glb",
	"nature.moss.olive_mound": "res://assets/environment/woodland/mound_variants/olive_cushion.glb",
	"nature.moss.trail_mound": "res://assets/environment/woodland/mound_variants/trail_cushion.glb",
	"garden.bench": "res://features/building/items/garden_bench/garden_bench.tscn",
	"garden.berry": "res://features/building/items/potted_strawberry/potted_strawberry.tscn",
	"garden.flower.daisy": "res://features/building/items/daisy_plug/daisy_plug.tscn",
	"garden.flower.lavender": "res://features/building/items/lavender_plug/lavender_plug.tscn",
	"garden.lantern": "res://features/building/items/mushroom_lamp/mushroom_lamp.tscn",
}

## IDs added with catalog minor 1 require a world manifest that declares that
## minimum reader version. Existing content remains available in minor 0.
const ASSET_INTRODUCED_MINOR: Dictionary = {
	"nature.tree.ancient_oak": 1,
	"nature.tree.ancient_trunk": 1,
	"nature.tree.crown_lobes": 1,
	"nature.tree.distant_a": 1,
	"nature.tree.distant_b": 1,
	"nature.tree.distant_c": 1,
	"nature.flower.arching_bellflowers": 1,
	"nature.flower.bellflower_arch": 1,
	"nature.flower.mixed_bellflowers": 1,
	"nature.flower.rounded_blossoms": 1,
	"nature.flower.painted_mixed": 1,
	"nature.flower.painted_violets": 1,
	"nature.flower.painted_woodland": 1,
	"nature.flower.violet_tussock": 1,
	"nature.flower.woodland_blossoms": 1,
	"nature.flower.lotus": 1,
	"nature.flower.forest_cluster": 1,
	"nature.flower.wildflower_sprout": 1,
	"nature.flower.floating_petals": 1,
	"nature.plant.arch_tuft": 1,
	"nature.plant.clover": 1,
	"nature.plant.satin_grass": 1,
	"nature.plant.leaf_shrub": 1,
	"nature.plant.painted_clover": 1,
	"nature.plant.painted_shrub": 1,
	"nature.plant.clover_patch": 1,
	"nature.plant.moss_tuft": 1,
	"nature.plant.moss_pillow": 1,
	"nature.plant.strawberry": 1,
	"nature.plant.strawberry_v2": 1,
	"nature.plant.crossing_strawberry": 1,
	"nature.plant.valley_strawberry": 1,
	"nature.stone.bank_boulder": 1,
	"nature.stone.creek_skimmer": 1,
	"nature.stone.olive_boulder": 1,
	"nature.moss.creek_bank": 1,
	"nature.moss.olive_mound": 1,
	"nature.moss.trail_mound": 1,
	"garden.bench": 1,
	"garden.berry": 1,
	"garden.flower.daisy": 1,
	"garden.flower.lavender": 1,
	"garden.lantern": 1,
}

const ASSET_DEFINITIONS: Dictionary = {
	"scenery.fungus_block": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"ground",
		"overrides": {},
	},
	"scenery.autumn_leaf_bridge": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"ground",
		"min_catalog_minor": 2,
		"overrides": {
			"collision_mode": {
				"type": "number",
				"min": 0.0,
				"max": 2.0,
				"values": [0, 1, 2],
				"min_catalog_minor": 2,
			},
		},
	},
	"station.balance_beam": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"fixed",
		"overrides": {
			"beam_length": {"type": "number", "min": 1.0, "max": 32.0},
			"beam_radius": {"type": "number", "min": 0.05, "max": 1.0, "min_catalog_minor": 2},
		},
	},
	"station.balance_rope": {
		"scale_min": 1.0,
		"scale_max": 1.0,
		"terrain_contact": &"fixed",
		"min_catalog_minor": 2,
		"overrides": {},
		"feature_kinds": {
			BALANCE_ROPE_ROUTE_KIND: {
				"type": "ordered_refs",
				"min_count": 2,
				"max_count": 32,
				"target_asset_ids": ["station.balance_rope_post"],
				"min_catalog_minor": BALANCE_ROPE_ROUTE_CATALOG_MINOR,
			},
		},
	},
	"station.balance_rope_post": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"fixed",
		"min_catalog_minor": 2,
		"overrides": {},
	},
	"nature.stone.bank_boulder": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"ground",
		"meadow_vegetation_blocker": true,
		"overrides": {},
	},
	"nature.stone.creek_skimmer": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"ground",
		"meadow_vegetation_blocker": true,
		"overrides": {},
	},
	"nature.stone.olive_boulder": {
		"scale_min": 0.5,
		"scale_max": 2.0,
		"terrain_contact": &"ground",
		"meadow_vegetation_blocker": true,
		"overrides": {},
	},
}

const DEFAULT_DECOR_DEFINITION: Dictionary = {
	"scale_min": 0.5,
	"scale_max": 2.0,
	"terrain_contact": &"ground",
	"min_catalog_minor": 0,
	"overrides": {},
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
	"scenery.autumn_leaf_bridge": {
		"origin": Vector3(-0.93, -0.11, -2.59),
		"size": Vector3(1.86, 0.73, 5.82),
	},
	"station.balance_beam": {
		"radius": 0.18,
	},
	"station.balance_rope": {
		"origin": Vector3(-0.10, -0.10, -0.10),
		"size": Vector3(0.20, 0.20, 0.20),
	},
	"station.balance_rope_post": {
		"origin": Vector3(-0.135, 0.0, -0.135),
		"size": Vector3(0.27, 1.58, 0.27),
	},
}

static var _asset_footprint_cache: Dictionary = {}
static var _asset_scene_cache: Dictionary = {}
static var _placement_items_cache: Array[Dictionary] = []

const ENVIRONMENT_PRESETS: Dictionary = {
	"environment.woodland": {"id": "environment.woodland"},
}


## Returns the plain-data portion required by SHWorldFormat.read_level().
## Every call returns fresh containers so a caller cannot change the registry.
static func format_catalog() -> Dictionary:
	var assets: Dictionary = {}
	for asset_id: String in ASSET_SCENE_PATHS:
		var definition := asset_definition(asset_id)
		var runtime_overrides: Dictionary = {}
		for override_name: String in definition.overrides:
			var override_rule: Dictionary = definition.overrides[override_name]
			var format_rule := {
				"type": str(override_rule.get("type", "number")),
				"min": float(override_rule.get("min", 0.0)),
				"max": float(override_rule.get("max", 0.0)),
			}
			if override_rule.has("values"):
				format_rule["values"] = override_rule.values.duplicate(true)
			if override_rule.has("min_catalog_minor"):
				format_rule["min_catalog_minor"] = int(override_rule.min_catalog_minor)
			runtime_overrides[override_name] = format_rule
		var format_definition := {
			"scale_min": definition.scale_min,
			"scale_max": definition.scale_max,
			"overrides": runtime_overrides,
		}
		if definition.has("min_catalog_minor"):
			format_definition["min_catalog_minor"] = int(definition.min_catalog_minor)
		if definition.has("feature_kinds"):
			format_definition["feature_data"] = definition.feature_kinds.duplicate(true)
		assets[asset_id] = format_definition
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
		if _asset_scene_cache.has(asset_id):
			resolved[asset_id] = _asset_scene_cache[asset_id]
			continue
		var scene_path: String = ASSET_SCENE_PATHS[asset_id]
		if not ResourceLoader.exists(scene_path, "PackedScene"):
			return {"ok": false, "code": &"missing_game_asset", "detail": "Registered scene resource is missing: %s." % scene_path}
		var resource := ResourceLoader.load(scene_path, "PackedScene") as PackedScene
		if resource == null:
			return {"ok": false, "code": &"missing_game_asset", "detail": "Registered scene resource could not be loaded: %s." % scene_path}
		_asset_scene_cache[asset_id] = resource
		resolved[asset_id] = resource
	return {"ok": true, "assets": resolved}


static func asset_ids() -> Array[String]:
	var ids: Array[String] = []
	for asset_id: String in ASSET_SCENE_PATHS:
		ids.append(asset_id)
	ids.sort()
	return ids


## Return a fresh validated-scale definition for any trusted runtime asset ID.
static func asset_definition(asset_id: String) -> Dictionary:
	if ASSET_DEFINITIONS.has(asset_id):
		return ASSET_DEFINITIONS[asset_id].duplicate(true)
	if ASSET_SCENE_PATHS.has(asset_id):
		return DEFAULT_DECOR_DEFINITION.duplicate(true)
	return {}


## Game-owned placement contact policy. Ground-attached content follows the
## sampled surface when it is placed, moved, rotated, or resized; fixed content
## keeps its saved origin height. Per-asset definitions can override decor.
static func is_terrain_attached_asset(asset_id: String) -> bool:
	var definition := asset_definition(asset_id)
	if definition.is_empty():
		return false
	return StringName(str(definition.get("terrain_contact", &"ground"))) == &"ground"


## Catalog stones suppress the procedural meadow scatter beneath their mesh.
static func is_meadow_vegetation_blocker(asset_id: String) -> bool:
	return bool(asset_definition(asset_id).get("meadow_vegetation_blocker", false))


static func asset_introduced_minor(asset_id: String) -> int:
	var definition := asset_definition(asset_id)
	return maxi(int(ASSET_INTRODUCED_MINOR.get(asset_id, 0)),
		int(definition.get("min_catalog_minor", 0)))


## Minimum world catalog marker required to read all placement data in a chunk.
## The store calls this only for new saved candidates; unchanged seeds retain
## their original bytes and marker.
static func required_catalog_minor_for_chunk(chunk: Dictionary) -> int:
	var required := 0
	for placement_value: Variant in chunk.get("placements", []):
		if not placement_value is Dictionary:
			continue
		var placement: Dictionary = placement_value
		var asset_id := str(placement.get("asset_id", ""))
		var definition := asset_definition(asset_id)
		if definition.is_empty():
			continue
		required = maxi(required, asset_introduced_minor(asset_id))
		var overrides: Dictionary = placement.get("overrides", {})
		for override_name: String in overrides:
			var override_rule: Dictionary = definition.overrides.get(override_name, {})
			required = maxi(required, int(override_rule.get("min_catalog_minor", 0)))
		var feature_data: Variant = placement.get("feature_data", {})
		if feature_data is Dictionary:
			var feature_kind := str(feature_data.get("kind", ""))
			var feature_kinds: Dictionary = definition.get("feature_kinds", {})
			var feature_rule: Dictionary = feature_kinds.get(feature_kind, {})
			required = maxi(required, int(feature_rule.get("min_catalog_minor", 0)))
	return required


## Returns curated designer presentation records with fresh dictionaries. Each
## record names a stable asset ID; paths stay exclusively in this trusted file.
static func placement_items() -> Array[Dictionary]:
	if _placement_items_cache.is_empty():
		var file := FileAccess.open(PLACEMENT_CATALOG_PATH, FileAccess.READ)
		if file == null:
			return []
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		if not parsed is Dictionary or int(parsed.get("version", 0)) != 1 \
				or not parsed.get("items", null) is Array:
			return []
		var seen_ids: Dictionary = {}
		for value: Variant in parsed.items:
			if not value is Dictionary:
				continue
			var asset_id := str(value.get("asset_id", ""))
			var category := str(value.get("category", "")).strip_edges()
			var folder := str(value.get("folder", "")).strip_edges()
			var display_name := str(value.get("name", "")).strip_edges()
			if not ASSET_SCENE_PATHS.has(asset_id) or seen_ids.has(asset_id) \
					or category.is_empty() or folder.is_empty() or display_name.is_empty():
				continue
			seen_ids[asset_id] = true
			_placement_items_cache.append({
				"asset_id": asset_id,
				"category": category,
				"folder": folder,
				"name": display_name,
			})
	var result: Array[Dictionary] = []
	for item: Dictionary in _placement_items_cache:
		result.append(item.duplicate(true))
	return result


## Game-owned placement bounds in asset-local metres. A balance beam runs from
## local Z 0 to -beam_length, matching its reusable feature scene.
static func footprint_local_bounds(placement: Dictionary) -> AABB:
	var asset_id := str(placement.get("asset_id", ""))
	if not ASSET_FOOTPRINTS.has(asset_id):
		return _computed_asset_footprint(asset_id)
	if asset_id == "station.balance_beam":
		var overrides: Dictionary = placement.get("overrides", {})
		var length := float(overrides.get("beam_length", 8.0))
		var radius := float(overrides.get("beam_radius", ASSET_FOOTPRINTS[asset_id].radius))
		if not is_finite(length) or length <= 0.0 \
				or not is_finite(radius) or radius <= 0.0:
			return AABB(Vector3.ZERO, Vector3(-1.0, -1.0, -1.0))
		return AABB(Vector3(-radius, -radius, -length),
			Vector3(radius * 2.0, radius * 2.0, length))
	if asset_id == "station.balance_rope":
		var route_footprint: Dictionary = ASSET_FOOTPRINTS[asset_id]
		return AABB(route_footprint.origin, route_footprint.size)
	var footprint: Dictionary = ASSET_FOOTPRINTS[asset_id]
	return AABB(footprint.origin, footprint.size)


static func _computed_asset_footprint(asset_id: String) -> AABB:
	if _asset_footprint_cache.has(asset_id):
		return _asset_footprint_cache[asset_id]
	var invalid := AABB(Vector3.ZERO, Vector3(-1.0, -1.0, -1.0))
	var scene_path: String = ASSET_SCENE_PATHS.get(asset_id, "")
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path, "PackedScene"):
		return invalid
	var packed := ResourceLoader.load(scene_path, "PackedScene") as PackedScene
	if packed == null:
		return invalid
	var instance := packed.instantiate() as Node3D
	if instance == null:
		return invalid
	var bounds := {"found": false, "minimum": Vector3(INF, INF, INF), "maximum": Vector3(-INF, -INF, -INF)}
	_collect_scene_bounds(instance, Transform3D.IDENTITY, bounds)
	instance.free()
	if not bool(bounds.found):
		_asset_footprint_cache[asset_id] = invalid
		return invalid
	var result := AABB(bounds.minimum, bounds.maximum - bounds.minimum)
	_asset_footprint_cache[asset_id] = result
	return result


static func _collect_scene_bounds(node: Node, parent_transform: Transform3D,
		bounds: Dictionary) -> void:
	var transform := parent_transform
	if node is Node3D:
		transform *= (node as Node3D).transform
	if node is GeometryInstance3D:
		var local_bounds := (node as GeometryInstance3D).get_aabb()
		if local_bounds.size.x > 0.0 and local_bounds.size.y > 0.0 and local_bounds.size.z > 0.0:
			var local_min := local_bounds.position
			var local_max := local_bounds.position + local_bounds.size
			for x_index in 2:
				for y_index in 2:
					for z_index in 2:
						var corner := Vector3(
							local_min.x if x_index == 0 else local_max.x,
							local_min.y if y_index == 0 else local_max.y,
							local_min.z if z_index == 0 else local_max.z
						)
						var point := transform * corner
						bounds["minimum"].x = minf(bounds.minimum.x, point.x)
						bounds["minimum"].y = minf(bounds.minimum.y, point.y)
						bounds["minimum"].z = minf(bounds.minimum.z, point.z)
						bounds["maximum"].x = maxf(bounds.maximum.x, point.x)
						bounds["maximum"].y = maxf(bounds.maximum.y, point.y)
						bounds["maximum"].z = maxf(bounds.maximum.z, point.z)
						bounds["found"] = true
	for child: Node in node.get_children():
		_collect_scene_bounds(child, transform, bounds)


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
	if not validate_terrain_palette(terrain_assets):
		return {"ok": false, "code": &"missing_environment_asset", "detail": "Woodland terrain texture IDs do not match the registered paint palette."}
	return {
		"ok": true,
		"code": &"ok",
		"resources": {
			"terrain_assets": terrain_assets,
			"terrain_material": terrain_material,
		},
	}


## Chibi's loader policy accepts only its five named Terrain3D texture slots.
static func validate_terrain_palette(terrain_assets: Object) -> bool:
	if not is_instance_valid(terrain_assets):
		return false
	var texture_list: Variant = terrain_assets.get("texture_list")
	if not texture_list is Array or texture_list.size() != TERRAIN_TEXTURE_NAMES.size():
		return false
	for texture_id in TERRAIN_TEXTURE_NAMES.size():
		var texture: Variant = texture_list[texture_id]
		if texture == null or str(texture.get("name")) != TERRAIN_TEXTURE_NAMES[texture_id]:
			return false
	return true


## Validates packed fields at every content boundary, including an initial open.
static func validate_terrain_control_samples(chunks: Dictionary) -> bool:
	for chunk_variant: Variant in chunks.values():
		if not chunk_variant is Dictionary or not chunk_variant.has("control_samples_u32"):
			continue
		var controls: Variant = chunk_variant.control_samples_u32
		if not controls is Array or controls.size() != 4096:
			return false
		for word_variant: Variant in controls:
			var word := int(word_variant)
			var base_id := (word >> 27) & 0x1F
			var overlay_id := (word >> 22) & 0x1F
			if base_id >= TERRAIN_TEXTURE_NAMES.size() \
					or overlay_id >= TERRAIN_TEXTURE_NAMES.size():
				return false
	return true
