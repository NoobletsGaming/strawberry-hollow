extends SceneTree

## Standalone entry point for the focused First Steps continuous-river regressions.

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
	print("=== FIRST STEPS CONTINUOUS RIVER REGRESSIONS ===")
	await preload("res://tests/first_steps_river_regressions.gd").new().run(self, _check)
	print("=== SUMMARY: %d passed, %d failed ===" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
