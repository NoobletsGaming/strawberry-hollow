extends "res://tests/parkour_suite_base.gd"

## Chibi assets, two-bone IK, the rope swing solver and the running wind ribbon.


func _suite_name() -> String:
	return "PARKOUR UNIT CHECKS"


func _run_checks() -> void:
	_run_unit_checks()
