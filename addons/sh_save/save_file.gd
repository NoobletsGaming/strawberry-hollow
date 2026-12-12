class_name SaveFile
extends RefCounted

## Keeps one JSON object on disk without ever leaving the player with nothing.
## A new file is written beside the old one, read back and checked, then
## swapped in, and the previous good file is kept as a backup. A file that
## fails the check is set aside under a new name and never written over, and
## never copied over a good backup.
##
## `check` is a Callable taking the parsed Dictionary and returning a String:
## empty when the data can be used, otherwise why not. `SaveScope` passes one
## that migrates and checks a participant's record; most code never calls this
## class directly.

enum Result { NOTHING, SAVE, BACKUP, UNREADABLE }

const BACKUP := ".bak"
const TEMPORARY := ".tmp"
const DAMAGED := ".damaged"


## Returns [Result, data]. data is the Dictionary that passed the check, or
## null. Nothing on disk changes.
static func read(path: String, check: Callable) -> Array:
	var data: Variant = parse(path)
	if data != null and check.call(data) == "":
		return [Result.SAVE, data]
	data = parse(path + BACKUP)
	if data != null and check.call(data) == "":
		return [Result.BACKUP, data]
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + BACKUP):
		return [Result.UNREADABLE, null]
	return [Result.NOTHING, null]


## Turn data into the text `write_text` stores, at full precision. Godot reads
## about one float64 in ten back from that text one unit off in the last
## place, and integers above 2^53 do not survive any JSON number; a record
## that must come back bit for bit stores such values as strings (see
## `SimSave.exact` in sh_sim for one way).
static func encode(data: Dictionary, indent := "\t") -> String:
	return JSON.stringify(data, indent, true, true)


## Encode and write. False if it could not be written; the previous save is
## untouched.
static func write(path: String, data: Dictionary, check: Callable, indent := "\t") -> bool:
	return write_text(path, encode(data, indent), check)


## Write already-encoded text, as `write`.
static func write_text(path: String, text: String, check: Callable) -> bool:
	if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK:
		return false
	var file := FileAccess.open(path + TEMPORARY, FileAccess.WRITE)
	if file == null:
		return false
	var written := file.store_string(text)
	file.close()
	var written_back: Variant = parse(path + TEMPORARY)
	if not written or written_back == null or check.call(written_back) != "":
		DirAccess.remove_absolute(path + TEMPORARY)
		return false
	if FileAccess.file_exists(path):
		var current: Variant = parse(path)
		if current == null or check.call(current) != "":
			if not set_aside(path):
				return false
		else:
			var backup := path + BACKUP
			var old_backup: Variant = parse(backup)
			if FileAccess.file_exists(backup) and (old_backup == null or check.call(old_backup) != "") \
					and not set_aside(backup):
				return false
			if DirAccess.copy_absolute(path, backup) != OK:
				return false
	return DirAccess.rename_absolute(path + TEMPORARY, path) == OK


## Move a file out of the way under a name no earlier one has taken:
## `<path>.damaged`, then `<path>.damaged-2`, and so on.
static func set_aside(path: String) -> bool:
	var aside := path + DAMAGED
	var number := 1
	while FileAccess.file_exists(aside):
		number += 1
		aside = "%s%s-%d" % [path, DAMAGED, number]
	return DirAccess.rename_absolute(path, aside) == OK


## The file's JSON object, or null if it is missing, garbled or not an object.
static func parse(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK or not json.data is Dictionary:
		return null
	return json.data
