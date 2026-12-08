extends SceneTree

var _passed := 0
var _failed := 0

const Checks := preload("res://tests/first_steps_grove_blockout_checks.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	Engine.physics_ticks_per_second = 60
	await Checks.new().run(self, _check)
	print("GROVE_BLOCKOUT_SUMMARY: %d passed, %d failed" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
		print("[PASS] ", msg)
	else:
		_failed += 1
		printerr("[FAIL] ", msg)
