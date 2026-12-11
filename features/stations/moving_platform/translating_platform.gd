@tool
extends AnimatableBody3D

## Deterministic course support. The collider is convex and follows the mesh.

@export var platform_size := Vector3(2.0, 0.20, 1.8):
	set(value):
		platform_size = value
		_rebuild_geometry()
@export var travel_axis := Vector3.RIGHT
@export_range(0.1, 12.0, 0.1) var travel_distance := 2.4
@export_range(1.0, 20.0, 0.1) var cycle_seconds := 6.0
@export_range(0.0, 20.0, 0.1) var start_phase_seconds := 0.0
@export var platform_material: Material:
	set(value):
		platform_material = value
		_apply_material()

var _authored_transform := Transform3D.IDENTITY
var _elapsed := 0.0
var _collision: CollisionShape3D
var _visual: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1
	collision_mask = 1


func _ready() -> void:
	sync_to_physics = true
	_authored_transform = transform
	_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual = get_node_or_null("Visual") as MeshInstance3D
	_rebuild_geometry()
	_apply_material()
	_elapsed = fposmod(start_phase_seconds, cycle_seconds)
	_apply_pose()
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	_elapsed = fposmod(_elapsed + delta, cycle_seconds)
	_apply_pose()


func reset_fixture() -> void:
	_elapsed = fposmod(start_phase_seconds, cycle_seconds)
	_apply_pose()
	reset_physics_interpolation()


func fixture_phase_seconds() -> float:
	return _elapsed


func _rebuild_geometry() -> void:
	if not is_inside_tree():
		return
	if _collision == null:
		_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _collision != null:
		var shape := BoxShape3D.new()
		shape.size = platform_size
		_collision.shape = shape
	if _visual != null:
		var mesh := BoxMesh.new()
		mesh.size = platform_size
		_visual.mesh = mesh
		_apply_material()


func _apply_material() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _visual == null:
		return
	if platform_material != null:
		_visual.material_override = platform_material
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.37, 0.24, 0.14, 1.0)
	material.roughness = 0.92
	_visual.material_override = material


func _apply_pose() -> void:
	var axis := travel_axis.normalized()
	if axis.is_zero_approx():
		axis = Vector3.RIGHT
	var offset := cos(TAU * _elapsed / maxf(cycle_seconds, 0.001)) * travel_distance * 0.5
	var target := _authored_transform
	target.origin += _authored_transform.basis * axis * offset
	transform = target
