extends "res://tests/sandboxed_test.gd"
## Sample the posed head, including its moving tuft, in chassis coordinates.

const RIDE := preload("res://features/act_opening/ride.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const FIT := preload("res://features/act_opening/ride_chibi_fit.gd")
const HEAD := preload("res://features/character/chibi_action_grounding.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _head_top(rig: Skeleton3D, to_car: Transform3D) -> float:
	var head := rig.find_bone("head")
	if head < 0:
		return INF
	var pose := to_car * rig.get_bone_global_pose(head)
	var top := -INF
	for vertex: Vector3 in HEAD.HERO_HEAD_ENVELOPE:
		top = maxf(top, (pose * vertex).y)
	var previous := -1
	for i in range(1, 8):
		var tuft := rig.find_bone("ahoge_%02d" % i)
		if tuft < 0:
			break
		var point: Vector3 = to_car * rig.get_bone_global_pose(tuft).origin
		top = maxf(top, point.y + 0.025 * FIT.SEATED_SCALE)
		if i == 7 and previous >= 0:
			var before: Vector3 = to_car * rig.get_bone_global_pose(previous).origin
			top = maxf(top, (point + (point - before) * 0.7).y + 0.025 * FIT.SEATED_SCALE)
		previous = tuft
	return top

func _run() -> void:
	var ride := RIDE.new()
	ride.automatic = false
	ride.route_curve = ROUTE.make_curve()
	root.add_child(ride)
	var rig := ride._chibi.get_meta("rig") as Skeleton3D
	_check(rig != null, "Native passenger rig exists")
	var highest := -INF
	if rig:
		for i in 101:
			if i > 0:
				ride.advance(0.5)
			# Camera input can vary independently of the passenger pose.
			ride.look_by(Vector2(0.17 if i % 2 == 0 else -0.17, 0.03))
			rig.reset_bone_poses()
			ride.apply_child_pose(rig)
			var to_car := ride.car_frame.affine_inverse() * rig.global_transform
			var top := _head_top(rig, to_car)
			highest = maxf(highest, top)
			_check(top < 1.70, "Crown under the lowest rear roof at %.1fs (%.3f)" % [i * 0.5, top])
			for side: String in ["_l", "_r"]:
				var foot := rig.find_bone("foot" + side)
				var ankle: Vector3 = to_car * rig.get_bone_global_pose(foot).origin
				_check(absf(ankle.y - 0.057 * FIT.SEATED_SCALE - 0.86) < 0.045,
					"Sock remains on the rear cushion at %.1fs" % (i * 0.5))
			var cam := ride.get_node("Vehicle/Camera") as Camera3D
			_check(cam.global_transform.is_finite() and cam.fov > 0, "Camera remains valid")
	print("MOVING DAY maximum crown height ", highest)
	ride.queue_free()
	await process_frame
	var opening: Node = (load("res://levels/act_i/opening.tscn") as PackedScene).instantiate()
	opening.set("automatic", false)
	root.add_child(opening)
	opening.call("advance", 50.05)
	var stage: Node = opening.get("stage")
	var exit_scene = stage.get("ride_exit")
	var runner := opening.get("runner") as Node3D
	var pivot := runner.get_node("VisualPivot") as Node3D
	for t: float in [0.0, 0.6, 1.2, 1.82, 2.05, 2.35, 3.0]:
		exit_scene.place(opening, stage, t)
		var expected := lerpf(1.0, FIT.SEATED_SCALE, 1.0 - smoothstep(1.82, 2.35, t))
		_check(absf(pivot.scale.x - expected) < 0.0001, "Door exit visual size at %.2fs" % t)
	exit_scene.hide_cover()
	_check(pivot.scale.is_equal_approx(Vector3.ONE) and pivot.position.is_zero_approx(),
		"Leaving the cut restores the native standing visual")
	opening.queue_free()
	await process_frame
	print("MOVING DAY HEADROOM ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
