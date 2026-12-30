extends "res://tests/sandboxed_test.gd"
## Route, pickup, restoration and no-collision checks for the stormfall bed.

const DRIFT := preload("res://features/hollow/glen/land/stormfall.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)
	return ok

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _rigid(frame: Transform3D) -> bool:
	return frame.origin.is_finite() and frame.basis.x.is_finite() and frame.basis.y.is_finite() and \
		frame.basis.z.is_finite() and absf(frame.basis.determinant() - 1.0) < 0.001

func _run() -> void:
	var item := DRIFT.item_pose()
	var stance := DRIFT.stance()
	_check(_rigid(item) and _rigid(stance), "item and stance have rigid frames")
	_check(MAP.contains(stance.origin, true, false, false), "stance is walkable without either bridge")
	var ends := MAP.bridge_ends(0)
	var shore := _xz(ends[0]) + Vector2(-0.48, 0.45)
	var from_shore := _xz(item.origin).distance_to(shore)
	_check(from_shore >= 4.0 and from_shore <= 7.0, "board is within reach of the timber shore")
	_check(MAP.trail_distance(_xz(item.origin)) > 2.35, "wrack lies outside the existing walk")
	for j in DRIFT.approach().size() - 1:
		var path := DRIFT.approach()
		var a := path[j]
		var b := path[j + 1]
		var steps := maxi(1, ceili(_xz(a).distance_to(_xz(b)) / 0.05))
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			_check(MAP.contains(p, true, false, false), "approach remains on the west bank %d/%d" % [j, k])
			for tree: Vector2 in MAP.OLD_TREES + MAP.TREES:
				_check(_xz(p).distance_to(tree) > 2.10, "approach clears trunks %d/%d" % [j, k])
	var grips := DRIFT.grips(item)
	_check(grips.size() == 2 and absf(grips[0].distance_to(grips[1]) - 0.26) < 0.001, "two close hand contacts")
	for hand in 2:
		var target := DRIFT.hand_target(item, hand)
		_check(_rigid(target) and target.origin.is_equal_approx(grips[hand]), "grip frame %d" % hand)
		_check(stance.origin.distance_to(target.origin) < 1.4, "hand can reach with a crouch %d" % hand)
	var moved := item.translated(Vector3.UP * 0.35)
	_check((DRIFT.hand_target(moved, 0).origin - grips[0]).is_equal_approx(Vector3.UP * 0.35), "grips follow a lifted board")
	for phase in 2:
		var camera := DRIFT.camera_mark(phase)
		_check(_rigid(camera), "camera frame %d" % phase)
		var aim := item * (Vector3(0.0, 0.04, 0.29) if phase == 0 else Vector3(0.0, 0.10, 0.0))
		_check((-camera.basis.z).dot((aim - camera.origin).normalized()) > 0.999, "camera aims at the bed %d" % phase)
	var drift := DRIFT.new()
	root.add_child(drift)
	drift.set_regrowth(1.0)
	drift.set_highlight(true)
	drift.setup()
	var count := drift.get_child_count()
	drift.setup()
	_check(drift.get_child_count() == count, "setup is idempotent")
	_check(drift.find_children("*", "CollisionObject3D", true, false).is_empty(), "no blocking collision")
	_check(drift.find_children("*", "CollisionShape3D", true, false).is_empty(), "no collision shapes")
	_check(not drift.is_processing() and not drift.is_physics_processing(), "no frame processing")
	_check(drift.item_node().visible and drift._glint.visible and not drift._leaves.visible, "initial board and optional glint")
	var bounds := drift.item_node().mesh.get_aabb()
	_check(absf(bounds.size.x - 0.37) < 0.025 and absf(bounds.size.y - 0.11) < 0.003 and \
		absf(bounds.size.z - 1.218) < 0.045, "board matches the first bridge plank")
	drift.place_item(moved)
	_check(drift.item_node().transform.is_equal_approx(moved) and drift._glint.transform.is_equal_approx(moved), "pickup moves the board and glint")
	drift.set_taken(true)
	_check(not drift.item_node().visible and not drift._glint.visible and drift._leaves.visible and drift._shoots.visible,
		"taking the board reveals mature clover")
	drift.set_regrowth(0.0)
	_check(not drift._leaves.visible and not drift._shoots.visible, "first return can remain bare")
	drift.set_regrowth(0.35)
	_check(drift._leaves.visible and drift._shoots.visible, "early growth is visible")
	drift.set_taken(false)
	_check(drift.item_node().visible and drift.item_node().transform.is_equal_approx(item), "reset restores the original board")
	drift.free()
	print("Stormfall checks ", checks, " with ", failures, " failures")
	quit(1 if failures else 0)
