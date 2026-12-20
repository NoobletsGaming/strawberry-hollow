extends RefCounted
## Small reusable meshes for the temporary ride set.

static var materials: Dictionary = {}
static var sphere_mesh: SphereMesh

static func material(color: Color, transparent := false) -> StandardMaterial3D:
	var key := str(color) + str(transparent)
	if not materials.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.78
		if transparent:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		materials[key] = m
	return materials[key]

static func mesh(parent: Node3D, shape: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = material(color)
	parent.add_child(item)
	item.position = pos
	return item

static func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent, shape, pos, color)

static func oval(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	if sphere_mesh == null:
		sphere_mesh = SphereMesh.new()
		sphere_mesh.radial_segments = 16
		sphere_mesh.rings = 8
	var item := mesh(parent, sphere_mesh, pos, color)
	# SphereMesh default diameter is 1.
	item.scale = size
	return item

static func rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = a.distance_to(b)
	shape.radial_segments = 10
	var item := mesh(parent, shape, (a + b) * 0.5, color)
	item.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))
	return item

static func text_at(parent: Node3D, text: String, pos: Vector3, size: float, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = size / 48.0
	label.modulate = color
	label.outline_size = 0
	parent.add_child(label)
	label.position = pos
	return label
