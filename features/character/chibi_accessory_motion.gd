extends ShPoseActingAdapter
## Layers jump weight, turning response and accessory follow-through inside the single ShPoseModifier3D pass.

const FULL_AIR_SPEED := 4.8
const SPRING_RATE := 17.0
const SPRING_DAMPING := 19.0
const MAX_SPRING_STEP := 1.0 / 30.0
const SCARF_ANCHORED_LENGTH := 0.07
const SCARF_WEIGHTED_LENGTH := 0.28
const SCARF_HEM_WEIGHT := 0.92
const HEAD_BANK_COMPENSATION := 0.75

const LOAD_RELEASE_SECONDS := 0.075
const DRIVE_PEAK_SECONDS := 0.095
const DRIVE_END_SECONDS := 0.31

var _skeleton: Skeleton3D
var _pelvis := -1
var _jump_load := 0.0
var _launch_age := DRIVE_END_SECONDS
var _launch_load := 0.0
var _launch_side := 0.0
var _stride_bend := 0.0
var _travel := Vector2.ZERO
var _scarf_bone := -1
var _sprout_bone := -1
var _spine_01_bone := -1
var _torso_bone := -1
var _head_bone := -1
var _pending_pelvis_offset_y := 0.0
var _pending_jump_lean := 0.0
var _pending_jump_drive := 0.0
var _jump_pose_active := false
## Right bank and forward pitch in radians, following the visible heading.
var torso_lean := Vector2.ZERO
## Normalized 0..1 overhead glide leg-swing intensity (0 = upright, 1 = full flying/paragliding trail).
var hang_glide_swing := 0.0
var _glide_swing := 0.0
var _glide_time := 0.0
## Optional pendulum swing pump sample (x = angle unit -1..1, y = angular speed unit -1..1).
var swing_pump_active := false
var swing_pump_sample := Vector2.ZERO
## Optional aerial backflip progress (0..1 when active, < 0 when inactive).
var aerial_flip_progress := -1.0
# Scarf pitch and roll, then sprout pitch and roll, in skeleton axes.
var _angles := Vector4.ZERO
var _angular_velocity := Vector4.ZERO


func bind_skeleton(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	if skeleton == null:
		return
	_pelvis = skeleton.find_bone("pelvis")
	_scarf_bone = skeleton.find_bone("scarf_b_01")
	_sprout_bone = skeleton.find_bone("ahoge_01")
	_spine_01_bone = skeleton.find_bone("spine_01")
	_torso_bone = skeleton.find_bone("spine_02")
	_head_bone = skeleton.find_bone("head")
	if _scarf_bone >= 0:
		var scarf := skeleton.get_node_or_null("scarf | Outfit") as MeshInstance3D
		if scarf != null and scarf.skin != null and scarf.mesh is ArrayMesh:
			_fit_scarf_weights(scarf, skeleton.get_bone_global_rest(_scarf_bone).origin.y)


func update_motion(
	state: ShCharacterSnapshot,
	wind_velocity: Vector3,
	stride_phase: float,
	delta: float,
	visual_yaw_offset := 0.0,
	visual_yaw_delta := 0.0
) -> void:
	if state.was_reset:
		_jump_load = 0.0
		_launch_age = DRIVE_END_SECONDS
		_angles = Vector4.ZERO
		_angular_velocity = Vector4.ZERO
		torso_lean = Vector2.ZERO
		_pending_pelvis_offset_y = 0.0
		_pending_jump_lean = 0.0
		_pending_jump_drive = 0.0
		_jump_pose_active = false
		hang_glide_swing = 0.0
		_glide_swing = 0.0
		_glide_time = 0.0
		swing_pump_active = false
		swing_pump_sample = Vector2.ZERO
		aerial_flip_progress = -1.0
		return

	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	# Snapshot X is actor-right. The model's +X is left and +Z is forward.
	var wind := _skeleton.global_basis.inverse() * wind_velocity
	var visible_velocity := state.local_velocity.rotated(-visual_yaw_offset)
	_update_jump(state, visible_velocity, stride_phase, delta)
	var relative_air := Vector2(
		wind.x + visible_velocity.x,
		wind.z - visible_velocity.y
	) / FULL_AIR_SPEED
	var turn := clampf(visual_yaw_delta / delta, -8.0, 8.0)
	var lateral := clampf(relative_air.x - 0.05 * turn, -1.0, 1.0)
	var backward := clampf(-relative_air.y, -1.0, 1.0)
	var stride_load := minf(state.speed / FULL_AIR_SPEED, 1.0) if state.grounded else 0.0
	var step_sway := sin(stride_phase * TAU) * stride_load
	var scarf_lift := maxf(backward, 0.0) * (0.48 + 0.07 * cos(stride_phase * TAU * 2.0))
	var action_weight := 0.25 if state.rolling or state.sliding else 1.0
	var target := Vector4(
		scarf_lift,
		0.35 * lateral + 0.09 * step_sway,
		-0.24 * backward + 0.035 * step_sway,
		-0.27 * lateral - 0.05 * step_sway
	) * action_weight
	var target_glide := clampf(hang_glide_swing, 0.0, 1.0)
	var glide_rate := 10.0 if target_glide > _glide_swing else 16.0
	_glide_swing = lerpf(_glide_swing, target_glide, 1.0 - exp(-glide_rate * delta))
	if _glide_swing <= 0.001:
		_glide_swing = 0.0
		_glide_time = 0.0
	else:
		_glide_time += delta
	var step := minf(delta, MAX_SPRING_STEP)
	var acceleration := (target - _angles) * SPRING_RATE * SPRING_RATE - _angular_velocity * SPRING_DAMPING
	_angular_velocity += acceleration * step
	_angles += _angular_velocity * step


func apply_pre_ik_acting(skeleton: Skeleton3D) -> void:
	_pending_pelvis_offset_y = 0.0
	_pending_jump_lean = 0.0
	_pending_jump_drive = 0.0
	if _glide_swing > 0.001 and _pelvis >= 0:
		_jump_pose_active = false
		var s := _glide_swing
		var flutter := sin(_glide_time * 5.2) * 0.055 * s
		var kick := sin(_glide_time * 4.1) * 0.07 * s
		_rotate_joint(skeleton, _pelvis, deg_to_rad(38.0) * s + flutter * 0.45, 0.0)
		for side in [1.0, -1.0]:
			var suffix := "_l" if side > 0.0 else "_r"
			var thigh := skeleton.find_bone("thigh" + suffix)
			var calf := skeleton.find_bone("calf" + suffix)
			var foot := skeleton.find_bone("foot" + suffix)
			if thigh >= 0:
				_rotate_joint(skeleton, thigh, deg_to_rad(34.0) * s + side * kick, 0.0)
			if calf >= 0:
				_rotate_joint(skeleton, calf, -deg_to_rad(18.0) * s - side * kick * 0.4, 0.0)
			if foot >= 0:
				_rotate_joint(skeleton, foot, deg_to_rad(24.0) * s, 0.0)
		_pending_pelvis_offset_y = 0.065 * s
		return
	if swing_pump_active and _pelvis >= 0:
		_jump_pose_active = false
		var angle_phase := clampf(swing_pump_sample.x, -1.0, 1.0)
		var speed_phase := clampf(swing_pump_sample.y, -1.0, 1.0)
		var load := smoothstep(0.10, 0.78, absf(speed_phase))
		_rotate_joint(skeleton, _pelvis, deg_to_rad(3.0 * angle_phase), 0.0)
		for side in [1.0, -1.0]:
			var suffix := "_l" if side > 0.0 else "_r"
			var thigh := skeleton.find_bone("thigh" + suffix)
			var calf := skeleton.find_bone("calf" + suffix)
			if thigh >= 0:
				_rotate_joint(skeleton, thigh, deg_to_rad(-24.0 * load + 4.0 * (1.0 - load)), 0.0)
			if calf >= 0:
				_rotate_joint(skeleton, calf, deg_to_rad(40.0 * load), 0.0)
		return
	if aerial_flip_progress >= 0.0 and _pelvis >= 0:
		_jump_pose_active = false
		var t := clampf(aerial_flip_progress, 0.0, 1.0)
		var extension := 1.0 - smoothstep(0.0, 0.14, t)
		var tuck := smoothstep(0.02, 0.16, t) * (1.0 - smoothstep(0.38, 0.78, t))
		var opening := smoothstep(0.30, 0.98, t)
		var arm_open := maxf(opening, smoothstep(0.02, 0.13, t))
		_rotate_joint(skeleton, _pelvis, deg_to_rad(5.0 * tuck - 2.0 * opening), 0.0)
		for side in [1.0, -1.0]:
			var suffix := "_l" if side > 0.0 else "_r"
			var thigh := skeleton.find_bone("thigh" + suffix)
			var calf := skeleton.find_bone("calf" + suffix)
			var upper_arm := skeleton.find_bone("upperarm" + suffix)
			var lower_arm := skeleton.find_bone("lowerarm" + suffix)
			if thigh >= 0:
				_rotate_joint(skeleton, thigh, deg_to_rad(8.0 * extension - 58.0 * tuck), 0.0)
			if calf >= 0:
				_rotate_joint(skeleton, calf, deg_to_rad(88.0 * tuck), 0.0)
			if upper_arm >= 0:
				_rotate_joint(skeleton, upper_arm, deg_to_rad(36.0 * tuck), deg_to_rad(26.0 * arm_open * side))
			if lower_arm >= 0:
				_rotate_joint(skeleton, lower_arm, deg_to_rad(-42.0 * tuck), 0.0)
		return
	_jump_pose_active = _pelvis >= 0 and (_jump_load > 0.0 or _launch_age < DRIVE_END_SECONDS)
	if not _jump_pose_active:
		return

	var drive := smoothstep(0.0, DRIVE_PEAK_SECONDS, _launch_age) * (
		1.0 - smoothstep(DRIVE_PEAK_SECONDS, DRIVE_END_SECONDS, _launch_age)
	)
	var speed := _travel.length()
	var bend := lerpf(0.53 * _jump_load, _stride_bend * _jump_load * _jump_load, speed)
	var lowest := INF
	for side in [1.0, -1.0]:
		var suffix := "_l" if side > 0.0 else "_r"
		var thigh := skeleton.find_bone("thigh" + suffix)
		var calf := skeleton.find_bone("calf" + suffix)
		var foot := skeleton.find_bone("foot" + suffix)
		if thigh < 0 or calf < 0 or foot < 0:
			continue
		# Bend both knees from the live stride, keeping each sneaker's pitch.
		# The support leg extends as the opposite thigh and arm drive forward.
		var support: float = side * _launch_side * speed
		var lift := support * drive
		var flex := bend * (1.0 + 0.22 * support)
		_rotate_joint(skeleton, thigh, -flex + 0.42 * lift, 0.0)
		_rotate_joint(skeleton, calf, 1.82 * flex - 0.40 * lift, 0.0)
		_rotate_joint(skeleton, foot, -0.82 * flex, 0.0)
		var arm := skeleton.find_bone("upperarm" + suffix)
		_rotate_joint(skeleton, arm, 0.50 * _jump_load - 0.30 * drive - 0.40 * lift, 0.0)
		if _jump_load > 0.0:
			lowest = minf(lowest, _sole_height(skeleton, foot))

	if is_finite(lowest):
		# Return pelvis drop to the single pelvis writer in ShPoseModifier3D.
		var weight := 1.0 if _launch_age >= DRIVE_END_SECONDS else 1.0 - smoothstep(
			0.0, LOAD_RELEASE_SECONDS, _launch_age
		)
		_pending_pelvis_offset_y = -clampf(lowest, -0.015, 0.085) * weight

	_pending_jump_drive = drive
	_pending_jump_lean = 0.15 * _jump_load + 0.22 * _travel.y * drive


func compute_pelvis_offset_y(_skeleton: Skeleton3D) -> float:
	return _pending_pelvis_offset_y


func apply_pre_ik_torso(skeleton: Skeleton3D) -> void:
	if _glide_swing > 0.001:
		_rotate_joint(skeleton, _spine_01_bone, -deg_to_rad(12.0) * _glide_swing, 0.0)
	if swing_pump_active:
		var angle_phase := clampf(swing_pump_sample.x, -1.0, 1.0)
		var speed_phase := clampf(swing_pump_sample.y, -1.0, 1.0)
		_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(-8.0 * angle_phase + 2.5 * speed_phase), 0.0)
	elif aerial_flip_progress >= 0.0:
		var t := clampf(aerial_flip_progress, 0.0, 1.0)
		var extension := 1.0 - smoothstep(0.0, 0.14, t)
		var tuck := smoothstep(0.02, 0.16, t) * (1.0 - smoothstep(0.38, 0.78, t))
		var opening := smoothstep(0.30, 0.98, t)
		_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(-5.0 * extension + 15.0 * tuck - 2.0 * opening), 0.0)
	if _jump_pose_active:
		_rotate_joint(skeleton, _spine_01_bone, _pending_jump_lean, _travel.x * 0.20 * _pending_jump_drive)
	_rotate_joint(skeleton, _torso_bone, torso_lean.y, torso_lean.x)


func apply_post_ik_secondary(skeleton: Skeleton3D) -> void:
	if _glide_swing > 0.001:
		_rotate_joint(skeleton, _head_bone, -deg_to_rad(28.0) * _glide_swing, 0.0)
	if _jump_pose_active:
		_rotate_joint(skeleton, _head_bone, -0.55 * _pending_jump_lean, 0.0)
	_rotate_joint(skeleton, _head_bone, 0.0, -torso_lean.x * HEAD_BANK_COMPENSATION)
	_rotate_joint(skeleton, _scarf_bone, _angles.x, _angles.y)
	_rotate_joint(skeleton, _sprout_bone, _angles.z, _angles.w)


func _update_jump(
	state: ShCharacterSnapshot, velocity: Vector2, phase: float, delta: float
) -> void:
	if state.jump_anticipation > 0.0:
		_jump_load = state.jump_anticipation
		_launch_age = DRIVE_END_SECONDS
		# Contact starts at 0 and 0.5. In flight, load the approaching foot.
		var support := cos((phase - 0.125) * TAU)
		_launch_side = 1.0 if support >= 0.0 else -1.0
		# The running clip already compresses deeply in mid-stance.
		var step := fposmod(phase, 0.5)
		var compression := smoothstep(0.0, 0.10, step) * (1.0 - smoothstep(0.14, 0.24, step))
		var extension := smoothstep(0.17, 0.25, step) * (1.0 - smoothstep(0.27, 0.32, step))
		var flight := smoothstep(0.29, 0.35, step) * (1.0 - smoothstep(0.40, 0.44, step))
		_stride_bend = 0.39 - 0.29 * compression + 0.17 * extension - 0.18 * flight
	elif state.just_jumped:
		_launch_age = delta
		_launch_load = _jump_load
	elif state.grounded or state.vertical_speed <= 0.0:
		_jump_load = 0.0
		_launch_age = DRIVE_END_SECONDS
		return
	elif _launch_age < DRIVE_END_SECONDS:
		_launch_age += delta
	else:
		return
	if _launch_age < DRIVE_END_SECONDS:
		_jump_load = _launch_load * (1.0 - smoothstep(0.0, LOAD_RELEASE_SECONDS, _launch_age))
	_travel = (velocity / FULL_AIR_SPEED).limit_length()


func _sole_height(skeleton: Skeleton3D, foot: int) -> float:
	# Revision 21 heel and toe offsets along the flat part of the sole.
	var rest := skeleton.get_bone_global_rest(foot)
	var posed := skeleton.get_bone_global_pose(foot) * rest.affine_inverse()
	var heel := Vector3(rest.origin.x, 0.0, ChibiPosePreset.SOLE_HEEL_Z)
	var toe := Vector3(rest.origin.x, 0.0, ChibiPosePreset.SOLE_TOE_Z)
	return minf((posed * heel).y, (posed * toe).y)


func _fit_scarf_weights(scarf: MeshInstance3D, attachment_y: float) -> void:
	var chest_bind := -1
	var tail_bind := -1
	for bind in scarf.skin.get_bind_count():
		match scarf.skin.get_bind_name(bind):
			&"spine_02":
				chest_bind = bind
			&"scarf_b_01":
				tail_bind = bind
	if chest_bind < 0 or tail_bind < 0:
		return

	# Keep the imported geometry, embroidery, materials and LODs. Give the
	# weighted strip more swing as it moves away from the neckline.
	var mesh := scarf.mesh.duplicate() as ArrayMesh
	var packing_mesh := ArrayMesh.new()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var stride := 8 if mesh.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 4
		if joints.size() != vertices.size() * stride:
			continue
		for vertex in vertices.size():
			var drop := attachment_y - vertices[vertex].y
			var gain := smoothstep(SCARF_ANCHORED_LENGTH, SCARF_WEIGHTED_LENGTH, drop)
			if gain > 0.0:
				_transfer_scarf_weight(joints, weights, vertex * stride, stride, chest_bind, tail_bind, gain)
		arrays[Mesh.ARRAY_WEIGHTS] = weights
		packing_mesh.add_surface_from_arrays(
			mesh.surface_get_primitive_type(surface), arrays, [], {}, mesh.surface_get_format(surface)
		)
		var packed := RenderingServer.mesh_get_surface(packing_mesh.get_rid(), 0)
		if packed.has("skin_data"):
			mesh.surface_update_skin_region(surface, 0, packed.skin_data)
		packing_mesh.clear_surfaces()
	scarf.mesh = mesh


func _transfer_scarf_weight(
	joints: PackedInt32Array,
	weights: PackedFloat32Array,
	start: int,
	stride: int,
	chest_bind: int,
	tail_bind: int,
	gain: float
) -> void:
	var chest_slot := -1
	var tail_slot := -1
	for slot in range(start, start + stride):
		if joints[slot] == chest_bind:
			chest_slot = slot
		elif joints[slot] == tail_bind:
			tail_slot = slot
	if chest_slot < 0 or tail_slot < 0 or weights[tail_slot] <= 0.0:
		return
	var transferred := minf(weights[chest_slot], maxf(SCARF_HEM_WEIGHT - weights[tail_slot], 0.0)) * gain
	weights[chest_slot] -= transferred
	weights[tail_slot] += transferred


func _rotate_joint(skeleton: Skeleton3D, bone: int, pitch: float, roll: float) -> void:
	if bone < 0 or (is_zero_approx(pitch) and is_zero_approx(roll)):
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var offset := Quaternion.from_euler(Vector3(pitch, 0.0, roll))
	var local_offset := parent_rotation.inverse() * offset * parent_rotation
	skeleton.set_bone_pose_rotation(bone, (local_offset * skeleton.get_bone_pose_rotation(bone)).normalized())
