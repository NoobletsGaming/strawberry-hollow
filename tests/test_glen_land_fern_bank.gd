extends "res://tests/sandboxed_test.gd"
## The new bank is accessible only after restoration and joins the old walk.
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")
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

func _ray(bank: Node3D, a: Vector3, b: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(a, b)
	return not bank.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()

func _run() -> void:
	_check(LAND.contains(BANK.entry(), 2), "The entrance overlaps the field walk")
	_check(BANK.opens_field_edge(Vector2(57.0, -37.55)), "The field edge opens at the join")
	_check(not BANK.opens_field_edge(Vector2(57.0, -35.4)), "The seat edge remains intact")
	for xz: Vector2 in [Vector2(56.1, -37.2), Vector2(58.6, -38.2), Vector2(60.5, -37.5),
			Vector2(62.3, -37.1), Vector2(64.4, -37.5)]:
		var p := Vector3(xz.x, BANK.height_at(xz), xz.y)
		_check(BANK.contains(p, 2) and not BANK.contains(p, 1), "Walk unlock at %s" % xz)
		var safe: Vector3 = BANK.safe_point(p + Vector3(0, 6, 3), 2)
		_check(BANK.contains(safe, 2) and safe.is_finite(), "Recovery stays on the walk at %s" % xz)
	_check(BANK.contains(BANK.resident(), 2) and BANK.contains(BANK.feeding(), 2), "The pocket has room for both markers")
	_check(not BANK.contains(Vector3(60.5, 2.2, -40.5), 2), "The outer bank is not walkable")
	_check(BANK.safe_point(Vector3.INF, 2).is_equal_approx(BANK.entry()), "Invalid positions return to the entrance")
	var bank := BANK.new()
	root.add_child(bank)
	bank.setup()
	var n: int = bank.get_child_count()
	bank.setup()
	_check(n > 0 and n == bank.get_child_count(), "Setup is idempotent")
	bank.advance(0.0, 8.0, 0, 1)
	_check(not bank.visible and bank._body.collision_layer == 0, "The unopened bank is inactive")
	bank.advance(0.0, 8.0, 0, 2)
	await physics_frame
	await physics_frame
	_check(bank.visible and bank._body.collision_layer == 1, "Restoration opens the bank")
	for p: Vector3 in [BANK.entry(), BANK.resident(), BANK.feeding()]:
		_check(_ray(bank, p + Vector3.UP * 2.0, p - Vector3.UP), "Walking surface at %s" % p)
	var q := Vector2(60.5, -37.5)
	var y: float = BANK.height_at(q) + 0.45
	_check(_ray(bank, Vector3(q.x, y, q.y), Vector3(q.x, y, q.y + 1.7)), "The bank contains the walk")
	bank.advance(0.0, 8.0, 3, 1)
	_check(not bank.visible and bank._body.collision_layer == 0, "Closing disables the bank again")
	bank.free()
	print("GLEN_FERN_BANK ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
