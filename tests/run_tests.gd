extends "res://tests/parkour_suite_base.gd"

## The release build's gameplay suite: every parkour check plus the water,
## creek, river, grove and sky modules, in one process. The full test run
## (run_all.gd) skips this file and runs the same checks as separate tests,
## so they can run side by side. Remove this file once the release build
## uses run_all.gd (#38).
##
##   godot --headless --path . --script res://tests/run_tests.gd

const MODULES: Array[String] = [
	"res://tests/water_regressions.gd",
	"res://tests/first_steps_creek_checks.gd",
	"res://tests/first_steps_river_regressions.gd",
	"res://tests/first_steps_grove_blockout_checks.gd",
	"res://tests/first_steps_grove_climb_checks.gd",
	"res://tests/first_steps_grove_cp3_checks.gd",
	"res://tests/first_steps_grove_cp4_checks.gd",
	"res://tests/first_steps_grove_cp5_checks.gd",
	"res://tests/world_sky_checks.gd",
]


func _suite_name() -> String:
	return "CHIBI GODOT 4.7 PARKOUR GYM TEST SUITE"


func _run_checks() -> void:
	_run_unit_checks()
	await _test_touch_hud()
	await _test_full_gym_and_physics()
	for path in MODULES:
		await _run_module(path)
