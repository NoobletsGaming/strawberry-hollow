class_name WorldService
extends RefCounted

## One shared runtime service of a loaded world: the simulation, its save, the
## event bus, the view binder. The `WorldSession` owns it, calls the hooks
## below in a fixed order and drops it when the level unloads. Override only
## the hooks you need.
##
## Give each service a static typed lookup so others find it without strings
## or `has_method`:
##
##     static func of(world_session: WorldSession) -> MyService:
##         return world_session.get_service(MyService) as MyService if world_session else null
##
## Lifecycle, in order:
## - `_attach`: added to the session, before it starts. Create what you own.
## - `_start`: the session is starting; every service is attached, so this is
##   where one service may look another up (a save loading into the sim).
## - `_physics_step`: every physics frame while the session runs.
## - `_save`: a save point; write what you own. At most once per frame.
## - `_close`: the session is closing, in reverse order of attaching. Release
##   everything; the session is freed straight after.

## The session this service belongs to, from `_attach` until `_close`.
var session: WorldSession


func _attach(_world_session: WorldSession) -> void:
	pass


func _start() -> void:
	pass


func _physics_step(_delta: float) -> void:
	pass


func _save(_reason: StringName) -> void:
	pass


func _close() -> void:
	pass
