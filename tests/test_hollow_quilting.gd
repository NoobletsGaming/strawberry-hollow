extends "res://tests/sandboxed_test.gd"
## The story's quilt and scarf detail stays on private, skinned garment meshes.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const QUILT := preload("res://features/character/finishes/hoodie_quilting.gd")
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
	var second := CHIBI.instantiate() as Node3D
	root.add_child(first)
	root.add_child(second)
	var hood := _find(first, "hoodie")
	var scarf := _find(first, "coral knit")
	var other_hood := _find(second, "hoodie")
	var other_scarf := _find(second, "coral knit")
	_check(not hood.is_empty() and not scarf.is_empty(), "Hoodie and scarf retain their authored materials")
	if not hood.is_empty() and not scarf.is_empty() and not other_hood.is_empty() and not other_scarf.is_empty():
		var hm := hood.mat as StandardMaterial3D
		var sm := scarf.mat as StandardMaterial3D
		_check(hm != other_hood.mat and sm != other_scarf.mat, "Each actor keeps independent garment colours")
		_check(hm.detail_enabled and hm.detail_normal == QUILT.hood_normal() and hm.detail_albedo == QUILT.hood_colour(),
			"Hoodie has the shared quilt detail")
		_check(sm.detail_enabled and sm.detail_normal == QUILT.scarf_normal() and sm.detail_albedo == QUILT.scarf_colour(),
			"Scarf has the shared cable-knit detail")
		_check(_projected(hood) and _projected(scarf), "Both details follow skin with UV2 and a matching tangent frame")
	else:
		_check(false, "Both actors retain the finished garments")
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW QUILTING ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _find(visual: Node3D, label: String) -> Dictionary:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat != null and label in mat.resource_name.to_lower() and mat.detail_enabled:
				return {"part":part, "surface":surface, "mat":mat}
	return {}

func _projected(item: Dictionary) -> bool:
	var part: MeshInstance3D = item.part
	if not part.mesh.has_meta("quilt_tangents"): return false
	var arrays := part.mesh.surface_get_arrays(int(item.surface))
	return arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and arrays[Mesh.ARRAY_TEX_UV2] is PackedVector2Array \
		and arrays[Mesh.ARRAY_TANGENT] is PackedFloat32Array and arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
		and arrays[Mesh.ARRAY_TEX_UV2].size() == arrays[Mesh.ARRAY_VERTEX].size() \
		and arrays[Mesh.ARRAY_TANGENT].size() == arrays[Mesh.ARRAY_VERTEX].size() * 4
