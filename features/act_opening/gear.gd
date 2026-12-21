extends Node3D
## Temporary Act I dressing state. The player can take either item first.

const TRAINERS := &"trainers"
const SCARF := &"scarf"
const TRAINER_MARK := Vector3(0.70, 3.25, -1.79)
const SCARF_MARK := Vector3(0.81, 3.24, -1.49)
const GOGGLES_SECONDS := 1.8
const DIVE_GEAR := preload("res://assets/characters/chibi_dive_gear.glb")

var opening: Node
var goggles_worn := false
var don_count := 0
var _taken: Dictionary = {}
var _rig: Skeleton3D
var _trainer_parts: Array[Node] = []
var _scarf_parts: Array[Node] = []
var _berry_socket: Node3D
var _travel_shoes: Array[Node] = []
var _head_target: Node3D
var _goggles: Node3D
var _goggle_start := Transform3D.IDENTITY
var _start_position := Vector3.ZERO
var _don_time := -1.0
var _materials: Dictionary = {}
var _dress_item: StringName = &""
var _dress_time := -1.0
var _dress_position := Vector3.ZERO
var _scarf_material: StandardMaterial3D
var _pose: GearPose

class GearPose extends SkeletonModifier3D:
	var gear: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(gear):
			gear.apply_pose(get_skeleton())


func setup(owner: Node) -> void:
	opening = owner
	_rig = owner.player_skeleton()
	if _rig:
		_scarf_parts = owner.runner.find_children("*scarf*", "MeshInstance3D", true, false)
		_travel_shoes = owner.runner.find_children("TravelShoe*", "MeshInstance3D", true, false)
		for part in owner.runner.find_children("*", "MeshInstance3D", true, false):
			if is_trainer_part(str(part.name)):
				_trainer_parts.append(part)
		_build_berry()
		_build_goggles()
		_scarf_material = StandardMaterial3D.new()
		_scarf_material.albedo_color = Color("df796e")
		_pose = GearPose.new()
		_pose.name = "ActIGearPose"
		_pose.gear = self
		_rig.add_child(_pose)
	reset()

func reset() -> void:
	_taken.clear()
	set_map_carried(false)
	goggles_worn = false
	don_count = 0
	_don_time = -1.0
	_dress_time = -1.0
	_dress_item = &""
	for part in _trainer_parts:
		if is_instance_valid(part):
			(part as MeshInstance3D).layers = 0
			(part as Node3D).hide()
	for part in _scarf_parts:
		if is_instance_valid(part):
			(part as MeshInstance3D).layers = 0
			(part as Node3D).hide()
	for part in _travel_shoes:
		if is_instance_valid(part):
			(part as Node3D).visible = false
	if is_instance_valid(_berry_socket):
		_berry_socket.visible = false
	if is_instance_valid(_goggles):
		if _goggles.get_parent() != self:
			_goggles.reparent(self, false)
		_goggles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_goggles.visible = false

func can_pick(item: StringName, pos: Vector3) -> bool:
	if item not in [TRAINERS, SCARF] or has_item(item):
		return false
	var mark := TRAINER_MARK if item == TRAINERS else SCARF_MARK
	return absf(pos.y - mark.y) < 0.65 and Vector2(pos.x - 0.81, pos.z + 1.68).length() < 1.15

func has_item(item: StringName) -> bool:
	return bool(_taken.get(item, false))

func pick(item: StringName) -> bool:
	if item not in [TRAINERS, SCARF] or has_item(item):
		return false
	_taken[item] = true
	_dress_item = item
	_dress_time = 0.0
	_dress_position = opening.player_position()
	var home: Node = opening.get_node_or_null("Home")
	if home and home.has_method("set_gear_taken"):
		home.call("set_gear_taken", item, true)
	if item == TRAINERS:
		for part in _trainer_parts:
			if is_instance_valid(part):
				(part as MeshInstance3D).layers = 1
				(part as Node3D).show()
		for part in _travel_shoes:
			if is_instance_valid(part):
				(part as Node3D).visible = false
	else:
		if is_instance_valid(_berry_socket):
			_berry_socket.visible = true
		for part in _scarf_parts:
			if is_instance_valid(part):
				var mesh := part as MeshInstance3D
				mesh.layers = 1
				mesh.material_override = _scarf_material
				mesh.show()
	if has_item(TRAINERS) and has_item(SCARF):
		_start_don(home)
	return true

func door_state() -> StringName:
	if has_item(TRAINERS) and has_item(SCARF):
		return &"ready"
	if has_item(TRAINERS):
		return TRAINERS
	if has_item(SCARF):
		return SCARF
	return &"neither"

func ready_to_leave() -> bool:
	return has_item(TRAINERS) and has_item(SCARF) and goggles_worn

func _start_don(home: Node) -> void:
	don_count += 1
	_don_time = 0.0
	_start_position = opening.player_position()
	var source: Node3D = home.get("goggles") as Node3D if home else null
	if source:
		_goggle_start = source.global_transform
		source.visible = false
	elif is_instance_valid(_head_target):
		_goggle_start = _head_target.global_transform
	if is_instance_valid(_goggles):
		_goggles.visible = true
		_sync_goggles()

## Movement ends the flourish immediately and keeps the goggles in place.
func advance(delta: float, pos: Vector3) -> void:
	if _dress_time >= 0.0:
		_dress_time += delta
		if _dress_time >= 1.1 or pos.distance_to(_dress_position) > 0.12:
			_dress_time = -1.0
	if _don_time < 0:
		return
	_don_time = minf(GOGGLES_SECONDS, _don_time + delta)
	if pos.distance_to(_start_position) > 0.12:
		_don_time = GOGGLES_SECONDS
	if _don_time >= GOGGLES_SECONDS:
		goggles_worn = true
		_don_time = -1.0
		_bind_goggles()
	else:
		_sync_goggles()

# The story clock may be stopped while the head still moves. Track the live
# attachment on each rendered frame during the short flight from box to head.
func _process(_delta: float) -> void:
	if _don_time >= 0.0:
		_sync_goggles()

func _sync_goggles() -> void:
	if not is_instance_valid(_goggles) or not is_instance_valid(_head_target):
		return
	_goggles.global_transform = _goggle_start.interpolate_with(
		_head_target.global_transform, smoothstep(0.0, GOGGLES_SECONDS, _don_time))
	_goggles.global_position += Vector3.UP * sin(PI * _don_time / GOGGLES_SECONDS) * 0.32

func _bind_goggles() -> void:
	if not is_instance_valid(_goggles) or not is_instance_valid(_head_target):
		return
	_goggles.reparent(_head_target, false)
	_goggles.transform = Transform3D.IDENTITY
	_goggles.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_INHERIT
	_goggles.reset_physics_interpolation()

## Brief gestures run after the regular character pose. Moving ends them.
func apply_pose(rig: Skeleton3D) -> void:
	if rig == null:
		return
	if _don_time >= 0.0:
		var w := smoothstep(0.0, 0.38, _don_time) * (1.0 - smoothstep(1.4, GOGGLES_SECONDS, _don_time))
		for side in ["_l", "_r"]:
			_turn(rig, "upperarm" + side, Vector3.RIGHT, -1.7 * w)
			_turn(rig, "lowerarm" + side, Vector3.RIGHT, -0.55 * w)
		_turn(rig, "head", Vector3.RIGHT, -0.13 * w)
	elif _dress_time >= 0.0:
		var w := smoothstep(0.0, 0.25, _dress_time) * (1.0 - smoothstep(0.75, 1.1, _dress_time))
		if _dress_item == TRAINERS:
			_turn(rig, "head", Vector3.RIGHT, 0.48 * w)
			_turn(rig, "spine_01", Vector3.RIGHT, 0.17 * w)
		else:
			_turn(rig, "upperarm_r", Vector3.RIGHT, -1.05 * w)
			_turn(rig, "lowerarm_r", Vector3.RIGHT, -1.1 * w)
			_turn(rig, "head", Vector3.UP, 0.22 * w)

func _turn(rig: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) *
		Quaternion((rest.inverse() * axis).normalized(), angle))

func set_map_carried(carried: bool) -> void:
	var map := get_node_or_null("FoldedMap") as Node3D
	if carried and not map and _rig:
		var bone := _rig.find_bone("pelvis")
		if bone < 0:
			bone = _rig.find_bone("spine_01")
		if bone >= 0:
			var socket := _socket(bone)
			map = Node3D.new()
			map.name = "FoldedMap"
			add_child(map)
			map.reparent(socket, false)
			var rest := _rig.get_bone_global_rest(bone)
			map.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0.13, 0, -0.08))
			_box(map, Vector3.ZERO, Vector3(0.11, 0.17, 0.025), Color("e2c88d"))
			_box(map, Vector3(0, 0.035, -0.014), Vector3(0.07, 0.018, 0.006), Color("739c74"))
	if map:
		map.visible = carried

func _socket(bone: int) -> BoneAttachment3D:
	var socket := BoneAttachment3D.new()
	socket.bone_name = _rig.get_bone_name(bone)
	_rig.add_child(socket)
	return socket

## These are the original skinned wardrobe meshes. Socks stay visible
## throughout the house sequence, independent of the selected footwear.
func is_trainer_part(label: String) -> bool:
	var lower := label.to_lower()
	return ("everyday sneakers" in lower or "everyday sneaker tongue" in lower
		or "everyday soles" in lower or "everyday laces" in lower or "crossed lace" in lower)

func _build_berry() -> void:
	var bone := _rig.find_bone("neck")
	if bone < 0:
		return
	var socket := _socket(bone)
	_berry_socket = Node3D.new()
	socket.add_child(_berry_socket)
	var rest := _rig.get_bone_global_rest(bone)
	_berry_socket.transform = rest.affine_inverse() * Transform3D(
		Basis.IDENTITY, rest.origin + Vector3(0.065, -0.055, 0.085))
	_ball(_berry_socket, Vector3.ZERO, Vector3(0.036, 0.046, 0.018), Color("ae4350"))
	_ball(_berry_socket, Vector3(0, 0.019, 0.003), Vector3(0.039, 0.012, 0.018), Color("78985a"))

func _build_goggles() -> void:
	var bone := _rig.find_bone("head")
	if bone < 0:
		return
	var socket := _socket(bone)
	_head_target = Node3D.new()
	socket.add_child(_head_target)
	var forehead := Vector3(0, 1.095, 0.150)
	_head_target.transform = _rig.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.IDENTITY, forehead)
	_goggles = DIVE_GEAR.instantiate() as Node3D
	add_child(_goggles)
	var frame := _goggles.get_node("ForeheadGoggles") as Node3D
	var strap := _goggles.get_node("HeadStrap") as Node3D
	(_goggles.get_node("DivingMask") as Node3D).visible = false
	(_goggles.get_node("Snorkel") as Node3D).visible = false
	frame.position = Vector3.ZERO
	strap.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.78), Vector3(0, 0.335, 0.04) - forehead)

func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_materials[color] = mat
	return _materials[color]

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(parent, pos, mesh, color)

func _ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 16
	mesh.rings = 8
	var node := _mesh(parent, pos, mesh, color)
	node.scale = size

func _mesh(parent: Node3D, pos: Vector3, mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color)
	parent.add_child(node)
	node.position = pos
	return node
