extends "res://tests/sandboxed_test.gd"
## The living strip follows the ridge and stays clear of the stone and skiff.

const WICK := preload("res://features/hollow/glen/rain/wick.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)

## Conservative skiff rim in the channel's horizontal plane.
func _skiff(side: int, t: float) -> PackedVector2Array:
	var p: Vector3 = RILL.channel_point(side, t)
	var a: Vector3 = RILL.channel_point(side, maxf(0.0, t - 0.001))
	var b: Vector3 = RILL.channel_point(side, minf(1.0, t + 0.001))
	var forward := b - a
	forward.y = 0.0
	forward = forward.normalized()
	var right := Vector3.UP.cross(forward).normalized()
	var poly := PackedVector2Array()
	for corner: Vector2 in [Vector2(0, 0.295), Vector2(0.185, 0.170), Vector2(0.185, -0.180),
			Vector2(0, -0.295), Vector2(-0.185, -0.180), Vector2(-0.185, 0.170)]:
		var at := p + right * corner.x + forward * corner.y
		poly.append(Vector2(at.x, at.z))
	return poly

func _run() -> void:
	var wick := WICK.new()
	var other := WICK.new()
	root.add_child(wick)
	root.add_child(other)
	wick.present(0.5, 0.7, -1, 2)
	wick.setup()
	other.setup()
	wick.setup()
	_check(wick.get_child_count() == 1 and wick._draw.mesh == other._draw.mesh
		and wick._surface != other._surface, "The mesh is shared and setup is idempotent")
	_check(wick._surface.get_shader_parameter(&"direction") == -1
		and wick._surface.get_shader_parameter(&"season") == 2, "Wet direction and season are per instance")
	var grip: Transform3D = wick.grip_pose()
	_check(grip.origin.is_finite() and absf(grip.basis.determinant() - 1.0) < 0.001,
		"The rolled strip has an unmirrored hand frame")
	var rolled_tip: Vector3 = wick.tip()
	wick.present(1.0, 1.0, 1, 0)
	var open_tip: Vector3 = wick.tip()
	var end_frame: Transform3D = WICK._frame(1.0, 1.0)
	_check(open_tip.distance_to(rolled_tip) > 0.1 and open_tip.distance_to(end_frame * Vector3(0, 0, 0.007)) < 0.00001
		and end_frame.origin.distance_to(WICK.KNOTS[7]) < 0.00001,
		"The free tip reaches the other rill after unrolling")
	wick.advance(0.2, 8.0)
	var phase: float = wick._phase
	wick.advance(INF, NAN)
	wick.present(NAN, INF, 9, 99)
	_check(phase == wick._phase and wick._unfold == 0.0 and wick._wet == 0.0
		and wick._direction == 1 and wick._season == 3, "Invalid inputs are bounded")
	var hulls: Array[PackedVector2Array] = []
	for side: int in [RILL.LEFT, RILL.RIGHT]:
		for i in 29:
			hulls.append(_skiff(side, 0.29 + float(i) * 0.025))
	var min_stone := INF
	var min_hull := INF
	var in_bounds := true
	var box: AABB = wick.bounds()
	var centre := Vector2(RILL.STONE_CENTRE.x, RILL.STONE_CENTRE.z)
	for i in 11:
		var f := float(i) / 10.0
		for j in 41:
			var s := float(j) / 40.0
			var frame: Transform3D = WICK._frame(s, f)
			for u: float in [-1.2, 0.0, 1.2]:
				for h: float in [-0.018, 0.05]:
					var local: Vector3 = frame * Vector3(0, u * WICK._width(s), WICK._height_at(s, f, h))
					in_bounds = in_bounds and box.has_point(local)
					var at: Vector3 = RILL.WICK_BASIN + local
					var p := Vector2(at.x, at.z)
					min_stone = minf(min_stone, p.distance_to(centre))
					for poly: PackedVector2Array in hulls:
						if Geometry2D.is_point_in_polygon(p, poly):
							min_hull = 0.0
						for k in poly.size():
							var near := Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % poly.size()])
							min_hull = minf(min_hull, p.distance_to(near))
	_check(in_bounds, "The rolled and laid envelopes remain inside the local bounds")
	_check(min_stone > 0.439, "The strip clears the stone's full rotational envelope")
	_check(min_hull > 0.005, "The strip clears either skiff path from t=0.29")
	wick.free()
	other.free()
	quit(1 if failures else 0)
