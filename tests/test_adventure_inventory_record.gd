extends "res://tests/sandboxed_test.gd"
## Single-record pickup commits, failed writes and private loadout restoration.

var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("[PASS] ", message)
	else:
		_failures += 1
		printerr("[FAIL] ", message)


func _run() -> void:
	var dir := "user://adventure_inventory_test_%d" % OS.get_process_id()
	var scope := SaveScope.new(dir)
	var record := AdventureInventoryRecord.new()
	_check(scope.register(record), "Register an isolated adventure")
	var inventory := PlayerInventory.new()
	inventory.max_slots = 1
	var hotbar := PlayerHotbar.new()
	var equipment := PlayerEquipment.new()
	_check(record.bind_player("rosie", inventory, hotbar, equipment), "Bind the first Chibi")
	var berry := preload("res://features/items/inventory/strawberry.tres") as ItemDefinition
	_check(record.claim("intro", "patch", berry, 25, 25, 25) == 20,
		"Capacity accepts twenty and debits only twenty")
	_check(record.pickup_remaining("intro", "patch", berry, 25) == 5,
		"Five remain at the source")
	_check(record.claim("intro", "patch", berry, 25, 25, 25) == 0,
		"Reject a stale source")
	_check(record.claim("intro", "patch", berry, 25, 5, 5) == 0
		and record.pickup_remaining("intro", "patch", berry, 25) == 5,
		"A full pack leaves the remainder untouched")
	hotbar.assign(2, berry.id)
	hotbar.select(2)
	equipment.grant(PlayerEquipment.SCARF)
	equipment.set_equipped(PlayerEquipment.SCARF, false)
	var path := scope.path_of(record)
	_check(FileAccess.file_exists(path), "The single record was written")
	scope.close()

	scope = SaveScope.new(dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	inventory = PlayerInventory.new()
	inventory.max_slots = 1
	hotbar = PlayerHotbar.new()
	equipment = PlayerEquipment.new()
	_check(record.bind_player("rosie", inventory, hotbar, equipment)
		and inventory.get_quantity(berry.id) == 20 and hotbar.slots[2] == berry.id
		and hotbar.selected_slot == 2 and equipment.owns(PlayerEquipment.SCARF)
		and not equipment.is_equipped(PlayerEquipment.SCARF),
		"Reload quantities, selection and equipment")
	_check(record.pickup_remaining("intro", "patch", berry, 25) == 5,
		"Reload the matching source balance")
	var other_inventory := PlayerInventory.new()
	var other_hotbar := PlayerHotbar.new()
	var other_equipment := PlayerEquipment.new()
	_check(record.bind_player("clover", other_inventory, other_hotbar, other_equipment)
		and other_inventory.get_quantity(berry.id) == 0
		and not other_equipment.owns(PlayerEquipment.SCARF),
		"Another Chibi has a private loadout")
	record.set_disposable(true)
	_check(record.claim("intro", "patch", berry, 25, 5, 5) == 5,
		"Disposable playtest can claim the remainder")
	record.set_disposable(false)
	_check(other_inventory.get_quantity(berry.id) == 0
		and record.pickup_remaining("intro", "patch", berry, 25) == 5,
		"Disposable changes leave the adventure unchanged")
	var writes: Array = []
	scope.written.connect(func(_p: SaveParticipant, ok: bool) -> void: writes.append(ok))
	_check(record.claim("intro", "second", berry, 1, 1, 1) == 1
		and writes == [true] and other_hotbar.slots[0] == berry.id,
		"First acquisition saves the source, item and shortcut in one write")
	other_hotbar.clear(0)
	other_inventory.try_remove(berry.id, 1)
	_check(record.claim("intro", "third", berry, 1, 1, 1) == 1
		and other_hotbar.slots[0].is_empty(),
		"Replenishment respects a manually cleared shortcut")
	scope.close()

	# A path under a regular file cannot be created, so replacement fails.
	var bad_scope := SaveScope.new(dir + "/failed")
	var bad := AdventureInventoryRecord.new()
	bad.path_override = path + "/not_a_directory.json"
	bad_scope.register(bad)
	var failed_inventory := PlayerInventory.new()
	bad.bind_player("rosie", failed_inventory, PlayerHotbar.new(), PlayerEquipment.new())
	_check(bad.claim("intro", "patch", berry, 1, 1, 1) == 0
		and failed_inventory.get_quantity(berry.id) == 0
		and bad.pickup_remaining("intro", "patch", berry, 1) == 1,
		"Failed writes leave both quantities unchanged")
	bad_scope.close()
	_check_crash_boundary(dir + "/crash", berry)
	quit(0 if _failures == 0 else 1)


func _check_crash_boundary(dir: String, berry: ItemDefinition) -> void:
	var writer := SaveScope.new(dir)
	var record := AdventureInventoryRecord.new()
	writer.register(record)
	var inventory := PlayerInventory.new()
	_check(record.bind_player("rosie", inventory, PlayerHotbar.new(), PlayerEquipment.new())
		and record.claim("intro", "patch", berry, 3, 3, 1) == 1,
		"Write the initial complete revision")
	var path := writer.path_of(record)
	# Simulate interruption while writing the temporary file, before rename.
	# Keep the writer open while a new scope reads the last committed file.
	var temporary := FileAccess.open(path + SaveFile.TEMPORARY, FileAccess.WRITE)
	_check(temporary != null, "Open the uncommitted temporary file")
	if temporary == null:
		writer.close()
		return
	temporary.store_string('{"interrupted":')
	temporary.close()
	_check(_read_crash_state(dir, berry) == [1, 2],
		"An interrupted temporary write restores the prior backpack and source")
	_check(record.claim("intro", "patch", berry, 3, 2, 1) == 1,
		"Commit the next complete revision")
	_check(_read_crash_state(dir, berry) == [2, 1],
		"Reopening after replacement restores both new quantities")
	writer.unregister(record, false)
	writer.close()


func _read_crash_state(dir: String, berry: ItemDefinition) -> Array:
	var reader := SaveScope.new(dir)
	var record := AdventureInventoryRecord.new()
	reader.register(record)
	var inventory := PlayerInventory.new()
	var bound := record.bind_player("rosie", inventory, PlayerHotbar.new(), PlayerEquipment.new())
	var state := [inventory.get_quantity(berry.id), record.pickup_remaining("intro", "patch", berry, 3)]
	_check(bound and record.load_result == SaveLoad.Result.SAVE, "Read a committed revision in a fresh scope")
	reader.unregister(record, false)
	reader.close()
	return state
