class_name AdventureInventoryRecord
extends SaveParticipant
## One host-owned record contains both backpack quantities and world pickup
## balances. A pickup is acknowledged only after this file has been replaced.

const DEFINITIONS: Array[ItemDefinition] = [
	preload("res://features/items/inventory/strawberry.tres"),
	preload("res://features/items/inventory/river_pebble.tres"),
]

var _data := {"revision": 0, "players": {}, "pickups": {}}
var _player_id := ""
var _inventory: PlayerInventory
var _hotbar: PlayerHotbar
var _equipment: PlayerEquipment
var _restoring := false
var _writable := true
var _confirmed_player: Dictionary = {}
var _disposable_data: Dictionary = {}
var _disposable_player: Dictionary = {}
var last_claim_error := ""


func _init() -> void:
	key = &"adventure_inventory"
	version = 1
	host_only = true
	compact = true


func _save_data() -> Dictionary:
	return _data.duplicate(true)


func _should_write() -> bool:
	return _writable and _disposable_data.is_empty()


func _load_data(data: Variant, loaded: SaveLoad) -> void:
	_writable = loaded.result != SaveLoad.Result.UNREADABLE and loaded.result != SaveLoad.Result.NO_AUTHORITY
	if data is Dictionary:
		_data = _normalize_numbers(data)
	else:
		_data = {"revision": 0, "players": {}, "pickups": {}}


func _check(data: Dictionary) -> String:
	if not _whole(data.get("revision")) or int(data.revision) < 0:
		return "Invalid inventory revision"
	if not data.get("players") is Dictionary or not data.get("pickups") is Dictionary:
		return "Missing inventory records"
	for id: Variant in data.players:
		var entry: Variant = data.players[id]
		if str(id).is_empty() or not entry is Dictionary:
			return "Invalid player record"
		var inventory: Variant = entry.get("inventory")
		if not inventory is Dictionary or not inventory.get("quantities") is Dictionary:
			return "Invalid inventory"
		for item: Variant in inventory.quantities:
			var count: Variant = inventory.quantities[item]
			if str(item).is_empty() or not _whole(count) or int(count) <= 0:
				return "Invalid quantity"
		if not entry.get("hotbar") is Dictionary or not entry.get("equipment") is Dictionary:
			return "Invalid loadout"
		if entry.has("seen_items") and not entry.seen_items is Array:
			return "Invalid item history"
	for destination: Variant in data.pickups:
		var placements: Variant = data.pickups[destination]
		if str(destination).is_empty() or not placements is Dictionary:
			return "Invalid pickup destination"
		for placement: Variant in placements:
			var balance: Variant = placements[placement]
			if str(placement).is_empty() or not balance is Dictionary:
				return "Invalid pickup placement"
			if str(balance.get("item_id", "")).is_empty() or not _whole(balance.get("remaining")) \
					or int(balance.remaining) < 0:
				return "Invalid pickup balance"
	return ""


## Restore inventory before shortcuts and equipment. Unknown definitions leave
## the stored record untouched and prevent binding this player.
func bind_player(chibi_id: String, inventory: PlayerInventory, hotbar: PlayerHotbar,
		equipment: PlayerEquipment) -> bool:
	unbind_player()
	if not _writable or chibi_id.is_empty() or inventory == null or hotbar == null or equipment == null:
		return false
	for definition in DEFINITIONS:
		inventory.register_definition(definition)
	var entry: Dictionary = _data.players.get(chibi_id, {})
	_restoring = true
	var ok := true
	if not entry.is_empty():
		ok = inventory.restore_snapshot(entry.inventory, DEFINITIONS, false)
		if ok:
			ok = hotbar.restore_snapshot(entry.hotbar, inventory, false)
		if ok:
			ok = equipment.restore_snapshot(entry.equipment, false)
	else:
		hotbar.bind_inventory(inventory)
	_restoring = false
	if not ok:
		return false
	_player_id = chibi_id
	_inventory = inventory
	_hotbar = hotbar
	_equipment = equipment
	_confirmed_player = _player_entry(inventory.snapshot()).duplicate(true)
	inventory.changed.connect(_on_loadout_changed)
	hotbar.shortcut_user_changed.connect(_on_shortcut_changed)
	hotbar.selection_user_changed.connect(_on_selection_changed)
	equipment.changed.connect(_on_loadout_changed)
	return true


func unbind_player() -> void:
	if _inventory != null and _inventory.changed.is_connected(_on_loadout_changed):
		_inventory.changed.disconnect(_on_loadout_changed)
	if _hotbar != null:
		if _hotbar.shortcut_user_changed.is_connected(_on_shortcut_changed):
			_hotbar.shortcut_user_changed.disconnect(_on_shortcut_changed)
		if _hotbar.selection_user_changed.is_connected(_on_selection_changed):
			_hotbar.selection_user_changed.disconnect(_on_selection_changed)
	if _equipment != null and _equipment.changed.is_connected(_on_loadout_changed):
		_equipment.changed.disconnect(_on_loadout_changed)
	_player_id = ""
	_inventory = null
	_hotbar = null
	_equipment = null
	_confirmed_player = {}


## Developer playtests use a disposable copy and restore the live adventure
## loadout when the playtest ends. Nothing from the copy is written.
func set_disposable(enabled: bool) -> void:
	if enabled == (not _disposable_data.is_empty()):
		return
	if enabled:
		if _inventory == null:
			return
		_disposable_data = _data.duplicate(true)
		_disposable_player = _player_entry(_inventory.snapshot()).duplicate(true)
		return
	_data = _disposable_data
	_disposable_data = {}
	if _inventory != null:
		_restoring = true
		_inventory.restore_snapshot(_disposable_player.inventory, DEFINITIONS)
		_hotbar.restore_snapshot(_disposable_player.hotbar, _inventory)
		_equipment.restore_snapshot(_disposable_player.equipment)
		_restoring = false
	_disposable_player = {}


func pickup_remaining(destination: String, placement: String, definition: ItemDefinition,
		initial_count: int) -> int:
	if destination.is_empty() or placement.is_empty() or definition == null:
		return 0
	var placements: Dictionary = _data.pickups.get(destination, {})
	var balance: Dictionary = placements.get(placement, {})
	if balance.is_empty():
		return maxi(initial_count, 0)
	if str(balance.item_id) != String(definition.id):
		return 0
	return int(balance.remaining)


## The caller supplies the count it observed at the source. A stale source or
## retry cannot debit a newer balance. No live signals fire before save_now.
func claim(destination: String, placement: String, definition: ItemDefinition,
		initial_count: int, observed: int, requested: int) -> int:
	last_claim_error = "Pickup is unavailable"
	if not _writable or _inventory == null or definition == null or not DEFINITIONS.has(definition) or requested <= 0 \
			or destination.is_empty() or placement.is_empty():
		return 0
	var available := pickup_remaining(destination, placement, definition, initial_count)
	if available <= 0 or available != observed or requested > available:
		return 0
	var staged := PlayerInventory.new()
	staged.max_slots = _inventory.max_slots
	if not staged.restore_snapshot(_inventory.snapshot(), DEFINITIONS, false):
		return 0
	var accepted := staged.try_add(definition, mini(requested, available))
	if accepted <= 0:
		last_claim_error = "Pack full"
		return 0
	# Assign a shortcut only on first acquisition. A manual clear remains
	# cleared when the item is collected again.
	var staged_hotbar := PlayerHotbar.new()
	if not staged_hotbar.restore_snapshot(_hotbar.snapshot(), staged, false):
		return 0
	var seen := _seen_items()
	var item_key := String(definition.id)
	if not seen.has(item_key):
		seen.append(item_key)
		if not staged_hotbar.slots.has(definition.id):
			for slot in PlayerHotbar.SLOT_COUNT:
				if staged_hotbar.slots[slot].is_empty():
					staged_hotbar.assign(slot, definition.id)
					break
	var previous := _data
	_data = _data.duplicate(true)
	if not _data.pickups.has(destination):
		_data.pickups[destination] = {}
	_data.pickups[destination][placement] = {"item_id": String(definition.id), "remaining": available - accepted}
	var entry := _player_entry(staged.snapshot())
	entry.hotbar = staged_hotbar.snapshot()
	entry.seen_items = seen
	_data.players[_player_id] = entry
	_data.revision = int(_data.revision) + 1
	if _disposable_data.is_empty() and not save_now():
		_data = previous
		last_claim_error = "Pickup could not be saved"
		return 0
	if _disposable_data.is_empty():
		_confirmed_player = _data.players[_player_id].duplicate(true)
	_restoring = true
	_inventory.restore_snapshot(staged.snapshot(), DEFINITIONS)
	_hotbar.restore_snapshot(staged_hotbar.snapshot(), _inventory)
	_restoring = false
	_inventory.item_accepted.emit(definition.id, accepted)
	last_claim_error = ""
	return accepted


func _player_entry(inventory_snapshot: Dictionary) -> Dictionary:
	return {"inventory": inventory_snapshot, "hotbar": _hotbar.snapshot(),
		"equipment": _equipment.snapshot(), "seen_items": _seen_items()}


func _seen_items() -> Array:
	var entry: Dictionary = _data.players.get(_player_id, {})
	if entry.has("seen_items") and entry.seen_items is Array:
		return (entry.seen_items as Array).duplicate()
	var seen: Array = []
	if entry.has("inventory"):
		for item: Variant in entry.inventory.get("quantities", {}):
			seen.append(str(item))
	return seen


func _on_shortcut_changed(_operation: StringName, _slot: int, _item_id: StringName) -> void:
	_on_loadout_changed()


func _on_selection_changed(_slot: int) -> void:
	_on_loadout_changed()


func _on_loadout_changed() -> void:
	if _restoring or not _writable or _inventory == null or not _disposable_data.is_empty():
		return
	var entry := _player_entry(_inventory.snapshot())
	if entry == _confirmed_player:
		return
	var previous := _data
	_data = _data.duplicate(true)
	_data.players[_player_id] = entry
	_data.revision = int(_data.revision) + 1
	if not save_now():
		_data = previous
		# Restore the last confirmed state without sending player commands.
		if not _confirmed_player.is_empty():
			_restoring = true
			_inventory.restore_snapshot(_confirmed_player.inventory, DEFINITIONS)
			_hotbar.restore_snapshot(_confirmed_player.hotbar, _inventory, false)
			_equipment.restore_snapshot(_confirmed_player.equipment, false)
			_restoring = false
	else:
		_confirmed_player = _data.players[_player_id].duplicate(true)


static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) \
		and float(value) == floorf(float(value)) and absf(float(value)) <= 9007199254740991.0


## Godot's JSON parser reads numbers as floats. Runtime snapshots use integers.
static func _normalize_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key_value: Variant in value:
			result[key_value] = _normalize_numbers(value[key_value])
		return result
	if value is Array:
		var result: Array = []
		for entry: Variant in value:
			result.append(_normalize_numbers(entry))
		return result
	if typeof(value) == TYPE_FLOAT and _whole(value):
		return int(value)
	return value
