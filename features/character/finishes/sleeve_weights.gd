extends RefCounted
## Keep the native puff sleeves and knit cuffs together through deep elbow
## flexion. The imported cuff carries upper-arm weight even at the wrist.
## The private mesh moves that weight gradually to the forearm, preserving the
## wrist blend, UVs, normals, indices, materials and original skin binding.

const SURFACES := preload("res://features/character/finishes/garment_weave.gd")
const CUFF := preload("res://features/character/finishes/round_cuff.gd")
static var _meshes: Dictionary = {}

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	var left_lower := rig.find_bone("lowerarm_l")
	var right_lower := rig.find_bone("lowerarm_r")
	if mini(left_lower, right_lower) < 0: return
	var to_rig := SURFACES.relative_to(rig, visual).affine_inverse()
	_bare_hands(visual, rig, to_rig)
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.mesh is ArrayMesh or part.skin == null: continue
		var label := str(part.name).to_lower()
		var cuff := "upper thick knit cuff" in label
		if not cuff and not "upper puff sleeve" in label: continue
		var source := part.mesh as ArrayMesh
		if source.get_blend_shape_count() != 0 or source.has_meta("forearm_weights"): continue
		var transform := to_rig * SURFACES.relative_to(part, visual)
		var center := transform * source.get_aabb().get_center()
		var side := "_l" if center.distance_to(rig.get_bone_global_rest(left_lower).origin) \
			< center.distance_to(rig.get_bone_global_rest(right_lower).origin) else "_r"
		var lower := rig.find_bone("lowerarm" + side)
		var hand := rig.find_bone("hand" + side)
		if lower < 0 or hand < 0: continue
		var binding := PackedInt32Array()
		for i in part.skin.get_bind_count():
			var bone := part.skin.get_bind_bone(i)
			if bone < 0: bone = rig.find_bone(String(part.skin.get_bind_name(i)))
			binding.append(bone)
		var key := "%s:%s:%s:%s:%s" % [source.get_instance_id(), binding, transform, side, cuff]
		var finished: ArrayMesh = _meshes.get(key)
		if finished == null:
			var fitted := CUFF.fit(source) if cuff else source
			if fitted == null: continue
			finished = _project(fitted, part.skin, rig, transform, lower, hand, cuff)
			if finished == null: continue
			_meshes[key] = finished
		var overrides: Array[Material] = []
		for surface in source.get_surface_count(): overrides.append(part.get_surface_override_material(surface))
		var skin := part.skin
		var skeleton := part.skeleton
		part.set_meta("native_sleeve_mesh", source)
		part.mesh = finished
		part.skin = skin
		part.skeleton = skeleton
		for surface in overrides.size():
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])
		if cuff and finished.has_meta("rolled_cuff_lining") and overrides.size() > 1:
			# The native lining shares a hard goggle material. Give only this
			# cuff a soft knit lining, keeping the native material name and dyes.
			var knit := part.get_active_material(0) as StandardMaterial3D
			var lining := part.get_active_material(1) as StandardMaterial3D
			if knit != null and lining != null:
				var soft := knit.duplicate() as StandardMaterial3D
				soft.resource_name = lining.resource_name
				soft.albedo_texture = null
				soft.normal_enabled = false
				soft.detail_enabled = false
				soft.metallic = 0.
				soft.roughness = .92
				soft.metallic_specular = .16
				part.set_meta("sleeve_lining_override", {"original": overrides[1], "fitted": soft})
				part.set_surface_override_material(1, soft)
			var rim_surface := int(finished.get_meta("rolled_cuff_lining"))
			if overrides[0] != null: part.set_surface_override_material(rim_surface, overrides[0])

## Restore the original pieces if a different outfit or rendering path needs
## them. Keep the current material overrides, including any wardrobe dyes.
static func restore(visual: Node3D) -> void:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.has_meta("native_sleeve_mesh"): continue
		var original := part.get_meta("native_sleeve_mesh") as ArrayMesh
		if original == null: continue
		var overrides: Array[Material] = []
		for surface in part.mesh.get_surface_count(): overrides.append(part.get_surface_override_material(surface))
		var skin := part.skin
		var skeleton := part.skeleton
		part.mesh = original
		part.skin = skin
		part.skeleton = skeleton
		for surface in mini(overrides.size(), original.get_surface_count()):
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])
		if part.has_meta("sleeve_lining_override"):
			var lining: Dictionary = part.get_meta("sleeve_lining_override")
			part.set_surface_override_material(1, lining.original as Material)
			part.remove_meta("sleeve_lining_override")
		part.remove_meta("native_sleeve_mesh")

## The imported model also contains separate fingerless gloves in its grouped
## knit and frame meshes. Remove only disconnected, hand-bound glove pieces.
## The original cuff, goggles, waist trim and the hand skin remain in place.
static func _bare_hands(visual: Node3D, rig: Skeleton3D, to_rig: Transform3D) -> void:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.skin == null or not part.mesh is ArrayMesh: continue
		var label := str(part.name).to_lower()
		if not ("group honey cream ribbing" in label or "group ribbing and goggle frame" in label): continue
		var source := part.mesh as ArrayMesh
		if source.get_blend_shape_count() != 0 or source.has_meta("bare_wrist_components"): continue
		var transform := to_rig * SURFACES.relative_to(part, visual)
		var key := "bare:%s:%s" % [source.get_instance_id(), transform]
		var finished: ArrayMesh = _meshes.get(key)
		if not _meshes.has(key):
			finished = _remove_glove_components(source, part.skin, rig, transform)
			# Cache the unchanged frame mesh too. Its connected-component scan
			# otherwise repeats for every new actor that has no glove pieces here.
			_meshes[key] = finished
		if finished == null: continue
		var overrides: Array[Material] = []
		for surface in source.get_surface_count(): overrides.append(part.get_surface_override_material(surface))
		var skin := part.skin
		var skeleton := part.skeleton
		part.set_meta("native_sleeve_mesh", source)
		part.mesh = finished
		part.skin = skin
		part.skeleton = skeleton
		for surface in overrides.size():
			if overrides[surface] != null: part.set_surface_override_material(surface, overrides[surface])

static func _remove_glove_components(source: ArrayMesh, skin: Skin, rig: Skeleton3D,
		to_rig: Transform3D) -> ArrayMesh:
	var left_bone := rig.find_bone("hand_l")
	var right_bone := rig.find_bone("hand_r")
	if mini(left_bone, right_bone) < 0: return null
	var left := rig.get_bone_global_rest(left_bone).origin
	var right := rig.get_bone_global_rest(right_bone).origin
	var hand_binds := PackedByteArray()
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0: bone = rig.find_bone(String(skin.get_bind_name(i)))
		hand_binds.append(1 if bone == left_bone or bone == right_bone else 0)
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	for meta in source.get_meta_list(): result.set_meta(meta, source.get_meta(meta))
	var removed := 0
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if source.surface_get_primitive_type(surface) == Mesh.PRIMITIVE_TRIANGLES:
			removed += _filter_glove_triangles(arrays, to_rig, left, right, hand_binds)
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	if removed == 0: return null
	result.set_meta("bare_wrist_components", removed)
	return result

## Grouped meshes contain the trim for the entire outfit. Connected components
## distinguish the glove from the goggles and hem, even across UV seams.
static func _filter_glove_triangles(arrays: Array, to_rig: Transform3D, left: Vector3,
		right: Vector3, hand_binds: PackedByteArray) -> int:
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
		or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array: return 0
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.is_empty() or bones.size() != weights.size(): return 0
	var stride := int(float(bones.size()) / float(vertices.size()))
	if stride < 1: return 0
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
	else:
		for i in vertices.size(): indices.append(i)
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	var positions: Dictionary = {}
	for i in vertices.size():
		parent[i] = i
		var p := vertices[i] * 100000.
		var key := Vector3i(roundi(p.x), roundi(p.y), roundi(p.z))
		if positions.has(key): parent[i] = _component_root(parent, int(positions[key]))
		else: positions[key] = i
	for i in range(0, indices.size() - 2, 3):
		var a := indices[i]
		var b := indices[i + 1]
		var c := indices[i + 2]
		if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size(): return 0
		parent[_component_root(parent, a)] = _component_root(parent, b)
		parent[_component_root(parent, a)] = _component_root(parent, c)
	var groups: Dictionary = {}
	for i in vertices.size():
		var id := _component_root(parent, i)
		if not groups.has(id): groups[id] = {"count":0, "sum":Vector3.ZERO, "near":INF, "hand":0.}
		var group: Dictionary = groups[id]
		var p := to_rig * vertices[i]
		group.count += 1
		group.sum += p
		group.near = minf(float(group.near), minf(p.distance_to(left), p.distance_to(right)))
		for j in stride:
			var bind := bones[i * stride + j]
			if bind >= 0 and bind < hand_binds.size() and hand_binds[bind] != 0:
				group.hand += weights[i * stride + j]
	var hide: Dictionary = {}
	for id: int in groups:
		var group: Dictionary = groups[id]
		var count := float(group.count)
		var center: Vector3 = group.sum / count
		if float(group.near) < .11 and minf(center.distance_to(left), center.distance_to(right)) < .18 \
			and float(group.hand) / count > .60: hide[id] = true
	if hide.is_empty(): return 0
	var kept := PackedInt32Array()
	var removed := 0
	for i in range(0, indices.size() - 2, 3):
		if hide.has(_component_root(parent, indices[i])):
			removed += 1
		else:
			kept.append(indices[i])
			kept.append(indices[i + 1])
			kept.append(indices[i + 2])
	if kept.is_empty(): kept = PackedInt32Array([0, 0, 0])
	arrays[Mesh.ARRAY_INDEX] = kept
	return removed

static func _component_root(parent: PackedInt32Array, index: int) -> int:
	var result := index
	while parent[result] != result: result = parent[result]
	while parent[index] != index:
		var next := parent[index]
		parent[index] = result
		index = next
	return result

static func _project(source: ArrayMesh, skin: Skin, rig: Skeleton3D, to_rig: Transform3D,
		lower: int, hand: int, cuff: bool) -> ArrayMesh:
	var binds := PackedInt32Array()
	var lower_bind := -1
	var hand_bind := -1
	for i in skin.get_bind_count():
		var bone := skin.get_bind_bone(i)
		if bone < 0: bone = rig.find_bone(String(skin.get_bind_name(i)))
		binds.append(bone)
		if bone == lower: lower_bind = i
		if bone == hand: hand_bind = i
	if lower_bind < 0 or hand_bind < 0: return null
	var elbow := rig.get_bone_global_rest(lower).origin
	var wrist := rig.get_bone_global_rest(hand).origin
	var axis := wrist - elbow
	if axis.length_squared() < .00001: return null
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	for meta in source.get_meta_list(): result.set_meta(meta, source.get_meta(meta))
	var changed := false
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		# A small, tapered extension of the puff goes under the knit. Both
		# pieces follow the forearm at their overlap even in a deep elbow bend.
		if not cuff: arrays = _taper(arrays, to_rig, elbow, axis)
		if arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
			and arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var stride := int(float(ids.size()) / maxf(1., float(vertices.size())))
			if stride > 0 and ids.size() == weights.size():
				for i in vertices.size():
					var p := to_rig * vertices[i]
					var along := (p - elbow).dot(axis) / axis.length_squared()
					if cuff:
						# The knit belongs to the forearm. Only its very end follows
						# a little wrist motion, leaving the sleeve overlap stable.
						var wrist_weight := _wrist_weight(along)
						for j in stride:
							ids[i * stride + j] = lower_bind if j == 0 else hand_bind
							weights[i * stride + j] = (1. - wrist_weight) if j == 0 else (wrist_weight if j == 1 else 0.)
						changed = true
						continue
					var blend := smoothstep(-.03, .52, along)
					if blend < .0001: continue
					var values: Dictionary = {}
					var moved := 0.
					for j in stride:
						var k := i * stride + j
						var id := ids[k]
						var w := weights[k]
						if id < 0 or id >= binds.size() or w <= 0.: continue
						var bone := binds[id]
						if bone != lower and bone != hand:
							moved += w * blend
							w *= 1. - blend
						values[id] = float(values.get(id, 0.)) + w
					if moved < .00001: continue
					values[lower_bind] = float(values.get(lower_bind, 0.)) + moved
					var entries: Array[Vector2] = []
					for id: int in values: entries.append(Vector2(float(id), float(values[id])))
					entries.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y > b.y)
					var total := 0.
					for j in mini(stride, entries.size()): total += entries[j].y
					if total <= .00001: continue
					for j in stride:
						var k := i * stride + j
						ids[k] = int(entries[j].x) if j < entries.size() else lower_bind
						weights[k] = entries[j].y / total if j < entries.size() else 0.
					changed = true
				arrays[Mesh.ARRAY_BONES] = ids
				arrays[Mesh.ARRAY_WEIGHTS] = weights
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, [], {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	if not changed: return null
	if cuff: _roll_lining(result, source, to_rig, elbow, axis, lower_bind, hand_bind)
	result.set_meta("forearm_weights", true)
	if not cuff: result.set_meta("sleeve_taper", true)
	return result

## Keep the overlap on the forearm and let the rolled end follow a bent wrist.
static func _wrist_weight(along: float) -> float:
	return .78 * smoothstep(.94, 1.23, along)

## Fold the native distal rim back toward the wrist. The extra surface begins
## at the exact fitted rim and uses the same skin weights at the join.
static func _roll_lining(result: ArrayMesh, source: ArrayMesh, to_rig: Transform3D,
		elbow: Vector3, axis: Vector3, lower_bind: int, hand_bind: int) -> void:
	var arrays := source.surface_get_arrays(0)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array \
		or not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var old_normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if points.size() != uv.size() or points.size() != old_normals.size() or points.is_empty(): return
	var low := INF
	var high := -INF
	for v: Vector2 in uv:
		low = minf(low, v.y)
		high = maxf(high, v.y)
	var tolerance := maxf(.00001, (high - low) * .001)
	var sum_low := 0.
	var sum_high := 0.
	var n_low := 0
	var n_high := 0
	var axis_squared := axis.length_squared()
	for i in points.size():
		var t := ((to_rig * points[i]) - elbow).dot(axis) / axis_squared
		if absf(uv[i].y - low) <= tolerance:
			sum_low += t
			n_low += 1
		if absf(uv[i].y - high) <= tolerance:
			sum_high += t
			n_high += 1
	if n_low < 6 or n_high < 6: return
	var rim_v := low if sum_low / float(n_low) > sum_high / float(n_high) else high
	# UV.x covers five turns of the native ribbing. Sort unique positions
	# around the fitted tube and duplicate the seam only for texture wrapping.
	var unique: Dictionary = {}
	for i in points.size():
		if absf(uv[i].y - rim_v) > tolerance: continue
		var u := fposmod(uv[i].x, 5.)
		var key := roundi(u * 100000.)
		if not unique.has(key): unique[key] = Vector2(u, float(i))
	var rim: Array[Vector2] = []
	for point: Vector2 in unique.values(): rim.append(point)
	rim.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	if rim.size() < 6: return
	var from_rig := to_rig.affine_inverse()
	var to_normal := to_rig.basis.inverse().transposed()
	var direction := axis.normalized()
	var out_points := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_uv := PackedVector2Array()
	var out_bones := PackedInt32Array()
	var out_weights := PackedFloat32Array()
	var angles := [0., .55, 1.15, 1.95, 2.60, PI]
	var shifts := [0., .018, .035, .050, .060, .030]
	var radii := [1., .97, .87, .68, .48, .42]
	var row := rim.size() + 1
	for ring in angles.size():
		for j in row:
			var entry := rim[j % rim.size()]
			var original := int(entry.y)
			var p := to_rig * points[original]
			var along := (p - elbow).dot(axis) / axis_squared
			var radial := p - elbow - axis * along
			var q := elbow + axis * (along + float(shifts[ring])) + radial * float(radii[ring])
			out_points.append(points[original] if ring == 0 else from_rig * q)
			var normal_rig := (to_normal * old_normals[original]).normalized()
			if ring > 0:
				var radial_normal := radial.normalized()
				if normal_rig.dot(radial_normal) < 0.: radial_normal = -radial_normal
				normal_rig = (radial_normal * cos(float(angles[ring])) + direction * sin(float(angles[ring]))).normalized()
			out_normals.append((to_rig.basis.transposed() * normal_rig).normalized())
			var u := entry.x + (5. if j == rim.size() else 0.)
			var v := rim_v + float(ring) * .025 * (1. if rim_v == high else -1.)
			out_uv.append(Vector2(u, v))
			var wrist_weight := _wrist_weight(along + float(shifts[ring]))
			for k in 4:
				out_bones.append(lower_bind if k == 0 else hand_bind)
				out_weights.append(1. - wrist_weight if k == 0 else (wrist_weight if k == 1 else 0.))
	var tangents := PackedFloat32Array()
	for ring in angles.size():
		for j in row:
			var at := ring * row + j
			var around := out_points[ring * row + (j + 1) % rim.size()] - out_points[ring * row + (j + rim.size() - 1) % rim.size()]
			var n := out_normals[at]
			var tangent := (around - n * around.dot(n)).normalized()
			var across := out_points[mini(ring + 1, angles.size() - 1) * row + j] - out_points[maxi(ring - 1, 0) * row + j]
			var sign := 1. if n.cross(tangent).dot(across) >= 0. else -1.
			tangents.append_array(PackedFloat32Array([tangent.x, tangent.y, tangent.z, sign]))
	var reversed := (out_points[1] - out_points[0]).cross(out_points[row] - out_points[0]).dot(out_normals[0]) > 0.
	var indices := PackedInt32Array()
	for ring in angles.size() - 1:
		for j in rim.size():
			var a := ring * row + j
			var b := a + 1
			var c := a + row
			var d := c + 1
			indices.append_array(PackedInt32Array([a, c, b, b, c, d] if reversed else [a, b, c, b, d, c]))
	var lining := []
	lining.resize(Mesh.ARRAY_MAX)
	lining[Mesh.ARRAY_VERTEX] = out_points
	lining[Mesh.ARRAY_NORMAL] = out_normals
	lining[Mesh.ARRAY_TANGENT] = tangents
	lining[Mesh.ARRAY_TEX_UV] = out_uv
	lining[Mesh.ARRAY_BONES] = out_bones
	lining[Mesh.ARRAY_WEIGHTS] = out_weights
	lining[Mesh.ARRAY_INDEX] = indices
	var surface := result.get_surface_count()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lining)
	result.surface_set_material(surface, source.surface_get_material(0))
	result.surface_set_name(surface, "Rolled cuff lining")
	result.set_meta("rolled_cuff_lining", surface)

## Extend the sleeve's narrow end under the cuff. The analytic normal update
## follows the taper, including on the inside of a bent elbow.
static func _taper(arrays: Array, to_rig: Transform3D, elbow: Vector3, axis: Vector3) -> Array:
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return arrays
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if not arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: return arrays
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if normals.size() != vertices.size(): return arrays
	var tangent := PackedFloat32Array()
	var has_tangent: bool = arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array and arrays[Mesh.ARRAY_TANGENT].size() == vertices.size() * 4
	if has_tangent: tangent = arrays[Mesh.ARRAY_TANGENT]
	var from_rig := to_rig.affine_inverse()
	var to_normal := to_rig.basis.inverse().transposed()
	var length := axis.length()
	var direction := axis / length
	for i in vertices.size():
		var p := to_rig * vertices[i]
		var t := (p - elbow).dot(direction) / length
		if t <= .38: continue
		var extend := smoothstep(.38, .82, t)
		var narrow := smoothstep(.50, .85, t)
		var radius := 1. - .18 * narrow
		var radial := p - elbow - axis * t
		vertices[i] = from_rig * (elbow + axis * (t + .16 * extend) + radial * radius)
		var n := (to_normal * normals[i]).normalized()
		var axial := n.dot(direction)
		var lateral := n - direction * axial
		var dr := -.18 * _smooth_derivative(.50, .85, t)
		var ds := .16 * _smooth_derivative(.38, .82, t)
		var corrected := lateral / radius + direction * ((axial - lateral.dot(radial) * dr / (radius * length)) / (1. + ds))
		normals[i] = (to_rig.basis.transposed() * corrected).normalized()
		if has_tangent:
			var t_local := Vector3(tangent[i * 4], tangent[i * 4 + 1], tangent[i * 4 + 2])
			t_local = (t_local - normals[i] * normals[i].dot(t_local)).normalized()
			tangent[i * 4] = t_local.x
			tangent[i * 4 + 1] = t_local.y
			tangent[i * 4 + 2] = t_local.z
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if has_tangent: arrays[Mesh.ARRAY_TANGENT] = tangent
	return arrays

static func _smooth_derivative(a: float, b: float, t: float) -> float:
	var x := clampf((t - a) / (b - a), 0., 1.)
	return 6. * x * (1. - x) / (b - a)
