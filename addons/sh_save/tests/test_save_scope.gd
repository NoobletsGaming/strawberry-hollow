extends "res://tests/sandboxed_test.gd"

## The sh_save addon on its own: round trip at full precision, register
## loading straight away, migrations from a checked-in fixture, quarantine,
## damaged, truncated and newer files, collapsing writes within one frame,
## unchanged records, authority, close and the participant count.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter sh_save

const DIR := "user://test_sh_save"
const FIXTURES := "res://addons/sh_save/tests/fixtures/"

var _failures := 0
var _checks := 0


## A record of numbers and named entries. Entries named "unknown:*" are set
## aside; once `understands_unknown` is on they are taken back.
class Notes extends SaveParticipant:
	var values: Dictionary = {}
	var entries: Array = []
	var load_calls := 0
	var writes: Array[bool] = []
	var understands_unknown := false
	var refuse_writes := false

	func _init(record_key: StringName = &"notes", record_version := 1) -> void:
		key = record_key
		version = record_version

	func _save_data() -> Dictionary:
		return {"values": values, "entries": entries}

	func _load_data(data: Variant, loaded: SaveLoad) -> void:
		load_calls += 1
		values = {}
		entries = []
		var incoming: Array = []
		if data != null:
			values = data.get("values", {})
			incoming.append_array(data.get("entries", []))
		incoming.append_array(loaded.previously_set_aside())
		for entry: Variant in incoming:
			if str(entry).begins_with("unknown:") and not understands_unknown:
				loaded.set_aside(entry, "no definition for %s" % entry)
			else:
				entries.append(entry)

	func _check(data: Dictionary) -> String:
		return "" if data.get("values") is Dictionary and data.get("entries") is Array else "not notes"

	func _should_write() -> bool:
		return not refuse_writes

	func _written(ok: bool) -> void:
		writes.append(ok)


## Version 3 of the fixture's record: v1 had `total`, v2 renamed it `sum`,
## v3 nests it under `values`.
class Versioned extends SaveParticipant:
	var sum := 0.0
	var refuse_v2 := false

	func _init() -> void:
		key = &"versioned"
		version = 3

	func _save_data() -> Dictionary:
		return {"values": {"sum": sum}}

	func _load_data(data: Variant, _loaded: SaveLoad) -> void:
		sum = float(data.values.sum) if data != null else -1.0

	func _check(data: Dictionary) -> String:
		return "" if data.get("values") is Dictionary else "no values"

	func _migrations() -> Array[Callable]:
		return [
			func(v1: Dictionary) -> Variant: return {"sum": v1.get("total", 0.0)},
			func(v2: Dictionary) -> Variant: return null if refuse_v2 else {"values": {"sum": v2.sum}},
		]


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_wipe()
	var live_before := SaveScope.live_participants()
	await _round_trip()
	_register_loads_at_once()
	_migrations_from_fixture()
	_quarantine()
	await _damaged_and_truncated()
	_newer_version_is_kept()
	await _one_write_per_frame()
	_authority()
	await _close_releases()
	_check(SaveScope.live_participants() == live_before,
		"Every participant was released (%d -> %d)" % [live_before, SaveScope.live_participants()])
	_wipe()
	print("=== SH_SAVE SCOPE: %d checks, %d failures ===" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _round_trip() -> void:
	var scope := SaveScope.new(DIR.path_join("round"))
	var notes := Notes.new()
	scope.register(notes)
	notes.values = {"third": 1.0 / 3.0, "tiny": 5e-324, "big": 9007199254740992.0, "text": "plain"}
	notes.entries = ["a", "b"]
	_check(scope.write(notes), "A record writes")
	var path := scope.path_of(notes)
	_check(path == DIR.path_join("round/notes.json"), "The file is <dir>/<key>.json: %s" % path)
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(envelope is Dictionary and int(envelope.sh_save) == SaveScope.FORMAT and envelope.key == "notes"
		and int(envelope.version) == 1 and envelope.data is Dictionary and envelope.set_aside is Array,
		"The file is the documented envelope")
	scope.close()
	var reopened := SaveScope.new(DIR.path_join("round"))
	var again := Notes.new()
	reopened.register(again)
	_check(again.load_result == SaveLoad.Result.SAVE, "The record loads back")
	_check(again.values.third == 1.0 / 3.0 and again.values.tiny == 5e-324 and again.values.big == 9007199254740992.0,
		"Floats come back bit for bit")
	_check(again.entries == ["a", "b"] and again.values.text == "plain", "Everything else comes back")
	reopened.close()


func _register_loads_at_once() -> void:
	var scope := SaveScope.new(DIR.path_join("fresh"))
	var notes := Notes.new()
	_check(scope.register(notes) and notes.load_calls == 1 and notes.load_result == SaveLoad.Result.FRESH,
		"register loads straight away, fresh when there is no file")
	_check(not FileAccess.file_exists(scope.path_of(notes)), "A fresh load writes nothing")
	_check(not scope.register(notes), "A participant registers once")
	var twin := Notes.new()
	_check(not scope.register(twin), "Two participants may not share a file")
	twin.path_override = DIR.path_join("fresh/elsewhere.json")
	_check(scope.register(twin) and scope.path_of(twin) == twin.path_override, "path_override picks another file")
	_check(not scope.register(Notes.new(&"")), "A participant needs a key")
	_check(scope.write(notes) and not FileAccess.file_exists(scope.path_of(notes)),
		"An unchanged fresh record is not written")
	scope.close()


func _migrations_from_fixture() -> void:
	var folder := DIR.path_join("versions")
	DirAccess.make_dir_recursive_absolute(folder)
	DirAccess.copy_absolute(FIXTURES + "versioned_v1.json", folder.path_join("versioned.json"))
	var scope := SaveScope.new(folder)
	var record := Versioned.new()
	scope.register(record)
	_check(record.load_result == SaveLoad.Result.SAVE and record.sum == 12.5,
		"A version 1 fixture migrates through version 2 to 3 (sum %s)" % record.sum)
	scope.unregister(record, false)
	var refusing := Versioned.new()
	refusing.refuse_v2 = true
	scope.register(refusing)
	_check(refusing.load_result == SaveLoad.Result.UNREADABLE and refusing.sum == -1.0,
		"A migration that refuses the file makes it unreadable")
	_check(FileAccess.get_file_as_string(folder.path_join("versioned.json"))
		== FileAccess.get_file_as_string(FIXTURES + "versioned_v1.json"), "Refusing leaves the file as it was")
	scope.close()


func _quarantine() -> void:
	var folder := DIR.path_join("quarantine")
	var scope := SaveScope.new(folder)
	var notes := Notes.new()
	scope.register(notes)
	notes.entries = ["rose", "unknown:lily", "daisy"]
	scope.write(notes)
	scope.unregister(notes, false)
	var reloaded := Notes.new()
	scope.register(reloaded)
	_check(reloaded.entries == ["rose", "daisy"], "An entry this build cannot use is set aside on load")
	reloaded.entries.append("tulip")
	scope.write(reloaded)
	var envelope: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(scope.path_of(reloaded)))
	_check(envelope.set_aside.size() == 1 and envelope.set_aside[0].entry == "unknown:lily"
		and str(envelope.set_aside[0].why).contains("lily"), "It is written back, verbatim, with why")
	_check(not envelope.data.entries.has("unknown:lily"), "It is not in the live data")
	scope.unregister(reloaded, false)
	var newer_build := Notes.new()
	newer_build.understands_unknown = true
	scope.register(newer_build)
	_check(newer_build.entries.has("unknown:lily"), "A build that understands it takes it back")
	scope.write(newer_build)
	envelope = JSON.parse_string(FileAccess.get_file_as_string(scope.path_of(newer_build)))
	_check(envelope.set_aside.is_empty() and envelope.data.entries.has("unknown:lily"),
		"Once taken back it leaves the set-aside list")
	scope.close()


func _damaged_and_truncated() -> void:
	var folder := DIR.path_join("damaged")
	var scope := SaveScope.new(folder)
	var notes := Notes.new()
	scope.register(notes)
	notes.values = {"n": 1}
	scope.write(notes)
	notes.values = {"n": 2}
	scope.write(notes)
	var path := scope.path_of(notes)
	var good_backup := FileAccess.get_file_as_string(path + SaveFile.BACKUP)
	_check(FileAccess.file_exists(path + SaveFile.BACKUP) and good_backup.contains("\"n\": 1"),
		"The previous good file is kept as the backup")
	scope.unregister(notes, false)
	var whole := FileAccess.get_file_as_string(path)
	_store(path, whole.substr(0, whole.length() / 2))
	var reloaded := Notes.new()
	scope.register(reloaded)
	_check(reloaded.load_result == SaveLoad.Result.BACKUP and int(reloaded.values.n) == 1,
		"A truncated file falls back to the backup")
	await process_frame
	scope.save(&"test")
	_check(FileAccess.get_file_as_string(path + SaveFile.BACKUP) == good_backup,
		"The truncated file is never copied over the good backup")
	_check(FileAccess.file_exists(path + SaveFile.DAMAGED), "The truncated file is set aside")
	_check(int(JSON.parse_string(FileAccess.get_file_as_string(path)).data.values.n) == 1,
		"The restored record is written back as the main file")
	scope.unregister(reloaded, false)
	# Two failed loads in a row keep the original files.
	_store(path, "{ garbled")
	_store(path + SaveFile.BACKUP, "also garbled")
	var first := Notes.new()
	scope.register(first)
	scope.unregister(first, false)
	var second := Notes.new()
	scope.register(second)
	_check(second.load_result == SaveLoad.Result.UNREADABLE
		and FileAccess.get_file_as_string(path) == "{ garbled"
		and FileAccess.get_file_as_string(path + SaveFile.BACKUP) == "also garbled",
		"Two failed loads in a row leave both files as they were")
	second.values = {"n": 3}
	_check(scope.write(second) and FileAccess.file_exists(path + SaveFile.DAMAGED + "-2"),
		"The next write sets them aside under new names instead of overwriting")
	_check(_any_file_holds(folder, "{ garbled") and _any_file_holds(folder, "also garbled"),
		"Both unreadable files are still on disk")
	# A temporary file that cannot be written fails the save and keeps the old file.
	var before := FileAccess.get_file_as_string(path)
	DirAccess.make_dir_absolute(path + SaveFile.TEMPORARY)
	second.values = {"n": 4}
	_check(not scope.write(second) and second.writes.back() == false, "A failed write is reported")
	_check(FileAccess.get_file_as_string(path) == before, "The last good file is untouched")
	DirAccess.remove_absolute(path + SaveFile.TEMPORARY)
	_check(scope.write(second), "The next write succeeds")
	scope.close()


func _newer_version_is_kept() -> void:
	var folder := DIR.path_join("newer")
	DirAccess.make_dir_recursive_absolute(folder)
	var newer := JSON.stringify({"sh_save": 1, "key": "notes", "version": 7, "data": {"values": {}, "entries": []}})
	_store(folder.path_join("notes.json"), newer)
	var scope := SaveScope.new(folder)
	var notes := Notes.new()
	scope.register(notes)
	_check(notes.load_result == SaveLoad.Result.UNREADABLE, "A newer version does not load")
	notes.values = {"n": 1}
	scope.write(notes)
	_check(FileAccess.get_file_as_string(folder.path_join("notes.json" + SaveFile.DAMAGED)) == newer,
		"A newer file is set aside, never overwritten")
	_check(not FileAccess.file_exists(folder.path_join("notes.json" + SaveFile.BACKUP)),
		"and never copied into the backup")
	var other_key := Notes.new(&"other")
	_store(folder.path_join("other.json"), newer)
	scope.register(other_key)
	_check(other_key.load_result == SaveLoad.Result.UNREADABLE, "A file holding another key's record does not load")
	scope.close()


func _one_write_per_frame() -> void:
	var scope := SaveScope.new(DIR.path_join("frames"))
	var notes := Notes.new()
	scope.register(notes)
	await process_frame
	notes.values = {"n": 1}
	notes.request_save()
	notes.request_save()
	_check(notes.writes.is_empty(), "A request waits for the end of the frame")
	_check(scope.save(&"close") and notes.writes.size() == 1, "A save moment writes once")
	_check(not scope.save(&"exit") and notes.writes.size() == 1, "A second moment in the same frame does nothing")
	await process_frame
	await process_frame
	_check(notes.writes.size() == 1, "The pending requests were covered by that write")
	notes.values = {"n": 2}
	notes.request_save()
	notes.request_save()
	notes.request_save()
	await process_frame
	await process_frame
	_check(notes.writes.size() == 2, "Many requests in one frame write once (%d writes)" % notes.writes.size())
	scope.save(&"interval")
	_check(notes.writes.size() == 2, "An unchanged record is not rewritten")
	notes.refuse_writes = true
	notes.values = {"n": 3}
	_check(not scope.write(notes) and notes.writes.size() == 2, "_should_write false skips the moment")
	scope.close()


func _authority() -> void:
	var folder := DIR.path_join("authority")
	var host := SaveScope.new(folder)
	var host_notes := Notes.new()
	host_notes.host_only = true
	host.register(host_notes)
	host_notes.values = {"owner": "host"}
	host.write(host_notes)
	var before := FileAccess.get_file_as_string(host.path_of(host_notes))
	host.close()
	var guest := SaveScope.new(folder, false)
	var guest_notes := Notes.new()
	guest_notes.host_only = true
	var shared := Notes.new(&"shared")
	guest.register(guest_notes)
	guest.register(shared)
	_check(guest_notes.load_result == SaveLoad.Result.NO_AUTHORITY and guest_notes.values.is_empty(),
		"Without authority a host-only record is not read")
	guest_notes.values = {"owner": "guest"}
	shared.values = {"n": 1}
	guest.save(&"close")
	_check(FileAccess.get_file_as_string(guest.path_of(guest_notes)) == before,
		"Without authority a host-only record writes nothing")
	_check(FileAccess.file_exists(guest.path_of(shared)), "Records that are not host-only still save")
	guest.close()


func _close_releases() -> void:
	var scope := SaveScope.new(DIR.path_join("close"))
	var notes := Notes.new()
	var live := SaveScope.live_participants()
	scope.register(notes)
	_check(SaveScope.live_participants() == live + 1, "Registering counts the participant")
	await process_frame
	notes.values = {"n": 1}
	notes.request_save()
	var closed := [false]
	scope.closed.connect(func() -> void: closed[0] = true)
	scope.close(&"level_exit")
	_check(notes.writes == [true] and closed[0], "close writes once, then emits closed")
	_check(notes.scope() == null and scope.participants().is_empty() and SaveScope.live_participants() == live,
		"close releases every participant")
	_check(not scope.register(Notes.new(&"late")) and not scope.save(&"x"), "A closed scope refuses everything")
	var hub_script: GDScript = load("res://addons/sh_save/save_hub.gd")
	_check(hub_script != null and root.get_node_or_null("SaveHub") != null
		and root.get_node("SaveHub").get_script() == hub_script, "The SaveHub autoload runs the addon's hub")


func _any_file_holds(folder: String, text: String) -> bool:
	for file in DirAccess.get_files_at(folder):
		if FileAccess.get_file_as_string(folder.path_join(file)) == text:
			return true
	return false


func _store(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _wipe() -> void:
	_remove_tree(ProjectSettings.globalize_path(DIR))


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path.path_join(sub))
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] ", description)
	else:
		_failures += 1
		printerr("[FAIL] ", description)
