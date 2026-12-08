extends "res://tests/parkour_suite_base.gd"

## The shared sky and world clock: palettes, previews and moon light.


func _suite_name() -> String:
	return "WORLD SKY CHECKS"


func _run_checks() -> void:
	await _run_module("res://tests/world_sky_checks.gd")
