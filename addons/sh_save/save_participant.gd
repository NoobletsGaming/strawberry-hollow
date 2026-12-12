class_name SaveParticipant
extends RefCounted

## One record that saves: a feature's settings, a clock, a room, a world's
## simulation. Extend it, set `key` and `version` in `_init`, and override the
## callbacks below. Register it with a `SaveScope`; the scope reads, migrates,
## checks and writes the file. A participant never touches a file itself.
##
##     class ClockSave extends SaveParticipant:
##         func _init() -> void:
##             key = &"world_clock"
##         func _save_data() -> Dictionary:
##             return {"minutes": minutes}
##         func _load_data(data: Variant, loaded: SaveLoad) -> void:
##             minutes = float(data.minutes) if loaded.has_data() else 0.0
##
## See the addon's README for the whole API.

## The record's stable name, and its file name in the scope (`<key>.json`).
## Never rename one that has shipped: saves refer to it.
var key: StringName = &""
## The record's schema version this build writes, from 1. Older versions are
## brought up to it by `_migrations()`.
var version := 1
## Skip this record in a scope without authority (a LAN guest's world): it is
## neither read nor written there.
var host_only := false
## Use this file instead of `<scope dir>/<key>.json`. For tests and isolated
## runs; empty in play.
var path_override := ""
## Write the file without indentation, for large records.
var compact := false
## How the last load went (set by the scope before `_load_data` returns).
var load_result: SaveLoad.Result = SaveLoad.Result.FRESH

var _scope: SaveScope
var _set_aside: Array = []
## The text last loaded or written, so an unchanged record is not rewritten.
var _last_text := ""


# --- Callbacks ------------------------------------------------------------------

## Provide: the record as plain data (Dictionary, Array, String, float, int,
## bool). Called at each save moment and by `SaveScope.write`.
func _save_data() -> Dictionary:
	return {}


## Receive: called once, by `SaveScope.register`. `data` is the record at the
## current `version`, or null for a fresh start (see `loaded.result`). Use
## `loaded.set_aside` for entries this build cannot use.
func _load_data(_data: Variant, _loaded: SaveLoad) -> void:
	pass


## Load-check: empty if this build can load `data`, otherwise why not. Runs on
## every file read and on every freshly written file before it replaces the
## old one, after migration.
func _check(_data: Dictionary) -> String:
	return ""


## Versions: entry i turns version i+1 data into version i+2. Each takes a
## Dictionary and returns the migrated Dictionary, or null to refuse the file.
func _migrations() -> Array[Callable]:
	return []


## Return false to skip writing at this moment (a clock showing a LAN host's
## time). The file is left as it is.
func _should_write() -> bool:
	return true


## Told after each write the scope attempts: false means the previous file is
## still the one on disk.
func _written(_ok: bool) -> void:
	pass


# --- Helpers --------------------------------------------------------------------

## The scope it is registered with, or null.
func scope() -> SaveScope:
	return _scope


## Write at the end of this frame (`SaveScope.request`). Does nothing when not
## registered.
func request_save() -> void:
	if _scope != null:
		_scope.request(self)


## Write now (`SaveScope.write`). False when not registered or the write failed.
func save_now() -> bool:
	return _scope.write(self) if _scope != null else false
