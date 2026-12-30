extends RefCounted
## Small reusable forms for the Glen's visitors. Curves and beads are geometry,
## so a guest remains legible in the unlit silhouette as well as in close view.

var _ball := SphereMesh.new()
var _small_ball := SphereMesh.new()
var _materials: Dictionary = {}

func _init() -> void:
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 20
	_ball.rings = 10
	_small_ball.radius = 1.0
	_small_ball.height = 2.0
	_small_ball.radial_segments = 10
	_small_ball.rings = 5

func material(tint: Color, roughness := 0.72) -> StandardMaterial3D:
	var key := str(tint) + "/" + str(roughness)
	if not _materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mat.roughness = roughness
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = mat
	return _materials[key]

func pivot(parent: Node3D, at: Vector3) -> Node3D:
	var joint := Node3D.new()
	parent.add_child(joint)
	joint.position = at
	return joint

func oval(parent: Node3D, at: Vector3, radii: Vector3, tint: Color, roughness := 0.72) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _ball
	node.material_override = material(tint, roughness)
	parent.add_child(node)
	node.position = at
	node.scale = radii
	return node

func beads(parent: Node3D, positions: Array[Vector3], radii: Vector3, tint: Color) -> void:
	var instances := MultiMesh.new()
	instances.transform_format = MultiMesh.TRANSFORM_3D
	instances.mesh = _small_ball
	instances.instance_count = positions.size()
	for i in positions.size():
		instances.set_instance_transform(i, Transform3D(Basis.from_scale(radii), positions[i]))
	var node := MultiMeshInstance3D.new()
	node.multimesh = instances
	node.material_override = material(tint)
	parent.add_child(node)

func _append_tube(surface: SurfaceTool, points: Array[Vector3], radius: float, sides: int, offset: int) -> int:
	var last_axis := Vector3.RIGHT
	for i in points.size():
		var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var axis := last_axis.slide(tangent).normalized()
		if axis.length_squared() < 0.1:
			axis = Vector3.UP.slide(tangent).normalized()
		var other := tangent.cross(axis).normalized()
		last_axis = axis
		for j in sides:
			var theta := TAU * float(j) / sides
			var normal := axis * cos(theta) + other * sin(theta)
			surface.set_normal(normal)
			surface.add_vertex(points[i] + normal * radius)
		if i > 0:
			for j in sides:
				var a := offset + (i - 1) * sides + j
				var b := offset + (i - 1) * sides + (j + 1) % sides
				for index: int in [a, b, a + sides, b, b + sides, a + sides]:
					surface.add_index(index)
	return offset + points.size() * sides

func tube_mesh(points: Array[Vector3], radius: float, tint: Color, sides := 7) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material(tint, 0.54))
	_append_tube(surface, points, radius, sides, 0)
	return surface.commit()

func tube(parent: Node3D, points: Array[Vector3], radius: float, tint: Color, sides := 7) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = tube_mesh(points, radius, tint, sides)
	parent.add_child(node)
	return node

func threads(parent: Node3D, paths: Array, radius: float, tint: Color) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material(tint, 0.54))
	var offset := 0
	for path: Array in paths:
		if path.size() > 1:
			var points: Array[Vector3] = []
			points.assign(path)
			offset = _append_tube(surface, points, radius, 7, offset)
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	parent.add_child(node)
	return node

func bezier(a: Vector3, b: Vector3, c: Vector3, d: Vector3, steps := 12) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in steps + 1:
		points.append(a.bezier_interpolate(b, c, d, float(i) / steps))
	return points
