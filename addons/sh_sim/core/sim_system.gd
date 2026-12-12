class_name SimSystem
extends RefCounted

## One rule, run by `SimScheduler` over every entity with the components it
## needs. A system keeps no state of its own: everything it changes lives in the
## world, and it uses the world's generator, never the global one. It never
## calls another system and never asks what kind of thing an entity is.
##
## Start each system file with a short header naming what it reads and writes,
## how often it runs and what it reports.


## The components an entity must have for this rule to step it.
func needs() -> Array[StringName]:
	return []


## Where this rule runs within a tick: a `SimScheduler.Phase`.
func phase() -> int:
	return SimScheduler.Phase.ENVIRONMENT


## How many ticks apart the rule runs: on every tick that is a multiple of
## this, counted from the world's tick 0. It receives that many ticks' minutes.
func every_ticks() -> int:
	return 1


## The most ticks one catch-up step may cover for this rule while matching
## normal ticking (within float rounding). The default, `every_ticks()`, keeps
## catch-up exact. A rule whose result does not depend on step size returns
## more, so a long absence is caught up in few steps. Return a multiple of
## `every_ticks()`.
func catch_up_stride() -> int:
	return every_ticks()


## Advance `ids`, in ascending order, by `elapsed_minutes` of game time.
func step(_world: SimWorld, _elapsed_minutes: float, _ids: PackedInt64Array) -> void:
	pass
