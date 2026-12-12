class_name SimTable
extends RefCounted

## One component's rows, keyed by entity ID. A row is a small dictionary of
## plain values. Storage only: `SimWorld` is the one writer and keeps the change
## list, so rules and views go through the world, never through a table.
## `SimColumns` stores a component as packed columns behind the same methods.

## Results of `set_value`.
enum { MISSING, SAME, SET }

var component: StringName
var _rows: Dictionary[int, Dictionary] = {}


func _init(component_name: StringName) -> void:
	component = component_name


func size() -> int:
	return _rows.size()


func has(id: int) -> bool:
	return _rows.has(id)


## The stored row itself. Only `SimWorld` may change it.
func row(id: int) -> Dictionary:
	return _rows.get(id, {})


## The stored row, or null if this entity has none. One lookup, for hot loops.
func find(id: int) -> Variant:
	return _rows.get(id)


## Every ID in this table, in the order rows were added.
func ids() -> Array[int]:
	var found: Array[int] = []
	found.assign(_rows.keys())
	return found


## One value, or `fallback` if the entity has no row or the row no such field.
func get_value(id: int, field: StringName, fallback: Variant = null) -> Variant:
	var found: Variant = _rows.get(id)
	return found.get(field, fallback) if found != null else fallback


## Set one value. Returns `MISSING` if the entity has no row (or, in
## `SimColumns`, the field is not a column), `SAME` if it already held exactly
## that value and `SET` if it changed.
func set_value(id: int, field: StringName, value: Variant) -> int:
	var found: Variant = _rows.get(id)
	if found == null:
		return MISSING
	var old: Variant = found.get(field)
	if found.has(field) and typeof(old) == typeof(value) and old == value:
		return SAME
	found[field] = value
	return SET


func put(id: int, values: Dictionary) -> void:
	_rows[id] = values


func erase(id: int) -> bool:
	return _rows.erase(id)
