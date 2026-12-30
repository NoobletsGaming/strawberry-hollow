extends RefCounted
## Shared breakfast acting for the existing Pip and Sorrel. Call prepare()
## after the neighbours' usual pose, then pose the table, then call settle().
## No actor, tool, or persistent state is created here.

const RESIDENT := preload("res://features/hollow/council/craft/resident.gd")
const BREAD := 0
const CUP := 1
const ORDER := [[BREAD, CUP], [CUP, BREAD]]

var _table
var _meeting
var _pip: Node3D
var _pip_rig: Skeleton3D
var _pip_controls
var _sorrel
var _last := -1.0
var _step: Array[int] = [0, 0]
var _kind: Array[int] = [-1, -1]
var _phase: Array[float] = [0.0, 0.0]
var _wait: Array[float] = [0.38, 1.45]
var _ate: Array[bool] = [false, false]
var _pip_pose: Array[Transform3D] = []
var _sorrel_pose: Array[Transform3D] = []
var _pip_yaw := 0.0
var _sorrel_yaw := 0.0
var _weight := 0.0
var _prepared := false

func setup(route, table) -> void:
	finish()
	_table = table
	_meeting = route.meeting
	_pip = route.guide.pip
	_pip_rig = route.guide.rig
	_pip_controls = route.meeting._pip_controls
	_sorrel = route.council.company.wonder

## elapsed is seconds since the guests sat down. Talking prevents a new bite
## from starting, while a bite already in progress finishes naturally.
func prepare(elapsed: float, seat_weight: float, is_talking: bool) -> Dictionary:
	var bites := [0.0, 0.0, 0.0, 0.0]
	var sips := [0.0, 0.0, 0.0, 0.0]
	if not _valid():
		return {"bites": bites, "sips": sips}
	if _last >= 0.0 and elapsed < _last:
		_reset_timing()
	var dt := clampf(elapsed - _last, 0.0, 0.10) if _last >= 0.0 else 0.0
	_last = elapsed
	_weight = clampf(seat_weight, 0.0, 1.0)
	# The normal neighbour pass writes a fresh pose before this call each frame.
	_pip_pose = _snapshot(_pip_rig)
	_sorrel_pose = _snapshot(_sorrel._skeleton)
	_pip_yaw = _pip.rotation.y
	_sorrel_yaw = _sorrel.rotation.y
	_prepared = true
	for j in 2:
		var i := j + 1
		if _weight > 0.95:
			_tick(j, dt, is_talking)
		if _kind[j] == BREAD:
			bites[i] = _phase[j]
		elif _kind[j] == CUP:
			sips[i] = _phase[j]
		if _ate[j]:
			bites[i] = 1.0
		var action := _gesture(j)
		if action > 0.001:
			var setting: Vector3 = _table.to_global(_table.setting(i).origin)
			if j == 0:
				_turn_toward(_pip, setting, action, true)
				_meeting._pip_turn("spine_02", Vector3.RIGHT, 0.11 * action)
				_meeting._pip_turn("head", Vector3.RIGHT, 0.13 * action)
			else:
				_turn_toward(_sorrel, setting, action, false)
				_sorrel._turn(RESIDENT.Joint.SPINE, Vector3.RIGHT, 0.17 * action)
				_sorrel._turn(RESIDENT.Joint.HEAD, Vector3.RIGHT, 0.12 * action)
	_update_sorrel_anchors()
	_table.set_mouth(1, _table.global_transform.affine_inverse() * _pip_mouth())
	_table.set_mouth(2, _table.global_transform.affine_inverse() * _sorrel_mouth())
	return {"bites": bites, "sips": sips}

## Call after table.pose(). The real hands drive the last few centimetres of
## each lifted prop. At rest the bread and cup remain on the plate and saucer.
func settle() -> void:
	if not _prepared or not _valid():
		return
	for j in 2:
		var action := _gesture(j)
		if action <= 0.001:
			continue
		var i := j + 1
		var kind := _kind[j]
		var local: Transform3D = _table.bite_frame(i) if kind == BREAD else _table.sip_frame(i)
		var frame: Transform3D = _table.global_transform * local
		var offset := Vector3(-0.026, -0.020, 0.008) if kind == BREAD else Vector3(0.021, -0.018, 0.0)
		var target := frame * offset
		var actual: Vector3
		if j == 0:
			var side := "_r" if kind == BREAD else "_l"
			var shoulder := _pip_rig.find_bone("upperarm" + side)
			if shoulder < 0:
				continue
			var origin := _pip_rig.global_transform * _pip_rig.get_bone_global_pose(shoulder).origin
			actual = _pip_controls.aim_arm(side, target - origin, action, 0.58 * action)
		else:
			actual = _aim_sorrel(kind == BREAD, target, action)
		var lift: float = _table.bite_lift(_phase[j]) if kind == BREAD else _table.sip_lift(_phase[j])
		var lock := smoothstep(0.02, 0.30, lift) * smoothstep(0.91, 1.0, action)
		var correction := (actual - target).limit_length(0.070) * lock
		if kind == BREAD:
			_table.shift_bite(i, correction)
		else:
			_table.shift_cup(i, correction)

## Clear only the two companion overrides and restore the pose sampled before
## our last pass. The neighbours remain owned by their usual world systems.
func finish() -> void:
	if _prepared:
		if is_instance_valid(_pip) and is_instance_valid(_pip_rig):
			_pip.rotation.y = _pip_yaw
			_restore(_pip_rig, _pip_pose)
		if is_instance_valid(_sorrel) and is_instance_valid(_sorrel._skeleton):
			_sorrel.rotation.y = _sorrel_yaw
			_restore(_sorrel._skeleton, _sorrel_pose)
			_update_sorrel_anchors()
	if is_instance_valid(_table):
		_table.clear_mouth(1)
		_table.clear_mouth(2)
	_prepared = false
	_pip_pose.clear()
	_sorrel_pose.clear()
	_reset_timing()

func _valid() -> bool:
	return is_instance_valid(_table) and is_instance_valid(_meeting) and is_instance_valid(_pip) \
		and is_instance_valid(_pip_rig) and _pip_controls != null and is_instance_valid(_sorrel) \
		and is_instance_valid(_sorrel._skeleton)

func _reset_timing() -> void:
	_last = -1.0
	_step = [0, 0]
	_kind = [-1, -1]
	_phase = [0.0, 0.0]
	_wait = [0.38, 1.45]
	_ate = [false, false]

func _tick(j: int, dt: float, talking: bool) -> void:
	if _step[j] >= 2:
		return
	if _kind[j] < 0:
		_wait[j] = maxf(0.0, _wait[j] - dt)
		if _wait[j] <= 0.0 and not talking:
			_kind[j] = ORDER[j][_step[j]]
			_phase[j] = 0.0
		return
	var duration := 1.90 if _kind[j] == BREAD else 2.10
	_phase[j] = minf(1.0, _phase[j] + dt / duration)
	if _phase[j] >= 1.0:
		if _kind[j] == BREAD:
			_ate[j] = true
		_step[j] += 1
		_kind[j] = -1
		_phase[j] = 0.0
		_wait[j] = 1.10

func _gesture(j: int) -> float:
	if _kind[j] < 0:
		return 0.0
	return _weight * smoothstep(0.0, 0.22, _phase[j]) * (1.0 - smoothstep(0.82, 1.0, _phase[j]))

func _turn_toward(actor: Node3D, target: Vector3, weight: float, faces_back: bool) -> void:
	var direction := target - actor.global_position
	var parent := actor.get_parent() as Node3D
	if parent != null:
		direction = parent.global_basis.inverse() * direction
	if Vector2(direction.x, direction.z).length_squared() < 0.0001:
		return
	var yaw := atan2(-direction.x, -direction.z) if faces_back else atan2(direction.x, direction.z)
	actor.rotation.y += clampf(angle_difference(actor.rotation.y, yaw), -0.54, 0.54) * weight

## The Pip mesh faces -Z. Apply the actual posed head delta to its lip landmark.
func _pip_mouth() -> Transform3D:
	var head := _pip_rig.find_bone("head")
	var rest := _pip.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.54, -0.105))
	if head < 0:
		return rest
	var delta := _pip_rig.global_transform * _pip_rig.get_bone_global_pose(head) \
		* _pip_rig.get_bone_global_rest(head).affine_inverse() * _pip_rig.global_transform.affine_inverse()
	return (delta * rest).orthonormalized()

## Sorrel's face pieces are authored in the resident skeleton's rest space.
func _sorrel_mouth() -> Transform3D:
	var rig: Skeleton3D = _sorrel._skeleton
	var head: int = _sorrel._indices[RESIDENT.Joint.HEAD]
	var delta := rig.global_transform * rig.get_bone_global_pose(head) * rig.get_bone_global_rest(head).affine_inverse()
	return (delta * Transform3D(Basis.IDENTITY, _sorrel._mouth)).orthonormalized()

func _aim_sorrel(right: bool, target: Vector3, weight: float) -> Vector3:
	var rig: Skeleton3D = _sorrel._skeleton
	var joint: int = RESIDENT.Joint.ARM_R if right else RESIDENT.Joint.ARM_L
	var bone: int = _sorrel._indices[joint]
	var shoulder := rig.global_transform * rig.get_bone_global_pose(bone).origin
	var palm: Node3D = _sorrel._right if right else _sorrel._left
	var mark := Vector3(0.151 if right else -0.151, 0.31, 0.024)
	var from := palm.to_global(mark) - shoulder
	var toward := target - shoulder
	if from.length_squared() > 0.00001 and toward.length_squared() > 0.00001:
		var turn := Quaternion(from.normalized(), toward.normalized())
		var basis := (rig.global_basis * rig.get_bone_global_pose(bone).basis).orthonormalized().get_rotation_quaternion()
		var local_turn := basis.inverse() * turn * basis
		var rot := rig.get_bone_pose_rotation(bone) * Quaternion.IDENTITY.slerp(local_turn, weight)
		rig.set_bone_pose_rotation(bone, rot.normalized())
		_update_sorrel_anchors()
	return palm.to_global(mark)

func _update_sorrel_anchors() -> void:
	var rig: Skeleton3D = _sorrel._skeleton
	for i in _sorrel._anchors.size():
		var anchor: Node3D = _sorrel._anchors[i]
		if anchor != null:
			anchor.transform = rig.get_bone_global_pose(_sorrel._indices[i]) * _sorrel._rest_inverse[i]

func _snapshot(rig: Skeleton3D) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for i in rig.get_bone_count():
		poses.append(rig.get_bone_pose(i))
	return poses

func _restore(rig: Skeleton3D, poses: Array[Transform3D]) -> void:
	for i in mini(rig.get_bone_count(), poses.size()):
		rig.set_bone_pose(i, poses[i])
