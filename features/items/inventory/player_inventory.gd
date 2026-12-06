class_name PlayerInventory
extends RefCounted

## Mutable item quantities owned by one player actor. Definitions are shared resources;
## all quantities and signals belong to this instance.

signal changed
signal item_accepted(item_id: StringName, accepted_count: int)

const SNAPSHOT_VERSION := 1

var _quantities: Dictionary[StringName, int] = {}
var _definitions: Dictionary[StringName, ItemDefinition] = {}
var revision: int = 0
## Capacity is measured in definition-sized stacks; shortcuts do not use slots.
var max_slots: int = 24


func register_definition(definition: ItemDefinition) -> bool:
	if definition == null or not definition.is_valid():
		return false
	var existing := _definitions.get(definition.id) as ItemDefinition
	if existing != null and existing != definition:
		# A stable ID always resolves to the first registered definition. A later
		# source cannot replace that player's stack rules by reusing the ID.
		return existing.id == definition.id
	_definitions[definition.id] = definition
	return true


func get_definition(item_id: StringName) -> ItemDefinition:
	return _definitions.get(item_id) as ItemDefinition


func get_item_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for item_id: StringName in _quantities:
		if _quantities[item_id] > 0:
			result.append(item_id)
	result.sort()
	return result


func get_quantity(item_id: StringName) -> int:
	return int(_quantities.get(item_id, 0))


func get_stacks() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for item_id in get_item_ids():
		var definition := get_definition(item_id)
		if definition == null:
			continue
		var remaining := get_quantity(item_id)
		var stack_index := 0
		while remaining > 0:
			var count := mini(remaining, definition.max_stack)
			result.append({"item_id": item_id, "count": count, "stack_index": stack_index})
			remaining -= count
			stack_index += 1
	return result


func try_add(definition: ItemDefinition, count: int) -> int:
	if definition == null or not definition.is_valid() or count <= 0:
		return 0
	if not register_definition(definition):
		return 0
	var canonical_definition := get_definition(definition.id)
	if canonical_definition == null:
		return 0
	var quantity := get_quantity(definition.id)
	var stack_count := 0
	for stack in get_stacks():
		stack_count += 1
	var capacity := 0
	var current_remainder := quantity % canonical_definition.max_stack
	if quantity > 0 and current_remainder > 0:
		capacity += canonical_definition.max_stack - current_remainder
	capacity += maxi(max_slots - stack_count, 0) * canonical_definition.max_stack
	var accepted := mini(count, capacity)
	if accepted <= 0:
		return 0
	_quantities[definition.id] = quantity + accepted
	revision += 1
	item_accepted.emit(definition.id, accepted)
	changed.emit()
	return accepted


func try_remove(item_id: StringName, count: int) -> int:
	if count <= 0 or get_quantity(item_id) <= 0:
		return 0
	var removed := mini(count, get_quantity(item_id))
	var remaining := get_quantity(item_id) - removed
	if remaining == 0:
		_quantities.erase(item_id)
	else:
		_quantities[item_id] = remaining
	revision += 1
	changed.emit()
	return removed


func snapshot() -> Dictionary:
	var quantities: Dictionary[StringName, int] = {}
	for item_id in get_item_ids():
		quantities[item_id] = get_quantity(item_id)
	return {"version": SNAPSHOT_VERSION, "revision": revision, "quantities": quantities}


func restore_snapshot(
	data: Dictionary,
	definitions: Array[ItemDefinition] = [],
	emit_changed: bool = true
) -> bool:
	if int(data.get("version", SNAPSHOT_VERSION)) != SNAPSHOT_VERSION:
		return false
	var raw_revision: Variant = data.get("revision", 0)
	var raw_quantities: Variant = data.get("quantities", {})
	if typeof(raw_revision) != TYPE_INT or int(raw_revision) < 0 or not raw_quantities is Dictionary:
		return false
	var staged_definitions: Dictionary[StringName, ItemDefinition] = {}
	for item_id: StringName in _definitions:
		staged_definitions[item_id] = _definitions[item_id]
	for definition in definitions:
		if definition == null or not definition.is_valid():
			return false
		if not staged_definitions.has(definition.id):
			staged_definitions[definition.id] = definition
	var staged_quantities: Dictionary[StringName, int] = {}
	var required_slots := 0
	for raw_id: Variant in raw_quantities:
		var item_id := StringName(str(raw_id))
		var raw_count: Variant = raw_quantities[raw_id]
		if item_id.is_empty() or typeof(raw_count) != TYPE_INT or int(raw_count) <= 0:
			return false
		var definition := staged_definitions.get(item_id) as ItemDefinition
		if definition == null:
			return false
		var count := int(raw_count)
		required_slots += ceili(float(count) / float(definition.max_stack))
		staged_quantities[item_id] = count
	if required_slots > max_slots:
		return false
	_definitions = staged_definitions
	_quantities = staged_quantities
	revision = int(raw_revision)
	if emit_changed:
		changed.emit()
	return true
