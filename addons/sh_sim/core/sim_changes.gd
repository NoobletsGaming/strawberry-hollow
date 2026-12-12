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
## removed or set: those changed one value at a time in the order they first
## changed, then those changed only by batch column writes in ID order.
var changed := PackedInt64Array()
## Commands that passed `submit` but were refused when their tick came:
## each `{command: String, actor: String, reason: String}`.
var refused: Array[Dictionary] = []

# Collected while the set is open; ordered because Dictionary keeps insertion order.
var _spawned: Dictionary[int, bool] = {}
var _despawned: Dictionary[int, bool] = {}
var _parts: Dictionary[int, Dictionary] = {}
## Batch column writes: component -> list of ascending ID arrays. Merged once,
## when the set is closed, so a write over thousands of plants costs no
## per-entity bookkeeping here.
var _bulk: Dictionary[StringName, Array] = {}
## Every entity despawned in this set, including ones spawned in it.
var _gone: Dictionary[int, bool] = {}


func is_empty() -> bool:
	return _spawned.is_empty() and _despawned.is_empty() and _parts.is_empty() and _bulk.is_empty() \
			and refused.is_empty() and spawned.is_empty() and despawned.is_empty() and changed.is_empty()


## The components of a changed entity that were added, removed or set, sorted.
func components_changed(id: int) -> Array[StringName]:
	var names: Array[StringName] = []
	names.assign(_parts.get(id, {}).keys())
	if not _spawned.has(id) and not _gone.has(id):
		for component: StringName in _bulk:
			if not names.has(component) and _lists_have(_bulk[component], id):
				names.append(component)
	names.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return names


func _note_spawned(id: int) -> void:
	_spawned[id] = true


func _note_despawned(id: int) -> void:
	_gone[id] = true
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


## `ids`, ascending, had `component` set by one batch write.
func _note_many(ids: PackedInt64Array, component: StringName) -> void:
	if ids.is_empty():
		return
	var lists: Array = _bulk.get(component, [])
	if lists.is_empty():
		_bulk[component] = lists
	elif lists.back() == ids:
		return
	lists.append(ids)


func _note_refused(command: SimCommand, reason: String) -> void:
	refused.append({"command": command.describe(), "actor": command.actor, "reason": reason})


func _close(from: int, to: int) -> void:
	from_revision = from
	to_revision = to
	spawned = PackedInt64Array(_spawned.keys())
	despawned = PackedInt64Array(_despawned.keys())
	changed = PackedInt64Array(_parts.keys())
	changed.append_array(_bulk_ids())


## The IDs batch writes touched that are not already listed elsewhere,
## ascending. The usual case is one array (every plant) seen several times.
func _bulk_ids() -> PackedInt64Array:
	var distinct: Array[PackedInt64Array] = []
	for component: StringName in _bulk:
		for ids: PackedInt64Array in _bulk[component]:
			if not distinct.has(ids):
				distinct.append(ids)
	if distinct.is_empty():
		return PackedInt64Array()
	var merged: PackedInt64Array = distinct[0].duplicate()
	if distinct.size() > 1:
		for i in range(1, distinct.size()):
			merged.append_array(distinct[i])
		merged.sort()
		var unique := PackedInt64Array()
		var previous := 0
		for i in merged.size():
			if i == 0 or merged[i] != previous:
				unique.append(merged[i])
			previous = merged[i]
		merged = unique
	# The few entities listed some other way come out by binary search.
	for listed: Dictionary in [_parts, _spawned, _gone]:
		for id: int in listed:
			var at := merged.bsearch(id)
			if at < merged.size() and merged[at] == id:
				merged.remove_at(at)
	return merged


static func _lists_have(lists: Array, id: int) -> bool:
	for ids: PackedInt64Array in lists:
		var at := ids.bsearch(id)
		if at < ids.size() and ids[at] == id:
			return true
	return false
