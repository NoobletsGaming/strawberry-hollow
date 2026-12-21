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
var _chibi_id := ""
var _adventure_id := ""
var _remote := false
var _remote_lan: Node
var _remote_snapshot: Dictionary = {}
var _remote_pending: Dictionary = {}
var _restoring_remote := false
var _loot_hud: Node
var _refresh_timer := 0.0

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
	if _remote:
		if is_instance_valid(_remote_lan):
			if _remote_lan.is_connected("inventory_result_received", _on_remote_result):
				_remote_lan.disconnect("inventory_result_received", _on_remote_result)
			if _remote_lan.is_connected("state_packet_received", _on_remote_state):
				_remote_lan.disconnect("state_packet_received", _on_remote_state)
		if hotbar != null:
			if hotbar.shortcut_user_changed.is_connected(_on_remote_shortcut):
				hotbar.shortcut_user_changed.disconnect(_on_remote_shortcut)
			if hotbar.selection_user_changed.is_connected(_on_remote_selection):
				hotbar.selection_user_changed.disconnect(_on_remote_selection)
		if equipment != null and equipment.changed.is_connected(_on_remote_loadout_changed):
			equipment.changed.disconnect(_on_remote_loadout_changed)
	_remote = false
	_remote_lan = null
	_remote_snapshot = {}
	_remote_pending.clear()
	_loot_hud = null
	_chibi_id = ""
	_adventure_id = ""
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
	_chibi_id = chibi_id
	_adventure_id = adventure_id
	adventure_record.apply_catch_up(chibi_id)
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
	if adventure_record != null:
		_refresh_timer += _delta
		if _refresh_timer >= 0.5:
			_refresh_timer = 0.0
			_refresh_host_pickups()
	if _remote:
		for request_id: int in _remote_pending.keys():
			var pending: Dictionary = _remote_pending[request_id]
			if Time.get_ticks_msec() - int(pending.get("sent_at", 0)) > 10000:
				_remote_pending.erase(request_id)
				if pending.has("item_id"):
					pickup_rejected.emit("The host did not respond")
				else:
					_apply_remote_snapshot(_remote_snapshot)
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
		if _remote:
			var balances: Dictionary = _remote_snapshot.get("pickups", {})
			var balance: Dictionary = balances.get(pickup.placement_id, {})
			_send_remote({"operation": "claim", "placement": pickup.placement_id,
				"token": str(balance.get("token", "")), "observed": pickup.quantity,
				"requested": pickup.quantity}, pickup.item_definition.id)
			return 0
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
		pickup.initial_count(), count, count, pickup.regrow_minutes)
	if accepted <= 0:
		pickup_rejected.emit(adventure_record.last_claim_error)
		return 0
	item_picked_up.emit(definition.id, accepted)
	call_deferred("_broadcast_inventory")
	return accepted


func _broadcast_inventory() -> void:
	if not is_inside_tree():
		return
	var lan := get_node_or_null("/root/ColonyLan")
	if lan != null and bool(lan.call("is_host")):
		lan.call("broadcast_region_snapshot")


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


## A guest holds a presentation copy. Only the host can change its record.
func bind_remote_adventure(destination: String, snapshot: Dictionary) -> bool:
	_adventure_required = true
	var identity := get_node_or_null("/root/AdventureIdentity")
	var lan := get_node_or_null("/root/ColonyLan")
	if not _bound or identity == null or lan == null or not bool(lan.call("is_guest")):
		return false
	if str(snapshot.get("chibi_id", "")) != str(identity.call("chibi_id")) \
			or not WorldFormat.is_canonical_uuid(snapshot.get("adventure_id")):
		return false
	_destination = destination
	_remote = true
	_remote_lan = lan
	lan.connect("inventory_result_received", _on_remote_result)
	lan.connect("state_packet_received", _on_remote_state)
	hotbar.shortcut_user_changed.connect(_on_remote_shortcut)
	hotbar.selection_user_changed.connect(_on_remote_selection)
	equipment.changed.connect(_on_remote_loadout_changed)
	return _apply_remote_snapshot(snapshot)


func _apply_remote_snapshot(snapshot: Dictionary) -> bool:
	if not _remote or not snapshot.get("loadout") is Dictionary:
		return false
	var identity := get_node_or_null("/root/AdventureIdentity")
	if identity == null or str(snapshot.get("chibi_id", "")) != str(identity.call("chibi_id")) \
			or str(snapshot.get("adventure_id", "")) != str(identity.call("adventure_id")):
		return false
	if int(snapshot.get("revision", -1)) < int(_remote_snapshot.get("revision", -1)):
		return false
	var loadout: Dictionary = snapshot.loadout
	if snapshot == _remote_snapshot and inventory.snapshot() == loadout.get("inventory") \
			and hotbar.snapshot() == loadout.get("hotbar") and equipment.snapshot() == loadout.get("equipment"):
		return true
	# Validate all three parts before touching the live presentation copy.
	var staged_inventory := PlayerInventory.new()
	var staged_hotbar := PlayerHotbar.new()
	var staged_equipment := PlayerEquipment.new()
	if not staged_inventory.restore_snapshot(loadout.get("inventory", {}), AdventureInventoryRecord.DEFINITIONS, false) \
			or not staged_hotbar.restore_snapshot(loadout.get("hotbar", {}), staged_inventory, false) \
			or not staged_equipment.restore_snapshot(loadout.get("equipment", {}), false):
		return false
	_restoring_remote = true
	inventory.restore_snapshot(staged_inventory.snapshot(), AdventureInventoryRecord.DEFINITIONS, false)
	hotbar.restore_snapshot(staged_hotbar.snapshot(), inventory, false)
	equipment.restore_snapshot(staged_equipment.snapshot(), false)
	_remote_snapshot = snapshot.duplicate(true)
	_refresh_pickups()
	inventory.changed.emit()
	hotbar.changed.emit()
	equipment.changed.emit()
	_refresh_loot_hud()
	_restoring_remote = false
	return true


func _on_remote_state(packet: Dictionary) -> void:
	var state: Variant = packet.get("state", {})
	if state is Dictionary and state.get("inventory") is Dictionary:
		_apply_remote_snapshot(state.inventory)


func _on_remote_result(request_id: int, result: Dictionary) -> void:
	if not _remote:
		return
	var pending: Dictionary = _remote_pending.get(request_id, {})
	_remote_pending.erase(request_id)
	var snapshot: Variant = result.get("snapshot", {})
	if snapshot is Dictionary:
		_apply_remote_snapshot(snapshot)
	var accepted := int(result.get("accepted", 0))
	if accepted > 0 and pending.has("item_id"):
		inventory.item_accepted.emit(StringName(pending.item_id), accepted)
		item_picked_up.emit(StringName(pending.item_id), accepted)
	elif pending.has("item_id"):
		pickup_rejected.emit("Pickup is unavailable")


func _send_remote(intent: Dictionary, item_id: StringName = &"") -> bool:
	if not _remote or not is_instance_valid(_remote_lan):
		return false
	var request_id := int(_remote_lan.call("next_inventory_request_id"))
	if not bool(_remote_lan.call("send_inventory_intent", request_id, intent)):
		return false
	_remote_pending[request_id] = {"sent_at": Time.get_ticks_msec()}
	if not item_id.is_empty():
		_remote_pending[request_id]["item_id"] = String(item_id)
	return true


func _on_remote_shortcut(_operation: StringName, _slot: int, _item_id: StringName) -> void:
	_on_remote_loadout_changed()


func _on_remote_selection(_slot: int) -> void:
	_on_remote_loadout_changed()


func _on_remote_loadout_changed() -> void:
	if _restoring_remote or not _remote:
		return
	if not _send_remote({"operation": "loadout", "hotbar": hotbar.snapshot(), "equipment": equipment.snapshot()}):
		_apply_remote_snapshot(_remote_snapshot)


## Called only by the host's authenticated LAN bridge.
func admit_remote_chibi(actor_id: String, chibi_id: String) -> bool:
	if adventure_record == null or not WorldFormat.is_canonical_uuid(chibi_id):
		return false
	return adventure_record.bind_remote_identity(actor_id, chibi_id, _chibi_id) \
		and adventure_record.apply_catch_up(chibi_id)


func remote_inventory_snapshot(chibi_id: String) -> Dictionary:
	if adventure_record == null:
		return {}
	var pickups: Dictionary = {}
	for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
		var item := node as PickupItem
		if not is_instance_valid(item) or not get_parent().is_ancestor_of(item) or item.placement_id.is_empty():
			continue
		pickups[item.placement_id] = {
			"remaining": adventure_record.pickup_remaining(_destination, item.placement_id,
				item.item_definition, item.initial_count(), item.regrow_minutes),
			"token": adventure_record.pickup_token(_destination, item.placement_id),
		}
	return {"adventure_id": _adventure_id, "chibi_id": chibi_id,
		"loadout": adventure_record.private_snapshot(chibi_id), "pickups": pickups,
		"loot_mode": String(adventure_record.loot_mode()), "revision": adventure_record.revision()}


## All definitions and positions are resolved on the host. Client supplied
## counts and tokens are checked against the current source.
func handle_remote_inventory_intent(chibi_id: String, pose: Transform3D, intent: Dictionary) -> int:
	if adventure_record == null or chibi_id.is_empty() or not pose.is_finite():
		return 0
	match str(intent.get("operation", "")):
		"claim":
			var placement := str(intent.get("placement", ""))
			for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
				var item := node as PickupItem
				if not is_instance_valid(item) or not get_parent().is_ancestor_of(item) \
						or item.placement_id != placement or placement.is_empty():
					continue
				if not item.is_reachable_from(pose.origin + Vector3.UP * 0.68):
					return 0
				if str(intent.get("token", "")) != adventure_record.pickup_token(_destination, placement):
					return 0
				var accepted := adventure_record.claim_for_player(chibi_id, _destination, placement,
					item.item_definition, item.initial_count(), int(intent.get("observed", 0)),
					int(intent.get("requested", 0)), item.regrow_minutes)
				_refresh_host_pickups()
				return accepted
		"loadout":
			if intent.get("hotbar") is Dictionary and intent.get("equipment") is Dictionary:
				return int(adventure_record.update_private_loadout(chibi_id, intent.hotbar, intent.equipment))
	return 0


func _refresh_pickups() -> bool:
	var balances: Dictionary = _remote_snapshot.get("pickups", {})
	var changed := false
	for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
		var item := node as PickupItem
		if not is_instance_valid(item) or not get_parent().is_ancestor_of(item) or item.placement_id.is_empty():
			continue
		var balance: Dictionary = balances.get(item.placement_id, {})
		var count := int(balance.get("remaining", 0))
		if item.quantity != count:
			changed = true
		item.set_remote_balance(count)
	return changed


func _refresh_host_pickups() -> void:
	if adventure_record == null:
		return
	var changed := false
	for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
		var item := node as PickupItem
		if not is_instance_valid(item) or not get_parent().is_ancestor_of(item) or item.placement_id.is_empty():
			continue
		var count := adventure_record.pickup_remaining(_destination, item.placement_id,
			item.item_definition, item.initial_count(), item.regrow_minutes)
		if count != item.quantity:
			item.set_remote_balance(count)
			changed = true
	if changed:
		var lan := get_node_or_null("/root/ColonyLan")
		if lan != null and bool(lan.call("is_host")):
			lan.call("broadcast_region_snapshot")


func bind_loot_hud(hud: Node) -> void:
	_loot_hud = hud
	if hud != null and hud.has_signal("loot_mode_requested"):
		hud.connect("loot_mode_requested", _on_loot_mode_requested)
	_refresh_loot_hud()


func _on_loot_mode_requested(mode: StringName) -> void:
	if adventure_record != null and adventure_record.set_loot_mode(mode):
		var lan := get_node_or_null("/root/ColonyLan")
		if lan != null and bool(lan.call("is_host")):
			lan.call("broadcast_region_snapshot")
	_refresh_loot_hud()


func _refresh_loot_hud() -> void:
	if not is_instance_valid(_loot_hud) or not _loot_hud.has_method("set_loot_mode"):
		return
	var mode := StringName(str(_remote_snapshot.get("loot_mode", "shared"))) if _remote else (
		adventure_record.loot_mode() if adventure_record != null else &"shared")
	_loot_hud.call("set_loot_mode", mode, not _remote and adventure_record != null)
