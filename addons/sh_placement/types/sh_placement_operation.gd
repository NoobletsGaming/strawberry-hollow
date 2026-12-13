class_name ShPlacementOperation
extends RefCounted

## Portable typed intent used by placement tool adapters. Asset IDs are stable
## identifiers; resource paths and runtime scenes remain host-owned.

enum Kind {
	PLACE,
	TRANSFORM,
	DELETE,
	DUPLICATE,
	ALIGN,
	SPACE,
}

var kind: Kind = Kind.PLACE
var asset_id: StringName = &""
var placement_ids: Array[StringName] = []
var world_position := Vector3.ZERO
var rotation := Quaternion.IDENTITY
var translation := Vector3.ZERO
var rotation_degrees := 0.0
var scale_percent := 100.0
var changes_rotation := false
var changes_scale := false
var snap_step := Vector3.ZERO
var axis := 0
var alignment: StringName = &"first"


static func place(asset: StringName, position: Vector3,
		rotation_value: Quaternion = Quaternion.IDENTITY,
		scale_percent_value: float = 100.0,
		grid_step: Vector3 = Vector3.ZERO) -> ShPlacementOperation:
	var operation := ShPlacementOperation.new()
	operation.kind = Kind.PLACE
	operation.asset_id = asset
	operation.world_position = position
	operation.rotation = rotation_value
	operation.scale_percent = scale_percent_value
	operation.changes_rotation = true
	operation.changes_scale = true
	operation.snap_step = grid_step
	return operation


static func transform_group(ids: Array[StringName], offset: Vector3 = Vector3.ZERO,
		degrees: float = 0.0, scale_percent_value: float = -1.0,
		set_rotation: bool = false, grid_step: Vector3 = Vector3.ZERO) -> ShPlacementOperation:
	var operation := ShPlacementOperation.new()
	operation.kind = Kind.TRANSFORM
	operation.placement_ids = ids.duplicate()
	operation.translation = offset
	operation.rotation_degrees = degrees
	operation.changes_rotation = set_rotation
	operation.changes_scale = scale_percent_value >= 0.0
	operation.scale_percent = scale_percent_value if operation.changes_scale else 100.0
	operation.snap_step = grid_step
	return operation


static func delete(ids: Array[StringName]) -> ShPlacementOperation:
	var operation := ShPlacementOperation.new()
	operation.kind = Kind.DELETE
	operation.placement_ids = ids.duplicate()
	return operation


static func duplicate(ids: Array[StringName], offset: Vector3) -> ShPlacementOperation:
	var operation := ShPlacementOperation.new()
	operation.kind = Kind.DUPLICATE
	operation.placement_ids = ids.duplicate()
	operation.translation = offset
	return operation


static func align(ids: Array[StringName], selected_axis: int,
		mode: StringName = &"first") -> ShPlacementOperation:
	var operation := ShPlacementOperation.new()
	operation.kind = Kind.ALIGN
	operation.placement_ids = ids.duplicate()
	operation.axis = selected_axis
	operation.alignment = mode
	return operation


static func space(ids: Array[StringName], selected_axis: int) -> ShPlacementOperation:
	var operation := ShPlacementOperation.new()
	operation.kind = Kind.SPACE
	operation.placement_ids = ids.duplicate()
	operation.axis = selected_axis
	return operation
