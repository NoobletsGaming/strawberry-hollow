extends SceneTree

const LEVEL := "res://tests/fixtures/valley_terrain_fixture.tscn"
const CATALOG := preload("res://Data/scene_builder/scene_builder_database.tres")
const PLACEMENT := preload("res://addons/scene_builder/scene_builder_placement.gd")
const FOLIAGE_SHADER := preload("res://assets/environment/woodland/foliage.gdshader")
const APPROACH := Vector3(-18.38, 0.0, -8.0)
const FLORA_COLLECTION := "Flora"
const TERRAIN_COLLECTION := "Terrain & Stone"
const LEGACY_ROOTED_FLOWERS := [
	"Crossing Arching Bellflowers", "Mixed Bellflower Cluster", "Valley Bellflowers",
	"Crossing Rounded Blossoms", "Painted Mixed Blooms", "Painted Violets", "Painted Woodland Blooms",
	"Violet Tussock", "Woodland Blossoms", "Lotus Bloom", "Forest Flower Cluster", "Wildflower Sprout",
	"Bellflower Arch",
]
const LEGACY_MOSS_VARIANTS := [
	"Moss Boulder - Bank Boulder", "Moss Boulder - Creek Skimmer", "Moss Boulder - Olive Cushion",
	"Moss Mound - Creek Bank Mat", "Moss Mound - Olive Cushion", "Moss Mound - Trail Cushion",
]

var _valley: Node3D
var _runner: ParkourController
var _terrain: Terrain3D
var _breeze: FirstStepsAmbientBreeze
var _moss: Node
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	ProjectSettings.set_setting("chibi/lan/port", 31000 + OS.get_process_id() % 20000)
	if change_scene_to_file(LEVEL) != OK:
		_check(false, "First Steps Valley loads")
		quit(1)
		return
	await scene_changed
	_valley = current_scene as Node3D
	_runner = _valley.get_node("ChibiRunner") as ParkourController
	_terrain = _valley.get_node("CreekTerrain") as Terrain3D
	_breeze = _valley.get_node("AmbientBreeze") as FirstStepsAmbientBreeze
	_moss = _valley.get_node("BoulderMossResponse")
	_runner.chibi_input.set_touch_mode(true)
	_runner.camera_ctrl.yaw = 0.0
	await _ticks(12)
	await _check_flower_catalog()
	await _check_painted_bellflowers()
	await _check_moss_catalog()
	await _check_walkable_moss()
	unload_current_scene()
	await process_frame
	print("Foliage response: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check_flower_catalog() -> void:
	var spot := _at_ground(APPROACH + Vector3.RIGHT * 0.52)
	# Use the real palette and undo action so new placements take the same path as authored props.
	for item_name: String in LEGACY_ROOTED_FLOWERS:
		var props := UndoRedo.new()
		var plant := _place(FLORA_COLLECTION, item_name, props, spot)
		if plant == null:
			props.free()
			continue
		_runner.reset_for_respawn(_at_ground(APPROACH) + Vector3.UP * 0.1)
		await _ticks(12)
		var mesh := _foliage_mesh(plant)
		_check(mesh != null, "%s has a rooted foliage surface" % item_name)
		if mesh != null:
			var material := _foliage_material(mesh)
			_check(float(material.get_shader_parameter("wind_amplitude")) > 0.0,
				"%s registers for wind when placed after level load" % item_name)
			_breeze.set_breeze_enabled(false)
			_check(is_zero_approx(float(material.get_shader_parameter("wind_amplitude"))),
				"%s follows the valley breeze switch" % item_name)
			_check(await _brush_flower(mesh) > 0.012,
				"%s bends from a nearby walk with the breeze disabled" % item_name)
			_runner.reset_for_respawn(_at_ground(APPROACH + Vector3.RIGHT * 2.5) + Vector3.UP * 0.1)
			await _ticks(50)
			_check(_bend_size(mesh) < 0.006, "%s settles after Chibi clears the plant" % item_name)
			_check(plant.global_position.is_equal_approx(spot), "%s keeps its placement anchored" % item_name)
			_breeze.set_breeze_enabled(true)
		props.undo()
		await _ticks(2)
		props.free()


func _check_painted_bellflowers() -> void:
	var meadow := _valley.get_node("Dressing/Bend/CreekVegetation/InteractiveMeadow")
	var flowers: Array[MeshInstance3D] = meadow.flowers_near(_at_ground(APPROACH), 3.5)
	_check(not flowers.is_empty(), "Interactive Meadow has generated bellflowers near the creek")
	if flowers.is_empty():
		return
	var mesh := flowers[0]
	var spot := mesh.global_position
	_runner.reset_for_respawn(_at_ground(spot - Vector3.RIGHT * 0.35) + Vector3.UP * 0.12)
	await _ticks(12)
	_check(await _brush_flower(mesh) > 0.010, "Painted bellflowers bend as Chibi passes")
	_check(mesh.global_position.is_equal_approx(spot), "The painted flower's root stays in its generated position")


func _check_moss_catalog() -> void:
	var initial_count: int = _moss.get_registered_moss_surface_count()
	var spot := _at_ground(APPROACH + Vector3.RIGHT * 0.45)
	for item_name: String in LEGACY_MOSS_VARIANTS:
		var props := UndoRedo.new()
		var stone := _place(TERRAIN_COLLECTION, item_name, props, spot)
		if stone == null:
			props.free()
			continue
		_runner.reset_for_respawn(_at_ground(APPROACH) + Vector3.UP * 0.10)
		await _ticks(12)
		var material := _registered_moss(stone)
		_check(material != null, "%s registers a moss surface when placed after load" % item_name)
		if material != null:
			_check(material.shader.code.contains("first_steps_breeze_strength") and _breeze.get_effective_strength() > 0.0,
				"%s uses the valley breeze" % item_name)
			_breeze.set_breeze_enabled(false)
			await _ticks(3)
			_check(is_zero_approx(_breeze.get_effective_strength()),
				"%s follows the valley breeze switch" % item_name)
			_runner.chibi_input.set_touch_move(Vector2(0.42, 0.0))
			var peak := await _sample_moss_pressure(material, 24)
			if item_name.begins_with("Moss Mound"):
				await _ticks(18)
				_check(_runner.global_position.x > spot.x + 0.12 and _runner.is_on_floor(),
					"Chibi walks through %s while its moss moves" % item_name)
			_runner.chibi_input.set_touch_move(Vector2.ZERO)
			_check(peak > 0.02, "%s reacts to a nearby pass with the breeze disabled" % item_name)
			_runner.reset_for_respawn(_at_ground(APPROACH + Vector3.RIGHT * 4.0) + Vector3.UP * 0.1)
			await _ticks(50)
			_check(_moss_pressure(material) < 0.02, "%s settles after Chibi moves away" % item_name)
			_check(stone.global_position.is_equal_approx(spot), "%s keeps its placement anchored" % item_name)
			_breeze.set_breeze_enabled(true)
		_check(props.undo(), "%s placement can be undone" % item_name)
		await _ticks(3)
		_check(int(_moss.get_registered_moss_surface_count()) == initial_count,
			"%s unregisters its moss on removal" % item_name)
		props.free()


func _check_walkable_moss() -> void:
	var rock := _valley.get_node("Dressing/Bend/SteppedFlankWest") as StaticBody3D
	var material := _registered_moss(rock)
	_check(material != null, "The authored walkable rock has a registered moss surface")
	if material == null:
		return
	var point := rock.global_position - Vector3.RIGHT * 0.34
	var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2.0,
		point - Vector3.UP, 1, [_runner.get_rid()])
	var hit := rock.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(hit.get("collider") == rock, "The walkable rock has solid collision on its crown")
	if hit.get("collider") != rock:
		return
	_breeze.set_breeze_enabled(false)
	_runner.reset_for_respawn(hit.position + Vector3.UP * 0.55)
	await _ticks(18)
	_check(_runner.is_on_floor(), "Chibi lands on the walkable rock")
	_runner.chibi_input.set_touch_move(Vector2(0.55, 0.0))
	var peak := await _sample_moss_pressure(material, 37)
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	_check(peak > 0.45, "A supported footfall presses the rock's moss with breeze disabled")
	_runner.reset_for_respawn(_at_ground(APPROACH) + Vector3.UP * 0.1)
	await _ticks(50)
	_check(_moss_pressure(material) < 0.02, "The walkable rock's moss settles after release")
	var dive_rock := _valley.get_node("Dressing/Bend/WaterRocks/DivePocketRock") as Node3D
	var wet_material := _registered_moss(dive_rock)
	_check(wet_material != null and float(wet_material.get_shader_parameter("water_caustic_strength")) > 0.0,
		"Dive Pocket Rock retains caustic lighting on its reactive moss")


func _registered_moss(prop: Node3D) -> ShaderMaterial:
	var meshes := prop.find_children("*", "MeshInstance3D", true, false)
	if prop is MeshInstance3D:
		meshes.push_front(prop)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			if _moss.is_surface_registered(mesh, surface):
				return mesh.get_active_material(surface) as ShaderMaterial
	return null


func _sample_moss_pressure(material: ShaderMaterial, ticks: int) -> float:
	var peak := 0.0
	for tick in ticks:
		await physics_frame
		peak = maxf(peak, _moss_pressure(material))
	return peak


func _moss_pressure(material: ShaderMaterial) -> float:
	var latest: Variant = material.get_shader_parameter("moss_contacts")
	if not latest is PackedVector4Array:
		return 0.0
	var pressure := 0.0
	for contact in latest:
		pressure = maxf(pressure, absf(contact.w))
	return pressure


func _brush_flower(mesh: MeshInstance3D) -> float:
	_runner.chibi_input.set_touch_move(Vector2(0.42, 0.0))
	var peak := 0.0
	for frame in 24:
		await physics_frame
		peak = maxf(peak, _bend_size(mesh))
	_runner.chibi_input.set_touch_move(Vector2.ZERO)
	return peak


func _bend_size(mesh: MeshInstance3D) -> float:
	var bend: Variant = mesh.get_instance_shader_parameter("creek_contact_bend")
	return (bend as Vector3).length() if bend is Vector3 else 0.0


func _foliage_mesh(plant: Node3D) -> MeshInstance3D:
	var meshes := plant.find_children("*", "MeshInstance3D", true, false)
	if plant is MeshInstance3D:
		meshes.push_front(plant)
	for mesh: MeshInstance3D in meshes:
		if _foliage_material(mesh) != null:
			return mesh
	return null


func _foliage_material(mesh: MeshInstance3D) -> ShaderMaterial:
	if mesh.mesh == null:
		return null
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.get_active_material(surface) as ShaderMaterial
		if material != null and material.shader == FOLIAGE_SHADER:
			return material
	return null


func _place(collection: String, item_name: String, undo: UndoRedo, point: Vector3) -> Node3D:
	var uid: String = CATALOG.get_item(collection, item_name).get("uid", "")
	var packed := load(uid) as PackedScene
	_check(packed != null, "%s is loadable through Scene Builder" % item_name)
	if packed == null:
		return null
	var prop := packed.instantiate() as Node3D
	var transform := Transform3D(Basis(Vector3.UP, 0.4), point)
	PLACEMENT.commit_item_placement(undo, _valley, _valley, prop, transform)
	return prop


func _at_ground(point: Vector3) -> Vector3:
	point.y = _terrain.data.get_height(point)
	return point


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS ", message)
	else:
		_failures += 1
		push_error(message)
