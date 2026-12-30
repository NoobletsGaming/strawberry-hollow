extends "res://tests/sandboxed_test.gd"
## The fitted driver still sits, holds the wheel, sees the road and plants both
## shoes. Standing in the next scene must restore the original rig size.

const RIDE := preload("res://features/act_opening/ride.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const FLOOR_TOP := 0.2175
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

## Select actual skinned shoe vertices rather than the ankle or toe markers.
func _foot_surfaces(actor: Node3D, rig: Skeleton3D) -> Array:
	var result := []
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if not part or not part.mesh or not part.skin or not part.is_visible_in_tree() or part.layers == 0:
			continue
		var skin := part.skin
		var ids := PackedInt32Array()
		var poses: Array[Transform3D] = []
		var sides := PackedInt32Array()
		for bind in skin.get_bind_count():
			var bone := rig.find_bone(String(skin.get_bind_name(bind)))
			if bone < 0:
				bone = skin.get_bind_bone(bind)
			ids.append(bone)
			poses.append(skin.get_bind_pose(bind))
			var name := String(rig.get_bone_name(bone)).to_lower().replace("_", "").replace(".", "") \
				if bone >= 0 and bone < rig.get_bone_count() else ""
			sides.append(0 if name == "footl" else (1 if name == "footr" else -1))
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
					and arrays[Mesh.ARRAY_BONES] is PackedInt32Array
					and arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array):
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty():
				continue
			var stride := roundi(float(bones.size()) / vertices.size())
			if stride != 4 and stride != 8:
				continue
			var selected := [[], []]
			for vertex in vertices.size():
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					if bind >= 0 and bind < sides.size() and sides[bind] >= 0 and weights[slot] > 0.6:
						selected[sides[bind]].append(vertex)
						break
			if not selected[0].is_empty() or not selected[1].is_empty():
				result.append({"vertices": vertices, "bones": bones, "weights": weights,
					"stride": stride, "ids": ids, "poses": poses, "selected": selected})
	return result

func _soles(rig: Skeleton3D, surfaces: Array, to_frame: Transform3D) -> Array[Vector3]:
	var lowest: Array[Vector3] = [Vector3(INF, INF, INF), Vector3(INF, INF, INF)]
	for surface: Dictionary in surfaces:
		var vertices: PackedVector3Array = surface.vertices
		var bones: PackedInt32Array = surface.bones
		var weights: PackedFloat32Array = surface.weights
		var ids: PackedInt32Array = surface.ids
		var poses: Array[Transform3D] = surface.poses
		var stride: int = surface.stride
		var transforms: Array[Transform3D] = []
		for bind in ids.size():
			var bone := ids[bind]
			transforms.append(to_frame * rig.get_bone_global_pose(bone) * poses[bind]
				if bone >= 0 and bone < rig.get_bone_count() else Transform3D.IDENTITY)
		for side in 2:
			for vertex: int in surface.selected[side]:
				var p := Vector3.ZERO
				var total := 0.0
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					var weight := weights[slot]
					if weight <= 0 or bind < 0 or bind >= transforms.size():
						continue
					p += (transforms[bind] * vertices[vertex]) * weight
					total += weight
				if total > 0:
					p /= total
					if p.y < lowest[side].y:
						lowest[side] = p
	return lowest

func _run() -> void:
	var ride := RIDE.new()
	ride.automatic = false
	ride.route_curve = ROUTE.make_curve()
	root.add_child(ride)
	var dad = ride.father
	var rig: Skeleton3D = dad.skeleton
	_check(rig != null, "The driver has a native rig")
	if rig == null:
		ride.queue_free()
		quit(1)
		return
	var surfaces := _foot_surfaces(dad.actor, rig)
	_check(not surfaces.is_empty(), "The driver has visible skinned shoes")
	for t: float in [0.0, 4.0, 12.0, 24.0, 31.0, 40.0, 49.5]:
		ride.advance(t - ride.elapsed)
		var to_car := ride.car_frame.affine_inverse() * rig.global_transform
		var hip: Vector3 = to_car * dad._pose("hips").origin
		var soles := _soles(rig, surfaces, to_car)
		var left: Vector3 = dad.socket("l").origin
		var right: Vector3 = dad.socket("r").origin
		var grip_l: Vector3 = ride._rim.to_global(Vector3(-0.143, 0, -0.0825))
		var grip_r: Vector3 = ride._rim.to_global(Vector3(0.143, 0, -0.0825))
		var left_error := left.distance_to(grip_l)
		var right_error := right.distance_to(grip_r)
		var head: Transform3D = dad._pose("head")
		var rest: Transform3D = dad._rest("head")
		var facing := (rig.global_basis * head.basis * rest.basis.inverse() * Vector3.BACK).normalized()
		var eyes: Vector3 = dad.eyes()
		var road: Vector3 = ride.car_frame * Vector3(-0.49, 1.35, -6.0)
		var sight := facing.dot(eyes.direction_to(road))
		print("DRIVER t=", t, " hip=", hip, " soles=", soles, " grip_errors=", left_error, "/", right_error,
			" gaze_dot=", sight, " scale=", dad.actor.scale)
		_check(dad.actor.scale.is_equal_approx(Vector3.ONE * RIDE.DRIVER_SEAT_SCALE), "Seated fit at %.1f" % t)
		_check(hip.y > 0.84 and hip.y < 0.93 and hip.z > -0.42 and hip.z < 0.16,
			"Pelvis stays on the driver's cushion at %.1f" % t)
		for side in 2:
			var sole: Vector3 = soles[side]
			_check(sole.is_finite() and absf(sole.y - FLOOR_TOP) < 0.012
				and sole.x > -0.76 and sole.x < -0.10 and sole.z > -1.15 and sole.z < -0.22,
				"Shoe %d stays on the driver's floor at %.1f" % [side, t])
		_check(left_error < 0.055 and right_error < 0.055, "Both hands reach the wheel at %.1f" % t)
		var eye_local: Vector3 = ride.car_frame.affine_inverse() * eyes
		_check(sight > 0.90 and eye_local.y > 1.26 and eye_local.y < 1.65,
			"The driver's eyes face the road at %.1f" % t)
	# place() is also used when Dad gets out and stands. It must clear the fit.
	dad.place(Vector3(2.0, 0.175, 1.8), 0.31, 0, 0, 50.0)
	_check(dad.actor.scale.is_equal_approx(Vector3.ONE), "Standing restores native size")
	# Match the world-space floor under the standing actor. The cabin
	# itself sits above the world origin at the end of the drive.
	var standing := _soles(rig, surfaces, rig.global_transform)
	var floor_y: float = dad.actor.global_position.y
	for side in 2:
		_check(standing[side].is_finite() and absf(standing[side].y - floor_y) < 0.075,
			"Standing shoe %d returns to the floor" % side)
	print("DRIVER STANDING soles=", standing, " floor=", floor_y)
	ride.queue_free()
	await process_frame
	print("MOVING DAY DRIVER CONTACTS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
