extends "res://tests/sandboxed_test.gd"
## The glen floor and recovery share one route-local coordinate frame.
const LAND := preload("res://features/hollow/glen/land/clearing.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _floor(land: Node3D, x: float, z: float) -> Dictionary:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(x, 3.0, z), Vector3(x, 1.0, z))
	return land.get_world_3d().direct_space_state.intersect_ray(ray)

func _field_gate_hit(land: Node3D) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(Vector3(48.4, 3.0, -41.5), Vector3(48.95, 3.0, -41.5))
	return not land.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _field_bank_hit(land: Node3D, a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b)
	return not land.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _run() -> void:
	for point: Vector3 in [
			Vector3(31.5, 2.2, -35.4), Vector3(33.0, 2.2, -35.4),
			Vector3(34.65, 2.2, -35.4), Vector3(35.5, 2.2, -32.1),
			Vector3(46.2, 2.2, -35.4), Vector3(42.0, 2.2, -40.8)]:
		_check(LAND.contains(point), "Walkable point %s" % point)
	for point: Vector3 in [
			Vector3(30.0, 2.2, -35.4), Vector3(33.0, 2.2, -40.0),
			Vector3(40.0, 2.2, -28.5), Vector3(49.0, 2.2, -35.4)]:
		_check(not LAND.contains(point), "Outside point %s" % point)
	for point: Vector3 in [Vector3(20, -8, -35.4), Vector3(50, 9, -44),
			Vector3(36, 0, -33), Vector3.INF]:
		var safe: Vector3 = LAND.safe_point(point)
		_check(safe.is_finite() and LAND.contains(safe) and is_equal_approx(safe.y, 2.24),
			"Recovery stays in the walking bounds for %s" % point)
	var overlook := Vector3(56.1, 2.2, -35.4)
	_check(not LAND.contains(overlook, 1) and LAND.contains(overlook, 2),
		"The restored bank opens at restoration two")
	var closed_recovery: Vector3 = LAND.safe_point(overlook, 0)
	_check(LAND.contains(closed_recovery, 0) and closed_recovery.x < 49.0,
		"A closed walk recovers to the glen")
	_check(LAND.contains(LAND.safe_point(Vector3(58, 1, -37), 2), 2),
		"Recovery on the open bank stays on the walk")
	var land := LAND.new()
	root.add_child(land)
	land.setup()
	var count: int = land.get_child_count()
	land.setup()
	_check(land.get_child_count() == count and count > 0, "Repeated setup keeps one terrain")
	await physics_frame
	await physics_frame
	_check(_field_gate_hit(land), "The unhealed root blocks the bank")
	land.advance(0.2, 16.0, 2, 3)
	await process_frame
	await physics_frame
	await physics_frame
	_check(not _field_gate_hit(land), "Restoration opens the root seal")
	_check(_field_bank_hit(land, Vector3(50.7, 2.85, -41.81), Vector3(50.7, 2.85, -40.5)),
		"The near field bank contains the walker")
	_check(_field_bank_hit(land, Vector3(50.7, 2.85, -41.81), Vector3(50.7, 2.85, -43.1)),
		"The far field bank contains the walker")
	_check(_field_bank_hit(land, Vector3(56.1, 2.85, -35.4), Vector3(56.1, 2.85, -34.0)),
		"The overlook has a rounded end")
	for point: Vector2 in [Vector2(31.6, -35.4), Vector2(33.8, -35.4),
			Vector2(35.5, -32.1), Vector2(41.0, -35.4), Vector2(46.2, -35.4),
			Vector2(49.0, -41.6), Vector2(53.5, -41.8), Vector2(55.9, -39.2), Vector2(56.1, -35.4)]:
		var hit := _floor(land, point.x, point.y)
		_check(not hit.is_empty() and is_equal_approx(float(hit.get("position", Vector3.ZERO).y), 2.2),
			"Floor contact at %s" % point)
	land.advance(0.2, 8.0, 0, 1)
	await process_frame
	await physics_frame
	await physics_frame
	_check(_field_gate_hit(land), "The root seal can close again")
	land.free()
	print("GLEN_LAND ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
