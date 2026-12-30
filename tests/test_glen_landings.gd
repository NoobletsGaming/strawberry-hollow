extends "res://tests/sandboxed_test.gd"
## The landings release in the water, while the boat and both banks stay clear.

const LAND := preload("res://features/hollow/glen/rain/landings.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")
const BOAT_HALF := Vector2(0.185, 0.295)

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _axis(frame: Transform3D, i: int) -> Vector2:
	return _xz(frame.basis.x if i == 0 else frame.basis.z)

func _radius(frame: Transform3D, half: Vector2, axis: Vector2) -> float:
	return absf(axis.dot(_axis(frame, 0))) * half.x + absf(axis.dot(_axis(frame, 1))) * half.y

func _separate(a: Transform3D, ah: Vector2, b: Transform3D, bh: Vector2) -> bool:
	var d := _xz(b.origin - a.origin)
	for raw: Vector2 in [_axis(a, 0), _axis(a, 1), _axis(b, 0), _axis(b, 1)]:
		var axis := raw.normalized()
		if absf(d.dot(axis)) > _radius(a, ah, axis) + _radius(b, bh, axis):
			return true
	return false

func _in_box(p: Vector3, frame: Transform3D, half: Vector2, margin: float) -> bool:
	var d := _xz(p - frame.origin)
	var x := absf(d.dot(_axis(frame, 0).normalized()))
	var z := absf(d.dot(_axis(frame, 1).normalized()))
	return x <= half.x + margin and z <= half.y + margin

func _boat_frames(side: int, level: float) -> Array[Transform3D]:
	var frames: Array[Transform3D] = []
	for j in 25:
		frames.append(RILL.channel_pose(side, lerpf(0.18, 1.0, float(j)/24.0), level))
	var marks: Array[Vector3] = [RILL.channel_surface(side, 1.0, level),
		RILL.water_mark(side, level), LAND.boat_turn(side, level)]
	for i in marks.size()-1:
		var a := marks[i]
		var b := marks[i+1]
		var facing := b-a
		facing.y = 0.0
		var basis := Basis.looking_at(facing.normalized(), Vector3.UP)
		for j in 9:
			frames.append(Transform3D(basis, a.lerp(b, float(j)/8.0)))
	return frames

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var land := LAND.new()
	root.add_child(land)
	land.setup(rill)
	var count := land.get_child_count()
	land.setup(rill)
	_check(land.get_child_count() == count, "Setup is idempotent")
	_check(land.find_children("*", "CollisionObject3D", true, false).is_empty(), "Art adds no collision")
	_check(not land.is_processing() and not land.is_physics_processing(), "Caller owns time")
	_check(is_zero_approx(LAND.release(0.55)), "Pegs hold before anticipation")
	_check(LAND.release(0.62) > 0.0 and LAND.release(0.62) < 1.0, "Release is smooth")
	_check(is_equal_approx(LAND.release(LAND.LIFT), 1.0), "Pegs clear by four sixths")
	_check(is_zero_approx(LAND._shoulder_roll(0.0)) and
		is_equal_approx(LAND._shoulder_roll(1.0), 1.0), "Shoulders join crown and ground")
	for j in range(1, 101):
		var a := LAND._shoulder_roll(float(j-1)/100.0)
		var b := LAND._shoulder_roll(float(j)/100.0)
		_check(b >= a and b-a <= 0.0122, "Shoulder fall stays smooth")
	for side: int in [LAND.LEFT, LAND.RIGHT]:
		# Test the actual rolled surface and the three buried toe rows, not the
		# nominal crown alone. The same samples are used at every growth level.
		var bank_samples := PackedVector3Array()
		for j in LAND.SHAPE_ALONG+1:
			var t := float(j)/float(LAND.SHAPE_ALONG)
			for k in LAND.SHAPE_ACROSS+1:
				var u := 2.0*float(k)/float(LAND.SHAPE_ACROSS)-1.0
				var p := land.shape_sample(side, t, u)
				_check(p.distance_to(land.shape_surface(side, t, u)) < 0.0001,
					"Sample agrees with the rendered vertex")
				if k == 0 or k == LAND.SHAPE_ACROSS:
					_check(p.y <= land._support(_xz(p))-0.012, "Shoulder enters the ground")
				if k%2 == 0:
					bank_samples.append(p)
		for end in 2:
			for row in range(1, 4):
				for k in range(0, LAND.SHAPE_ACROSS+1, 2):
					var u := 2.0*float(k)/float(LAND.SHAPE_ACROSS)-1.0
					var p := land.shape_end(side, end, u, float(row)/3.0)
					bank_samples.append(p)
					if row == 3:
						_check(p.y <= land._support(_xz(p))-0.012, "Toe ends below ground")
		for level: float in [0.0, 0.55, 0.62, LAND.LIFT, 0.85, 1.0]:
			land.present(level, level, 0.0, 0.0)
			var frame := land.landing_pose(side)
			_check(absf(frame.basis.determinant()-1.0) < 0.001, "Landing frame is rigid")
			if level < LAND.RELEASE_START:
				_check(frame.origin.is_equal_approx(LAND.held_centre(side)), "Held on the pegs")
			if level >= LAND.LIFT:
				var water := RILL.water_mark(side, level).y
				_check(absf(frame.origin.y-water) < 0.018, "Free landing follows its water level")
			var approach := land.frog_approach(side)
			var step := land.frog_step(side)
			var stump := land.frog_stump(side)
			_check(approach.y == RILL.water_mark(side, level).y, "Frog approaches on the water")
			_check(rill.surface_height(_xz(approach)) < approach.y-0.02, "Frog approach is wet")
			_check(stump.y > step.y+0.07, "The stump is a distinct step")
			var boats := _boat_frames(side, level)
			for time: float in [0.0, 1.0, 3.0, 7.0]:
				var raft := LAND._raft_pose(side, level, time)
				for boat: Transform3D in boats:
					_check(_separate(raft, LAND.RAFT_HALF, boat, BOAT_HALF + Vector2.ONE*0.005),
						"Boat clears the moving landing")
				for j in 2:
					_check(not _in_box(LAND.peg_mark(side, j), raft, LAND.RAFT_HALF, 0.023),
						"Landing clears its fixed pegs")
			var raft_samples: Array[Transform3D] = []
			for time: float in [0.0, 3.0]:
				raft_samples.append(LAND._raft_pose(side, level, time))
			for growth: float in [0.25, 0.5, 0.75, 1.0]:
				for p: Vector3 in bank_samples:
					var q := LAND.shape_anchor(side).lerp(p, growth)
					for boat: Transform3D in boats:
						_check(not _in_box(q, boat, BOAT_HALF, 0.030*growth), "Boat clears the shaped bank")
					for raft: Transform3D in raft_samples:
						_check(not _in_box(q, raft, LAND.RAFT_HALF, 0.010*growth), "Raft clears the shaped bank")
				for slot in 2:
					var helper := land.helper_pose(side, slot, growth)
					_check(helper.origin.is_finite() and absf(helper.basis.determinant()-1.0) < 0.001,
						"Helper frame is finite and rigid")
					_check(helper.origin.y >= rill.surface_height(_xz(helper.origin))+0.017,
						"Helpers stand on the bank")
		# The full-length centreline crosses above the pool rim and enters water.
		for t: float in [0.4, 0.6, 0.8]:
			var top := land.shape_sample(side, t, 0.0)
			_check(top.y > rill.surface_height(_xz(top)) + 0.005, "Bank crest clears the carved rim")
		var tip := LAND.shape_tip(side, 1.0)
		_check(rill.surface_height(_xz(tip)) < RILL.water_mark(side, 0.0).y, "Bank tip reaches the water")
		_check(tip.y < RILL.water_mark(side, 1.0).y, "Bank tip submerges at high water")
	land.present(0.0, 1.0, 0.0, 1.0)
	var beach := land.get_node("SandBeach") as MeshInstance3D
	var wick := land.get_node("NurseryWick") as MeshInstance3D
	_check(not beach.visible and wick.visible, "Bank shaping is independent")
	var mat := wick.material_override as ShaderMaterial
	_check(is_equal_approx(float(mat.get_shader_parameter(&"growth")), 1.0), "Wick reaches full length")
	land.advance(0.2, 10.0)
	land.present(0.0, 0.0, 0.0, 0.0)
	_check(not beach.visible and not wick.visible, "Both banks reverse to the original state")
	# The small timber bevels, ties and fastenings all move with the
	# landing. Include them in the space reserved by the navigation tests.
	var deck := LAND._raft_mesh().surface_get_arrays(0)
	var boards: PackedVector3Array = deck[Mesh.ARRAY_VERTEX]
	var nrm: PackedVector3Array = deck[Mesh.ARRAY_NORMAL]
	var kind: PackedVector2Array = deck[Mesh.ARRAY_TEX_UV2]
	var inside := true
	var cords := 0
	var corners := 0
	var seat := 0.0
	for i in boards.size():
		var v := boards[i]
		inside = inside and v.is_finite() and nrm[i].is_finite() and nrm[i].length_squared()>.99 \
			and absf(v.x)<=LAND.RAFT_HALF.x and absf(v.z)<=LAND.RAFT_HALF.y
		seat = maxf(seat,v.y)
		cords += int(absf(kind[i].x-3.0)<.01)
		corners += int(absf(kind[i].x-.25)<.01)
	_check(inside and cords>500 and corners>400,"Curved willow, crossbars and twine fit the original mooring")
	_check(absf(seat-.138)<.0001,"Cut top still meets the frog's paws")
	var triangles := 0
	for item: Node in land.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (item as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var n: int = indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()
			triangles += int(float(n)/3.0)
	_check(triangles < 25000, "Landings stay within the mesh budget")
	land.free()
	rill.free()
	print("Landing checks ", checks, " failures ", failures, " triangles ", triangles)
	quit(1 if failures else 0)
