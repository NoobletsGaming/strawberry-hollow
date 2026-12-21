class_name LivingWorld
extends RefCounted

## Chibi's composition of a loaded world: which `sh_sim` services each level
## gets, and the bridges to the game's own clock and save moments. A level's
## root script calls `open()` once, at the start of its `_ready()`, keeps the
## session in a public `world_session` property and hands it down to what
## needs it.
##
## This is the one place that reaches the game's autoloads for the session.
## They are looked up from the level's tree, not by global name, so level
## scripts still compile where autoload names are not registered yet.
##
## Every session gets a `WorldSaveService`: the world's `sh_save` scope, fed
## by the `SaveHub` moments, and a `WorldEventsService`: the world's event bus.
## Later services join here, not in the levels, such as the view binder (#10).
## A simulated level's world is the world record `sim` (`SimRecord`): it
## loads and catches up inside `open()`, before the level spawns anything.

const PickupItem := preload("res://features/items/scripts/pickup_item.gd")


## Create, attach and start the level's session. `simulated` adds the living
## world simulation, driven by `WorldClock`; levels without the world clock
## pass false. The simulation gets the shared plant rules (`PlantRules`).
## The level registers its own records (a room) in
## `WorldSaveService.of(session).scope` after this returns.
## `runner` is tracked as the `runner` interest source.
static func open(level: Node, world_id: StringName, runner: Node3D = null,
		simulated := true, additional_services: Array[WorldService] = [],
		role: WorldSession.Role = WorldSession.Role.LOCAL) -> WorldSession:
	var root := level.get_tree().root
	var session := WorldSession.new()
	session.name = "WorldSession"
	session.world_id = world_id
	session.role = role
	# First, so it closes last: every other service can announce until then.
	session.add_service(WorldEventsService.new())
	var sim: SimService = null
	if simulated:
		session.time = WorldClockTime.new(root.get_node_or_null(^"WorldClock") as WorldClockTime.WorldClockScript)
		sim = SimService.new(String(world_id).hash())
		session.add_service(sim)
		var catalog := PlantCatalog.default()
		PlantRules.install(sim.scheduler, catalog)
		sim.add_keep_check(PlantRules.keep_check(catalog))
	for service: WorldService in additional_services:
		if service != null:
			session.add_service(service)
	# Added last so it closes first, while the services whose records it
	# writes still hold them.
	var identity := root.get_node_or_null(^"AdventureIdentity")
	var adventure_id := ""
	if identity != null:
		identity.set_practice(world_id == &"rooftop_gym")
		if world_id != &"rooftop_gym":
			adventure_id = String(identity.adventure_id())
	var clock := root.get_node_or_null(^"WorldClock")
	var missing_identity := world_id != &"rooftop_gym" and adventure_id.is_empty() and identity != null
	if clock != null and clock.has_method("bind_adventure"):
		clock.bind_adventure(adventure_id, role == WorldSession.Role.GUEST or missing_identity)
	# An unavailable identity must never fall back to the old level-only save.
	var saves := WorldSaveService.new(root.get_node_or_null(^"SaveHub") as WorldSaveService.SaveHubScript,
		"unavailable" if missing_identity else adventure_id)
	if missing_identity:
		saves.set_writes_enabled(false)
	session.add_service(saves)
	if sim != null:
		# Loads the saved world and catches it up now, before the level spawns.
		saves.scope.register(SimRecord.new(sim))
	if runner != null:
		session.interest.track(&"runner", runner)
	level.add_child(session)
	session.start()
	_bind_pickups(level, session)
	return session


## Hand the session to the level's world pickups so they can announce what is
## picked up. They are the level's own children and are ready by now. A
## pickup spawned later is bound by whatever spawns it.
static func _bind_pickups(level: Node, session: WorldSession) -> void:
	for node in level.get_tree().get_nodes_in_group(PickupItem.GROUP):
		if level.is_ancestor_of(node) and node is PickupItem:
			(node as PickupItem).bind_world_session(session)
