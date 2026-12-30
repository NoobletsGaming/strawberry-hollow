extends "res://tests/sandboxed_test.gd"
## The rain rests grow low, rooted colonies around the original cushions.

const PILLOWS := preload("res://features/hollow/glen/rain/pillows.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var pillows := PILLOWS.new()
	root.add_child(pillows)
	pillows.setup()
	var stats: Dictionary = pillows.stats()
	_check(int(stats.pads) >= 20 and int(stats.shoots) == int(stats.pads) * 3,
		"Each moss pad has a small colony of shoots")
	_check(int(stats.clovers) > 0 and int(stats.flowers) == 10, "Both rests have clover and paired blooms")
	_check(int(stats.triangles) > 0 and int(stats.triangles) < 50000, "The planting stays within its small budget")
	_check(pillows.get_child_count() == 1, "The planting is one batched draw")
	for at: Vector3 in [PILLOWS.CUP, PILLOWS.BOWL]:
		var size := 0.416 if at == PILLOWS.CUP else 0.249
		var centre := PILLOWS.top_height(at, size, Vector2(at.x, at.z))
		var edge := PILLOWS.top_height(at, size, Vector2(at.x + size * 0.72, at.z))
		_check(absf(centre - at.y - 0.002) < 0.0001 and edge < centre,
			"The planting follows the original cushion profile")
	pillows.set_season(2)
	pillows.setup()
	_check(pillows.get_child_count() == 1 and pillows.stats() == stats, "Setup is idempotent")
	pillows.free()
	if failures == 0:
		print("PASS: Glen rain cushions")
	quit(1 if failures else 0)
