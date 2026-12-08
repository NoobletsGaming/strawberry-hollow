class_name BuildSave
extends RefCounted

## Keeps a layout on disk without ever leaving the player with nothing: a new
## file is written beside the old one and swapped in, and the previous good file
## is kept as a backup. A file the layout cannot load, whether it is garbled or
## merely unknown to this version, is set aside and never written over.

enum Loaded { NOTHING, SAVE, BACKUP, UNREADABLE }

const BACKUP := ".bak"
const TEMPORARY := ".tmp"
const DAMAGED := ".damaged"


## Load into `layout`. NOTHING means there is no save yet.
static func read(path: String, layout: BuildLayout) -> Loaded:
	if layout.load_data(_parse(path)):
		return Loaded.SAVE
	if layout.load_data(_parse(path + BACKUP)):
		return Loaded.BACKUP
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + BACKUP):
		return Loaded.UNREADABLE
	return Loaded.NOTHING


## False if the arrangement could not be written; the previous save is untouched.
static func write(path: String, layout: BuildLayout) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path + TEMPORARY, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(JSON.stringify(layout.to_data(), "\t"))
	file.close()
	if not written or _parse(path + TEMPORARY) == null:
		return false
	if FileAccess.file_exists(path):
		if not layout.accepts(_parse(path)):
			if not _set_aside(path):
				return false
		else:
			var backup := path + BACKUP
			if FileAccess.file_exists(backup) and not layout.accepts(_parse(backup)) \
					and not _set_aside(backup):
				return false
			if DirAccess.copy_absolute(path, backup) != OK:
				return false
	return DirAccess.rename_absolute(path + TEMPORARY, path) == OK


## Move a file out of the way under a name no earlier one has taken.
static func _set_aside(path: String) -> bool:
	var aside := path + DAMAGED
	var number := 1
	while FileAccess.file_exists(aside):
		number += 1
		aside = "%s%s-%d" % [path, DAMAGED, number]
	return DirAccess.rename_absolute(path, aside) == OK


static func _parse(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	return json.data
