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
## by the `SaveHub` moments, and a `FootprintService`, which turns the steps
## of the level's `FootprintMaker`s into prints on its `FootprintSurface`s. Later services join here, not in the levels: the
## event bus (#29) and the view binder (#10). A simulated level's world is
## the world record `sim` (`SimRecord`): it loads and catches up inside
## `open()`, before the level spawns anything.


## Create, attach and start the level's session. `simulated` adds the living
## world simulation, driven by `WorldClock`; levels without the world clock
## pass false. The simulation gets the shared plant rules (`PlantRules`).
## The level registers its own records (a room) in
## `WorldSaveService.of(session).scope` after this returns.
## `runner` is tracked as the `runner` interest source.
static func open(level: Node, world_id: StringName, runner: Node3D = null,
		simulated := true) -> WorldSession:
	var root := level.get_tree().root
	var session := WorldSession.new()
	session.name = "WorldSession"
	session.world_id = world_id
	var sim: SimService = null
	if simulated:
		session.time = WorldClockTime.new(root.get_node_or_null(^"WorldClock") as WorldClockTime.WorldClockScript)
		sim = SimService.new(String(world_id).hash())
		session.add_service(sim)
		var catalog := PlantCatalog.default()
		PlantRules.install(sim.scheduler, catalog)
		sim.add_keep_check(PlantRules.keep_check(catalog))
	# Joins the level's footprint makers to its footprint surfaces.
	session.add_service(FootprintService.new())
	# Added last so it closes first, while the services whose records it
	# writes still hold them.
	var saves := WorldSaveService.new(root.get_node_or_null(^"SaveHub") as WorldSaveService.SaveHubScript)
	session.add_service(saves)
	if sim != null:
		# Loads the saved world and catches it up now, before the level spawns.
		saves.scope.register(SimRecord.new(sim))
	if runner != null:
		session.interest.track(&"runner", runner)
	level.add_child(session)
	session.start()
	return session
