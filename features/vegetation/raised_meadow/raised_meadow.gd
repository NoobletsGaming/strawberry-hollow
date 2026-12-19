@tool
extends Node3D
class_name RaisedMeadow

const FOLIAGE_SHADER: Shader = preload("res://assets/environment/woodland/foliage.gdshader")
const PLANT_RESPONSE_SCRIPT := preload("res://features/vegetation/plant_response/plant_proximity_response.gd")
const SH_GRASS_PILOT := preload("res://features/vegetation/raised_meadow/sh_grass_pilot.gd")

@onready var _grass_interaction: ReactiveGrassInteraction = $GrassInteraction
@onready var _grass_patch: ReactiveGrassPatch = $GrassPatch
@onready var _small_mushroom_a: Node3D = $SmallMushroomA
@onready var _small_mushroom_a_model: Node3D = $SmallMushroomA/Model
@onready var _small_mushroom_b: Node3D = $SmallMushroomB
@onready var _small_mushroom_b_model: Node3D = $SmallMushroomB/Model
@onready var _small_bellflowers: Node3D = $SmallBellflowers
@onready var _small_bellflowers_model: Node3D = $SmallBellflowers/Model

var _plant_response: PlantProximityResponse


## Bind the reusable meadow to the runner owned by the level instance.
## Keeping this explicit lets the feature open as a standalone editor scene.
func bind_runner(player: ParkourController, shared_response: PlantProximityResponse = null,
		breeze: WoodlandAmbientBreeze = null) -> void:
	if Engine.is_editor_hint():
		return
	if OS.get_cmdline_user_args().has("--sh-grass"):
		_enable_grass_pilot(player, breeze)
	else:
		_grass_interaction.bind_runner(player, [_grass_patch])
	if shared_response != null:
		_plant_response = shared_response
	elif _plant_response == null:
		_plant_response = PLANT_RESPONSE_SCRIPT.new() as PlantProximityResponse
		_plant_response.name = "PlantProximityResponse"
		add_child(_plant_response)
	if shared_response == null:
		_plant_response.bind_runner(player)
	_register_sample_plant(_small_mushroom_a, _small_mushroom_a_model, 0.60, 0.15)
	_register_sample_plant(_small_mushroom_b, _small_mushroom_b_model, 0.56, 0.13)
	_register_sample_plant(_small_bellflowers, _small_bellflowers_model, 0.66, 0.28)


func _enable_grass_pilot(player: ParkourController, breeze: WoodlandAmbientBreeze) -> void:
	if has_node("ShGrassPilot"):
		return
	# Keep the original patch intact for the default path and comparison.
	_grass_patch.visible = false
	var pilot := SH_GRASS_PILOT.new()
	pilot.name = "ShGrassPilot"
	pilot.transform = _grass_patch.transform
	add_child(pilot)
	pilot.configure(player, breeze, _grass_patch.patch_size, _grass_patch.seed)


func _register_sample_plant(root: Node3D, model: Node3D, reach: float, strength: float) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(model, meshes)
	if meshes.is_empty():
		return
	var active_stage_height := 0.0
	for mesh in meshes:
		_prepare_foliage_materials(mesh)
		active_stage_height = maxf(active_stage_height, _active_height_above_root(mesh, root))
	_plant_response.register_plant(root, meshes, active_stage_height, reach, strength)


func _active_height_above_root(mesh: MeshInstance3D, root: Node3D) -> float:
	var world_bounds: AABB = mesh.global_transform * mesh.mesh.get_aabb()
	return maxf(world_bounds.end.y - root.global_position.y, 0.0)


func _collect_meshes(node: Node, meshes: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		meshes.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, meshes)


func _prepare_foliage_materials(mesh: MeshInstance3D) -> void:
	var local_bounds := mesh.mesh.get_aabb()
	var plant_height := maxf(local_bounds.end.y, 0.12)
	for surface in mesh.mesh.get_surface_count():
		var source := mesh.get_active_material(surface)
		if source is ShaderMaterial and (source as ShaderMaterial).shader == FOLIAGE_SHADER:
			continue
		if source is StandardMaterial3D:
			mesh.set_surface_override_material(surface, _make_foliage_material(source as StandardMaterial3D, plant_height))


func _make_foliage_material(source: StandardMaterial3D, plant_height: float) -> ShaderMaterial:
	var foliage := ShaderMaterial.new()
	foliage.shader = FOLIAGE_SHADER
	foliage.set_shader_parameter("base_color", source.albedo_color)
	foliage.set_shader_parameter("roughness", source.roughness)
	foliage.set_shader_parameter("shininess", source.metallic_specular)
	foliage.set_shader_parameter("plant_height", plant_height)
	foliage.set_shader_parameter("wind_amplitude", 0.0)
	if source.albedo_texture != null:
		foliage.set_shader_parameter("color_map", source.albedo_texture)
		foliage.set_shader_parameter("use_color_map", true)
	if source.normal_enabled and source.normal_texture != null:
		foliage.set_shader_parameter("normal_map", source.normal_texture)
		foliage.set_shader_parameter("normal_strength", source.normal_scale)
	if source.roughness_texture != null:
		foliage.set_shader_parameter("roughness_map", source.roughness_texture)
		foliage.set_shader_parameter("use_roughness_map", true)
	return foliage
