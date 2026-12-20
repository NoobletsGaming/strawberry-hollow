extends ShPoseActingAdapter
## Layers jump weight, turning response and accessory follow-through inside the single ShPoseModifier3D pass.

## Hip roll toward the planted hand at full reach during a ledge hang.
const HANG_REACH_HIP_DEGREES := 7.0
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
const ChibiTuftScript := preload("res://features/character/chibi_tuft.gd")
const ChibiActionGroundingScript := preload("res://features/character/chibi_action_grounding.gd")
const ChibiTraversalReachScript := preload("res://features/character/chibi_traversal_reach.gd")
const ChibiSlothMountScript := preload("res://features/character/chibi_sloth_mount.gd")
const ChibiStationHands := preload("res://features/character/chibi_station_hands.gd")
const ChibiPosePresetScript := preload("res://features/character/chibi_pose_preset.gd")

var _skeleton: Skeleton3D
var balance_presentation_active := false
var _base_palms: Array[Transform3D] = []
var _station_palms: Array[Transform3D] = []
var _action_grounding := ChibiActionGroundingScript.new()
var action_floor_normal := Vector3.ZERO
var action_floor_point := Vector3.ZERO
var action_slide_duration := 0.85
var action_roll_duration := 0.8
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
## Optional adaptive traversal acting state (vault_kong, vault_speed, mantle, ledge_hang, wall_run).
var traversal_kind: StringName = &""
var traversal_progress := 0.0
var traversal_hand_side := 1.0
var traversal_wall_side := 0.0
var traversal_shimmy_velocity := 0.0
var traversal_shimmy_phase := 0.0
## 0..1 while one hand is off the lip during a ledge hang: the hips lean toward
## the planted hand, opposite `traversal_hand_side` (the reaching hand).
var traversal_reach_weight := 0.0
## The presenter plays the authored LedgeHang clip, which already raises the
## arms; hang acting then leaves the arms to it and the hand IK.
var ledge_hang_clip_active := false
var _last_traversal_kind: StringName = &""
var _mantle_from_hang := false
var traversal_receiver: ShPoseReceiver
var traversal_rig: ShPoseRigProfile
var _ledge_hang_time := 0.0
var _wall_run_blend := 0.0
var sloth_mount: ChibiSlothMountScript
## Normalized time of a launched sloth exit, or -1 when inactive.
var sloth_dismount_progress := -1.0
# Scarf pitch and roll, then sprout pitch and roll, in skeleton axes.
var _angles := Vector4.ZERO
var _angular_velocity := Vector4.ZERO
## Owns emotion and attention separately from the face and movement springs.
var tuft_controller := ChibiTuftScript.new()


func set_expression(name: String) -> void:
	tuft_controller.follow_face_expression(name)


## Retained for existing portrait diagnostics using the legacy rig.
func get_tuft_acting_angle() -> Vector2:
	if tuft_controller.get_chain_size() == 7:
		return Vector2(0.0, deg_to_rad(tuft_controller.get_rolls_degrees()[0]))
	return tuft_controller.get_legacy_angle()


func action_is_active() -> bool:
	return _action_grounding.is_active()


func bind_skeleton(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_action_grounding.bind_skeleton(skeleton)
	tuft_controller.bind_skeleton(skeleton)
	_base_palms.clear()
	_station_palms.clear()
	if skeleton == null:
		return
	if traversal_rig != null:
		_base_palms = [traversal_rig.left_palm_offset, traversal_rig.right_palm_offset]
		_station_palms = [
			ChibiPosePresetScript.station_palm_offset(skeleton, &"hand_l"),
			ChibiPosePresetScript.station_palm_offset(skeleton, &"hand_r"),
		]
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
		_action_grounding.reset()
		_jump_load = 0.0
		_launch_age = DRIVE_END_SECONDS
		_angles = Vector4.ZERO
		_angular_velocity = Vector4.ZERO
		tuft_controller.reset()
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
		sloth_dismount_progress = -1.0
		traversal_kind = &""
		_last_traversal_kind = &""
		_mantle_from_hang = false
		traversal_progress = 0.0
		traversal_hand_side = 1.0
		traversal_wall_side = 0.0
		traversal_shimmy_velocity = 0.0
		traversal_shimmy_phase = 0.0
		traversal_reach_weight = 0.0
		_ledge_hang_time = 0.0
		_wall_run_blend = 0.0
		return

	if _skeleton == null or not is_instance_valid(_skeleton):
		return
	if traversal_kind != _last_traversal_kind:
		_mantle_from_hang = traversal_kind == &"mantle" and _last_traversal_kind == &"ledge_hang"
		_last_traversal_kind = traversal_kind
	_action_grounding.update(state, delta, action_floor_normal, action_floor_point,
		action_slide_duration, action_roll_duration)
	# Snapshot X is actor-right. The model's +X is left and +Z is forward.
	var wind := _skeleton.global_basis.inverse() * wind_velocity
	var visible_velocity := state.local_velocity.rotated(-visual_yaw_offset)
	_update_jump(state, visible_velocity, stride_phase, delta)
	var relative_air := Vector2(
		wind.x + visible_velocity.x,
		wind.z - visible_velocity.y
	) / FULL_AIR_SPEED
	var turn := clampf(visual_yaw_delta / maxf(delta, 0.00001), -8.0, 8.0)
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
	if traversal_kind == &"ledge_hang":
		_ledge_hang_time += delta
	else:
		_ledge_hang_time = 0.0
	var target_wall_blend := 1.0 if traversal_kind == &"wall_run" else 0.0
	var wall_rate := 16.0 if target_wall_blend > _wall_run_blend else 18.0
	_wall_run_blend = lerpf(_wall_run_blend, target_wall_blend, 1.0 - exp(-wall_rate * delta))
	var step := minf(delta, MAX_SPRING_STEP)
	var acceleration := (target - _angles) * SPRING_RATE * SPRING_RATE - _angular_velocity * SPRING_DAMPING
	_angular_velocity += acceleration * step
	_angles += _angular_velocity * step
	tuft_controller.update(delta)


func apply_pre_ik_acting(skeleton: Skeleton3D) -> void:
	_update_station_palms()
	_pending_pelvis_offset_y = 0.0
	_pending_jump_lean = 0.0
	_pending_jump_drive = 0.0
	if sloth_mount != null:
		sloth_mount.clear_pose()
	if sloth_mount != null and sloth_mount.is_active():
		_jump_pose_active = false
		sloth_mount.apply_pose(skeleton, _pelvis, traversal_receiver, _rotate_joint)
		return
	if sloth_dismount_progress >= 0.0:
		_jump_pose_active = false
		var t := clampf(sloth_dismount_progress, 0.0, 1.0)
		# Let the knees unhook in sequence, draw in briefly, then lengthen
		# into the takeoff pose as the authored clips blend.
		var tuck := smoothstep(0.08, 0.38, t) * (1.0 - smoothstep(0.45, 0.92, t))
		for side in [1.0, -1.0]:
			var suffix := "_l" if side > 0.0 else "_r"
			var release := smoothstep(0.0, 0.28, t) if side > 0.0 else smoothstep(0.08, 0.38, t)
			var hook := smoothstep(0.0, 0.12, t) * (1.0 - release)
			_rotate_joint(skeleton, skeleton.find_bone("thigh" + suffix), deg_to_rad(12.0 * hook - 22.0 * tuck), 0.0)
			_rotate_joint(skeleton, skeleton.find_bone("calf" + suffix), deg_to_rad(-18.0 * hook + 36.0 * tuck), 0.0)
			_rotate_joint(skeleton, skeleton.find_bone("foot" + suffix), deg_to_rad(10.0 * tuck), 0.0)
		return
	if _action_grounding.is_active():
		_jump_pose_active = false
		_pending_pelvis_offset_y = _action_grounding.apply_pose(skeleton, _rotate_joint_3)
		return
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
	if not traversal_kind.is_empty() and _pelvis >= 0:
		_jump_pose_active = false
		_apply_traversal_acting(skeleton)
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


func _update_station_palms() -> void:
	if traversal_rig == null or _base_palms.size() != 2 or _station_palms.size() != 2:
		return
	var slots := [ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND]
	for side in 2:
		var target := traversal_receiver.slot_effective_target(slots[side]) if traversal_receiver != null else null
		# Station grips and ledge-hang grips use the knuckle-built palm frame;
		# vaults and mantles keep the accepted base offsets.
		var knuckle_frame := target != null and (target.source == ShSupportTarget.Source.STATION \
			or (target.source == ShSupportTarget.Source.TRAVERSAL and _ledge_grip_active()))
		var palm := _station_palms[side] if knuckle_frame else _base_palms[side]
		if side == 0:
			traversal_rig.left_palm_offset = palm
		else:
			traversal_rig.right_palm_offset = palm


func compute_pelvis_offset_y(_skeleton: Skeleton3D) -> float:
	return _pending_pelvis_offset_y


func compute_pelvis_offset(skeleton: Skeleton3D, alignment: Vector3) -> Vector3:
	var base := super.compute_pelvis_offset(skeleton, alignment)
	if sloth_mount != null and sloth_mount.is_active():
		var mount_offset := sloth_mount.adjust_pelvis_offset(base)
		return ChibiTraversalReachScript.correct_pelvis(
			skeleton, traversal_receiver, traversal_rig, mount_offset, &"sloth", 0.0, false)
	if traversal_kind not in [&"vault_kong", &"vault_speed", &"mantle", &"ledge_hang"]:
		return base
	return ChibiTraversalReachScript.correct_pelvis(skeleton, traversal_receiver, traversal_rig, base, traversal_kind, traversal_progress, _mantle_from_hang)


func apply_pre_ik_torso(skeleton: Skeleton3D) -> void:
	if not traversal_kind.is_empty():
		return
	if sloth_mount != null and sloth_mount.is_active():
		sloth_mount.apply_torso(skeleton, _spine_01_bone, _rotate_joint)
	if sloth_dismount_progress >= 0.0:
		var t := clampf(sloth_dismount_progress, 0.0, 1.0)
		var tuck := smoothstep(0.06, 0.36, t) * (1.0 - smoothstep(0.42, 0.94, t))
		_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(10.0 * tuck), 0.0)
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
	ChibiStationHands.prepare(skeleton, traversal_receiver, traversal_rig, _ledge_grip_active())


## Ledge hands hold the lip while hanging and through the start of a climb.
func _ledge_grip_active() -> bool:
	return traversal_kind == &"ledge_hang" or (traversal_kind == &"mantle" and _mantle_from_hang)


func apply_post_ik_secondary(skeleton: Skeleton3D) -> void:
	ChibiStationHands.curl(skeleton, traversal_receiver, balance_presentation_active, _ledge_grip_active())
	if _glide_swing > 0.001:
		_rotate_joint(skeleton, _head_bone, -deg_to_rad(28.0) * _glide_swing, 0.0)
	if traversal_kind == &"ledge_hang":
		_rotate_joint(skeleton, _head_bone, -deg_to_rad(18.0), 0.0)
		_rotate_joint(skeleton, _scarf_bone, _angles.x, _angles.y)
		tuft_controller.apply_pose(skeleton, _angles.z, _angles.w)
		return
	elif traversal_kind == &"vault_kong":
		var look_up := smoothstep(0.05, 0.30, traversal_progress) * (1.0 - smoothstep(0.65, 0.95, traversal_progress))
		_rotate_joint(skeleton, _head_bone, -deg_to_rad(26.0) * look_up, 0.0)
	elif traversal_kind == &"wall_run":
		var side := 1.0 if traversal_wall_side >= 0.0 else -1.0
		_rotate_joint(skeleton, _head_bone, -deg_to_rad(8.0) * _wall_run_blend, deg_to_rad(20.0) * side * _wall_run_blend)
	if _jump_pose_active:
		_rotate_joint(skeleton, _head_bone, -0.55 * _pending_jump_lean, 0.0)
	_rotate_joint(skeleton, _head_bone, 0.0, -torso_lean.x * HEAD_BANK_COMPENSATION)
	_rotate_joint(skeleton, _scarf_bone, _angles.x, _angles.y)
	tuft_controller.apply_pose(skeleton, _angles.z, _angles.w)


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
	_rotate_joint_3(skeleton, bone, pitch, 0.0, roll)


func _rotate_joint_3(skeleton: Skeleton3D, bone: int, pitch: float, yaw: float, roll: float) -> void:
	if bone < 0 or (is_zero_approx(pitch) and is_zero_approx(yaw) and is_zero_approx(roll)):
		return
	var parent := skeleton.get_bone_parent(bone)
	var parent_rotation := skeleton.get_bone_global_pose(parent).basis.orthonormalized().get_rotation_quaternion()
	var offset := Quaternion.from_euler(Vector3(pitch, yaw, roll))
	var local_offset := parent_rotation.inverse() * offset * parent_rotation
	skeleton.set_bone_pose_rotation(bone, (local_offset * skeleton.get_bone_pose_rotation(bone)).normalized())


func _apply_traversal_acting(skeleton: Skeleton3D) -> void:
	var t := clampf(traversal_progress, 0.0, 1.0)
	match traversal_kind:
		&"vault_kong":
			# Phase 1 (0..0.32): dive forward toward the bar, hands reach out, legs trail back.
			# Phase 2 (0.32..0.72): donkey-kick tuck & kick-through between both locked arms.
			# Phase 3 (0.72..1.0): extend into a clean running landing.
			var dive := smoothstep(0.0, 0.24, t) * (1.0 - smoothstep(0.32, 0.56, t))
			var tuck := smoothstep(0.24, 0.44, t) * (1.0 - smoothstep(0.64, 0.88, t))
			var kick := smoothstep(0.46, 0.68, t) * (1.0 - smoothstep(0.76, 1.0, t))
			var reach := smoothstep(0.0, 0.20, t) * (1.0 - smoothstep(0.62, 0.85, t))
			var early_tuck := smoothstep(0.08, 0.22, t) * (1.0 - smoothstep(0.30, 0.48, t))
			_rotate_joint(skeleton, _pelvis, deg_to_rad(46.0 * dive + 30.0 * tuck + 10.0 * kick), 0.0)
			_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(18.0 * dive + 12.0 * tuck), 0.0)
			_rotate_joint(skeleton, _torso_bone, deg_to_rad(16.0 * dive + 10.0 * tuck), 0.0)
			_pending_pelvis_offset_y = 0.14 * tuck + 0.06 * kick
			for side in [1.0, -1.0]:
				var suffix := "_l" if side > 0.0 else "_r"
				var thigh := skeleton.find_bone("thigh" + suffix)
				var calf := skeleton.find_bone("calf" + suffix)
				var upper_arm := skeleton.find_bone("upperarm" + suffix)
				var lower_arm := skeleton.find_bone("lowerarm" + suffix)
				if thigh >= 0:
					_rotate_joint(skeleton, thigh, deg_to_rad(36.0 * dive - 110.0 * tuck - 44.0 * kick - 24.0 * early_tuck), 0.0)
				if calf >= 0:
					_rotate_joint(skeleton, calf, deg_to_rad(22.0 * dive + 122.0 * tuck + 16.0 * kick + 30.0 * early_tuck), 0.0)
				if upper_arm >= 0:
					_rotate_joint(skeleton, upper_arm, deg_to_rad(-76.0 * reach), deg_to_rad(12.0 * reach * side))
				if lower_arm >= 0:
					_rotate_joint(skeleton, lower_arm, deg_to_rad(-18.0 * reach), 0.0)
		&"vault_speed":
			# 1-hand speed vault: plant 1 hand, roll & twist hips, swing both legs sideways over bar.
			var side := 1.0 if traversal_hand_side >= 0.0 else -1.0
			var plant := smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.66, 0.92, t))
			var swing := smoothstep(0.18, 0.46, t) * (1.0 - smoothstep(0.68, 0.96, t))
			var leg_tuck := smoothstep(0.08, 0.27, t) * (1.0 - smoothstep(0.42, 0.65, t))
			_rotate_joint_3(
				skeleton,
				_pelvis,
				deg_to_rad(22.0 * plant),
				deg_to_rad(-38.0 * swing * side),
				deg_to_rad(40.0 * swing * side)
			)
			_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(14.0 * plant), deg_to_rad(14.0 * plant * side))
			_pending_pelvis_offset_y = 0.11 * swing
			for leg_side in [1.0, -1.0]:
				var suffix := "_l" if leg_side > 0.0 else "_r"
				var thigh := skeleton.find_bone("thigh" + suffix)
				var calf := skeleton.find_bone("calf" + suffix)
				var foot := skeleton.find_bone("foot" + suffix)
				var lead := 1.15 if (leg_side * side < 0.0) else 0.85
				if thigh >= 0:
					_rotate_joint(
						skeleton,
						thigh,
						deg_to_rad((-72.0 * swing + 28.0 * leg_tuck) * lead),
						deg_to_rad(-46.0 * swing * side)
					)
				if calf >= 0:
					_rotate_joint(skeleton, calf, deg_to_rad(65.0 * swing + 60.0 * leg_tuck), 0.0)
				if foot >= 0:
					_rotate_joint(skeleton, foot, deg_to_rad(-32.0 * leg_tuck), 0.0)
			# Flare the free arm out for balance while the planted arm reaches toward the bar.
			var free_suffix := "_l" if side > 0.0 else "_r"
			var plant_suffix := "_r" if side > 0.0 else "_l"
			var free_arm := skeleton.find_bone("upperarm" + free_suffix)
			var plant_arm := skeleton.find_bone("upperarm" + plant_suffix)
			if free_arm >= 0:
				_rotate_joint(skeleton, free_arm, deg_to_rad(-28.0 * plant), deg_to_rad(64.0 * plant * side))
			if plant_arm >= 0:
				_rotate_joint(skeleton, plant_arm, deg_to_rad(-62.0 * plant), deg_to_rad(-16.0 * plant * side))
		&"mantle":
			# Carry the hanging pose into the pull-up without a one-frame jump.
			var hang_weight := 1.0 - smoothstep(0.0, 0.18, t) if _mantle_from_hang else 0.0
			if hang_weight > 0.0:
				_apply_ledge_hang_acting(skeleton, hang_weight)
			# Two-hand pull-up onto the top surface, finishing upright standing on top.
			var pull := smoothstep(0.0, 0.25, t) * (1.0 - smoothstep(0.55, 0.85, t))
			var press := smoothstep(0.38, 0.68, t) * (1.0 - smoothstep(0.78, 1.0, t))
			var pull_pitch := 12.0 if _mantle_from_hang else 30.0
			var spine_pitch := 8.0 if _mantle_from_hang else 22.0
			if _mantle_from_hang:
				var over_lip := smoothstep(0.18, 0.30, t)
				pull_pitch += 12.0 * over_lip
				spine_pitch += 8.0 * over_lip
			_rotate_joint(skeleton, _pelvis, deg_to_rad(pull_pitch * pull + 14.0 * press), 0.0)
			_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(spine_pitch * pull + 10.0 * press), 0.0)
			_pending_pelvis_offset_y = 0.05 * press
			for leg_side in [1.0, -1.0]:
				var suffix := "_l" if leg_side > 0.0 else "_r"
				var thigh := skeleton.find_bone("thigh" + suffix)
				var calf := skeleton.find_bone("calf" + suffix)
				var foot := skeleton.find_bone("foot" + suffix)
				var upper_arm := skeleton.find_bone("upperarm" + suffix)
				var knee_drive := 1.0 if leg_side > 0.0 else 0.72
				if thigh >= 0:
					var thigh_pull := -52.0 if _mantle_from_hang else -88.0
					_rotate_joint(skeleton, thigh, deg_to_rad(thigh_pull * pull * knee_drive - 22.0 * press), 0.0)
				if calf >= 0:
					_rotate_joint(skeleton, calf, deg_to_rad(108.0 * pull * knee_drive + 24.0 * press), 0.0)
				if foot >= 0 and _mantle_from_hang:
					_rotate_joint(skeleton, foot, deg_to_rad(-25.0 * pull), 0.0)
				if upper_arm >= 0:
					_rotate_joint(skeleton, upper_arm, deg_to_rad(-88.0 * pull - 36.0 * press), 0.0)
		&"ledge_hang":
			_apply_ledge_hang_acting(skeleton, 1.0)
		&"wall_run":
			# Bank pelvis strongly away from the wall (~46 deg) so both legs angle directly
			# onto the vertical wall surface, adduct the outer leg onto the same wall track
			# so neither foot swings in open air, and counter-roll upper torso/head upright.
			var side := 1.0 if traversal_wall_side >= 0.0 else -1.0
			var w := clampf(_wall_run_blend, 0.0, 1.0)
			_rotate_joint(skeleton, _pelvis, deg_to_rad(14.0) * w, deg_to_rad(-46.0) * side * w)
			_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(6.0) * w, deg_to_rad(10.0) * side * w)
			_rotate_joint(skeleton, _torso_bone, deg_to_rad(4.0) * w, deg_to_rad(12.0) * side * w)
			var wall_suffix := "_r" if side > 0.0 else "_l"
			var outer_suffix := "_l" if side > 0.0 else "_r"
			var wall_thigh := skeleton.find_bone("thigh" + wall_suffix)
			var outer_thigh := skeleton.find_bone("thigh" + outer_suffix)
			var wall_foot := skeleton.find_bone("foot" + wall_suffix)
			var outer_foot := skeleton.find_bone("foot" + outer_suffix)
			if outer_thigh >= 0:
				_rotate_joint(skeleton, outer_thigh, deg_to_rad(-10.0) * w, deg_to_rad(-16.0) * side * w)
			if wall_thigh >= 0:
				_rotate_joint(skeleton, wall_thigh, deg_to_rad(-6.0) * w, deg_to_rad(6.0) * side * w)
			if outer_foot >= 0:
				_rotate_joint(skeleton, outer_foot, deg_to_rad(6.0) * w, deg_to_rad(10.0) * side * w)
			if wall_foot >= 0:
				_rotate_joint(skeleton, wall_foot, deg_to_rad(4.0) * w, deg_to_rad(-6.0) * side * w)
			var wall_arm := skeleton.find_bone("upperarm" + wall_suffix)
			var outer_arm := skeleton.find_bone("upperarm" + outer_suffix)
			if wall_arm >= 0:
				_rotate_joint(skeleton, wall_arm, deg_to_rad(-16.0) * w, deg_to_rad(-18.0) * side * w)
			if outer_arm >= 0:
				_rotate_joint(skeleton, outer_arm, deg_to_rad(-8.0) * w, deg_to_rad(22.0) * side * w)


func _apply_ledge_hang_acting(skeleton: Skeleton3D, weight: float) -> void:
	# Two-hand ledge hang over calm Locomotion idle: shoulders lifted and arms
	# extended high overhead to grip the ledge lip, legs braced against the wall,
	# plus rhythmic hip/knee sway when shimmying side-to-side.
	var shimmy_mag := clampf(absf(traversal_shimmy_velocity), 0.0, 1.0)
	var shimmy_wave := sin(traversal_shimmy_phase * TAU) * shimmy_mag
	var sway := sin(_ledge_hang_time * 1.9) * deg_to_rad(1.4) * (1.0 - shimmy_mag) \
		+ deg_to_rad(6.0) * shimmy_wave
	# Hang off the planted hand while the other reaches for a new grip.
	var reach_side := 1.0 if traversal_hand_side >= 0.0 else -1.0
	sway += deg_to_rad(HANG_REACH_HIP_DEGREES) * clampf(traversal_reach_weight, 0.0, 1.0) * reach_side
	_rotate_joint(skeleton, _pelvis, deg_to_rad(-7.0) * weight, sway * weight)
	_rotate_joint(skeleton, _spine_01_bone, deg_to_rad(-9.0) * weight, sway * 0.4 * weight)
	_rotate_joint(skeleton, _torso_bone, deg_to_rad(-8.0) * weight, -sway * 0.25 * weight)
	for side in [1.0, -1.0]:
		var suffix := "_l" if side > 0.0 else "_r"
		var clavicle := skeleton.find_bone("clavicle" + suffix)
		var upper_arm := skeleton.find_bone("upperarm" + suffix)
		var lower_arm := skeleton.find_bone("lowerarm" + suffix)
		var thigh := skeleton.find_bone("thigh" + suffix)
		var calf := skeleton.find_bone("calf" + suffix)
		var foot := skeleton.find_bone("foot" + suffix)
		if not ledge_hang_clip_active:
			if clavicle >= 0:
				_rotate_joint(skeleton, clavicle, deg_to_rad(-22.0) * weight, deg_to_rad(-18.0 * side) * weight)
			if upper_arm >= 0:
				_rotate_joint(skeleton, upper_arm, deg_to_rad(-164.0) * weight, deg_to_rad(10.0 * side) * weight)
			if lower_arm >= 0:
				_rotate_joint(skeleton, lower_arm, deg_to_rad(-6.0) * weight, 0.0)
		var knee_lift: float = (1.0 if side > 0.0 else 0.42) + 0.30 * shimmy_wave * float(side)
		# Over the authored hang clip the legs dangle with a soft knee and the toes
		# toward the wall; the older idle-based hang tucks them up instead.
		var thigh_deg := 4.0
		var calf_deg := 84.0
		var foot_deg := -20.0
		if ledge_hang_clip_active:
			# The clip kicks one leg up; start both legs from their standing rest.
			for leg_bone in [thigh, calf, foot]:
				if leg_bone >= 0:
					var rest_rotation := skeleton.get_bone_rest(leg_bone).basis.get_rotation_quaternion()
					var clip_rotation := skeleton.get_bone_pose_rotation(leg_bone)
					skeleton.set_bone_pose_rotation(leg_bone, clip_rotation.slerp(rest_rotation, weight))
			knee_lift = (1.0 if side > 0.0 else 0.75) + 0.45 * shimmy_wave * float(side)
			thigh_deg = 8.0
			calf_deg = 22.0
			foot_deg = -8.0
		if thigh >= 0:
			_rotate_joint(skeleton, thigh, deg_to_rad(thigh_deg * knee_lift) * weight, sway * 0.4 * weight)
		if calf >= 0:
			_rotate_joint(skeleton, calf, deg_to_rad(calf_deg * knee_lift) * weight, 0.0)
		if foot >= 0:
			_rotate_joint(skeleton, foot, deg_to_rad(foot_deg * knee_lift) * weight, 0.0)
