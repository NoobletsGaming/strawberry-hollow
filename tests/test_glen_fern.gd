extends "res://tests/sandboxed_test.gd"
## The restored field joins the fern bank without losing the seat or its path.
const LAND := preload("res://features/hollow/glen/land/clearing.gd")
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _ray(land: Node3D, a: Vector3, b: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a, b)
	return land.get_world_3d().direct_space_state.intersect_ray(query)

func _run() -> void:
	_check(LAND.bank_seam_checks(), "The branch joins the field edge and leaves the seat intact")
	var seat := LAND.field_seat()
	_check(LAND.contains(seat.origin, 2) and not BANK.opens_field_edge(Vector2(seat.origin.x, seat.origin.z)),
		"The field seat remains reachable and its rim stays closed")
	var field := Vector3(52.0, 2.24, -41.9)
	_check(not LAND.contains(field, 1) and LAND.contains(field, 2), "The old field opens at restoration two")
	_check(LAND.contains(LAND.safe_point(field, 1), 1), "A closed field returns to the glen")
	for marker: Vector3 in [LAND.resident(), LAND.feeding()]:
		var safe := LAND.safe_point(marker, 2)
		_check(LAND.contains(marker, 2) and LAND.contains(safe, 2) and safe.distance_to(marker) < 0.06,
			"The restored marker is a safe standing place at %s" % marker)
		_check(not LAND.contains(marker, 1), "The marker stays closed before restoration")
	var land := LAND.new()
	root.add_child(land)
	land.setup()
	await physics_frame
	await physics_frame
	var gate_a := Vector3(48.4, 3.0, -41.5)
	var gate_b := Vector3(48.95, 3.0, -41.5)
	_check(not _ray(land, gate_a, gate_b).is_empty(), "The original field gate blocks entry before restoration")
	var marker: Vector3 = LAND.resident()
	_check(_ray(land, marker + Vector3.UP * 1.5, marker - Vector3.UP * 0.8).is_empty(),
		"The fern-bank floor is inactive before restoration")
	land.advance(0.2, 8.0, 0, 2)
	await process_frame
	await physics_frame
	await physics_frame
	_check(_ray(land, gate_a, gate_b).is_empty(), "The original gate opens at restoration two")
	var seam_a := Vector3(56.65, 2.72, -37.55)
	var seam_b := Vector3(57.35, 2.72, -37.55)
	_check(_ray(land, seam_a, seam_b).is_empty(), "The field lip leaves a clear branch opening")
	_check(not _ray(land, Vector3(56.8, 2.75, -35.4), Vector3(57.4, 2.75, -35.4)).is_empty(),
		"The field seat still has a physical edge")
	var last_height := -INF
	var floor_ok := true
	var walk_ok := true
	var return_ok := true
	for i in BANK.PATH.size() - 1:
		var a: Vector2 = BANK.PATH[i]
		var b: Vector2 = BANK.PATH[i + 1]
		for j in 8:
			var q := a.lerp(b, float(j) / 8.0)
			var p := Vector3(q.x, BANK.height_at(q) + 0.04, q.y)
			walk_ok = walk_ok and LAND.contains(p, 2) and not LAND.contains(p, 1)
			var hit := _ray(land, p + Vector3.UP * 0.7, p - Vector3.UP * 0.7)
			floor_ok = floor_ok and not hit.is_empty()
			if not hit.is_empty():
				floor_ok = floor_ok and absf(float(hit.position.y) - (p.y - 0.04)) < 0.07
			if is_finite(last_height):
				floor_ok = floor_ok and absf(p.y - last_height) < 0.30
			last_height = p.y
			var safe := LAND.safe_point(p, 2)
			return_ok = return_ok and LAND.contains(safe, 2) and Vector2(safe.x, safe.z).distance_to(q) < 0.03
	for i in range(BANK.PATH.size() - 1, 0, -1):
		var a: Vector2 = BANK.PATH[i]
		var b: Vector2 = BANK.PATH[i - 1]
		for j in 8:
			var q := a.lerp(b, float(j) / 8.0)
			var p := Vector3(q.x, BANK.height_at(q) + 0.04, q.y)
			return_ok = return_ok and LAND.contains(p, 2) and LAND.contains(LAND.safe_point(p, 2), 2)
	_check(walk_ok, "The whole branch is walkable after restoration")
	_check(floor_ok, "The walking floor follows the bank without a sudden step")
	_check(return_ok, "The walk and return have safe positions")
	var edge := Vector2(60.5, -37.5)
	var h := BANK.height_at(edge) + 0.45
	_check(not _ray(land, Vector3(edge.x, h, edge.y), Vector3(edge.x, h, edge.y + 1.6)).is_empty(),
		"The branch is physically contained")
	land.advance(0.2, 8.0, 0, 1)
	await process_frame
	await physics_frame
	await physics_frame
	_check(not LAND.contains(marker, 1) and _ray(land, gate_a, gate_b).size() > 0,
		"Restoration can close the field and fern bank again")
	land.free()
	print("GLEN_FERN ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
