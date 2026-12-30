extends RefCounted
## The family's compact hatchback. The source is in Hillside/auto/build.py.
## Keep the existing staging pivot and orientation. Mesh coordinates face -Z.

const MODEL := "res://levels/act_i/sunlit_hollow/car_model/body.bin"
static var cached: ArrayMesh

func finish(name: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var colors := {
		"paint": "edc38d", "paint2": "ce9d67", "seam": "624834",
		"chrome": "cbd0cb", "rubber": "322d28", "tread": "25221f",
		"wheel": "d5bb88", "mirror": "aabcc0", "glass": "9cb1b9",
		"amber": "e88727", "red": "ac3321", "lamp": "e5ddbd",
		"lens": "b9b398", "interior": "58473a", "seat": "a36b3d",
		"stitch": "c08b55", "grille": "302b24"
	}
	m.albedo_color = Color(colors.get(name, "b9a283"))
	m.roughness = 0.73
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match name:
		"paint", "paint2":
			# A broad enamel highlight on the curved door. Keep the sharper
			# glint on its trim and mirror, especially in the low exit view.
			m.roughness = 0.43
			m.metallic = 0.10
			m.clearcoat_enabled = true
			m.clearcoat = 0.46
			m.clearcoat_roughness = 0.34
		"chrome", "mirror":
			m.roughness = 0.24
			m.metallic = 0.61
		"glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = 0.13
			m.roughness = 0.16
			m.metallic = 0.10
		"lamp", "lens", "amber", "red":
			m.roughness = 0.25
			m.metallic = 0.17
	return m

## The luggage rack has four flat rubber soles on a curved roof. The inner
## corners used to poke through above the rear seat. Fit just the rubber,
## keeping the chrome and the top of each mounting block exactly in place.
static func _seat_rack_feet(arrays: Array) -> void:
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in points.size():
		var p := points[i]
		var rear := p.z > 0.5
		var sole := 1.74114 if rear else 1.751
		var u := absf(p.x) - 0.51
		var v := p.z - (1.15 if rear else -0.28)
		if absf(u) > 0.0651 or absf(v) > 0.0901 or p.y < sole - 0.0001 or p.y > sole + 0.0601:
			continue
		# Quadratic fits over each 130 by 180 mm footprint of the SHCAR01
		# panel. A quarter millimetre keeps the two triangulations distinct.
		var slope := Vector2(-0.18782, -0.12992) if rear else Vector2(-0.17846, 0.11661)
		var bend := Vector3(-0.19252, -0.03209, -0.03761) if rear else Vector3(-0.16810, 0.01713, -0.03893)
		var roof := (1.74505 if rear else 1.75489) + slope.dot(Vector2(u, v)) \
			+ bend.dot(Vector3(u * u, u * v, v * v))
		var raise_by := roof + 0.00025 - sole
		var weight := clampf(1.0 - (p.y - sole) / 0.06, 0.0, 1.0)
		points[i].y += raise_by * weight
		# Apply the inverse transpose of this local squeeze to the round rim.
		var dx := (slope.x + 2.0 * bend.x * u + bend.y * v) * signf(p.x)
		var dz := slope.y + bend.y * u + 2.0 * bend.z * v
		var n := normals[i]
		var y := n.y / (1.0 - raise_by / 0.06)
		normals[i] = Vector3(n.x - weight * dx * y, y, n.z - weight * dz * y).normalized()
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals

func load_model() -> ArrayMesh:
	if cached:
		return cached
	var f := FileAccess.open(MODEL, FileAccess.READ)
	if not f or f.get_buffer(8).get_string_from_ascii() != "SHCAR01":
		push_error("Cannot load the family car model")
		return null
	var result := ArrayMesh.new()
	var count := f.get_32()
	for i in count:
		var name_size := f.get_32()
		var vertices := f.get_32()
		var indices := f.get_32()
		var name := f.get_buffer(name_size).get_string_from_ascii()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(vertices * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(vertices * 12).to_vector3_array()
		a[Mesh.ARRAY_INDEX] = f.get_buffer(indices * 4).to_int32_array()
		if name == "rubber":
			_seat_rack_feet(a)
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		result.surface_set_material(i, finish(name))
	cached = result
	return cached

func build(host: Node3D) -> void:
	var mesh := load_model()
	if not mesh:
		return
	for child in host.get_children():
		if child is MeshInstance3D:
			child.hide()
	var model := MeshInstance3D.new()
	model.name = "FamilyHatchback"
	model.mesh = mesh
	host.add_child(model)
