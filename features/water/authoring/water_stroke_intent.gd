class_name WaterStrokeIntent
extends RefCounted
## Typed data-only request for one basin operation at a world-space XZ point.

var operation: StringName = &""
var world_xz := Vector2.ZERO
var settings: Dictionary = {}


func _init(value_operation: StringName = &"", value_world_xz: Vector2 = Vector2.ZERO,
		value_settings: Dictionary = {}) -> void:
	operation = value_operation
	world_xz = value_world_xz
	settings = value_settings.duplicate(true)
