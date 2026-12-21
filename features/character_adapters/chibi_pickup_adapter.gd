class_name ChibiPickupAdapter
extends Node
## Game-side pickup, inventory, and hotbar adapter for a generic ShCharacter3D actor.
## Owns PlayerInventory and PlayerHotbar without adding game dependencies to ShCharacter3D.

signal pickup_availability_changed(available: bool, item_icon: Texture2D, item_name: String)
signal pickup_rejected(reason: String)
signal item_picked_up(item_id: StringName, accepted_count: int)

const PickupItem := preload("res://features/items/scripts/pickup_item.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")

var inventory: PlayerInventory
var hotbar: PlayerHotbar
var equipment: PlayerEquipment
var controls_enabled := true
var adventure_record: AdventureInventoryRecord
var _adventure_scope: SaveScope
var _destination := ""
var _adventure_required := false
var _seen_practice_items: Dictionary = {}

var _character: ShCharacter3D
var _bound := false
var _available := false
var _available_icon: Texture2D
var _available_name := ""


func bind(
	character: ShCharacter3D,
	player_inventory: PlayerInventory = null,
	player_hotbar: PlayerHotbar = null,
	player_equipment: PlayerEquipment = null
) -> bool:
	unbind()
	if not is_instance_valid(character):
		return false
	_character = character
	inventory = player_inventory if player_inventory != null else PlayerInventory.new()
	hotbar = player_hotbar if player_hotbar != null else PlayerHotbar.new()
	equipment = player_equipment if player_equipment != null else PlayerEquipment.new()
	hotbar.bind_inventory(inventory)
	_bound = true
	set_physics_process(true)
	set_process_unhandled_input(true)
	return true


func unbind() -> void:
	if adventure_record != null:
		adventure_record.unbind_player()
		adventure_record = null
	if _adventure_scope != null:
		_adventure_scope.close()
		_adventure_scope = null
	_destination = ""
	_adventure_required = false
	_seen_practice_items.clear()
	_bound = false
	_character = null
	_publish_availability(false, null, "")
	set_physics_process(false)
	set_process_unhandled_input(false)


## Bind the active adventure before exposing its inventory to HUD or Gear.
## Practice callers leave this unbound and retain their fresh local state.
func bind_adventure(destination: String, authority: bool = true) -> bool:
	_adventure_required = true
	if not _bound or not is_inside_tree() or destination.is_empty() or _adventure_scope != null:
		return false
	var identity := get_node_or_null(^"/root/AdventureIdentity")
	if identity == null:
		return false
	var adventure_id := str(identity.call("adventure_id"))
	var chibi_id := str(identity.call("chibi_id"))
	if not WorldFormat.is_canonical_uuid(adventure_id) or not WorldFormat.is_canonical_uuid(chibi_id):
		return false
	var hub := get_node_or_null(^"/root/SaveHub")
	if hub == null:
		return false
	var worlds_dir := String(hub.get("worlds_dir"))
	_adventure_scope = SaveScope.new(worlds_dir.path_join("adventures").path_join(adventure_id), authority)
	adventure_record = AdventureInventoryRecord.new()
	if not _adventure_scope.register(adventure_record) \
			or not adventure_record.bind_player(chibi_id, inventory, hotbar, equipment):
		_adventure_scope.unregister(adventure_record, false)
		_adventure_scope.close()
		_adventure_scope = null
		adventure_record = null
		return false
	_destination = destination
	for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
		if get_parent().is_ancestor_of(node) and node is PickupItem and not (node as PickupItem).placement_id.is_empty():
			(node as PickupItem).bind_inventory_record(adventure_record, destination)
	return true


func is_bound() -> bool:
	return _bound and is_instance_valid(_character) and _character.is_inside_tree()


func set_controls_enabled(enabled: bool) -> void:
	controls_enabled = enabled
	if not controls_enabled:
		_publish_availability(false, null, "")


func _ready() -> void:
	set_physics_process(_bound)
	set_process_unhandled_input(_bound)


func _exit_tree() -> void:
	unbind()


func _physics_process(_delta: float) -> void:
	if not is_bound() or not controls_enabled:
		_publish_availability(false, null, "")
		return
	var nearest := find_nearest_reachable_pickup()
	if nearest == null or nearest.item_definition == null:
		_publish_availability(false, null, "")
		return
	_publish_availability(
		true,
		nearest.item_definition.icon,
		nearest.item_definition.display_name
	)


func _unhandled_input(event: InputEvent) -> void:
	if not is_bound() or not controls_enabled:
		return
	if InputMap.has_action(&"pick_up") and event.is_action_pressed(&"pick_up"):
		if try_pickup_nearest() > 0:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key_event := event as InputEventKey
		if not InputMap.has_action(&"pick_up") and key_event.physical_keycode == KEY_E:
			if try_pickup_nearest() > 0:
				get_viewport().set_input_as_handled()
			return
		var slot := _hotbar_slot_for_key(key_event.physical_keycode)
		if slot >= 0 and hotbar != null and hotbar.select(slot):
			get_viewport().set_input_as_handled()


## Find the closest visible, unobstructed PickupItem within reach of the character.
func find_nearest_reachable_pickup() -> PickupItem:
	if not is_bound() or not is_inside_tree():
		return null
	var origin := _character.get_capsule_center_world()
	var best: PickupItem = null
	var best_distance_sq := INF
	for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
		var pickup := node as PickupItem
		if not is_instance_valid(pickup) or pickup.item_definition == null:
			continue
		if _adventure_required and pickup.placement_id.is_empty():
			continue
		if not pickup.is_reachable(_character, origin):
			continue
		var distance_sq := origin.distance_squared_to(pickup.global_position)
		if distance_sq < best_distance_sq:
			best_distance_sq = distance_sq
			best = pickup
	return best


## Attempt to pick up the nearest reachable world item. Returns accepted count.
func try_pickup_nearest() -> int:
	if not is_bound():
		return 0
	var pickup := find_nearest_reachable_pickup()
	if pickup == null:
		return 0
	if not pickup.placement_id.is_empty():
		if adventure_record == null:
			return 0
		return pickup.take_with_receiver(
			_character, _character.get_capsule_center_world(),
			Callable(self, &"_accept_persistent_pickup").bind(pickup)
		)
	return pickup.take_with_receiver(
		_character,
		_character.get_capsule_center_world(),
		Callable(self, &"accept_pickup")
	)


## Receive an offered pickup into the game-owned inventory and auto-slot empty hotbar shortcuts.
func accept_pickup(definition: ItemDefinition, count: int) -> int:
	if _adventure_required or inventory == null or definition == null or count <= 0:
		return 0
	var accepted := inventory.try_add(definition, count)
	if accepted <= 0:
		pickup_rejected.emit("Pack full")
		return 0
	if not _seen_practice_items.has(definition.id):
		_seen_practice_items[definition.id] = true
		_assign_first_shortcut(definition)
	item_picked_up.emit(definition.id, accepted)
	return accepted


func _accept_persistent_pickup(definition: ItemDefinition, count: int, pickup: PickupItem) -> int:
	if adventure_record == null or not is_instance_valid(pickup):
		return 0
	var accepted := adventure_record.claim(_destination, pickup.placement_id, definition,
		pickup.initial_count(), count, count)
	if accepted <= 0:
		pickup_rejected.emit(adventure_record.last_claim_error)
		return 0
	item_picked_up.emit(definition.id, accepted)
	return accepted


func _assign_first_shortcut(definition: ItemDefinition) -> void:
	if hotbar != null and not hotbar.slots.has(definition.id):
		for slot in PlayerHotbar.SLOT_COUNT:
			if hotbar.slots[slot].is_empty():
				hotbar.assign(slot, definition.id, inventory)
				break


func _publish_availability(available: bool, icon: Texture2D, item_name: String) -> void:
	if _available == available and _available_icon == icon and _available_name == item_name:
		return
	_available = available
	_available_icon = icon
	_available_name = item_name
	pickup_availability_changed.emit(available, icon, item_name)


func _hotbar_slot_for_key(physical_keycode: Key) -> int:
	match physical_keycode:
		KEY_1:
			return 0
		KEY_2:
			return 1
		KEY_3:
			return 2
		KEY_4:
			return 3
		KEY_5:
			return 4
		KEY_6:
			return 5
		_:
			return -1
