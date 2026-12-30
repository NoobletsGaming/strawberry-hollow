extends RefCounted
## A small knitted roll at the top of each native sock. The roll follows the
## calf bone and leaves the imported clothing, skin and skeleton untouched.

const FIBRES := preload("res://features/character/finishes/fibre_maps.gd")

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	var socks: MeshInstance3D
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if mat != null and "everyday socks" in mat.resource_name.to_lower():
				socks = part
				break
		if socks != null: break
	if socks == null: return
	var to_rig := rig.global_transform.affine_inverse() * socks.global_transform
	var vertices := PackedVector3Array()
	for surface in socks.mesh.get_surface_count():
		var arrays := socks.mesh.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			for p: Vector3 in arrays[Mesh.ARRAY_VERTEX]: vertices.append(to_rig * p)
	if vertices.is_empty(): return
	var top := -INF
	for p in vertices: top = maxf(top, p.y)
	var material := StandardMaterial3D.new()
	material.resource_name = "Everyday sock rolls"
	material.albedo_color = Color("#e8d4b2")
	material.albedo_texture = FIBRES.rib_colour()
	material.normal_enabled = true
	material.normal_texture = FIBRES.rib_normal()
	material.normal_scale = .36
	material.roughness = .90
	material.metallic_specular = .18
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side in ["_l", "_r"]:
		var calf := rig.find_bone("calf" + side)
		if calf < 0 or rig.has_node("ChibiSockRoll" + side): continue
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for p in vertices:
			if p.y < top - .018 or (p.x >= 0.) != (side == "_l"): continue
			lo = lo.min(p)
			hi = hi.max(p)
		if not is_finite(lo.x) or not is_finite(hi.x): continue
		var center := (lo + hi) * .5
		var radii := (hi - lo) * .5
		if radii.x < .02 or radii.z < .02: continue
		var rest := rig.get_bone_global_rest(calf)
		var mesh := _roll(rest.affine_inverse(), center, radii, top)
		var joint := BoneAttachment3D.new()
		joint.name = "ChibiSockRoll" + side
		joint.bone_name = "calf" + side
		rig.add_child(joint)
		var cuff := MeshInstance3D.new()
		cuff.name = "Everyday socks roll" + side
		cuff.mesh = mesh
		cuff.material_override = material
		joint.add_child(cuff)

static func _roll(to_bone: Transform3D, center: Vector3, radii: Vector3, top: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var widths := [.45, .72, .90, 1.00, 1.04, 1.10, 1.12, 1.08, 1.00, .88, .68, .40]
	var levels := [-.019, -.022, -.023, -.020, -.015, -.009, -.003, .003, .007, .008, .005, .002]
	var slopes := [-8., -4., -2., -.35, -.12, 0., .15, .48, 1., 2., 4., 8.]
	const SEGMENTS := 192
	for ring in widths.size():
		for i in range(SEGMENTS + 1):
			var a := TAU * float(i) / SEGMENTS
			var rib := 1. + .016 * cos(32. * a)
			var p := Vector3(center.x + cos(a) * radii.x * widths[ring] * rib,
				top + levels[ring], center.z + sin(a) * radii.z * widths[ring] * rib)
			var n := Vector3(cos(a), slopes[ring], sin(a)).normalized()
			surface.set_normal((to_bone.basis * n).normalized())
			surface.set_uv(Vector2(float(i) / SEGMENTS * 2., float(ring) / (widths.size() - 1)))
			surface.add_vertex(to_bone * p)
	for ring in widths.size() - 1:
		for i in SEGMENTS:
			var a := ring * (SEGMENTS + 1) + i
			var b := a + SEGMENTS + 1
			surface.add_index(a)
			surface.add_index(a + 1)
			surface.add_index(b)
			surface.add_index(a + 1)
			surface.add_index(b + 1)
			surface.add_index(b)
	surface.generate_tangents()
	return surface.commit()
