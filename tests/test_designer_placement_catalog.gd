extends "res://tests/sandboxed_test.gd"

const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")
const SettingsScript := preload("res://settings/game_settings.gd")
const MIGRATED_RANDOM_YAW_ASSETS := [
	"nature.flower.arching_bellflowers",
	"nature.flower.bellflower_arch",
	"nature.flower.mixed_bellflowers",
	"nature.flower.rounded_blossoms",
	"nature.flower.painted_mixed",
	"nature.flower.painted_violets",
	"nature.flower.painted_woodland",
	"nature.flower.violet_tussock",
	"nature.flower.woodland_blossoms",
	"nature.flower.lotus",
	"nature.flower.forest_cluster",
	"nature.flower.wildflower_sprout",
	"nature.flower.valley_bellflowers",
	"nature.plant.arch_tuft",
	"nature.plant.clover",
	"nature.plant.satin_grass",
	"nature.plant.leaf_shrub",
	"nature.plant.painted_clover",
	"nature.plant.painted_shrub",
	"nature.plant.clover_patch",
	"nature.plant.strawberry",
	"nature.plant.strawberry_v2",
	"nature.plant.crossing_strawberry",
	"nature.plant.valley_strawberry",
	"nature.stone.bank_boulder",
	"nature.stone.creek_skimmer",
	"nature.stone.olive_boulder",
	"nature.moss.creek_bank",
	"nature.moss.olive_mound",
	"nature.moss.trail_mound",
]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var catalog_items := Catalog.placement_items()
	_check(catalog_items.size() >= 30,
		"the curated catalog contains a useful multi-folder woodland assortment")
	var categories: Dictionary = {}
	var folders: Dictionary = {}
	var stable_ids: Dictionary = {}
	var asset_paths: Dictionary = {}
	var random_yaw_assets: Dictionary = {}
	for item: Dictionary in catalog_items:
		var asset_id := str(item.get("asset_id", ""))
		categories[str(item.get("category", ""))] = true
		folders[str(item.get("folder", ""))] = true
		_check(not stable_ids.has(asset_id) and not asset_id.contains("/"),
			"catalog presentation uses unique stable IDs instead of asset paths")
		stable_ids[asset_id] = true
		var scene_result := Catalog.resolve_asset_scenes([asset_id])
		_check(bool(scene_result.get("ok", false))
			and scene_result.get("assets", {}).get(asset_id) is PackedScene,
			"catalog ID resolves through the trusted game registry: %s" % asset_id)
		var scene_path: String = Catalog.ASSET_SCENE_PATHS.get(asset_id, "")
		_check(not asset_paths.has(scene_path),
			"catalog entries reuse distinct existing assets without duplicate cards: %s" % asset_id)
		asset_paths[scene_path] = asset_id
		if bool(item.get("placement_defaults", {}).get("random_yaw", false)):
			random_yaw_assets[asset_id] = true
	_check(categories.has("Nature") and categories.has("Stones & Moss")
		and categories.has("Lantern Garden"),
		"the catalog exposes Nature, Stones & Moss, and Lantern Garden")
	_check(folders.has("Trees") and folders.has("Flowers") and folders.has("Plants"),
		"Nature includes browsable tree, flower, and plant folders")
	_check(stable_ids.has("nature.tree.ancient_oak"),
		"Nature includes a complete single-item ancient oak")
	var expected_migration_paths := {
		"nature.flower.valley_bellflowers": "res://assets/environment/woodland/valley_flora/valley_bellflowers.glb",
		"scenery.lotus_step": "res://assets/environment/woodland/valley_lotus/lotus_step.glb",
		"scenery.raised_meadow": "res://features/vegetation/raised_meadow/raised_meadow.tscn",
		"scenery.fungus_block": "res://features/vegetation/fungus_block/fungus_block.tscn",
		"station.moving_platform": "res://features/stations/moving_platform/translating_platform.tscn",
		"station.rotating_grip": "res://features/stations/rotating_grip/rotating_grip.tscn",
	}
	for asset_id: String in expected_migration_paths:
		_check(stable_ids.has(asset_id)
			and Catalog.ASSET_SCENE_PATHS.get(asset_id, "") == expected_migration_paths[asset_id],
			"migration card points at the existing shared asset: %s" % asset_id)
	for asset_id: String in MIGRATED_RANDOM_YAW_ASSETS:
		_check(random_yaw_assets.has(asset_id),
			"migrated random-yaw card keeps its one-time default: %s" % asset_id)
	var seeded_yaw := Catalog.default_placement_rotation("nature.flower.valley_bellflowers", 173)
	var same_seed_yaw := Catalog.default_placement_rotation("nature.flower.valley_bellflowers", 173)
	_check(_rotations_match(seeded_yaw, same_seed_yaw)
		and absf(seeded_yaw.dot(Quaternion.IDENTITY)) < 0.999,
		"a random-yaw selection produces a repeatable nonzero quaternion")
	_check(_rotations_match(
		Catalog.default_placement_rotation("scenery.autumn_leaf_bridge", 173),
		Quaternion.IDENTITY)
		and _rotations_match(Catalog.default_placement_rotation("scenery.lotus_step", 173),
			Quaternion.IDENTITY),
		"the bridge and Lotus Step keep their authored orientations")
	seed(173)
	var expected_next_random := randf()
	seed(173)
	Catalog.default_placement_rotation("nature.flower.valley_bellflowers", 173)
	_check(is_equal_approx(randf(), expected_next_random),
		"seeded yaw selection does not advance the global random stream")
	_check(Catalog.CATALOG_MINOR == 5
		and Catalog.asset_introduced_minor("nature.flower.valley_bellflowers") == 4
		and Catalog.asset_introduced_minor("scenery.lotus_step") == 4
		and Catalog.asset_introduced_minor("scenery.raised_meadow") == 4
		and Catalog.asset_introduced_minor("station.moving_platform") == 4
		and Catalog.asset_introduced_minor("station.rotating_grip") == 4,
		"existing stable asset IDs retain catalog minor four")
	var format_assets: Dictionary = Catalog.format_catalog().assets
	var grass_definition: Dictionary = Catalog.asset_definition(Catalog.GRASS_PATCH_ID)
	_check(Catalog.asset_introduced_minor(Catalog.GRASS_PATCH_ID) == 5
		and int(format_assets[Catalog.GRASS_PATCH_ID].min_catalog_minor) == 5
		and grass_definition.scale_min == 1.0 and grass_definition.scale_max == 1.0,
		"internal grass records require catalog minor five and fixed scale")
	_check(grass_definition.overrides.size() == 8
		and grass_definition.overrides.has("mask0") and grass_definition.overrides.has("mask3")
		and grass_definition.overrides.has("seed") and grass_definition.overrides.has("density")
		and grass_definition.overrides.has("player") and grass_definition.overrides.has("wind"),
		"grass format exposes the eight numeric brush fields")
	_check(not stable_ids.has(Catalog.GRASS_PATCH_ID)
		and not Catalog.ASSET_SCENE_PATHS.has(Catalog.GRASS_PATCH_ID)
		and not Catalog.resolve_asset_scenes([Catalog.GRASS_PATCH_ID]).assets.has(Catalog.GRASS_PATCH_ID),
		"internal grass cannot be placed or loaded as a generic scene")
	_check(Catalog.required_catalog_minor_for_chunk({"placements": [
		{"asset_id": Catalog.GRASS_PATCH_ID, "overrides": {}},
	]}) == 5, "grass promotes the required catalog minor")
	var new_asset_ids := ["nature.flower.valley_bellflowers", "scenery.lotus_step",
		"scenery.raised_meadow", "station.moving_platform", "station.rotating_grip"]
	for asset_id: String in new_asset_ids:
		_check(int(format_assets.get(asset_id, {}).get("min_catalog_minor", -1)) == 4
			and Catalog.required_catalog_minor_for_chunk({"placements": [
				{"asset_id": asset_id, "overrides": {}},
			]}) == 4,
			"format and save paths require the new ID's introduced minor: %s" % asset_id)
	_check(Catalog.asset_introduced_minor("scenery.fungus_block") == 0,
		"the existing Fungus Block stable ID keeps its minimum reader version")
	_check(Catalog.is_foliage_brush_asset("nature.flower.valley_bellflowers"),
		"Valley Bellflowers joins the explicit ground-scale foliage brush allowlist")
	for asset_id: String in ["scenery.raised_meadow", "station.moving_platform",
			"station.rotating_grip"]:
		var definition := Catalog.asset_definition(asset_id)
		_check(float(definition.get("scale_min", 0.0)) == 1.0
			and float(definition.get("scale_max", 0.0)) == 1.0,
			"animated or composite collision fixture stays at scale 1.0: %s" % asset_id)
	var lotus_scene := Catalog.resolve_asset_scenes(["scenery.lotus_step"])
	var lotus_packed: PackedScene = lotus_scene.get("assets", {}).get("scenery.lotus_step") as PackedScene
	var lotus_instance := lotus_packed.instantiate() as Node3D if lotus_packed != null else null
	var lotus_has_collision := lotus_instance is CollisionObject3D \
		or (lotus_instance != null
		and not lotus_instance.find_children("*", "CollisionObject3D", true, false).is_empty())
	_check(lotus_instance != null and not lotus_has_collision,
		"Lotus Step keeps the imported visual-only mesh without adding collision")
	if lotus_instance != null:
		lotus_instance.free()
	var tree_bounds := Catalog.footprint_local_bounds({
		"asset_id": "nature.tree.ancient_oak", "overrides": {},
	})
	_check(tree_bounds.size.x >= 8.0 and tree_bounds.size.x <= 12.0
		and tree_bounds.size.z >= 8.0 and tree_bounds.size.z <= 12.0,
		"the complete oak has a garden-scale footprint of roughly 8–12 metres: %s" % tree_bounds.size)
	_check(Catalog.is_terrain_attached_asset("nature.tree.ancient_oak")
		and Catalog.is_terrain_attached_asset("nature.flower.lotus")
		and not Catalog.is_terrain_attached_asset("station.balance_beam"),
		"contact policy grounds nature and keeps the beam origin fixed")
	for stone_asset_id: String in [
		"nature.stone.bank_boulder", "nature.stone.creek_skimmer",
		"nature.stone.olive_boulder",
	]:
		_check(Catalog.is_meadow_vegetation_blocker(stone_asset_id),
			"catalog stone blocks meadow vegetation: %s" % stone_asset_id)
	_check(not Catalog.is_meadow_vegetation_blocker("nature.flower.lotus"),
		"non-stone decor does not suppress the meadow scatter")
	_check(Catalog.required_catalog_minor_for_chunk({"placements": [
		{"asset_id": "scenery.fungus_block", "overrides": {}},
	]}) == 0, "legacy catalog assets remain valid at minor zero")
	_check(Catalog.required_catalog_minor_for_chunk({"placements": [
		{"asset_id": "nature.tree.ancient_oak", "overrides": {}},
	]}) == 1,
		"the existing ancient oak keeps its historical catalog minor one marker")
	await _check_favorites()
	print("Designer placement catalog: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures else 0)


func _check_favorites() -> void:
	var settings := root.get_node_or_null("GameSettings")		as SettingsScript
	if settings == null:
		_check(false, "GameSettings is available for local catalog favorites")
		return
	var settings_path := "user://designer-placement-%d.json" % OS.get_process_id()
	settings.settings_path_override = settings_path
	_check(settings.set_designer_placement_favorites([
		"garden.bench", "nature.flower.lotus", "garden.bench",
		"../../secret.tscn", "",
	]), "favorites update accepts stable catalog IDs only")
	_check(settings.get_designer_placement_favorites() == [
		"garden.bench", "nature.flower.lotus",
	], "favorites are unique and returned in a stable local order")
	settings.settings_path_override = ""
	settings.settings_path_override = settings_path
	_check(settings.get_designer_placement_favorites() == [
		"garden.bench", "nature.flower.lotus",
	], "favorites persist in app settings and reload independently of world data")
	settings.settings_path_override = ""
	for suffix: String in ["", ".bak", ".tmp"]:
		var path := ProjectSettings.globalize_path(settings_path + suffix)
		if FileAccess.file_exists(settings_path + suffix):
			DirAccess.remove_absolute(path)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)


func _rotations_match(left: Quaternion, right: Quaternion) -> bool:
	return absf(absf(left.normalized().dot(right.normalized())) - 1.0) < 0.00001
