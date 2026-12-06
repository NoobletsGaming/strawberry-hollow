@tool
extends Node3D
class_name ReactiveGrassPatch

const GRASS_STYLE := preload("res://features/vegetation/reactive_grass/reactive_grass_style.tscn")
const GRASS_STYLE_HELPER := preload("res://features/vegetation/reactive_grass/reactive_grass_style.gd")

@export var patch_size := Vector2(10.0, 7.0): set = _set_patch_size
@export_range(0.08, 0.5, 0.01) var sample_spacing := 0.17: set = _set_sample_spacing
@export var seed := 1771: set = _set_seed

var grass_positions := PackedVector3Array()
var _grass: MultiMeshInstance3D
var _rebuild_queued := false


func _ready() -> void:
	_grass = get_node_or_null("Grass") as MultiMeshInstance3D
	_rebuild_patch()


func _exit_tree() -> void:
	deactivate_interaction()


func _set_patch_size(value: Vector2) -> void:
	patch_size = value.max(Vector2.ONE * 0.5)
	_queue_rebuild()


func _set_sample_spacing(value: float) -> void:
	sample_spacing = maxf(value, 0.08)
	_queue_rebuild()


func _set_seed(value: int) -> void:
	seed = value
	_queue_rebuild()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _rebuild_queued:
		return
	_rebuild_queued = true
	call_deferred("_rebuild_patch")


func _rebuild_patch() -> void:
	_rebuild_queued = false
	if not is_instance_valid(_grass):
		_grass = get_node_or_null("Grass") as MultiMeshInstance3D
	if not is_instance_valid(_grass):
		return
	set_interaction_enabled(false)
	var transforms := _make_transforms()
	grass_positions.clear()
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.mesh = _grass.get("mesh") as Mesh
	if mesh.mesh == null:
		mesh.mesh = load("res://addons/simplegrasstextured/default_mesh.tres") as Mesh
	mesh.instance_count = transforms.size()
	for index in transforms.size():
		mesh.set_instance_transform(index, transforms[index])
		grass_positions.append(transforms[index].origin)
	_grass.multimesh = mesh
	_grass.set("baked_height_map", null)
	GRASS_STYLE_HELPER.apply_tint(_grass)
	_grass.call("recalculate_custom_aabb")


func _make_transforms() -> Array[Transform3D]:
	var transforms: Array[Transform3D] = []
	var spacing := maxf(sample_spacing, 0.08)
	var half := patch_size * 0.5
	var first := Vector2i((-half / spacing).floor())
	var last := Vector2i((half / spacing).ceil())
	var grass_script := GRASS_STYLE.instantiate() as MultiMeshInstance3D
	var random := RandomNumberGenerator.new()
	for z in range(first.y, last.y):
		for x in range(first.x, last.x):
			random.seed = hash(Vector3i(x, z, seed))
			var point := (Vector2(x, z) + Vector2(random.randf(), random.randf())) * spacing
			if absf(point.x) > half.x or absf(point.y) > half.y:
				continue
			var size := random.randf_range(0.83, 1.19)
			var angle := random.randf_range(0.0, TAU)
			transforms.append(grass_script.call("eval_grass_transform", Vector3(point.x, 0.0, point.y),
				Vector3.UP, Vector3.ONE * size, angle))
	grass_script.free()
	return transforms


func update_grass_interaction(player_global_position: Vector3, radius: float) -> bool:
	if not is_instance_valid(_grass) or _grass.multimesh == null or _grass.multimesh.instance_count == 0:
		return false
	var local_player := global_transform.affine_inverse() * player_global_position
	var half := patch_size * 0.5
	var nearest := Vector2(local_player.x, local_player.z).clamp(-half, half)
	var nearby := Vector2(local_player.x, local_player.z).distance_squared_to(nearest) < radius * radius
	set_interaction_enabled(nearby)
	return nearby


func set_interaction_enabled(enabled: bool) -> void:
	if not is_instance_valid(_grass) or bool(_grass.get("interactive")) == enabled:
		return
	if enabled and _grass.get("baked_height_map") == null:
		_grass.set("baked_height_map", _grass.call("_create_height_map_image", false))
	_grass.set("interactive", enabled)


func deactivate_interaction() -> void:
	set_interaction_enabled(false)
