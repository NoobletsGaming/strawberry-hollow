extends "res://tests/sandboxed_test.gd"

## Guard the retired movement API from reappearing in game code.

const ROOTS := ["res://features", "res://levels", "res://ui"]
const RETIRED := ["ParkourController", "ChibiRunnerReadView", "ChibiCameraController",
	"res://features/runner/chibi_runner.tscn", "addons/godot_state_charts/"]
var failures := 0
var checked := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for path in ROOTS:
		_scan(path)
	print("Retired movement references: %d files, %d failures" % [checked, failures])
	quit(1 if failures else 0)


func _scan(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		failures += 1
		printerr("Cannot open ", path)
		return
	for name in dir.get_directories():
		if not name.begins_with("."):
			_scan(path.path_join(name))
	for name in dir.get_files():
		if name.get_extension() not in ["gd", "tscn", "tres"]:
			continue
		var file := path.path_join(name)
		var source := FileAccess.get_file_as_string(file)
		checked += 1
		for retired in RETIRED:
			if source.contains(retired):
				failures += 1
				printerr(file, " references ", retired)
