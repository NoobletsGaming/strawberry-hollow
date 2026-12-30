extends RefCounted
## A private, articulated rear door cut from the family hatchback. The source
## model and the shared car remain unchanged. The cut follows the door jamb,
## wheel arch and window frame, including the original glass and trim.

const CUTS := preload("res://features/act_opening/door_cuts.gd")
const CABIN := preload("res://features/act_opening/cabin_shell.gd")
const MOTORCAR := preload("res://levels/act_i/sunlit_hollow/motorcar.gd")
const S := preload("res://features/act_opening/ride_shapes.gd")
const HINGE := Vector3(0.85, 0.45, 0.29)
const HANDLE := Vector3(0.90, 0.94, 0.88)
const OPEN_ANGLE := deg_to_rad(74.0)
const GASKET := Color("#54473a")
const LINING := Color("#876249")
const INSET := Color("#a77854")

static var _fixed: ArrayMesh
static var _door: ArrayMesh
var hinge: Node3D

static func _without(indices: PackedInt32Array, runs: Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	var cursor := 0
	for run: Array in runs:
		var first := int(run[0]) * 3
		var count := int(run[1]) * 3
		result.append_array(indices.slice(cursor, first))
		cursor = first + count
	result.append_array(indices.slice(cursor))
	return result

static func _inside(indices: PackedInt32Array, runs: Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	for run: Array in runs:
		var first := int(run[0]) * 3
		result.append_array(indices.slice(first, first + int(run[1]) * 3))
	return result

static func _edge(arrays: Array, values: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	# Packed arrays can share storage with the source surface. Keep each cut's
	# vertices independent and leave any renderer-generated tangents behind.
	vertices = vertices.duplicate()
	normals = normals.duplicate()
	indices = indices.duplicate()
	for i in range(0, values.size(), 2):
		indices.append(vertices.size())
		vertices.append(values[i])
		normals.append(values[i + 1])
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices

static func _build_meshes() -> bool:
	if _fixed and _door:
		return true
	var source := MOTORCAR.new().load_model()
	if not source:
		return false
	var fixed := ArrayMesh.new()
	var door := ArrayMesh.new()
	for surface in source.get_surface_count():
		var original := source.surface_get_arrays(surface)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		for slot: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_INDEX]:
			arrays[slot] = original[slot]
		var fixed_arrays: Array = arrays.duplicate()
		if CUTS.CUTS.has(surface):
			var cut: Dictionary = CUTS.CUTS[surface]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			fixed_arrays[Mesh.ARRAY_INDEX] = _without(indices, cut.removed)
			_edge(fixed_arrays, cut.fixed_edge)
			var door_arrays: Array = arrays.duplicate()
			door_arrays[Mesh.ARRAY_INDEX] = _inside(indices, cut.moving)
			_edge(door_arrays, cut.moving_edge)
			if surface in [0, 4]:
				CABIN._open_passenger_well(door_arrays)
			var door_surface := door.get_surface_count()
			door.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, door_arrays)
			door.surface_set_material(door_surface, source.surface_get_material(surface))
		if surface in [0, 4]:
			CABIN._open_passenger_well(fixed_arrays)
		if surface in [15, 16]:
			# Put the seat in the same position as the travelling scene.
			var vertices: PackedVector3Array = fixed_arrays[Mesh.ARRAY_VERTEX]
			for i in vertices.size():
				vertices[i] += Vector3.DOWN * 0.34
			fixed_arrays[Mesh.ARRAY_VERTEX] = vertices
		fixed.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fixed_arrays)
		fixed.surface_set_material(surface, source.surface_get_material(surface))
	_fixed = fixed
	_door = door
	return true

func install(car: Node3D) -> bool:
	if is_instance_valid(hinge):
		return true
	var body := car.get_node_or_null("FamilyHatchback") as MeshInstance3D
	# Headless story tests may omit the homestead dressing pass.
	if not body:
		MOTORCAR.new().build(car)
		body = car.get_node_or_null("FamilyHatchback") as MeshInstance3D
	if not body or not _build_meshes():
		return false
	body.mesh = _fixed
	hinge = Node3D.new()
	hinge.name = "RearPassengerDoor"
	car.add_child(hinge)
	hinge.position = HINGE
	var chassis := Node3D.new()
	hinge.add_child(chassis)
	chassis.position = -HINGE
	var leaf := MeshInstance3D.new()
	leaf.name = "DoorSkin"
	leaf.mesh = _door
	chassis.add_child(leaf)
	# A soft inner card and handle cover the back of the exterior sheet metal.
	S.box(chassis, Vector3(0.728, 0.765, 0.68), Vector3(0.065, 0.39, 0.70), LINING)
	S.box(chassis, Vector3(0.688, 0.81, 0.68), Vector3(0.024, 0.22, 0.54), INSET)
	S.rod(chassis, Vector3(0.666, 0.91, 0.58), Vector3(0.666, 0.91, 0.80), 0.018, GASKET)
	S.rod(chassis, Vector3(0.676, 1.045, 0.31), Vector3(0.676, 1.045, 1.11), 0.013, GASKET)
	# The rubber seal stays with the body while the leaf swings away.
	for pair: Array in [
		[Vector3(0.84, 0.45, 0.29), Vector3(0.84, 0.45, 0.78)],
		[Vector3(0.84, 0.45, 0.78), Vector3(0.87, 0.79, 1.11)],
		[Vector3(0.87, 0.79, 1.11), Vector3(0.69, 1.73, 1.26)],
		[Vector3(0.84, 1.03, 0.28), Vector3(0.69, 1.73, 0.34)],
	]:
		S.rod(car, pair[0], pair[1], 0.012, GASKET)
	for y: float in [0.61, 0.95]:
		S.rod(car, Vector3(0.84, y - 0.035, 0.29), Vector3(0.84, y + 0.035, 0.29),
			0.022, Color("#bca278"))
	S.box(car, Vector3(0, 0.20, 0.17), Vector3(1.30, 0.035, 2.70), Color("#665c50"))
	S.box(car, Vector3(-0.735, 0.62, 0.10), Vector3(0.052, 0.80, 2.39), Color("#665c50"))
	S.box(car, Vector3(0.735, 0.62, -0.42), Vector3(0.052, 0.80, 1.35), Color("#665c50"))
	CABIN.dress_seat(car)
	return true

func set_open(amount: float) -> void:
	if is_instance_valid(hinge):
		hinge.rotation.y = OPEN_ANGLE * clampf(amount, 0.0, 1.0)

func handle(car: Node3D) -> Vector3:
	if not is_instance_valid(hinge):
		return car.to_global(HANDLE)
	return hinge.to_global(HANDLE - HINGE)
