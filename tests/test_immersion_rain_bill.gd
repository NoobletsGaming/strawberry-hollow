extends "res://tests/sandboxed_test.gd"
## Compare the actual projected feather triangles against the bill silhouette
## at the path camera and nearby angles. This is a conservative overlap test,
## including feathers behind the face. It does not require a renderer.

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


func _project(p: Vector3, eye: Vector3, forward: Vector3, right: Vector3, up: Vector3) -> Vector2:
	var ray := p - eye
	return Vector2(ray.dot(right), ray.dot(up)) * (5.3 / maxf(0.001, ray.dot(forward)))


func _signed_area(poly: PackedVector2Array) -> float:
	var result := 0.0
	for i in poly.size():
		result += poly[i].cross(poly[(i + 1) % poly.size()])
	return result * 0.5


func _clip_area(a: Vector2, b: Vector2, c: Vector2, hull: PackedVector2Array) -> float:
	var poly := PackedVector2Array([a, b, c])
	var winding := 1.0 if _signed_area(hull) >= 0.0 else -1.0
	for i in hull.size():
		if poly.is_empty():
			return 0.0
		var edge_a := hull[i]
		var edge := hull[(i + 1) % hull.size()] - edge_a
		var clipped := PackedVector2Array()
		var previous := poly[poly.size() - 1]
		var previous_d := edge.cross(previous - edge_a) * winding
		for current: Vector2 in poly:
			var current_d := edge.cross(current - edge_a) * winding
			if (previous_d >= 0.0) != (current_d >= 0.0):
				clipped.append(previous.lerp(current, previous_d / (previous_d - current_d)))
			if current_d >= 0.0:
				clipped.append(current)
			previous = current
			previous_d = current_d
		poly = clipped
	return absf(_signed_area(poly)) if poly.size() >= 3 else 0.0


func _bill(bird: WREN, eye: Vector3, forward: Vector3, right: Vector3, up: Vector3) -> PackedVector2Array:
	var points := PackedVector2Array()
	var body_world: Transform3D = bird.transform * bird._rig.transform * bird._body.transform
	# The first head child holds the upper bill. The lower jaw is explicit.
	for joint: Node3D in [bird._head.get_child(0), bird._jaw]:
		var shell := joint.get_child(0) as MeshInstance3D
		var vertices: PackedVector3Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var frame: Transform3D = body_world * bird._head.transform * joint.transform * shell.transform
		for p in vertices:
			points.append(_project(frame * p, eye, forward, right, up))
	return Geometry2D.convex_hull(points)


func _overlap(vertices: PackedVector3Array, indices: PackedInt32Array, frame: Transform3D,
		hull: PackedVector2Array, eye: Vector3, forward: Vector3, right: Vector3, up: Vector3) -> float:
	var projected := PackedVector2Array()
	for p in vertices:
		projected.append(_project(frame * p, eye, forward, right, up))
	var bounds := Rect2(hull[0], Vector2.ZERO)
	for p in hull:
		bounds = bounds.expand(p)
	var area := 0.0
	for i in range(0, indices.size(), 3):
		var a := projected[indices[i]]
		var b := projected[indices[i + 1]]
		var c := projected[indices[i + 2]]
		var tri_bounds := Rect2(a, Vector2.ZERO).expand(b).expand(c)
		if tri_bounds.intersects(bounds, true):
			area += _clip_area(a, b, c, hull)
	return area / maxf(0.00000001, absf(_signed_area(hull)))


func _run() -> void:
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(0)
	var gesture := RUFFLE.new()
	var old_sum := 0.0
	var new_sum := 0.0
	var old_open := 0.0
	var new_open := 0.0
	var worst_excess := 0.0
	var tip_error := 0.0
	var path_eye := Vector3(-0.02698, 1.133516, -5.31324)
	var path_aim := Vector3(-0.449065, -0.129634, 0.884045).normalized()
	var poses := [Vector2(0, 0), Vector2(0.25, -1), Vector2(0.25, 1),
		Vector2(0.5, -1), Vector2(0.5, 1), Vector2(0.75, -1), Vector2(0.75, 1),
		Vector2(1, -1), Vector2(1, 0), Vector2(1, 1)]
	for side: int in [1, -1]:
		var wing: Node3D = bird._wings[0 if side < 0 else 1]
		var surface: MeshInstance3D = bird._wing_surfaces[0 if side < 0 else 1]
		var arrays := surface.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		bird.position = Vector3(-1.04 * side, 0.45 if side == 1 else 0.68, -0.049 * side)
		bird.rotation = Vector3(0, -0.67 * side, 0)
		for gaze: float in [0.0, 0.31, 0.55]:
			gesture.release()
			bird.pose(0, -side * gaze, 0, 0, 0, 0, 0, 0, 0)
			var body_world: Transform3D = bird.transform * bird._rig.transform * bird._body.transform
			for camera: int in [-1, 0, 1]:
				var eye := path_eye + Vector3(camera * 0.55, absf(camera) * 0.08, 0)
				var forward := path_aim.rotated(Vector3.UP, camera * 0.10).normalized()
				var right := forward.cross(Vector3.UP).normalized()
				var up := right.cross(forward).normalized()
				var hull := _bill(bird, eye, forward, right, up)
				for pose: Vector2 in poses:
					gesture.release()
					var amount := pose.x
					var flick := pose.y * amount
					var axis := Vector3(float(side) * 0.004, -0.105, 0.790).normalized()
					# Previously mounted pose, including its axial vane turn.
					var old_basis := Basis(Vector3.UP, side * (1.30 * amount + 0.065 * flick)) * \
						Basis(Vector3.RIGHT, -0.18 * amount - 0.052 * flick) * \
						Basis(Vector3.BACK, side * (0.72 * amount + 0.08 * flick)) * \
						Basis(axis, side * (-0.38 * amount - 0.045 * flick))
					var old_frame: Transform3D = body_world * Transform3D(old_basis, wing.position)
					var tip: Vector3 = gesture.pose(bird, side, amount, pose.y)
					var actual_tip: Vector3 = bird._rig.transform * (bird._body.transform *
						(wing.transform * Vector3(float(side) * PRIMARY.x, PRIMARY.y, PRIMARY.z)))
					tip_error = maxf(tip_error, tip.distance_to(actual_tip))
					var before := _overlap(vertices, indices, old_frame, hull, eye, forward, right, up)
					var after := _overlap(vertices, indices, body_world * wing.transform, hull, eye, forward, right, up)
					old_sum += before
					new_sum += after
					worst_excess = maxf(worst_excess, after - before)
					if amount == 1.0:
						old_open += before
						new_open += after
	print("BILL projected area ",old_sum," to ",new_sum," open ",old_open," to ",new_open," worst increase ",worst_excess," tip error ",tip_error)
	_check(old_sum > 0.01 and new_sum < old_sum * 0.20, "The moving wing clears the projected bill")
	_check(old_open > 0.01 and new_open < old_open * 0.10, "The open wing stays separate from the bill")
	_check(worst_excess < 0.03, "No sampled transition adds a visible bill overlap")
	_check(tip_error < 0.0001, "The bead still follows the actual primary")
	gesture.release()
	bird.free()
	await process_frame
	quit(1 if failures else 0)
