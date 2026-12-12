extends SceneTree

## Rooftop runtime coverage plus a standalone Nature woodland load check.
## Run with: godot --headless --path . --script res://tests/test_shared_vegetation_response.gd

const CATALOG := preload("res://Data/scene_builder/scene_builder_database.tres")
const PLACEMENT := preload("res://addons/scene_builder/scene_builder_placement.gd")
const LEVELS := [
	"res://levels/rooftop_gym/rooftop_parkour_gym.tscn",
]
const NATURE_SCENE := "res://levels/nature_obstacle_course/nature_obstacle_course.tscn"
const EXPECTED_FLOWER_VARIANTS := 14
const EXPECTED_MOSS_VARIANTS := 6
const PLANT_COLLECTIONS := ["Flowers", "Plants & Leaves"]
const FOLIAGE_SHADER := preload("res://assets/environment/woodland/foliage.gdshader")
const PLANT_RESPONSE := preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const STANDALONE_MOSS_ASSETS := [
	"res://assets/environment/woodland/forest/moss_tuft.glb",
	"res://assets/environment/woodland/valley_understory/moss_pillow.glb",
]
const DYNAMIC_PLANT_FIXTURE := "res://assets/environment/woodland/forest/moss_tuft.glb"
const DYNAMIC_MOSS_FIXTURE := "res://assets/environment/woodland/boulder_variants/bank_boulder.glb"
const DYNAMIC_MOSS_COLLISION := "res://assets/environment/woodland/boulder_variants/collision/bank_boulder_collision.tres"

var _checks := 0
var _failures := 0
var _level: Node3D
var _runner: ParkourController
var _plants: Node
var _moss: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	# Prevent the level's optional LAN host from binding during this offline fixture.
	ProjectSettings.set_setting("chibi/lan/port", 0)
	_check(CATALOG.get_item_names("Flowers").size() == EXPECTED_FLOWER_VARIANTS,
		"Scene Builder catalog contains all 14 flower variants")
	_check(CATALOG.get_item_names("Stones & Moss").size() == EXPECTED_MOSS_VARIANTS,
		"Scene Builder catalog contains all six moss variants")
	_check(CATALOG.get_item_names("Plants & Leaves").size() > 0,
		"Scene Builder catalog exposes soft foliage placements")
	for level_path: String in LEVELS:
		await _check_level(level_path)
	await _check_nature_woodland_load()
	print("Shared vegetation response: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_level(level_path: String) -> void:
	var scene_result := change_scene_to_file(level_path)
	await scene_changed
	_check(scene_result == OK and current_scene != null, "%s opens" % level_path.get_file())
	if current_scene == null:
		return
	_level = current_scene as Node3D
	_runner = _level.get_node_or_null("ChibiRunner") as ParkourController
	_plants = _find_node_with_method(_level, "get_registered_plant_count")
	_moss = _find_node_with_method(_level, "get_registered_moss_surface_count")
	_check(_runner != null, "%s has a real runner for response checks" % level_path.get_file())
	_check(_plants != null,
		"%s binds the shared path-aware plant response" % level_path.get_file())
	_check(_moss != null and _moss.has_method("is_surface_registered"),
		"%s binds the shared moss surface receiver" % level_path.get_file())
	if _runner == null or _plants == null or _moss == null:
		unload_current_scene()
		await process_frame
		return
	_runner.chibi_input.set_touch_mode(true)
	await _ticks(12)
	_check_authored_rooted_instances(level_path)
	await _place_catalog_entries(level_path)
	await _check_standalone_moss_assets(level_path)
	await _check_authored_and_generated(level_path)
	await _check_dynamic_chunk_fixture()
	unload_current_scene()
	await process_frame


func _check_nature_woodland_load() -> void:
	var result := change_scene_to_file(NATURE_SCENE)
	await scene_changed
	_check(result == OK and current_scene != null, "Nature Obstacle Course opens as a standalone woodland scene")
	if current_scene == null:
		return
	await _ticks(6)
	var runner := current_scene.find_child("Runner", true, false) as ParkourController
	_check(runner != null, "Nature loads its shared Chibi runner")
	var woodland_placements := _count_nodes_with_scene_path(current_scene, "res://assets/environment/woodland/")
	_check(woodland_placements > 0,
		"Nature loads shared woodland scenes without Rooftop vegetation managers")
	var foliage_meshes := 0
	for mesh: MeshInstance3D in _meshes(current_scene):
		if _has_foliage_target(mesh):
			foliage_meshes += 1
	_check(foliage_meshes > 0, "Nature's standalone woodland assets load the shared foliage shader")
	unload_current_scene()
	await process_frame


func _place_catalog_entries(level_path: String) -> void:
	var eligible_soft_count := 0
	var placement_index := 0
	for collection: String in PLANT_COLLECTIONS:
		for item_name: String in CATALOG.get_item_names(collection):
			var entry: Dictionary = CATALOG.get_item(collection, item_name)
			var uid: String = entry.get("uid", "")
			var uid_id := ResourceUID.text_to_id(uid)
			if not ResourceUID.has_id(uid_id):
				_check(false, "%s/%s has a registered Scene Builder UID" % [collection, item_name])
				continue
			var source_path := ResourceUID.get_id_path(uid_id)
			var is_rooted: bool = PLANT_RESPONSE.is_rooted_scene_path(source_path)
			if collection == "Flowers":
				_check(is_rooted == (item_name != "Floating Petals"),
					"%s/%s has the intended rooted or drift-only role" % [level_path.get_file(), item_name])
			elif is_rooted:
				eligible_soft_count += 1
			var prop := _place_item(collection, item_name, _catalog_spot(placement_index), source_path)
			placement_index += 1
			if prop == null:
				continue
			await _ticks(3)
			# Ask about this plant, not the total: First Steps may still be streaming
			# other plants in, which changes the count.
			if is_rooted:
				_check(bool(_plants.call("is_plant_registered", prop)),
					"%s/%s registers through Scene Builder's live placement action" % [level_path.get_file(), item_name])
				if item_name == "Lotus Bloom":
					_check(_has_standard_material_target(prop),
						"%s/Lotus Bloom keeps its imported-material compatibility target" % level_path.get_file())
				else:
					_check(_has_foliage_target(prop),
						"%s/%s resolves to a foliage target" % [level_path.get_file(), item_name])
				await _check_live_plant_brush(prop, _catalog_spot(placement_index - 1), level_path.get_file(), item_name)
			else:
				_check(not bool(_plants.call("is_plant_registered", prop)),
					"%s/%s stays outside rooted contact response" % [level_path.get_file(), item_name])
			if item_name == "Floating Petals":
				_check(_has_animated_material(prop),
					"%s/Floating Petals keeps its drift presentation" % level_path.get_file())
	_check(eligible_soft_count > 0,
		"%s covers %d eligible soft Plants & Leaves placements" % [level_path.get_file(), eligible_soft_count])

	for item_name: String in CATALOG.get_item_names("Stones & Moss"):
		var prior_count := int(_moss.call("get_registered_moss_surface_count"))
		var prop := _place_item("Stones & Moss", item_name, _catalog_spot(20 + CATALOG.get_item_names("Stones & Moss").find(item_name)), "")
		if prop == null:
			continue
		await _ticks(4)
		var surface_count := _registered_moss_surface_count(prop)
		if item_name == "Moss Mound - Creek Bank Mat":
			_check(_has_animated_material(prop),
				"%s keeps Creek Bank Mat on its dedicated soft-moss response" % level_path.get_file())
		else:
			_check(surface_count > 0,
				"%s/%s registers exposed moss surfaces after Scene Builder placement" % [level_path.get_file(), item_name])
			_check(_has_moss_wind_response(prop),
				"%s/%s exposes a nonzero moss sway response" % [level_path.get_file(), item_name])
		if item_name.begins_with("Moss Mound"):
			_check(not _has_collision(prop),
				"%s/%s stays pass-through as a soft moss placement" % [level_path.get_file(), item_name])
		_check(int(_moss.call("get_registered_moss_surface_count")) >= prior_count,
			"%s moss registration count remains consistent after placement" % level_path.get_file())


func _check_authored_and_generated(level_path: String) -> void:
	var meadow := _level.get_node_or_null("RaisedMeadow")
	_check(meadow != null, "Rooftop Gym contains its shared raised meadow fixture")
	if meadow != null:
		for sample_name: String in ["SmallMushroomA", "SmallMushroomB", "SmallBellflowers"]:
			var soft_sample := meadow.get_node_or_null(sample_name) as Node3D
			_check(soft_sample != null and bool(_plants.call("is_plant_registered", soft_sample)),
				"Raised Meadow's %s root registers in the shared manager" % sample_name)
			if sample_name == "SmallBellflowers":
				_check(_has_foliage_target(soft_sample),
					"Raised Meadow's authored bellflowers use the shared foliage material")
		_check(_has_registered_moss(meadow),
			"Rooftop Raised Meadow's authored moss has a registered surface response")
		var solid_stone := meadow.get_node_or_null("MossStoneCollision")
		_check(solid_stone != null and _has_collision(solid_stone),
			"Rooftop raised moss stone keeps its supporting collision")
	var nested_scene_count := _count_nodes_with_scene_path(_level, "res://assets/environment/woodland/")
	_check(nested_scene_count > 0, "Rooftop scene includes nested woodland placements for scan coverage")


func _check_standalone_moss_assets(level_path: String) -> void:
	for index in STANDALONE_MOSS_ASSETS.size():
		var path: String = STANDALONE_MOSS_ASSETS[index]
		var packed := load(path) as PackedScene
		_check(packed != null, "%s is available as a standalone woodland asset" % path.get_file())
		if packed == null:
			continue
		var prop := packed.instantiate() as Node3D
		_level.add_child(prop)
		prop.global_position = _catalog_spot(40 + index)
		await _ticks(4)
		if path.ends_with("moss_tuft.glb"):
			_check(PLANT_RESPONSE.is_rooted_scene_path(path),
				"%s/Moss Tuft is in the shared rooted soft-plant inventory" % level_path.get_file())
			_check(_has_foliage_target(prop), "%s/Moss Tuft exposes rooted foliage targets" % level_path.get_file())
		else:
			_check(_registered_moss_surface_count(prop) > 0,
				"%s/Moss Pillow exposes a registered soft-moss surface" % level_path.get_file())
			_check(not _has_collision(prop), "%s/Moss Pillow stays pass-through" % level_path.get_file())
		prop.queue_free()
		await _ticks(3)


func _check_dynamic_chunk_fixture() -> void:
	# Add a test-only chunk after Rooftop has connected its shared node_added
	# listeners. Real woodland assets exercise the same discovery path as a
	# streamed chunk while keeping First Steps out of production exports.
	var before_plants := int(_plants.call("get_registered_plant_count"))
	var before_moss := int(_moss.call("get_registered_moss_surface_count"))
	var chunk := Node3D.new()
	chunk.name = "TestAddedWoodlandChunk"
	var plant_packed := load(DYNAMIC_PLANT_FIXTURE) as PackedScene
	var moss_packed := load(DYNAMIC_MOSS_FIXTURE) as PackedScene
	var moss_shape := load(DYNAMIC_MOSS_COLLISION) as Shape3D
	_check(plant_packed != null, "dynamic plant fixture asset loads from the shared woodland kit")
	_check(moss_packed != null and moss_shape != null,
		"dynamic moss fixture and its collision load from the shared woodland kit")
	if plant_packed == null or moss_packed == null or moss_shape == null:
		return
	var plant := plant_packed.instantiate() as Node3D
	var support := StaticBody3D.new()
	support.name = "MossSupport"
	var collision := CollisionShape3D.new()
	collision.shape = moss_shape
	support.add_child(collision)
	var moss := moss_packed.instantiate() as Node3D
	if plant == null or moss == null:
		_check(false, "dynamic plant and moss fixture roots are Node3D instances")
		return
	chunk.add_child(plant)
	chunk.add_child(support)
	support.add_child(moss)
	_level.add_child(chunk)
	await _ticks(6)
	_check(bool(_plants.call("is_plant_registered", plant)),
		"a dynamically added woodland chunk registers its rooted plant")
	_check(_has_foliage_target(plant), "the dynamically added plant exposes foliage response targets")
	_check(int(_plants.call("get_registered_plant_count")) == before_plants + 1,
		"dynamic chunk increases the shared plant registration inventory")
	_check(_registered_moss_surface_count(moss) > 0 and _has_moss_wind_response(moss),
		"a dynamically added moss boulder registers its shared response material")
	_check(int(_moss.call("get_registered_moss_surface_count")) > before_moss,
		"dynamic chunk increases the shared moss surface inventory")
	chunk.queue_free()
	await _ticks(4)
	_check(int(_plants.call("get_registered_plant_count")) == before_plants,
		"dynamic chunk plants unregister when the chunk unloads")
	_check(int(_moss.call("get_registered_moss_surface_count")) == before_moss,
		"dynamic chunk moss surfaces unregister when the chunk unloads")


func _check_authored_rooted_instances(level_path: String) -> void:
	var roots: Array[Node3D] = []
	_collect_rooted_response_roots(_level, roots)
	var filtered_roots: Array[Node3D] = []
	for root: Node3D in roots:
		if not _has_ancestor_named(root, "RaisedMeadow"):
			filtered_roots.append(root)
	roots = filtered_roots
	for root: Node3D in roots:
		_check(_has_foliage_target(root), "%s authored %s has visible foliage response targets" % [level_path.get_file(), root.name])
		_check(bool(_plants.call("is_plant_registered", root)),
			"%s authored %s registers in the shared manager" % [level_path.get_file(), root.name])
	var moss_boulders := _nodes_in_group(_level, "compressible_moss_boulder")
	for boulder: Node3D in moss_boulders:
		_check(_registered_moss_surface_count(boulder) > 0,
			"%s tagged moss support %s registers exposed moss surfaces" % [level_path.get_file(), boulder.name])
		_check(_has_collision(boulder),
			"%s tagged moss support %s stays solid" % [level_path.get_file(), boulder.name])


func _collect_rooted_response_roots(node: Node, result: Array[Node3D]) -> void:
	if node is Node3D and PLANT_RESPONSE.is_rooted_scene_path(node.scene_file_path):
		var ancestor := node.get_parent()
		var nested_same_path := false
		while ancestor != null:
			if ancestor.scene_file_path == node.scene_file_path:
				nested_same_path = true
				break
			ancestor = ancestor.get_parent()
		if not nested_same_path:
			result.append(node as Node3D)
	for child: Node in node.get_children():
		_collect_rooted_response_roots(child, result)


func _has_ancestor_named(node: Node, ancestor_name: String) -> bool:
	var ancestor := node.get_parent()
	while ancestor != null:
		if ancestor.name == ancestor_name:
			return true
		ancestor = ancestor.get_parent()
	return false


func _nodes_in_group(root: Node, group: String) -> Array[Node3D]:
	var out: Array[Node3D] = []
	if root.is_in_group(group) and root is Node3D:
		out.append(root as Node3D)
	for child: Node in root.get_children():
		out.append_array(_nodes_in_group(child, group))
	return out


func _count_rooted_scene_instances(root: Node) -> int:
	var count := 1 if PLANT_RESPONSE.is_rooted_scene_path(root.scene_file_path) else 0
	for child: Node in root.get_children():
		count += _count_rooted_scene_instances(child)
	return count


func _place_item(collection: String, item_name: String, point: Vector3, source_path: String) -> Node3D:
	var packed := load(source_path) as PackedScene if not source_path.is_empty() else null
	if packed == null:
		var uid: String = CATALOG.get_item(collection, item_name).get("uid", "")
		packed = load(uid) as PackedScene
	_check(packed != null, "%s/%s scene loads for live placement" % [collection, item_name])
	if packed == null:
		return null
	var prop := packed.instantiate() as Node3D
	if prop == null:
		_check(false, "%s/%s has a Node3D root" % [collection, item_name])
		return null
	var transform := Transform3D(Basis(Vector3.UP, 0.41), point)
	var undo := UndoRedo.new()
	PLACEMENT.commit_item_placement(undo, _level, _level, prop, transform)
	undo.free()
	_check(prop.get_parent() == _level, "%s/%s uses the real Scene Builder placement action" % [collection, item_name])
	return prop


func _catalog_spot(index: int) -> Vector3:
	var origin := Vector3(-16.0, 0.0, 5.0)
	var col := index % 6
	var row := index / 6
	var point := origin + Vector3(float(col) * 1.05, 0.0, float(row) * 1.05)
	point.y = origin.y
	return point


func _registered_moss_surface_count(root: Node) -> int:
	var count := 0
	for mesh: MeshInstance3D in _meshes(root):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			if _moss.call("is_surface_registered", mesh, surface):
				count += 1
	return count


func _has_moss_wind_response(root: Node) -> bool:
	for mesh: MeshInstance3D in _meshes(root):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			if not _moss.call("is_surface_registered", mesh, surface):
				continue
			var material := mesh.get_active_material(surface) as ShaderMaterial
			if material != null and float(material.get_shader_parameter("moss_sway_amplitude")) > 0.0:
				return true
	return false


func _check_live_plant_brush(root: Node3D, spot: Vector3, level_name: String, item_name: String) -> void:
	# Walk the real runner through each test placement, as the production brush
	# path reads its velocity and world position together.
	_runner.reset_for_respawn(spot + Vector3.LEFT * 0.35 + Vector3.UP * 0.1)
	await _ticks(12)
	_check(_runner.get_active_water() == null, "%s/%s brush probe is in dry air" % [level_name, item_name])
	_check(_runner.is_on_floor(), "%s/%s brush probe has stable ground support" % [level_name, item_name])
	_check(_runner.global_position.distance_to(root.global_position) <= 2.2,
		"%s/%s brush probe enters the plant response radius" % [level_name, item_name])
	_runner.chibi_input.set_touch_move(Vector2(0.42, 0.0))
	var peak := 0.0
	for _frame in 24:
		await physics_frame
		peak = maxf(peak, _foliage_bend(root))
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_check(peak > 0.008, "%s/%s bends beside a live runner (peak %.4f)" % [level_name, item_name, peak])
	_runner.reset_for_respawn(spot + Vector3.RIGHT * 3.2 + Vector3.UP * 0.1)
	await _ticks(50)
	_check(_foliage_bend(root) < 0.006, "%s/%s settles after the runner clears it" % [level_name, item_name])


func _foliage_bend(root: Node) -> float:
	var peak := 0.0
	for mesh: MeshInstance3D in _meshes(root):
		var bend: Variant = mesh.get_instance_shader_parameter("creek_contact_bend")
		if bend is Vector3:
			peak = maxf(peak, (bend as Vector3).length())
	return peak


func _has_registered_moss(root: Node) -> bool:
	return _registered_moss_surface_count(root) > 0


func _has_foliage_target(root: Node) -> bool:
	for mesh: MeshInstance3D in _meshes(root):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface)
			if material is ShaderMaterial and (material as ShaderMaterial).shader == FOLIAGE_SHADER:
				return true
	return false


func _has_standard_material_target(root: Node) -> bool:
	for mesh: MeshInstance3D in _meshes(root):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			if mesh.get_active_material(surface) is StandardMaterial3D:
				return true
	return false


func _has_animated_material(root: Node) -> bool:
	for mesh: MeshInstance3D in _meshes(root):
		var surface_count := mesh.mesh.get_surface_count() if mesh.mesh != null else 0
		for surface in surface_count:
			if mesh.get_active_material(surface) is ShaderMaterial:
				return true
	return false


func _has_collision(root: Node) -> bool:
	return not root.find_children("*", "CollisionObject3D", true, false).is_empty() \
		or root is CollisionObject3D


func _meshes(root: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	if root is MeshInstance3D:
		meshes.append(root as MeshInstance3D)
	for child: Node in root.get_children():
		meshes.append_array(_meshes(child))
	return meshes


func _find_node_with_method(root: Node, method: String) -> Node:
	if root.has_method(method):
		return root
	for child: Node in root.get_children():
		var found := _find_node_with_method(child, method)
		if found != null:
			return found
	return null


func _count_nodes_with_scene_path(root: Node, prefix: String) -> int:
	var count := 1 if root.scene_file_path.begins_with(prefix) else 0
	for child: Node in root.get_children():
		count += _count_nodes_with_scene_path(child, prefix)
	return count


func _ticks(count: int) -> void:
	for _index in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: ", message)
	else:
		_failures += 1
		push_error("FAIL: " + message)
