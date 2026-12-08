extends "res://tests/parkour_suite_base.gd"

## The full Rooftop Gym run: pickups, ledges, parkour lines, running motion,
## sprint, wall runs, landings and respawn. Kept in one test because every
## part shares one loaded gym.


func _suite_name() -> String:
	return "ROOFTOP GYM PARKOUR CHECKS"


func _run_checks() -> void:
	await _test_full_gym_and_physics()
