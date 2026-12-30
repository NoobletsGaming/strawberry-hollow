extends "res://tests/sandboxed_test.gd"
## Inspect the native sleeve and ribbed cuffs around the flexed arm joints.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const GESTURE := preload("res://features/character/finishes/butterfly_pose.gd")
const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
const SLEEVES := preload("res://features/character/finishes/sleeve_weights.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var visual := CHIBI.instantiate() as Node3D
	root.add_child(visual)
	SLEEVES.apply(visual)
	var rig := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		visual.free()
		quit(1)
		return
	rig.reset_bone_poses()
	GESTURE.apply(rig, 1.19, rig.global_transform * Vector3(0., .82, .20))
	var deform: Array[Transform3D] = []
	for bone in rig.get_bone_count():
		deform.append(rig.get_bone_global_pose(bone) * rig.get_bone_global_rest(bone).affine_inverse())
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if mat == null: continue
			var label := mat.resource_name.to_lower()
			if not ("hoodie" in label or "knitted fabric" in label or "ribbing and goggle frame" in label): continue
			_report(part, surface, rig, deform, SURFACES.relative_to(rig, visual).affine_inverse()
				* SURFACES.relative_to(part, visual), mat.resource_name)
			if "upper thick knit cuff" in str(part.name).to_lower() or "upper puff sleeve" in str(part.name).to_lower():
				_sections(part, surface, rig, SURFACES.relative_to(rig, visual).affine_inverse()
					* SURFACES.relative_to(part, visual))
	visual.free()
	await process_frame
	await process_frame
	print("HOLLOW SLEEVE CONTACTS COMPLETE")
	quit(0)

func _report(part: MeshInstance3D, surface: int, rig: Skeleton3D, deform: Array[Transform3D],
		to_rig: Transform3D, label: String) -> void:
	var arrays := part.mesh.surface_get_arrays(surface)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
		or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array: return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.is_empty() or bones.size() != weights.size(): return
	var stride := int(float(bones.size()) / float(vertices.size()))
	if stride < 1: return
	var binds := PackedInt32Array()
	for i in part.skin.get_bind_count():
		var bone := part.skin.get_bind_bone(i)
		if bone < 0: bone = rig.find_bone(String(part.skin.get_bind_name(i)))
		binds.append(bone)
	for side: String in ["_l", "_r"]:
		for joint: String in ["lowerarm", "hand"]:
			var bone := rig.find_bone(joint + side)
			if bone < 0: continue
			var rest_joint := rig.get_bone_global_rest(bone).origin
			var posed_joint := rig.get_bone_global_pose(bone).origin
			var close := 0
			var nearest := INF
			var posed_nearest := INF
			var influences: Dictionary = {}
			for i in vertices.size():
				var p := to_rig * vertices[i]
				var distance := p.distance_to(rest_joint)
				nearest = minf(nearest, distance)
				if distance > .075: continue
				close += 1
				var posed := Vector3.ZERO
				for j in stride:
					var k := i * stride + j
					var bind := bones[k]
					if bind < 0 or bind >= binds.size() or weights[k] <= 0.: continue
					var b := binds[bind]
					if b < 0: continue
					posed += (deform[b] * p) * weights[k]
					var bone_name := rig.get_bone_name(b)
					influences[bone_name] = float(influences.get(bone_name, 0.)) + weights[k]
				posed_nearest = minf(posed_nearest, posed.distance_to(posed_joint))
			print("SLEEVE ", part.name, " / ", label, " ", joint, side, " count=", close,
				" rest=", nearest, " posed=", posed_nearest, " weights=", influences)

func _sections(part: MeshInstance3D, surface: int, rig: Skeleton3D, to_rig: Transform3D) -> void:
	var arrays := part.mesh.surface_get_arrays(surface)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var left := rig.get_bone_global_rest(rig.find_bone("lowerarm_l")).origin
	var right := rig.get_bone_global_rest(rig.find_bone("lowerarm_r")).origin
	var side := "_l" if (to_rig * part.mesh.get_aabb().get_center()).distance_to(left) \
		< (to_rig * part.mesh.get_aabb().get_center()).distance_to(right) else "_r"
	var elbow := rig.get_bone_global_rest(rig.find_bone("lowerarm" + side)).origin
	var wrist := rig.get_bone_global_rest(rig.find_bone("hand" + side)).origin
	var axis := wrist - elbow
	var bins: Array[Dictionary] = []
	for i in 10: bins.append({"n":0, "min":INF, "max":0., "sum":0.})
	for v: Vector3 in vertices:
		var p := to_rig * v
		var t := (p - elbow).dot(axis) / axis.length_squared()
		var bin := floori(t * 5.)
		if bin < 0 or bin >= bins.size(): continue
		var radius := p.distance_to(elbow + axis * t)
		bins[bin].n += 1
		bins[bin].min = minf(float(bins[bin].min), radius)
		bins[bin].max = maxf(float(bins[bin].max), radius)
		bins[bin].sum += radius
	var report: Array = []
	for i in bins.size():
		if bins[i].n > 0: report.append([i, bins[i].n, bins[i].min, float(bins[i].sum) / float(bins[i].n), bins[i].max])
	print("SLEEVE SECTIONS ", part.name, " ", side, " ", report)
