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
			m.roughness = 0.35
			m.metallic = 0.14
			m.clearcoat_enabled = true
			m.clearcoat = 0.7
			m.clearcoat_roughness = 0.25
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
