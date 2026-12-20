class_name ParkourClimbHold
extends RefCounted

## One grippable lip on a climb wall. The lip runs from `local_a` to `local_b`
## along the top front edge of `body`, in that body's space, so a hold follows
## its body if the wall moves. `local_normal` points out of the wall. The two
## ends are where shimmying stops.

var body_ref: WeakRef
var body_id: int = 0
var local_a: Vector3 = Vector3.ZERO
var local_b: Vector3 = Vector3.ZERO
var local_normal: Vector3 = Vector3.BACK
## Standing room above: Up + Jump climbs onto the top instead of hopping.
var top_out: bool = false
var label: String = ""


func _init(
	body_value: Node3D = null,
	a_world: Vector3 = Vector3.ZERO,
	b_world: Vector3 = Vector3.ZERO,
	normal_world: Vector3 = Vector3.BACK,
	top_out_value: bool = false,
	label_value: String = ""
) -> void:
	top_out = top_out_value
	label = label_value
	if body_value == null:
		return
	body_ref = weakref(body_value)
	body_id = body_value.get_instance_id()
	var inverse := body_value.global_transform.affine_inverse()
	local_a = inverse * a_world
	local_b = inverse * b_world
	var flat := Vector3(normal_world.x, 0.0, normal_world.z).normalized()
	local_normal = (inverse.basis * flat).normalized()


func get_body() -> Node3D:
	var node := body_ref.get_ref() as Node3D if body_ref != null else null
	return node if is_instance_valid(node) and node.is_inside_tree() and not node.is_queued_for_deletion() else null


func is_valid() -> bool:
	return get_body() != null and length() > 0.05


func world_a() -> Vector3:
	var body := get_body()
	return body.global_transform * local_a if body != null else local_a


func world_b() -> Vector3:
	var body := get_body()
	return body.global_transform * local_b if body != null else local_b


func world_normal() -> Vector3:
	var body := get_body()
	var normal := (body.global_transform.basis * local_normal) if body != null else local_normal
	return Vector3(normal.x, 0.0, normal.z).normalized()


## Unit vector along the lip from A to B. With the wall in front, B is on the
## climber's right when `world_normal().cross(Vector3.UP)` points the same way.
func world_tangent() -> Vector3:
	return (world_b() - world_a()).normalized()


func length() -> float:
	return local_a.distance_to(local_b)


func top_y() -> float:
	return (world_a().y + world_b().y) * 0.5


## Lip point at `distance` metres from A, clamped to the hold.
func point_at(distance: float) -> Vector3:
	return world_a() + world_tangent() * clampf(distance, 0.0, length())


## Distance from A of `world_point` projected onto the lip, unclamped.
func distance_of(world_point: Vector3) -> float:
	return (world_point - world_a()).dot(world_tangent())


## Horizontal distance in front of the lip (+ out of the wall).
func standoff_of(world_point: Vector3) -> float:
	var offset := world_point - world_a()
	return Vector3(offset.x, 0.0, offset.z).dot(world_normal())
