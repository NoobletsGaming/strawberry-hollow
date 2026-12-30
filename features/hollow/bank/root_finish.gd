extends RefCounted
## Dress the shared catching root after it has been instantiated. The source
## meshes, transforms, contact markers and collision remain untouched.

const FINISH := preload("res://features/hollow/bank/root_finish.gdshader")
const APPLIED := &"bank_root_finished"


static func dress(root: Node3D) -> bool:
	if not is_instance_valid(root):
		return false
	if root.has_meta(APPLIED):
		return true
	var visual := root.get_node_or_null("Visual") as Node3D
	if not visual:
		return false
	var parts: Array = []
	var found := {"bark": false, "moss": false, "ribbon": false}
	for item in visual.find_children("*", "MeshInstance3D", true, false):
		var instance := item as MeshInstance3D
		if not instance.mesh:
			continue
		var name_lower := str(instance.name).to_lower()
		var tail := 2 if name_lower.contains("longtail") else 1 if name_lower.contains("shorttail") else 0
		for surface in instance.mesh.get_surface_count():
			var original := instance.mesh.surface_get_material(surface) as BaseMaterial3D
			if not original:
				continue
			var label := original.resource_name.to_lower()
			var kind := -1
			if "weathered oak bark" in label:
				kind = 0
				found.bark = true
			elif label.begins_with("moss"):
				kind = 1
				found.moss = true
			elif label.begins_with("ribbon"):
				kind = 2
				found.ribbon = true
			if kind >= 0:
				parts.append([instance, surface, original, kind, tail])
	if not (found.bark and found.moss and found.ribbon):
		return false

	var finishes := {}
	for part: Array in parts:
		var instance: MeshInstance3D = part[0]
		var original: BaseMaterial3D = part[2]
		var key := "%d_%d_%s" % [original.get_instance_id(), part[3], part[4]]
		if not finishes.has(key):
			finishes[key] = _material(original, part[3], part[4])
		instance.set_surface_override_material(part[1], finishes[key])
		# The first cloth surface supplies the free-edge coordinates. Each fray
		# uses the same deformation as the tail, in the same mesh space.
		if part[4] and part[1] == 0:
			_fray(instance, finishes[key] as ShaderMaterial)
	root.set_meta(APPLIED, true)
	return true


static func _material(original: BaseMaterial3D, kind: int, tail: int) -> ShaderMaterial:
	var finish := ShaderMaterial.new()
	finish.shader = FINISH
	finish.set_shader_parameter(&"kind", kind)
	finish.set_shader_parameter(&"base_color", original.albedo_color)
	finish.set_shader_parameter(&"vertex_pigment", original.vertex_color_use_as_albedo)
	finish.set_shader_parameter(&"free_tail", tail != 0)
	finish.set_shader_parameter(&"tail_extent", 0.145 if tail == 2 else 0.061)
	return finish


static func _fray(tail: MeshInstance3D, finish: ShaderMaterial) -> void:
	var arrays := tail.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	if points.is_empty() or normals.size() != points.size() or uv.size() != points.size():
		return
	var vertices := PackedVector3Array()
	var directions := PackedVector3Array()
	var tex := PackedVector2Array()
	var indices := PackedInt32Array()
	var seen := {}
	for i in points.size():
		if uv[i].x < 0.998:
			continue
		var strand := roundi(uv[i].y * 1000.0)
		if seen.has(strand):
			continue
		seen[strand] = true
		var near := -1
		var score := INF
		for j in points.size():
			if uv[j].x < 0.88 or uv[j].x > 0.985:
				continue
			var error := absf(uv[j].y - uv[i].y) + absf(uv[j].x - 0.95) * 0.25
			if error < score:
				score = error
				near = j
		if near < 0:
			continue
		var normal := normals[i].normalized()
		var along := (points[i] - points[near]).normalized()
		var side := along.cross(normal).normalized()
		if along.length_squared() < 0.5 or side.length_squared() < 0.5:
			continue
		var length_ := 0.0014 + 0.0021 * (0.5 + 0.5 * sin(strand * 2.31))
		var bend := 0.0008 * sin(strand * 1.71)
		var first := vertices.size()
		for row in 4:
			var t := float(row) / 3.0
			var centre := points[i] + along * (length_ * t) + side * (bend * t * t)
			var width := 0.00022 * (1.0 - t * 0.94)
			vertices.append(centre - side * width)
			vertices.append(centre + side * width)
			directions.append(normal)
			directions.append(normal)
			# Match the source edge's flutter and fold exactly at attachment.
			tex.append(Vector2(1.0, uv[i].y))
			tex.append(Vector2(1.0, uv[i].y))
			if row > 0:
				var a := first + (row - 1) * 2
				indices.append_array(PackedInt32Array([a, a + 1, a + 2, a + 2, a + 1, a + 3]))
	if vertices.is_empty():
		return
	var arrays_out := []
	arrays_out.resize(Mesh.ARRAY_MAX)
	arrays_out[Mesh.ARRAY_VERTEX] = vertices
	arrays_out[Mesh.ARRAY_NORMAL] = directions
	arrays_out[Mesh.ARRAY_TEX_UV] = tex
	arrays_out[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_out)
	mesh.surface_set_material(0, finish)
	var fibres := MeshInstance3D.new()
	fibres.name = "LinenFray"
	fibres.mesh = mesh
	fibres.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tail.add_child(fibres)
