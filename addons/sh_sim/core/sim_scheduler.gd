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


## Catch the world up to `clock_minutes` after time it did not see (the world
## was saved and its clock moved on elsewhere). Runs the same rules in the same
## order. It steps by the smallest `catch_up_stride()` among the rules, so a
## rule that keeps the default makes catch-up exact, tick for tick; the rest of
## the time after the last whole stride runs as normal ticks.
##
## At most `max_ticks` are caught up (negative: no limit). Time beyond that is
## skipped: `start_minute` moves forward, so the world resumes at the clock's
## time as if it had waited. Returns the ticks caught up.
##
## Outcomes the rules note while catching up are dropped: nobody saw that
## time, so nothing is announced for it. Views read the world afresh instead.
func catch_up(clock_minutes: float, max_ticks := -1) -> int:
	var due := floori((clock_minutes - world.start_minute) / SimWorld.TICK_MINUTES)
	var behind := due - world.tick
	if behind <= 0:
		return 0
	if max_ticks >= 0 and behind > max_ticks:
		world.start_minute += (behind - max_ticks) * SimWorld.TICK_MINUTES
		behind = max_ticks
	var recording := world.records_outcomes
	world.records_outcomes = false
	var stride := catch_up_stride()
	if stride <= 1:
		for _i in behind:
			step()
	else:
		for _i in behind / stride:
			_stride_step(stride)
		for _i in behind % stride:
			step()
	world.records_outcomes = recording
	return behind


## The ticks one catch-up step covers: the smallest stride among the rules, if
## every rule's rate divides it; otherwise 1 (exact). With no rules, any.
func catch_up_stride() -> int:
	if _systems.is_empty():
		return 1 << 30
	var stride := 1 << 30
	for system in _systems:
		stride = mini(stride, maxi(1, system.catch_up_stride()))
	for system in _systems:
		if stride % system.every_ticks() != 0:
			return 1
	return stride


## `stride` ticks as one step: commands, then each rule once with the minutes
## of all its runs in that span (stride / every_ticks runs, whatever the start).
func _stride_step(stride: int) -> void:
	world.tick += stride
	world.apply_commands()
	for system in _systems:
		var ids := world.query(system.needs())
		system.step(world, stride * SimWorld.TICK_MINUTES, ids)
		world.mark_updated(ids)
