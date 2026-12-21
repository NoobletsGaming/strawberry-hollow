extends "res://tests/sandboxed_test.gd"
## Standalone test-runner entrypoint for sh_console.
## godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_console/tests/test_sh_console.gd

const SUITE = preload("res://addons/sh_console/tests/test_sh_console_suite.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var suite = SUITE.new()
	var exit_code: int = await suite.run(self)
	quit(exit_code)
