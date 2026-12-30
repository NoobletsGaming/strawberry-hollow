extends Node3D
## Temporary Act I dressing state. The player can take either item first.

const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
const TRAINERS := &"trainers"
const SCARF := &"scarf"
const TRAINER_MARK := Vector3(0.70, 3.25, -1.79)
const SCARF_MARK := Vector3(0.81, 3.24, -1.49)
const GOGGLES_SECONDS := 1.8
const PREP_SECONDS := 5.6
const SHAPES := preload("res://features/act_opening/ride_shapes.gd")
const REACH := preload("res://features/act_opening/hand_reach.gd")
const PALM := preload("res://features/character/chibi_pose_preset.gd")
const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const FOLDED_MAP := preload("res://features/character/finishes/folded_map.gd")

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
var _pose: GearPose
var preparing := false
var prepare_time := 0.0
var _prepare_pos := Vector3.ZERO
var _prepare_stand := Vector3.ZERO
var _prepare_had_trainers := false
var _prepare_had_scarf := false
var _prepare_duration := PREP_SECONDS
var _moving_trainers: Array[Node3D] = []
var _moving_scarf: Node3D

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
	_build_prepare_props()
	reset()

func _build_prepare_props() -> void:
	for side: float in [-1.0, 1.0]:
		var prop := Node3D.new()
		add_child(prop)
		_moving_trainers.append(prop)
		SHAPES.oval(prop, Vector3(0, 0.022, 0), Vector3(0.14, 0.046, 0.27), Color("e3c29a"))
		SHAPES.oval(prop, Vector3(0, 0.068, 0), Vector3(0.13, 0.10, 0.25), Color("f3a587"))
		SHAPES.box(prop, Vector3(0, 0.117, -0.03), Vector3(0.085, 0.01, 0.045), Color("ac92d2"))
	_moving_scarf = Node3D.new()
	add_child(_moving_scarf)
	# Soft folds and a fringed end make the scarf readable while it is in her hands.
	for i in 3:
		SHAPES.oval(_moving_scarf, Vector3(0, i * 0.022, 0), Vector3(0.30, 0.041, 0.125),
			Color("c9655d") if i == 0 else Color("e58173"))
	for i in 5:
		var z := (i - 2) * 0.015
		SHAPES.rod(_moving_scarf, Vector3(0.122, 0.015, z), Vector3(0.177, 0.009, z * 1.1),
			0.0045, Color("d36e63"))

func reset() -> void:
	_taken.clear()
	set_map_carried(false)
	goggles_worn = false
	don_count = 0
	_don_time = -1.0
	_dress_time = -1.0
	_dress_item = &""
	preparing = false
	prepare_time = 0.0
	for prop in _moving_trainers:
		prop.hide()
	if is_instance_valid(_moving_scarf):
		_moving_scarf.hide()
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

func can_prepare(pos: Vector3) -> bool:
	var home = opening.get_node_or_null("Home")
	return home != null and home.revealed and not preparing and _don_time < 0.0 and not ready_to_leave() \
		and absf(pos.y - 3.0) < 0.65 and Vector2(pos.x - 0.81, pos.z + 1.68).length() < 1.15

func begin_prepare(pos: Vector3) -> bool:
	if not can_prepare(pos):
		return false
	preparing = true
	prepare_time = 0
	_prepare_had_trainers = has_item(TRAINERS)
	_prepare_had_scarf = has_item(SCARF)
	_prepare_duration = (1.75 if _prepare_had_trainers and _prepare_had_scarf else
		3.18 if _prepare_had_trainers else 4.85 if _prepare_had_scarf else PREP_SECONDS)
	_prepare_pos = pos
	var away := Vector3(pos.x - 0.81, 0, pos.z + 1.68).normalized()
	if away.length_squared() < 0.01:
		away = Vector3.RIGHT
	var edge := minf(0.215 / maxf(absf(away.x), 0.001), 0.325 / maxf(absf(away.z), 0.001))
	var near := Vector3(0.81, pos.y, -1.68) + away * (edge + 0.28)
	_prepare_stand = near
	don_count += 1
	return true

func advance_prepare(delta: float) -> void:
	if not preparing:
		return
	prepare_time = minf(_prepare_duration, prepare_time + delta)
	var t := _gear_clock()
	var home = opening.get_node_or_null("Home")
	var actor: Node3D = opening.runner
	var stand := _prepare_pos.lerp(_prepare_stand, smoothstep(0.0, 0.45, t))
	opening._place_scripted_runner(stand, Vector3(0.81, 3.4, -1.68), delta)
	for i in _moving_trainers.size():
		var start := Vector3(0.70 + i * 0.13, 3.23, -1.79)
		var foot := actor.global_transform * Vector3(-0.10 if i == 0 else 0.10, 0.03, -0.045)
		var u := smoothstep(0.55 + i * 0.80, 1.50 + i * 0.80, t)
		var prop: Node3D = _moving_trainers[i]
		prop.visible = not _prepare_had_trainers and t >= 0.55 and (u < 1.0 or t < 2.30)
		prop.global_position = start.lerp(foot, u) + Vector3.UP * sin(PI * u) * 0.22
		prop.rotation.y = actor.rotation.y
	if t >= 0.55:
		home.set_gear_taken(TRAINERS, true)
		for shoe: MeshInstance3D in _travel_shoes:
			shoe.hide()
	if t >= 2.30:
		OUTFIT.set_parts_visible(_trainer_parts, true)
	var scarf := smoothstep(3.36, 3.95, t)
	_moving_scarf.visible = not _prepare_had_scarf and t >= 2.75 and scarf < 1.0
	var neck := actor.global_transform * Vector3(-0.04, 0.81, -0.14)
	var cheek := actor.global_transform * Vector3(-0.06, 0.75, -0.17)
	var lift := smoothstep(2.75, 3.20, t)
	_moving_scarf.global_position = Vector3(0.81, 3.24, -1.49).lerp(cheek, lift).lerp(neck, scarf)
	_moving_scarf.rotation = Vector3(-0.5 * sin(PI * scarf), actor.rotation.y, 0.28 * lift * (1.0 - scarf))
	if t >= 2.75:
		home.set_gear_taken(SCARF, true)
	if scarf >= 1.0:
		OUTFIT.set_parts_visible(_scarf_parts, true)
	var grab := smoothstep(3.85, 4.42, t)
	var goggles := smoothstep(4.42, 5.15, t)
	if is_instance_valid(_goggles) and is_instance_valid(_head_target):
		_goggles.show()
		var facing := Basis(Vector3.UP, actor.global_rotation.y)
		var chest := Transform3D(facing, actor.global_transform * Vector3(-0.03, 0.59, -0.26))
		var forehead := Transform3D(facing, _head_target.global_position)
		_goggles.global_transform = _goggle_box_transform.interpolate_with(chest, grab) \
			.interpolate_with(forehead, goggles)
		_goggles.global_position += Vector3.UP * sin(PI * goggles) * 0.035
	var cam: Camera3D = opening.sequence_camera
	# Look back from the box side. The old rear view hid both hands and the
	# scarf behind the hair. Rise slightly for the two-handed goggles gesture.
	var rise := smoothstep(2.3, 3.6, t)
	cam.global_position = Vector3(1.62, 3.72, -0.70).lerp(Vector3(0.50, 4.02, -0.65), rise)
	cam.fov = 70
	cam.look_at(actor.global_position + Vector3(-0.05 * rise, lerpf(0.49, 0.62, rise), 0))
	cam.make_current()
	if prepare_time >= _prepare_duration:
		preparing = false
		restore_ready()

## Skip gestures for gear already collected on a previous visit.
func _gear_clock() -> float:
	if _prepare_had_trainers and _prepare_had_scarf:
		return 3.85 + prepare_time
	if _prepare_had_trainers:
		return 2.42 + prepare_time
	if _prepare_had_scarf and prepare_time > 2.65:
		if prepare_time < 3.10:
			return lerpf(2.65, 3.85, smoothstep(2.65, 3.10, prepare_time))
		return 3.85 + prepare_time - 3.10
	return prepare_time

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

func restore_ready() -> void:
	restore_items(true, true, true)

## Restore the individual items before resuming play. If both are packed
## during the goggles gesture, finish that gesture from the restored position.
func restore_items(trainers: bool, scarf: bool, goggles: bool) -> void:
	_taken[TRAINERS] = trainers
	_taken[SCARF] = scarf
	goggles_worn = goggles and trainers and scarf
	_don_time = -1.0
	_dress_time = -1.0
	OUTFIT.set_parts_visible(_trainer_parts, trainers)
	OUTFIT.set_parts_visible(_scarf_parts, scarf)
	set_goggles_visible(goggles_worn)
	for shoe: MeshInstance3D in _travel_shoes:
		shoe.visible = not trainers
	var home: Node = opening.get_node_or_null("Home")
	if home:
		home.call("set_gear_taken", TRAINERS, trainers)
		home.call("set_gear_taken", SCARF, scarf)
	if is_instance_valid(_goggles):
		_goggles.visible = not goggles_worn
	if trainers and scarf and not goggles_worn:
		_start_don()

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
	if preparing:
		_apply_preparation_pose(rig)
	elif _don_time >= 0.0:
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

## Solve the hands after the normal animation, so the fingers follow the props.
func _apply_preparation_pose(rig: Skeleton3D) -> void:
	var t := _gear_clock()
	var bend := smoothstep(0.30, 0.85, t) * (1.0 - smoothstep(2.65, 3.15, t)) if not _prepare_had_trainers else 0.0
	_crouch(rig, 0.14 * bend)
	_turn(rig, "spine_01", Vector3.RIGHT, 0.70 * bend)
	_turn(rig, "head", Vector3.RIGHT, 0.12 * bend)
	var first := smoothstep(0.28, 0.65, t) * (1.0 - smoothstep(1.42, 1.62, t)) if not _prepare_had_trainers else 0.0
	var second := smoothstep(1.42, 1.65, t) * (1.0 - smoothstep(2.28, 2.65, t)) if not _prepare_had_trainers else 0.0
	if first > 0.0 or second > 0.0:
		var shoe := _moving_trainers[0].global_position.lerp(_moving_trainers[1].global_position,
				smoothstep(1.42, 1.62, t))
		_reach(rig, "_r", shoe + Vector3.UP * 0.055, maxf(first, second))
	var scarf := smoothstep(2.42, 2.78, t) * (1.0 - smoothstep(3.92, 4.20, t)) if not _prepare_had_scarf else 0.0
	if scarf > 0.0:
		_turn(rig, "head", Vector3.UP, -0.20 * scarf)
		var grip := Vector3(-0.115, 0.015, 0)
		_reach(rig, "_l", _moving_scarf.global_transform * grip, scarf)
		# Bring the soft prop to the palm's actual reach before the other hand takes it.
		var correction := _palm_position(rig, "_l") - _moving_scarf.global_transform * grip
		_moving_scarf.global_position += correction.limit_length(0.12) * smoothstep(0.8, 1.0, scarf)
		_reach(rig, "_l", _moving_scarf.global_transform * grip, scarf)
		var wrap := smoothstep(3.18, 3.45, t) * (1.0 - smoothstep(3.90, 4.20, t))
		_reach(rig, "_r", _moving_scarf.global_transform * Vector3(0.115, 0.015, 0), wrap)
	var goggles := smoothstep(3.56, 3.95, t) * (1.0 - smoothstep(5.15, 5.48, t))
	if goggles > 0.0 and is_instance_valid(_goggles):
		var correction := Vector3.ZERO
		for side: String in ["_l", "_r"]:
			var edge := _goggles.global_transform * Vector3(-0.09 if side == "_l" else 0.09, 0, 0)
			_reach(rig, side, edge, goggles)
			correction += _palm_position(rig, side) - edge
		_goggles.global_position += (correction * 0.5).limit_length(0.06) * smoothstep(0.8, 1.0, goggles)
		for side: String in ["_l", "_r"]:
			var edge := _goggles.global_transform * Vector3(-0.09 if side == "_l" else 0.09, 0, 0)
			_reach(rig, side, edge, goggles)

func _palm_position(rig: Skeleton3D, side: String) -> Vector3:
	var hand := rig.find_bone("hand" + side)
	return rig.global_transform * rig.get_bone_global_pose(hand) * PALM.station_palm_offset(rig, StringName("hand" + side)).origin

## Lower the hips with planted soles while she reaches for the trainers.
func _crouch(rig: Skeleton3D, depth: float) -> void:
	var pelvis := rig.find_bone("pelvis")
	if depth <= 0.0 or pelvis < 0:
		return
	var feet: Dictionary = {}
	for side: String in ["_l", "_r"]:
		var foot := rig.find_bone("foot" + side)
		if foot >= 0:
			feet[side] = rig.get_bone_global_pose(foot)
	var shift := rig.global_basis.inverse() * Vector3.DOWN * depth
	var parent := rig.get_bone_parent(pelvis)
	if parent >= 0:
		shift = rig.get_bone_global_pose(parent).basis.inverse() * shift
	rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + shift)
	for side: String in feet:
		var thigh := rig.find_bone("thigh" + side)
		var calf := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if thigh < 0 or calf < 0:
			continue
		var target: Transform3D = feet[side]
		var pole := Vector3(0.07 if side == "_l" else -0.07, 0, 1)
		var solved := IK.solve_chain(rig.get_bone_global_pose(thigh), rig.get_bone_global_pose(calf),
			rig.get_bone_global_pose(foot), target.origin, pole)
		IK.apply_chain_to_skeleton(rig, thigh, calf, foot, solved, target.basis, true)

func _reach(rig: Skeleton3D, side: String, target: Vector3, weight: float) -> void:
	REACH.solve(rig, side, target, weight)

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
			FOLDED_MAP.build(_map)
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
