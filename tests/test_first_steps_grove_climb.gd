extends SceneTree

const CHECKS := preload("res://tests/first_steps_grove_climb_checks.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await CHECKS.new().run(self, Callable(self, "_check"))
	print("GROVE_CLIMB_SUMMARY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, message: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", message)
	else:
		_failed += 1
		push_error("[FAIL] " + message)
