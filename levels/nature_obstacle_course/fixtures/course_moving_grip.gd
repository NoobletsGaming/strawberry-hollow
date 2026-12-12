@tool
extends AnimatableBody3D

## Course-local moving handhold with a visible, matching convex collision shape.

@export_range(0.4, 5.0, 0.05) var grip_length := 1.8:
	set(value):
		grip_length = value
		_rebuild_geometry()

@export_range(0.08, 0.4, 0.01) var grip_thickness := 0.14:
	set(value):
		grip_thickness = value
		_rebuild_geometry()

@export var travel_axis := Vector3.RIGHT
@export_range(0.0, 4.0, 0.05) var travel_distance := 2.8
@export_range(1.0, 20.0, 0.1) var cycle_seconds := 6.0
@export_range(0.0, 20.0, 0.1) var start_phase_seconds := 0.0
@export_range(0.0, 35.0, 1.0) var rotation_amplitude_degrees := 18.0
@export var grip_material: Material:
	set(value):
		grip_material = value
		_apply_material()

var _authored_transform := Transform3D.IDENTITY
var _phase_seconds := 0.0
var _collision: CollisionShape3D
var _visual: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1
	collision_mask = 1
	add_to_group(&"climbable_wall")
	add_to_group(&"nature_course_resettable")


func _ready() -> void:
	sync_to_physics = true
	_authored_transform = transform
	_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual = get_node_or_null("Visual") as MeshInstance3D
	_rebuild_geometry()
	_apply_material()
	set_fixture_phase_seconds(start_phase_seconds)
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	set_fixture_phase_seconds(_phase_seconds + delta)


## Restores the authored pose. Course checkpoint resets call this method.
func reset_fixture() -> void:
	set_fixture_phase_seconds(start_phase_seconds)
	reset_physics_interpolation()


## Sets an exact phase for repeatable course probes and returns the support pose.
func set_fixture_phase_seconds(value: float) -> void:
	_phase_seconds = fposmod(value, maxf(cycle_seconds, 0.001))
	_apply_pose()


func fixture_phase_seconds() -> float:
	return _phase_seconds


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
