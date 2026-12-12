class_name SaveLoad
extends RefCounted

## What a participant receives in `_load_data`: how the load went, and the
## quarantine. An entry the participant cannot use (an unknown definition, a
## retired item) goes to `set_aside`; the scope keeps it in the record,
## verbatim, and writes it back on every save, so nothing is lost. A later
## build that understands it again finds it in `previously_set_aside()`.

enum Result {
	## No save yet: start fresh.
	FRESH,
	## The save loaded.
	SAVE,
	## The save was unusable; the backup before it loaded.
	BACKUP,
	## Neither file could be used. Both stay on disk until the next write sets
	## them aside. Start fresh.
	UNREADABLE,
	## The scope has no authority and the participant is host-only (a LAN
	## guest). Nothing was read and nothing will be written.
	NO_AUTHORITY,
}

var result: Result = Result.FRESH
## The file this participant reads and writes.
var path := ""

var _previous: Array = []
var _set_aside: Array = []


func _init(load_result: Result = Result.FRESH, file_path := "", previous: Array = []) -> void:
	result = load_result
	path = file_path
	_previous = previous


## Whether a saved record was loaded (from the save or its backup).
func has_data() -> bool:
	return result == Result.SAVE or result == Result.BACKUP


## Keep `entry` (plain data) in the record without loading it. `why` is for
## people reading the file.
func set_aside(entry: Variant, why: String) -> void:
	_set_aside.append({"entry": entry, "why": why})


## Copies of the entries earlier loads set aside. Take back the ones this
## build understands; set the rest aside again, or they are dropped.
func previously_set_aside() -> Array:
	var entries := []
	for kept: Variant in _previous:
		if kept is Dictionary and (kept as Dictionary).has("entry"):
			entries.append(kept["entry"])
	return entries.duplicate(true)


## Everything set aside during this load, as stored in the record.
func set_aside_entries() -> Array:
	return _set_aside.duplicate(true)
