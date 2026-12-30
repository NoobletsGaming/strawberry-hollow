extends "res://tests/sandboxed_test.gd"
## Forearm weights and a short taper keep the cuffs and sleeves together.
## The private pieces retain the native binding, UVs and garment materials.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
const SLEEVES := preload("res://features/character/finishes/sleeve_weights.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var first := CHIBI.instantiate() as Node3D
	# Record the visual after its own material finish has run.
	root.add_child(first)
	var native: Dictionary = {}
	var grouped: Dictionary = {}
	for child in first.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var label := str(part.name).to_lower()
		if part.skin != null and ("group honey cream ribbing" in label or "group ribbing and goggle frame" in label):
			grouped[first.get_path_to(part)] = part.mesh
		if part.skin != null and ("upper thick knit cuff" in label or "upper puff sleeve" in label):
			var materials: Array[Material] = []
			for surface in part.mesh.get_surface_count(): materials.append(part.get_active_material(surface))
			native[first.get_path_to(part)] = {"mesh":part.mesh, "skin":part.skin, "materials":materials}
	var originals: Dictionary = {}
	for path: NodePath in native:
		originals[path] = (first.get_node(path) as MeshInstance3D).mesh
	SLEEVES.apply(first)
	var second := CHIBI.instantiate() as Node3D
	root.add_child(second)
	SLEEVES.apply(second)
	var rig := first.find_child("Skeleton3D", true, false) as Skeleton3D
	_check(native.size() == 4 and rig != null, "Four native sleeve and cuff pieces exist")
	var valid := true
	var changed := 0
	var expected := 0
	for path: NodePath in native:
		var part := first.get_node_or_null(path) as MeshInstance3D
		var other := second.get_node_or_null(path) as MeshInstance3D
		if part == null or other == null or part.mesh == null or rig == null:
			valid = false
			continue
		var original: Mesh = native[path].mesh
		var cuff := "thick knit cuff" in str(part.name).to_lower()
		valid = valid and part.skin == native[path].skin and part.mesh.has_meta("forearm_weights")
		valid = valid and part.mesh == other.mesh and part.mesh != original
		if cuff:
			valid = valid and part.mesh.has_meta("rounded_cuff") and _rolled_lining_ok(part, original.get_surface_count())
		else: valid = valid and part.mesh.has_meta("sleeve_taper")
		expected += original.get_surface_count()
		for surface in original.get_surface_count():
			var a := original.surface_get_arrays(surface)
			var b := part.mesh.surface_get_arrays(surface)
			for channel: int in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
				valid = valid and a[channel] == b[channel]
			var displacement := _point_error(a[Mesh.ARRAY_VERTEX], b[Mesh.ARRAY_VERTEX])
			# The puff extends beneath the cuff by a fraction of its own length.
			var limit := .035 if cuff else (original.get_aabb().size.length() * .40)
			valid = valid and displacement < limit and (cuff or displacement > .0001)
			var normal_error := _normal_error(a[Mesh.ARRAY_NORMAL], b[Mesh.ARRAY_NORMAL])
			valid = valid and is_finite(normal_error) and _unit_normals(b[Mesh.ARRAY_NORMAL])
			valid = valid and _overlap_follows_forearm(part, b, rig, first, surface == 0)
			if a[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array and b[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
				if a[Mesh.ARRAY_WEIGHTS] != b[Mesh.ARRAY_WEIGHTS]: changed += 1
			var mat_a := part.get_active_material(surface)
			var mat_b := other.get_active_material(surface)
			var original_mat: Material = native[path].materials[surface]
			# Unchanged lining materials may remain shared. Changed finishes must
			# be per-instance and retain the original material name.
			var material_ok := mat_a == original_mat or mat_a != mat_b
			material_ok = material_ok and ((mat_a == null and original_mat == null) \
				or (mat_a != null and original_mat != null and mat_a.resource_name == original_mat.resource_name))
			valid = valid and material_ok
			print("SLEEVE CHECK ", path, " surface=", surface, " displacement=", displacement, " normal_error=", normal_error,
				" fit=", part.mesh.get_meta("rounded_cuff", -1.),
				" material=", mat_a.resource_name if mat_a != null else "none", " material_ok=", material_ok)
	_check(valid and changed == expected and expected == 6, "Cuffs fit and sleeves retain their UVs, skin and materials")
	var removed := 0
	for path: NodePath in grouped:
		var part := first.get_node(path) as MeshInstance3D
		var count := _glove_filter_ok(part, grouped[path] as ArrayMesh, rig)
		print("GLOVE FILTER CHECK ", path, " removed=", count, " mesh=", part.mesh.get_meta("bare_wrist_components", 0))
		removed += count
	_check(grouped.size() >= 2 and removed > 0, "Only hand-bound glove triangles are removed from grouped trim")
	SLEEVES.restore(first)
	var restored := true
	for path: NodePath in native:
		var part := first.get_node(path) as MeshInstance3D
		var other := second.get_node(path) as MeshInstance3D
		restored = restored and part.mesh == originals[path] and other.mesh.has_meta("forearm_weights")
		for surface in original_surface_count(native[path].mesh):
			restored = restored and part.get_active_material(surface) == native[path].materials[surface]
	for path: NodePath in grouped:
		restored = restored and (first.get_node(path) as MeshInstance3D).mesh == grouped[path]
	_check(restored, "Restoring the original pieces leaves the other actor fitted")
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW SLEEVE WEIGHTS ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _normal_error(a: Variant, b: Variant) -> float:
	if not a is PackedVector3Array or not b is PackedVector3Array or a.size() != b.size(): return INF
	var worst := 0.
	for i in a.size():
		var normal: Vector3 = a[i]
		worst = maxf(worst, normal.distance_to(b[i]))
	return worst

func _point_error(a: Variant, b: Variant) -> float:
	return _normal_error(a, b)

func original_surface_count(mesh: Mesh) -> int:
	return mesh.get_surface_count()

## The new fold starts on the exact outer rim, has normalized weights, and
## keeps the same knit as the cuff. The original surface data stays intact.
func _rolled_lining_ok(part: MeshInstance3D, native_count: int) -> bool:
	if not part.mesh.has_meta("rolled_cuff_lining"): return false
	var index := int(part.mesh.get_meta("rolled_cuff_lining"))
	if index != native_count or part.mesh.get_surface_count() != native_count + 1: return false
	var outer := part.mesh.surface_get_arrays(0)
	var fold := part.mesh.surface_get_arrays(index)
	if not outer[Mesh.ARRAY_VERTEX] is PackedVector3Array or not fold[Mesh.ARRAY_VERTEX] is PackedVector3Array \
		or not outer[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array or not fold[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array: return false
	var a: PackedVector3Array = outer[Mesh.ARRAY_VERTEX]
	var b: PackedVector3Array = fold[Mesh.ARRAY_VERTEX]
	var outer_weights: PackedFloat32Array = outer[Mesh.ARRAY_WEIGHTS]
	var weights: PackedFloat32Array = fold[Mesh.ARRAY_WEIGHTS]
	if b.size() < 36 or weights.size() != b.size() * 4 or not _unit_normals(fold[Mesh.ARRAY_NORMAL]): return false
	var stride := int(float(outer_weights.size()) / float(a.size()))
	if stride < 2: return false
	var row := int(b.size() / 6.)
	if row * 6 != b.size(): return false
	for i in row:
		var nearest := INF
		var nearest_index := -1
		for j in a.size():
			if a[j].distance_to(b[i]) < nearest:
				nearest = a[j].distance_to(b[i])
				nearest_index = j
		if nearest > .00001: return false
		if absf(outer_weights[nearest_index * stride] - weights[i * 4]) > .0002: return false
		if absf(outer_weights[nearest_index * stride + 1] - weights[i * 4 + 1]) > .0002: return false
	for i in b.size():
		var total := 0.
		for j in 4: total += weights[i * 4 + j]
		if absf(total - 1.) > .001: return false
	return part.get_active_material(index) == part.get_active_material(0)

func _unit_normals(value: Variant) -> bool:
	if not value is PackedVector3Array or value.is_empty(): return false
	for normal: Vector3 in value:
		if not normal.is_finite() or absf(normal.length() - 1.) > .01: return false
	return true

## Removed triangles must belong to the hand-bound glove. All other triangles,
## vertices, UVs and material assignments remain in their original order.
func _glove_filter_ok(part: MeshInstance3D, original: ArrayMesh, rig: Skeleton3D) -> int:
	if part != null and part.mesh == original: return 0
	if part == null or original == null or rig == null or not part.mesh.has_meta("bare_wrist_components"):
		print("GLOVE FILTER missing source or filtered mesh")
		return -1000000
	var removed := 0
	for surface in original.get_surface_count():
		var a := original.surface_get_arrays(surface)
		var b := part.mesh.surface_get_arrays(surface)
		if a[Mesh.ARRAY_VERTEX] != b[Mesh.ARRAY_VERTEX] or a[Mesh.ARRAY_TEX_UV] != b[Mesh.ARRAY_TEX_UV]:
			print("GLOVE FILTER vertex or UV mismatch surface ", surface)
			return -1000000
		if not a[Mesh.ARRAY_INDEX] is PackedInt32Array or not b[Mesh.ARRAY_INDEX] is PackedInt32Array \
			or not a[Mesh.ARRAY_BONES] is PackedInt32Array or not a[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
			print("GLOVE FILTER missing indexed skin data surface ", surface)
			return -1000000
		var source: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var kept: PackedInt32Array = b[Mesh.ARRAY_INDEX]
		# A fully removed surface keeps one degenerate triangle so Godot does
		# not interpret an empty index buffer as unindexed geometry.
		if kept.size() == 3 and kept[0] == kept[1] and kept[1] == kept[2]: kept = PackedInt32Array()
		var vertices: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var stride := int(float(bones.size()) / float(vertices.size()))
		var next := 0
		for i in range(0, source.size() - 2, 3):
			if next + 2 < kept.size() and source[i] == kept[next] and source[i + 1] == kept[next + 1] and source[i + 2] == kept[next + 2]:
				next += 3
				continue
			removed += 1
			for corner in 3:
				var v := source[i + corner]
				var hand := 0.
				for j in stride:
					var bind := bones[v * stride + j]
					if bind < 0 or bind >= part.skin.get_bind_count(): continue
					var bone := part.skin.get_bind_bone(bind)
					if bone < 0: bone = rig.find_bone(String(part.skin.get_bind_name(bind)))
					if bone == rig.find_bone("hand_l") or bone == rig.find_bone("hand_r"): hand += weights[v * stride + j]
				if hand < .95:
					print("GLOVE FILTER removed non-hand vertex ", v, " weight=", hand)
					return -1000000
		if next != kept.size():
			print("GLOVE FILTER indices not a subsequence ", next, " / ", kept.size())
			return -1000000
	return removed

## Both sides of the tucked seam must follow the same bone. A hand or upper
## arm influence here can pull the seam open when the wrist or elbow bends.
func _overlap_follows_forearm(part: MeshInstance3D, arrays: Array, rig: Skeleton3D, actor: Node3D, require_samples: bool) -> bool:
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
		or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array: return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var stride := int(float(ids.size()) / maxf(1., float(vertices.size())))
	if stride < 1 or weights.size() != ids.size(): return false
	var to_rig := SURFACES.relative_to(rig, actor).affine_inverse() * SURFACES.relative_to(part, actor)
	var center := to_rig * part.mesh.get_aabb().get_center()
	var left := rig.find_bone("lowerarm_l")
	var right := rig.find_bone("lowerarm_r")
	var lower := left if center.distance_to(rig.get_bone_global_rest(left).origin) \
		< center.distance_to(rig.get_bone_global_rest(right).origin) else right
	var hand := rig.find_bone("hand_l") if lower == left else rig.find_bone("hand_r")
	var elbow := rig.get_bone_global_rest(lower).origin
	var axis := rig.get_bone_global_rest(hand).origin - elbow
	if axis.length_squared() < .00001: return false
	var samples := 0
	for i in vertices.size():
		var along := ((to_rig * vertices[i]) - elbow).dot(axis) / axis.length_squared()
		if along < .70 or along > .88: continue
		samples += 1
		var influence := 0.
		for j in stride:
			var bind := ids[i * stride + j]
			if bind < 0 or bind >= part.skin.get_bind_count(): return false
			var bone := part.skin.get_bind_bone(bind)
			if bone < 0: bone = rig.find_bone(String(part.skin.get_bind_name(bind)))
			if bone == lower: influence += weights[i * stride + j]
		if influence < .98: return false
	return samples > 0 or not require_samples
