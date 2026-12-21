extends Node3D
## Temporary, articulated figures and street activity for a family arrival.
## The sequence owner supplies the clock and chooses poses.

var mother: Node3D
var father: Node3D
var mover: Node3D
var second_mover: Node3D
var truck: Node3D
var car: Node3D
var dog: Node3D
var walker: Node3D
var trolley: Node3D
var _tree: Node3D
var camera_prop: Node3D
var door_hinge: Node3D
var door_spindle: Node3D
var door_latch: Node3D
const DOOR_LEAF := preload("res://features/act_opening/porch_details/front_door_leaf.glb")
const DOOR_PLATES := preload("res://features/act_opening/porch_details/front_door_plates.glb")
const DOOR_SPINDLE := preload("res://features/act_opening/porch_details/front_door_spindle.glb")
var _arms: Dictionary = {}
var _legs: Dictionary = {}
var _materials: Dictionary = {}

func _ready() -> void:
	mother = _person("Mum", Color("a95e69"), Color("e7aa78"), Color("69432e"))
	father = _person("Dad", Color("627d8a"), Color("cf9a70"), Color("49382f"))
	mover = _person("Mover", Color("b4884d"), Color("b87955"), Color("41372d"))
	second_mover = _person("SecondMover", Color("789374"), Color("e7b28c"), Color("5e4535"))
	walker = _person("Walker", Color("92788d"), Color("dcaa83"), Color("76523b"))
	car = _vehicle(false)
	truck = _vehicle(true)
	trolley = _pivot(self, Vector3.ZERO)
	_box(trolley, Vector3(0, 0.22, 0), Vector3(0.8, 0.09, 0.65), Color("62665c"))
	_box(trolley, Vector3(-0.35, 0.7, 0), Vector3(0.06, 0.95, 0.62), Color("62665c"))
	_box(trolley, Vector3(0, 0.49, 0), Vector3(0.66, 0.48, 0.56), Color("bc8e5d"))
	for z in [-0.32, 0.32]:
		_ball(trolley, Vector3(-0.27, 0.12, z), Vector3(0.22, 0.22, 0.12), Color("393b35"))
	dog = _pivot(self, Vector3.ZERO)
	_ball(dog, Vector3(0, 0.33, 0), Vector3(0.27, 0.29, 0.57), Color("aa794f"))
	_ball(dog, Vector3(0, 0.46, -0.28), Vector3(0.27, 0.28, 0.27), Color("bc895c"))
	_ball(dog, Vector3(0, 0.43, -0.41), Vector3(0.17, 0.13, 0.23), Color("d0a77d"))
	for x in [-0.1, 0.1]:
		_ball(dog, Vector3(x, 0.43, -0.26), Vector3(0.08, 0.23, 0.12), Color("795238"))
		for z in [-0.17, 0.17]:
			_ball(dog, Vector3(x, 0.15, z), Vector3(0.085, 0.3, 0.09), Color("aa794f"))
	_ball(dog, Vector3(0, 0.41, 0.31), Vector3(0.08, 0.1, 0.25), Color("aa794f"))
	camera_prop = _pivot(self, Vector3.ZERO)
	_box(camera_prop, Vector3.ZERO, Vector3(0.27, 0.18, 0.12), Color("504638"))
	_ball(camera_prop, Vector3(0, 0, -0.075), Vector3(0.12, 0.12, 0.12), Color("34362f"))
	for foot in [Vector3(-0.28, -0.65, 0.2), Vector3(0.28, -0.65, 0.2), Vector3(0, -0.65, -0.3)]:
		var leg := _box(camera_prop, foot * 0.5, Vector3(0.025, foot.length(), 0.025), Color("504638"))
		leg.basis = Basis(Quaternion(Vector3.UP, foot.normalized()))
	door_hinge = _pivot(self, Vector3(3.59, 0.02, 0))
	door_hinge.name = "FrontDoorHinge"
	# Fit the artwork to the casing while retaining the sequence's hinge origin.
	var door_art := _pivot(door_hinge, Vector3(-0.03, 0, 0))
	door_art.add_child(DOOR_LEAF.instantiate())
	var hardware := _pivot(door_art, Vector3(-1.025, 1.09, 0))
	hardware.add_child(DOOR_PLATES.instantiate())
	# The spindle and sliding tongue have their own local transforms.
	door_spindle = _pivot(door_art, hardware.position)
	door_spindle.name = "FrontDoorSpindle"
	door_spindle.add_child(DOOR_SPINDLE.instantiate())
	door_latch = _pivot(door_art, Vector3(-1.10, 1.09, 0))
	door_latch.name = "FrontDoorLatch"
	var tongue := _box(door_latch, Vector3(-0.025, 0, 0), Vector3(0.055, 0.042, 0.035), Color("d49a39"))
	var latch_material := StandardMaterial3D.new()
	latch_material.albedo_color = Color("d49a39")
	latch_material.metallic = 0.72
	latch_material.roughness = 0.28
	tongue.material_override = latch_material
	# The leaf swings north into the hall on the right jamb.
	door_hinge.rotation.y = -PI * 0.5
	var body := StaticBody3D.new()
	door_hinge.add_child(body)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(1.18, 2.16, 0.085)
	shape.shape = box_shape
	shape.position = Vector3(-0.59, 1.08, 0)
	body.add_child(shape)
	var tree := _pivot(self, Vector3(-10.5, 0.1, 18.0))
	_tree = tree
	_ball(tree, Vector3(0, 1.3, 0), Vector3(0.45, 2.6, 0.45), Color("79563d"))
	_ball(tree, Vector3(0, 3.0, 0), Vector3(2.7, 2.0, 2.7), Color("6d8950"))

func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = pos
	return n

func _mat(c: Color) -> StandardMaterial3D:
	if not _materials.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.85
		_materials[c] = m
	return _materials[c]

func _box(parent: Node3D, pos: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(parent, pos, mesh, c)

func _ball(parent: Node3D, pos: Vector3, size: Vector3, c: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 8
	var n := _mesh(parent, pos, mesh, c)
	n.scale = size
	return n

func _mesh(parent: Node3D, pos: Vector3, mesh: Mesh, c: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _mat(c)
	parent.add_child(n)
	n.position = pos
	return n

func _person(label: String, shirt: Color, skin: Color, hair: Color) -> Node3D:
	var p := _pivot(self, Vector3.ZERO)
	p.name = label
	_ball(p, Vector3(0, 1.57, 0), Vector3(0.29, 0.36, 0.29), skin)
	_ball(p, Vector3(0, 1.71, 0.025), Vector3(0.31, 0.17, 0.31), hair)
	_ball(p, Vector3(0, 1.12, 0), Vector3(0.42, 0.63, 0.24), shirt)
	_ball(p, Vector3(0, 0.84, 0), Vector3(0.35, 0.23, 0.24), Color("515a59"))
	var arms: Array[Node3D] = []
	var legs: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var arm := _pivot(p, Vector3(side * 0.21, 1.34, 0))
		_ball(arm, Vector3(0, -0.23, 0), Vector3(0.13, 0.48, 0.14), shirt)
		_ball(arm, Vector3(0, -0.48, 0), Vector3(0.13, 0.17, 0.13), skin)
		arms.append(arm)
		var leg := _pivot(p, Vector3(side * 0.105, 0.85, 0))
		_ball(leg, Vector3(0, -0.38, 0), Vector3(0.17, 0.79, 0.19), Color("515a59"))
		_ball(leg, Vector3(0, -0.80, -0.055), Vector3(0.18, 0.12, 0.31), Color("544637"))
		legs.append(leg)
	_arms[p] = arms
	_legs[p] = legs
	return p

func _vehicle(big: bool) -> Node3D:
	var p := _pivot(self, Vector3.ZERO)
	var paint := Color("b5a078") if big else Color("70999f")
	var length := 5.5 if big else 4.1
	var width := 2.1 if big else 1.9
	_box(p, Vector3(0, 0.68, 0), Vector3(width, 0.65, length), paint)
	if big:
		_box(p, Vector3(0, 1.75, 0.6), Vector3(width, 2.0, 3.8), Color("d3c4a1"))
		_box(p, Vector3(0, 1.3, -2.0), Vector3(width, 1.25, 1.35), paint)
	else:
		_box(p, Vector3(0, 1.33, 0.2), Vector3(1.65, 0.66, 2.0), paint)
	_box(p, Vector3(0, 1.47, -length * 0.5 + (0.09 if big else 1.22)), Vector3(width * 0.85, 0.45, 0.04), Color("526f75"))
	for x in [-width * 0.5, width * 0.5]:
		for z in [-length * 0.32, length * 0.32]:
			_ball(p, Vector3(x, 0.35, z), Vector3(0.24, 0.69, 0.69), Color("393b35"))
	return p

func pose(p: Node3D, pos: Vector3, target: Vector3, walk: float = 0.0, gesture: float = 0.0) -> void:
	p.position = pos
	var d := target - pos
	if Vector2(d.x, d.z).length_squared() > 0.001:
		p.rotation.y = atan2(-d.x, -d.z)
	var arms: Array = _arms[p]
	var legs: Array = _legs[p]
	arms[0].rotation.x = sin(walk) * 0.38 + gesture
	arms[1].rotation.x = -sin(walk) * 0.38 + gesture
	legs[0].rotation.x = -sin(walk) * 0.32
	legs[1].rotation.x = sin(walk) * 0.32

## Sample a polyline by distance so changes of direction preserve walking speed.
func path_point(points: Array, progress: float) -> Vector3:
	var length := 0.0
	for i in range(1, points.size()):
		length += (points[i] as Vector3).distance_to(points[i - 1])
	var distance := clampf(progress, 0, 1) * length
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var span := a.distance_to(b)
		if distance <= span and span > 0.0001:
			return a.lerp(b, distance / span)
		distance -= span
	return points[-1]

func _walk(person: Node3D, points: Array, u: float, t: float) -> void:
	var pos := path_point(points, u)
	var target := path_point(points, minf(1.0, u + 0.025))
	if u >= 0.999:
		target = pos + Vector3(0, 0, -1)
	pose(person, pos, target, t * 5 if u > 0 and u < 1 else 0)

func animate(t: float, phase: StringName, asks: int, pt: float, request_age := 99.0) -> void:
	var photo := phase in [&"photo", &"departure", &"dash", &"inside"]
	var leaving := phase in [&"departure", &"dash", &"inside"]
	var drive_time := 0.0
	if phase == &"departure":
		drive_time = maxf(0.0, pt - 5.6)
	elif phase == &"dash":
		drive_time = 2.4 + pt
	elif phase == &"inside":
		drive_time = 5.9 + pt
	var distance := 4.5 * (drive_time - 0.6 * (1.0 - exp(-drive_time / 0.6)))
	var road := [
		Vector3(-17, 0.17, 10.5), Vector3(-23, 0.17, 14),
		Vector3(-45, 0.17, 14), Vector3(-55, 0.17, 11),
		Vector3(-60, 0.17, 0), Vector3(-60, 0.17, -20),
		Vector3(-67, 0.17, -37), Vector3(-85, 0.17, -50),
		Vector3(-110, 0.17, -80), Vector3(-145, 0.17, -123)
	]
	var road_length := 0.0
	for i in range(1, road.size()):
		road_length += road[i - 1].distance_to(road[i])
	var truck_u := clampf(distance / road_length, 0, 1)
	truck.position = path_point(road, truck_u)
	var forward := path_point(road, minf(1, truck_u + 0.01)) - truck.position
	var road_yaw := atan2(-forward.x, -forward.z) if forward.length_squared() > 0.001 else 0.0
	truck.rotation.y = lerp_angle(PI * 0.5, road_yaw, smoothstep(0.0, 0.7, drive_time))
	car.position = Vector3(-8, 0.17, 5)
	car.rotation.y = PI * 0.5
	var mum_wait := Vector3(-4, 0.17, 8.4)
	var dad_wait := Vector3(-3, 0.17, 8.4)
	var mum_photo := Vector3(-1, -0.45, 3.5)
	var dad_photo := Vector3(1, -0.45, 3.5)
	var greet_dad := Vector3(1.58, -0.45, 4.25)
	var greet_mover := Vector3(2.22, -0.45, 4.25)
	pose(mother, mum_photo if photo else mum_wait, Vector3(0, 1, 8) if photo else dad_wait, 0, 0.12 * sin(t * 2))
	pose(father, dad_photo if photo else dad_wait, Vector3(0, 1, 8) if photo else Vector3(-5, 1, 7.5))
	if phase == &"arrival":
		var u := smoothstep(0.1, 1.0, pt / 7.0)
		_walk(father, [Vector3(-6.5, 0.17, 7.2), Vector3(-5.5, 0.17, 8.3), dad_wait], u, t)
		_walk(mother, [Vector3(-4.8, 0.17, 8.8), mum_wait], u, t)
	if phase == &"wait" and request_age < 1.6 and asks > 0:
		var arms: Array = _arms[mother]
		arms[0 if asks == 1 else 1].rotation.x = (1.35 if asks == 1 else 1.1) * sin(PI * request_age / 1.6)
	var u := fposmod(t * 0.16, 1.0)
	var move_pos := Vector3(-2.0 + 4.4 * u, 0.17, 6.6 - 4.1 * u)
	pose(mover, move_pos, Vector3(3, 1, 0), t * 5, 0.28)
	var v := fposmod(t * 0.12 + 0.5, 1.0)
	pose(second_mover, Vector3(-12 + 10 * v, 0.17, 7.5 - 4 * v), Vector3(0, 1, 0), t * 4)
	trolley.position = move_pos + Vector3(-0.65, 0, 0.45)
	mover.visible = not photo
	second_mover.visible = not photo
	trolley.visible = not photo
	if phase == &"departure":
		var join := smoothstep(0, 1.5, pt)
		var dad_now := path_point([dad_photo, Vector3(2.1, -0.45, 3.8), greet_dad], join)
		pose(father, dad_now, greet_mover, t * 4 if join < 1 else 0)
		var mover_now: Vector3
		if pt < 1.5:
			mover_now = path_point([Vector3(3.8, -0.45, 6.3), greet_mover], join)
		else:
			mover_now = path_point([
				greet_mover, Vector3(-2, -0.45, 5.8), Vector3(-4, 0.17, 8.5),
				Vector3(-13, 0.17, 10.5), Vector3(-14.2, 0.17, 10.5)
			], smoothstep(2.5, 5.6, pt))
		pose(mover, mover_now, dad_now if pt < 2.5 else truck.position, t * 5 if pt < 1.5 or pt > 2.5 else 0)
		if pt >= 1.5 and pt <= 2.5:
			var contact := (greet_dad + greet_mover) * 0.5 + Vector3(0, 1.18 + sin(pt * 12) * 0.025, 0.0)
			_reach_hand(father, contact)
			_reach_hand(mover, contact)
		if pt > 5.0:
			mover.position = mover_now.lerp(Vector3(-16, 1.0, 10.5), smoothstep(5.0, 5.6, pt))
		mover.visible = pt < 5.6
	if phase in [&"dash", &"inside"]:
		var time := pt if phase == &"dash" else 3.5
		var mum_path := [
			mum_photo, Vector3(-0.5, -0.45, 4.2), Vector3(2.8, -0.45, 3.5),
			Vector3(3, -0.30, 2.45), Vector3(3, -0.15, 2.15),
			Vector3(3, 0, 1.8), Vector3(3, 0, -0.2), Vector3(2.2, 0, -2.4)
		]
		var dad_path := [
			greet_dad, Vector3(3.5, -0.45, 4.1), Vector3(3, -0.30, 2.45),
			Vector3(3, -0.15, 2.15), Vector3(3, 0, 1.8),
			Vector3(3, 0, -0.2), Vector3(3.4, 0, -2.5)
		]
		_walk(mother, mum_path, smoothstep(0.55, 2.45, time), t)
		_walk(father, dad_path, smoothstep(1.25, 3.1, time), t)
		mover.visible = false
		second_mover.visible = false
		trolley.visible = false
	if phase == &"inside":
		mover.visible = false
		second_mover.visible = false
		trolley.visible = false
	var dog_u := sin(t * 0.38)
	pose(walker, Vector3(-12 + 3 * dog_u, 0.17, 18), Vector3(-12 + 3 * dog_u, 1, 17), t * 4)
	dog.position = Vector3(-11 + 3 * dog_u, 0.17 + absf(sin(t * 6)) * 0.02, 17.7 + sin(t * 0.7) * 0.35)
	dog.rotation.y = t * 0.7
	# Place the camera just behind its optical centre so it never fills its own view.
	camera_prop.visible = phase in [&"photo", &"departure"]
	camera_prop.position = Vector3(0, 0.65, 8.62)
	door_hinge.rotation.y = -PI * 0.5

func _reach_hand(person: Node3D, target: Vector3) -> void:
	var arm: Node3D = _arms[person][1]
	var direction := (person.to_local(target) - arm.position).normalized()
	if direction.length_squared() > 0.01:
		arm.quaternion = Quaternion(Vector3.DOWN, direction)

func close_door(amount: float) -> void:
	door_hinge.rotation.y = lerpf(-PI * 0.5, 0.0, clampf(amount, 0.0, 1.0))

func set_ride_mode(enabled: bool) -> void:
	for item in [mother, father, mover, second_mover, car, dog, walker, trolley, camera_prop]:
		item.visible = not enabled
	truck.visible = true
	truck.position = Vector3(-17, 0.17, 10.5)
	truck.rotation.y = PI * 0.5
