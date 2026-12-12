@tool
class_name ParkourStationSupport
extends Node3D

## Common support handle. Mode-specific typed support bases extend this class.


func is_available() -> bool:
	return is_inside_tree()


func attach_rider(_progress: float = 0.0) -> void:
	pass


func update_rider(_progress: float) -> void:
	pass


func release_rider() -> void:
	pass
