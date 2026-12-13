class_name WorldAuthoringPlaytest
extends RefCounted

## Owns a disposable, in-memory authoring workspace for playtest. The caller
## supplies a fully validated frozen starting snapshot and a factory that
## builds a fresh WorldAuthoringEdits instance from a defensive copy.
##
## This object has no revision store and exposes no save path. Reset replaces
## the current edits workspace with one rebuilt from the original snapshot.

signal reset_completed(workspace: WorldAuthoringEdits)

var workspace: WorldAuthoringEdits
var _starting_snapshot: Dictionary = {}
var _workspace_factory: Callable
var _closed := false


## Create a disposable workspace from a snapshot already validated by the
## shared world loader. Returns null if the factory cannot create its workspace.
static func from_validated_snapshot(starting_snapshot: Dictionary,
			workspace_factory: Callable) -> WorldAuthoringPlaytest:
	if not workspace_factory.is_valid():
		return null
	var playtest := WorldAuthoringPlaytest.new()
	playtest._starting_snapshot = starting_snapshot.duplicate(true)
	playtest._workspace_factory = workspace_factory
	playtest.workspace = playtest._make_workspace()
	if playtest.workspace == null:
		playtest.close()
		return null
	return playtest


## The immutable playtest start state as a detached copy.
func starting_snapshot() -> Dictionary:
	return _starting_snapshot.duplicate(true)


## Discard current playtest edits and recreate the workspace from the same
## validated start state. The new workspace is prepared before the old one is
## closed, so a factory failure leaves the current playtest available.
func reset() -> bool:
	if _closed:
		return false
	var replacement := _make_workspace()
	if replacement == null or replacement == workspace:
		return false
	var old_workspace := workspace
	workspace = replacement
	if old_workspace != null:
		old_workspace.close()
	reset_completed.emit(workspace)
	return true


## Closing discards the current in-memory workspace and releases the factory.
## It never saves or touches player, app, world, curated or local revision data.
func close() -> void:
	if _closed:
		return
	_closed = true
	if workspace != null:
		workspace.close()
	workspace = null
	_starting_snapshot.clear()
	_workspace_factory = Callable()


func _make_workspace() -> WorldAuthoringEdits:
	if _closed or not _workspace_factory.is_valid():
		return null
	var candidate: Variant = _workspace_factory.call(_starting_snapshot.duplicate(true))
	return candidate as WorldAuthoringEdits
