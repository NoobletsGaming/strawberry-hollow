extends RefCounted
## One set of materials and profiles for the workroom, clothes and hand tools.
var _paint: Dictionary = {}
var _oval := SphereMesh.new()
var _pole := CylinderMesh.new()
var _coil := TorusMesh.new()

func _init() -> void:
	_oval.radial_segments = 16
	_oval.rings = 9
	_pole.radial_segments = 8
	_pole.rings = 0
	_pole.height = 1
	_pole.top_radius = 1
	_pole.bottom_radius = 1
	_coil.rings = 32
	_coil.ring_segments = 8
	_coil.inner_radius = 0.82
	_coil.outer_radius = 1.0

func paint(hex: String) -> StandardMaterial3D:
	if _paint.has(hex):
		return _paint[hex]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = 0.80
	mat.metallic_specular = 0.19
	mat.rim_enabled = true
	mat.rim = 0.12
	if hex == "ffdf80":
		mat.albedo_color = Color("c5803e")
		mat.emission_enabled = true
		mat.emission = Color("ff9b3d")
		mat.emission_energy_multiplier = 0.47
	elif hex == "fffbee" or hex == "382029":
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint[hex] = mat
	return mat

func _piece(parent: Node3D, mesh: Mesh, tint: String) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = paint(tint)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)
	return part

func oval(parent: Node3D, pos: Vector3, radii: Vector3, tint: String, tilt := 0.0) -> Node3D:
	var shape := _piece(parent, _oval, tint)
	shape.position = pos
	shape.rotation.z = tilt
	shape.scale = radii * 2.0
	return shape

func loop(parent: Node3D, pos: Vector3, radius: float, tint: String) -> Node3D:
	var shape := _piece(parent, _coil, tint)
	shape.position = pos
	shape.rotation.x = PI * 0.5
	shape.scale = Vector3.ONE * radius
	return shape

func rod(parent: Node3D, a: Vector3, b: Vector3, r: float, tint: String) -> Node3D:
	var shape := _piece(parent, _pole, tint)
	stretch(shape, a, b, r)
	return shape

func stretch(shape: Node3D, a: Vector3, b: Vector3, r: float) -> void:
	var axis := b - a
	var height := axis.length()
	if height < 0.00001:
		shape.hide()
		return
	shape.show()
	var y := axis / height
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.98 else Vector3.RIGHT).normalized()
	shape.transform = Transform3D(Basis(x * r, y * (height + r * 0.70), x.cross(y) * r), (a + b) * 0.5)
