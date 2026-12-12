extends Node3D

## Course-local corner data for the measured seam panels beneath this node.

const WallClimbCapability := preload("res://features/runner/climbing/wall_climb_capability.gd")

@export var corner_point := Vector3.ZERO

var _climb_capability: WallClimbCapability


func _enter_tree() -> void:
	add_to_group(&"climbable_wall")


func get_corner_point(_wall_normal: Vector3, _lateral_direction: Vector3) -> Vector3:
	var world_corner := to_global(corner_point)
	return Vector3(world_corner.x, 0.0, world_corner.z)


func get_climb_capability() -> WallClimbCapability:
	if _climb_capability == null:
		_climb_capability = WallClimbCapability.new()
		_climb_capability.corner_point_query = Callable(self, "get_corner_point")
	return _climb_capability
