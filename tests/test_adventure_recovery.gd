extends "res://tests/sandboxed_test.gd"
## Recovery and compatibility at the adventure record boundary.

const Identity := preload("res://features/adventure_identity/adventure_identity.gd")
const BERRY := preload("res://features/items/inventory/strawberry.tres")
const CHIBI_A := "00000000-0000-4000-8000-000000000001"
const CHIBI_B := "00000000-0000-4000-8000-000000000002"
const CHIBI_C := "00000000-0000-4000-8000-000000000004"
const LOCAL := "00000000-0000-4000-8000-000000000003"
const TOKEN_A := "guest:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const TOKEN_B := "guest:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

var _failures := 0
var _dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures += 1
		printerr("[FAIL] ", message)
	else:
		print("[PASS] ", message)


func _run() -> void:
	_dir = "user://adventure_recovery_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(_dir)
	var path := _dir.path_join("adventure_inventory.json")
	var scope := SaveScope.new(_dir)
	var record := AdventureInventoryRecord.new()
	scope.register(record)
	var pack := PlayerInventory.new()
	var bar := PlayerHotbar.new()
	var gear := PlayerEquipment.new()
	_check(record.bind_player(CHIBI_A, pack, bar, gear), "Bind a fresh Chibi")
	_check(record.claim("intro", "berry", BERRY, 3, 3, 1) == 1, "Write the baseline pickup")
	_check(record.bind_remote_identity(TOKEN_A, CHIBI_B, CHIBI_A)
		and record.bind_remote_identity(TOKEN_A, CHIBI_C, CHIBI_A), "Persist multiple Chibis for one device")
	_check(not record.bind_remote_identity(TOKEN_B, CHIBI_B, CHIBI_A)
		and not record.bind_remote_identity(TOKEN_A, CHIBI_A, CHIBI_A),
		"Reject conflicting guest and local identities")
	scope.close()
	var original := FileAccess.get_file_as_string(path)
	var valid: Dictionary = JSON.parse_string(original)
	_check(not valid.is_empty(), "Read the baseline envelope")

	# A truncated primary loads the last complete backup and repairs it on save.
	_write(path + SaveFile.BACKUP, original)
	_write(path, "{truncated")
	scope = SaveScope.new(_dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	_check(record.load_result == SaveLoad.Result.BACKUP
		and record.bind_player(CHIBI_A, PlayerInventory.new(), PlayerHotbar.new(), PlayerEquipment.new())
		and record.bind_remote_identity(TOKEN_A, CHIBI_B, CHIBI_A)
		and record.bind_remote_identity(TOKEN_A, CHIBI_C, CHIBI_A)
		and not record.bind_remote_identity(TOKEN_B, CHIBI_B, CHIBI_A),
		"Recover the backup and preserve the guest binding")
	scope.close()
	_check(SaveFile.parse(path) != null and FileAccess.file_exists(path + SaveFile.DAMAGED),
		"Repair the primary and retain the truncated file")

	# A future primary must not be overwritten by a readable older backup.
	var future := valid.duplicate(true)
	future.version = 99
	var future_text := JSON.stringify(future)
	_write(path, future_text)
	_write(path + SaveFile.BACKUP, original)
	scope = SaveScope.new(_dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	_check(record.load_result == SaveLoad.Result.BACKUP
		and not record.bind_player(CHIBI_A, PlayerInventory.new(), PlayerHotbar.new(), PlayerEquipment.new())
		and not record.save_now(), "Block writes when the primary belongs to a newer version")
	scope.close()
	_check(FileAccess.get_file_as_string(path) == future_text
		and FileAccess.get_file_as_string(path + SaveFile.BACKUP) == original,
		"Future primary and backup remain byte-for-byte intact")

	# A newer nested loadout version must also prevent a downgrade.
	var nested_future := valid.duplicate(true)
	nested_future.data.players[CHIBI_A].hotbar.version = 99
	var nested_text := JSON.stringify(nested_future)
	_write(path, nested_text)
	scope = SaveScope.new(_dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	_check(record.load_result == SaveLoad.Result.BACKUP and not record.save_now(),
		"Block a newer nested snapshot even with a readable backup")
	scope.close()
	_check(FileAccess.get_file_as_string(path) == nested_text, "Nested future data remains intact")

	# An unknown item is retained, including the rest of that player's loadout.
	var unknown := valid.duplicate(true)
	unknown.data.players[CHIBI_A].inventory.quantities = {"item.future": 1}
	var unknown_text := JSON.stringify(unknown)
	_write(path, unknown_text)
	DirAccess.remove_absolute(path + SaveFile.BACKUP)
	scope = SaveScope.new(_dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	pack = PlayerInventory.new()
	pack.register_definition(BERRY)
	pack.try_add(BERRY, 2)
	bar = PlayerHotbar.new()
	gear = PlayerEquipment.new()
	_check(record.load_result == SaveLoad.Result.SAVE
		and not record.bind_player(CHIBI_A, pack, bar, gear)
		and pack.get_quantity(BERRY.id) == 2, "Unknown definitions do not partially restore the player")
	scope.close()
	_check(FileAccess.get_file_as_string(path) == unknown_text, "Unknown definitions survive an untouched close")

	# Unknown shortcut and equipment IDs also prevent partial restoration.
	for field: String in ["hotbar", "equipment"]:
		unknown = valid.duplicate(true)
		if field == "hotbar":
			unknown.data.players[CHIBI_A].hotbar.slots[0] = "item.future"
		else:
			unknown.data.players[CHIBI_A].equipment.owned = ["equipment.future"]
		unknown_text = JSON.stringify(unknown)
		_write(path, unknown_text)
		scope = SaveScope.new(_dir)
		record = AdventureInventoryRecord.new()
		scope.register(record)
		pack = PlayerInventory.new()
		pack.register_definition(BERRY)
		pack.try_add(BERRY, 2)
		_check(not record.bind_player(CHIBI_A, pack, PlayerHotbar.new(), PlayerEquipment.new())
			and pack.get_quantity(BERRY.id) == 2, "Reject unknown %s without partial restore" % field)
		scope.close()
		_check(FileAccess.get_file_as_string(path) == unknown_text, "Keep unknown %s intact" % field)

	# Legacy three-slot snapshots are accepted and padded to six on restoration.
	var legacy := valid.duplicate(true)
	legacy.data.players[CHIBI_A].hotbar.slots = ["", "", String(BERRY.id)]
	legacy.data.players[CHIBI_A].hotbar.selected_slot = 2
	_write(path, JSON.stringify(legacy))
	scope = SaveScope.new(_dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	bar = PlayerHotbar.new()
	_check(record.bind_player(CHIBI_A, PlayerInventory.new(), bar, PlayerEquipment.new())
		and bar.slots.size() == 6 and bar.slots[2] == BERRY.id and bar.selected_slot == 2,
		"Restore a three-slot snapshot with the selected slot preserved")
	scope.close()

	# Neither a corrupt primary nor a corrupt backup may be overwritten.
	_write(path, "{broken")
	_write(path + SaveFile.BACKUP, "{also broken")
	scope = SaveScope.new(_dir)
	record = AdventureInventoryRecord.new()
	scope.register(record)
	_check(record.load_result == SaveLoad.Result.UNREADABLE and not record.save_now(),
		"Unreadable files block writes")
	scope.close()
	_check(FileAccess.get_file_as_string(path) == "{broken"
		and FileAccess.get_file_as_string(path + SaveFile.BACKUP) == "{also broken",
		"Unreadable files remain intact")

	_check_identity_conflicts()
	_check_lifetimes(valid)
	print("Adventure recovery: %d failures" % _failures)
	quit(1 if _failures else 0)


func _check_identity_conflicts() -> void:
	var dir := _dir.path_join("identity")
	var path := dir.path_join("adventure_identities.json")
	var scope := SaveScope.new(dir)
	var identity := Identity.new()
	scope.register(identity._participant)
	_check(identity.select_character("rosie"), "Create an identity fixture")
	scope.close()
	identity.free()
	var valid: Dictionary = SaveFile.parse(path)
	var invalid := valid.duplicate(true)
	invalid.data.characters["clover"] = invalid.data.characters["rosie"].duplicate(true)
	var invalid_text := JSON.stringify(invalid)
	_write(path, invalid_text)
	scope = SaveScope.new(dir)
	identity = Identity.new()
	scope.register(identity._participant)
	_check(not identity.select_character("rosie") and not identity.select_character("new"),
		"Conflicting identities cannot be reused or replaced")
	scope.close()
	identity.free()
	_check(FileAccess.get_file_as_string(path) == invalid_text, "Conflicting identity data remains intact")
	var future := valid.duplicate(true)
	future.version = 99
	var future_text := JSON.stringify(future)
	_write(path, future_text)
	_write(path + SaveFile.BACKUP, JSON.stringify(valid))
	scope = SaveScope.new(dir)
	identity = Identity.new()
	scope.register(identity._participant)
	_check(not identity.select_character("rosie"), "Do not use an older identity backup over a future primary")
	scope.close()
	identity.free()
	_check(FileAccess.get_file_as_string(path) == future_text, "Future identity data remains intact")


func _check_lifetimes(valid: Dictionary) -> void:
	var dir := _dir.path_join("lifecycle")
	DirAccess.make_dir_recursive_absolute(dir)
	_write(dir.path_join("adventure_inventory.json"), JSON.stringify(valid))
	var before := SaveScope.live_participants()
	for visit in 10:
		var scope := SaveScope.new(dir)
		var record := AdventureInventoryRecord.new()
		scope.register(record)
		var pack := PlayerInventory.new()
		var bar := PlayerHotbar.new()
		var gear := PlayerEquipment.new()
		_check(record.bind_player(CHIBI_A, pack, bar, gear), "Restore visit %d" % visit)
		record.unbind_player()
		_check(not _has_listener(pack, &"changed", record)
			and not _has_listener(bar, &"shortcut_user_changed", record)
			and not _has_listener(gear, &"changed", record), "Release visit %d listeners" % visit)
		bar.bind_inventory(null, false)
		scope.close()
	_check(SaveScope.live_participants() == before, "Repeated visits release every participant")


func _has_listener(emitter: Object, signal_name: StringName, target: Object) -> bool:
	for connection: Dictionary in emitter.get_signal_connection_list(signal_name):
		if (connection.callable as Callable).get_object() == target:
			return true
	return false


func _write(path: String, content: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()
