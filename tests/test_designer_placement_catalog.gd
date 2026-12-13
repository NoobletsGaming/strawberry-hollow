extends "res://tests/sandboxed_test.gd"

const Catalog := preload("res://features/world_loading/authored_world_catalog.gd")
const SettingsScript := preload("res://settings/game_settings.gd")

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
	_check(categories.has("Nature") and categories.has("Stones & Moss")
		and categories.has("Lantern Garden"),
		"the catalog exposes Nature, Stones & Moss, and Lantern Garden")
	_check(folders.has("Trees") and folders.has("Flowers") and folders.has("Plants"),
		"Nature includes browsable tree, flower, and plant folders")
	_check(stable_ids.has("nature.tree.ancient_oak"),
		"Nature includes a complete single-item ancient oak")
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
	]}) == Catalog.CATALOG_MINOR,
		"new curated asset IDs declare their required saved catalog marker")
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
