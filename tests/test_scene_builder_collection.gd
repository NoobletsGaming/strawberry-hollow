extends "res://tests/sandboxed_test.gd"

const COLLECTION_NAMES_PATH := "res://Data/scene_builder/collection_names.tres"
const DATABASE_PATH := "res://Data/scene_builder/scene_builder_database.tres"
const BALANCE_BEAM_SCENE_PATH := "res://features/stations/balance_beam/parkour_balance_beam.tscn"
const BALANCE_BEAM_SCENE_UID := "uid://v6q3k2m4n5j0a"
const RUNNER_SCENE_PATH := "res://features/runner/chibi_runner.tscn"
const PLACEMENT_ACTION := preload("res://addons/scene_builder/scene_builder_placement.gd")
const WOODLAND_PATH := "res://assets/environment/woodland/"
const STONES_AND_MOSS := "Stones & Moss"
const EXPECTED_COLLECTIONS := [STONES_AND_MOSS, "Flowers", "Plants & Leaves", "Strawberries", "Gameplay"]
const WATER_ITEMS := {
	"Still Water": ["Still Water", "res://features/water/water_body_3d.tscn"],
	"Rooftop Pool": ["Rooftop Pool Fixture - Open Area", "res://levels/rooftop_gym/stations/chibi_pool.tscn"],
}
const RETIRED_UIDS := ["uid://rihffoda2jl4", "uid://cq4b5fuymwnaq", "uid://cpfeltk6m3jnn"]
const NEW_SCENERY := {
	"Flowers": [
		"valley_flora/crossing_arching_bellflowers.glb", "valley_flora/mixed_bellflower_cluster.glb",
		"valley_flora/valley_bellflowers.glb", "valley_understory/crossing_rounded_blossoms.glb",
		"valley_understory/painted_mixed_blooms.glb", "valley_understory/painted_violets.glb",
		"valley_understory/painted_woodland_blooms.glb", "valley_understory/violet_tussock.glb",
		"valley_understory/woodland_blossoms.glb", "valley_lotus/lotus_bloom.glb",
		"forest/flower_cluster.glb", "forest/wildflower_sprout.glb", "forest/bellflower_arch.glb",
		"forest/floating_petals.glb",
	],
	"Plants & Leaves": [
		"clover_bank/bank_arch_tuft.glb", "clover_bank/bank_clover.glb", "clover_bank/bank_satin_grass.glb",
		"valley_flora/valley_leaf_shrub.glb", "valley_understory/painted_clover.glb",
		"valley_understory/painted_shrub.glb", "forest/clover_patch.glb", "forest/autumn_leaf_bridge.glb",
		"valley_lotus/lotus_step.glb",
	],
	"Strawberries": [
		"forest/strawberry_plant.glb", "forest/strawberry_plant_v2.glb",
		"valley_flora/crossing_dimpled_strawberry.glb", "valley_flora/valley_strawberry.glb",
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
	_assert(names.palette_name_1 == "First Steps", "collection palette is named First Steps")
	_assert(names.palette_name_2 == "Water", "the water items have their own palette")
	for index in EXPECTED_COLLECTIONS.size():
		var category: String = EXPECTED_COLLECTIONS[index]
		_assert(names.get("name_%02d" % (index + 1)) == category, "%s is visible in First Steps" % category)

	var database := load(DATABASE_PATH) as SceneBuilderDatabase
	_assert(database != null, "scene builder database loads")
	if database == null:
		quit(1)
		return
	_assert(database.get_collection_names().size() == EXPECTED_COLLECTIONS.size() + WATER_ITEMS.size(),
		"Scene Builder has the expected First Steps and Water collections")
	for category: String in EXPECTED_COLLECTIONS:
		_assert(database.has_collection(category), "%s has placeable items" % category)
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
	_assert(database.get_item_names(STONES_AND_MOSS).size() == WOODLAND_VARIANTS.size(), "all six approved moss variants remain available")
	for item_name in WOODLAND_VARIANTS:
		var item_data: Dictionary = database.get_item(STONES_AND_MOSS, item_name)
		var uid_id := ResourceUID.text_to_id(item_data.get("uid", ""))
		var expected_path := WOODLAND_PATH.path_join(WOODLAND_VARIANTS[item_name])
		_assert(ResourceUID.has_id(uid_id) and ResourceUID.get_id_path(uid_id) == expected_path,
			"%s points to its own imported scene" % item_name)
	_assert(database.has_item("Gameplay", "Balance Beam"), "existing balance beam is in the collection")
	var beam_uid: String = database.get_item("Gameplay", "Balance Beam").get("uid", "")
	var beam_uid_id := ResourceUID.text_to_id(beam_uid)
	_assert(beam_uid == BALANCE_BEAM_SCENE_UID and ResourceUID.has_id(beam_uid_id)
		and ResourceUID.get_id_path(beam_uid_id) == BALANCE_BEAM_SCENE_PATH,
		"balance beam points directly to the shared feature scene")

	var seen_uids := {}
	for collection_name in database.get_collection_names():
		var scenery_paths: Array[String] = []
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
			scenery_paths.append(item_path.trim_prefix(WOODLAND_PATH))
			var packed := load(item_path) as PackedScene
			_assert(packed != null, "%s/%s points to a PackedScene" % [collection_name, item_name])
			if packed:
				var instance := packed.instantiate()
				_assert(instance is Node3D, "%s/%s has a Node3D root" % [collection_name, item_name])
				if collection_name == "Strawberries":
					_assert(instance.find_children("*", "CollisionObject3D", true, false).is_empty(),
						"%s is decorative scenery" % item_name)
				if collection_name == "Still Water":
					var water := instance as WaterBody3D
					_assert(water != null and water.river_placement_path.is_empty(),
						"Still Water instances the shared water body without a river path")
					if water != null:
						root.add_child(water)
						await process_frame
						var surface_y := water.global_position.y
						var sample_points: Array[Vector3] = [
							Vector3(-0.5, surface_y, -0.5),
							Vector3(0.0, surface_y, 0.0),
							Vector3(0.5, surface_y, 0.5),
						]
						for point: Vector3 in sample_points:
							_assert(is_equal_approx(water.get_surface_height_at(point), surface_y)
								and water.get_current_at(point).is_equal_approx(Vector3.ZERO),
								"Still Water keeps a flat surface with no current at %s" % point)
				if collection_name == "Gameplay" and item_name == "Balance Beam":
					var beam := instance as ParkourBalanceBeam
					_assert(beam != null and is_equal_approx(beam.beam_length, 8.0)
						and is_equal_approx(beam.beam_radius, 0.14),
						"Balance Beam is the shared feature scene with its authored defaults")
				if collection_name == "Rooftop Pool":
					_assert(instance is ChibiPool and not instance.fit_existing_deck and not instance.underwater_east_opening,
						"The standalone rooftop pool has sealed sides and leaves host decks intact")
				instance.free()
		if NEW_SCENERY.has(collection_name):
			var expected_paths: Array = NEW_SCENERY[collection_name].duplicate()
			expected_paths.sort()
			scenery_paths.sort()
			_assert(scenery_paths == expected_paths, "%s matches the approved set of imports" % collection_name)
	for retired_uid: String in RETIRED_UIDS:
		_assert(not seen_uids.has(retired_uid), "retired scene %s stays out of First Steps" % retired_uid)

	_verify_mound_placement_reopens(database)
	await _verify_tuning_survives_reopen(load(BALANCE_BEAM_SCENE_PATH) as PackedScene)
	_verify_placement_undo_redo()
	await _exercise_placed_balance_beam()
	await _verify_hidden_default_mesh_keeps_collision()

	quit(0 if _failure_count == 0 else 1)


var _failure_count := 0


func _assert(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		_failure_count += 1
		push_error("FAIL: " + message)


func _verify_mound_placement_reopens(database: SceneBuilderDatabase) -> void:
	var scene_owner := Node3D.new()
	root.add_child(scene_owner)
	var manager := UndoRedo.new()
	var sources: Dictionary[String, String] = {}
	for item_name: String in WOODLAND_VARIANTS:
		if not item_name.begins_with("Moss Mound"):
			continue
		var item_data := database.get_item(STONES_AND_MOSS, item_name)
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
	var beam_scene := load(BALANCE_BEAM_SCENE_PATH) as PackedScene
	var beam := beam_scene.instantiate() as ParkourBalanceBeam
	beam.name = "BalanceBeam"
	var manager := UndoRedo.new()
	PLACEMENT_ACTION.commit_item_placement(manager, world, world, beam, Transform3D.IDENTITY)
	await process_frame

	if not is_instance_valid(beam):
		_assert(false, "Scene Builder instantiates the shared balance-beam scene directly")
		manager.clear_history()
		manager.free()
		world.queue_free()
		await process_frame
		return
	_assert(beam.get_parent() == world, "Scene Builder places the shared balance-beam scene directly")

	var runner_scene := load(RUNNER_SCENE_PATH) as PackedScene
	var runner := runner_scene.instantiate() as ParkourController
	world.add_child(runner)
	runner.reset_for_respawn(beam.to_global(Vector3(0.0, 0.24, -3.2)))
	await _wait_physics_frames(8)
	_assert(runner.has_balance_footing(), "Chibi lands on the directly placed shared beam")

	var starting_z := runner.global_position.z
	runner.chibi_input.set_touch_move(Vector2.UP)
	await _wait_physics_frames(52)
	runner.chibi_input.set_touch_move(Vector2.ZERO)
	_assert(runner.current_state == "BalanceBeam" and runner.global_position.z < starting_z - 0.75,
		"Chibi walks along the directly placed shared beam")

	for audio_player in runner.find_children("*", "AudioStreamPlayer3D", true, false):
		audio_player.stop()
		audio_player.stream = null
	manager.clear_history()
	manager.free()
	world.free()
	await process_frame


func _verify_tuning_survives_reopen(item_scene: PackedScene) -> void:
	var save_path := "user://scene_builder_tuning_reopen_check.tscn"
	var temporary_root := Node3D.new()
	var tuned_item := item_scene.instantiate() as ParkourBalanceBeam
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
	var reopened_item := reopened_root.get_node("BalanceBeamItem") as ParkourBalanceBeam
	_assert(is_equal_approx(float(reopened_item.get("beam_length")), 9.5)
		and is_equal_approx(float(reopened_item.get("beam_radius")), 0.19),
		"beam length and radius survive reopening the saved scene")
	root.add_child(reopened_root)
	await process_frame
	var beam_meshes := reopened_item.find_children("*", "MeshInstance3D", true, false)
	var runtime_mesh: MeshInstance3D = beam_meshes[0] as MeshInstance3D if not beam_meshes.is_empty() else null
	var runtime_cylinder: CylinderMesh = runtime_mesh.mesh as CylinderMesh if runtime_mesh != null else null
	_assert(runtime_cylinder != null and is_equal_approx(runtime_cylinder.height, 9.5)
		and is_equal_approx(runtime_cylinder.top_radius, 0.19),
		"saved beam dimensions reach the shared scene's runtime mesh")
	reopened_root.free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))


func _verify_hidden_default_mesh_keeps_collision() -> void:
	var scene := load(BALANCE_BEAM_SCENE_PATH) as PackedScene
	var beam := scene.instantiate() as ParkourBalanceBeam
	beam.show_default_mesh = false
	root.add_child(beam)
	await process_frame
	var colliders := beam.find_children("*", "CollisionShape3D", true, false)
	var meshes := beam.find_children("*", "MeshInstance3D", true, false)
	_assert(colliders.size() == 1 and meshes.is_empty(),
		"show_default_mesh=false preserves the beam collision and hides its default visual")
	beam.queue_free()
	await process_frame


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
