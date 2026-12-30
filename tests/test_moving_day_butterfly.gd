extends "res://tests/sandboxed_test.gd"
## Check the guide's nose contact against the imported face surface.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const TRAIL := preload("res://features/act_opening/field_trail.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var chibi := CHIBI.instantiate() as Node3D
	root.add_child(chibi)
	await process_frame
	var rigs := chibi.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty():
		push_error("Missing Chibi skeleton")
		quit(1)
		return
	var rig := rigs[0] as Skeleton3D
	var head := rig.find_bone("head")
	if head < 0:
		push_error("Missing head bone")
		quit(1)
		return
	var rest := rig.get_bone_global_rest(head)
	var current := rest * TRAIL.NOSE_IN_HEAD
	print("BUTTERFLY head rest=", rest, " current rig target=", current)
	var found := false
	var contact_close := false
	for item in chibi.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if not mesh or not mesh.mesh:
			continue
		var face := "face" in str(mesh.name).to_lower() or "face" in mesh.mesh.resource_name.to_lower()
		for surface in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(surface)
			if mat and "face" in mat.resource_name.to_lower():
				face = true
		if not face:
			continue
		found = true
		var closest := INF
		var nearest := Vector3.ZERO
		var min_point := Vector3(INF, INF, INF)
		var max_point := Vector3(-INF, -INF, -INF)
		var profile := PackedFloat32Array()
		profile.resize(12)
		profile.fill(-INF)
		for surface in mesh.mesh.get_surface_count():
			var arrays := mesh.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var point := rig.to_local(mesh.to_global(vertex))
				var row := floori((point.y - 0.72) / 0.015)
				if absf(point.x) < 0.025 and row >= 0 and row < profile.size():
					profile[row] = maxf(profile[row], point.z)
				min_point = min_point.min(point)
				max_point = max_point.max(point)
				if point.distance_squared_to(current) < closest:
					closest = point.distance_squared_to(current)
					nearest = point
		print("BUTTERFLY face=", mesh.name, " bounds=", min_point, " / ", max_point,
			" nearest=", nearest, " distance=", sqrt(closest))
		print("BUTTERFLY central front profile, y .72 to .90 in .015 steps ", profile)
		contact_close = contact_close or sqrt(closest) < 0.045
	if not found or not contact_close:
		push_error("Butterfly contact must be close to the face shell")
	quit(0 if found and contact_close else 1)
