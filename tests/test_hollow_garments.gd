extends "res://tests/sandboxed_test.gd"
## The native outfit stays skinned, named and independently coloured. Only
## surfaces without a usable UV map receive a rest-space weave projection.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var first := VISUAL.instantiate() as Node3D
	var original: Dictionary = {}
	for child in first.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part != null and part.mesh != null:
			original[part] = {"mesh": part.mesh, "skin": part.skin, "skeleton": part.skeleton}
	root.add_child(first)
	var second := VISUAL.instantiate() as Node3D
	root.add_child(second)
	var changed := 0
	var skin_intact := true
	var faces_intact := true
	var uv_ready := false
	var palette_ready := false
	for part: MeshInstance3D in original:
		var before: Dictionary = original[part]
		if part.mesh == before.mesh: continue
		changed += 1
		var source := before.mesh as ArrayMesh
		var woven := part.mesh as ArrayMesh
		if source == null or woven == null or source.get_surface_count() != woven.get_surface_count():
			skin_intact = false
			continue
		skin_intact = skin_intact and part.skin == before.skin and part.skeleton == before.skeleton
		# Iris colouring deliberately copies the eye mesh and its native morphs.
		# All other facial meshes must still retain their original resources.
		if source.get_blend_shape_count() > 0:
			faces_intact = faces_intact and woven.has_meta("iris_colour") and _morphs_match(source, woven)
		for surface in source.get_surface_count():
			var a := source.surface_get_arrays(surface)
			var b := woven.surface_get_arrays(surface)
			if a[Mesh.ARRAY_BONES] != b[Mesh.ARRAY_BONES] or a[Mesh.ARRAY_INDEX] != b[Mesh.ARRAY_INDEX]:
				skin_intact = false
			if a[Mesh.ARRAY_VERTEX] is PackedVector3Array and b[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				var av: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var bv: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
				if av.size() != bv.size(): skin_intact = false
				else:
					for i in av.size():
						if av[i].distance_to(bv[i]) > .00001: skin_intact = false
			if a[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array and b[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array:
				var aw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				var bw: PackedFloat32Array = b[Mesh.ARRAY_WEIGHTS]
				if aw.size() != bw.size(): skin_intact = false
				else:
					for i in aw.size():
						if absf(aw[i] - bw[i]) > .0001: skin_intact = false
			if b[Mesh.ARRAY_TEX_UV] is PackedVector2Array and b[Mesh.ARRAY_TANGENT] is PackedFloat32Array:
				var uv: PackedVector2Array = b[Mesh.ARRAY_TEX_UV]
				uv_ready = uv_ready or uv.size() > 2
			if b[Mesh.ARRAY_TEX_UV2] is PackedVector2Array and a[Mesh.ARRAY_TEX_UV] == b[Mesh.ARRAY_TEX_UV]:
				var uv2: PackedVector2Array = b[Mesh.ARRAY_TEX_UV2]
				palette_ready = palette_ready or uv2.size() > 2
	_check(changed > 0 and uv_ready, "Unwrapped garments receive stable rest-space UVs")
	_check(palette_ready, "Painted palette UVs remain intact beside the weave UVs")
	_check(skin_intact and faces_intact, "Positions, skin weights, indices and face resources remain intact")
	var hoodie_a := _material(first, "hoodie | quiet mint")
	var hoodie_b := _material(second, "hoodie | quiet mint")
	var shorts := _material(first, "shorts | lavender")
	var hair := _material(first, "hero chestnut")
	_check(hoodie_a != null and hoodie_b != null and hoodie_a != hoodie_b and hoodie_a.normal_enabled \
		and hoodie_a.detail_enabled and hoodie_a.detail_normal != null and hoodie_a.albedo_texture != null,
		"Each actor retains its own knitted hoodie material and painted palette")
	_check(shorts != null and shorts.normal_enabled and shorts.normal_texture != null \
		and hair != null and hair.rim_enabled, "Shorts carry twill and hair carries a soft rim")
	var trainers := OUTFIT.parts_for(first, OUTFIT.TRAINERS)
	OUTFIT.set_parts_visible(trainers, false)
	var hidden := not trainers.is_empty()
	for part in trainers:
		if part is MeshInstance3D and (part as MeshInstance3D).visible: hidden = false
	OUTFIT.set_parts_visible(trainers, true)
	_check(hidden and _material(first, "hoodie | quiet mint") == hoodie_a,
		"Legacy gear visibility retains the finished garment materials")
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW GARMENTS ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _material(visual: Node, label: String) -> StandardMaterial3D:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat != null and label in mat.resource_name.to_lower(): return mat
	return null

func _morphs_match(source: ArrayMesh, result: ArrayMesh) -> bool:
	if (source.get_blend_shape_count() != result.get_blend_shape_count()
		or source.blend_shape_mode != result.blend_shape_mode): return false
	for shape in source.get_blend_shape_count():
		if source.get_blend_shape_name(shape) != result.get_blend_shape_name(shape): return false
	for surface in source.get_surface_count():
		var a := source.surface_get_blend_shape_arrays(surface)
		var b := result.surface_get_blend_shape_arrays(surface)
		if a.size() != b.size(): return false
		for shape in a.size():
			for channel in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
				if not _vectors_match(a[shape][channel], b[shape][channel]): return false
	return true

func _vectors_match(before: Variant, after: Variant) -> bool:
	if before == null or after == null: return before == after
	if not before is PackedVector3Array or not after is PackedVector3Array: return false
	var a: PackedVector3Array = before
	var b: PackedVector3Array = after
	if a.size() != b.size(): return false
	for i in a.size():
		if a[i].distance_to(b[i]) > .0001: return false
	return true
