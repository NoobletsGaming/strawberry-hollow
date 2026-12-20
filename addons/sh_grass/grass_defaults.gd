@tool
class_name GrassDefaults
extends RefCounted

const SHADER := preload("res://addons/sh_grass/grass.gdshader")
static var _mesh: Mesh
static var _material: ShaderMaterial


static func get_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = SHADER
	return _material


static func get_mesh() -> Mesh:
	if _mesh == null:
		_mesh = _make_tuft()
	return _mesh


static func _make_tuft() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	# Five tapered leaves form one clump. Their differing lean and height keep
	# the silhouette open even when the clump is viewed edge on.
	for blade in 5:
		var angle := float(blade) * 2.399963
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-outward.z, 0.0, outward.x)
		var root := outward * (0.018 + 0.008 * float(blade))
		var height := 0.32 + 0.035 * float((blade * 3) % 5)
		var width := 0.041 + 0.004 * float(blade % 3)
		var middle := root + outward * 0.032 + Vector3.UP * height * 0.57
		var tip := root + outward * (0.061 + 0.010 * float(blade)) + Vector3.UP * height
		var start := vertices.size()
		vertices.append_array(PackedVector3Array([
			root - side * width, root + side * width,
			middle - side * width * 0.82, middle + side * width * 0.82, tip,
		]))
		for vertex in 5:
			normals.append(Vector3.UP)
		uvs.append_array(PackedVector2Array([
			Vector2(0, 0), Vector2(1, 0), Vector2(0, 0.57),
			Vector2(1, 0.57), Vector2(0.5, 1),
		]))
		indices.append_array(PackedInt32Array([
			start, start + 2, start + 1, start + 1, start + 2, start + 3,
			start + 2, start + 4, start + 3,
		]))
	# Short leaves spread around the base and overlap neighboring clumps.
	# Their low UV height limits wind and player displacement.
	for leaf in 5:
		var angle := float(leaf) * TAU / 5.0 + 0.55
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-outward.z, 0.0, outward.x)
		var reach := 0.23 + 0.015 * float(leaf % 4)
		var width := 0.060 + 0.005 * float(leaf % 3)
		var middle := outward * reach * 0.48 + Vector3.UP * (0.047 + 0.005 * float(leaf))
		var tip := outward * reach + Vector3.UP * (0.025 + 0.004 * float(leaf))
		var start := vertices.size()
		vertices.append_array(PackedVector3Array([
			Vector3.ZERO, middle - side * width, middle + side * width, tip,
		]))
		for _vertex in 4:
			normals.append(Vector3.UP)
		# UV.x above 2 identifies the short leaves in the shader.
		uvs.append_array(PackedVector2Array([
			Vector2(2.5, 0.0), Vector2(2.0, 0.18), Vector2(3.0, 0.18), Vector2(2.5, 0.30),
		]))
		indices.append_array(PackedInt32Array([
			start, start + 1, start + 2, start + 1, start + 3, start + 2,
		]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
