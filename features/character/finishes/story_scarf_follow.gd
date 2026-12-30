extends SkeletonModifier3D
## Optional story-only scarf follow-through. The native scarf roots, existing
## accessory springs and woodland breeze remain in charge of the collar.

const CHAINS := [[&"scarf_02", &"scarf_03", &"scarf_04", &"scarf_05"],
	[&"scarf_b_02", &"scarf_b_03"]]

var _player: ChibiPlayer
var _rig_id := 0
var _bones := PackedInt32Array()
var _share := PackedFloat32Array()
var _rates := PackedFloat32Array()
var _angles: Array[Vector3] = []
var _speed: Array[Vector3] = []

## Mount after the existing pose and breeze modifiers on the same skeleton.
## This only reads the motor snapshot and writes scarf tip bone rotations.
func configure(player: ChibiPlayer) -> void:
	_player = player
	reset_motion()

func reset_motion() -> void:
	for i in _angles.size():
		_angles[i] = Vector3.ZERO
		_speed[i] = Vector3.ZERO

func _process_modification_with_delta(delta: float) -> void:
	var rig := get_skeleton()
	if rig == null or not is_instance_valid(_player) or not is_instance_valid(_player.chibi):
		reset_motion()
		return
	if _player.chibi.is_external_control_active():
		reset_motion()
		return
	var state := _player.chibi.snapshot()
	var actor_basis := _player.get_read_view().get_interpolated_world_transform().basis.orthonormalized()
	var actor_to_rig := rig.global_basis.orthonormalized().inverse() * actor_basis
	step(rig, state, actor_to_rig, delta)

## The separate step also makes the damping and bone bounds testable without a
## running player. The caller supplies actor axes in skeleton space.
func step(rig: Skeleton3D, state: ShCharacterSnapshot, actor_to_rig: Basis, delta: float) -> void:
	if rig == null or state == null: return
	if _rig_id != rig.get_instance_id(): _bind(rig)
	if state.was_reset or state.sliding or state.rolling:
		reset_motion()
		return
	var forward := clampf(state.local_velocity.y / 5., -1., 1.)
	var lateral := clampf(state.local_velocity.x / 5., -1., 1.)
	var turn := clampf(state.yaw_delta * 60. / 3., -1., 1.)
	var rise := 0. if state.grounded else clampf(state.vertical_speed / 6., -1., 1.)
	# A quiet lag behind travel, with no extra motion when the actor is still.
	var target := Vector3(-.075 * forward - .025 * rise, .045 * turn - .018 * lateral, .022 * lateral)
	var dt := clampf(delta, 0., .1)
	var right := (actor_to_rig * Vector3.RIGHT).normalized()
	var up := (actor_to_rig * Vector3.UP).normalized()
	var facing := (actor_to_rig * Vector3.FORWARD).normalized()
	for i in _bones.size():
		# Exact critically damped spring step. The tips respond a little later.
		var rate := _rates[i]
		var offset := _angles[i] - target * _share[i]
		var impulse := (_speed[i] + rate * offset) * dt
		var decay := exp(-rate * dt)
		_angles[i] = target * _share[i] + (offset + impulse) * decay
		_speed[i] = (_speed[i] - rate * impulse) * decay
		if _angles[i].length_squared() < .00000001 and _speed[i].length_squared() < .00000001:
			_angles[i] = Vector3.ZERO
			_speed[i] = Vector3.ZERO
			continue
		var bone := _bones[i]
		var parent := rig.get_bone_parent(bone)
		if parent < 0: continue
		var parent_rotation := rig.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
		var angle := _angles[i]
		var rotation := Quaternion(up, angle.y) * Quaternion(right, angle.x) * Quaternion(facing, angle.z)
		var local := parent_rotation.inverse() * rotation * parent_rotation
		rig.set_bone_pose_rotation(bone, (local * rig.get_bone_pose_rotation(bone)).normalized())

func _bind(rig: Skeleton3D) -> void:
	_rig_id = rig.get_instance_id()
	_bones.clear()
	_share.clear()
	_rates.clear()
	_angles.clear()
	_speed.clear()
	for chain: Array in CHAINS:
		var total := float(chain.size() * (chain.size() + 1)) * .5
		for i in chain.size():
			var bone := rig.find_bone(String(chain[i]))
			if bone < 0: continue
			_bones.append(bone)
			_share.append(float(i + 1) / total)
			_rates.append(13. - float(i) * 1.6)
			_angles.append(Vector3.ZERO)
			_speed.append(Vector3.ZERO)
