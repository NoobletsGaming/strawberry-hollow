extends "res://tests/sandboxed_test.gd"
## The native socks, their contact shadows and the passenger light belong to
## the travelling cabin. Check the skinned surface instead of a proxy oval.

const RIDE := preload("res://features/act_opening/ride.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const FINISH := preload("res://features/act_opening/cabin_finish.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _sock_soles(passenger: Node3D, rig: Skeleton3D, cabin: Node3D) -> Dictionary:
	var lowest := {"_l": Vector3(INF, INF, INF), "_r": Vector3(INF, INF, INF)}
	for node in passenger.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if not part or not part.mesh or not part.skin or not part.visible:
			continue
		var is_sock := false
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface)
			if material and "everyday socks" in material.resource_name.to_lower():
				is_sock = true
		if not is_sock:
			continue
		var skin := part.skin
		var binds: Array[Transform3D] = []
		for bind in skin.get_bind_count():
			var bone := rig.find_bone(String(skin.get_bind_name(bind)))
			if bone < 0:
				bone = skin.get_bind_bone(bind)
			binds.append(rig.get_bone_global_pose(bone) * skin.get_bind_pose(bind)
				if bone >= 0 and bone < rig.get_bone_count() else Transform3D.IDENTITY)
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
			if stride not in [4, 8]:
				continue
			for vertex in vertices.size():
				var point := Vector3.ZERO
				var total := 0.0
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					var weight := weights[slot]
					if weight <= 0.0 or bind < 0 or bind >= binds.size():
						continue
					point += (binds[bind] * vertices[vertex]) * weight
					total += weight
				if total <= 0.0:
					continue
				point /= total
				var side := "_l" if point.x >= 0.0 else "_r"
				var local := cabin.to_local(rig.to_global(point))
				var previous: Vector3 = lowest[side]
				if local.y < previous.y:
					lowest[side] = local
	return lowest

func _run() -> void:
	var ride := RIDE.new()
	ride.automatic = false
	ride.route_curve = ROUTE.make_curve()
	root.add_child(ride)
	var rig := ride._chibi.get_meta("rig") as Skeleton3D
	_check(rig != null, "The passenger uses the native rig")
	var base := ride._cab.get_node_or_null("CushionBase") as MeshInstance3D
	_check(base != null and base.mesh != null, "Rear bench has an upholstered footwell support")
	if base and base.mesh:
		var bounds := base.transform * base.mesh.get_aabb()
		_check(bounds.position.y <= .2175 and bounds.position.y > .2 and bounds.end.y > .76
				and bounds.end.y < .82, "Seat skirt meets the carpet and tucks under the welt")
		_check(bounds.position.x > -.67 and bounds.end.x < .67 and bounds.position.z > .86
				and bounds.end.z < 1.34, "Both corners stay within the door sills")
		var faces := base.mesh.get_faces()
		var outwards := faces.size() > 0
		for v in range(0,faces.size(),3):
			var normal := (faces[v+2]-faces[v]).cross(faces[v+1]-faces[v])
			outwards = outwards and normal.dot(Vector3(faces[v].x,0,faces[v].z-1.082))>0.
		_check(outwards, "No inverted or degenerate skirt triangles")
	if rig:
		for time: float in [0.0, 3.0]:
			ride.advance(time - ride.elapsed)
			rig.reset_bone_poses()
			ride.apply_child_pose(rig)
			var soles := _sock_soles(ride._chibi, rig, ride._cab)
			for side: String in ["_l", "_r"]:
				var point: Vector3 = soles[side]
				print("CABIN SOCK t=", time, " ", side, " at ", point)
				_check(point.is_finite() and absf(point.y - FINISH.SEAT_TOP) < 0.003 \
					and point.z >= 0.78 and point.z <= 1.35,
					"The " + side + " native sock rests on the cushion")
			_check(ride._seat_contacts.size() == 3, "The cushion and both socks have contact shading")
			for shade: MeshInstance3D in ride._seat_contacts:
				_check(shade.visible and absf(shade.position.y - FINISH.SEAT_TOP) < 0.01,
					"Contact shading stays on the cushion")
	ride.queue_free()
	await process_frame
	print("MOVING DAY CABIN FINISH ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
