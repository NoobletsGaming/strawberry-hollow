class_name SimColumns
extends SimTable

## One component stored as dense packed columns, for components that many
## entities share (thousands of plants). The fields are fixed when the column
## set is defined: `float` fields become `PackedFloat64Array`, `int` and `bool`
## fields `PackedInt64Array`, and `String` or `StringName` fields an
## `Array[StringName]`. Every row method of `SimTable` still works, so views,
## the inspector and saving need not know how a component is stored.
##
## Rules read whole columns in one call each (`floats`, `ints`, `names`,
## `indices`) and write them back through `SimWorld.write_floats` or
## `write_ints`, which keeps the change list. Rows stay in ascending ID order
## (new IDs are always the highest, so spawning appends), which lets
## `SimWorld.query` hand rules the dense order itself when every plant is
## stepped, and `indices` skip its lookups.

enum Kind { FLOAT, INT, NAME }

## Each field's default, in the order the fields were defined.
var _defaults: Dictionary[StringName, Variant] = {}
var _kinds: Dictionary[StringName, int] = {}
var _dense_ids := PackedInt64Array()
## ID -> dense slot. Rebuilt on the next lookup after a row moves.
var _index: Dictionary[int, int] = {}
var _index_dirty := false
## 0, 1, 2 … size - 1, kept for `indices` when asked for every row.
var _all_slots := PackedInt64Array()
var _floats: Dictionary[StringName, PackedFloat64Array] = {}
var _ints: Dictionary[StringName, PackedInt64Array] = {}
var _names: Dictionary[StringName, Array] = {}


## `fields` maps each field name to its default value, whose type sets the
## column's type.
func _init(component_name: StringName, fields: Dictionary = {}) -> void:
	super(component_name)
	for key: Variant in fields:
		var field := StringName(key)
		var value: Variant = fields[key]
		match typeof(value):
			TYPE_FLOAT:
				_kinds[field] = Kind.FLOAT
				_floats[field] = PackedFloat64Array()
			TYPE_INT, TYPE_BOOL:
				_kinds[field] = Kind.INT
				_ints[field] = PackedInt64Array()
			TYPE_STRING, TYPE_STRING_NAME:
				_kinds[field] = Kind.NAME
				var column: Array[StringName] = []
				_names[field] = column
			_:
				push_error("SimColumns %s: field %s has no column type" % [component_name, field])
				continue
		_defaults[field] = _coerce(_kinds[field], value)


## The field names and their defaults, as given to `_init`.
func schema() -> Dictionary:
	return _defaults.duplicate()


func size() -> int:
	return _dense_ids.size()


func has(id: int) -> bool:
	return _slot(id) >= 0


## A new dictionary of this entity's values, or an empty one.
func row(id: int) -> Dictionary:
	var at := _slot(id)
	if at < 0:
		return {}
	var values := {}
	for field: StringName in _defaults:
		values[field] = _read(field, at)
	return values


func find(id: int) -> Variant:
	return row(id) if _slot(id) >= 0 else null


func ids() -> Array[int]:
	var found: Array[int] = []
	found.assign(_dense_ids)
	return found


func get_value(id: int, field: StringName, fallback: Variant = null) -> Variant:
	var at := _slot(id)
	if at < 0 or not _kinds.has(field):
		return fallback
	return _read(field, at)


func set_value(id: int, field: StringName, value: Variant) -> int:
	var at := _slot(id)
	if at < 0 or not _kinds.has(field):
		return MISSING
	var kind: int = _kinds[field]
	var stored: Variant = _coerce(kind, value)
	if _read(field, at) == stored:
		return SAME
	match kind:
		Kind.FLOAT:
			_floats[field][at] = stored
		Kind.INT:
			_ints[field][at] = stored
		Kind.NAME:
			_names[field][at] = stored
	return SET


## Add or replace a row. Missing fields take their default; fields that are
## not columns are dropped.
func put(id: int, values: Dictionary) -> void:
	var at := _slot(id)
	if at < 0:
		at = _dense_ids.bsearch(id)
		if at == _dense_ids.size():
			_index[id] = at
		else:
			_index_dirty = true
		_dense_ids.insert(at, id)
		for field: StringName in _floats:
			_floats[field].insert(at, 0.0)
		for field: StringName in _ints:
			_ints[field].insert(at, 0)
		for field: StringName in _names:
			_names[field].insert(at, &"")
	for field: StringName in _defaults:
		var given: Variant = values.get(field, values.get(String(field), _defaults[field]))
		set_value(id, field, given)
	for key: Variant in values:
		if not _kinds.has(StringName(key)):
			push_warning("SimColumns %s: dropped field %s, which is not a column" % [component, key])


func erase(id: int) -> bool:
	var at := _slot(id)
	if at < 0:
		return false
	_dense_ids.remove_at(at)
	for field: StringName in _floats:
		_floats[field].remove_at(at)
	for field: StringName in _ints:
		_ints[field].remove_at(at)
	for field: StringName in _names:
		_names[field].remove_at(at)
	_index.erase(id)
	if at < _dense_ids.size():
		_index_dirty = true
	return true


# --- Batch reads --------------------------------------------------------------

## The entity in each dense slot. A copy.
func dense_ids() -> PackedInt64Array:
	return _dense_ids.duplicate()


## True if `of_ids` is exactly this table's rows, in dense order.
func is_all(of_ids: PackedInt64Array) -> bool:
	return of_ids == _dense_ids


## The dense slot of each of `ids`, or -1 for one this table does not have.
func indices(of_ids: PackedInt64Array) -> PackedInt64Array:
	if of_ids == _dense_ids:
		if _all_slots.size() != _dense_ids.size():
			var old := _all_slots.size()
			_all_slots.resize(_dense_ids.size())
			for i in range(old, _all_slots.size()):
				_all_slots[i] = i
		return _all_slots
	var slots := PackedInt64Array()
	slots.resize(of_ids.size())
	for i in of_ids.size():
		slots[i] = _slot(of_ids[i])
	return slots


## A copy of a float column, in dense order. Empty if there is no such column.
func floats(field: StringName) -> PackedFloat64Array:
	var column: Variant = _floats.get(field)
	return column.duplicate() if column != null else PackedFloat64Array()


## A copy of an int column, in dense order.
func ints(field: StringName) -> PackedInt64Array:
	var column: Variant = _ints.get(field)
	return column.duplicate() if column != null else PackedInt64Array()


## A copy of a name column, in dense order.
func names(field: StringName) -> Array[StringName]:
	var column: Array[StringName] = []
	if _names.has(field):
		column.assign(_names[field])
	return column


# --- Batch writes, for SimWorld only ------------------------------------------

## Replace a float column. Returns the dense slots whose values changed, or
## null if the column is missing or the length is wrong.
func _replace_floats(field: StringName, values: PackedFloat64Array) -> Variant:
	var column: Variant = _floats.get(field)
	if column == null or values.size() != _dense_ids.size():
		return null
	var old: PackedFloat64Array = column
	var changed := PackedInt64Array()
	for i in values.size():
		if values[i] != old[i]:
			changed.append(i)
	_floats[field] = values.duplicate()
	return changed


## Replace an int column, as `_replace_floats`.
func _replace_ints(field: StringName, values: PackedInt64Array) -> Variant:
	var column: Variant = _ints.get(field)
	if column == null or values.size() != _dense_ids.size():
		return null
	var old: PackedInt64Array = column
	var changed := PackedInt64Array()
	for i in values.size():
		if values[i] != old[i]:
			changed.append(i)
	_ints[field] = values.duplicate()
	return changed


func _slot(id: int) -> int:
	if _index_dirty:
		_index.clear()
		for i in _dense_ids.size():
			_index[_dense_ids[i]] = i
		_index_dirty = false
	return _index.get(id, -1)


func _read(field: StringName, at: int) -> Variant:
	match _kinds[field]:
		Kind.FLOAT:
			return _floats[field][at]
		Kind.INT:
			return _ints[field][at]
	return _names[field][at]


static func _coerce(kind: int, value: Variant) -> Variant:
	match kind:
		Kind.FLOAT:
			return float(value)
		Kind.INT:
			return int(value)
	return StringName(str(value))
