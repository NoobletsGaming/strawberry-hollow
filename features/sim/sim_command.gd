class_name SimCommand
extends RefCounted

## A request from outside the simulation, such as a player watering a plant.
## Domains extend this. `SimWorld.submit` checks it at once and, if allowed,
## applies it at the start of the next tick after checking it again.
##
## `check` must not change anything. `apply` runs only after `check` passed in
## the same tick, so a refused command never writes part of its change.

## The stable ID of the player who asked, or empty for the world itself.
var actor := ""


## Why the command cannot run now, or an empty string if it can.
func check(_world: SimWorld) -> String:
	return ""


func apply(_world: SimWorld) -> void:
	pass


## A short name for the change list and the inspector.
func describe() -> String:
	var script: Script = get_script()
	return script.resource_path.get_file().get_basename()
