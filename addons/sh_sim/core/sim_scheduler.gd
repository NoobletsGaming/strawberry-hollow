class_name SimScheduler
extends RefCounted

## Advances a `SimWorld` in whole fixed ticks and runs its rules in a fixed
## order. Each tick: apply queued commands, then run every system that is due,
## phase by phase. Within a phase, systems run in the order they were added.
## No system calls another.
##
## It never reads the world clock itself. The owner passes the clock's
## `world_minutes` to `advance_to`, which runs every tick that has fallen due,
## so frame rate never changes the result.

## The order of the system catalogue.
enum Phase { ENVIRONMENT, PLANTS, POLLINATION, NEEDS, TASKS, DECISIONS, TRAVEL }

var world: SimWorld
var _systems: Array[SimSystem] = []


func _init(sim_world: SimWorld) -> void:
	world = sim_world


## Add a rule. Returns false if it is already added or asks for a bad rate.
func add_system(system: SimSystem) -> bool:
	if _systems.has(system) or system.every_ticks() < 1:
		return false
	var at := _systems.size()
	while at > 0 and _systems[at - 1].phase() > system.phase():
		at -= 1
	_systems.insert(at, system)
	return true


## The rules in the order they run.
func systems() -> Array[SimSystem]:
	return _systems.duplicate()


## Run one tick.
func step() -> void:
	world.tick += 1
	world.apply_commands()
	for system in _systems:
		var every := system.every_ticks()
		if world.tick % every != 0:
			continue
		var ids := world.query(system.needs())
		system.step(world, every * SimWorld.TICK_MINUTES, ids)
		world.mark_updated(ids)


## Run every tick due by `clock_minutes` on the world clock. Returns how many
## ran. Time before the world's start, or already run, does nothing. A
## non-negative `max_ticks` stops after that many; the rest stay due and run
## on a later call, so one large jump in time is spread over several frames.
func advance_to(clock_minutes: float, max_ticks := -1) -> int:
	var due := floori((clock_minutes - world.start_minute) / SimWorld.TICK_MINUTES)
	var ran := 0
	while world.tick < due and (max_ticks < 0 or ran < max_ticks):
		step()
		ran += 1
	return ran
