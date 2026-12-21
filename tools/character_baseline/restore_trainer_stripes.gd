extends SceneTree
## Restore the lateral stripes of the Adaptive Chibi trainers.
## Run through tools/launch.gd with a throwaway profile. This edits the shared
## packed character, so every instance gets the same skinned wardrobe parts.

const SCENE := "res://assets/characters/chibi_personality.scn"
const ORIGINAL := "Group Goggle strap | lavender"
const INNER := "Group Everyday sneakers | lavender stripes inner"
const OUTER := "Group Everyday sneakers | lavender stripes outer"

func _initialize() -> void:
	var packed := load(SCENE) as PackedScene
	if packed == null:
		fail("Cannot load the character scene")
		return
	var character := packed.instantiate()
	var rig := character.find_child("Skeleton3D", true, false) as Skeleton3D
	if rig == null:
		character.free()
		fail("Cannot find the character skeleton")
		return
	var inner := rig.get_node_or_null(NodePath(ORIGINAL)) as MeshInstance3D
	if inner == null:
		inner = rig.get_node_or_null(NodePath(INNER)) as MeshInstance3D
	if inner == null or inner.mesh == null or inner.skin == null:
		character.free()
		fail("Cannot find the original skinned trainer stripes")
		return
	var existing := rig.get_node_or_null(NodePath(OUTER))
	if existing != null:
		rig.remove_child(existing)
		existing.free()

	# The source was mislabeled as a goggle strap. Its rest-space geometry
	# sits on the inside faces of the shoes, and is already bound to the feet.
	inner.name = INNER
	var lavender := StandardMaterial3D.new()
	lavender.resource_name = "Sneaker stripes | lavender"
	lavender.albedo_color = Color(0.7548, 0.5271, 0.8962, 1.0)
	var inner_mesh := inner.mesh.duplicate() as ArrayMesh
	if inner_mesh == null or inner_mesh.get_surface_count() != 1:
		character.free()
		fail("Unexpected trainer stripe surface")
		return
	inner_mesh.surface_set_material(0, lavender)
	inner.mesh = inner_mesh

	# Fit two bands to the outside of each upper. The original inside bands
	# curve over the vamp, so reflecting them clips at the welt on the outside.
	var upper := rig.get_node_or_null("Group Everyday sneakers | apricot") as MeshInstance3D
	if upper == null or upper.mesh == null or upper.skin == null:
		character.free()
		fail("Cannot find the skinned shoe upper")
		return
	var upper_arrays := upper.mesh.surface_get_arrays(0)
	var outer_mesh := fit_outer_bands(upper_arrays, lavender)
	if outer_mesh == null:
		character.free()
		fail("Could not fit the outer bands to the shoe upper")
		return
	var outer := MeshInstance3D.new()
	outer.name = OUTER
	outer.mesh = outer_mesh
	outer.skin = upper.skin
	outer.skeleton = NodePath("..")
	outer.transform = upper.transform
	rig.add_child(outer)
	outer.owner = character

	var result := PackedScene.new()
	var err := result.pack(character)
	if err == OK:
		err = ResourceSaver.save(result, SCENE)
	character.free()
	if err != OK:
		fail("Could not save the character scene: %s" % error_string(err))
		return
	print("Restored skinned trainer stripes in ", SCENE)
	quit(0)

## Intersect a line parallel to X with the upper in rest space. The outermost
## intersection on the requested foot is the visible surface of that shoe.
func upper_point(arrays: Array, side: float, y: float, z: float) -> Dictionary:
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var best := -INF
	var result := {}
	for i in range(0, ix.size(), 3):
		var ids := [ix[i], ix[i + 1], ix[i + 2]]
		var a := v[ids[0]]
		var b := v[ids[1]]
		var c := v[ids[2]]
		var det := (b.y - a.y) * (c.z - a.z) - (c.y - a.y) * (b.z - a.z)
		if absf(det) < 0.0000000001:
			continue
		var u := ((y - a.y) * (c.z - a.z) - (c.y - a.y) * (z - a.z)) / det
		var w := ((b.y - a.y) * (z - a.z) - (y - a.y) * (b.z - a.z)) / det
		var t := 1.0 - u - w
		if minf(t, minf(u, w)) < -0.00001:
			continue
		var p := a * t + b * u + c * w
		if p.x * side <= 0.0 or p.x * side <= best:
			continue
		best = p.x * side
		var normal := (n[ids[0]] * t + n[ids[1]] * u + n[ids[2]] * w).normalized()
		var influences := {}
		var bary := [t, u, w]
		for j in 3:
			for k in 4:
				var offset: int = ids[j] * 4 + k
				var bone := bones[offset]
				influences[bone] = float(influences.get(bone, 0.0)) + weights[offset] * bary[j]
		result = {"point": p, "normal": normal, "influences": influences}
	return result


func fit_outer_bands(upper_arrays: Array, material: Material) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	const ROWS := 12
	const COLS := 3
	for side in [-1.0, 1.0]:
		for band in 2:
			var base := vertices.size()
			for row in ROWS:
				var t := float(row) / float(ROWS - 1)
				# Meet the welt just above its upper edge and tuck under the laces.
				var y := lerpf(0.031, 0.083, t)
				var center_z := lerpf(-0.004 + 0.032 * band, 0.036 + 0.032 * band, t)
				var width := 0.009 * (0.8 if row == 0 or row == ROWS - 1 else 1.0)
				for col in COLS:
					var z := center_z + width * (float(col) - 1.0)
					var hit := upper_point(upper_arrays, side, y, z)
					if hit.is_empty():
						return null
					var normal: Vector3 = hit.normal
					vertices.append((hit.point as Vector3) + normal * 0.0015)
					normals.append(normal)
					var influences: Dictionary = hit.influences
					var sorted := influences.keys()
					sorted.sort_custom(func(a, b): return influences[a] > influences[b])
					var total := 0.0
					for k in mini(4, sorted.size()):
						total += maxf(0.0, influences[sorted[k]])
					if total < 0.00001:
						return null
					for k in 4:
						if k < sorted.size():
							bones.append(sorted[k])
							weights.append(maxf(0.0, influences[sorted[k]]) / total)
						else:
							bones.append(0)
							weights.append(0.0)
			for row in ROWS - 1:
				for col in COLS - 1:
					var a := base + row * COLS + col
					for tri in [[a, a + 1, a + COLS], [a + 1, a + COLS + 1, a + COLS]]:
						var cross := (vertices[tri[1]] - vertices[tri[0]]).cross(vertices[tri[2]] - vertices[tri[0]])
						if cross.dot(normals[tri[0]]) > 0.0:
							indices.append_array(PackedInt32Array([tri[0], tri[2], tri[1]]))
						else:
							indices.append_array(PackedInt32Array(tri))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


func fail(message: String) -> void:
	printerr(message)
	quit(1)
