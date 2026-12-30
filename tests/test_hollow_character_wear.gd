extends "res://tests/sandboxed_test.gd"
## Dust follows the native skin and reset restores the exact clean resources.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const WEAR := preload("res://features/character/finishes/character_wear.gd")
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
	var second := VISUAL.instantiate() as Node3D
	root.add_child(first)
	root.add_child(second)
	var rig := first.get_node("Armature/Skeleton3D") as Skeleton3D
	var other_rig := second.get_node("Armature/Skeleton3D") as Skeleton3D
	var clean := _snapshot(rig)
	var other := _snapshot(other_rig)
	var wear := WEAR.new()
	wear.setup(rig)
	wear.set_dusty(true)
	var changed := 0
	var intact := true
	var attached := false
	var painted_surfaces := 0
	var worn_meshes: Dictionary = {}
	for part: MeshInstance3D in clean:
		var original: Dictionary = clean[part]
		if part.mesh == original.mesh: continue
		changed += 1
		worn_meshes[part] = part.mesh
		intact = intact and part.skin == original.skin and part.skeleton == original.skeleton
		var source := original.mesh as ArrayMesh
		var painted := part.mesh as ArrayMesh
		if source == null or painted == null or source.get_surface_count() != painted.get_surface_count():
			intact = false
			continue
		for surface in source.get_surface_count():
			var a := source.surface_get_arrays(surface)
			var b := painted.surface_get_arrays(surface)
			for channel in [Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
				if a[channel] != b[channel]: intact = false
			if a[Mesh.ARRAY_VERTEX] is PackedVector3Array and b[Mesh.ARRAY_VERTEX] is PackedVector3Array:
				var va: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var vb: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
				if va.size() != vb.size(): intact = false
				else:
					for i in va.size():
						if va[i].distance_to(vb[i]) > .00001: intact = false
			if a[Mesh.ARRAY_COLOR] != b[Mesh.ARRAY_COLOR]: intact = false
			var rest: Variant = b[Mesh.ARRAY_CUSTOM0]
			var after := part.get_active_material(surface)
			if rest is PackedFloat32Array and rest.size() > 0:
				painted_surfaces += 1
				var vertices: PackedVector3Array = b[Mesh.ARRAY_VERTEX]
				if rest.size() != vertices.size() * 4: intact = false
				var pass_material := after.next_pass as ShaderMaterial if after != null else null
				if pass_material == null or pass_material.shader == null:
					intact = false
				else:
					var kind: Variant = pass_material.get_shader_parameter("surface_kind")
					attached = attached or (kind is int and kind >= 1 and kind <= 3)
			var before: Material = original.active[surface]
			if before != null and (after == null or before.resource_name != after.resource_name): intact = false
	_check(changed >= 3 and painted_surfaces >= 3 and attached, "Skin, shorts and footwear have bind-space earth passes")
	_check(intact, "Dust retains positions, skin weights, UVs, indices and material names")
	_check(_is_clean(other), "A second character retains its shared clean resources")
	wear.set_dusty(false)
	_check(_is_clean(clean), "Reset restores the exact original meshes and material overrides")
	wear.set_dusty(true)
	var reused := true
	for part: MeshInstance3D in worn_meshes:
		if part.mesh != worn_meshes[part]: reused = false
	_check(reused, "Repeated wear uses the same cached meshes")
	wear.setup(rig)
	_check(_is_clean(clean), "Setting up again clears the previous wear")
	wear.set_slipped(true)
	var sleeve := false
	var other_soil_off := true
	for part: MeshInstance3D in clean:
		if part.mesh == clean[part].mesh: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if mat == null or not mat.next_pass is ShaderMaterial: continue
			var earth := mat.next_pass as ShaderMaterial
			var kind: Variant = earth.get_shader_parameter("surface_kind")
			var enabled: Variant = earth.get_shader_parameter("enabled")
			if kind == 4: sleeve = sleeve or enabled == 1.0
			elif kind in [1, 2, 3] and enabled != 0.0: other_soil_off = false
	_check(sleeve and other_soil_off, "A slip marks the sleeve independently of trail dirt")
	wear.set_slipped(false)
	_check(_is_clean(clean), "Clearing the slip restores the original surfaces")
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW CHARACTER WEAR ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)

func _snapshot(rig: Skeleton3D) -> Dictionary:
	var result: Dictionary = {}
	for child in rig.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		var overrides: Array[Material] = []
		var active: Array[Material] = []
		for surface in part.mesh.get_surface_count():
			overrides.append(part.get_surface_override_material(surface))
			active.append(part.get_active_material(surface))
		result[part] = {"mesh":part.mesh, "skin":part.skin, "skeleton":part.skeleton,
			"overrides":overrides, "active":active}
	return result

func _is_clean(snapshot: Dictionary) -> bool:
	for part: MeshInstance3D in snapshot:
		var original: Dictionary = snapshot[part]
		if part.mesh != original.mesh or part.skin != original.skin or part.skeleton != original.skeleton:
			return false
		for surface in part.mesh.get_surface_count():
			if part.get_surface_override_material(surface) != original.overrides[surface] \
					or part.get_active_material(surface) != original.active[surface]: return false
	return true
