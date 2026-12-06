extends RefCounted
class_name PlantProximitySpring

const GUST_BEND_PER_MPS := 0.026
const SETTLED_BEND := 0.018
const SETTLED_SPEED := 0.045

var mesh: MeshInstance3D
var meshes: Array[MeshInstance3D] = []
var anchor: Node3D
var reach: float
var strength: float
var cell := Vector2i.ZERO
var bend := Vector3.ZERO
var velocity := Vector3.ZERO


func tick(player: Vector3, vertical_weight: float, delta: float, gust: Vector3 = Vector3.ZERO) -> void:
	var plant_position := anchor.global_position if is_instance_valid(anchor) else mesh.global_position
	var offset := plant_position - player
	offset.y = 0.0
	var weight := (1.0 - smoothstep(0.08, reach, offset.length())) * vertical_weight
	var direction := offset.normalized() if offset.length_squared() > 0.0025 else bend.normalized()
	var horizontal_gust := Vector3(gust.x, 0.0, gust.z).limit_length(3.0)
	var target := direction * strength * weight + Vector3.DOWN * strength * 0.28 * weight \
		+ horizontal_gust * GUST_BEND_PER_MPS
	velocity += (110.0 * (target - bend) - 14.0 * velocity) * delta
	bend += velocity * delta
	_write_bend()


func reset() -> void:
	bend = Vector3.ZERO
	velocity = Vector3.ZERO
	_write_bend()


func is_settled() -> bool:
	return bend.length() <= SETTLED_BEND and velocity.length() <= SETTLED_SPEED


func _write_bend() -> void:
	var targets := meshes
	if targets.is_empty() and is_instance_valid(mesh):
		targets = [mesh]
	for target in targets:
		if not is_instance_valid(target):
			continue
		# Reset can run while nodes are tearing down, when world transforms are no
		# longer available. A zero instance parameter needs no basis conversion.
		if bend.is_zero_approx():
			target.set_instance_shader_parameter("creek_contact_bend", Vector3.ZERO)
			continue
		if not target.is_inside_tree():
			continue
		var basis := target.global_basis
		if absf(basis.determinant()) <= 0.00001:
			continue
		target.set_instance_shader_parameter("creek_contact_bend", basis.inverse() * bend)
