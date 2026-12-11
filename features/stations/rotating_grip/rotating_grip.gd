@tool
extends AnimatableBody3D

## Rotating horizontal handhold with a matching convex box collider.

@export var grip_length := 1.8:
	set(value):
		grip_length = value
		_rebuild_geometry()

@export var grip_thickness := 0.14:
	set(value):
		grip_thickness = value
		_rebuild_geometry()
@export_range(1.0, 30.0, 0.1) var rotation_period_seconds := 8.0
@export_range(0.0, 30.0, 0.1) var start_phase_seconds := 0.0
@export var grip_material: Material:
	set(value):
		grip_material = value
		_apply_material()

var _authored_transform := Transform3D.IDENTITY
var _elapsed := 0.0
var _collision: CollisionShape3D
var _visual: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1
	collision_mask = 1
	add_to_group(&"climbable_wall")


func _ready() -> void:
	sync_to_physics = true
	_authored_transform = transform
	_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual = get_node_or_null("Visual") as MeshInstance3D
	_rebuild_geometry()
	_apply_material()
	_elapsed = fposmod(start_phase_seconds, rotation_period_seconds)
	_apply_pose()
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	_elapsed = fposmod(_elapsed + delta, rotation_period_seconds)
	_apply_pose()


func reset_fixture() -> void:
	_elapsed = fposmod(start_phase_seconds, rotation_period_seconds)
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
	var size := Vector3(grip_length, grip_thickness, grip_thickness)
	if _collision != null:
		var shape := BoxShape3D.new()
		shape.size = size
		_collision.shape = shape
	if _visual != null:
		var mesh := BoxMesh.new()
		mesh.size = size
		_visual.mesh = mesh
		_apply_material()


func _apply_material() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _visual == null:
		return
	if grip_material != null:
		_visual.material_override = grip_material
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.69, 0.43, 0.23, 1.0)
	material.roughness = 0.86
	_visual.material_override = material


func _apply_pose() -> void:
	var target := _authored_transform
	target.basis = _authored_transform.basis * Basis(
		Vector3.UP, TAU * _elapsed / maxf(rotation_period_seconds, 0.001)
	)
	transform = target
