class_name JsonSaveFile
extends RefCounted

## Keeps one JSON object on disk without ever leaving the player with nothing.
## A new file is written beside the old one, read back, then swapped in, and
## the previous good file is kept as a backup. A file the caller cannot accept
## is set aside under a new name and never written over.
##
## `accepts` is a Callable taking the parsed Dictionary and returning bool.

enum Loaded { NOTHING, SAVE, BACKUP, UNREADABLE }

const BACKUP := ".bak"
const TEMPORARY := ".tmp"
const DAMAGED := ".damaged"


## Returns [Loaded, data]. data is the accepted Dictionary, or null.
static func read(path: String, accepts: Callable) -> Array:
	var data: Variant = _parse(path)
	if data != null and accepts.call(data):
		return [Loaded.SAVE, data]
	data = _parse(path + BACKUP)
	if data != null and accepts.call(data):
		return [Loaded.BACKUP, data]
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + BACKUP):
		return [Loaded.UNREADABLE, null]
	return [Loaded.NOTHING, null]


## False if the data could not be written; the previous save is untouched.
static func write(path: String, data: Dictionary, accepts: Callable) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path + TEMPORARY, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(JSON.stringify(data, "\t"))
	file.close()
	var check: Variant = _parse(path + TEMPORARY)
	if not written or check == null or not accepts.call(check):
		return false
	if FileAccess.file_exists(path):
		var current: Variant = _parse(path)
		if current == null or not accepts.call(current):
			if not _set_aside(path):
				return false
		else:
			var backup := path + BACKUP
			var old_backup: Variant = _parse(backup)
			if FileAccess.file_exists(backup) and (old_backup == null or not accepts.call(old_backup)) \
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
