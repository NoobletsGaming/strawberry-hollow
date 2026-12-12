extends "res://tests/parkour_suite_base.gd"

## Drives Chibi through the creek course fixture with touch-stick input.


func _suite_name() -> String:
	return "WATER RIVER WALK CHECKS"


func _run_checks() -> void:
	await _run_module("res://tests/water_river_walk_checks.gd")
