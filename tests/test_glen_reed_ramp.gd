extends "res://tests/sandboxed_test.gd"
## The woven footway reaches either bank without crossing the occupied hull.

const RAMP := preload("res://features/hollow/glen/land/reed_ramp.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const SADDLE := preload("res://features/hollow/glen/blooms/reed_saddle.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)

func _run() -> void:
	var ramp := RAMP.new()
	var saddle := SADDLE.new()
	root.add_child(ramp)
	ramp.setup()
	ramp.setup()
	_check(ramp.get_child_count() == 1 and not ramp.is_processing()
		and not ramp.is_physics_processing(), "One static visual, no per-frame script")
	var draw := ramp.get_node("WovenReedWalk") as MeshInstance3D
	var arrays := draw.mesh.surface_get_arrays(0)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var finite := true
	for p: Vector3 in vertices:
		finite = finite and p.is_finite()
	_check(finite and indices.size() > 0 and indices.size() / 3 < 30000,
		"The shared woven mesh is finite and inexpensive")
	_check(draw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and ramp.find_children("*", "CollisionObject3D", true, false).is_empty(),
		"Footway does not add physics or shadow passes")
	for bank in 2:
		var hull: Transform3D = LANE.pose(float(bank))
		for side: int in [-1, 1]:
			saddle.present(1, side, 1.0)
			var seat: Transform3D = hull * saddle.seat_pose()
			var soles: Array[Vector3] = saddle.soles()
			var sole: Vector3 = hull * ((soles[0]+soles[1])*0.5)
			ramp.present(bank, 1.0, seat)
			var start: Transform3D = ramp.standing(0.0)
			var end: Transform3D = ramp.standing(1.0)
			_check(start.origin.distance_to(LANE.shore_pose(bank).origin) < 0.001,
				"Path begins at the dry shore mark")
			_check(end.origin.distance_to(sole) < 0.001,
				"Path ends on the actual saddle soles")
			var outward := Vector3(seat.basis.z.x, 0.0, seat.basis.z.z).normalized()
			_check(end.basis.z.dot(outward) > 0.999 and end.basis.y.dot(Vector3.UP) > 0.999,
				"The upright standing frame faces out like the seat")
			var previous := start.origin
			var clear_hull := true
			var clear_soil := true
			var smooth_steps := true
			var proper_frames := true
			for i in range(1, 101):
				var frame: Transform3D = ramp.standing(float(i)/100.0)
				var p := frame.origin
				var local: Vector3 = hull.affine_inverse() * p
				if absf(local.z) < 0.92 and absf(local.x) < 0.54:
					clear_hull = false
				var xz := Vector2(p.x, p.z)
				if absf(p.x-LANE.MAP.stream_x(p.z)) > LANE.MAP.stream_width(p.z)+0.50:
					clear_soil = clear_soil and p.y >= LANE.MAP.terrain(xz)-0.025
				smooth_steps = smooth_steps and previous.distance_to(p) < 0.10
				proper_frames = proper_frames and p.is_finite() \
					and absf(frame.basis.determinant()-1.0) < 0.001
				previous = p
			_check(clear_hull and clear_soil, "The route stays outside the hull and above dry soil")
			_check(smooth_steps and proper_frames, "The route supports smooth reversible standing")
			var before: Transform3D = ramp.standing(0.4)
			ramp.present(bank, NAN, seat)
			_check(ramp.standing(0.4).is_equal_approx(before), "Invalid opening preserves the last path")
			ramp.present(bank, 0.0, seat)
			_check(not draw.visible, "Closed footway is hidden")
			ramp.present(bank, 0.5, seat)
			_check(draw.visible, "Growing footway is visible")
	ramp.free()
	saddle.free()
	if failures == 0:
		print("PASS: Glen reed ramp, both banks and both saddle sides")
	quit(1 if failures else 0)
