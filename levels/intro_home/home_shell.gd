@tool
extends Node3D

## Builds Chibi's bedroom, garden and fence from the measured plan.
## Metres, X east, Z south, Y up, origin at the doorway floor. All placeholder art.
##
## Cutaway contract for BuildView: a node in `build_cutaway` has an `outward`
## direction (zero means always hidden while building) and optional `Stub` child.

const BOUNDARY_LAYER := 1 << 5
const CUTAWAY_GROUP := &"build_cutaway"
const PLOT := Rect2(-4.0, -5.0, 8.0, 11.0)
## Walkable outline in X/Z: house and garden together.
const OUTLINE: PackedVector2Array = [
	Vector2(-3, 0), Vector2(-4, 0), Vector2(-4, 6), Vector2(4, 6),
	Vector2(4, 0), Vector2(3, 0), Vector2(3, -5), Vector2(-3, -5),
]
const FENCE_CHAIN: PackedVector2Array = [
	Vector2(-3, 0), Vector2(-4, 0), Vector2(-4, 6), Vector2(4, 6), Vector2(4, 0), Vector2(3, 0),
]
const WALL_HEIGHT := 2.4
const WALL_THICKNESS := 0.15
const STUB_HEIGHT := 0.22
## Large faces are split about this often, in metres, so lamp light still has a
## shape on them when Low graphics lights only the corners.
const LIGHT_STEP := 0.35
const MOST_SPLITS := 20
## The fence returns sit inside the south wall's thickness so no post shows indoors.
const RETURN_INSET := Vector3(0.0, 0.0, WALL_THICKNESS * 0.5)

const FENCE_BAY := preload("res://assets/temp_placeholder/handoff_starter/fence_bay.glb")
const FENCE_POST := preload("res://assets/temp_placeholder/handoff_starter/fence_post.glb")
const BED := preload("res://assets/temp_placeholder/furniture_bits/bed_single_A.gltf")

var _materials: Dictionary[String, StandardMaterial3D] = {}


func _ready() -> void:
	_build_ground()
	_build_walls()
	_build_roof()
	_build_bed()
	_build_fence()
	_build_boundary()


func _material(hex: String) -> StandardMaterial3D:
	if not _materials.has(hex):
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(hex)
		material.roughness = 0.9
		if material.albedo_color.a < 1.0:
			material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_materials[hex] = material
	return _materials[hex]


func _group(parent: Node, node_name: String) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	parent.add_child(node)
	return node


func _box(parent: Node, centre: Vector3, size: Vector3, hex: String) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.subdivide_width = _splits(size.x)
	mesh.subdivide_height = _splits(size.y)
	mesh.subdivide_depth = _splits(size.z)
	mesh.material = _material(hex)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = centre
	parent.add_child(instance)
	return instance


static func _splits(length: float) -> int:
	return clampi(roundi(length / LIGHT_STEP) - 1, 0, MOST_SPLITS)


func _solid(parent: Node, centre: Vector3, size: Vector3, layer := 1, yaw := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = centre
	body.rotation.y = yaw
	parent.add_child(body)
	return body


func _build_ground() -> void:
	var ground := _group(self, "Ground")
	_box(ground, Vector3(0, -0.16, 0), Vector3(40, 0.1, 40), "7d9454")
	_box(ground, Vector3(0, -0.06, 3.0), Vector3(8.3, 0.12, 6.0), "93ad62")
	# Broad boards run from the door to the back wall.
	for index in 15:
		var shade: String = ["c89a68", "bf9160", "d0a371"][index % 3]
		_box(ground, Vector3(-2.8 + index * 0.4, -0.05, -2.5), Vector3(0.392, 0.1, 5.0), shade)
	_box(ground, Vector3(0, -0.07, -2.5), Vector3(6.0, 0.1, 5.0), "8f6b45")
	_box(ground, Vector3(0, -0.049, 0.07), Vector3(1.4, 0.1, 0.18), "a97c50")
	# One flat collision plane keeps board seams and the doorway step free.
	_solid(ground, Vector3(0, -0.5, 0.5), Vector3(9.0, 1.0, 12.0))


func _build_walls() -> void:
	var walls := _group(self, "Walls")
	var outer := 3.0 + WALL_THICKNESS
	var t := WALL_THICKNESS
	var h := WALL_HEIGHT

	var north := _wall_side(walls, "North", Vector3(0, 0, -1))
	_wall_piece(north, -outer, outer, 0.0, h, -5.0 - t * 0.5, false)
	_box(north.get_node("Full"), Vector3(0, 0.07, -4.99), Vector3(6.0, 0.14, 0.02), "b98a5a")
	for x: float in [-0.4, 1.6]:
		var peg := _box(north.get_node("Full"), Vector3(x, 1.6, -4.975), Vector3(0.045, 0.045, 0.05), "bf914f")
		peg.name = "Peg_left" if x < 0.0 else "Peg_right"

	var west := _wall_side(walls, "West", Vector3(-1, 0, 0))
	var west_x := -3.0 - t * 0.5
	_wall_piece(west, -5.0, -3.1, 0.0, h, west_x, true)
	_wall_piece(west, -1.9, 0.0, 0.0, h, west_x, true)
	_wall_piece(west, -3.1, -1.9, 0.0, 0.92, west_x, true)
	_wall_piece(west, -3.1, -1.9, 1.80, h, west_x, true)
	_build_window(west.get_node("Full"))
	# Glass and sill are sealed: the whole west side is one solid.
	_solid(west, Vector3(west_x, h * 0.5, -2.5), Vector3(t, h, 5.0))

	var east := _wall_side(walls, "East", Vector3(1, 0, 0))
	_wall_piece(east, -5.0, 0.0, 0.0, h, 3.0 + t * 0.5, true)
	_solid(east, Vector3(3.0 + t * 0.5, h * 0.5, -2.5), Vector3(t, h, 5.0))
	_solid(north, Vector3(0, h * 0.5, -5.0 - t * 0.5), Vector3(outer * 2.0, h, t))

	var south := _wall_side(walls, "South", Vector3(0, 0, 1))
	var south_z := t * 0.5
	# Plaster stops 1 cm behind the trim's faces so the two never flicker.
	_wall_piece(south, -outer, -0.71, 0.0, h, south_z, false)
	_wall_piece(south, 0.71, outer, 0.0, h, south_z, false)
	_wall_piece(south, -0.71, 0.71, 2.01, h, south_z, false)
	for x: float in [-0.74, 0.74]:
		_box(south.get_node("Full"), Vector3(x, 1.0, south_z), Vector3(0.08, 2.0, t + 0.04), "b98a5a")
		_box(south.get_node("Stub"), Vector3(x, STUB_HEIGHT * 0.5, south_z), Vector3(0.08, STUB_HEIGHT, t + 0.04), "b98a5a")
	_box(south.get_node("Full"), Vector3(0, 2.04, south_z), Vector3(1.56, 0.08, t + 0.04), "b98a5a")
	_solid(south, Vector3(-(outer + 0.7) * 0.5, h * 0.5, south_z), Vector3(outer - 0.7, h, t))
	_solid(south, Vector3((outer + 0.7) * 0.5, h * 0.5, south_z), Vector3(outer - 0.7, h, t))
	_solid(south, Vector3(0, 2.2, south_z), Vector3(1.4, 0.4, t))


func _wall_side(parent: Node, side: String, outward: Vector3) -> Node3D:
	var node := _group(parent, side)
	node.add_to_group(CUTAWAY_GROUP)
	node.set_meta(&"outward", outward)
	_group(node, "Full")
	_group(node, "Stub").visible = false
	return node


## A plaster span from `from` to `to` along the wall, plus its low cut edge.
func _wall_piece(side: Node3D, from: float, to: float, low: float, high: float, offset: float, along_z: bool) -> void:
	var middle := (from + to) * 0.5
	var length := to - from
	var centre := Vector3(offset, (low + high) * 0.5, middle) if along_z else Vector3(middle, (low + high) * 0.5, offset)
	var size := Vector3(WALL_THICKNESS, high - low, length) if along_z else Vector3(length, high - low, WALL_THICKNESS)
	_box(side.get_node("Full"), centre, size, "ede3cf")
	if low > 0.0:
		return
	centre.y = STUB_HEIGHT * 0.5
	size.y = STUB_HEIGHT
	_box(side.get_node("Stub"), centre, size, "ede3cf")
	centre.y = STUB_HEIGHT + 0.012
	size.y = 0.025
	_box(side.get_node("Stub"), centre, size, "b98a5a")


func _build_window(parent: Node3D) -> void:
	var x := -3.0
	_box(parent, Vector3(x - 0.1, 1.36, -2.5), Vector3(0.02, 0.88, 1.2), "bfe0ee88")
	for z: float in [-3.1, -2.5, -1.9]:
		_box(parent, Vector3(x - 0.04, 1.36, z), Vector3(0.06, 0.92, 0.05), "b98a5a")
	for y: float in [0.92, 1.36, 1.80]:
		_box(parent, Vector3(x - 0.04, y, -2.5), Vector3(0.06, 0.05, 1.2), "b98a5a")
	_box(parent, Vector3(x + 0.05, 0.90, -2.5), Vector3(0.12, 0.04, 1.32), "b98a5a")
	for z: float in [-3.22, -1.78]:
		_box(parent, Vector3(x + 0.04, 1.40, z), Vector3(0.06, 1.05, 0.2), "e6d9c0")
		_box(parent, Vector3(x + 0.05, 1.22, z), Vector3(0.08, 0.05, 0.22), "789db5")


func _build_roof() -> void:
	var roof := _group(self, "Roof")
	roof.add_to_group(CUTAWAY_GROUP)
	roof.set_meta(&"outward", Vector3.ZERO)
	# The roof casts shadows so the sun only reaches indoors through the door and
	# window. Hiding it for building also lets the daylight in.
	_box(roof, Vector3(0, WALL_HEIGHT + 0.03, -2.5), Vector3(6.3, 0.05, 5.3), "f2ead8")
	var rise := 0.8
	var run := 2.9
	var slope := atan2(rise, run)
	var length := Vector2(run, rise).length()
	for side: float in [-1.0, 1.0]:
		var slab := _box(roof, Vector3(0, WALL_HEIGHT + 0.05 + rise * 0.5, -2.5 + side * run * 0.5),
			Vector3(6.6, 0.09, length + 0.06), "8a9a7e")
		slab.rotation.x = side * slope
		# Chibi can climb up here, so the slope that is seen is the one stood on.
		# It rises out of the flat slab just inside the walls, leaving the edge
		# that Chibi grabs as it was.
		var reach := 2.5
		var footing := _solid(roof, Vector3(0, slab.position.y + rise * (run - reach) * 0.5 / run,
			-2.5 + side * reach * 0.5), Vector3(6.3, 0.09, reach / cos(slope)))
		footing.rotation.x = slab.rotation.x
	for x: float in [-3.07, 3.07]:
		var gable := PrismMesh.new()
		gable.size = Vector3(run * 2.0 - 0.5, rise, 0.14)
		gable.material = _material("ede3cf")
		var instance := MeshInstance3D.new()
		instance.mesh = gable
		instance.position = Vector3(x, WALL_HEIGHT + rise * 0.5, -2.5)
		instance.rotation.y = PI * 0.5
		roof.add_child(instance)
	_solid(roof, Vector3(0, WALL_HEIGHT + 0.1, -2.5), Vector3(6.3, 0.2, 5.3))


func _build_bed() -> void:
	var bed := ModelFit.fitted(BED, Vector3(1.05, 0.84, 1.90))
	bed.name = "Bed"
	bed.position = Vector3(-1.90, 0, -3.70)
	add_child(bed)
	_solid(self, Vector3(-1.90, 0.25, -3.70), Vector3(1.05, 0.5, 1.90))


func _build_fence() -> void:
	var fence := _group(self, "Fence")
	var posts: Array[Vector2] = [FENCE_CHAIN[0]]
	for run in FENCE_CHAIN.size() - 1:
		var from := FENCE_CHAIN[run]
		var to := FENCE_CHAIN[run + 1]
		var step := (to - from).normalized()
		var yaw := atan2(-step.y, step.x)
		for index in roundi(from.distance_to(to)):
			var start := from + step * index
			var bay := FENCE_BAY.instantiate() as Node3D
			bay.position = Vector3(start.x, 0, start.y)
			if is_zero_approx(step.y):
				bay.position += RETURN_INSET
			bay.rotation.y = yaw
			bay.add_to_group(&"fence_bay")
			fence.add_child(bay)
			posts.append(start + step)
	for at in posts:
		var post := FENCE_POST.instantiate() as Node3D
		post.position = Vector3(at.x, 0, at.y)
		if is_zero_approx(at.y):
			post.position += RETURN_INSET
		post.add_to_group(&"fence_post")
		fence.add_child(post)


## Containment lives on its own layer: Chibi collides with it, while the camera
## and the parkour probes do not, so nothing offers a ledge to climb out on.
func _build_boundary() -> void:
	var boundary := _group(self, "Boundary")
	var thickness := 0.3
	for index in OUTLINE.size():
		var from := OUTLINE[index]
		var to := OUTLINE[(index + 1) % OUTLINE.size()]
		var along := (to - from).normalized()
		var outward := Vector2(along.y, -along.x)
		if Geometry2D.is_point_in_polygon((from + to) * 0.5 + outward * 0.1, OUTLINE):
			outward = -outward
		var middle := (from + to) * 0.5 + outward * thickness * 0.5
		_solid(boundary, Vector3(middle.x, 3.5, middle.y),
			Vector3(from.distance_to(to) + thickness, 9.0, thickness), BOUNDARY_LAYER, atan2(-along.y, along.x))
