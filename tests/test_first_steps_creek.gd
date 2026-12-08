extends "res://tests/parkour_suite_base.gd"

## Drives Chibi through the creek course fixture with touch-stick input.


func _suite_name() -> String:
	return "FIRST STEPS CREEK CHECKS"


func _run_checks() -> void:
	await _run_module("res://tests/first_steps_creek_checks.gd")
