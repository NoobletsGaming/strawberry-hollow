extends Node3D
## Temporary Act I dressing state. The player can take either item first.

const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
const TRAINERS := &"trainers"
const SCARF := &"scarf"
const TRAINER_MARK := Vector3(0.70, 3.25, -1.79)
const SCARF_MARK := Vector3(0.81, 3.24, -1.49)
const GOGGLES_SECONDS := 1.8

var opening: Node
var goggles_worn := false
var don_count := 0
var _taken: Dictionary = {}
var _rig: Skeleton3D
var _trainer_parts: Array[Node] = []
var _scarf_parts: Array[Node] = []
var _goggle_parts: Array[Node] = []
var _travel_shoes: Array[Node] = []
var _head_target: Node3D
## The box prop moves during the gesture. The skinned originals take over on contact.
var _goggles: Node3D
var _map: Node3D
var _goggle_box_transform := Transform3D.IDENTITY
var _goggle_start := Transform3D.IDENTITY
var _start_position := Vector3.ZERO
var _don_time := -1.0
var _dress_item: StringName = &""
var _dress_time := -1.0
var _dress_position := Vector3.ZERO
var _materials: Dictionary = {}
var _pose: GearPose

class GearPose extends SkeletonModifier3D:
	var gear: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(gear):
			gear.apply_pose(get_skeleton())

func setup(owner: Node) -> void:
	opening = owner
	_rig = owner.player_skeleton()
	_trainer_parts = OUTFIT.parts_for(owner.runner, OUTFIT.TRAINERS)
	_scarf_parts = OUTFIT.parts_for(owner.runner, OUTFIT.SCARF)
	_goggle_parts = OUTFIT.parts_for(owner.runner, OUTFIT.GOGGLES)
	_travel_shoes = owner.runner.find_children("TravelShoe*", "MeshInstance3D", true, false)
	var home := owner.get_node_or_null("Home")
	if home:
		_goggles = home.get("goggles") as Node3D
		if _goggles:
			_goggle_box_transform = _goggles.transform
	if _rig:
		_build_head_target()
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
	OUTFIT.set_parts_visible(_trainer_parts, false)
	OUTFIT.set_parts_visible(_scarf_parts, false)
	set_goggles_visible(false)
	for shoe: MeshInstance3D in _travel_shoes:
		shoe.show()
	if is_instance_valid(_goggles):
		_goggles.transform = _goggle_box_transform
		_goggles.show()
		_goggles.reset_physics_interpolation()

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
	OUTFIT.set_parts_visible(_trainer_parts if item == TRAINERS else _scarf_parts, true)
	if item == TRAINERS:
		for shoe: MeshInstance3D in _travel_shoes:
			shoe.hide()
	if has_item(TRAINERS) and has_item(SCARF):
		_start_don()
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

func set_goggles_visible(shown: bool) -> void:
	OUTFIT.set_parts_visible(_goggle_parts, shown)

func _start_don() -> void:
	don_count += 1
	_don_time = 0.0
	_start_position = opening.player_position()
	if is_instance_valid(_goggles):
		_goggle_start = _goggles.global_transform
		_goggles.show()
		_sync_goggles()
	elif is_instance_valid(_head_target):
		_goggle_start = _head_target.global_transform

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

# Track the live head even while the story clock is stopped.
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
	if is_instance_valid(_goggles):
		_goggles.hide()
	set_goggles_visible(true)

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
	if carried and not is_instance_valid(_map) and _rig:
		var bone := _rig.find_bone("pelvis")
		if bone < 0:
			bone = _rig.find_bone("spine_01")
		if bone >= 0:
			var socket := _socket(bone)
			_map = Node3D.new()
			_map.name = "FoldedMap"
			socket.add_child(_map)
			var rest := _rig.get_bone_global_rest(bone)
			_map.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0.13, 0, -0.08))
			_box(_map, Vector3.ZERO, Vector3(0.11, 0.17, 0.025), Color("e2c88d"))
			_box(_map, Vector3(0, 0.035, -0.014), Vector3(0.07, 0.018, 0.006), Color("739c74"))
	if is_instance_valid(_map):
		_map.visible = carried

func _socket(bone: int) -> BoneAttachment3D:
	var socket := BoneAttachment3D.new()
	socket.bone_name = _rig.get_bone_name(bone)
	_rig.add_child(socket)
	return socket

func is_trainer_part(label: String) -> bool:
	return OUTFIT.part_kind(label) == TRAINERS

func _build_head_target() -> void:
	var bone := _rig.find_bone("head")
	if bone < 0:
		return
	var socket := _socket(bone)
	_head_target = Node3D.new()
	socket.add_child(_head_target)
	var forehead := Vector3(0, 1.095, 0.150)
	_head_target.transform = _rig.get_bone_global_rest(bone).affine_inverse() * Transform3D(Basis.IDENTITY, forehead)

func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_materials[color] = mat
	return _materials[color]

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color)
	parent.add_child(node)
	node.position = pos
