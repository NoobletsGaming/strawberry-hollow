extends "res://tests/parkour_suite_base.gd"

## The touch HUD: stick, look pad, jump and slide buttons, and the journal on touch.


func _suite_name() -> String:
	return "TOUCH HUD CHECKS"


func _run_checks() -> void:
	await _test_touch_hud()
