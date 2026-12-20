extends "res://tests/sandboxed_test.gd"

var _failed := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		printerr("FAIL ", message)

func _run() -> void:
	await preload("res://tests/water_regressions.gd").new().run(self, _check)
	print("Water regression failures: ", _failed)
	quit(1 if _failed else 0)
