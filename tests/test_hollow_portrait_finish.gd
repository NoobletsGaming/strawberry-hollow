extends "res://tests/sandboxed_test.gd"
## Shared visual finishes retain the native surface names and embroidery.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const FAIRY := preload("res://features/fairies/fairy_visual.tscn")
const PIP_FINISH := preload("res://features/character/finishes/pip_finish.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var first := VISUAL.instantiate() as Node3D
	var second := VISUAL.instantiate() as Node3D
	root.add_child(first)
	root.add_child(second)
	var hoodie_a := _find_material(first, "hoodie | quiet mint")
	var hoodie_b := _find_material(second, "hoodie | quiet mint")
	var hair := _find_material(first, "hero chestnut")
	var copper := _find_detail_material(first, "hero chestnut")
	var skin := _find_material(first, "hero skin")
	var eye := _find_material(first, "hero eyes")
	var lens := _find_lens(first)
	var embroidery := _find_material(first, "embroider")
	var seam := _find_material(first, "shorts | hem seam highlight")
	var hem := _find_material(first, "shorts | turned lavender hem")
	var socks := _find_material(first, "everyday socks")
	var laces := _find_material(first, "everyday laces")
	var good := hoodie_a != null and hoodie_b != null and hoodie_a != hoodie_b \
		and hoodie_a.roughness >= 0.85 \
		and hair != null and is_equal_approx(hair.roughness, 0.56) \
		and hair.anisotropy_enabled and hair.clearcoat_enabled and hair.rim_enabled \
		and copper != null and copper.detail_normal != null and copper.detail_albedo != null \
		and skin != null and is_equal_approx(skin.roughness, 0.62) \
		and eye != null and is_equal_approx(eye.roughness, 0.20) and eye.clearcoat_enabled \
		and lens != null and lens.clearcoat_enabled and lens.albedo_color.b > lens.albedo_color.r \
		and lens.albedo_color.g > lens.albedo_color.r \
		and embroidery != null and seam != null and hem != null \
		and seam.albedo_color.is_equal_approx(hem.albedo_color.darkened(.025)) and not seam.normal_enabled \
		and socks != null and not socks.uv1_triplanar and socks.normal_enabled \
		and laces != null and laces.normal_enabled \
		and _sock_ready(first) and _trim_ready(first, "_l") and _trim_ready(first, "_r") \
		and _heel_ready(first, "_l") and _heel_ready(first, "_r") \
		and _heel_ready(second, "_l") and _heel_ready(second, "_r")
	if not good:
		if hair != null:
			print("HAIR DETAIL | enabled=", hair.detail_enabled, " normal=", hair.detail_normal,
				" colour=", hair.albedo_texture, " rim=", hair.rim_enabled)
			for child in first.find_children("*", "MeshInstance3D", true, false):
				var part := child as MeshInstance3D
				if part == null or part.mesh == null: continue
				for surface in part.mesh.get_surface_count():
					var mat: Material = part.get_active_material(surface)
					if mat == null or not "hero chestnut" in mat.resource_name.to_lower(): continue
					var arrays: Array = part.mesh.surface_get_arrays(surface)
					print("HAIR MESH | ", part.name, " projected=", part.mesh.has_meta("weave_detail"),
						" shapes=", part.mesh.get_blend_shape_count(), " detail=", (mat as StandardMaterial3D).detail_enabled,
						" uv2=", arrays[Mesh.ARRAY_TEX_UV2] != null)
		print("Finish samples | hoodie %s / %s, hair %s, skin %s, eyes %s, embroidery %s" % [
			_description(hoodie_a), _description(hoodie_b), _description(hair),
			_description(skin), _description(eye), _description(embroidery)])
		var names: Dictionary = {}
		for child in first.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			if part == null or part.mesh == null:
				continue
			for surface in part.mesh.get_surface_count():
				var material := part.get_active_material(surface)
				if material != null:
					names[material.resource_name] = true
		print("Available material names | ", names.keys())
		printerr("FAIL: Shared cast finishes and per-instance materials")
	var pip := FAIRY.instantiate() as Node3D
	root.add_child(pip)
	var wing_before := _find_any_material(pip, "forest_fairywings")
	PIP_FINISH.apply(pip)
	var wing_after := _find_any_material(pip, "forest_fairywings")
	var pip_hair := _find_material(pip, "hairsage")
	var pip_good := wing_before is StandardMaterial3D and wing_after is ShaderMaterial \
		and pip_hair != null and not pip_hair.anisotropy_enabled and pip_hair.clearcoat_enabled \
		and _find_material(pip, "eyedark") != null
	if not pip_good:
		printerr("FAIL: Pip's native materials and leaf finish")
	good = good and pip_good
	# Release rendered instances while the material resources are still alive.
	first.free()
	second.free()
	pip.free()
	await process_frame
	await process_frame
	print("=== HOLLOW MATERIAL FINISHES: %s ===" % ("PASS" if good else "FAIL"))
	quit(0 if good else 1)

func _heel_ready(visual: Node3D, side: String) -> bool:
	var attachment := visual.get_node_or_null("Armature/Skeleton3D/ChibiHeelDetail" + side) as BoneAttachment3D
	if attachment == null or attachment.bone_name != "foot" + side or attachment.get_child_count() == 0:
		return false
	var mesh := attachment.get_child(0) as MeshInstance3D
	return mesh != null and mesh.mesh != null and mesh.mesh.get_surface_count() > 0 \
		and mesh.material_override != null

func _trim_ready(visual: Node3D, side: String) -> bool:
	var attachment := visual.get_node_or_null("Armature/Skeleton3D/ChibiSneakerTrim" + side) as BoneAttachment3D
	if attachment == null or attachment.bone_name != "foot" + side or attachment.get_child_count() == 0:
		return false
	var detail := attachment.get_child(0) as MeshInstance3D
	return detail != null and detail.mesh != null and detail.mesh.get_surface_count() > 0 \
		and detail.material_override != null and int(detail.mesh.get_meta("stitch_count", 0)) > 0

func _sock_ready(visual: Node3D) -> bool:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if mat == null or not "everyday socks" in mat.resource_name.to_lower(): continue
			var arrays := part.mesh.surface_get_arrays(surface)
			if arrays[Mesh.ARRAY_TEX_UV] is PackedVector2Array and arrays[Mesh.ARRAY_BONES] is PackedInt32Array:
				return arrays[Mesh.ARRAY_TEX_UV].size() > 0 and arrays[Mesh.ARRAY_BONES].size() > 0
	return false

func _description(material: StandardMaterial3D) -> String:
	if material == null:
		return "missing"
	return "%s rough %.2f normal %s id %s" % [material.resource_name, material.roughness,
		material.normal_enabled, material.get_instance_id()]

func _find_material(visual: Node3D, label: String) -> StandardMaterial3D:
	return _find_any_material(visual, label) as StandardMaterial3D

func _find_lens(visual: Node3D) -> StandardMaterial3D:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat == null: continue
			var label := mat.resource_name.to_lower()
			if "hero glass" in label or ("eyewear | lens" in label and not "light" in label): return mat
	return null

func _find_detail_material(visual: Node3D, label: String) -> StandardMaterial3D:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat != null and label in mat.resource_name.to_lower() and mat.detail_enabled: return mat
	return null

func _find_any_material(visual: Node3D, label: String) -> Material:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null:
			continue
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface)
			if material != null and label in material.resource_name.to_lower():
				return material
	return null
