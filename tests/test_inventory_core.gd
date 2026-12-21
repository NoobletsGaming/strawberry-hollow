extends "res://tests/sandboxed_test.gd"

const Inventory := preload("res://features/items/inventory/player_inventory.gd")
const Hotbar := preload("res://features/items/inventory/player_hotbar.gd")
const PickupItem := preload("res://features/items/scripts/pickup_item.gd")

class TestPicker extends CharacterBody3D:
	var inventory: PlayerInventory

	func accept_pickup(definition: ItemDefinition, count: int) -> int:
		return inventory.try_add(definition, count)

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, description: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", description)
	else:
		_failed += 1
		printerr("[FAIL] ", description)


func _run() -> void:
	var definition := load("res://features/items/inventory/river_pebble.tres") as ItemDefinition
	_check(definition != null and definition.id == &"material.river_pebble"
		and definition.icon != null and definition.carry_scene != null and definition.max_stack == 20,
		"The pebble definition exposes stable identity, icon, carry scene, and stack size")

	var first := Inventory.new()
	var second := Inventory.new()
	var accepted := first.try_add(definition, 25)
	_check(accepted == 25 and first.get_quantity(definition.id) == 25 and second.get_quantity(definition.id) == 0,
		"Accepted quantities mutate only the owning player's inventory")
	var stacks := first.get_stacks()
	_check(stacks.size() == 2 and stacks[0].count == 20 and stacks[1].count == 5
		and stacks[0].item_id == definition.id and stacks[1].stack_index == 1,
		"Inventory exposes deterministic stacks bounded by each definition's max stack")

	var hotbar := Hotbar.new()
	hotbar.bind_inventory(first)
	_check(hotbar.slots.size() == Hotbar.SLOT_COUNT and Hotbar.SLOT_COUNT == 6
		and hotbar.slots == Hotbar.empty_slots(),
		"A new player's hotbar starts with six empty ID-only shortcuts")
	var selection_events: Array[StringName] = []
	var shortcut_events: Array[Array] = []
	hotbar.selection_changed.connect(func(_slot: int, _item_id: StringName) -> void:
		selection_events.append(_item_id)
	)
	hotbar.shortcut_user_changed.connect(func(operation: StringName, slot: int, item_id: StringName) -> void:
		shortcut_events.append([operation, slot, item_id])
	)
	var before := first.get_quantity(definition.id)
	_check(hotbar.assign(1, definition.id) and hotbar.select(1)
		and hotbar.selected_item_id == definition.id and first.get_quantity(definition.id) == before,
		"A hotbar shortcut selects an owned item ID without duplicating or consuming it")
	_check(hotbar.assign(1, definition.id) and hotbar.slots[1] == definition.id
		and shortcut_events.size() == 1,
		"Reassigning an item to its existing shortcut leaves it assigned and sends no clear action")
	first.try_add(definition, 1)
	var after_unrelated_add := first.get_quantity(definition.id)
	_check(selection_events.size() == 1 and selection_events[0] == definition.id,
		"Unrelated inventory quantity changes do not restart the selected carry visual")
	_check(hotbar.clear(1) and hotbar.selected_item_id.is_empty()
		and first.get_quantity(definition.id) == after_unrelated_add
		and shortcut_events.back() == [&"clear", 1, &""],
		"An explicit shortcut clear leaves inventory quantities unchanged")
	var quantity_before_sixth_slot := first.get_quantity(definition.id)
	_check(hotbar.assign(5, definition.id) and hotbar.select(5)
		and hotbar.selected_slot == 5 and hotbar.selected_item_id == definition.id,
		"The sixth shortcut can be assigned and selected by the same player-owned model")
	_check(hotbar.clear(5) and first.get_quantity(definition.id) == quantity_before_sixth_slot
		and hotbar.slots[5].is_empty(),
		"Explicitly clearing the sixth shortcut does not consume its item")
	hotbar.assign(0, definition.id)
	hotbar.assign(1, definition.id)
	hotbar.assign(2, definition.id)
	hotbar.select(1)
	var shortcut_events_before_depletion := shortcut_events.size()
	var staged := hotbar.snapshot_for_inventory({"quantities": {}})
	_check(staged.slots == hotbar.slots
		and hotbar.slots == [definition.id, definition.id, definition.id, &"", &"", &""]
		and shortcut_events.size() == shortcut_events_before_depletion,
		"A staged inventory snapshot preserves shortcuts without mutating live state")
	var remaining := first.get_quantity(definition.id)
	_check(first.try_remove(definition.id, remaining) == remaining
		and hotbar.slots == [definition.id, definition.id, definition.id, &"", &"", &""]
		and not hotbar.is_usable(1) and not hotbar.select(2)
		and shortcut_events.size() == shortcut_events_before_depletion,
		"Consuming the final item disables all shortcuts without clearing assignments")
	var legacy_hotbar := {
		"version": 1,
		"slots": [definition.id, definition.id, &""],
		"selected_slot": 2,
	}
	_check(hotbar.restore_snapshot(legacy_hotbar, first)
		and hotbar.slots == [definition.id, definition.id, &"", &"", &"", &""]
		and hotbar.selected_slot == 2,
		"A legacy save preserves known depleted item IDs")
	first.try_add(definition, 1)
	_check(hotbar.is_usable(0) and hotbar.is_usable(1),
		"Replenishing a depleted item reactivates its shortcuts")
	_check(hotbar.restore_snapshot(legacy_hotbar, first)
		and hotbar.slots == [definition.id, definition.id, &"", &"", &"", &""]
		and hotbar.selected_slot == 2 and hotbar.selected_item_id.is_empty(),
		"A legacy three-slot save preserves its IDs and selection while padding new slots")
	_check(hotbar.restore_snapshot({"version": 1, "slots": [definition.id, definition.id, &""]}, first)
		and hotbar.selected_slot == 0,
		"The permissive restore path keeps the historical default selection when the field is absent")
	_check(not hotbar.restore_snapshot({"version": 1, "slots": [&"unknown.item", &"", &""], "selected_slot": 0}, first),
		"A shortcut save with an unknown item ID remains invalid")
	_check(not hotbar.restore_snapshot({"version": 1, "slots": [definition.id, &"", &"", &"", &""],
		"selected_slot": 0}, first)
		and not hotbar.restore_snapshot({"version": 1, "slots": [definition.id, &"", &""],
		"selected_slot": 3}, first)
		and not hotbar.restore_snapshot({"version": "bad", "slots": [definition.id, &"", &""],
		"selected_slot": 0}, first),
		"Malformed slot counts and a selected index outside the legacy array are rejected")
	hotbar.clear(0)
	hotbar.clear(1)
	hotbar.clear(2)
	first.try_remove(definition.id, first.get_quantity(definition.id))
	first.try_add(definition, 1)
	_check(hotbar.slots == Hotbar.empty_slots() and hotbar.selected_item_id.is_empty(),
		"Gathering the same item later does not restore cleared shortcuts")
	_check(not hotbar.assign(0, &"missing.item") and not hotbar.assign(6, definition.id)
		and not hotbar.select(6),
		"Hotbar rejects missing inventory items and out-of-range slots")

	first.try_add(definition, 25)
	_check(first.try_remove(definition.id, 22) == 22 and first.get_quantity(definition.id) == 4,
		"Inventory removal clamps to available quantity")
	_check(first.try_remove(definition.id, 10) == 4 and first.get_item_ids().is_empty(),
		"Removing the remainder clears the owned item quantity")

	var bounded := Inventory.new()
	bounded.max_slots = 1
	var altered_definition := ItemDefinition.new()
	altered_definition.id = definition.id
	altered_definition.max_stack = 99
	_check(bounded.try_add(definition, 20) == 20 and bounded.try_add(altered_definition, 1) == 0,
		"Duplicate IDs cannot replace the registered item's stack rule")
	bounded.try_remove(definition.id, 20)
	var picker := TestPicker.new()
	picker.inventory = bounded
	var pickup := PickupItem.new()
	pickup.item_definition = definition
	pickup.quantity = 25
	root.add_child(picker)
	root.add_child(pickup)
	picker.global_position = pickup.global_position
	var pickup_events: Array[Array] = []
	pickup.picked_up.connect(func(_actor: PhysicsBody3D, item_id: StringName, accepted_count: int) -> void:
		pickup_events.append([item_id, accepted_count, pickup.remaining_count]))
	pickup.take(picker, pickup.global_position)
	_check(bounded.get_quantity(definition.id) == 20 and pickup.remaining_count == 5
		and pickup_events.size() == 1 and pickup_events[0] == [definition.id, 20, 5],
		"A partial pickup commits inventory first, then reports the accepted item/count and remainder")
	pickup.take(picker, pickup.global_position)
	_check(pickup.remaining_count == 5 and pickup_events.size() == 1,
		"A full inventory rejects a retry without consuming the pickup source")
	bounded.try_remove(definition.id, 10)
	pickup.take(picker, pickup.global_position)
	_check(bounded.get_quantity(definition.id) == 15 and pickup_events.size() == 2
		and pickup_events[1][1] == 5 and pickup_events[1][2] == 0,
		"A later partial acceptance consumes the remaining source exactly once")
	pickup.take(picker, pickup.global_position)
	_check(pickup_events.size() == 2 and pickup.remaining_count == 0,
		"A freed pickup ignores duplicate requests")
	picker.queue_free()
	pickup.queue_free()

	print("=== INVENTORY CORE: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
