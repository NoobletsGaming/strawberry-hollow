extends RefCounted

## Shared stock handle artwork for the swing and zipline.

static func build(handle: Node3D, material: Material) -> void:
	var knot := MeshInstance3D.new()
	knot.name = "Knot"
	var sphere := SphereMesh.new()
	sphere.radius = 0.09
	sphere.height = 0.18
	knot.mesh = sphere
	knot.material_override = material
	handle.add_child(knot)

	var half_span := ParkourRopeSwingCapability.GRIP_SPACING * 0.5
	_add_segment(handle, "Crossbar", Vector3.LEFT * half_span, Vector3.RIGHT * half_span, 0.024, material)
	for side: float in [-1.0, 1.0]:
		var hand := "Left" if side < 0.0 else "Right"
		var mount := Vector3.RIGHT * half_span * side
		var grip := mount + Vector3(0.0, -ParkourRopeSwingCapability.GRIP_DROP,
			ParkourRopeSwingCapability.GRIP_BACKSET)
		_add_segment(handle, hand + "GripStem", mount, grip, 0.020, material)
		_add_segment(handle, hand + "HandGrip", grip - Vector3.RIGHT * 0.035,
			grip + Vector3.RIGHT * 0.035, 0.028, material)


static func _add_segment(handle: Node3D, part_name: String, from: Vector3, to: Vector3,
		radius: float, material: Material) -> void:
	var segment := MeshInstance3D.new()
	segment.name = part_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = from.distance_to(to)
	segment.mesh = cylinder
	segment.position = from.lerp(to, 0.5)
	segment.quaternion = Quaternion(Vector3.UP, (to - from).normalized())
	segment.material_override = material
	handle.add_child(segment)
