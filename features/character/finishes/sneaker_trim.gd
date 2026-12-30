extends RefCounted
## The small sewn details follow the imported shoes and their foot bones.
## All repeated stitches and cords share one surface per shoe.

static var _meshes: Dictionary = {}
static var _material: StandardMaterial3D

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	var laces: MeshInstance3D
	var stripes: Array[MeshInstance3D] = []
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface)
			if mat == null: continue
			var label := mat.resource_name.to_lower()
			if "everyday laces" in label: laces = part
			if ("lavender stripes" in str(part.name).to_lower() or "sneaker stripes" in label) \
					and not stripes.has(part): stripes.append(part)
	if laces == null: return
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.resource_name = "Sneaker cord and stitching"
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = .88
		_material.metallic_specular = .16
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot < 0 or rig.has_node("ChibiSneakerTrim" + side): continue
		var rest := rig.get_bone_global_rest(foot)
		var key := "%s:%s:%s" % [laces.mesh.get_instance_id(), side, stripes.size()]
		var mesh: ArrayMesh = _meshes.get(key)
		if mesh == null:
			var surface := SurfaceTool.new()
			surface.begin(Mesh.PRIMITIVE_TRIANGLES)
			var inverse := rest.affine_inverse()
			var to_rig := rig.global_transform.affine_inverse() * laces.global_transform
			var knot := _lace_knot(laces, to_rig, rest.origin)
			_bow(surface, inverse, knot)
			var stitch_count := 0
			for stripe in stripes:
				to_rig = rig.global_transform.affine_inverse() * stripe.global_transform
				stitch_count += _stitches(surface, inverse, to_rig, stripe, rest.origin)
			surface.index()
			mesh = surface.commit()
			mesh.set_meta("stitch_count", stitch_count)
			_meshes[key] = mesh
		var joint := BoneAttachment3D.new()
		joint.name = "ChibiSneakerTrim" + side
		joint.set_meta("outfit_trainer_detail", true)
		joint.bone_name = "foot" + side
		rig.add_child(joint)
		var detail := MeshInstance3D.new()
		detail.name = "Lace and stitching" + side
		detail.mesh = mesh
		detail.material_override = _material
		joint.add_child(detail)

static func _lace_knot(laces: MeshInstance3D, to_rig: Transform3D, foot: Vector3) -> Vector3:
	# Locate the uppermost lace near the back of the tongue on each shoe.
	var sum_x := 0.
	var count := 0
	var height := -INF
	for surface in laces.mesh.get_surface_count():
		var arrays := laces.mesh.surface_get_arrays(surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: continue
		for v: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			var p := to_rig * v
			if absf(p.x - foot.x) < .035 and p.z > .032 and p.z < .057 and p.y > .110:
				sum_x += p.x
				count += 1
				height = maxf(height, p.y)
	var x := clampf(sum_x / count, foot.x - .012, foot.x + .012) if count > 0 else foot.x
	var y := clampf(height + .002, .120, .145) if count > 0 else .129
	return Vector3(x, y, .044)

static func _bow(surface: SurfaceTool, to_bone: Transform3D, knot: Vector3) -> void:
	var cord := Color("#f6dfb9")
	var tip := Color("#e2ba91")
	var paths := [
		[Vector3(-.003, .002, 0), Vector3(-.017, .010, -.007), Vector3(-.033, .016, -.012),
			Vector3(-.043, .014, -.004), Vector3(-.039, .010, .009), Vector3(-.024, .008, .012), Vector3(0, .004, .002)],
		[Vector3(.002, .002, 0), Vector3(.018, .011, -.008), Vector3(.035, .015, -.009),
			Vector3(.043, .012, .002), Vector3(.036, .009, .012), Vector3(.021, .007, .012), Vector3(0, .004, .002)],
		[Vector3(-.002, .001, .001), Vector3(-.011, .004, .012), Vector3(-.022, -.002, .026),
			Vector3(-.030, -.012, .039)],
		[Vector3(.002, .001, .001), Vector3(.012, .003, .013), Vector3(.022, -.005, .027),
			Vector3(.027, -.013, .039)],
	]
	for path: Array in paths:
		var points := _curve(path, knot)
		_tube(surface, to_bone, points, .0036, cord, true)
	# The wrapped knot and the short firm tips of the two free ends.
	var wrap := PackedVector3Array()
	for i in 33:
		var t := float(i) / 32.
		var a := t * TAU * 1.65
		wrap.append(knot + Vector3(lerpf(-.006, .006, t), .0048 * cos(a) + .002, .0048 * sin(a)))
	_tube(surface, to_bone, wrap, .0032, cord, true)
	for side in [-1., 1.]:
		var start := knot + Vector3(side * (.030 if side < 0. else .027), -.012, .039)
		var end := start + Vector3(side * .004, -.005, .008)
		_tube(surface, to_bone, PackedVector3Array([start, start.lerp(end, .5), end]), .0025, tip, false)

static func _curve(points: Array, origin: Vector3) -> PackedVector3Array:
	var curve := PackedVector3Array()
	for i in points.size() - 1:
		var a: Vector3 = points[maxi(0, i - 1)]
		var b: Vector3 = points[i]
		var c: Vector3 = points[i + 1]
		var d: Vector3 = points[mini(points.size() - 1, i + 2)]
		for j in 8:
			var t := float(j) / 8.
			var p := .5 * ((2. * b) + (-a + c) * t + (2. * a - 5. * b + 4. * c - d) * t * t
				+ (-a + 3. * b - 3. * c + d) * t * t * t)
			curve.append(origin + p)
	curve.append(origin + (points.back() as Vector3))
	return curve

static func _stitches(surface: SurfaceTool, to_bone: Transform3D, to_rig: Transform3D,
		stripe: MeshInstance3D, foot: Vector3) -> int:
	var normal_basis := to_rig.basis.inverse().transposed()
	var edges: Dictionary = {}
	for surface_index in stripe.mesh.get_surface_count():
		var arrays := stripe.mesh.surface_get_arrays(surface_index)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: normals = arrays[Mesh.ARRAY_NORMAL]
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			for i in vertices.size(): indices.append(i)
		for i in range(0, indices.size() - 2, 3):
			var ids := [indices[i], indices[i + 1], indices[i + 2]]
			var a := to_rig * vertices[ids[0]]
			var b := to_rig * vertices[ids[1]]
			var c := to_rig * vertices[ids[2]]
			var center := (a + b + c) / 3.
			if (center.x >= 0.) != (foot.x >= 0.): continue
			var n := (b - a).cross(c - a).normalized()
			if n.is_zero_approx(): continue
			if not normals.is_empty():
				var smooth := normal_basis * (normals[ids[0]] + normals[ids[1]] + normals[ids[2]])
				if n.dot(smooth) < 0.: n = -n
			for pair: Array in [[a, b], [b, c], [c, a]]:
				var key := _edge_key(pair[0], pair[1])
				if not edges.has(key): edges[key] = []
				edges[key].append({"a":pair[0], "b":pair[1], "n":n, "center":center})
	var thread := Color("#e6c2ea")
	var stitches := 0
	for records: Array in edges.values():
		var sharp := records.size() == 1
		for r: Dictionary in records:
			if (records[0].n as Vector3).dot(r.n) < .65: sharp = true
		if not sharp: continue
		var chosen: Dictionary = {}
		var score := -.15
		for r: Dictionary in records:
			var center: Vector3 = r.center
			var radial := (center - Vector3(foot.x, .045, .040)).normalized()
			var facing: float = (r.n as Vector3).dot(radial)
			if facing > score:
				score = facing
				chosen = r
		if chosen.is_empty(): continue
		var a: Vector3 = chosen.a
		var b: Vector3 = chosen.b
		var n: Vector3 = chosen.n
		var length := a.distance_to(b)
		if length < .0025: continue
		var direction := (b - a) / length
		var inset: Vector3 = chosen.center - (a + b) * .5
		inset = inset.slide(direction).normalized() * minf(.0016, length * .18)
		var offset := inset + n * .0012
		var count := maxi(1, roundi(length / .006))
		for j in count:
			var start := a + direction * (length * (float(j) + .20) / count) + offset
			var end := a + direction * (length * (float(j) + .74) / count) + offset
			_tube(surface, to_bone, PackedVector3Array([start, end]), .0007, thread, false)
			stitches += 1
	return stitches

static func _edge_key(a: Vector3, b: Vector3) -> String:
	var ka := "%d,%d,%d" % [roundi(a.x * 100000.), roundi(a.y * 100000.), roundi(a.z * 100000.)]
	var kb := "%d,%d,%d" % [roundi(b.x * 100000.), roundi(b.y * 100000.), roundi(b.z * 100000.)]
	return ka + "|" + kb if ka < kb else kb + "|" + ka

static func _tube(surface: SurfaceTool, to_bone: Transform3D, points: PackedVector3Array,
		radius: float, colour: Color, twist: bool) -> void:
	if points.size() < 2: return
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var across := Vector3.ZERO
	var distance := 0.
	const SIDES := 8
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		if tangent.is_zero_approx(): tangent = Vector3.BACK
		if i == 0:
			across = tangent.cross(Vector3.UP).normalized()
			if across.is_zero_approx(): across = tangent.cross(Vector3.RIGHT).normalized()
		else:
			distance += points[i].distance_to(points[i - 1])
			across = across.slide(tangent).normalized()
			if across.is_zero_approx(): across = tangent.cross(Vector3.RIGHT).normalized()
		var other := tangent.cross(across).normalized()
		var ring := PackedVector3Array()
		var normal := PackedVector3Array()
		for j in SIDES:
			var angle := TAU * float(j) / SIDES
			var n := across * cos(angle) + other * sin(angle)
			var ridge := 1. + .045 * cos(3. * angle - distance * TAU / .012) if twist else 1.
			ring.append(to_bone * (points[i] + n * radius * ridge))
			normal.append((to_bone.basis * n).normalized())
		rings.append(ring)
		normals.append(normal)
	for i in points.size() - 1:
		for j in SIDES:
			var next := (j + 1) % SIDES
			for corner: Vector2i in [Vector2i(j, i), Vector2i(next, i), Vector2i(next, i + 1),
				Vector2i(j, i), Vector2i(next, i + 1), Vector2i(j, i + 1)]:
				surface.set_color(colour)
				surface.set_normal(normals[corner.y][corner.x])
				surface.add_vertex(rings[corner.y][corner.x])
