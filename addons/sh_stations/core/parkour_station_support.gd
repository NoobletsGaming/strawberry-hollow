@tool
class_name ParkourStationSupport
extends Node3D

## Common support handle. Mode-specific typed support bases extend this class.


func is_available() -> bool:
	return is_inside_tree()
