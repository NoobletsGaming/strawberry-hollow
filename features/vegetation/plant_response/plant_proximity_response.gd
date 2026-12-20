extends Node
class_name PlantProximityResponse

const ACTIVE_RADIUS := 2.2
const CELL_SIZE := 8.0
const FOLIAGE_SHADER: Shader = preload("res://assets/environment/woodland/foliage.gdshader")
const PLANT_SPRING_SCRIPT := preload("res://features/vegetation/plant_response/plant_spring.gd")

## Shared, intentionally narrow list of rooted soft plants. Unrooted petals and
## structural foliage remain wind-only; placement and runtime use one catalog.
const ROOTED_PLANT_SCENES := {
	"res://assets/environment/woodland/valley_flora/crossing_arching_bellflowers.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_flora/mixed_bellflower_cluster.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_flora/valley_bellflowers.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_flora/valley_leaf_shrub.glb": {"reach": 0.82, "strength": 0.28},
	"res://assets/environment/woodland/valley_understory/crossing_rounded_blossoms.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_understory/painted_clover.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/valley_understory/painted_mixed_blooms.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_understory/painted_shrub.glb": {"reach": 0.82, "strength": 0.28},
	"res://assets/environment/woodland/valley_understory/painted_violets.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_understory/painted_woodland_blooms.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_understory/violet_tussock.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/valley_understory/woodland_blossoms.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/valley_lotus/lotus_bloom.glb": {"reach": 0.55, "strength": 0.14},
	"res://assets/environment/woodland/forest/bellflower_arch.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/forest/clover_patch.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/forest/flower_cluster.glb": {"reach": 0.72, "strength": 0.23},
	"res://assets/environment/woodland/forest/wildflower_sprout.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/clover_bank/bank_arch_tuft.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/clover_bank/bank_clover.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/clover_bank/bank_satin_grass.glb": {"reach": 0.52, "strength": 0.13},
	"res://assets/environment/woodland/forest/moss_tuft.glb": {"reach": 0.52, "strength": 0.15},
}

@export var runner: ParkourController

var _actor_view: ChibiActorReadView
var _actor_wind: RunnerWindField3D

var response_enabled := true
var _plants: Dictionary[int, PlantProximitySpring] = {}
var _plant_buckets: Dictionary = {}
var _active_plants: Dictionary[int, bool] = {}
var _level_root: Node3D
var _excluded_roots: Array[Node3D] = []


func _ready() -> void:
	process_priority = -1
	_connect_tree_signals()
	response_enabled = not OS.get_cmdline_user_args().has("--vegetation-response=off")
	set_physics_process(response_enabled and (is_instance_valid(runner) or _actor_view != null and _actor_view.is_available()))


func _enter_tree() -> void:
	_connect_tree_signals()
	if is_instance_valid(_level_root):
		call_deferred("_register_level_subtree")


func bind_runner(target_runner: ParkourController) -> void:
	_actor_view = null
	_actor_wind = null
	runner = target_runner
	response_enabled = not OS.get_cmdline_user_args().has("--vegetation-response=off")
	set_physics_process(response_enabled and (is_instance_valid(runner) or _actor_view != null and _actor_view.is_available()))


## Bind the Adaptive actor through its value-only view.
func bind_actor_level(level_root: Node3D, view: ChibiActorReadView, wind: RunnerWindField3D,
		excluded_roots: Array[Node3D] = []) -> void:
	_level_root = level_root
	_excluded_roots = excluded_roots.duplicate()
	_actor_view = view
	_actor_wind = wind
	runner = null
	response_enabled = not OS.get_cmdline_user_args().has("--vegetation-response=off")
	set_physics_process(response_enabled and view != null and view.is_available())
	_connect_tree_signals()
	if is_instance_valid(level_root):
		_register_subtree(level_root)


## Owns placement discovery for one playable level, including nested and streamed
## additions. Repeated binds and scans are safe; explicit growables share this node.
func bind_level(level_root: Node3D, target_runner: ParkourController,
		excluded_roots: Array[Node3D] = []) -> void:
	_level_root = level_root
	_excluded_roots = excluded_roots.duplicate()
	bind_runner(target_runner)
	_connect_tree_signals()
	if is_instance_valid(_level_root):
		_register_subtree(_level_root)


func _connect_tree_signals() -> void:
	var tree := get_tree()
	if tree == null:
		return
	if not tree.node_removed.is_connected(_on_node_removed):
		tree.node_removed.connect(_on_node_removed)
	if not tree.node_added.is_connected(_on_node_added):
		tree.node_added.connect(_on_node_added)


func _register_level_subtree() -> void:
	if is_inside_tree() and is_instance_valid(_level_root) and _level_root.is_inside_tree():
		_register_subtree(_level_root)


static func is_rooted_scene_path(scene_path: String) -> bool:
	return ROOTED_PLANT_SCENES.has(scene_path)


func _register_subtree(node: Node) -> void:
	if node is Node3D:
		_register_authored_root(node as Node3D)
	for child in node.get_children():
		_register_subtree(child)


func _on_node_added(node: Node) -> void:
	if not node is Node3D or not is_instance_valid(_level_root):
		return
	if node == _level_root or _level_root.is_ancestor_of(node):
		call_deferred("_register_authored_root", node as Node3D)


func _register_authored_root(root: Node3D) -> void:
	if not is_instance_valid(root) or not root.is_inside_tree() or not is_rooted_scene_path(root.scene_file_path):
		return
	for excluded_root in _excluded_roots:
		if not is_instance_valid(excluded_root):
			continue
		if excluded_root == root or excluded_root.is_ancestor_of(root):
			return
	var ancestor := root.get_parent()
	while ancestor != null and ancestor != _level_root:
		if ancestor.scene_file_path == root.scene_file_path:
			return
		ancestor = ancestor.get_parent()
	var definition: Dictionary = ROOTED_PLANT_SCENES[root.scene_file_path]
	var meshes: Array[MeshInstance3D] = []
	_collect_foliage_meshes(root, meshes)
	if meshes.is_empty():
		return
	register_authored_plant(root, meshes, float(definition["reach"]), float(definition["strength"]))


func _collect_foliage_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		var mesh := node as MeshInstance3D
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface)
			if material is ShaderMaterial and (material as ShaderMaterial).shader == FOLIAGE_SHADER:
				out.append(mesh)
				break
			# Lotus imports may retain their old StandardMaterial until AmbientBreeze
			# binds the narrowly scoped runtime fallback.
			if root_scene_is_lotus(node) and material is StandardMaterial3D:
				out.append(mesh)
				break
	for child in node.get_children():
		_collect_foliage_meshes(child, out)


func root_scene_is_lotus(node: Node) -> bool:
	while node != null and node != _level_root:
		if node.scene_file_path == "res://assets/environment/woodland/valley_lotus/lotus_bloom.glb":
			return true
		node = node.get_parent()
	return false


## Explicitly registers a growable's currently visible stage. Heights are authored
## in world meters and compared with the runner's upright capsule height.
func register_plant(root: Node3D, foliage_meshes: Array[MeshInstance3D], active_stage_height: float,
		reach: float = 0.72, strength: float = 0.23) -> bool:
	return _register_plant(root, foliage_meshes, active_stage_height, reach, strength, true)


## Updates or registers a growable after its active growth stage changes.
## A stage at or above Chibi's standing height unregisters and resets its old meshes.
func set_plant_stage(root: Node3D, foliage_meshes: Array[MeshInstance3D], active_stage_height: float,
		reach: float = 0.72, strength: float = 0.23) -> bool:
	return _register_plant(root, foliage_meshes, active_stage_height, reach, strength, true)


## Registers existing Valley-authored foliage whose response predates stage sizing.
## New growables should use register_plant() and its standing-height check.
func register_authored_plant(root: Node3D, foliage_meshes: Array[MeshInstance3D],
		reach: float, strength: float) -> bool:
	return _register_plant(root, foliage_meshes, 0.0, reach, strength, false)


func unregister_plant(root: Node3D) -> void:
	if not is_instance_valid(root):
		return
	_remove_plant(root.get_instance_id())


func is_stage_eligible(active_stage_height: float) -> bool:
	if _actor_view != null:
		return active_stage_height >= 0.0 and active_stage_height < _actor_view.get_standing_height()
	if active_stage_height < 0.0 or not is_instance_valid(runner) or runner.config == null:
		return false
	var upright_scale := runner.global_basis.y.length()
	var standing_height := runner.config.capsule_height * upright_scale
	return active_stage_height < standing_height


func get_registered_plant_count() -> int:
	return _plants.size()


func is_plant_registered(root: Node3D) -> bool:
	return is_instance_valid(root) and _plants.has(root.get_instance_id())


func get_active_plant_count() -> int:
	return _active_plants.size()


func _register_plant(root: Node3D, foliage_meshes: Array[MeshInstance3D], active_stage_height: float,
		reach: float, strength: float, enforce_height: bool) -> bool:
	if not is_instance_valid(root) or not root.is_inside_tree():
		return false
	var id := root.get_instance_id()
	if enforce_height and not is_stage_eligible(active_stage_height):
		_remove_plant(id)
		return false
	var valid_meshes: Array[MeshInstance3D] = []
	for mesh_instance in foliage_meshes:
		if is_instance_valid(mesh_instance) and mesh_instance.is_inside_tree() \
				and (not enforce_height or _has_foliage_shader(mesh_instance)):
			valid_meshes.append(mesh_instance)
	if valid_meshes.is_empty():
		_remove_plant(id)
		return false

	# Reset the previous stage before replacing its targets so no live mesh keeps
	# an old per-instance bend after a growth transition.
	_remove_plant(id)
	var spring: PlantProximitySpring = PLANT_SPRING_SCRIPT.new()
	spring.anchor = root
	spring.mesh = valid_meshes[0]
	spring.meshes = valid_meshes
	spring.reach = maxf(0.08, reach)
	spring.strength = maxf(0.0, strength)
	spring.cell = _plant_cell(root.global_position)
	_plants[id] = spring
	var plant_ids: Array = _plant_buckets.get(spring.cell, [])
	plant_ids.append(id)
	_plant_buckets[spring.cell] = plant_ids
	return true


func _has_foliage_shader(mesh_instance: MeshInstance3D) -> bool:
	if mesh_instance.mesh == null:
		return false
	for surface in mesh_instance.mesh.get_surface_count():
		var material := mesh_instance.get_active_material(surface)
		if material is ShaderMaterial and (material as ShaderMaterial).shader == FOLIAGE_SHADER:
			return true
	return false


func _remove_plant(id: int) -> void:
	var spring: PlantProximitySpring = _plants.get(id)
	if spring == null:
		return
	var plant_ids: Array = _plant_buckets.get(spring.cell, [])
	plant_ids.erase(id)
	if plant_ids.is_empty():
		_plant_buckets.erase(spring.cell)
	else:
		_plant_buckets[spring.cell] = plant_ids
	_active_plants.erase(id)
	spring.reset()
	_plants.erase(id)


func _on_node_removed(node: Node) -> void:
	if node is Node3D:
		_remove_plant(node.get_instance_id())


func _physics_process(delta: float) -> void:
	if _actor_view != null:
		if not _actor_view.is_available():
			set_physics_process(false)
			return
	elif not is_instance_valid(runner):
		set_physics_process(false)
		return
	var player: Vector3
	var dry: bool
	if _actor_view != null:
		player = _actor_view.get_world_position()
		dry = not _actor_view.has_active_water()
	else:
		var read_view := runner.get_read_view()
		player = read_view.get_world_position()
		dry = not read_view.has_active_water()
	var nearby := _plant_ids_near(player)
	for id in nearby:
		_active_plants[id] = true
	for id in _active_plants.keys():
		var spring: PlantProximitySpring = _plants.get(id)
		if spring == null or not is_instance_valid(spring.anchor) or not spring.anchor.is_inside_tree():
			_remove_plant(id)
			continue
		var in_range: bool = nearby.has(id)
		var height := player.y - spring.anchor.global_position.y
		var weight := 1.0 - smoothstep(0.3, 0.8, absf(height)) if dry and in_range else 0.0
		var gust := _field_gust_at(spring.anchor.global_position)
		spring.tick(player, weight, delta, gust)
		if not in_range and gust.is_zero_approx() and spring.is_settled():
			spring.reset()
			_active_plants.erase(id)


func _plant_ids_near(player: Vector3) -> Array[int]:
	var first := _plant_cell(player - Vector3(ACTIVE_RADIUS, 0.0, ACTIVE_RADIUS))
	var last := _plant_cell(player + Vector3(ACTIVE_RADIUS, 0.0, ACTIVE_RADIUS))
	var nearby: Array[int] = []
	for z in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, z)
			var plant_ids: Array = _plant_buckets.get(cell, [])
			for id: int in plant_ids:
				var spring: PlantProximitySpring = _plants.get(id)
				if spring == null or not is_instance_valid(spring.anchor):
					continue
				if spring.anchor.global_position.distance_squared_to(player) <= ACTIVE_RADIUS * ACTIVE_RADIUS:
					nearby.append(id)
	return nearby


func _plant_cell(position: Vector3) -> Vector2i:
	return Vector2i(floori(position.x / CELL_SIZE), floori(position.z / CELL_SIZE))


func _field_gust_at(position: Vector3) -> Vector3:
	var field: RunnerWindField3D = _actor_wind if _actor_view != null else (runner.wind_field if is_instance_valid(runner) and is_instance_valid(runner.wind_field) else null)
	if field == null:
		return Vector3.ZERO
	var gust: Vector3 = field.flow_velocity_at(position)
	gust.y = 0.0
	return gust


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)
	if tree != null and tree.node_removed.is_connected(_on_node_removed):
		tree.node_removed.disconnect(_on_node_removed)
	for id in _plants.keys():
		_remove_plant(id)
