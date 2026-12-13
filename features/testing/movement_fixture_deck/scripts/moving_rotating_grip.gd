@tool
class_name MovementFixtureMovingGrip
extends AnimatableBody3D

## Deterministic translating and rotating handhold for repeatable character trials.

@export_range(0.4, 5.0, 0.05) var grip_length := 1.8:
	set(value):
		grip_length = value
		_update_geometry()

@export_range(0.08, 0.4, 0.01) var grip_thickness := 0.14:
	set(value):
		grip_thickness = value
		_update_geometry()

@export var travel_axis := Vector3.RIGHT
@export_range(0.0, 4.0, 0.05) var travel_distance := 2.8
@export_range(1.0, 20.0, 0.1) var cycle_seconds := 6.0
@export_range(0.0, 20.0, 0.1) var start_phase_seconds := 0.0
@export_range(0.0, 35.0, 1.0) var rotation_amplitude_degrees := 18.0
@export var grip_material: Material:
	set(value):
		grip_material = value
		_update_material()

var _authored_transform := Transform3D.IDENTITY
var _phase_seconds := 0.0
var _collision: CollisionShape3D
var _visual: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1
	collision_mask = 1
	add_to_group(&"climbable_wall")
	add_to_group(&"movement_lab_resettable")


func _ready() -> void:
	sync_to_physics = true
	_authored_transform = transform
	_update_geometry()
	_update_material()
	set_fixture_phase_seconds(start_phase_seconds)
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	set_fixture_phase_seconds(_phase_seconds + delta)


## Restores the authored pose for a new matching trial.
func reset_fixture() -> void:
	set_fixture_phase_seconds(start_phase_seconds)
	reset_physics_interpolation()


## Sets a deterministic phase and updates the support pose immediately.
func set_fixture_phase_seconds(value: float) -> void:
	_phase_seconds = fposmod(value, maxf(cycle_seconds, 0.001))
	_apply_pose()


func fixture_phase_seconds() -> float:
	return _phase_seconds


func _update_geometry() -> void:
	if not is_inside_tree():
		return
	_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collision == null:
		_collision = CollisionShape3D.new()
		_collision.name = "CollisionShape3D"
		add_child(_collision)
	var shape := BoxShape3D.new()
	shape.size = Vector3(grip_length, grip_thickness, grip_thickness)
	_collision.shape = shape

	_visual = get_node_or_null("Visual") as MeshInstance3D
	if _visual == null:
		_visual = MeshInstance3D.new()
		_visual.name = "Visual"
		add_child(_visual)
	var mesh := BoxMesh.new()
	mesh.size = Vector3(grip_length, grip_thickness, grip_thickness)
	_visual.mesh = mesh
	_update_material()


func _update_material() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _visual == null:
		return
	_visual.material_override = grip_material


func _apply_pose() -> void:
	var axis := travel_axis.normalized()
	if axis.is_zero_approx():
		axis = Vector3.RIGHT
	var cycle := maxf(cycle_seconds, 0.001)
	var progress := 0.5 - 0.5 * cos(TAU * _phase_seconds / cycle)
	var target := _authored_transform
	target.origin += _authored_transform.basis * axis * travel_distance * progress
	var yaw := sin(TAU * _phase_seconds / cycle) * deg_to_rad(rotation_amplitude_degrees)
	target.basis = _authored_transform.basis * Basis(Vector3.UP, yaw)
	transform = target
