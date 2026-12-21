extends "res://tests/sandboxed_test.gd"

## The sh_save root override: SaveScope folders and path overrides under
## `user://` move under `SaveScope.root_override` or the SH_SAVE_ROOT
## environment variable, other paths stay as they are, and the SaveHub app
## scope follows.
##
## godot --headless --path . --script res://tests/run_all.gd -- --only test_save_root

const SaveHubScript := preload("res://addons/sh_save/save_hub.gd")
const ROOT := "user://test_save_root"

var _failures := 0
var _checks := 0


class Note extends SaveParticipant:
	var text := ""

	func _init(record_key: StringName = &"note") -> void:
		key = record_key
		version = 1

	func _save_data() -> Dictionary:
		return {"text": text}

	func _load_data(data: Variant, _loaded: SaveLoad) -> void:
		text = str(data.text) if data != null else ""


func _initialize() -> void:
	OS.unset_environment(SaveScope.ROOT_ENV)
	SaveScope.root_override = ""
	_check_default()
	_check_override()
	_check_environment()
	await process_frame  # the root joins the tree after _initialize starts
	_check_hub()
	SaveScope.root_override = ""
	OS.unset_environment(SaveScope.ROOT_ENV)
	_remove_tree(ProjectSettings.globalize_path(ROOT))
	print("test_save_root: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_default() -> void:
	_expect(SaveScope.root() == "user://", "without an override the root is user://")
	_expect(SaveScope.new("user://app").dir == "user://app", "without an override folders stay put")


func _check_override() -> void:
	SaveScope.root_override = ROOT
	_expect(SaveScope.root() == ROOT, "root_override is the root")
	var scope := SaveScope.new("user://app")
	_expect(scope.dir == ROOT + "/app", "a user:// folder moves under the root, got %s" % scope.dir)
	_expect(SaveScope.new(scope.dir).dir == scope.dir, "a folder already under the root stays put")
	_expect(SaveScope.new("res://somewhere").dir == "res://somewhere", "other schemes stay put")

	var note := Note.new()
	note.path_override = "user://elsewhere/note.json"
	_expect(scope.register(note), "register under the root")
	_expect(scope.path_of(note) == ROOT + "/elsewhere/note.json", "a user:// path override moves too")
	note.text = "kept"
	_expect(note.save_now(), "write under the root")
	_expect(FileAccess.file_exists(ROOT + "/elsewhere/note.json"), "the file is under the root")
	_expect(not FileAccess.file_exists("user://elsewhere/note.json"), "nothing written at the old path")
	scope.close(&"test")
	SaveScope.root_override = ""


func _check_environment() -> void:
	var absolute := ProjectSettings.globalize_path(ROOT).path_join("from_env")
	OS.set_environment(SaveScope.ROOT_ENV, absolute)
	_expect(SaveScope.root() == absolute, "SH_SAVE_ROOT sets the root")
	var scope := SaveScope.new("user://worlds/meadow")
	_expect(scope.dir == absolute.path_join("worlds/meadow"), "an absolute root works, got %s" % scope.dir)
	var note := Note.new(&"env_note")
	_expect(scope.register(note), "register under an absolute root")
	note.text = "env"
	_expect(note.save_now(), "write under an absolute root")
	_expect(FileAccess.file_exists(absolute.path_join("worlds/meadow/env_note.json")), "the file is there")
	scope.close(&"test")
	SaveScope.root_override = ROOT + "/code"
	_expect(SaveScope.root() == ROOT + "/code", "root_override wins over SH_SAVE_ROOT")
	SaveScope.root_override = ""
	OS.unset_environment(SaveScope.ROOT_ENV)


func _check_hub() -> void:
	SaveScope.root_override = ROOT
	var hub: Node = SaveHubScript.new()
	hub.interval_sec = 0.0
	root.add_child(hub)
	_expect(hub.app.dir == ROOT + "/app", "the hub's app scope follows the root, got %s" % hub.app.dir)
	var world: SaveScope = hub.open_world(&"meadow")
	_expect(world.dir == ROOT + "/worlds/meadow", "world scopes follow the root, got %s" % world.dir)
	hub.close_world(world)
	root.remove_child(hub)
	hub.free()
	SaveScope.root_override = ""


func _expect(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + what)


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_tree(path.path_join(sub))
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
