extends Node3D

const FULL_RELIEF_DISTANCE := 3.0
const FLAT_BARK_DISTANCE := 6.0

@export_node_path("CollisionShape3D") var distance_box: NodePath
@export var bark_material_name: StringName
@export var scar_height_texture: Texture2D
@export var scar_height_scale := 1.2

var _bounds_node: Node3D
var _bounds: AABB
var _bark: BaseMaterial3D
var _height_scale: float
var _normal_scale: float
var _relief_weight := -1.0


func _ready() -> void:
	set_process(false)
	for child in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := child as MeshInstance3D
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface) as BaseMaterial3D
			if material == null:
				continue
			if scar_height_texture != null:
				if material.resource_name != bark_material_name:
					continue
			elif not material.heightmap_enabled:
				continue
			if _bark == null:
				_prepare_bark(material, mesh_instance)
			mesh_instance.set_surface_override_material(surface, _bark)
			if scar_height_texture == null:
				set_process(true)
				_process(0.0)
				return
	if _bark != null:
		set_process(true)
		_process(0.0)


func _prepare_bark(material: BaseMaterial3D, mesh_instance: MeshInstance3D) -> void:
	_bounds_node = mesh_instance
	_bounds = mesh_instance.get_aabb()
	if not distance_box.is_empty():
		var collision := get_node_or_null(distance_box) as CollisionShape3D
		if collision != null and collision.shape is BoxShape3D:
			var box := collision.shape as BoxShape3D
			_bounds_node = collision
			_bounds = AABB(-box.size * 0.5, box.size)
	_bark = material.duplicate() as BaseMaterial3D
	if scar_height_texture != null:
		_bark.heightmap_texture = scar_height_texture
		_bark.heightmap_scale = scar_height_scale
		_bark.heightmap_deep_parallax = true
		_bark.heightmap_min_layers = 8
		_bark.heightmap_max_layers = 16
	_height_scale = _bark.heightmap_scale
	_normal_scale = _bark.normal_scale


func _process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group(&"player") as Node3D
	var relief_weight := 0.0
	if player != null:
		var runner := player as ParkourController
		var player_position: Vector3
		if runner != null:
			player_position = runner.get_read_view().get_world_position()
		else:
			player_position = player.global_position
		var local_position := _bounds_node.to_local(player_position)
		var closest := local_position.clamp(_bounds.position, _bounds.end)
		var distance := player_position.distance_to(_bounds_node.to_global(closest))
		relief_weight = 1.0 - smoothstep(FULL_RELIEF_DISTANCE, FLAT_BARK_DISTANCE, distance)
	if is_equal_approx(relief_weight, _relief_weight):
		return
	_relief_weight = relief_weight
	_bark.heightmap_enabled = relief_weight > 0.0
	_bark.heightmap_scale = _height_scale * relief_weight
	if scar_height_texture == null:
		_bark.normal_enabled = relief_weight > 0.0
		_bark.normal_scale = _normal_scale * relief_weight
