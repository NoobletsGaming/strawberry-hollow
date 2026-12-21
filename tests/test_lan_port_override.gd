extends "res://tests/sandboxed_test.gd"

const LanTestAccess := preload("res://tests/lan_test_access.gd")

## CHIBI_LAN_PORT replaces the chibi/lan/port setting for one process, and the
## test runner gives each test its own value.

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not LanTestAccess.enable(self):
		printerr("Cannot enable LAN test access")
		quit(1)
		return
	var from_runner := OS.get_environment(LanRuntime.PORT_ENV)
	if from_runner != "":
		_check(int(ProjectSettings.get_setting(LanRuntime.PORT_SETTING, 0)) == int(from_runner),
			"The LAN autoload applies the port the runner gave this test (%s)" % from_runner)

	var original: Variant = ProjectSettings.get_setting(LanRuntime.PORT_SETTING, LanRuntime.DEFAULT_PORT)
	OS.set_environment(LanRuntime.PORT_ENV, "31234")
	_check(LanRuntime.apply_port_override() and int(ProjectSettings.get_setting(LanRuntime.PORT_SETTING)) == 31234,
		"A valid CHIBI_LAN_PORT sets the LAN port")

	ProjectSettings.set_setting(LanRuntime.PORT_SETTING, 24777)
	for bad: String in ["", "abc", "80", "70000"]:
		OS.set_environment(LanRuntime.PORT_ENV, bad)
		_check(not LanRuntime.apply_port_override() and int(ProjectSettings.get_setting(LanRuntime.PORT_SETTING)) == 24777,
			"CHIBI_LAN_PORT=\"%s\" leaves the LAN port alone" % bad)

	ProjectSettings.set_setting(LanRuntime.PORT_SETTING, original)
	OS.set_environment(LanRuntime.PORT_ENV, from_runner)
	print("LAN_PORT_OVERRIDE_SUMMARY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, message: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", message)
	else:
		_failed += 1
		push_error("[FAIL] " + message)
