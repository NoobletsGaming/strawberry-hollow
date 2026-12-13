class_name TerrainStrokeIntent
extends RefCounted
## Typed, data-only request for one continuous world-space terrain stroke.

var operation: StringName = &""
var points: Array[Vector3] = []
var settings: Dictionary = {}


func _init(value_operation: StringName = &"", value_points: Array[Vector3] = [],
		value_settings: Dictionary = {}) -> void:
	operation = value_operation
	points = value_points.duplicate()
	settings = value_settings.duplicate(true)
