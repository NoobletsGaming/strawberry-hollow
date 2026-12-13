extends "res://tests/sandboxed_test.gd"
## Per-OS rules for the desktop bug reporter (issue #78): where it runs, which
## chord opens it, and where reports are saved. Checks every platform from the
## host by passing the OS name and folder inputs in.

const Platform := preload("res://settings/debug_bug_report_platform.gd")
const REPORT_ACTION: StringName = &"debug_bug_report"

var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_supported_platforms()
	_check_shortcuts()
	_check_report_folders()
	_check_reporter_dormant_in_headless_run()

	if _failures.is_empty():
		print("PASS: debug bug report platform rules")
		quit(0)
	else:
		for failure: String in _failures:
			printerr("FAIL: ", failure)
		quit(1)


func _check_supported_platforms() -> void:
	for os_name: String in ["Windows", "macOS", "Linux"]:
		_check(Platform.is_supported_desktop(os_name), "%s is a supported desktop" % os_name)
	for os_name: String in ["Android", "iOS", "Web", "FreeBSD", ""]:
		_check(not Platform.is_supported_desktop(os_name), "%s is not a supported desktop" % os_name)


func _check_shortcuts() -> void:
	var mac := Platform.report_shortcut_event("macOS")
	_check(mac.keycode == KEY_B and mac.meta_pressed and not mac.alt_pressed and not mac.ctrl_pressed,
		"macOS opens the reporter with Cmd+B")
	for os_name: String in ["Windows", "Linux"]:
		var event := Platform.report_shortcut_event(os_name)
		_check(event.keycode == KEY_B and event.alt_pressed and not event.meta_pressed and not event.ctrl_pressed,
			"%s opens the reporter with Alt+B" % os_name)

	# The Windows chord must stay the one checked into project.godot.
	var project_events := InputMap.action_get_events(REPORT_ACTION)
	_check(project_events.size() == 1, "project.godot defines one report chord")
	if project_events.size() == 1:
		var windows := Platform.report_shortcut_event("Windows")
		_check(windows.is_match(project_events[0], true), "Windows keeps the project.godot Alt+B chord")

	# The macOS chord matches Cmd+B exactly and not Alt+B or bare B.
	var cmd_b := _key_event(true, false)
	var alt_b := _key_event(false, true)
	var bare_b := _key_event(false, false)
	_check(mac.is_match(cmd_b, true), "Cmd+B matches the macOS chord")
	_check(not mac.is_match(alt_b, true), "Alt+B does not match the macOS chord")
	_check(not mac.is_match(bare_b, true), "B alone does not match the macOS chord")


func _check_report_folders() -> void:
	var mac := Platform.resolve_reports_root("macOS", "", "/Users/tester/Library/Application Support")
	_check(String(mac.get("path", "")) == "/Users/tester/Library/Application Support/strawberry-hollow/bug-reports",
		"macOS reports go to Application Support/strawberry-hollow/bug-reports")
	var linux := Platform.resolve_reports_root("Linux", "", "/home/tester/.local/share")
	_check(String(linux.get("path", "")) == "/home/tester/.local/share/strawberry-hollow/bug-reports",
		"Linux reports go to .local/share/strawberry-hollow/bug-reports")
	var linux_xdg := Platform.resolve_reports_root("Linux", "", "/data/xdg")
	_check(String(linux_xdg.get("path", "")) == "/data/xdg/strawberry-hollow/bug-reports",
		"Linux follows the data folder it is given (XDG_DATA_HOME)")
	_check(Platform.resolve_reports_root("macOS", "", "").has("error"), "macOS reports a missing data folder")
	_check(Platform.resolve_reports_root("Linux", "", "relative/share").has("error"), "Linux rejects a relative data folder")
	_check(Platform.resolve_reports_root("Linux", "C:/ignored", "/home/tester/.local/share").get("path", "") \
		== "/home/tester/.local/share/strawberry-hollow/bug-reports", "Linux ignores LOCALAPPDATA")

	# Windows keeps %LOCALAPPDATA%\strawberry-hollow\bug-reports. Use a real
	# absolute folder from the sandbox so the existence check passes on any host.
	var existing := OS.get_user_data_dir()
	var windows := Platform.resolve_reports_root("Windows", existing, "/ignored")
	_check(String(windows.get("path", "")) == existing.path_join("strawberry-hollow").path_join("bug-reports"),
		"Windows keeps LOCALAPPDATA/strawberry-hollow/bug-reports")
	_check(String(Platform.resolve_reports_root("Windows", "", "/ignored").get("error", "")) \
		== "Windows did not provide LOCALAPPDATA.", "Windows reports a missing LOCALAPPDATA")
	_check(Platform.resolve_reports_root("Windows", "relative", "/ignored").has("error"),
		"Windows rejects a relative LOCALAPPDATA")
	_check(Platform.resolve_reports_root("Windows", existing.path_join("missing-folder"), "/ignored").has("error"),
		"Windows reports an unavailable LOCALAPPDATA")


func _check_reporter_dormant_in_headless_run() -> void:
	var reporter := root.get_node_or_null("DebugBugReporter")
	_check(reporter != null, "reporter autoload is present")
	if reporter == null:
		return
	_check(not bool(reporter.get("_enabled")), "reporter stays off in a headless run")
	_check(reporter.get_node_or_null("DebugBugDiagnostics") == null, "no diagnostics node in a headless run")


func _key_event(meta: bool, alt: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = KEY_B
	event.pressed = true
	event.meta_pressed = meta
	event.alt_pressed = alt
	return event


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
