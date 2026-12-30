extends Node3D
## Pale stone piers and hinged iron leaves. Collision follows each leaf.

const CENTRE := Vector3(-60, 0, 0)
const HALF_WIDTH := 2.70
const IRON := Color("54473e")
const EDGE := Color("78604d")
const STONE := [Color("d7b38a"), Color("dfbe94"), Color("dabb91")]
var leaves: Array[Node3D] = []
var closed := 0.0

func _ready() -> void:
	position = CENTRE
	for side: float in [-1.0, 1.0]:
		_pier(side * 3.03)
		var hinge := Node3D.new()
		hinge.name = "WestLeaf" if side < 0 else "EastLeaf"
		add_child(hinge)
		hinge.position = Vector3(side * 2.70, 0, 0)
		leaves.append(hinge)
		var inward := -side
		_box(hinge, Vector3(inward * HALF_WIDTH * 0.5, 0.31, 0),
			Vector3(HALF_WIDTH, 0.085, 0.075), IRON)
		# The top rail rises gently towards the centre of the opening.
		for i in 12:
			var u0 := float(i) / 12.0
			var u1 := float(i + 1) / 12.0
			var a := Vector3(inward * HALF_WIDTH * u0, 1.26 + 0.31 * sin(u0 * PI * 0.5), 0)
			var b := Vector3(inward * HALF_WIDTH * u1, 1.26 + 0.31 * sin(u1 * PI * 0.5), 0)
			_bar(hinge, a, b, 0.085, IRON)
		for i in 9:
			var u := (float(i) + 0.5) / 9.0
			var top := 1.26 + 0.31 * sin(u * PI * 0.5)
			_box(hinge, Vector3(inward * HALF_WIDTH * u, (top + 0.31) * 0.5, 0),
				Vector3(0.045, top - 0.31, 0.05), IRON)
		_box(hinge, Vector3(inward * (HALF_WIDTH - 0.035), 0.94, 0),
			Vector3(0.085, 1.37, 0.085), EDGE)
		for y: float in [0.42, 1.15]:
			_box(hinge, Vector3(inward * 0.12, y, 0), Vector3(0.24, 0.105, 0.13), EDGE)
		_collision(hinge, Vector3(inward * HALF_WIDTH * 0.5, 0.79, 0),
			Vector3(HALF_WIDTH, 1.58, 0.14))
	# Low side returns join the piers to the boundary.
	for side: float in [-1.0, 1.0]:
		for y: float in [0.35, 1.18]:
			_box(self, Vector3(side * 4.21, y, 0), Vector3(2.0, 0.075, 0.075), IRON)
		for i in 7:
			_box(self, Vector3(side * (3.48 + i * 0.28), 0.77, 0), Vector3(0.045, 0.85, 0.05), IRON)
		_collision(self, Vector3(side * 4.21, 0.72, 0), Vector3(2.0, 1.44, 0.15))
	set_closed(0.0)

func _pier(x: float) -> void:
	_box(self, Vector3(x, 0.11, 0), Vector3(0.79, 0.22, 0.79), STONE[0])
	for row in 5:
		var y := 0.22 + (float(row) + 0.5) * 0.28
		if row % 2 == 0:
			_box(self, Vector3(x, y, 0), Vector3(0.60, 0.27, 0.60), STONE[row % 3])
		else:
			for half: float in [-1.0, 1.0]:
				_box(self, Vector3(x + half * 0.152, y, 0), Vector3(0.294, 0.27, 0.60), STONE[(row + 1) % 3])
	_box(self, Vector3(x, 1.65, 0), Vector3(0.78, 0.16, 0.78), STONE[1])
	_box(self, Vector3(x, 1.75, 0), Vector3(0.67, 0.06, 0.67), STONE[2])
	var ball := SphereMesh.new()
	ball.radius = 0.22
	ball.height = 0.44
	ball.radial_segments = 24
	ball.rings = 12
	var cap := MeshInstance3D.new()
	cap.mesh = ball
	cap.material_override = _material(STONE[1])
	add_child(cap)
	cap.position = Vector3(x, 1.98, 0)
	_collision(self, Vector3(x, 0.88, 0), Vector3(0.72, 1.76, 0.72))

func set_closed(amount: float) -> void:
	closed = clampf(amount, 0.0, 1.0)
	if leaves.size() == 2:
		leaves[0].rotation.y = -PI * 0.5 * (1.0 - closed)
		leaves[1].rotation.y = PI * 0.5 * (1.0 - closed)

func _material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.82
	if color == IRON or color == EDGE:
		material.metallic = 0.35
		material.roughness = 0.5
	return material

func _box(host: Node3D, at: Vector3, dimensions: Vector3, color: Color) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	item.mesh = mesh
	item.material_override = _material(color)
	host.add_child(item)
	item.position = at
	return item

func _bar(host: Node3D, a: Vector3, b: Vector3, width: float, color: Color) -> void:
	var item := _box(host, (a + b) * 0.5, Vector3(width, a.distance_to(b), width), color)
	item.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))

func _collision(host: Node3D, at: Vector3, dimensions: Vector3) -> void:
	var body := StaticBody3D.new()
	host.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	shape.position = at
	body.add_child(shape)
