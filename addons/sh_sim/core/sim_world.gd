class_name SimWorld
extends RefCounted

## The living world as plain data, with no scene in it. The one owner and
## writer of everything it holds: which entities exist, their components, the
## tick, the seeded generator, the command queue and the change list.
##
## An entity is an integer ID from a counter that is saved and never reused. A
## component is a name (`&"growth"`) and a row of plain values. Components can
## be added to and removed from a living entity at any time, and rules find
## their entities with `query`; nothing here says what kind of thing an entity
## is. Views read it and send commands; `SimScheduler` advances it.
##
## In play the world session owns it. Tests create it directly.

## 2: `seed` and `rng_state` are strings, and `once` keys are kept.
const SAVE_VERSION := 2
## Game minutes per tick. At a 16-minute day one tick is 2/3 of a real second.
const TICK_MINUTES := 1.0

## Ticks run so far.
var tick := 0
## The world clock's `world_minutes` at tick 0, so a tick converts to a time.
var start_minute := 0.0
## Rises by one each time a non-empty change set is taken.
var revision := 0
## The seed the generator started from.
var world_seed := 0

var _rng := RandomNumberGenerator.new()
var _next_id := 1
## Each living entity's last-updated tick.
var _alive: Dictionary[int, int] = {}
var _tables: Dictionary[StringName, SimTable] = {}
## Components stored as packed columns: name -> {field: default}. Code sets
## these, not the save, so they survive `load_data`.
var _column_schemas: Dictionary[StringName, Dictionary] = {}
var _queue: Array[SimCommand] = []
var _changes := SimChanges.new()
## Keys of one-time outcomes that have happened (`once`).
var _once: Dictionary[StringName, bool] = {}
## Outcomes rules noted since the last `take_outcomes` (`note_outcome`).
var _outcomes: Array[Dictionary] = []
## False while time the player did not see is caught up: outcomes noted then
## are dropped (`SimScheduler.catch_up`).
var records_outcomes := true


func _init(seed_value := 0, clock_minute := 0.0) -> void:
	world_seed = seed_value
	_rng.seed = seed_value
	start_minute = clock_minute


# --- Entities -----------------------------------------------------------------

## Create an entity with `{component: row}`. Rows are copied.
func spawn(components: Dictionary = {}) -> int:
	var id := _next_id
	_next_id += 1
	_alive[id] = tick
	_changes._note_spawned(id)
	for key: Variant in components:
		var values: Dictionary = components[key]
		_table(StringName(key)).put(id, values.duplicate(true))
	return id


## Remove an entity and every component it has. Its ID is never used again.
func despawn(id: int) -> bool:
	if not _alive.erase(id):
		return false
	for table: SimTable in _tables.values():
		table.erase(id)
	_changes._note_despawned(id)
	return true


func is_alive(id: int) -> bool:
	return _alive.has(id)


func entity_count() -> int:
	return _alive.size()


## The ID the next spawn will get.
func next_id() -> int:
	return _next_id


## The tick at which `SimScheduler` last stepped this entity, or the tick it
## was spawned. -1 if it does not exist.
func last_updated(id: int) -> int:
	return _alive.get(id, -1)


## Record that `ids` were stepped this tick. Called by `SimScheduler`.
func mark_updated(ids: PackedInt64Array) -> void:
	for id in ids:
		_alive[id] = tick


# --- Components ---------------------------------------------------------------

## Give a living entity a component it does not have yet. Returns false if the
## entity is gone or already has it.
func add_component(id: int, component: StringName, values: Dictionary = {}) -> bool:
	if not _alive.has(id) or has_component(id, component):
		return false
	_table(component).put(id, values.duplicate(true))
	_changes._note_component(id, component)
	return true


func remove_component(id: int, component: StringName) -> bool:
	var table: SimTable = _tables.get(component)
	if table == null or not table.erase(id):
		return false
	_changes._note_component(id, component)
	return true


func has_component(id: int, component: StringName) -> bool:
	var table: SimTable = _tables.get(component)
	return table != null and table.has(id)


## A copy of one component's row, or an empty dictionary if it is missing.
func get_component(id: int, component_name: StringName) -> Dictionary:
	var table: SimTable = _tables.get(component_name)
	return table.row(id).duplicate(true) if table != null else {}


## One value from a component, without copying the row.
func get_field(id: int, component_name: StringName, field: StringName, fallback: Variant = null) -> Variant:
	var table: SimTable = _tables.get(component_name)
	return table.get_value(id, field, fallback) if table != null else fallback


## Set one value on a component the entity has. Returns false if it has none,
## or if the component is stored as columns and has no such field.
func set_field(id: int, component_name: StringName, field: StringName, value: Variant) -> bool:
	var table: SimTable = _tables.get(component_name)
	if table == null:
		return false
	var result := table.set_value(id, field, value)
	if result == SimTable.SET:
		_changes._note_component(id, component_name)
	return result != SimTable.MISSING


# --- Packed columns -----------------------------------------------------------

## Store `component` as packed columns with `fields` ({field: default}; the
## default's type sets the column's type: float, int or bool, String or
## StringName). Rows it already has move into the columns. Every row method
## works the same afterwards and the saved data has the same shape; only rules
## that read whole columns need to know. Returns false if it is already
## defined with other fields or a field has no column type.
func define_columns(component: StringName, fields: Dictionary) -> bool:
	var existing: Variant = _column_schemas.get(component)
	if existing != null:
		return (existing as Dictionary).recursive_equal(fields, 1)
	for key: Variant in fields:
		if not typeof(fields[key]) in [TYPE_FLOAT, TYPE_INT, TYPE_BOOL, TYPE_STRING, TYPE_STRING_NAME]:
			return false
	_column_schemas[component] = fields.duplicate()
	var old: SimTable = _tables.get(component)
	var columns := SimColumns.new(component, fields)
	if old != null:
		for id in old.ids():
			columns.put(id, old.row(id))
	_tables[component] = columns
	return true


## The packed columns of `component` for a rule to read in one call each, or
## null if it is not stored as columns. Write back with `write_floats` or
## `write_ints`; never change the columns any other way.
func columns(component: StringName) -> SimColumns:
	if not _column_schemas.has(component):
		return null
	return _table(component) as SimColumns


## Replace a whole float column, in the dense order `columns()` gives, and
## list every entity whose value changed. Returns false, changing nothing, if
## the column is missing or `values` has the wrong length.
func write_floats(component: StringName, field: StringName, values: PackedFloat64Array) -> bool:
	var table := columns(component)
	var slots: Variant = table._replace_floats(field, values) if table != null else null
	return _note_slots(table, slots)


## Replace a whole int column, as `write_floats`.
func write_ints(component: StringName, field: StringName, values: PackedInt64Array) -> bool:
	var table := columns(component)
	var slots: Variant = table._replace_ints(field, values) if table != null else null
	return _note_slots(table, slots)


func _note_slots(table: SimColumns, slots: Variant) -> bool:
	if slots == null:
		return false
	var dense: PackedInt64Array = table._dense_ids
	var ids := PackedInt64Array()
	ids.resize((slots as PackedInt64Array).size())
	var i := 0
	for at: int in slots:
		ids[i] = dense[at]
		i += 1
	_changes._note_many(ids, table.component)
	return true


## The components an entity has, sorted by name.
func components_of(id: int) -> Array[StringName]:
	var names: Array[StringName] = []
	for name: StringName in _sorted_component_names():
		if _tables[name].has(id):
			names.append(name)
	return names


## Every living entity that has all of `components`, in ascending ID order.
## Asking for no components gives nothing.
func query(components: Array[StringName]) -> PackedInt64Array:
	var found := PackedInt64Array()
	if components.is_empty():
		return found
	var tables: Array[SimTable] = []
	for name in components:
		var table: SimTable = _tables.get(name)
		if table == null or table.size() == 0:
			return found
		tables.append(table)
	tables.sort_custom(func(a: SimTable, b: SimTable) -> bool: return a.size() < b.size())
	var smallest: SimTable = tables.pop_front()
	if smallest is SimColumns:
		return _query_columns(smallest as SimColumns, tables)
	for id in smallest.ids():
		var everywhere := true
		for table in tables:
			if not table.has(id):
				everywhere = false
				break
		if everywhere:
			found.append(id)
	found.sort()
	return found


## `query` when the smallest table is columnar: its rows are already in ID
## order, and another columnar table with exactly the same rows needs no
## per-entity check, so stepping every plant costs a few array comparisons.
func _query_columns(smallest: SimColumns, others: Array[SimTable]) -> PackedInt64Array:
	var found := smallest._dense_ids.duplicate()
	for table in others:
		if table is SimColumns and (table as SimColumns).is_all(found):
			continue
		var kept := PackedInt64Array()
		for id in found:
			if table.has(id):
				kept.append(id)
		found = kept
	return found


# --- Randomness and time ------------------------------------------------------

## The world's seeded generator. Rules use this, never the global one.
func rng() -> RandomNumberGenerator:
	return _rng


## The world clock minute at which `at_tick` falls.
func minute_of(at_tick: int) -> float:
	return start_minute + at_tick * TICK_MINUTES


# --- One-time outcomes --------------------------------------------------------

## True the first time it is asked for `key`, false ever after, across saves:
## `if world.once(&"seed_meadow"): spawn...` seeds a meadow once however often
## the level is visited.
func once(key: StringName) -> bool:
	if _once.has(key):
		return false
	_once[key] = true
	return true


## Whether `once(key)` has already happened.
func has_happened(key: StringName) -> bool:
	return _once.has(key)


# --- Commands -----------------------------------------------------------------

## Queue a command for the next tick. Returns why it was refused, or an empty
## string if it was accepted.
func submit(command: SimCommand) -> String:
	var reason := command.check(self)
	if reason == "":
		_queue.append(command)
	return reason


func pending_commands() -> int:
	return _queue.size()


## Apply queued commands in the order they arrived, checking each again. One
## refused now is listed in the change list with its reason. Called by
## `SimScheduler` at the start of each tick.
func apply_commands() -> void:
	var waiting := _queue
	_queue = []
	for command in waiting:
		var reason := command.check(self)
		if reason == "":
			command.apply(self)
		else:
			_changes._note_refused(command, reason)


# --- Changes ------------------------------------------------------------------

## Everything that changed since the last call. The revision rises only when
## something did.
func take_changes() -> SimChanges:
	var taken := _changes
	_changes = SimChanges.new()
	var from := revision
	if not taken.is_empty():
		revision += 1
	taken._close(from, revision)
	return taken


# --- Outcomes -----------------------------------------------------------------

## Note something worth announcing that a rule just made happen, such as a
## plant reaching its last stage: `kind`, the entity, and plain-data `detail`.
## The owner of the world publishes them after the frame's ticks. Nothing in
## the simulation reads them back, and they are not saved.
func note_outcome(kind: StringName, id: int, detail: Dictionary = {}) -> void:
	if records_outcomes:
		_outcomes.append({"tick": tick, "kind": kind, "id": id, "detail": detail})


## The outcomes noted since the last call, in the order noted, and clears them.
func take_outcomes() -> Array[Dictionary]:
	var taken := _outcomes
	_outcomes = []
	return taken


func pending_outcomes() -> int:
	return _outcomes.size()


# --- Data ---------------------------------------------------------------------

## The whole world as plain data, in a fixed order. Queued commands and the
## open change list are not included. `seed` and `rng_state` are strings: a
## JSON number cannot hold a 64-bit integer exactly, and the generator must
## come back bit for bit.
func to_data() -> Dictionary:
	var entities := []
	var ids: Array[int] = []
	ids.assign(_alive.keys())
	ids.sort()
	var names := _sorted_component_names()
	for id in ids:
		var parts := {}
		for name in names:
			if _tables[name].has(id):
				parts[String(name)] = _tables[name].row(id).duplicate(true)
		entities.append({"id": id, "updated": _alive[id], "components": parts})
	var once_keys: Array[String] = []
	for key: StringName in _once:
		once_keys.append(String(key))
	once_keys.sort()
	return {"version": SAVE_VERSION, "seed": str(world_seed), "rng_state": str(_rng.state), "next_id": _next_id,
			"tick": tick, "start_minute": start_minute, "revision": revision, "once": once_keys,
			"entities": entities}


## Replace the world with data from `to_data`. Returns false, changing nothing,
## if it does not make sense. Clears queued commands and the change list.
func load_data(data: Variant) -> bool:
	if not data is Dictionary or int(data.get("version", 0)) != SAVE_VERSION \
			or not data.get("entities") is Array or not data.get("once", []) is Array:
		return false
	if not is_finite(float(data.get("start_minute", 0.0))):
		return false
	var alive: Dictionary[int, int] = {}
	var tables: Dictionary[StringName, SimTable] = {}
	var highest := 0
	for entry: Variant in data["entities"]:
		if not entry is Dictionary or not entry.get("components") is Dictionary:
			return false
		var id := int(entry.get("id", 0))
		if id <= 0 or alive.has(id):
			return false
		alive[id] = int(entry.get("updated", 0))
		highest = maxi(highest, id)
		for name: Variant in entry["components"]:
			var values: Variant = entry["components"][name]
			if not values is Dictionary:
				return false
			var component_name := StringName(str(name))
			if not tables.has(component_name):
				tables[component_name] = _new_table(component_name)
			tables[component_name].put(id, values.duplicate(true))
	world_seed = _whole(data.get("seed", 0))
	_rng.seed = world_seed
	_rng.state = _whole(data.get("rng_state", _rng.state))
	var once_keys: Dictionary[StringName, bool] = {}
	for key: Variant in data.get("once", []):
		once_keys[StringName(str(key))] = true
	_once = once_keys
	_next_id = maxi(int(data.get("next_id", 1)), highest + 1)
	tick = int(data.get("tick", 0))
	start_minute = float(data.get("start_minute", 0.0))
	revision = int(data.get("revision", 0))
	_alive = alive
	_tables = tables
	_queue = []
	_changes = SimChanges.new()
	_outcomes = []
	return true


## A 64-bit integer saved as a string (or a small one saved as a number).
static func _whole(value: Variant) -> int:
	return (value as String).to_int() if value is String else int(value)


func _table(component: StringName) -> SimTable:
	var table: SimTable = _tables.get(component)
	if table == null:
		table = _new_table(component)
		_tables[component] = table
	return table


func _new_table(component: StringName) -> SimTable:
	var schema: Variant = _column_schemas.get(component)
	return SimColumns.new(component, schema) if schema != null else SimTable.new(component)


func _sorted_component_names() -> Array[StringName]:
	var names: Array[StringName] = []
	names.assign(_tables.keys())
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return names
