class_name LivingWorld
extends RefCounted

## Chibi's composition of a loaded world: which `sh_sim` services each level
## gets, and the bridges to the game's own clock and save moments. A level's
## root script calls `open()` once, at the start of its `_ready()`, keeps the
## session in a public `world_session` property and hands it down to what
## needs it.
##
## Later services join here, not in the levels: the event bus (#29), the
## world save (#9 through #102) and the view binder (#10).


## Create, attach and start the level's session. `simulated` adds the living
## world simulation, driven by `WorldClock`; levels without the world clock
## pass false. `runner` is tracked as the `runner` interest source.
static func open(level: Node, world_id: StringName, runner: Node3D = null,
		simulated := true) -> WorldSession:
	var session := WorldSession.new()
	session.name = "WorldSession"
	session.world_id = world_id
	if simulated:
		session.time = WorldClockTime.new()
		session.add_service(SimService.new(String(world_id).hash()))
	session.add_service(SavePointsBridge.new())
	if runner != null:
		session.interest.track(&"runner", runner)
	level.add_child(session)
	session.start()
	return session
