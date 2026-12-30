extends "res://tests/sandboxed_test.gd"
## Numeric checks for the temporary bridge repair overlay. No physics or save
## state is created. Run this through the guarded test runner.

const REPAIR := preload("res://features/hollow/glen/land/bridge_repair.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	return ok

func _pose_ok(at: Transform3D) -> bool:
	return at.origin.is_finite() and at.basis.x.is_finite() and at.basis.y.is_finite() and \
		at.basis.z.is_finite() and absf(at.basis.determinant() - 1.0) < 0.001

func _run() -> void:
	for index in 2:
		var ends := MAP.bridge_ends(index)
		var near := REPAIR.near_shore(index)
		_check(_pose_ok(near), "near-bank transform %d" % index)
		_check(MAP.contains(near.origin, true, false, false), "near bank is walkable without either bridge %d" % index)
		_check(near.origin.distance_to(ends[0]) < 0.9, "first interaction is near the bank %d" % index)
		for hand in 2:
			_check(near.origin.distance_to(REPAIR.hand_target(index, 0, 0.0, hand).origin) < 1.1,
				"first hand is reachable %d/%d" % [index, hand])
		for phase in 2:
			var camera := REPAIR.camera_mark(index, phase)
			_check(_pose_ok(camera), "camera transform %d/%d" % [index, phase])
			var aim := REPAIR.hand_target(index, 0, 0.0, 1).origin
			if phase == 1:
				aim = ends[0].lerp(ends[1], 0.5) + Vector3.UP * 0.10
			_check((-camera.basis.z).dot((aim - camera.origin).normalized()) > 0.999,
				"camera faces its mark %d/%d" % [index, phase])
		for tick in 101:
			var p := float(tick) / 100.0
			var piece := REPAIR.active_piece(index, p)
			_check(piece >= 0 and piece < REPAIR.piece_count(index), "active piece %d/%d" % [index, tick])
			for j in REPAIR.piece_count(index):
				var grips := REPAIR.grips(index, j, p)
				if not _check(grips.size() == 2, "two grips %d/%d" % [index, j]):
					continue
				_check(grips[0].distance_to(grips[1]) > 0.05 and grips[0].distance_to(grips[1]) < 1.3,
					"grip spacing %d/%d/%d" % [index, j, tick])
				for hand in 2:
					var target := REPAIR.hand_target(index, j, p, hand)
					_check(_pose_ok(target) and target.origin.is_equal_approx(grips[hand]),
						"grip transform %d/%d/%d/%d" % [index, j, hand, tick])
		var overlay = REPAIR.new()
		overlay.setup(index)
		var children: int = overlay.get_child_count()
		overlay.setup(index)
		_check(overlay.get_child_count() == children, "setup is idempotent %d" % index)
		_check(overlay.find_children("*", "CollisionObject3D", true, false).is_empty(), "no collision objects %d" % index)
		_check(overlay.find_children("*", "CollisionShape3D", true, false).is_empty(), "no collision shapes %d" % index)
		overlay.pose(0.37, 2.0)
		var first: Transform3D = overlay.get_child(0).transform
		overlay.pose(0.91, 8.0)
		overlay.pose(0.37, 2.0)
		_check(first.is_equal_approx(overlay.get_child(0).transform), "scrub is deterministic %d" % index)
		overlay.pose(1.0, 3.0)
		if index == 0:
			_check(not overlay.visible, "timber hands off to permanent bridge")
			for board in 11:
				var at: Transform3D = overlay._boards[board].transform
				var x := lerpf(ends[0].x, ends[1].x, (float(board) + 0.5) / 11.0)
				var expected := Vector3(x, MAP.bridge_y(Vector2(x, ends[0].z), 0), ends[0].z)
				_check((at * (Vector3.UP * 0.055)).distance_to(expected) < 0.002,
					"board meets permanent deck %d" % board)
			for rail in 2:
				var at: Transform3D = overlay._rails[rail].transform
				_check(at.origin.distance_to(REPAIR._rail_pivot(rail)) < 0.002 and _pose_ok(at),
					"rail meets permanent pivot %d" % rail)
		else:
			_check(not overlay._stems.visible and overlay._binding.visible and overlay._flower.visible,
				"living growth hands off with a settled tie and bloom")
			_check(not overlay._leaves[0].visible and not overlay._leaves[1].visible,
				"permanent leaves replace animated leaves")
			overlay.pose(0.0, 0.0)
			_check(not overlay._stems.visible and not overlay._binding.visible and not overlay._flower.visible,
				"no growth before the first touch")
			_check(overlay._seeds[0].visible and overlay._seeds[1].visible, "both shore seeds are visible")
		overlay.free()
	print("Bridge repair checks ", checks, " with ", failures, " failures")
	quit(1 if failures else 0)
