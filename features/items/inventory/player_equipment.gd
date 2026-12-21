class_name PlayerEquipment
extends RefCounted

## Functional equipment belongs to a Chibi in one adventure. Appearance is
## owned separately by the Chibi and cannot grant an equipment capability.
signal changed
signal user_changed

const SNAPSHOT_VERSION := 1
const SCARF := &"equipment.scarf"
const SNORKEL := &"equipment.snorkel"
const LANTERN := &"equipment.lantern"
const IDS: Array[StringName] = [SCARF, SNORKEL, LANTERN]

var _owned: Array[StringName] = []
var _equipped: Array[StringName] = []


func owns(id: StringName) -> bool:
	return _owned.has(id)


func is_equipped(id: StringName) -> bool:
	return _equipped.has(id)


## Called by the adventure reward owner, or by practice setup.
func grant(id: StringName, notify: bool = true) -> bool:
	if not IDS.has(id):
		return false
	if owns(id):
		return true
	_owned.append(id)
	# Each current equipment definition has its own slot.
	_equipped.append(id)
	if notify:
		changed.emit()
	return true


func snapshot() -> Dictionary:
	return {"version": SNAPSHOT_VERSION, "owned": _owned.duplicate(), "equipped": _equipped.duplicate()}


func restore_snapshot(data: Dictionary, notify: bool = true) -> bool:
	if typeof(data.get("version")) != TYPE_INT or data.version != SNAPSHOT_VERSION:
		return false
	var owned: Variant = data.get("owned")
	var equipped: Variant = data.get("equipped")
	if not owned is Array or not equipped is Array:
		return false
	var staged: Array[StringName] = []
	for raw: Variant in owned:
		if typeof(raw) not in [TYPE_STRING, TYPE_STRING_NAME]:
			return false
		var id := StringName(raw)
		if not IDS.has(id) or staged.has(id):
			return false
		staged.append(id)
	# Reject inconsistent records rather than silently granting capabilities.
	var equipped_ids: Array[StringName] = []
	for raw: Variant in equipped:
		if typeof(raw) not in [TYPE_STRING, TYPE_STRING_NAME]:
			return false
		var id := StringName(raw)
		if not staged.has(id) or equipped_ids.has(id):
			return false
		equipped_ids.append(id)
	# Preserve unequipped ownership independently.
	_owned = staged
	_equipped = equipped_ids
	if notify:
		changed.emit()
	return true


func set_equipped(id: StringName, enabled: bool) -> bool:
	if not owns(id):
		return false
	if _equipped.has(id) == enabled:
		return true
	if enabled:
		_equipped.append(id)
	else:
		_equipped.erase(id)
	changed.emit()
	user_changed.emit()
	return true


static func practice() -> PlayerEquipment:
	var equipment := PlayerEquipment.new()
	for id in IDS:
		equipment.grant(id, false)
	return equipment
