extends "res://tests/sandboxed_test.gd"
## World-space shaft, cradle and fork contacts for one or two pots.

const HOIST := preload("res://features/hollow/glen/blooms/reed_hoist.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var host := Node3D.new()
	host.position = Vector3(8, 1, -5)
	host.rotation.y = 0.42
	root.add_child(host)
	var hoist := HOIST.new()
	host.add_child(hoist)
	hoist.setup()
	var count := hoist.get_child_count()
	hoist.setup()
	_check(count == hoist.get_child_count() and not hoist.visible, "Setup is idempotent and hidden")
	var shore := Transform3D(Basis(Vector3.UP, 0.3), Vector3(5, 2, -3))
	var a := Transform3D(Basis.from_scale(Vector3.ONE * 0.30), shore * Vector3(-0.106, 0.54, -0.32))
	var b := Transform3D(Basis(Vector3.RIGHT, 0.07), shore * Vector3(0.45, 0.12, -1.5))
	hoist.pose(shore, [a], 1.0)
	_check(hoist.visible and hoist.grip(0).distance_to(shore * HOIST.GRIP_A) < 0.0001 and
		hoist.grip(1).distance_to(shore * HOIST.GRIP_B) < 0.0001, "Both hands meet the shaft")
	for side in range(2):
		var local: Vector3 = a.affine_inverse() * hoist.attachment(0, side)
		_check(absf(Vector2(local.x, local.z).length() - HOIST.HOLDER_RADIUS) < 0.0001 and
			absf(local.y - HOIST.HOLDER_Y) < 0.0001, "Each line meets the woven cradle")
	_check(hoist.bounds().has_point(hoist.fork(0)) and hoist.bounds().has_point(hoist.grip(1)),
		"World bounds cover the hand and fork marks")
	_check(not hoist.fork(1).is_finite(), "A single load has no second fork")
	hoist.pose(shore, [a, b], 1.0)
	for i in range(2):
		_check(hoist.fork(i).is_finite() and hoist.attachment(i, 0).is_finite() and hoist.attachment(i, 1).is_finite(),
			"Both pots have independent paired lines")
	var full: Vector3 = hoist.fork(1)
	hoist.pose(shore, [a, b], 0.5)
	_check(hoist.fork(1).distance_to(full) > 0.1, "The unloaded sling swings back toward shore")
	hoist.pose(shore, [a, b], 1.0)
	_check(hoist.fork(1).distance_to(full) < 0.0001, "Retracting is reversible")
	hoist.pose(shore, [a], 0.0)
	_check(not hoist.visible and not hoist.grip(0).is_finite(), "Cancel hides and clears all marks")
	hoist.finish()
	host.free()
	if failures == 0:
		print("PASS: Glen reed hoist")
	quit(1 if failures else 0)
