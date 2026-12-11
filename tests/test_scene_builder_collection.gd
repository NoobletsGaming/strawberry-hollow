extends SceneTree

const COLLECTION_NAMES_PATH := "res://Data/scene_builder/collection_names.tres"
const DATABASE_PATH := "res://Data/scene_builder/scene_builder_database.tres"
const BALANCE_BEAM_ITEM_PATH := "res://Data/scene_builder/items/first_steps_balance_beam_item.tscn"
const BALANCE_BEAM_ITEM_UID := "uid://v6q3k2m4n5j0a"
const RUNNER_SCENE_PATH := "res://features/runner/chibi_runner.tscn"
const PLACEMENT_ACTION := preload("res://addons/scene_builder/scene_builder_placement.gd")
const WOODLAND_PATH := "res://assets/environment/woodland/"
const TERRAIN_AND_STONE := "Terrain & Stone"
const ENVIRONMENT_COLLECTIONS := ["Architecture", "Flora", "Furniture & Props", TERRAIN_AND_STONE]
const EXPECTED_FIRST_STEPS_COLLECTIONS := ["Gameplay"]
const EXPECTED_COLLECTIONS := ["Architecture", "Flora", "Furniture & Props", TERRAIN_AND_STONE, "Gameplay"]
const WATER_ITEMS := {
	"Still Water": ["Still Water", "res://Data/scene_builder/items/still_water.tscn"],
	"Rooftop Pool": ["Rooftop Pool Fixture - Open Area", "res://levels/rooftop_gym/stations/chibi_pool.tscn"],
}
const RETIRED_UIDS := ["uid://rihffoda2jl4", "uid://cq4b5fuymwnaq", "uid://cpfeltk6m3jnn"]
const LEGACY_SCENERY := {
	"Architecture": ["Autumn Leaf Bridge", "Lotus Step"],
	"Flora": [
		"Crossing Arching Bellflowers", "Mixed Bellflower Cluster", "Valley Bellflowers",
		"Crossing Rounded Blossoms", "Painted Mixed Blooms", "Painted Violets", "Painted Woodland Blooms",
		"Violet Tussock", "Woodland Blossoms", "Lotus Bloom", "Forest Flower Cluster", "Wildflower Sprout",
		"Bellflower Arch", "Floating Petals", "Bank Arch Tuft", "Bank Clover", "Bank Satin Grass",
		"Valley Leaf Shrub", "Painted Clover", "Painted Shrub", "Clover Patch", "Forest Strawberry Plant",
		"Forest Strawberry Plant - V2", "Crossing Dimpled Strawberry", "Valley Strawberry",
	],
	"Terrain & Stone": [
		"Moss Boulder - Bank Boulder", "Moss Boulder - Creek Skimmer", "Moss Boulder - Olive Cushion",
		"Moss Mound - Creek Bank Mat", "Moss Mound - Olive Cushion", "Moss Mound - Trail Cushion",
	],
}
const LEGACY_FLOWER_ITEMS := [
	"Crossing Arching Bellflowers", "Mixed Bellflower Cluster", "Valley Bellflowers",
	"Crossing Rounded Blossoms", "Painted Mixed Blooms", "Painted Violets", "Painted Woodland Blooms",
	"Violet Tussock", "Woodland Blossoms", "Lotus Bloom", "Forest Flower Cluster", "Wildflower Sprout",
	"Bellflower Arch", "Floating Petals",
]
const LEGACY_SOFT_PLANT_ITEMS := [
	"Bank Arch Tuft", "Bank Clover", "Bank Satin Grass", "Valley Leaf Shrub", "Painted Clover",
	"Painted Shrub", "Clover Patch",
]
const LEGACY_STRAWBERRY_ITEMS := [
	"Forest Strawberry Plant", "Forest Strawberry Plant - V2", "Crossing Dimpled Strawberry", "Valley Strawberry",
]
const FIXED_ORIENTATION_ITEMS := ["Autumn Leaf Bridge", "Lotus Step"]
const LEGACY_UIDS := {
	"Moss Boulder - Bank Boulder": "uid://mgwgd511ppvh",
	"Moss Boulder - Creek Skimmer": "uid://bpu75s7h4cigq",
	"Moss Boulder - Olive Cushion": "uid://b3qleuhl6uwqj",
	"Moss Mound - Creek Bank Mat": "uid://w25cs5ytwrv1",
	"Moss Mound - Olive Cushion": "uid://opacde6pig3x",
	"Moss Mound - Trail Cushion": "uid://hawdtiuek1b4",
	"Crossing Arching Bellflowers": "uid://dd7nxawgjobiv",
	"Mixed Bellflower Cluster": "uid://cccu0v806qwdl",
	"Valley Bellflowers": "uid://sv56xsyrpos",
	"Crossing Rounded Blossoms": "uid://c7qva6ojxdm2a",
	"Painted Mixed Blooms": "uid://dajs17n2h1q0i",
	"Painted Violets": "uid://c5ly3xe8ckgbg",
	"Painted Woodland Blooms": "uid://b8m8tmy2ef1k7",
	"Violet Tussock": "uid://orhnos6xhgly",
	"Woodland Blossoms": "uid://b3sx6t25sx00o",
	"Lotus Bloom": "uid://ubahp2npxew0",
	"Forest Flower Cluster": "uid://cbs4kucllkreo",
	"Wildflower Sprout": "uid://1behhse3sij5",
	"Bellflower Arch": "uid://8f5jqrqfjs1u",
	"Floating Petals": "uid://bl7yt3pfguifh",
	"Bank Arch Tuft": "uid://blskyy47a2ieq",
	"Bank Clover": "uid://lwc53d1c041n",
	"Bank Satin Grass": "uid://cnxxcfb4m4g80",
	"Valley Leaf Shrub": "uid://c0hfh4tf4be86",
	"Painted Clover": "uid://d1xog2t41sly7",
	"Painted Shrub": "uid://bgshtsyw3vvnu",
	"Clover Patch": "uid://cx0gresgxo3d5",
	"Autumn Leaf Bridge": "uid://cp4khtods40ho",
	"Lotus Step": "uid://bcxql234n3tu4",
	"Forest Strawberry Plant": "uid://dcy5w0rmdfvsw",
	"Forest Strawberry Plant - V2": "uid://lewtrtf0incs",
	"Crossing Dimpled Strawberry": "uid://c4oc2k62kamho",
	"Valley Strawberry": "uid://b735dghdhqa7r",
}
const BATCH_CANONICAL_PATHS := {
	"Architecture": [
		"res://assets/environment/grove_props/bumbleburrow_door_balcony.glb",
		"res://assets/environment/grove_props/curved_woodland_footbridge.glb",
		"res://assets/environment/grove_props/dew_spiderweb_ladder.glb",
		"res://assets/environment/grove_props/door_frame.glb",
		"res://assets/temp_placeholder/handoff_starter/fence_bay.glb",
		"res://assets/temp_placeholder/handoff_starter/fence_post.glb",
		"res://assets/environment/grove_props/garden_archway_trellis.glb",
		"res://assets/environment/woodland/grove_flora/leaf_shelter.glb",
		"res://assets/environment/grove_props/lotus_pavilion_window.glb",
		"res://assets/environment/grove_props/pitcher_plant_tunnel.glb",
		"res://assets/environment/grove_props/room_floor.glb",
		"res://assets/environment/grove_props/root_shelf_fungus_staircase.glb",
	],
	"Flora": [
		"res://assets/environment/woodland/grove_flora/bell_cup_dress_a.glb",
		"res://assets/environment/woodland/grove_flora/bell_cup_dress_b.glb",
		"res://assets/environment/woodland/grove_flora/bell_cup_hero.glb",
		"res://assets/environment/woodland/grove_flora/berry_reveal_plant.glb",
		"res://assets/environment/woodland/grove_flora/blueberry_bramble.glb",
		"res://assets/environment/woodland/grove_flora/blueberry_bush.glb",
		"res://assets/environment/woodland/grove_flora/buttercup.glb",
		"res://assets/environment/woodland/grove_flora/carpet_chickweed.glb",
		"res://assets/environment/woodland/grove_flora/carpet_clover_chickweed.glb",
		"res://assets/environment/woodland/grove_flora/clover_compact_trio.glb",
		"res://assets/environment/woodland/grove_flora/clover_overlapping_duo.glb",
		"res://assets/environment/woodland/grove_flora/clover_single_umbrella.glb",
		"res://assets/environment/woodland/grove_flora/creeping_moss_lichen_apron.glb",
		"res://assets/environment/woodland/grove_flora/curly_woodland_fern.glb",
		"res://features/building/items/daisy_plug/daisy_plug.tscn",
		"res://assets/environment/woodland/grove_flora/dandelion_wilted_bloom.glb",
		"res://assets/environment/woodland/grove_flora/empty_acorn_cap.glb",
		"res://assets/environment/woodland/grove_flora/fallen_blossom_bowl.glb",
		"res://assets/environment/woodland/grove_flora/folded_dew_leaf.glb",
		"res://assets/environment/woodland/grove_flora/foxglove_sprig.glb",
		"res://assets/environment/woodland/grove_flora/fungi_broad_cap.glb",
		"res://assets/environment/woodland/grove_flora/fungi_button.glb",
		"res://assets/environment/woodland/grove_flora/grass_seed_head.glb",
		"res://assets/environment/woodland/grove_flora/grass_short_turf.glb",
		"res://assets/environment/woodland/grove_flora/green_acorn.glb",
		"res://assets/environment/woodland/grove_flora/ground_daisy.glb",
		"res://features/building/items/lavender_plug/lavender_plug.tscn",
		"res://assets/environment/woodland/grove_flora/log_hugger_moss_lichen.glb",
		"res://assets/environment/woodland/grove_flora/loose_berry_settled.glb",
		"res://assets/environment/woodland/grove_flora/loose_berry.glb",
		"res://assets/environment/woodland/life_oak/low_tassel_limb.glb",
		"res://assets/environment/woodland/grove_flora/oak_leaf_curled.glb",
		"res://assets/environment/woodland/grove_flora/oak_leaf_flat.glb",
		"res://assets/environment/woodland/grove_flora/open_pinecone.glb",
		"res://assets/environment/woodland/grove_flora/pocket_birth_bud.glb",
		"res://assets/environment/woodland/grove_flora/red_berry_bramble.glb",
		"res://assets/environment/woodland/life_oak/shelf_cap_moss_g.glb",
		"res://assets/environment/woodland/grove_flora/strawberry_runner.glb",
		"res://assets/environment/woodland/grove_flora/tall_harebell.glb",
		"res://assets/environment/woodland/grove_flora/tall_lavender_foxglove.glb",
		"res://assets/environment/woodland/grove_flora/tall_pink_foxglove.glb",
		"res://assets/environment/woodland/grove_flora/tassel_brushed.glb",
		"res://assets/environment/woodland/grove_flora/tassel_cluster_a.glb",
		"res://assets/environment/woodland/grove_flora/tassel_cluster_b.glb",
		"res://assets/environment/woodland/grove_flora/torso_seed.glb",
		"res://assets/environment/woodland/grove_flora/violet_sprig.glb",
	],
	"Furniture & Props": [
		"res://assets/environment/grove_props/acorn_cup_chipped.glb",
	],
	"Terrain & Stone": [
		"res://assets/environment/woodland/life_oak/approach_ramp_f.glb",
		"res://assets/environment/woodland/forest/balanced_pebble_cairn.glb",
		"res://levels/first_steps/climb/bark_climb_corner.tscn",
		"res://assets/environment/woodland/grove_flora/boundary_litter.glb",
		"res://assets/environment/woodland/life_oak/bridge_origin_tail.glb",
		"res://assets/environment/woodland/life_oak/buttress_east.glb",
		"res://assets/environment/woodland/life_oak/buttress_west.glb",
		"res://assets/environment/woodland/life_oak/climb_apron.glb",
		"res://assets/environment/woodland/life_oak/crest_and_arch.glb",
		"res://assets/environment/woodland/forest/curved_fallen_branch.glb",
		"res://assets/environment/woodland/life_oak/distant_trunk_b.glb",
		"res://assets/environment/woodland/life_oak/distant_trunk_c.glb",
		"res://assets/environment/woodland/forest/hollow_mossy_birch_log.glb",
		"res://assets/environment/woodland/forest/leaf_relief_stepping_stone.glb",
		"res://assets/environment/woodland/valley_cliffs/mossy_creek_boulder.glb",
		"res://assets/environment/woodland/life_oak/return_ridge_g_to_e.glb",
		"res://assets/environment/woodland/forest/short_split_log.glb",
		"res://assets/environment/woodland/forest/tied_twig_waystone.glb",
		"res://assets/environment/woodland/forest/twig_and_pebble_cairn.glb",
		"res://assets/environment/woodland/life_oak/water_root.glb",
	],
}
const WOODLAND_VARIANTS := {
	"Moss Boulder - Creek Skimmer": "boulder_variants/creek_skimmer.glb",
	"Moss Boulder - Olive Cushion": "boulder_variants/olive_cushion.glb",
	"Moss Boulder - Bank Boulder": "boulder_variants/bank_boulder.glb",
	"Moss Mound - Trail Cushion": "mound_variants/trail_cushion.glb",
	"Moss Mound - Olive Cushion": "mound_variants/olive_cushion.glb",
	"Moss Mound - Creek Bank Mat": "mound_variants/creek_bank_mat.glb",
}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var names = load(COLLECTION_NAMES_PATH)
	_assert(names != null, "collection names resource loads")
	if names == null:
		quit(1)
		return
	_assert(names.palette_name_1 == "First Steps", "the gameplay palette keeps its First Steps name")
	_assert(names.palette_name_2 == "Water", "the water items keep their Water palette")
	_assert(names.palette_name_3 == "Environment", "shared scenery has an Environment palette")
	for index in EXPECTED_FIRST_STEPS_COLLECTIONS.size():
		var category: String = EXPECTED_FIRST_STEPS_COLLECTIONS[index]
		_assert(names.get("name_%02d" % (index + 1)) == category, "%s remains visible in First Steps" % category)
	for index in ENVIRONMENT_COLLECTIONS.size():
		var category: String = ENVIRONMENT_COLLECTIONS[index]
		_assert(names.get("p3_name_%02d" % (index + 1)) == category, "%s is visible in Environment" % category)

	var database := load(DATABASE_PATH) as SceneBuilderDatabase
	_assert(database != null, "scene builder database loads")
	if database == null:
		quit(1)
		return
	_assert(database.get_collection_names().size() == EXPECTED_COLLECTIONS.size() + WATER_ITEMS.size(),
		"Scene Builder has the Environment, First Steps, and Water collections")
	for category: String in ENVIRONMENT_COLLECTIONS:
		_assert(database.has_collection(category), "%s has placeable items" % category)
	for category: String in EXPECTED_FIRST_STEPS_COLLECTIONS:
		_assert(database.has_collection(category), "%s has placeable items" % category)
	for retired_collection: String in ["Stones & Moss", "Flowers", "Plants & Leaves", "Strawberries"]:
		_assert(not database.has_collection(retired_collection), "%s no longer appears as a palette collection" % retired_collection)
	_assert(not database.has_collection("Trees"), "the imported Trees collection is retired")
	var water_categories := WATER_ITEMS.keys()
	for index in water_categories.size():
		var category: String = water_categories[index]
		var item_name: String = WATER_ITEMS[category][0]
		var item_data := database.get_item(category, item_name)
		var uid := ResourceUID.text_to_id(item_data.get("uid", ""))
		_assert(names.get("p2_name_%02d" % (index + 1)) == category, "%s is visible in the Water palette" % category)
		_assert(database.has_item(category, item_name) and ResourceUID.has_id(uid)
			and ResourceUID.get_id_path(uid) == WATER_ITEMS[category][1], "%s points to its own placeable scene" % item_name)
		_assert(_has_fixed_placement(item_data), "%s keeps its original Water placement settings" % item_name)
	_assert(database.get_item_names(TERRAIN_AND_STONE).size() >= WOODLAND_VARIANTS.size(),
		"all six approved moss variants remain available in Terrain & Stone")
	for item_name in WOODLAND_VARIANTS:
		var item_data: Dictionary = database.get_item(TERRAIN_AND_STONE, item_name)
		var uid_id := ResourceUID.text_to_id(item_data.get("uid", ""))
		var expected_path := WOODLAND_PATH.path_join(WOODLAND_VARIANTS[item_name])
		_assert(ResourceUID.has_id(uid_id) and ResourceUID.get_id_path(uid_id) == expected_path,
			"%s points to its own imported scene" % item_name)
	for category: String in LEGACY_SCENERY:
		for item_name: String in LEGACY_SCENERY[category]:
			var item_data: Dictionary = database.get_item(category, item_name)
			_assert(not item_data.is_empty(), "%s remains in %s" % [item_name, category])
			_assert(item_data.get("uid", "") == LEGACY_UIDS[item_name], "%s keeps its original resource UID" % item_name)
			var rotates := not FIXED_ORIENTATION_ITEMS.has(item_name)
			_assert(bool(item_data.get("use_random_rotation", false)) == rotates
				and is_equal_approx(float(item_data.get("random_rot_x", -1.0)), 0.0)
				and is_equal_approx(float(item_data.get("random_rot_y", -1.0)), 360.0 if rotates else 0.0)
				and is_equal_approx(float(item_data.get("random_rot_z", -1.0)), 0.0),
				"%s keeps its original yaw placement behavior" % item_name)
			_assert(not bool(item_data.get("use_random_scale", true))
				and is_equal_approx(float(item_data.get("random_scale_min", -1.0)), 1.0)
				and is_equal_approx(float(item_data.get("random_scale_max", -1.0)), 1.0)
				and not bool(item_data.get("use_random_vertical_offset", true))
				and is_zero_approx(float(item_data.get("random_offset_y_min", -1.0)))
				and is_zero_approx(float(item_data.get("random_offset_y_max", -1.0))),
				"%s keeps its original scale and offset settings" % item_name)
	for item_name: String in ["Balance Rope Post", "Balance Beam", "Raised Meadow", "Fungus Block"]:
		_assert(_has_fixed_placement(database.get_item("Gameplay", item_name)),
			"%s keeps its original Gameplay placement settings" % item_name)
	_assert(database.has_item("Gameplay", "Balance Beam"), "existing balance beam is in the collection")
	_assert(database.get_item("Gameplay", "Balance Beam").get("uid", "") == BALANCE_BEAM_ITEM_UID,
		"beam preview UID matches its scene")

	var seen_uids := {}
	var seen_paths := {}
	for collection_name in database.get_collection_names():
		for item_name in database.get_item_names(collection_name):
			var item_data: Dictionary = database.get_item(collection_name, item_name)
			var uid: String = item_data.get("uid", "")
			_assert(not seen_uids.has(uid), "%s/%s uses a unique UID" % [collection_name, item_name])
			seen_uids[uid] = true
			var uid_id := ResourceUID.text_to_id(uid)
			_assert(ResourceUID.has_id(uid_id), "%s/%s has a registered resource UID" % [collection_name, item_name])
			if not ResourceUID.has_id(uid_id):
				continue
			var item_path := ResourceUID.get_id_path(uid_id)
			_assert(not seen_paths.has(item_path), "%s/%s is the only catalog registration for %s" % [collection_name, item_name, item_path])
			seen_paths[item_path] = true
			var packed := load(item_path) as PackedScene
			_assert(packed != null, "%s/%s points to a PackedScene" % [collection_name, item_name])
			if packed:
				var instance := packed.instantiate()
				_assert(instance is Node3D, "%s/%s has a Node3D root" % [collection_name, item_name])
				if LEGACY_STRAWBERRY_ITEMS.has(item_name):
					_assert(instance.find_children("*", "CollisionObject3D", true, false).is_empty(),
						"%s is decorative scenery" % item_name)
				if collection_name == "Still Water":
					_assert(instance is WaterBody3D and instance.river_placement_path.is_empty(),
						"Still Water instances the shared flat water body")
				if collection_name == "Rooftop Pool":
					_assert(instance is ChibiPool and not instance.fit_existing_deck and not instance.underwater_east_opening,
						"The standalone rooftop pool has sealed sides and leaves host decks intact")
				instance.free()
	var expected_batch_count := 0
	var resolved_batch_count := 0
	for family: String in BATCH_CANONICAL_PATHS:
		for canonical_path: String in BATCH_CANONICAL_PATHS[family]:
			expected_batch_count += 1
			var family_matches := 0
			for item_name: String in database.get_item_names(family):
				var item_data: Dictionary = database.get_item(family, item_name)
				var uid_id := ResourceUID.text_to_id(item_data.get("uid", ""))
				if ResourceUID.has_id(uid_id) and ResourceUID.get_id_path(uid_id) == canonical_path:
					family_matches += 1
			_assert(family_matches == 1, "%s registers %s exactly once" % [family, canonical_path])
			if seen_paths.has(canonical_path):
				resolved_batch_count += 1
			_assert(seen_paths.has(canonical_path), "%s resolves to a registered catalog resource" % canonical_path)
	_assert(expected_batch_count == 79 and resolved_batch_count == 79,
		"all 79 optimized models have one resolvable canonical catalog entry")
	for retired_uid: String in RETIRED_UIDS:
		_assert(not seen_uids.has(retired_uid), "retired scene %s stays out of the catalog" % retired_uid)

	_verify_mound_placement_reopens(database)
	await _verify_tuning_survives_reopen(load(BALANCE_BEAM_ITEM_PATH) as PackedScene)
	_verify_placement_undo_redo()
	await _exercise_placed_balance_beam()

	quit(0 if _failure_count == 0 else 1)


var _failure_count := 0


func _assert(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failure_count += 1
		push_error("FAIL: " + message)


func _has_fixed_placement(item_data: Dictionary) -> bool:
	return (
		not bool(item_data.get("use_random_vertical_offset", true))
		and not bool(item_data.get("use_random_rotation", true))
		and not bool(item_data.get("use_random_scale", true))
		and is_zero_approx(float(item_data.get("random_offset_y_min", -1.0)))
		and is_zero_approx(float(item_data.get("random_offset_y_max", -1.0)))
		and is_zero_approx(float(item_data.get("random_rot_x", -1.0)))
		and is_zero_approx(float(item_data.get("random_rot_y", -1.0)))
		and is_zero_approx(float(item_data.get("random_rot_z", -1.0)))
		and is_equal_approx(float(item_data.get("random_scale_min", -1.0)), 1.0)
		and is_equal_approx(float(item_data.get("random_scale_max", -1.0)), 1.0)
	)


func _verify_mound_placement_reopens(database: SceneBuilderDatabase) -> void:
	var scene_owner := Node3D.new()
	root.add_child(scene_owner)
	var manager := UndoRedo.new()
	var sources: Dictionary[String, String] = {}
	for item_name: String in WOODLAND_VARIANTS:
		if not item_name.begins_with("Moss Mound"):
			continue
		var item_data := database.get_item(TERRAIN_AND_STONE, item_name)
		var uid_id := ResourceUID.text_to_id(item_data.get("uid", ""))
		if not ResourceUID.has_id(uid_id):
			continue
		var scene_path := ResourceUID.get_id_path(uid_id)
		var item_scene := load(scene_path) as PackedScene
		if item_scene == null:
			continue
		var mound := item_scene.instantiate() as Node3D
		var transform := Transform3D(Basis.IDENTITY, Vector3(sources.size() * 6.0, 2.0, -4.0))
		PLACEMENT_ACTION.commit_item_placement(manager, scene_owner, scene_owner, mound, transform)
		sources[mound.name] = scene_path
	var packed := PackedScene.new()
	_assert(sources.size() == 3 and packed.pack(scene_owner) == OK,
		"all three moss mounds pack after placement")
	var save_path := "user://scene_builder_mounds_reopen_check.tscn"
	if ResourceSaver.save(packed, save_path) == OK:
		var reopened_scene := load(save_path) as PackedScene
		var reopened := reopened_scene.instantiate() as Node3D
		for name: String in sources:
			var placed := reopened.get_node_or_null(NodePath(name)) as Node3D
			_assert(placed != null and placed.scene_file_path == sources[name]
				and placed.scale.is_equal_approx(Vector3.ONE),
				"%s reopens as the original mound scene at authored scale" % name)
		reopened.free()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	else:
		_assert(false, "placed moss mounds save")
	manager.clear_history()
	scene_owner.free()
	manager.free()


func _exercise_placed_balance_beam() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var item_scene := load(BALANCE_BEAM_ITEM_PATH) as PackedScene
	var placed_item := item_scene.instantiate() as Node3D
	world.add_child(placed_item)
	await process_frame

	var beam := placed_item.get_node_or_null("ParkourBalanceBeam") as ParkourBalanceBeam
	_assert(beam != null, "runtime item instantiates the existing balance-beam gameplay scene")
	if beam == null:
		world.queue_free()
		await process_frame
		return

	var runner_scene := load(RUNNER_SCENE_PATH) as PackedScene
	var runner := runner_scene.instantiate() as ParkourController
	world.add_child(runner)
	runner.reset_for_respawn(beam.to_global(Vector3(0.0, 0.24, -3.2)))
	await _wait_physics_frames(8)
	_assert(runner.has_balance_footing(), "Chibi lands on the beam placed through the First Steps item")

	var starting_z := runner.global_position.z
	runner.chibi_input.set_touch_move(Vector2.UP)
	await _wait_physics_frames(52)
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	_assert(runner.current_state == "BalanceBeam" and runner.global_position.z < starting_z - 0.75,
		"Chibi walks along the placed balance beam")

	for audio_player in runner.find_children("*", "AudioStreamPlayer3D", true, false):
		audio_player.stop()
		audio_player.stream = null
	world.free()
	await process_frame


func _verify_tuning_survives_reopen(item_scene: PackedScene) -> void:
	var save_path := "user://scene_builder_tuning_reopen_check.tscn"
	var temporary_root := Node3D.new()
	var tuned_item := item_scene.instantiate() as Node3D
	tuned_item.name = "BalanceBeamItem"
	tuned_item.set("beam_length", 9.5)
	tuned_item.set("beam_radius", 0.19)
	temporary_root.add_child(tuned_item)
	tuned_item.owner = temporary_root

	var packed := PackedScene.new()
	_assert(packed.pack(temporary_root) == OK, "configured beam item packs for persistence")
	_assert(ResourceSaver.save(packed, save_path) == OK, "configured beam item saves")
	temporary_root.free()

	var reopened_scene := load(save_path) as PackedScene
	var reopened_root := reopened_scene.instantiate() as Node3D
	var reopened_item := reopened_root.get_node("BalanceBeamItem") as Node3D
	_assert(is_equal_approx(float(reopened_item.get("beam_length")), 9.5)
		and is_equal_approx(float(reopened_item.get("beam_radius")), 0.19),
		"beam length and radius survive reopening the saved scene")
	reopened_item.call("_update_editor_preview")
	var preview_mesh := reopened_item.get_node("EditorPreview/BeamMesh") as MeshInstance3D
	var preview_cylinder := preview_mesh.mesh as CylinderMesh
	_assert(is_equal_approx(preview_cylinder.height, 9.5)
		and is_equal_approx(preview_cylinder.top_radius, 0.19),
		"editor beam preview matches saved length and radius")

	root.add_child(reopened_root)
	await process_frame
	var reopened_beam := reopened_item.get_node_or_null("ParkourBalanceBeam") as ParkourBalanceBeam
	_assert(reopened_beam != null and is_equal_approx(reopened_beam.beam_length, 9.5)
		and is_equal_approx(reopened_beam.beam_radius, 0.19),
		"reopened inspector values reach the runtime gameplay beam")
	reopened_root.free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func _verify_placement_undo_redo() -> void:
	var scene_owner := Node3D.new()
	root.add_child(scene_owner)
	var parent := Node3D.new()
	scene_owner.add_child(parent)
	parent.owner = scene_owner
	var instance := Node3D.new()
	instance.name = "MossBoulder"
	var placed_transform := Transform3D(Basis(Vector3.UP, deg_to_rad(35.0)), Vector3(-4.0, 2.3, -8.0))
	var manager := UndoRedo.new()
	PLACEMENT_ACTION.commit_item_placement(manager, parent, scene_owner, instance, placed_transform)
	_assert(instance.get_parent() == parent and instance.owner == scene_owner
		and instance.global_transform.is_equal_approx(placed_transform),
		"placement records the parent, scene owner, and world transform")

	manager.undo()
	_assert(instance.get_parent() == null and instance.owner == null,
		"undo removes the placed item and clears its scene owner")
	manager.redo()
	_assert(instance.get_parent() == parent and instance.owner == scene_owner
		and instance.global_transform.is_equal_approx(placed_transform),
		"redo restores the placed item and its world transform")
	manager.clear_history()
	scene_owner.free()
	manager.free()


func _wait_physics_frames(count: int) -> void:
	for _frame in count:
		await physics_frame
		await process_frame
