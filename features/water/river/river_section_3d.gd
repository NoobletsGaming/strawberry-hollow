@tool
extends Node3D
class_name RiverSection3D

## Half-width of the river surface on the left side while following child order.
@export_range(0.05, 20.0, 0.01, "or_greater") var left_width: float = 1.15:
	set(value):
		left_width = maxf(value, 0.01)
		_notify_placement()

## Half-width of the river surface on the right side while following child order.
@export_range(0.05, 20.0, 0.01, "or_greater") var right_width: float = 1.15:
	set(value):
		right_width = maxf(value, 0.01)
		_notify_placement()

## River bed height relative to the sampled Terrain3D surface at this point.
## Negative values place the bed below the terrain surface.
@export_range(-5.0, 5.0, 0.01, "or_less", "or_greater") var bed_offset: float = 0.0:
	set(value):
		bed_offset = value
		_notify_placement()

## Authored downstream flow speed. It is only shown in the editor preview here.
@export_range(0.0, 10.0, 0.01, "or_greater") var speed: float = 0.7:
	set(value):
		speed = maxf(value, 0.0)
		_notify_placement()


func _notify_placement() -> void:
	var placement := get_parent()
	if is_instance_valid(placement) and placement.has_method("notify_path_changed"):
		placement.call("notify_path_changed")
