extends RefCounted
## Points the `user://` folder of Godot processes started from this one at a
## folder of your choice. Shared by the test runner (res://tests/run_all.gd)
## and the launcher (res://tools/launch.gd).
##
## Godot fixes `user://` when a process starts, from the platform's data
## folder environment: HOME on macOS, APPDATA on Windows, XDG_DATA_HOME on
## Linux. A running process cannot move its own, but children inherit the
## environment, so set it here, start the child, then restore it.
##
## `point_at` also sets CHIBI_TEST_SANDBOX to the folder, which is what lets
## tests (res://tests/sandboxed_test.gd) run in the child.

const SANDBOX_ENV := "CHIBI_TEST_SANDBOX"
## sh_save's save root override; cleared for children so they save in their
## own folder unless the caller sets it again.
const SAVE_ROOT_ENV := "SH_SAVE_ROOT"
const ENV_KEYS := ["HOME", "APPDATA", "LOCALAPPDATA", "XDG_DATA_HOME", "XDG_CONFIG_HOME",
	"XDG_CACHE_HOME", SANDBOX_ENV, SAVE_ROOT_ENV]


## Children started after this call keep `user://` (and the platform's config
## and cache folders) under `home`.
static func point_at(home: String) -> void:
	OS.set_environment("HOME", home)
	OS.set_environment("APPDATA", home.path_join("AppData/Roaming"))
	OS.set_environment("LOCALAPPDATA", home.path_join("AppData/Local"))
	OS.set_environment("XDG_DATA_HOME", home.path_join(".local/share"))
	OS.set_environment("XDG_CONFIG_HOME", home.path_join(".config"))
	OS.set_environment("XDG_CACHE_HOME", home.path_join(".cache"))
	OS.set_environment(SANDBOX_ENV, home)
	OS.unset_environment(SAVE_ROOT_ENV)


## The current values of `keys` (null for unset), for `restore`.
static func save_env(keys: Array = ENV_KEYS) -> Dictionary:
	var saved := {}
	for key: String in keys:
		saved[key] = OS.get_environment(key) if OS.has_environment(key) else null
	return saved


static func restore(saved: Dictionary) -> void:
	for key: String in saved:
		if saved[key] == null:
			OS.unset_environment(key)
		else:
			OS.set_environment(key, saved[key])


## Deletes a folder and everything in it.
static func remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.include_hidden = true
	for sub in dir.get_directories():
		remove_tree(path.path_join(sub))
	for file in dir.get_files():
		DirAccess.remove_absolute(path.path_join(file))
	DirAccess.remove_absolute(path)
