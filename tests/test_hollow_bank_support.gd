extends "res://tests/sandboxed_test.gd"
## Check the active contact shapes against the native hair, back and trainers.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const SUPPORT := preload("res://features/character/finishes/bank_contact.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var visual := VISUAL.instantiate() as Node3D
	root.add_child(visual)
	var rig := visual.get_node("Armature/Skeleton3D") as Skeleton3D
	var clouds := {"head": PackedVector3Array(), "spine_02": PackedVector3Array(),
		"foot_l": PackedVector3Array(), "foot_r": PackedVector3Array()}
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.skin == null or part.mesh == null:
			continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if not mat:
				continue
			if mat.resource_name in ["Hero Chestnut", "Everyday soles | peach cream",
					"M_Chibi_ScarfPeach", "Hoodie | quiet mint"]:
				_gather(rig, part, surface, clouds)
	var failed := false
	var contact := SUPPORT.new(rig)
	for label: String in clouds:
		var cloud: PackedVector3Array = clouds[label]
		if cloud.size() < 20:
			push_error("Missing bank contact geometry for " + label)
			failed = true
			continue
		var worst := 0.
		if label in ["head", "spine_02"]:
			# The hair, hood and scarf reach the moss at different angles.
			var joint := rig.find_bone(label)
			var rest := rig.get_bone_global_rest(joint)
			for d in range(-7 if label == "spine_02" else -4, 5):
				var direction := Vector3(0., sin(.114 * d), -cos(.114 * d))
				var shell := -INF
				for item in contact._proxies:
					if item.bone != joint: continue
					var center: Vector3 = item.center - rest.origin
					shell = maxf(shell, direction.dot(center) + (direction * item.radius).length())
				var extent := _extent(cloud, direction)
				worst = maxf(worst, absf(extent - shell))
		else:
			var outline := SUPPORT.shoe_contour(label == "foot_l")
			for d in 24:
				var normal := Vector3(sin(d * PI / 12.), -1., cos(d * PI / 12.)).normalized()
				worst = maxf(worst, absf(_extent(cloud, normal) - _extent(outline, normal)))
		print("Bank support, ", label, " greatest deviation in native units ", worst)
		var tolerance := .018 if label == "head" else .022 if label == "spine_02" else .016
		if worst > tolerance:
			push_error("Refresh the bank contact fit for " + label)
			failed = true
	visual.free()
	await process_frame
	print("BANK SUPPORT ", "FAIL" if failed else "PASS")
	quit(1 if failed else 0)


func _extent(points: PackedVector3Array, normal: Vector3) -> float:
	var result := -INF
	for point in points:
		result = maxf(result, point.dot(normal))
	return result


func _gather(rig: Skeleton3D, part: MeshInstance3D, surface: int, clouds: Dictionary) -> void:
	var arrays := part.mesh.surface_get_arrays(surface)
	if not arrays[Mesh.ARRAY_BONES] is PackedInt32Array:
		return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var binds: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var step := roundi(float(weights.size()) / vertices.size())
	for i in vertices.size():
		var at := i * step
		for k in range(at + 1, at + step):
			if weights[k] > weights[at]:
				at = k
		var bind := binds[at]
		var bone := rig.find_bone(String(part.skin.get_bind_name(bind)))
		if bone < 0:
			bone = part.skin.get_bind_bone(bind)
		if bone < 0 or bone >= rig.get_bone_count():
			continue
		var name := String(rig.get_bone_name(bone))
		if clouds.has(name):
			var rest := rig.get_bone_global_rest(bone)
			clouds[name].append(rest * (part.skin.get_bind_pose(bind) * vertices[i]) - rest.origin)
