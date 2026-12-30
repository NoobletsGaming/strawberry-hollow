extends "res://tests/sandboxed_test.gd"
## Check the raised primary against the bird's projected silhouette from
## path, close handoff and rear-quarter views. No camera or renderer is needed.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const RUFFLE := preload("res://features/hollow/immersion/shelter/ruffle.gd")
const PRIMARY := Vector3(0.004, -0.105, 0.790)
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _project(p: Vector3, eye: Vector3, forward: Vector3, right: Vector3,
		up: Vector3, focal: float) -> Vector2:
	var ray := p - eye
	return Vector2(ray.dot(right), ray.dot(up)) * (focal / maxf(0.001, ray.dot(forward)))


func _margin(point: Vector2, hull: PackedVector2Array) -> float:
	var nearest := INF
	for i in hull.size():
		var a := hull[i]
		var b := hull[(i + 1) % hull.size()]
		if a.distance_squared_to(b) > 0.00000001:
			nearest = minf(nearest, point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b)))
	return -nearest if Geometry2D.is_point_in_polygon(point, hull) else nearest


func _silhouette(bird: WREN) -> PackedVector3Array:
	# Match the skin shader's blended head turn. Sample the shared body surface
	# and include the bill so a projected tip cannot hide over the face.
	var vertices: PackedVector3Array = bird._skin.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var body_to_world: Transform3D = bird.transform * bird._rig.transform * bird._body.transform
	var turn: Basis = bird._head.basis
	var pivot: Vector3 = WREN.HEAD_PIVOT
	var points := PackedVector3Array()
	for i in range(0, vertices.size(), 4):
		var p := vertices[i]
		var weight := smoothstep(-0.22, 0.30, p.y) * (1.0 - smoothstep(-0.04, 0.42, p.z))
		points.append(body_to_world * (pivot + (p - pivot).lerp(turn * (p - pivot), weight)))
	points.append(bird.transform * bird.beak())
	for p: Vector3 in [Vector3(-0.06, 0.08, -0.35), Vector3(0.06, 0.08, -0.35)]:
		points.append(body_to_world * (bird._head.transform * p))
	return points


func _vane(bird: WREN, gesture: RUFFLE) -> void:
	var tip_stable := true
	var hinge_stable := true
	var clear := true
	var turns := false
	var contact := true
	for side: int in [-1, 1]:
		var index := 0 if side < 0 else 1
		var wing: Node3D = bird._wings[index]
		var mesh := bird._wing_surfaces[index].mesh
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for step in 11:
			var amount := float(step) / 10.0
			for shake: float in [-1.0, 0.0, 1.0]:
				gesture.release()
				bird.pose(0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
				var shoulder := wing.position
				var body := bird._body.transform
				var soles: PackedVector3Array = bird.soles()
				var flick := shake * amount
				var prior := Basis(Vector3.UP, float(side) * (1.50 * amount + 0.065 * flick)) * \
					Basis(Vector3.RIGHT, 0.10 * amount - 0.052 * flick) * \
					Basis(Vector3.BACK, float(side) * (1.40 * amount + 0.08 * flick))
				var original_tip: Vector3 = bird._rig.transform * (body * \
					(shoulder + prior * Vector3(float(side) * 0.004, -0.105, 0.790)))
				var tip: Vector3 = gesture.pose(bird, side, amount, shake)
				tip_stable = tip_stable and tip.distance_to(original_tip) < 0.0001
				hinge_stable = hinge_stable and wing.position.is_equal_approx(shoulder)
				contact = contact and bird._body.transform.is_equal_approx(body) and bird.soles() == soles
				if amount == 1.0 and shake == 0.0:
					var vane := Vector3(float(side) * 0.10, 0.02, 0.46)
					turns = turns or (wing.basis * vane).distance_to(prior * vane) > 0.025
				for vertex in vertices:
					var p: Vector3 = wing.transform * vertex
					clear = clear and float(side) * p.x > 0.12 and (body * p).y > 0.45
	_check(tip_stable, "The drip follows the primary at every cover and shake")
	_check(hinge_stable and contact, "The shoulder, body and planted feet remain unchanged")
	_check(turns, "The vane turns around the fixed primary axis")
	_check(clear, "Both wings stay on their own side and clear the perch")
	gesture.release()


func _run() -> void:
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(0)
	var gesture := RUFFLE.new()
	var gains := 0.0
	var samples := 0
	var worst_gain := INF
	var worst_margin := INF
	var attached := true
	for side: int in [1, -1]:
		var pos := Vector3(-1.04 * side, 0.45 if side == 1 else 0.68, -0.049 * side)
		bird.position = pos
		bird.rotation = Vector3(0, -0.67 * side, 0)
		# The path camera looks across the scene. These coordinates are in bank
		# space, from the phone capture, with small off-axis variations.
		var path_eye := Vector3(-0.02698, 1.133516, -5.31324)
		var path_aim := Vector3(-0.449065, -0.129634, 0.884045).normalized()
		var views := [
			[path_eye, path_eye + path_aim * 5.3],
			[path_eye + Vector3(-0.55, 0.08, 0), path_eye + Vector3(-0.55, 0.08, 0) + path_aim.rotated(Vector3.UP, -0.10) * 5.3],
			[path_eye + Vector3(0.55, 0.08, 0), path_eye + Vector3(0.55, 0.08, 0) + path_aim.rotated(Vector3.UP, 0.10) * 5.3],
			[Vector3(0.4, 1.8, -3.87), Vector3(0, 1.05, 0)],
			[pos + Vector3(0.83 * side, 1.70, -2.36), pos + Vector3(0, 0.73, 0)],
			[pos + Vector3(1.66 * side, 1.75, 1.46), pos + Vector3(0, 0.73, 0)],
		]
		for gaze: float in [0.0, 0.31, 0.55]:
			bird.pose(0.0, -side * gaze, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
			var outline := _silhouette(bird)
			var wing: Node3D = bird._wings[0 if side < 0 else 1]
			var shoulder := wing.position
			for shake: float in [-1.0, 0.0, 1.0]:
				var tip: Vector3 = gesture.pose(bird, side, 1.0, shake)
				attached = attached and wing.position.is_equal_approx(shoulder)
				var old_basis := Basis(Vector3.UP, side * (0.92 + 0.085 * shake)) * \
					Basis(Vector3.RIGHT, -0.34 - 0.072 * shake) * \
					Basis(Vector3.BACK, side * (0.72 + 0.08 * shake))
				var old_local: Vector3 = bird._rig.transform * (bird._body.transform *
					(shoulder + old_basis * Vector3(side * PRIMARY.x, PRIMARY.y, PRIMARY.z)))
				var old_world: Vector3 = bird.transform * old_local
				var new_world: Vector3 = bird.transform * tip
				for view: Array in views:
					var eye: Vector3 = view[0]
					var target: Vector3 = view[1]
					var forward := (target - eye).normalized()
					var right := forward.cross(Vector3.UP).normalized()
					var up := right.cross(forward).normalized()
					var focal := eye.distance_to(target)
					var projected := PackedVector2Array()
					for p in outline:
						projected.append(_project(p, eye, forward, right, up, focal))
					var hull := Geometry2D.convex_hull(projected)
					var before := _margin(_project(old_world, eye, forward, right, up, focal), hull)
					var after := _margin(_project(new_world, eye, forward, right, up, focal), hull)
					var gain := after - before
					gains += gain
					samples += 1
					worst_gain = minf(worst_gain, gain)
					worst_margin = minf(worst_margin, after)
	_check(attached, "The shoulder remains at its original hinge")
	_check(samples > 0 and gains / samples > 0.09, "The tip gains projected separation from the body and bill")
	_check(worst_gain > 0.0 and worst_margin > -0.045, "The bead remains clear across the sampled views and flicks")
	gesture.release()
	_vane(bird,gesture)
	bird.free()
	await process_frame
	quit(1 if failures else 0)
