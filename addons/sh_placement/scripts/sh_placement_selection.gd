class_name ShPlacementSelection
extends RefCounted

## Stable ID selection state shared by mouse, touch, and keyboard tools.

signal changed(placement_ids: Array)

var _placement_ids: Array[StringName] = []


func ids() -> Array[StringName]:
	return _placement_ids.duplicate()


func is_empty() -> bool:
	return _placement_ids.is_empty()


func size() -> int:
	return _placement_ids.size()


func contains(placement_id: StringName) -> bool:
	return _placement_ids.has(placement_id)


func set_ids(placement_ids: Array[StringName]) -> void:
	var next: Array[StringName] = []
	for placement_id: StringName in placement_ids:
		if not placement_id.is_empty() and not next.has(placement_id):
			next.append(placement_id)
	if next == _placement_ids:
		return
	_placement_ids = next
	changed.emit(ids())


func select(placement_id: StringName, additive: bool = false) -> void:
	if placement_id.is_empty():
		return
	var next := _placement_ids.duplicate()
	if not additive:
		next.clear()
	if not next.has(placement_id):
		next.append(placement_id)
	set_ids(next)


func toggle(placement_id: StringName) -> void:
	if placement_id.is_empty():
		return
	var next := _placement_ids.duplicate()
	if next.has(placement_id):
		next.erase(placement_id)
	else:
		next.append(placement_id)
	set_ids(next)


func remove(placement_ids: Array[StringName]) -> void:
	var next := _placement_ids.duplicate()
	for placement_id: StringName in placement_ids:
		next.erase(placement_id)
	set_ids(next)


func clear() -> void:
	set_ids([])
