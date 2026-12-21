extends "res://tests/sandboxed_test.gd"
## Exercise the authored Gym pickup, its views and the real world save across
## visits. The pickup inventory belongs to the visit; the world sim is durable.

const GYM := preload("res://levels/rooftop_gym/rooftop_parkour_gym.tscn")
const WORLDS := "user://test_chibi_gym_pickup_worlds"
const PICKUP_PATH := "Zone1_FlowAndSlides/StrawberryPickup"

var _failures: Array[String] = []
var _hub: Node


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_hub = root.get_node("SaveHub")
	_hub.worlds_dir = WORLDS
	var clock := root.get_node("WorldClock")
	clock.set("running", false)
	_remove_tree(ProjectSettings.globalize_path(WORLDS))
	var initial_scopes: int = _hub.world_scopes().size()
	var initial_connections := _hub.get_signal_connection_list(&"moment").size()
	var initial_participants := SaveScope.live_participants()

	var gym := GYM.instantiate() as Node3D
	root.add_child(gym)
	await process_frame
	var session := gym.get_node("AdaptiveSession")
	var pickup: ChibiPickupAdapter = session.get("pickup_adapter")
	var item := gym.get_node(PICKUP_PATH)
	var player: ChibiPlayer = gym.get_node("Player")
	var world: WorldSession = gym.get("world_session")
	var events := WorldEventsService.events_of(world)
	var scope := WorldSaveService.of(world).scope
	var sim := SimService.of(world)
	var journal: Control = session.get("_journal")
	var hud: InventoryHotbarHUD = session.get("_hotbar_hud")
	var feedback: PickupFeedback = session.get("_pickup_feedback")
	var record := _sim_record(scope)
	_check(pickup != null and pickup.is_bound() and events != null and record != null,
		"Gym mounts its pickup, event bus and simulation record")
	if pickup == null or events == null or record == null:
		gym.free()
		_finish()
		return

	var announcements: Array = []
	var accepted: Array = []
	var writes: Array = []
	events.item_picked_up.connect(func(actor: StringName, id: StringName, count: int, _at: Vector3) -> void:
		announcements.append([actor, id, count]))
	pickup.item_picked_up.connect(func(id: StringName, count: int) -> void:
		accepted.append([id, count]))
	scope.written.connect(func(participant: SaveParticipant, ok: bool) -> void:
		writes.append([participant.key, ok]))
	_check(sim.world.once(&"pickup_lifecycle_test_marker"), "A world marker is created before pickup")
	_hub.request_moment(&"interval")
	await process_frame
	var path := scope.path_of(record)
	var before := FileAccess.get_file_as_string(path)
	_check(not before.is_empty() and writes.size() == 1, "The initial world save writes the sim record")
	writes.clear()

	# Travel to the authored item and use the same adapter as the Gym input.
	var item_position: Vector3 = item.global_position
	player.travel_to(Transform3D(Basis.IDENTITY, item_position + Vector3(0, 0.1, 0.5)))
	await physics_frame
	_check(pickup.find_nearest_reachable_pickup() == item, "The authored strawberry is reachable")
	_check(pickup.try_pickup_nearest() == 1, "The Gym accepts the strawberry")
	_check(pickup.try_pickup_nearest() == 0, "A second attempt cannot collect it again")
	_check(accepted == [[&"strawberry", 1]] and announcements == [[&"runner", &"strawberry", 1]],
		"Exactly one adapter notification and one world announcement are delivered")
	_check(pickup.inventory.get_quantity(&"strawberry") == 1 and pickup.hotbar.selected_item_id == &"strawberry",
		"The visit inventory and selected shortcut contain the strawberry")
	var hud_slot := hud.get_node("HotbarSlot1") as InventorySlotButton
	_check(hud_slot.get_node("Quantity").text == "×1" and hud_slot.selected,
		"The gameplay shortcut shows the quantity and selection")
	_check(feedback.get("_toast_text") == "+1 Strawberry", "Pickup feedback displays the accepted item")
	journal.call("select_page", 0)
	var gear_slot: InventorySlotButton = journal.get("_inventory_item_buttons")[0]
	var gear_shortcut: InventorySlotButton = journal.get("_hotbar_slot_buttons")[0]
	_check(gear_slot.get_meta("item_id") == &"strawberry" and gear_slot.get_meta("quantity") == 1
		and gear_shortcut.get_node("Quantity").text == "×1", "Gear shows the same inventory and shortcut")
	await process_frame
	_check(writes.is_empty() and FileAccess.get_file_as_string(path) == before,
		"Pickup itself makes no world save write")
	var keys: Array[StringName] = []
	for participant in scope.participants():
		keys.append(participant.key)
	_check(keys.size() == 2 and keys.has(&"sim") and keys.has(&"developer_build"),
		"The world scope contains simulation and arrangement records, no inventory record")
	var old_inventory := pickup.inventory
	var old_hotbar := pickup.hotbar
	gym.queue_free()
	await process_frame
	await process_frame
	_check(events.is_closed() and events.listener_count() == 0, "Unloading closes the old bus and releases listeners")
	_check(_hub.world_scopes().size() == initial_scopes
		and _hub.get_signal_connection_list(&"moment").size() == initial_connections
		and SaveScope.live_participants() == initial_participants, "Unloading releases the world scope and subscriptions")
	_check(old_inventory.item_accepted.get_connections().is_empty(),
		"Unloading releases the pickup feedback subscription")

	# The world record was saved and loaded, while the authored pickup and
	# visit-local inventory are reconstructed on the next mount.
	gym = GYM.instantiate() as Node3D
	root.add_child(gym)
	await process_frame
	session = gym.get_node("AdaptiveSession")
	pickup = session.get("pickup_adapter")
	world = gym.get("world_session")
	events = WorldEventsService.events_of(world)
	scope = WorldSaveService.of(world).scope
	record = _sim_record(scope)
	sim = SimService.of(world)
	_check(record != null and record.load_result == SaveLoad.Result.SAVE
		and sim.world.has_happened(&"pickup_lifecycle_test_marker"), "The actual world save reloads its marker")
	_check(pickup.inventory != old_inventory and pickup.hotbar != old_hotbar
		and pickup.inventory.get_quantity(&"strawberry") == 0 and pickup.hotbar.selected_item_id.is_empty()
		and gym.get_node_or_null(PICKUP_PATH) != null, "A new visit has an empty local inventory and the authored pickup")
	announcements.clear()
	writes.clear()
	scope.written.connect(func(participant: SaveParticipant, ok: bool) -> void:
		writes.append([participant.key, ok]))
	var second_before := FileAccess.get_file_as_string(scope.path_of(record))
	events.item_picked_up.connect(func(actor: StringName, id: StringName, count: int, _at: Vector3) -> void:
		announcements.append([actor, id, count]))
	player = gym.get_node("Player")
	item = gym.get_node(PICKUP_PATH)
	player.travel_to(Transform3D(Basis.IDENTITY, item.global_position + Vector3(0, 0.1, 0.5)))
	await physics_frame
	_check(pickup.try_pickup_nearest() == 1 and announcements == [[&"runner", &"strawberry", 1]],
		"The remounted pickup announces once on the new bus")
	hud = session.get("_hotbar_hud")
	feedback = session.get("_pickup_feedback")
	journal = session.get("_journal")
	journal.call("select_page", 0)
	hud_slot = hud.get_node("HotbarSlot1") as InventorySlotButton
	gear_slot = journal.get("_inventory_item_buttons")[0]
	gear_shortcut = journal.get("_hotbar_slot_buttons")[0]
	_check(hud_slot.get_node("Quantity").text == "×1" and hud_slot.selected
		and feedback.get("_toast_text") == "+1 Strawberry"
		and gear_slot.get_meta("item_id") == &"strawberry" and gear_slot.get_meta("quantity") == 1
		and gear_shortcut.get_node("Quantity").text == "×1", "Remounted HUD and Gear update once more")
	await process_frame
	_check(writes.is_empty() and FileAccess.get_file_as_string(scope.path_of(record)) == second_before,
		"The second pickup makes no world save write")
	gym.queue_free()
	await process_frame
	await process_frame
	_check(_hub.world_scopes().size() == initial_scopes
		and _hub.get_signal_connection_list(&"moment").size() == initial_connections
		and SaveScope.live_participants() == initial_participants, "The second visit also releases its scope and subscriptions")
	# The audio server releases the Gym's wind playbacks on its audio thread
	# after their players leave the tree. Let that thread drain before exit.
	await create_timer(0.3).timeout
	_remove_tree(ProjectSettings.globalize_path(WORLDS))
	_finish()


func _sim_record(scope: SaveScope) -> SimRecord:
	for participant in scope.participants():
		if participant is SimRecord:
			return participant
	return null


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	for failure in _failures:
		printerr("FAIL ", failure)
	print("Gym pickup lifecycle: %d failures" % _failures.size())
	quit(0 if _failures.is_empty() else 1)
