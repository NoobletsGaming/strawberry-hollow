extends "res://tests/sandboxed_test.gd"
## The work corner is a static prop assembly. Its two approaches and its
## mounting frames use the same route coordinates as the Reach terrain.

const BANK := preload("res://features/hollow/glen/land/workbank.gd")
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

func _frame_ok(frame: Transform3D) -> bool:
	return frame.origin.is_finite() and frame.basis.x.is_finite() and frame.basis.y.is_finite() and \
		frame.basis.z.is_finite() and absf(frame.basis.determinant() - 1.0) < 0.001

func _walk(route: PackedVector3Array, label: String) -> void:
	var inverse := BANK.site_frame().affine_inverse()
	for j in route.size() - 1:
		var a := route[j]
		var b := route[j + 1]
		var steps := maxi(1, ceili(_xz(a).distance_to(_xz(b)) / 0.06))
		for k in steps + 1:
			var p := a.lerp(b, float(k) / steps)
			if not _check(MAP.contains(p, true, false, false), "%s is on the bank %d/%d" % [label, j, k]):
				continue
			var local: Vector3 = inverse * p
			var dx := maxf(0.0, absf(local.x) - 0.49)
			var dz := maxf(0.0, absf(local.z + 0.015) - 0.209)
			_check(Vector2(dx, dz).length() > 0.34, "%s clears the bench %d/%d" % [label, j, k])
			for seat in 2:
				_check(_xz(p).distance_to(_xz(BANK.seat_mount(seat).origin)) > 0.57,
					"%s clears shell %d at %d/%d" % [label, seat, j, k])
			_check(_xz(p).distance_to(_xz(BANK.visitor_mount().origin)) > 0.50,
				"%s leaves the visitor strip clear %d/%d" % [label, j, k])

func _run() -> void:
	var player := BANK.player_mount()
	var press := BANK.press_mount()
	_check(_frame_ok(player) and _frame_ok(press), "player and press frames are rigid")
	_check(absf(press.origin.y - player.origin.y - 0.42) < 0.001, "press is 0.42 m above the player ground")
	var ahead := press.affine_inverse() * player.origin
	_check(ahead.distance_to(Vector3(0, -0.42, 0.55)) < 0.001, "player is 0.55 m in front of the press")
	var centre := BANK.site_frame()
	for seat in 2:
		var at := BANK.seat_mount(seat)
		_check(_frame_ok(at), "shell seat frame %d" % seat)
		_check((-at.basis.z).dot((Vector3(centre.origin.x, at.origin.y, centre.origin.z) - at.origin).normalized()) > 0.999,
			"shell seat faces the bench %d" % seat)
	var visitor := BANK.visitor_mount()
	_check(_frame_ok(visitor) and MAP.contains(visitor.origin, true, false, false), "visitor has a bank stance")
	var lane := BANK.visitor_lane()
	_check(lane[-1].is_equal_approx(visitor.origin), "visitor lane ends at its mount")
	for p: Vector3 in lane:
		_check(MAP.contains(p, true, false, false), "visitor lane stays on the bank")
	for path in 2:
		var route := BANK.approach(path)
		_check(route[-1].is_equal_approx(player.origin), "approach ends at player %d" % path)
		_walk(route, "approach %d" % path)
	var lowest := INF
	var highest := -INF
	for x: float in [-0.22, 0.0, 0.22]:
		for z: float in [-0.22, 0.0, 0.22]:
			var p := _xz(player.origin) + Vector2(x, z)
			lowest = minf(lowest, MAP.floor_y(p))
			highest = maxf(highest, MAP.floor_y(p))
	_check(highest - lowest < 0.09, "player stance is sufficiently level")
	var bank := BANK.new()
	root.add_child(bank)
	bank.set_awning_rolled(true)
	bank.setup()
	var count := bank.get_child_count()
	bank.setup()
	_check(bank.get_child_count() == count, "setup is idempotent")
	_check(not bank._open_roof.visible and bank._rolled_roof.visible, "rolled roof is visible")
	bank.set_awning_rolled(false)
	_check(bank._open_roof.visible and not bank._rolled_roof.visible, "woven roof can be reopened")
	var shapes := bank.find_children("*", "CollisionShape3D", true, false)
	_check(shapes.size() == 11, "only bench, seats and posts have collision")
	var prop := Node3D.new()
	_check(bank.mount_press(prop), "a caller-owned press mounts")
	_check(prop.global_transform.is_equal_approx(press), "press mounts exactly on the bare bench")
	bank.set_press_parked(true)
	_check(not prop.visible and prop.process_mode == Node.PROCESS_MODE_DISABLED, "parked press does no engine work")
	bank.set_press_parked(false)
	_check(prop.visible, "press can be unparked")
	_check(bank.unmount_press() == prop and prop.get_parent() == null, "press can be reused elsewhere")
	prop.free()
	bank.free()
	print("Workbank checks ", checks, " with ", failures, " failures")
	quit(1 if failures else 0)
