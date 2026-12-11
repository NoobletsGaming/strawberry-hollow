class_name SimChanges
extends RefCounted

## What changed in a world between two revisions, for whoever draws it. Read it
## as arrays; there is no signal per change. `SimWorld.take_changes` hands one
## out and starts the next.
##
## An entity spawned and despawned again inside the same set appears in
## neither list. A spawned entity is not also listed as changed. A view that
## finds `from_revision` is not the revision it last applied has missed a set
## and should read the world afresh instead of guessing.

var from_revision := 0
var to_revision := 0
## New entities, in the order they appeared.
var spawned := PackedInt64Array()
## Entities that existed before this set and are gone now, in the order they went.
var despawned := PackedInt64Array()
## Entities that existed before and still do whose components were added,
## removed or set, in the order they first changed.
var changed := PackedInt64Array()
## Commands that passed `submit` but were refused when their tick came:
## each `{command: String, actor: String, reason: String}`.
var refused: Array[Dictionary] = []

# Collected while the set is open; ordered because Dictionary keeps insertion order.
var _spawned: Dictionary[int, bool] = {}
var _despawned: Dictionary[int, bool] = {}
var _parts: Dictionary[int, Dictionary] = {}


func is_empty() -> bool:
	return _spawned.is_empty() and _despawned.is_empty() and _parts.is_empty() and refused.is_empty() \
			and spawned.is_empty() and despawned.is_empty() and changed.is_empty()


## The components of a changed entity that were added, removed or set, sorted.
func components_changed(id: int) -> Array[StringName]:
	var names: Array[StringName] = []
	names.assign(_parts.get(id, {}).keys())
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return names


func _note_spawned(id: int) -> void:
	_spawned[id] = true


func _note_despawned(id: int) -> void:
	if not _spawned.erase(id):
		_despawned[id] = true
	_parts.erase(id)


func _note_component(id: int, component: StringName) -> void:
	if _spawned.has(id):
		return
	var parts: Variant = _parts.get(id)
	if parts == null:
		_parts[id] = {component: true}
	else:
		parts[component] = true


func _note_refused(command: SimCommand, reason: String) -> void:
	refused.append({"command": command.describe(), "actor": command.actor, "reason": reason})


func _close(from: int, to: int) -> void:
	from_revision = from
	to_revision = to
	spawned = PackedInt64Array(_spawned.keys())
	despawned = PackedInt64Array(_despawned.keys())
	changed = PackedInt64Array(_parts.keys())
