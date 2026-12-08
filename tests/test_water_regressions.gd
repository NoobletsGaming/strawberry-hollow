extends "res://tests/parkour_suite_base.gd"

## Water in the rocky basin: caustics, swimming and dive gear.


func _suite_name() -> String:
	return "WATER CHECKS"


func _run_checks() -> void:
	await _run_module("res://tests/water_regressions.gd")
