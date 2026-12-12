extends Node3D

const MOSS_SHADER := preload("res://levels/first_steps/shaders/creek_cushion_response.gdshader")
const PLANT_PROXIMITY_RESPONSE_SCRIPT := preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const FLOWER_RESPONSE_RADIUS := 1.5
const LOCAL_PLANT_EXIT_RADIUS := 11.0

@export var runner: ParkourController
@export var terrain: Terrain3D
@export var leafy_plant: Node3D


var flower := PlantProximitySpring.new()
var shrub := PlantProximitySpring.new()
var cushion_pose := Vector3.ZERO
var sole_contacts := [Vector3.ZERO, Vector3.ZERO]
var response_enabled := true
var _cushion: MeshInstance3D
var _moss_material: ShaderMaterial
var _moss_bounds: AABB
var _cushion_velocity := Vector3.ZERO
var _grass_interaction: ReactiveGrassInteraction
var _local_plants_active := false
var _meadow_flowers: Dictionary[int, PlantProximitySpring] = {}
var _plant_response: PlantProximityResponse
var _level_root: Node

@onready var _meadow := $InteractiveMeadow


func _ready() -> void:
	response_enabled = not OS.get_cmdline_user_args().has("--vegetation-response=off")
	_level_root = runner.get_parent()
	process_priority = -1
	_setup_grass()
	var bloom := $Bellflower as Node3D
	bloom.global_position.y = terrain.data.get_height(bloom.global_position)
	flower.mesh = _mesh_in(bloom)
	flower.anchor = bloom
	flower.meshes = [flower.mesh]
	flower.reach = 0.65
	flower.strength = 0.28
	shrub.mesh = _mesh_in(leafy_plant)
	shrub.anchor = leafy_plant
	shrub.meshes = [shrub.mesh]
	shrub.reach = 0.88
	shrub.strength = 0.36
	flower.mesh.extra_cull_margin = maxf(flower.mesh.extra_cull_margin, 0.35)
	shrub.mesh.extra_cull_margin = maxf(shrub.mesh.extra_cull_margin, 0.4)
	var moss := $TrailCushion as Node3D
	var ground: float = terrain.data.get_height(moss.global_position)
	var slope: Vector3 = terrain.data.get_normal(moss.global_position)
	moss.global_basis = Basis(Quaternion(Vector3.UP, slope.normalized())).scaled(Vector3.ONE * 0.44)
	moss.global_position.y = ground - 0.034
	_cushion = _mesh_in(moss)
	_setup_moss()
	_plant_response = PLANT_PROXIMITY_RESPONSE_SCRIPT.new() as PlantProximityResponse
	_plant_response.name = "PlantProximityResponse"
	add_child(_plant_response)
	_plant_response.bind_runner(runner)
	_connect_rooted_plant_registry()
	set_physics_process(response_enabled)
	set_process(response_enabled)


func _setup_grass() -> void:
	_grass_interaction = ReactiveGrassInteraction.new()
	_grass_interaction.name = "GrassInteraction"
	add_child(_grass_interaction)
	_grass_interaction.bind_runner(runner, [_meadow])


func _exit_tree() -> void:
	_meadow_flowers.clear()


func _tick_meadow_flowers(player: Vector3, dry: bool, delta: float) -> void:
	var nearby: Array[MeshInstance3D] = _meadow.flowers_near(player, FLOWER_RESPONSE_RADIUS)
	for id in _meadow_flowers.keys():
		var plant: PlantProximitySpring = _meadow_flowers[id]
		if not is_instance_valid(plant.mesh) or not plant.mesh.is_inside_tree():
			_meadow_flowers.erase(id)
			continue
		var in_range := nearby.has(plant.mesh)
		if in_range:
			continue
		var gust := _field_gust_at(plant.mesh.global_position)
		plant.tick(player, 0.0, delta, gust)
		if gust.is_zero_approx() and plant.is_settled():
			plant.reset()
			_meadow_flowers.erase(id)
	for mesh in nearby:
		var id := mesh.get_instance_id()
		var plant: PlantProximitySpring = _meadow_flowers.get(id)
		if plant == null:
			plant = PlantProximitySpring.new()
			plant.mesh = mesh
			plant.anchor = mesh
			plant.meshes = [mesh]
			plant.reach = 0.50
			plant.strength = 0.17
			_meadow_flowers[id] = plant
		var height := player.y - mesh.global_position.y
		var weight := 1.0 - smoothstep(0.3, 0.8, absf(height)) if dry else 0.0
		plant.tick(player, weight, delta, _field_gust_at(mesh.global_position))


func _connect_rooted_plant_registry() -> void:
	var exclusions: Array[Node3D] = [$Bellflower, leafy_plant]
	_plant_response.bind_level(_level_root as Node3D, runner, exclusions)


func get_active_plant_count() -> int:
	var rooted_count := _plant_response.get_active_plant_count() if is_instance_valid(_plant_response) else 0
	return rooted_count + _meadow_flowers.size() + (2 if _local_plants_active else 0)


func _field_gust_at(position: Vector3) -> Vector3:
	var field := runner.wind_field if is_instance_valid(runner.wind_field) else null
	if field == null:
		return Vector3.ZERO
	var gust: Vector3 = field.flow_velocity_at(position)
	gust.y = 0.0
	return gust


func _mesh_in(prop: Node3D) -> MeshInstance3D:
	if prop is MeshInstance3D:
		return prop
	return prop.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _setup_moss() -> void:
	var base := _cushion.get_active_material(0) as StandardMaterial3D
	_moss_bounds = _cushion.get_aabb()
	var center := _moss_bounds.get_center()
	var half := _moss_bounds.size * 0.5
	_moss_material = ShaderMaterial.new()
	_moss_material.shader = MOSS_SHADER
	_moss_material.set_shader_parameter("base_color", base.albedo_color)
	_moss_material.set_shader_parameter("base_texture", base.albedo_texture)
	_moss_material.set_shader_parameter("normal_texture", base.normal_texture)
	_moss_material.set_shader_parameter("normal_strength", base.normal_scale)
	_moss_material.set_shader_parameter("roughness", base.roughness)
	_moss_material.set_shader_parameter("specular", base.metallic_specular)
	_moss_material.set_shader_parameter("uv_scale", Vector2(base.uv1_scale.x, base.uv1_scale.y))
	_moss_material.set_shader_parameter("uv_offset", Vector2(base.uv1_offset.x, base.uv1_offset.y))
	_moss_material.set_shader_parameter("footprint_bounds", Vector4(center.x, center.z, half.x, half.z))
	_moss_material.set_shader_parameter("height_bounds", Vector2(_moss_bounds.position.y, _moss_bounds.size.y))
	_cushion.set_surface_override_material(0, _moss_material)
	_cushion.extra_cull_margin = maxf(_cushion.extra_cull_margin, 0.22)


func _physics_process(delta: float) -> void:
	var runner_read_view := runner.get_read_view()
	var player := runner_read_view.get_world_position()
	var dry := not runner_read_view.has_active_water()
	_tick_meadow_flowers(player, dry, delta)
	if player.distance_squared_to(_cushion.global_position) > LOCAL_PLANT_EXIT_RADIUS * LOCAL_PLANT_EXIT_RADIUS:
		if _local_plants_active:
			_local_plants_active = false
			flower.reset()
			shrub.reset()
			cushion_pose = Vector3.ZERO
			_cushion_velocity = Vector3.ZERO
			sole_contacts = [Vector3.ZERO, Vector3.ZERO]
			_upload_moss_pose()
		return
	_local_plants_active = true
	var grounded := dry and runner_read_view.is_grounded() \
		and runner_read_view.get_movement_mode() == "Locomotion"
	var flower_height := player.y - flower.mesh.global_position.y
	var shrub_height := player.y - shrub.mesh.global_position.y
	flower.tick(player, 1.0 - smoothstep(0.3, 0.8, absf(flower_height)) if dry else 0.0,
		delta, _field_gust_at(flower.mesh.global_position))
	shrub.tick(player, 1.0 - smoothstep(0.3, 0.8, absf(shrub_height)) if dry else 0.0,
		delta, _field_gust_at(shrub.mesh.global_position))
	_update_contact(0, grounded, delta)
	_update_contact(1, grounded, delta)
	var body := _cushion.to_local(player)
	var pressure := (1.0 - smoothstep(0.45, 1.10, _radius_at(body))) if grounded else 0.0
	var speed := runner.get_real_velocity()
	speed.y = 0.0
	var lean := _cushion.global_basis.inverse() * (speed.limit_length(2.7) * 0.065 * pressure)
	var target := Vector3(lean.x, pressure * 0.21, lean.z)
	_cushion_velocity += (118.0 * (target - cushion_pose) - 8.2 * _cushion_velocity) * delta
	cushion_pose += _cushion_velocity * delta
	_upload_moss_pose()


func _upload_moss_pose() -> void:
	_moss_material.set_shader_parameter("cushion_pose", cushion_pose)
	_moss_material.set_shader_parameter("sole_left", sole_contacts[0])
	_moss_material.set_shader_parameter("sole_right", sole_contacts[1])


func _update_contact(side: int, grounded: bool, delta: float) -> void:
	var contact: Vector3 = sole_contacts[side]
	var weight := 0.0
	if grounded and runner.pose_mod != null:
		var planted := runner.pose_mod.get_ground_press_contact(side)
		var sole: Vector3 = planted.get("point", runner.pose_mod.get_visible_sole_world(side))
		if sole.is_finite() and absf(sole.y - runner.get_read_view().get_world_position().y) < 0.16:
			var local_sole := _cushion.to_local(sole)
			weight = 1.0 - smoothstep(0.60, 0.98, _radius_at(local_sole))
			if weight > 0.0:
				contact.x = local_sole.x
				contact.y = local_sole.z
	contact.z = move_toward(contact.z, weight, delta / (0.055 if weight > contact.z else 0.18))
	sole_contacts[side] = contact


func _radius_at(local_position: Vector3) -> float:
	var center := _moss_bounds.get_center()
	var half := _moss_bounds.size * 0.5
	return Vector2((local_position.x - center.x) / half.x, (local_position.z - center.z) / half.z).length()
