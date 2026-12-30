extends RefCounted
## A turned heel counter, piping and pull tab, sampled from the native shoe.
## These small pieces follow the foot bones. The imported mesh stays intact.

static var _meshes: Dictionary = {}
static var _material: StandardMaterial3D

static func apply(visual: Node3D) -> void:
	var rigs := visual.find_children("*", "Skeleton3D", true, false)
	if rigs.is_empty(): return
	var rig := rigs[0] as Skeleton3D
	if rig == null: return
	var shoe: MeshInstance3D
	var shoe_material: StandardMaterial3D
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or part.mesh == null: continue
		for surface in part.mesh.get_surface_count():
			var mat := part.get_active_material(surface) as StandardMaterial3D
			if mat != null and "everyday sneakers | apricot" in mat.resource_name.to_lower():
				shoe = part
				shoe_material = mat
				break
		if shoe != null: break
	if shoe == null or shoe_material == null: return
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.resource_name = "Everyday sneaker heel finish"
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.roughness = .73
		_material.metallic_specular = .22
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var to_rig := rig.global_transform.affine_inverse() * shoe.global_transform
	var triangles := _heel_triangles(shoe, to_rig)
	if triangles.is_empty(): return
	for side in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot < 0 or rig.has_node("ChibiHeelDetail" + side): continue
		var rest := rig.get_bone_global_rest(foot)
		var key := "%s:%s:%s:%s" % [shoe.mesh.get_instance_id(), side, to_rig, shoe_material.albedo_color]
		var mesh: ArrayMesh = _meshes.get(key)
		if mesh == null:
			var relevant: Array = []
			for triangle: PackedVector3Array in triangles:
				var center := (triangle[0] + triangle[1] + triangle[2]) / 3.
				if (center.x >= 0.) == (rest.origin.x >= 0.): relevant.append(triangle)
			mesh = _make_heel(relevant, rest.affine_inverse(), rest.origin)
			if mesh == null: continue
			_meshes[key] = mesh
		var joint := BoneAttachment3D.new()
		joint.name = "ChibiHeelDetail" + side
		joint.set_meta("outfit_trainer_detail", true)
		joint.bone_name = "foot" + side
		rig.add_child(joint)
		var detail := MeshInstance3D.new()
		# The wardrobe also controls these pieces when the trainers are removed.
		detail.name = "Heel counter" + side
		detail.mesh = mesh
		detail.material_override = _material
		joint.add_child(detail)

static func _heel_triangles(shoe: MeshInstance3D, to_rig: Transform3D) -> Array:
	var triangles: Array = []
	for surface in shoe.mesh.get_surface_count():
		var arrays := shoe.mesh.surface_get_arrays(surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] is PackedVector3Array: normals = arrays[Mesh.ARRAY_NORMAL]
		var normal_basis := to_rig.basis.inverse().transposed()
		var indices := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array: indices = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			for i in vertices.size(): indices.append(i)
		for i in range(0, indices.size() - 2, 3):
			var a := to_rig * vertices[indices[i]]
			var b := to_rig * vertices[indices[i + 1]]
			var c := to_rig * vertices[indices[i + 2]]
			var mid := (a + b + c) / 3.
			if mid.z < .065 and mid.y > .02 and mid.y < .14:
				var triangle := PackedVector3Array([a, b, c])
				var face := (b - a).cross(c - a).normalized()
				for j in 3:
					var index := indices[i + j]
					triangle.append((normal_basis * normals[index]).normalized() if index < normals.size() else face)
				triangles.append(triangle)
	return triangles

static func _make_heel(triangles: Array, to_bone: Transform3D, foot: Vector3) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var count := 0
	count += _panel(surface, triangles, to_bone, foot, 1, Color("#dba789"))
	count += _panel(surface, triangles, to_bone, foot, 2, Color("#cba4df"))
	if count == 0: return null
	return surface.commit()

static func _panel(surface: SurfaceTool, triangles: Array, to_bone: Transform3D,
		foot: Vector3, kind: int, colour: Color) -> int:
	var columns := 32 if kind != 2 else 10
	var rows := 6 if kind != 1 else 2
	var points: Array = []
	var normals: Array = []
	for row in range(rows + 1):
		var t := float(row) / rows
		var line := PackedVector3Array()
		var normal_line := PackedVector3Array()
		for col in range(columns + 1):
			var u := float(col) / columns
			var angle := lerpf(-1.05, 1.05, u)
			if kind == 2: angle = lerpf(-.18, .18, u) * (.72 + .28 * sin(PI * t))
			var top := .067 + .038 * cos(angle * .90)
			var y := lerpf(.041, top, t)
			if kind == 1: y = top + lerpf(-.0018, .0018, t)
			if kind == 2: y = lerpf(.094, .119, t)
			var radial := Vector3(sin(angle), 0., -cos(angle))
			var origin := Vector3(foot.x, y, foot.z)
			var sample := _sample(triangles, origin, radial)
			var p := Vector3(INF, INF, INF)
			var n := radial
			if sample.size() == 2:
				n = sample[1]
				p = to_bone * (sample[0] + n * (.0025 if kind != 0 else .0012))
			n = (to_bone.basis * n).normalized()
			line.append(p)
			normal_line.append(n)
		points.append(line)
		normals.append(normal_line)
	var count := 0
	for row in rows:
		for col in columns:
			var corners := [Vector2i(col, row), Vector2i(col + 1, row),
				Vector2i(col + 1, row + 1), Vector2i(col, row + 1)]
			var valid := true
			for corner: Vector2i in corners:
				var p: Vector3 = points[corner.y][corner.x]
				if not is_finite(p.x): valid = false
			if not valid: continue
			for index in [0, 2, 1, 0, 3, 2]:
				var corner: Vector2i = corners[index]
				surface.set_color(colour)
				surface.set_normal(normals[corner.y][corner.x])
				surface.add_vertex(points[corner.y][corner.x])
			count += 1
	return count

static func _sample(triangles: Array, origin: Vector3, radial: Vector3) -> PackedVector3Array:
	var best := -1.
	var point := PackedVector3Array()
	for triangle: PackedVector3Array in triangles:
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin, radial, triangle[0], triangle[1], triangle[2])
		if hit == null: continue
		var p: Vector3 = hit
		var distance := (p - origin).dot(radial)
		if distance > best and distance < .15:
			best = distance
			var bary := Geometry3D.get_triangle_barycentric_coords(p, triangle[0], triangle[1], triangle[2])
			var normal := (triangle[3] * bary.x + triangle[4] * bary.y + triangle[5] * bary.z).normalized()
			if normal.dot(radial) < 0.: normal = -normal
			point = PackedVector3Array([p, normal])
	return point
