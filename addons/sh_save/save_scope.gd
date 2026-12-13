class_name SaveScope
extends RefCounted

## One folder of records that live and save together: the app's (settings, the
## clock), one world's (a level visit), or one player's. Each registered
## `SaveParticipant` has its own file, `<dir>/<key>.json`, so a damaged record
## never stops another from loading.
##
## - `register` loads a participant straight away.
## - `save(reason)` is a save moment: every participant is written once.
##   Further calls in the same frame do nothing. An unchanged record is not
##   rewritten.
## - `write` writes one participant now; `request` writes it at the end of the
##   frame.
## - `close` saves a last time and releases everyone.
##
## Each file is an envelope around the participant's data:
##
##     {"sh_save": 1, "key": "world_clock", "version": 1, "data": {...}, "set_aside": []}
##
## Writing goes through `SaveFile`: a temporary file is written, read back and
## checked (envelope, migrations and the participant's `_check`), then swapped
## in; a file that fails is set aside, never copied over the backup.

## A participant finished loading.
signal loaded(participant: SaveParticipant, result: SaveLoad.Result)
## A write was attempted; ok false means the previous file is still on disk.
signal written(participant: SaveParticipant, ok: bool)
## The scope closed and released its participants.
signal closed

## The envelope's own format.
const FORMAT := 1
## The environment variable that moves every save under another folder.
const ROOT_ENV := "SH_SAVE_ROOT"

## Where `user://` save folders really go. Empty: the environment variable
## `SH_SAVE_ROOT` decides, and without it they stay in `user://`. Set it in
## code before any scope opens; it applies to scopes created afterwards.
static var root_override := ""

## Participants registered in any scope in this process, for leak tests.
static var _live := 0

## The folder this scope's records live in.
var dir := ""
## Whether this machine may write the records here. When false, host-only
## participants are neither read nor written.
var authority := true

var _participants: Array[SaveParticipant] = []
var _pending: Array[SaveParticipant] = []
var _flush_connected := false
var _last_save_frame := -1
var _closed := false


static func live_participants() -> int:
	return _live


## The save root in use: `root_override`, else `SH_SAVE_ROOT`, else `user://`.
static func root() -> String:
	var chosen := root_override if root_override != "" else OS.get_environment(ROOT_ENV)
	return chosen if chosen.strip_edges() != "" else "user://"


## `path` moved under the save root when it starts with `user://`. Any other
## path, and one already under the root, is returned as it is.
static func resolve(path: String) -> String:
	var base := root()
	if base == "user://" or not path.begins_with("user://"):
		return path
	base = base.trim_suffix("/")
	if path == base or path.begins_with(base + "/"):
		return path
	return base.path_join(path.trim_prefix("user://"))


## `folder` is resolved against the save root (see `resolve`).
func _init(folder: String, has_authority := true) -> void:
	dir = resolve(folder)
	authority = has_authority


func is_closed() -> bool:
	return _closed


func participants() -> Array[SaveParticipant]:
	return _participants.duplicate()


func has(key: StringName) -> bool:
	for participant in _participants:
		if participant.key == key:
			return true
	return false


## The file a participant reads and writes in this scope.
func path_of(participant: SaveParticipant) -> String:
	if participant.path_override != "":
		return resolve(participant.path_override)
	return dir.path_join(String(participant.key) + ".json")


# --- Registering ----------------------------------------------------------------

## Add a participant and load it straight away. False, adding nothing, if the
## scope is closed, the participant has no key, is already registered
## somewhere, or another participant here already uses its file.
func register(participant: SaveParticipant) -> bool:
	if _closed or participant == null or participant._scope != null or participant.key == &"":
		return false
	var path := path_of(participant)
	for other in _participants:
		if path_of(other) == path:
			return false
	_participants.append(participant)
	participant._scope = self
	_live += 1
	_load(participant)
	return true


## Remove a participant, writing it a last time first unless `write_last` is
## false. False if it is not registered here.
func unregister(participant: SaveParticipant, write_last := true) -> bool:
	if not _participants.has(participant):
		return false
	if write_last:
		write(participant)
	_release(participant)
	_participants.erase(participant)
	return true


## Read one participant's file again and hand it the data, as `register` did.
## For a record that was shown from elsewhere for a while (a clock following a
## LAN host).
func reload(participant: SaveParticipant) -> SaveLoad.Result:
	if not _participants.has(participant):
		return SaveLoad.Result.FRESH
	return _load(participant)


# --- Writing --------------------------------------------------------------------

## A save moment: write every participant once. Returns false, writing
## nothing, if the scope is closed or already saved this frame.
func save(_reason: StringName = &"") -> bool:
	if _closed:
		return false
	var frame := Engine.get_process_frames()
	if frame == _last_save_frame:
		return false
	_last_save_frame = frame
	_pending.clear()
	for participant in _participants.duplicate():
		write(participant)
	return true


## Write one participant now. True when the file holds the record afterwards
## (written, or unchanged since the last load or write). False when the write
## failed, the participant skipped this moment, or it may not write here.
func write(participant: SaveParticipant) -> bool:
	if _closed or not _participants.has(participant):
		return false
	_pending.erase(participant)
	if participant.host_only and not authority:
		return false
	if not participant._should_write():
		return false
	var text := _encode(participant)
	if text == participant._last_text:
		return true
	var ok := SaveFile.write_text(path_of(participant), text, _checker(participant))
	if ok:
		participant._last_text = text
	participant._written(ok)
	written.emit(participant, ok)
	return ok


## Write a participant at the end of this frame. Many requests in one frame
## write once.
func request(participant: SaveParticipant) -> void:
	if _closed or not _participants.has(participant) or _pending.has(participant):
		return
	_pending.append(participant)
	if _flush_connected:
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	_flush_connected = true
	tree.process_frame.connect(_flush, CONNECT_ONE_SHOT)


## Save a last time (unless this frame already saved, in which case only
## pending requests are written), then release every participant. A closed
## scope refuses everything.
func close(reason: StringName = &"close") -> void:
	if _closed:
		return
	if not save(reason):
		for participant in _pending.duplicate():
			write(participant)
	_closed = true
	_pending.clear()
	for participant in _participants:
		_release(participant)
	_participants.clear()
	closed.emit()


# --- Internals ------------------------------------------------------------------

func _flush() -> void:
	_flush_connected = false
	for participant in _pending.duplicate():
		write(participant)


func _release(participant: SaveParticipant) -> void:
	participant._scope = null
	_pending.erase(participant)
	_live -= 1


func _load(participant: SaveParticipant) -> SaveLoad.Result:
	var path := path_of(participant)
	var info: SaveLoad
	if participant.host_only and not authority:
		info = SaveLoad.new(SaveLoad.Result.NO_AUTHORITY, path)
		participant.load_result = info.result
		participant._load_data(null, info)
		participant._set_aside = []
		participant._last_text = ""
		loaded.emit(participant, info.result)
		return info.result
	var read := SaveFile.read(path, _checker(participant))
	var unpacked: Variant = _unpack(participant, read[1]) if read[1] != null else null
	match read[0]:
		SaveFile.Result.SAVE:
			info = SaveLoad.new(SaveLoad.Result.SAVE, path, unpacked.set_aside)
		SaveFile.Result.BACKUP:
			info = SaveLoad.new(SaveLoad.Result.BACKUP, path, unpacked.set_aside)
		SaveFile.Result.UNREADABLE:
			info = SaveLoad.new(SaveLoad.Result.UNREADABLE, path)
		_:
			info = SaveLoad.new(SaveLoad.Result.FRESH, path)
	participant.load_result = info.result
	participant._load_data(unpacked.data if unpacked != null else null, info)
	participant._set_aside = info.set_aside_entries()
	# Nothing is written until the record differs from what is on disk, so
	# looking around leaves the files as they are. After a load the baseline is
	# the file itself, so a record the load changed (migrated, took entries
	# back) is rewritten at the next moment. A fresh or unreadable record
	# starts from its defaults; after a backup load the main file is rewritten.
	match read[0]:
		SaveFile.Result.SAVE:
			participant._last_text = FileAccess.get_file_as_string(path)
		SaveFile.Result.BACKUP:
			participant._last_text = ""
		_:
			participant._last_text = _encode(participant)
	loaded.emit(participant, info.result)
	return info.result


func _encode(participant: SaveParticipant) -> String:
	var envelope := {
		"sh_save": FORMAT,
		"key": String(participant.key),
		"version": participant.version,
		"data": participant._save_data(),
		"set_aside": participant._set_aside,
	}
	return SaveFile.encode(envelope, "" if participant.compact else "\t")


func _checker(participant: SaveParticipant) -> Callable:
	return func(envelope: Dictionary) -> String:
		var unpacked: Variant = _unpack(participant, envelope)
		return unpacked if unpacked is String else ""


## The envelope's data brought up to the participant's version and checked:
## {data, set_aside}, or a String saying why it cannot be used.
func _unpack(participant: SaveParticipant, envelope: Dictionary) -> Variant:
	if not _is_whole_number(envelope.get("sh_save")) or int(envelope["sh_save"]) != FORMAT:
		return "not an sh_save record"
	if str(envelope.get("key", "")) != String(participant.key):
		return "belongs to %s" % str(envelope.get("key", ""))
	if not _is_whole_number(envelope.get("version")):
		return "no version"
	var from := int(envelope["version"])
	if from < 1:
		return "version %d is not valid" % from
	if from > participant.version:
		return "version %d is newer than this build's %d" % [from, participant.version]
	var data: Variant = envelope.get("data")
	if not data is Dictionary:
		return "no data"
	var set_aside: Variant = envelope.get("set_aside", [])
	if not set_aside is Array:
		return "set_aside is not a list"
	var migrations := participant._migrations()
	data = (data as Dictionary).duplicate(true)
	for at in range(from, participant.version):
		if at - 1 >= migrations.size():
			return "no migration from version %d" % at
		data = migrations[at - 1].call(data)
		if not data is Dictionary:
			return "migration from version %d refused it" % at
	var problem := participant._check(data)
	if problem != "":
		return problem
	return {"data": data, "set_aside": (set_aside as Array).duplicate(true)}


static func _is_whole_number(value: Variant) -> bool:
	return (value is int) or (value is float and is_finite(value) and value == floorf(value))
