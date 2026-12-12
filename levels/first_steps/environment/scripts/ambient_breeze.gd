class_name FirstStepsAmbientBreeze
extends Node

## Valley-only ambient motion. Foliage keeps its authored shader amplitude and
## fixed roots; the runner receives a small post-spring pose offset only.

const FOLIAGE_SHADER: Shader = preload("res://assets/environment/woodland/foliage.gdshader")
const ROOTED_WIND_AMPLITUDE_SCALE := 1.65
const WIND_ANGULAR_SPEED := 1.122
const BREEZE_MODIFIER_SCRIPT := preload("res://levels/first_steps/environment/scripts/ambient_breeze_modifier.gd")
const LOTUS_BLOOM_SCENE := "res://assets/environment/woodland/valley_lotus/lotus_bloom.glb"
const LOTUS_BLOOM_HEIGHT := 0.32135
const LOTUS_BLOOM_WIND_AMPLITUDE := 0.014
const BREEZE_VECTOR_GLOBAL := &"first_steps_breeze_vector_world"
const BREEZE_STRENGTH_GLOBAL := &"first_steps_breeze_strength"
const BREEZE_PHASE_GLOBAL := &"first_steps_breeze_phase"

@export var runner_path: NodePath = NodePath("../ChibiRunner")
@export var foliage_root_path: NodePath = NodePath("../Dressing")
@export_range(0.0, 1.0, 0.01) var breeze_strength: float:
	get:
		return _breeze_strength
	set(value):
		_breeze_strength = clampf(value, 0.0, 1.0)
		_apply_foliage_strength()
		_publish_breeze_strength()

@export var breeze_enabled: bool:
	get:
		return _breeze_enabled
	set(value):
		_breeze_enabled = value
		_apply_foliage_strength()
		_publish_breeze_strength()

var _breeze_strength := 0.72
var _breeze_enabled := true
var _breeze_phase := 0.0
var _runner: ParkourController
var _modifier: FirstStepsAmbientBreezeModifier
var _foliage_materials: Array[Dictionary] = []
var _foliage_materials_by_source: Dictionary = {}
var _managed_foliage_material_ids: Dictionary[int, ShaderMaterial] = {}
var _level_root: Node
var _configured_runner: ParkourController
var _configured_level_root: Node3D
var _animate_character := true


## Allows another level to use the same clock and material binding without
## adding a second breeze implementation or the Valley character pose modifier.
func configure_level(level_root: Node3D, runner: ParkourController, animate_character := false) -> void:
	_configured_level_root = level_root
	_configured_runner = runner
	_animate_character = animate_character


func _ready() -> void:
	var foliage_root: Node
	if is_instance_valid(_configured_level_root):
		_level_root = _configured_level_root
		foliage_root = _configured_level_root
		_runner = _configured_runner
	else:
		foliage_root = get_node_or_null(foliage_root_path)
		_level_root = foliage_root.get_parent() if foliage_root != null else null
		var runner_node := get_node_or_null(runner_path)
		if _level_root == null and runner_node != null:
			_level_root = runner_node.get_parent()
		_runner = runner_node as ParkourController
	_publish_breeze_clock()
	_publish_breeze_strength()
	get_tree().node_added.connect(_on_scene_node_added)
	if foliage_root == null:
		push_error("First Steps ambient breeze could not find its Dressing root.")
	else:
		# Scan the whole playable level so moss and rooted flowers inside nested
		# features or later course additions receive the same breeze binding.
		_bind_foliage_materials(_level_root if is_instance_valid(_level_root) else foliage_root)
	_apply_foliage_strength()

	if _runner == null:
		push_error("First Steps ambient breeze could not find ChibiRunner.")
		return
	if _animate_character:
		call_deferred("_attach_character_modifier")


func _attach_character_modifier() -> void:
	if not is_instance_valid(_runner):
		return
	var skeleton := _find_skeleton(_runner)
	if skeleton == null:
		push_error("First Steps ambient breeze could not find Chibi's Skeleton3D.")
		return
	_modifier = BREEZE_MODIFIER_SCRIPT.new() as FirstStepsAmbientBreezeModifier
	_modifier.name = "AmbientBreezeModifier"
	_modifier.configure(self, _runner)
	skeleton.add_child(_modifier)


func _process(delta: float) -> void:
	_breeze_phase = fposmod(_breeze_phase + maxf(delta, 0.0) * WIND_ANGULAR_SPEED, TAU)
	_publish_breeze_clock()


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(BREEZE_VECTOR_GLOBAL, Vector3.ZERO)
	RenderingServer.global_shader_parameter_set(BREEZE_STRENGTH_GLOBAL, 0.0)
	RenderingServer.global_shader_parameter_set(BREEZE_PHASE_GLOBAL, 0.0)
	var tree := get_tree()
	if tree != null and tree.node_added.is_connected(_on_scene_node_added):
		tree.node_added.disconnect(_on_scene_node_added)


func _publish_breeze_clock() -> void:
	RenderingServer.global_shader_parameter_set(BREEZE_VECTOR_GLOBAL, get_breeze_vector_world())
	RenderingServer.global_shader_parameter_set(BREEZE_PHASE_GLOBAL, _breeze_phase)


func _publish_breeze_strength() -> void:
	if is_inside_tree():
		RenderingServer.global_shader_parameter_set(BREEZE_STRENGTH_GLOBAL, get_effective_strength())


func _input(event: InputEvent) -> void:
	if not OS.is_debug_build() or get_tree().paused or not event is InputEventKey:
		return
	var focused_control := get_viewport().gui_get_focus_owner()
	if focused_control is LineEdit or focused_control is TextEdit:
		return
	var key_event := event as InputEventKey
	if key_event.pressed and not key_event.echo and key_event.physical_keycode == KEY_B:
		set_breeze_enabled(not _breeze_enabled)
		get_viewport().set_input_as_handled()


## Toggle both the valley foliage and the additive scarf/ahoge response.
## Foliage changes immediately; character motion fades over a short response.
func set_breeze_enabled(value: bool) -> void:
	breeze_enabled = value


func is_breeze_enabled() -> bool:
	return _breeze_enabled


func get_effective_strength() -> float:
	return _breeze_strength if _breeze_enabled else 0.0


func get_foliage_material_count() -> int:
	return _foliage_materials.size()


func get_breeze_phase() -> float:
	return _breeze_phase


## Same slow two-axis wave used by foliage.gdshader, expressed in world XZ.
func get_breeze_vector_world() -> Vector3:
	return Vector3(sin(_breeze_phase), 0.0, 0.62 * sin(_breeze_phase + 1.1))


func _on_scene_node_added(node: Node) -> void:
	if _node_belongs_to_level(node) and node is MeshInstance3D:
		_bind_mesh_foliage(node as MeshInstance3D)


func _node_belongs_to_level(node: Node) -> bool:
	return is_instance_valid(_level_root) and (_level_root == node or _level_root.is_ancestor_of(node))


func _bind_foliage_materials(root: Node) -> void:
	if root is MeshInstance3D:
		_bind_mesh_foliage(root as MeshInstance3D)
	for child in root.get_children():
		_bind_foliage_materials(child)


func _bind_mesh_foliage(mesh_instance: MeshInstance3D) -> void:
	if mesh_instance.mesh == null:
		return
	var lotus_instance := _is_lotus_bloom_instance(mesh_instance)
	var rooted_plant_instance := _is_rooted_plant_instance(mesh_instance)
	if mesh_instance.material_override != null:
		var override_clone := _get_foliage_clone(mesh_instance.material_override, lotus_instance, rooted_plant_instance)
		if override_clone != null:
			mesh_instance.material_override = override_clone
		return

	for surface in mesh_instance.mesh.get_surface_count():
		var source := mesh_instance.get_surface_override_material(surface)
		if source == null:
			source = mesh_instance.mesh.surface_get_material(surface)
		var clone := _get_foliage_clone(source, lotus_instance, rooted_plant_instance)
		if clone != null:
			mesh_instance.set_surface_override_material(surface, clone)


func _get_foliage_clone(source: Material, allow_lotus_fallback := false,
		rooted_plant_instance := false) -> ShaderMaterial:
	if source == null:
		return null
	var source_id := source.get_instance_id()
	var cache_key := "%d:%s" % [source_id, "rooted" if rooted_plant_instance else "general"]
	if _foliage_materials_by_source.has(cache_key):
		return _foliage_materials_by_source[cache_key] as ShaderMaterial
	if _managed_foliage_material_ids.has(source_id):
		return _managed_foliage_material_ids[source_id] as ShaderMaterial
	var source_material := source as ShaderMaterial
	var base_amplitude := 0.0
	var clone: ShaderMaterial
	if source_material != null and source_material.shader == FOLIAGE_SHADER:
		var amplitude_parameter: Variant = source_material.get_shader_parameter("wind_amplitude")
		if amplitude_parameter is float or amplitude_parameter is int:
			base_amplitude = amplitude_parameter
		clone = source_material.duplicate(true) as ShaderMaterial
	elif allow_lotus_fallback and source is StandardMaterial3D:
		base_amplitude = LOTUS_BLOOM_WIND_AMPLITUDE
		clone = _make_lotus_foliage_material(source as StandardMaterial3D)
	else:
		return null
	if clone == null:
		return null
	clone.resource_name = "%s Ambient Breeze" % source.resource_name
	clone.set_shader_parameter("wind_amplitude", base_amplitude * get_effective_strength())
	clone.set_shader_parameter("wind_amplitude_scale",
		ROOTED_WIND_AMPLITUDE_SCALE if rooted_plant_instance else 1.0)
	clone.set_shader_parameter("use_ambient_wind_phase", true)
	var material_entry := {
		"material": clone,
		"base_amplitude": base_amplitude,
	}
	_foliage_materials.append(material_entry)
	_foliage_materials_by_source[cache_key] = clone
	_managed_foliage_material_ids[clone.get_instance_id()] = clone
	return clone


func _make_lotus_foliage_material(source: StandardMaterial3D) -> ShaderMaterial:
	# Lotus Bloom still imports through StandardMaterial recipes. Give this one
	# grounded flower the shared foliage response at runtime without changing its
	# imported cache or touching other water and woodland dressing.
	var foliage := ShaderMaterial.new()
	foliage.shader = FOLIAGE_SHADER
	foliage.set_shader_parameter("base_color", source.albedo_color)
	foliage.set_shader_parameter("roughness", source.roughness)
	foliage.set_shader_parameter("shininess", source.metallic_specular)
	foliage.set_shader_parameter("plant_height", LOTUS_BLOOM_HEIGHT)
	foliage.set_shader_parameter("wind_amplitude", LOTUS_BLOOM_WIND_AMPLITUDE)
	foliage.set_shader_parameter("vertex_tint", 1.0)
	foliage.set_shader_parameter("transmission", 0.12)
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


func _is_lotus_bloom_instance(mesh_instance: MeshInstance3D) -> bool:
	var node: Node = mesh_instance
	while node != null:
		if node.scene_file_path == LOTUS_BLOOM_SCENE:
			return true
		node = node.get_parent()
	return false


func _is_rooted_plant_instance(mesh_instance: MeshInstance3D) -> bool:
	var node: Node = mesh_instance
	while node != null and node != _level_root:
		if PlantProximityResponse.is_rooted_scene_path(node.scene_file_path):
			return true
		node = node.get_parent()
	return false


func _apply_foliage_strength() -> void:
	var effective_strength := get_effective_strength()
	for material_entry in _foliage_materials:
		var material := material_entry["material"] as ShaderMaterial
		var base_amplitude: float = material_entry["base_amplitude"]
		material.set_shader_parameter("wind_amplitude", base_amplitude * effective_strength)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var skeleton := _find_skeleton(child)
		if skeleton != null:
			return skeleton
	return null
