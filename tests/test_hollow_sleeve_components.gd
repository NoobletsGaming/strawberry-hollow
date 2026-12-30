extends "res://tests/sandboxed_test.gd"
## Read-only inspection of the grouped knit and frame meshes at the wrists.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SURFACES := preload("res://features/character/finishes/garment_weave.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var visual := CHIBI.instantiate() as Node3D
	root.add_child(visual)
	var rig := visual.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		visual.free()
		quit(1)
		return
	var to_rig := SURFACES.relative_to(rig, visual).affine_inverse()
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		var name := str(part.name).to_lower()
		if part.skin == null or part.mesh == null or not ("group honey cream ribbing" in name or "group ribbing and goggle frame" in name): continue
		for surface in part.mesh.get_surface_count():
			_components(part, surface, rig, to_rig * SURFACES.relative_to(part, visual))
	visual.free()
	await process_frame
	await process_frame
	print("HOLLOW SLEEVE COMPONENTS COMPLETE")
	quit(0)

func _root(parent: PackedInt32Array, index: int) -> int:
	var result := index
	while parent[result] != result: result = parent[result]
	while parent[index] != index:
		var next := parent[index]
		parent[index] = result
		index = next
	return result

func _join(parent: PackedInt32Array, a: int, b: int) -> void:
	parent[_root(parent, a)] = _root(parent, b)

func _components(part: MeshInstance3D, surface: int, rig: Skeleton3D, to_rig: Transform3D) -> void:
	var arrays := part.mesh.surface_get_arrays(surface)
	if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array or not arrays[Mesh.ARRAY_BONES] is PackedInt32Array \
		or not arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array: return
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vertices.is_empty(): return
	var stride := int(float(bones.size()) / float(vertices.size()))
	if stride < 1: return
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	var positions: Dictionary = {}
	for i in vertices.size():
		parent[i] = i
		var p := vertices[i] * 100000.
		var key := Vector3i(roundi(p.x), roundi(p.y), roundi(p.z))
		if positions.has(key): _join(parent, i, int(positions[key]))
		else: positions[key] = i
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
	else:
		for i in vertices.size(): indices.append(i)
	for i in range(0, indices.size() - 2, 3):
		_join(parent, indices[i], indices[i + 1])
		_join(parent, indices[i], indices[i + 2])
	var left := rig.get_bone_global_rest(rig.find_bone("hand_l")).origin
	var right := rig.get_bone_global_rest(rig.find_bone("hand_r")).origin
	var groups: Dictionary = {}
	for i in vertices.size():
		var id := _root(parent, i)
		if not groups.has(id): groups[id] = {"n":0, "sum":Vector3.ZERO, "left":INF, "right":INF, "hand":0.}
		var g: Dictionary = groups[id]
		var p := to_rig * vertices[i]
		g.n += 1
		g.sum += p
		g.left = minf(float(g.left), p.distance_to(left))
		g.right = minf(float(g.right), p.distance_to(right))
		for j in stride:
			var bind := bones[i * stride + j]
			if bind < 0 or bind >= part.skin.get_bind_count(): continue
			var bone_name := String(part.skin.get_bind_name(bind)).to_lower()
			if bone_name.is_empty() and part.skin.get_bind_bone(bind) >= 0:
				bone_name = rig.get_bone_name(part.skin.get_bind_bone(bind)).to_lower()
			if bone_name == "hand_l" or bone_name == "hand_r": g.hand += weights[i * stride + j]
	var mat := part.get_active_material(surface)
	for id: int in groups:
		var g: Dictionary = groups[id]
		if minf(float(g.left), float(g.right)) > .09: continue
		var sum: Vector3 = g.sum
		print("WRIST COMPONENT ", part.name, " surface=", surface, " mat=", mat.resource_name if mat != null else "none",
			" n=", g.n, " center=", sum / float(g.n), " min_l=", g.left,
			" min_r=", g.right, " hand_fraction=", float(g.hand) / float(g.n))
