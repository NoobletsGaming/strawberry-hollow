extends "res://tests/sandboxed_test.gd"
## Exercise the same inventory and equipment views mounted by the Gym.
## Optional rendered captures use --capture-dir <absolute path>.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const BERRY := preload("res://features/items/inventory/strawberry.tres")

var _failures: Array[String] = []
var _capture_dir := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var index := args.find("--capture-dir")
	if index >= 0 and index + 1 < args.size():
		_capture_dir = args[index + 1]
		DirAccess.make_dir_recursive_absolute(_capture_dir)
	call_deferred("_run")


func _run() -> void:
	# An independent adventure fixture remains untouched throughout practice.
	var adventure := PlayerInventory.new()
	adventure.try_add(BERRY, 2)
	var shortcuts := PlayerHotbar.new()
	shortcuts.bind_inventory(adventure)
	shortcuts.assign(2, BERRY.id)
	shortcuts.select(2)
	var equipment := PlayerEquipment.new()
	equipment.grant(PlayerEquipment.SCARF)
	var home := [adventure.snapshot(), shortcuts.snapshot(), equipment.snapshot()]

	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	await process_frame
	var session := gym.get_node("AdaptiveSession")
	var pickup: ChibiPickupAdapter = session.get("pickup_adapter")
	var hud: InventoryHotbarHUD = session.get("_hotbar_hud")
	var journal: Control = session.get("_journal")
	_check(pickup.equipment.is_equipped(PlayerEquipment.SNORKEL), "Practice equipment is freely available")
	pickup.inventory.try_add(BERRY, 1)
	pickup.hotbar.assign(2, BERRY.id)
	pickup.hotbar.select(2)
	pickup.inventory.try_remove(BERRY.id, 1)
	var slot := hud.get_node("HotbarSlot3") as InventorySlotButton
	_check(slot.disabled and slot.get_node("Quantity").text == "×0"
		and pickup.hotbar.slots[2] == BERRY.id and not pickup.hotbar.select(2),
		"Depletion retains slot three, greys it and prevents activation")
	await _shot("01-depleted-hud")
	session.call("_open_journal_page", 0)
	var gear_slot := journal.get("_hotbar_slot_buttons")[2] as InventorySlotButton
	_check(gear_slot.get_node("Quantity").text == "×0", "Gear displays the same depleted shortcut")
	await _shot("02-depleted-gear")

	var inventory_save := pickup.inventory.snapshot()
	var hotbar_save := pickup.hotbar.snapshot()
	var restored := PlayerInventory.new()
	var defs: Array[ItemDefinition] = [BERRY]
	_check(restored.restore_snapshot(inventory_save, defs, false), "Restore inventory first")
	var restored_hotbar := PlayerHotbar.new()
	var events: Array = []
	restored_hotbar.shortcut_user_changed.connect(func(_op: StringName, _slot: int, _id: StringName) -> void:
		events.append("shortcut"))
	restored_hotbar.selection_user_changed.connect(func(_slot: int) -> void: events.append("selection"))
	restored_hotbar.changed.connect(func() -> void: events.append("presentation"))
	_check(restored_hotbar.restore_snapshot(hotbar_save, restored, false)
		and restored_hotbar.slots[2] == BERRY.id and not restored_hotbar.is_usable(2)
		and events.is_empty(), "Restore preserves known zero-count IDs without commands or notifications")
	restored.try_add(BERRY, 1)
	_check(restored_hotbar.is_usable(2), "Replenishment reactivates the same slot")
	restored_hotbar.clear(2)
	restored.try_remove(BERRY.id, 1)
	restored.try_add(BERRY, 1)
	_check(restored_hotbar.slots[2].is_empty(), "Manual clearing survives replenishment")
	_check(restored_hotbar.assign(2, BERRY.id) and restored_hotbar.select(2), "Manual reassignment works")
	pickup.equipment.set_equipped(PlayerEquipment.SNORKEL, false)
	session.call("resume_game")
	session.call("_open_journal_page", 0)
	_check(not pickup.equipment.is_equipped(PlayerEquipment.SNORKEL),
		"Practice equipment changes persist while the visit remains open")
	journal.call("_select_gear", 1)
	var equip := journal.get("_equip_button") as Button
	_check(equip != null and equip.text == "Equip", "Gear reflects unequipped practice equipment")
	equip.pressed.emit()
	_check(pickup.equipment.is_equipped(PlayerEquipment.SNORKEL), "Gear equips owned functional equipment")
	var equipment_copy := PlayerEquipment.new()
	_check(equipment_copy.restore_snapshot(pickup.equipment.snapshot(), false)
		and equipment_copy.is_equipped(PlayerEquipment.SNORKEL)
		and not equipment_copy.restore_snapshot({"version": 1, "owned": [], "equipped": [PlayerEquipment.SCARF]}, false),
		"Equipment restores ownership and rejects unowned equipped IDs")
	pickup.inventory.try_add(BERRY, 1)
	_check(not slot.disabled and gear_slot.get_node("Quantity").text == "×1",
		"HUD and Gear both react to replenishment")
	var old_inventory := pickup.inventory
	var old_equipment := pickup.equipment
	gym.queue_free()
	await process_frame
	await process_frame
	_check(home == [adventure.snapshot(), shortcuts.snapshot(), equipment.snapshot()],
		"Practice leaves adventure inventory, shortcuts and equipment unchanged")
	_check(old_equipment.changed.get_connections().is_empty(), "Gym releases equipment listeners")
	gym = GYM.instantiate() as Node3D
	root.add_child(gym)
	await process_frame
	session = gym.get_node("AdaptiveSession")
	pickup = session.get("pickup_adapter")
	_check(pickup.inventory != old_inventory and pickup.inventory.get_quantity(BERRY.id) == 0
		and pickup.equipment.is_equipped(PlayerEquipment.SNORKEL), "Re-entering Gym starts fresh")
	gym.queue_free()
	await process_frame
	# Let the audio server release the Gym's wind playbacks.
	await create_timer(0.3).timeout
	if _failures.is_empty():
		print("Inventory loadout checks passed")
	else:
		for failure in _failures:
			printerr("[FAIL] ", failure)
	quit(0 if _failures.is_empty() else 1)


func _shot(name: String) -> void:
	if _capture_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	_check(root.get_texture().get_image().save_png(_capture_dir.path_join(name + ".png")) == OK,
		"Capture " + name)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
