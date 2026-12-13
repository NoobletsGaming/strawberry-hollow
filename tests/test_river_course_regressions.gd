extends "res://tests/sandboxed_test.gd"

## Standalone entry point for the shared continuous-river regressions.

var _passed := 0
var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("[PASS] ", message)
	else:
		_failed += 1
		printerr("[FAIL] ", message)


func _run() -> void:
	print("=== RIVER COURSE REGRESSIONS ===")
	await preload("res://tests/river_course_regressions.gd").new().run(self, _check)
	print("=== SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
