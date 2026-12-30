extends "res://tests/sandboxed_test.gd"
## The shaped bank settles into the shore without changing either raft.

const LAND := preload("res://features/hollow/glen/rain/landings.gd")
const RILL := preload("res://features/hollow/glen/rain/runnels.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + detail)

func _xz(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

func _in_box(p: Vector3, frame: Transform3D, half: Vector2, margin: float) -> bool:
	var d := _xz(p - frame.origin)
	var x := absf(d.dot(_xz(frame.basis.x).normalized()))
	var z := absf(d.dot(_xz(frame.basis.z).normalized()))
	return x <= half.x + margin and z <= half.y + margin

## Independently reconstruct the top rows in the same order as the mesh.
func _top_rows(land, side: int) -> PackedVector3Array:
	var grid := PackedVector3Array()
	for row in LAND.SHAPE_ALONG+7:
		for j in LAND.SHAPE_ACROSS+1:
			var u := 2.0*float(j)/float(LAND.SHAPE_ACROSS)-1.0
			if row < 3:
				grid.append(land.shape_end(side, 0, u, float(3-row)/3.0))
			elif row <= 3+LAND.SHAPE_ALONG:
				grid.append(land.shape_surface(side, float(row-3)/float(LAND.SHAPE_ALONG), u))
			else:
				grid.append(land.shape_end(side, 1, u, float(row-3-LAND.SHAPE_ALONG)/3.0))
	return grid

## Intersect a vertical line with a triangle after applying the growth pose.
func _hit(p: Vector2, a: Vector3, b: Vector3, c: Vector3) -> float:
	var u := _xz(b-a)
	var v := _xz(c-a)
	var w := p-_xz(a)
	var uu := u.dot(u)
	var uv := u.dot(v)
	var vv := v.dot(v)
	var wu := w.dot(u)
	var wv := w.dot(v)
	var det := uu*vv-uv*uv
	if det < 0.000000000000000001:
		return -INF
	var s := (vv*wu-uv*wv)/det
	var t := (uu*wv-uv*wu)/det
	if s < -0.00001 or t < -0.00001 or s+t > 1.00001:
		return -INF
	return a.y+s*(b.y-a.y)+t*(c.y-a.y)

func _posed_floor(land, side: int, grid: PackedVector3Array, p: Vector2, growth: float) -> float:
	var result: float = land._support(p)
	var anchor := LAND.shape_anchor(side)
	if growth <= 0.00001:
		return result
	for row in LAND.SHAPE_ALONG+6:
		for j in LAND.SHAPE_ACROSS:
			var k := row*(LAND.SHAPE_ACROSS+1)+j
			var a := anchor.lerp(grid[k], growth)
			var b := anchor.lerp(grid[k+1], growth)
			var c := anchor.lerp(grid[k+LAND.SHAPE_ACROSS+1], growth)
			var d := anchor.lerp(grid[k+LAND.SHAPE_ACROSS+2], growth)
			result = maxf(result, maxf(_hit(p, a, b, c), _hit(p, c, b, d)))
	return result

func _helpers(land, side: int) -> void:
	var grid := _top_rows(land, side)
	var min_current := INF
	var min_wider := INF
	for step in 81:
		var growth := float(step)/80.0
		var lead := 1.0-smoothstep(0.17, 0.80, growth)
		for wider in 2:
			var points: Array[Vector3] = []
			for slot in 2:
				var frame: Transform3D = land.helper_pose(side, slot, growth)
				var q := frame.origin
				q.x += float(side)*lead*(0.12 if wider else 0.097)*(1.0 if slot == 1 else -1.0)
				q.z += lead*((0.085 if wider else 0.041) if slot == 1 else (-0.085 if wider else -0.044))
				var expected := _posed_floor(land, side, grid, _xz(q), growth)
				var floor_y: float = land.helper_floor(side, _xz(q), growth)
				_check(absf(floor_y-expected) < 0.0002, "Foot floor follows the posed top and ground")
				# Apply the floor after the lateral lead, as in the proposed caller.
				q.y = floor_y+LAND.SOLE_HEIGHT
				_check(q.y >= expected+0.0178, "The helper does not enter the growing bank")
				points.append(q)
			var separation := _xz(points[0]).distance_to(_xz(points[1]))
			if wider:
				min_wider = minf(min_wider, separation)
			else:
				min_current = minf(min_current, separation)
	_check(min_current > 0.18, "Current lead keeps helper centres apart")
	_check(min_wider > 0.20, "Wider lead preserves at least 20 cm between centres")

func _run() -> void:
	var rill := RILL.new()
	root.add_child(rill)
	rill.setup()
	var land := LAND.new()
	root.add_child(land)
	land.setup(rill)
	var count := land.get_child_count()
	land.setup(rill)
	_check(land.get_child_count() == count, "Setup remains idempotent")
	_check(land.find_children("*", "CollisionObject3D", true, false).is_empty(), "No new collision")
	_check(not land.is_processing() and not land.is_physics_processing(), "The caller owns time")
	for side: int in [LAND.LEFT, LAND.RIGHT]:
		# The outer apron is broader than the original narrow raised strip.
		var t := 0.35
		var outer := 1.0 if side < 0 else -1.0
		var raw := LAND._shape_top(side, t, outer)
		var apron := land.shape_surface(side, t, outer)
		var across := LAND._shape_cross(side, t)
		var extra := absf((apron-raw).dot(across))
		_check(extra > 0.25, "The shoulder spreads onto the shore")
		var crest := land.shape_surface(side, 0.5, 0.0)
		var original := LAND._shape_top(side, 0.5, 0.0)
		_check(crest.y <= original.y+0.006, "The crown settles toward its support")
		_check(land.shape_surface(side, 1.0, 0.0).distance_to(LAND.shape_tip(side, 1.0)) < 0.0001,
			"The wet tip stays at its original mark")
		var sample := PackedVector3Array()
		for i in LAND.SHAPE_ALONG+1:
			var along := float(i)/float(LAND.SHAPE_ALONG)
			for j in LAND.SHAPE_ACROSS+1:
				var u := 2.0*float(j)/float(LAND.SHAPE_ACROSS)-1.0
				var p := land.shape_surface(side, along, u)
				_check(p.is_finite() and p.distance_to(land.shape_sample(side, along, u)) < 0.0001,
					"Samples follow the rendered grid")
				if j == 0 or j == LAND.SHAPE_ACROSS:
					_check(p.y <= land._support(_xz(p))-0.017, "Both shoulders enter the ground")
				if j%4 == 0 and i%2 == 0:
					sample.append(p)
		for end in 2:
			for j in range(0, LAND.SHAPE_ACROSS+1, 2):
				var u := 2.0*float(j)/float(LAND.SHAPE_ACROSS)-1.0
				var toe := land.shape_end(side, end, u, 1.0)
				_check(toe.y <= land._support(_xz(toe))-0.017, "The toe ends below the ground")
		for slot in 2:
			var along := 0.27 if slot == 0 else 0.59
			var u := (0.50 if slot == 0 else 0.43) * outer
			var full := land.shape_sample(side, along, u)
			for growth: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
				var p := land.helper_pose(side, slot, growth)
				var expected := LAND.shape_anchor(side).lerp(full, growth)
				expected.y = land.helper_floor(side, _xz(expected), growth)+0.018
				_check(p.origin.distance_to(expected) < 0.0001 and absf(p.basis.determinant()-1.0)<0.001,
					"Helpers follow their shared shoulder")
		_check(_xz(land.helper_pose(side, 0, 1.0).origin).distance_to(
			_xz(land.helper_pose(side, 1, 1.0).origin)) > 0.24, "The two helpers have separate space")
		_helpers(land, side)
		# Neither the shaped bank nor the helpers may enter the boat's turn or raft.
		for level: float in [0.0, LAND.LIFT, 1.0]:
			var raft := LAND._raft_pose(side, level, 0.0)
			for growth: float in [0.25, 0.5, 0.75, 1.0]:
				for p: Vector3 in sample:
					var q := LAND.shape_anchor(side).lerp(p, growth)
					_check(not _in_box(q, raft, LAND.RAFT_HALF, 0.010*growth), "Raft clears the bank")
					for k in 25:
						var boat := RILL.channel_pose(side, lerpf(0.18, 1.0, float(k)/24.0), level)
						_check(not _in_box(q, boat, Vector2(0.185, 0.295), 0.030*growth),
							"Boat clears the bank")
	land.present(0.0, 1.0, 0.0, 1.0)
	_check(not land.get_node("SandBeach").visible and land.get_node("NurseryWick").visible,
		"Banks remain independently reversible")
	# A reload or reversing the pools must update the wet line, including
	# changes where only the water moves, or only one slope is visible.
	for step in 6:
		var depth := float(step%3)/2.0
		land.present(depth, 1.0-depth, 0.8, 0.6)
		land.advance(.15)
		for i in 2:
			var side := -1 if i == 0 else 1
			var water := RILL.water_mark(side, depth if i == 0 else 1.0-depth)
			var mat: ShaderMaterial = land._shape_mats[i]
			_check(is_equal_approx(mat.get_shader_parameter(&"tide"), water.y), "Wet edge follows its own pool")
			_check(is_equal_approx(mat.get_shader_parameter(&"growth"), 0.8 if i == 0 else 0.6), "Soil stays anchored as water changes")
	var triangles := 0
	for node: Node in land.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (node as MeshInstance3D).mesh
		for i in mesh.get_surface_count():
			var arrays := mesh.surface_get_arrays(i)
			var indices: Variant = arrays[Mesh.ARRAY_INDEX]
			var n: int = indices.size() if indices != null and indices.size() > 0 else arrays[Mesh.ARRAY_VERTEX].size()
			triangles += int(float(n)/3.0)
	_check(triangles < 25000, "The original landing mesh budget holds")
	land.free()
	rill.free()
	print("Rolled banks: ", checks, " checks, ", failures, " failures, ", triangles, " triangles")
	quit(1 if failures else 0)
