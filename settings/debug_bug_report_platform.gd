extends RefCounted
## Per-OS rules for the desktop bug reporter: where it runs, which key opens it,
## and where saved reports go. Functions take the OS name and folder inputs as
## arguments so tests can check every platform from one machine.

const APP_FOLDER := "strawberry-hollow"
const REPORT_FOLDER := "bug-reports"
const DESKTOP_PLATFORMS: Array[String] = ["Windows", "macOS", "Linux"]


static func is_supported_desktop(os_name: String) -> bool:
	return os_name in DESKTOP_PLATFORMS


## Cmd+B on macOS, Alt+B on Windows and Linux.
static func report_shortcut_event(os_name: String) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_B
	if os_name == "macOS":
		event.meta_pressed = true
	else:
		event.alt_pressed = true
	return event


## Returns {"path": String} or {"error": String}.
## Windows keeps reports in %LOCALAPPDATA%. macOS and Linux use the OS's usual
## per-user app data folder (OS.get_data_dir()): ~/Library/Application Support
## on macOS, $XDG_DATA_HOME or ~/.local/share on Linux.
static func resolve_reports_root(os_name: String, local_app_data: String, data_dir: String) -> Dictionary:
	if os_name == "Windows":
		if local_app_data.is_empty():
			return {"error": "Windows did not provide LOCALAPPDATA."}
		if not local_app_data.is_absolute_path():
			return {"error": "Windows returned an invalid LOCALAPPDATA path."}
		if not DirAccess.dir_exists_absolute(local_app_data):
			return {"error": "The LOCALAPPDATA folder is unavailable."}
		return {"path": local_app_data.path_join(APP_FOLDER).path_join(REPORT_FOLDER)}

	if data_dir.is_empty():
		return {"error": "%s did not provide an app data folder." % os_name}
	if not data_dir.is_absolute_path():
		return {"error": "%s returned an invalid app data folder." % os_name}
	return {"path": data_dir.path_join(APP_FOLDER).path_join(REPORT_FOLDER)}
