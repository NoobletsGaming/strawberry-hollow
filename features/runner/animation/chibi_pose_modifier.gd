class_name ChibiPoseModifier
extends SkeletonModifier3D

const ParkourTraversalSnapshot := preload("res://features/runner/movement/parkour_contact_snapshot.gd")

const GROUND_PELVIS_COMPRESSION_MAX := 0.025
const GROUND_LEG_PROTRACTION_MAX := 0.018
const SCARF_LANDING_CONTACT_START_WEIGHT := 0.40
const SCARF_LANDING_CONTACT_FULL_WEIGHT := 0.92
const SCARF_LANDING_CONTACT_RAMP := 0.05
const SCARF_LANDING_TOE_OFF_START := 0.80
const BALANCE_PELVIS_COMPRESSION_MAX := 0.090
const GROUND_TARGET_AHEAD_MIN := 0.120
const GROUND_TARGET_AHEAD_MAX := 0.130
const LEDGE_OUTER_BEVEL_MIN_UP := 0.18
const LEDGE_BEVEL_SURFACE_ALLOWANCE := 0.020
const LEDGE_MAX_INWARD_ROOT_SHIFT := 0.055
const LEDGE_MAX_TOTAL_ROOT_SHIFT := 0.055
const LEDGE_MAX_SHOULDER_PROTRACTION := 0.050
const LEDGE_CURVED_HAND_ARC := 0.075
const LEDGE_CURVE_PROBE_DISTANCE := 0.12
const LEDGE_CURVE_MIN_NORMAL_TURN := 4.0
const LEDGE_CURVE_MAX_NORMAL_TURN := 24.0
const LEDGE_GAZE_PITCH := 0.4537856055 # 26 degrees up or down
const LEDGE_GAZE_SIDE_TURN := 1.1344640138 # 65 degrees toward Chibi's right shoulder
const LEDGE_GAZE_BLEND_RATE := 10.0
const WALL_CLIMB_BODY_INSET := 0.16
# Preserve the original hand-and-foot grip plane while clearing the cable with her head.
const SLOTH_HEAD_CLEARANCE := 0.017
const WALL_CLIMB_POSE_BLEND_RATE := 16.0
const TRAVERSAL_ONE_HAND_CATCH_IN_RATE := 24.0
const TRAVERSAL_ONE_HAND_CATCH_RELEASE_RATE := 7.0
const TRAVERSAL_ONE_HAND_CATCH_TWO_HAND_RATE := 24.0
const SWIM_POSE_BLEND_RATE := 15.0
const SWIM_SCULL_RATE := 1.8
const TOWER_HANGING_IDLE_RESET_BLEND := 0.04
const WIND_POSE_BLEND_RATE := 9.0
const WIND_RECOIL_BLEND_RATE := 12.0
const WIND_SUPPORT_WEIGHT_THRESHOLD := 0.55
const CARRY_CLAVICLE_RAISE_DEGREES := 14.0
const CARRY_CLAVICLE_LIFT := 0.02
const CARRY_MAX_CHAIN_EXTENSION := 0.03
const CARRY_HAND_SIDE_OFFSET := 0.105
const CARRY_HAND_BELOW_PROP_BOTTOM := 0.035
const CARRY_HAND_BACK_OFFSET := 0.05
const ROPE_SWING_MAX_PUMP_TUCK_DEG := 26.0
const BACKFLIP_HIP_TUCK_DEG := 34.0
const BACKFLIP_KNEE_TUCK_DEG := 70.0
const BACKFLIP_ARM_TUCK_DEG := 34.0
const BACKFLIP_ELBOW_TUCK_DEG := 54.0
const ROPE_SWING_RELEASE_BLEND_DURATION := 0.085
const ROPE_SWING_LANDING_BOUNCE_DURATION := 0.38
const ROPE_SWING_LANDING_FOOT_PLANT_DURATION := 0.16
const ADAPTIVE_FACING_TURN_ENTRY_DEG := 55.0
const ADAPTIVE_FACING_TURN_SETTLE_DEG := 15.0
const ADAPTIVE_TURN_STEP_DURATION := 0.38
const ADAPTIVE_IDLE_FOOT_SPEED := 0.12
const ADAPTIVE_IDLE_SUPPORT_PELVIS_REACH_MAX := 0.12
const ADAPTIVE_IDLE_SUPPORT_PELVIS_BLEND_RATE := 18.0
const ADAPTIVE_IDLE_RECENTER_DISTANCE := 0.17
const ADAPTIVE_IDLE_RECENTER_GAIT_WEIGHT := 0.12
const ADAPTIVE_IDLE_MIN_LATERAL_WIDTH := 0.10
const ADAPTIVE_IDLE_REPOSITION_HALF_WIDTH := 0.095
const ADAPTIVE_IDLE_REPOSITION_FORWARD := 0.037
const ADAPTIVE_IDLE_REPOSITION_BLEND_DURATION := 0.12
const ADAPTIVE_TAP_SUPPORT_MAX_DISTANCE := 0.28
const ADAPTIVE_TAP_SUPPORT_MAX_DURATION := 0.36
const ADAPTIVE_TAP_SUPPORT_MAX_SPEED := 3.2
const ADAPTIVE_TAP_STEP_HISTORY_DURATION := 0.72
const ADAPTIVE_BRAKE_PREP_MIN_SPEED := 0.65
const ADAPTIVE_BRAKE_PREP_MAX_SPEED := 3.2
const ADAPTIVE_BRAKE_ACCEL_START := 1.5
const ADAPTIVE_BRAKE_ACCEL_FULL := 6.0
const ADAPTIVE_BRAKE_PLANT_RAMP := 0.040
const ADAPTIVE_BRAKE_PLANT_MAX_AGE := 0.28
const ADAPTIVE_BRAKE_LEAD_AHEAD_MIN := 0.055
const ADAPTIVE_BRAKE_LEAD_AHEAD_MAX := 0.18
const ADAPTIVE_BRAKE_PELVIS_REACH_MAX := 0.08
const ADAPTIVE_BRAKE_PELVIS_REACH_BLEND_RATE := 32.0
const ADAPTIVE_STOP_RESUME_SPEED := 0.28
const ADAPTIVE_STOP_SETTLE_RAMP := 0.045
const ADAPTIVE_STOP_SETTLE_DURATION := 0.18
const ADAPTIVE_FACING_BLEND_RATE := 12.0
const ADAPTIVE_DUCK_PELVIS_DROP := 0.18
const ADAPTIVE_DUCK_SPINE_PITCH_DEG := 26.0
const ADAPTIVE_DUCK_KNEE_BEND_DEG := 24.0
const ADAPTIVE_CROUCH_HEAD_TUCK := 0.018
const ADAPTIVE_DUCK_SWING_REACH_BACK_MAX := 0.12
const ADAPTIVE_DUCK_SWING_REACH_FORWARD_MAX := 0.10
const ADAPTIVE_DUCK_SWING_CLEARANCE_MIN := 0.010
const ADAPTIVE_DUCK_SWING_CLEARANCE_MAX := 0.05
const ADAPTIVE_DUCK_SWING_GROUND_RAY_DEPTH := 0.45
const ADAPTIVE_DUCK_SWING_MAX_KNEE_FLEXION_DEG := 75.0
const ADAPTIVE_DUCK_SWING_KNEE_OUTWARD_MAX := 0.045
const ADAPTIVE_DUCK_SWING_ANKLE_TILT_MAX_DEG := 20.0
const MANTLE_HAND_RELEASE_START := 0.50
const MANTLE_HAND_RELEASE_END := 0.83
const WALL_HAND_PROTRACTION := 0.06
const WALL_SHOE_PROTRACTION := 0.02

## Post-AnimationTree SkeletonModifier3D porting:
## 1. ChibiLedgeAnimInstance.cpp: per-hand 2-stage FindGrip raycast, LedgeShimmy alternating lift arc,
##    3-pass iterative BodyShift, 2-bone arm IK + palm RestBasis alignment, Mantle fade-out.
## 2. ChibiLedgeAnimInstance.cpp: AddDiveArc pelvis-pivoted pitch on Slide entry.

class GripFrame:
	var support: Node3D = null
	var local_point: Vector3 = Vector3.ZERO
	var local_inward: Vector3 = Vector3.FORWARD
	var local_normal: Vector3 = Vector3.UP

	func is_valid() -> bool:
		return is_instance_valid(support)

	func world_transform(interpolated: bool = false) -> Transform3D:
		var t := support.get_global_transform_interpolated() if interpolated else support.global_transform
		var forward := (t.basis * local_inward).normalized()
		var normal := (t.basis * local_normal).normalized()
		return Transform3D(TwoBoneIK.basis_from_forward_up(forward, normal), t * local_point)

	func copy_from(other: GripFrame) -> void:
		support = other.support
		local_point = other.local_point
		local_inward = other.local_inward
		local_normal = other.local_normal

	func clear() -> void:
		support = null


class ArmIKState:
	var bones: PackedInt32Array = PackedInt32Array([-1, -1, -1])
	var rest_basis: Basis = Basis.IDENTITY
	var grip: GripFrame = GripFrame.new()
	var from_grip: GripFrame = GripFrame.new()
	var target_grip: GripFrame = GripFrame.new()
	var shimmy_path: Array[GripFrame] = []
	var shimmy_reaching: bool = false
	var shimmy_curved: bool = false
	var rounded_grip_initialized: bool = false
	var active_frame_world: Transform3D = Transform3D.IDENTITY
	var wrist_world: Vector3 = Vector3.ZERO
	var hand_basis_world: Basis = Basis.IDENTITY
	var active: bool = false


class GroundFootContact:
	var support: Node3D = null
	var support_rid := RID()
	var normal_in_support := Vector3.UP
	var local_sole: Vector3 = Vector3.ZERO
	var local_ankle_to_sole: Vector3 = Vector3.ZERO
	var local_foot_basis: Basis = Basis.IDENTITY
	var world_sole: Vector3 = Vector3.ZERO
	var world_ankle_to_sole: Vector3 = Vector3.ZERO
	var world_foot_basis: Basis = Basis.IDENTITY
	var anchored: bool = false
	var planted: bool = false
	var step_emitted: bool = false
	var gait_contact_active: bool = false
	var stance_was_active: bool = false
	var landing_promotion: bool = false
	var landing_promotion_elapsed: float = 0.0
	var adaptive_brake_contact: bool = false
	var adaptive_brake_elapsed: float = 0.0
	var adaptive_brake_reach_validated: bool = false
	var blocked_until_swing: bool = false
	var weight: float = 0.0
	var releasing: bool = false
	var release_start_weight: float = 0.0
	var release_elapsed: float = 0.0

	func sole_world() -> Vector3:
		if is_instance_valid(support):
			return support.get_global_transform_interpolated() * local_sole
		return world_sole

	func normal_world() -> Vector3:
		if is_instance_valid(support):
			return (support.get_global_transform_interpolated().basis * normal_in_support).normalized()
		return normal_in_support

	func ankle_to_sole_world() -> Vector3:
		if is_instance_valid(support):
			return support.get_global_transform_interpolated().basis * local_ankle_to_sole
		return world_ankle_to_sole

	func foot_basis_world() -> Basis:
		if is_instance_valid(support):
			return (support.get_global_transform_interpolated().basis * local_foot_basis).orthonormalized()
		return world_foot_basis

	func clear() -> void:
		support = null
		support_rid = RID()
		normal_in_support = Vector3.UP
		local_sole = Vector3.ZERO
		local_ankle_to_sole = Vector3.ZERO
		local_foot_basis = Basis.IDENTITY
		world_sole = Vector3.ZERO
		world_ankle_to_sole = Vector3.ZERO
		world_foot_basis = Basis.IDENTITY
		anchored = false
		planted = false
		step_emitted = false
		gait_contact_active = false
		stance_was_active = false
		landing_promotion = false
		landing_promotion_elapsed = 0.0
		adaptive_brake_contact = false
		adaptive_brake_elapsed = 0.0
		adaptive_brake_reach_validated = false
		blocked_until_swing = false
		weight = 0.0
		releasing = false
		release_start_weight = 0.0
		release_elapsed = 0.0


@export var ledge_collision_mask: int = 1 # World layer

# State fed from ParkourController each physics frame
var parkour_state: String = "Locomotion"
var runner_body: ParkourController = null
var dive_gear: ChibiDiveGear
var scarf_glider: ChibiScarfGlider
var scarf_preview_model: Node3D
var scarf_preview_gliding := false
var _scarf_pose_blend := 0.0
var _scarf_pose_open := 0.0
var _scarf_body_weight := 0.0
var _scarf_motion_phase := 0.0
var wade_weight_target := 0.0
var wade_surface_y := 0.0
var ledge_edge_world: Vector3 = Vector3.ZERO
var ledge_wall_normal_world: Vector3 = Vector3.FORWARD
var mantle_alpha: float = 0.0
var vault_alpha: float = 0.0
var shimmy_start_edge: Vector3 = Vector3.ZERO
var shimmy_end_edge: Vector3 = Vector3.ZERO
var shimmy_phase: float = 0.0
var shimmy_path_samples: Array[Dictionary] = []
var ledge_curve_weight: float = 0.0
var rounded_ledge_pose_weight: float = 0.0
var _ledge_gaze_direction_requested: float = 0.0
var _ledge_gaze_direction_blend: float = 0.0

# Slide dive arc state
var slide_dive_phase: float = 1.0
var slide_dive_active: bool = false

# General wall climbing pose input. These targets are copied from the movement controller so
# it can reuse its scratch arrays. Limb order is L hand, R hand, L foot, R foot.
var _wall_pose_requested: bool = false
var _wall_pose_blend: float = 0.0
var _wall_frame_target: Basis = Basis.IDENTITY
var _wall_frame_previous: Basis = Basis.IDENTITY
var _wall_frame: Basis = Basis.IDENTITY
var _wall_targets_target: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _wall_targets_previous: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _wall_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _wall_contact_bases_target: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY]
var _wall_contact_bases_previous: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY]
var _wall_contact_bases: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY, Basis.IDENTITY]
var _wall_weights_target: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wall_weights_previous: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wall_weights: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _wall_locked_supports: Array[Node3D] = [null, null, null, null]
var _wall_locked_frames: Array[Transform3D] = [
	Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY, Transform3D.IDENTITY,
]
var _wall_limb_locked: Array[bool] = [false, false, false, false]
var _wall_lean_target: float = 0.0
var _wall_lean_previous: float = 0.0
var _wall_lean: float = 0.0
var _wall_look_target: Vector3 = Vector3.ZERO
var _wall_look_previous: Vector3 = Vector3.ZERO
var _wall_look: Vector3 = Vector3.ZERO
var _wall_body_weight_target: float = 0.0
var _wall_body_weight_previous: float = 0.0
var _wall_body_weight: float = 0.0
var _wall_pose_samples_valid: bool = false
var _wall_leg_motion_target: Vector4 = Vector4.ZERO # push, tuck, settle, step
var _wall_leg_motion_previous: Vector4 = Vector4.ZERO
var _wall_leg_motion: Vector4 = Vector4.ZERO
var _wall_leg_lead_hand_target: float = 0.0
var _wall_leg_lead_hand_previous: float = 0.0
var _wall_leg_lead_hand: float = 0.0
var _wall_pelvis_shift_target := Vector3.ZERO
var _wall_pelvis_shift_previous := Vector3.ZERO
var _wall_pelvis_shift := Vector3.ZERO
var _wall_lateral_step_target := Vector4.ZERO # progress, direction, support hand, support foot
var _wall_lateral_step_previous := Vector4.ZERO
var _wall_lateral_step := Vector4.ZERO
var _wall_lateral_step_weight_target := 0.0
var _wall_lateral_step_weight_previous := 0.0
var _wall_lateral_step_weight := 0.0
var _wall_leg_motion_enabled: bool = false
var _traversal_snapshot_target := ParkourTraversalSnapshot.new()
var _traversal_snapshot_previous := ParkourTraversalSnapshot.new()
var _traversal_snapshot_sample := ParkourTraversalSnapshot.new()
var _traversal_snapshot_samples_valid := false
var _traversal_pose_blend := 0.0
var _traversal_lead_hand_side := -1
var _traversal_lead_start_world := Vector3.ZERO
var _traversal_lead_start_valid := false
var _traversal_catch_settle_weight := 0.0
var _traversal_one_hand_catch_weight := 0.0
var _traversal_one_hand_catch_side := -1
var _tower_hanging_idle_requested: bool = false
var _tower_hanging_idle_blend: float = 0.0
var _tower_hanging_idle_elapsed: float = 0.0
var _tower_hanging_idle_peek_side: float = 1.0

var _arms: Array[ArmIKState] = []
var _leg_bones: Array[PackedInt32Array] = []
var _foot_contact_rest_basis: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _balance_shoe_rest_basis: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _ball_bones: PackedInt32Array = PackedInt32Array([-1, -1])
var _ground_feet: Array[GroundFootContact] = []
var _ground_actual_sole_world: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _ground_actual_valid: Array[bool] = [false, false]
var _wind_support_side := -1
var _scarf_landing_support_side := -1
var _rope_swing_release_local_poses: Array[Transform3D] = []
var _rope_swing_release_pose_valid := false
var _rope_swing_release_blend_active := false
var _rope_swing_release_blend_elapsed := 0.0
var _rope_swing_landing_bounce_active := false
var _rope_swing_landing_bounce_elapsed := 0.0
var _rope_swing_landing_support_side := -1
var _root_bone: int = -1
var _pelvis_bone: int = -1
var _spine_bone: int = -1
var _clavicle_bones := PackedInt32Array([-1, -1])
var _neck_bone: int = -1
var _head_bone: int = -1
var _wall_neck_bind_offset := Basis.IDENTITY
var _wall_head_bind_offset := Basis.IDENTITY
var _bones_ready: bool = false

var _ledge_weight: float = 0.0
var _was_holding: bool = false
var _prev_shimmy_phase: float = -1.0
var _last_delta: float = 1.0 / 60.0
var _balance_weight := 0.0
var _wade_weight := 0.0
var _wade_move := 0.0
var _wade_idle_phase := 0.0
var _wade_wrists: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _swim_pose_weight := 0.0
var _swim_turn_target := 0.0
var _swim_dive_target := 0.0
var _swim_rise_target := 0.0
var _swim_glide_target := 0.0
var _swim_turn := 0.0
var _swim_dive := 0.0
var _swim_rise := 0.0
var _swim_glide := 0.0
var _swim_scull_phase := 0.0
var wind_pose_brace_blend := 0.0
var wind_pose_recoil_blend := 0.0
var _wind_pose_phase := 0.0
var _wind_pose_direction := Vector3.ZERO
var _last_wind_reset_serial := -1
var _adaptive_ground_weight := 0.0
var _adaptive_facing_offset := 0.0
var _adaptive_duck_weight := 0.0
var _adaptive_idle_pelvis_reach := 0.0
var _adaptive_modifier_delta := 0.0
var _adaptive_support_velocity := Vector3.ZERO
var _adaptive_support_acceleration := Vector3.ZERO
var _adaptive_previous_support_velocity := Vector3.ZERO
var _adaptive_previous_support_velocity_valid := false
var _adaptive_tap_support_side := -1
var _adaptive_tap_support_elapsed := 0.0
var _adaptive_tap_support_distance := 0.0
var _adaptive_tap_other_swing_seen := false
var _adaptive_tap_recenter_allowed := false
var _adaptive_tap_previous_support_side := -1
var _adaptive_tap_previous_direction := Vector3.ZERO
var _adaptive_tap_history_elapsed := 0.0
var _adaptive_tap_swing_release_side := -1
var _adaptive_was_idle_support := false
var _adaptive_idle_reposition_pending: Array[bool] = [false, false]
var _adaptive_idle_reposition_target_valid: Array[bool] = [false, false]
var _adaptive_idle_reposition_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _adaptive_idle_reposition_arrival: Array[bool] = [false, false]
var _adaptive_idle_reposition_elapsed: Array[float] = [0.0, 0.0]
var _adaptive_braking_magnitude := 0.0
var _adaptive_brake_pose_weight := 0.0
var _adaptive_brake_lean_weight := 0.0
var _adaptive_brake_lean_right := Vector3.ZERO
var _adaptive_stop_settle_weight := 0.0
var _adaptive_stop_settle_elapsed := 0.0
var _adaptive_braking_seen := false
var _adaptive_brake_support_side := -1
var _adaptive_brake_pelvis_reach := 0.0
var _adaptive_crouch_support_offset := Vector3.ZERO
var _adaptive_turn_step_remaining := 0.0
var _adaptive_turn_step_cooldown := 0.0
var _adaptive_turn_step_pivot_side := -1
var _adaptive_duck_ankle_targets: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _adaptive_duck_sole_targets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _adaptive_duck_targets_valid := false


func _ready() -> void:
	_arms = [ArmIKState.new(), ArmIKState.new()]
	_ground_feet = [GroundFootContact.new(), GroundFootContact.new()]
	_init_bones()


## Smoothly presents a gaze while the runner holds a ledge or grip:
## -1 looks down past the right shoulder, +1 looks up, and 0 returns to idle.
func set_ledge_gaze(direction: float) -> void:
	_ledge_gaze_direction_requested = clampf(direction, -1.0, 1.0)


func _init_bones() -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	if _rope_swing_release_local_poses.size() != 6:
		_rope_swing_release_local_poses.resize(6)
	_root_bone = skel.find_bone("root")
	_pelvis_bone = skel.find_bone("pelvis")
	_spine_bone = skel.find_bone("spine_01")
	_clavicle_bones[0] = skel.find_bone("clavicle_l")
	_clavicle_bones[1] = skel.find_bone("clavicle_r")
	_neck_bone = skel.find_bone("neck_01")
	_head_bone = skel.find_bone("head")
	if runner_body != null:
		# The imported model is rotated relative to the runner. Express the
		# neck and head binds in the runner's forward/up frame before aiming.
		var actor_to_skeleton := (skel.global_basis.inverse() * runner_body.global_basis).orthonormalized()
		var skeleton_to_actor := actor_to_skeleton.inverse()
		if _neck_bone >= 0:
			_wall_neck_bind_offset = skeleton_to_actor * skel.get_bone_global_rest(_neck_bone).basis.orthonormalized()
		if _head_bone >= 0:
			_wall_head_bind_offset = skeleton_to_actor * skel.get_bone_global_rest(_head_bone).basis.orthonormalized()

	var arm_names := [
		["upperarm_l", "lowerarm_l", "hand_l"],
		["upperarm_r", "lowerarm_r", "hand_r"],
	]
	for side in 2:
		for i in 3:
			var idx := skel.find_bone(arm_names[side][i])
			if idx < 0:
				_bones_ready = false
				return
			_arms[side].bones[i] = idx

	_leg_bones.clear()
	var ball_names := ["ball_l", "ball_r"]
	var leg_names := [["thigh_l", "calf_l", "foot_l"], ["thigh_r", "calf_r", "foot_r"]]
	for side in 2:
		var leg: Array = leg_names[side]
		var arr := PackedInt32Array()
		for bname in leg:
			var idx := skel.find_bone(bname)
			if idx < 0:
				_bones_ready = false
				return
			arr.append(idx)
		_leg_bones.append(arr)
		_ball_bones[side] = skel.find_bone(ball_names[side])

	# Compute bind-pose palm RestBasis (mirrors ChibiLedgeAnimInstance::Initialize)
	for side in 2:
		var hand_rest := skel.get_bone_global_rest(_arms[side].bones[2])
		var other_rest := skel.get_bone_global_rest(_arms[1 - side].bones[2])
		var out_dir := (hand_rest.origin - other_rest.origin).normalized()
		var fingers := (out_dir - Vector3.UP).normalized()
		var back := (out_dir + Vector3.UP).normalized()
		var desired_rest := TwoBoneIK.basis_from_forward_up(fingers, back)
		_arms[side].rest_basis = hand_rest.basis.inverse() * desired_rest

		# Keep the shoe's toe direction and top-of-foot orientation relative to a contact
		# frame so any support can supply a stable palm/sole orientation.
		var foot_rest := skel.get_bone_global_rest(_leg_bones[side][2])
		var toe_forward := Vector3.UP
		if _ball_bones[side] >= 0:
			var ball_rest := skel.get_bone_global_rest(_ball_bones[side])
			var toe_vector := ball_rest.origin - foot_rest.origin
			if toe_vector.length_squared() > 1e-8:
				toe_forward = toe_vector.normalized()
		var foot_top := Vector3.UP - toe_forward * Vector3.UP.dot(toe_forward)
		if foot_top.length_squared() < 1e-8:
			foot_top = foot_rest.basis.y
		foot_top = (foot_top - toe_forward * foot_top.dot(toe_forward)).normalized()
		var desired_foot_rest := TwoBoneIK.basis_from_forward_up(toe_forward, foot_top)
		_foot_contact_rest_basis[side] = foot_rest.basis.inverse() * desired_foot_rest
		# The ankle-to-ball vector points down into the boot. Preserve that angle
		# when fitting the sole to the support plane.
		var flat_toe := toe_forward.slide(Vector3.UP)
		if flat_toe.length_squared() < 1e-8:
			flat_toe = Vector3.BACK
		var shoe_rest := TwoBoneIK.basis_from_forward_up(flat_toe, Vector3.UP)
		_balance_shoe_rest_basis[side] = foot_rest.basis.inverse() * shoe_rest

	_bones_ready = true


## Supplies the procedural wall pose from a climbing controller. `frame` is wall-local
## (+Z outward, +Y up); `look` is a world-space gaze direction. Targets and contact bases
## are world-space and are copied here once per physics tick. Contact basis -Z faces into
## the support and +Y follows the surface up direction. Render frames interpolate adjacent
## submissions using Godot's physics interpolation fraction, keeping latched world contacts
## stationary while the actor transform is interpolated. `body_weight` controls the rest-like
## torso pose and presentation-only inset; per-limb weights blend each tip toward contact.
func set_wall_climb_pose(
	frame: Basis,
	targets: Array[Vector3],
	contact_bases: Array[Basis],
	weights: Array[float],
	lean_deg: float,
	look: Vector3,
	body_weight: float,
	locked_supports: Array[Node3D] = [],
	locked_frames: Array[Transform3D] = []
) -> void:
	if targets.size() != 4 or contact_bases.size() != 4 or weights.size() != 4:
		return

	var fresh_pose := not _wall_pose_requested and _wall_pose_blend < 0.005
	var reset_samples := fresh_pose or not _wall_pose_samples_valid
	if not reset_samples:
		_wall_frame_previous = _wall_frame_target
		_wall_lean_previous = _wall_lean_target
		_wall_look_previous = _wall_look_target
		_wall_body_weight_previous = _wall_body_weight_target
		_wall_leg_motion_previous = _wall_leg_motion_target
		_wall_leg_lead_hand_previous = _wall_leg_lead_hand_target
		_wall_pelvis_shift_previous = _wall_pelvis_shift_target
		_wall_lateral_step_previous = _wall_lateral_step_target
		_wall_lateral_step_weight_previous = _wall_lateral_step_weight_target
		for limb in 4:
			_wall_targets_previous[limb] = _wall_targets_target[limb]
			_wall_contact_bases_previous[limb] = _wall_contact_bases_target[limb]
			_wall_weights_previous[limb] = _wall_weights_target[limb]
	_wall_frame_target = frame.orthonormalized()
	_wall_lean_target = clampf(lean_deg, -55.0, 55.0)
	_wall_look_target = look.normalized() if look.length_squared() > 1e-8 else Vector3.ZERO
	_wall_body_weight_target = clampf(body_weight, 0.0, 1.0)
	# The movement owner submits leg and traversal envelopes after this pose so those cues
	# stay paired with the contact targets sampled on the same physics tick.
	_wall_leg_motion_target = Vector4.ZERO
	_wall_leg_lead_hand_target = 0.0
	_wall_pelvis_shift_target = Vector3.ZERO
	_wall_lateral_step_target = Vector4.ZERO
	_wall_lateral_step_weight_target = 0.0
	_wall_leg_motion_enabled = false
	var has_locked_frames := locked_supports.size() == 4 and locked_frames.size() == 4
	for limb in 4:
		_wall_locked_supports[limb] = locked_supports[limb] if has_locked_frames else null
		_wall_locked_frames[limb] = locked_frames[limb] if has_locked_frames else Transform3D.IDENTITY
		_wall_targets_target[limb] = targets[limb]
		_wall_contact_bases_target[limb] = contact_bases[limb].orthonormalized()
		_wall_weights_target[limb] = clampf(weights[limb], 0.0, 1.0)

	# First activation starts both interpolation endpoints at the real contact frame. This
	# avoids lerping world-space targets from Vector3.ZERO or retaining a stale prior climb.
	if reset_samples:
		_wall_frame_previous = _wall_frame_target
		_wall_lean_previous = _wall_lean_target
		_wall_look_previous = _wall_look_target
		_wall_body_weight_previous = _wall_body_weight_target
		_wall_frame = _wall_frame_target
		_wall_lean = _wall_lean_target
		_wall_look = _wall_look_target
		_wall_body_weight = _wall_body_weight_target
		_wall_leg_motion_previous = Vector4.ZERO
		_wall_leg_motion = Vector4.ZERO
		_wall_leg_lead_hand_previous = 0.0
		_wall_leg_lead_hand = 0.0
		_wall_pelvis_shift_previous = Vector3.ZERO
		_wall_pelvis_shift = Vector3.ZERO
		_wall_lateral_step_previous = Vector4.ZERO
		_wall_lateral_step_target = Vector4.ZERO
		_wall_lateral_step = Vector4.ZERO
		_wall_lateral_step_weight_previous = 0.0
		_wall_lateral_step_weight_target = 0.0
		_wall_lateral_step_weight = 0.0
		for limb in 4:
			_wall_targets_previous[limb] = _wall_targets_target[limb]
			_wall_contact_bases_previous[limb] = _wall_contact_bases_target[limb]
			_wall_weights_previous[limb] = _wall_weights_target[limb]
			_wall_targets[limb] = _wall_targets_target[limb]
			_wall_contact_bases[limb] = _wall_contact_bases_target[limb]
			_wall_weights[limb] = _wall_weights_target[limb]
		_wall_pose_samples_valid = true
	_wall_pose_requested = true


## Supplies shared wall push, tuck, catch-settle, and free-leg step envelopes. The call is
## paired with set_wall_climb_pose on each physics tick and sampled with its render poses.
func set_wall_climb_leg_motion(
	push: float,
	tuck: float,
	settle: float,
	step: float,
	lead_hand: int,
	pelvis_shift: Vector3 = Vector3.ZERO
) -> void:
	_wall_leg_motion_target = Vector4(
		clampf(push, 0.0, 1.0),
		clampf(tuck, 0.0, 1.0),
		clampf(settle, 0.0, 1.0),
		clampf(step, 0.0, 1.0)
	)
	_wall_leg_lead_hand_target = clampf(float(lead_hand), 0.0, 1.0)
	_wall_pelvis_shift_target = Vector3(
	clampf(pelvis_shift.x, -0.065, 0.065),
	clampf(pelvis_shift.y, -0.045, 0.045),
	clampf(pelvis_shift.z, 0.0, 0.025)
	)
	_wall_leg_motion_enabled = true


## Supplies reversible support-side timing for a lateral wall reach. The progress tracks
## the same path as the lead hand, so a pre-commit reversal retraces the hip load too.
func set_wall_climb_lateral_step(
	progress: float, direction: float, support_hand: int, support_foot: int, active: bool
) -> void:
	if not active:
		_wall_lateral_step_target = Vector4.ZERO
		_wall_lateral_step_weight_target = 0.0
		return
	_wall_lateral_step_target = Vector4(
		clampf(progress, 0.0, 1.0),
		signf(direction),
		clampf(float(support_hand), 0.0, 1.0),
		clampf(float(support_foot), -1.0, 3.0)
	)
	_wall_lateral_step_weight_target = 1.0


## Copies the runner owner's live traversal state for ledge and wall presentation.
## The snapshot contains actor-owned contacts; this modifier only samples it.
func set_traversal_snapshot(snapshot: ParkourTraversalSnapshot) -> void:
	var safe_snapshot := snapshot if snapshot != null else ParkourTraversalSnapshot.new()
	if _traversal_snapshot_samples_valid:
		_traversal_snapshot_previous = _traversal_snapshot_target
	else:
		_traversal_snapshot_previous = safe_snapshot
	_traversal_snapshot_target = safe_snapshot
	_traversal_snapshot_samples_valid = true
	_update_traversal_lead_hand(safe_snapshot, _can_override_traversal_lead_hand())


func _can_override_traversal_lead_hand() -> bool:
	# Curved ledges and corner transfers have their own sampled GripFrames. Their
	# solver must keep control of wrist targets and ordering for continuous contact.
	return parkour_state != "LedgeCorner" and rounded_ledge_pose_weight <= 0.05


func _update_traversal_lead_hand(snapshot: ParkourTraversalSnapshot, allow_override: bool) -> void:
	var active_transfer := snapshot.active \
		and snapshot.phase in [&"shimmy", &"push", &"catch"] \
		and snapshot.lead_limb >= 0 and snapshot.lead_limb < 2 \
		and is_instance_valid(snapshot.destination_support)
	if not active_transfer or not allow_override:
		if allow_override and snapshot.active and snapshot.phase == &"hang" and snapshot.committed \
			and _traversal_lead_start_valid \
			and is_instance_valid(snapshot.destination_support):
			_promote_traversal_lead_hand(snapshot)
		_traversal_lead_hand_side = -1
		_traversal_lead_start_valid = false
		return
	var side := snapshot.lead_limb
	var arm := _arms[side]
	if not _traversal_lead_start_valid or _traversal_lead_hand_side != side:
		if arm.active and arm.wrist_world.is_finite():
			_traversal_lead_start_world = arm.wrist_world
		else:
			var skel := get_skeleton()
			if skel == null:
				return
			var skel_world := skel.get_global_transform_interpolated()
			_traversal_lead_start_world = (
				skel_world * skel.get_bone_global_pose(arm.bones[2])
			).origin
		_traversal_lead_hand_side = side
		_traversal_lead_start_valid = true
	var progress := clampf(snapshot.progress, 0.0, 1.0)
	var reach_weight := 0.0
	match snapshot.phase:
		&"shimmy":
			reach_weight = smoothstep(0.18, ParkourTraversalSnapshot.SHIMMY_CATCH_PROGRESS, progress)
		&"push":
			reach_weight = smoothstep(0.44, 0.68, progress)
		&"catch":
			reach_weight = smoothstep(0.66, 0.82, progress)
	var destination := snapshot.destination_world_anchor
	if is_instance_valid(snapshot.destination_support):
		destination = snapshot.destination_support.get_global_transform_interpolated() \
			* snapshot.destination_local_anchor
	# The controller reports the edge at hand height. Offset the mitten back to its
	# wrist using the live grip frame so the lead arm has a real target before follow-up.
	if arm.active:
		var forward := (-arm.active_frame_world.basis.z).normalized()
		var normal := arm.active_frame_world.basis.y.normalized()
		if forward.length_squared() > 0.5 and normal.length_squared() > 0.5:
			destination += normal * 0.0278 - forward * 0.0342
	# A gap approach can reach for the ledge, but the hang takes ownership of the grip.
	var reaching_across_gap := parkour_state == "LedgeTransfer"
	if reaching_across_gap:
		destination = destination.move_toward(_traversal_lead_start_world, 0.065)
	arm.active = true
	arm.shimmy_reaching = reaching_across_gap or reach_weight < 0.98
	arm.wrist_world = _traversal_lead_start_world.lerp(destination, reach_weight)
	_ledge_weight = maxf(_ledge_weight, 1.0)


func _promote_traversal_lead_hand(snapshot: ParkourTraversalSnapshot) -> void:
	var side := _traversal_lead_hand_side
	if side < 0 or side >= 2:
		return
	var arm := _arms[side]
	var support := snapshot.destination_support
	var support_basis_inv := support.global_basis.orthonormalized().inverse()
	var contact_frame := arm.active_frame_world
	var normal_world := contact_frame.basis.y.normalized()
	var inward_world := (-contact_frame.basis.z).normalized()
	var grip := GripFrame.new()
	grip.support = support
	grip.local_point = snapshot.destination_local_anchor \
		+ support_basis_inv * (normal_world * LEDGE_BEVEL_SURFACE_ALLOWANCE)
	grip.local_inward = (support_basis_inv * inward_world).normalized()
	grip.local_normal = (support_basis_inv * normal_world).normalized()
	arm.grip.copy_from(grip)
	arm.from_grip.clear()
	arm.target_grip.clear()
	arm.shimmy_path.clear()
	arm.shimmy_reaching = false
	arm.shimmy_curved = false
	arm.rounded_grip_initialized = false
	arm.active_frame_world = grip.world_transform()
	arm.hand_basis_world = (arm.active_frame_world.basis * arm.rest_basis.inverse()).orthonormalized()
	var forward := (-arm.active_frame_world.basis.z).normalized()
	var normal := arm.active_frame_world.basis.y.normalized()
	arm.wrist_world = arm.active_frame_world.origin + normal * 0.0278 - forward * 0.0342


## Enables the tower's subtle hanging idle while the controller is settled in HOLD.
## The flag is blended on render frames so motion input can release it promptly.
func set_tower_hanging_idle(active: bool) -> void:
	if active and not _tower_hanging_idle_requested:
		# If steering released the idle only briefly, keep its cadence. Restarting at
		# the first glance here would snap the head back to the same look on re-entry.
		if _tower_hanging_idle_blend <= TOWER_HANGING_IDLE_RESET_BLEND:
			_tower_hanging_idle_elapsed = 0.0
			_tower_hanging_idle_peek_side = _wall_hanging_idle_choose_peek_side()
	_tower_hanging_idle_requested = active


## Smoothly blends the wall pose back to animation and ground-contact IK. `immediate`
## is reserved for hard resets such as respawn, where retaining world targets is unsafe.
func clear_wall_climb_pose(immediate: bool = false) -> void:
	_wall_locked_supports.fill(null)
	_wall_limb_locked.fill(false)
	_wall_pose_requested = false
	_tower_hanging_idle_requested = false
	if immediate:
		_wall_pose_blend = 0.0
		_traversal_snapshot_target = ParkourTraversalSnapshot.new()
		_traversal_snapshot_previous = _traversal_snapshot_target
		_traversal_snapshot_sample = ParkourTraversalSnapshot.new()
		_traversal_snapshot_samples_valid = false
		_traversal_pose_blend = 0.0
		_traversal_lead_hand_side = -1
		_traversal_lead_start_world = Vector3.ZERO
		_traversal_lead_start_valid = false
		_traversal_catch_settle_weight = 0.0
		_traversal_one_hand_catch_weight = 0.0
		_traversal_one_hand_catch_side = -1
		_tower_hanging_idle_blend = 0.0
		_tower_hanging_idle_elapsed = 0.0
		_tower_hanging_idle_peek_side = 1.0
		_wall_body_weight = 0.0
		_wall_body_weight_target = 0.0
		_wall_lean = 0.0
		_wall_lean_target = 0.0
		_wall_lean_previous = 0.0
		_wall_look = Vector3.ZERO
		_wall_look_target = Vector3.ZERO
		_wall_look_previous = Vector3.ZERO
		_wall_frame = Basis.IDENTITY
		_wall_frame_target = Basis.IDENTITY
		_wall_frame_previous = Basis.IDENTITY
		_wall_pose_samples_valid = false
		_wall_body_weight_previous = 0.0
		_wall_leg_motion = Vector4.ZERO
		_wall_leg_motion_target = Vector4.ZERO
		_wall_leg_motion_previous = Vector4.ZERO
		_wall_leg_lead_hand = 0.0
		_wall_leg_lead_hand_target = 0.0
		_wall_leg_lead_hand_previous = 0.0
		_wall_leg_motion_enabled = false
		_wall_pelvis_shift = Vector3.ZERO
		_wall_pelvis_shift_target = Vector3.ZERO
		_wall_pelvis_shift_previous = Vector3.ZERO
		_wall_lateral_step = Vector4.ZERO
		_wall_lateral_step_target = Vector4.ZERO
		_wall_lateral_step_previous = Vector4.ZERO
		_wall_lateral_step_weight = 0.0
		_wall_lateral_step_weight_target = 0.0
		_wall_lateral_step_weight_previous = 0.0
		for limb in 4:
			_wall_targets[limb] = Vector3.ZERO
			_wall_targets_target[limb] = Vector3.ZERO
			_wall_targets_previous[limb] = Vector3.ZERO
			_wall_contact_bases[limb] = Basis.IDENTITY
			_wall_contact_bases_target[limb] = Basis.IDENTITY
			_wall_contact_bases_previous[limb] = Basis.IDENTITY
			_wall_weights[limb] = 0.0
			_wall_weights_target[limb] = 0.0
			_wall_weights_previous[limb] = 0.0
	else:
		set_traversal_snapshot(ParkourTraversalSnapshot.new())
		# After climbing stops there are no more physics submissions. Freeze the last
		# rendered sample so the interpolation fraction cannot replay stale motion during
		# the release blend. A quick reattach will advance from this exact pose.
		_wall_frame_previous = _wall_frame
		_wall_frame_target = _wall_frame
		_wall_lean_previous = _wall_lean
		_wall_lean_target = _wall_lean
		_wall_look_previous = _wall_look
		_wall_look_target = _wall_look
		_wall_body_weight_previous = _wall_body_weight
		_wall_body_weight_target = _wall_body_weight
		_wall_leg_motion_previous = _wall_leg_motion
		_wall_leg_motion_target = _wall_leg_motion
		_wall_leg_lead_hand_previous = _wall_leg_lead_hand
		_wall_leg_lead_hand_target = _wall_leg_lead_hand
		_wall_pelvis_shift_previous = _wall_pelvis_shift
		_wall_pelvis_shift_target = _wall_pelvis_shift
		_wall_lateral_step_previous = _wall_lateral_step
		_wall_lateral_step_target = _wall_lateral_step
		_wall_lateral_step_weight_previous = _wall_lateral_step_weight
		_wall_lateral_step_weight_target = _wall_lateral_step_weight
		for limb in 4:
			_wall_targets_previous[limb] = _wall_targets[limb]
			_wall_targets_target[limb] = _wall_targets[limb]
			_wall_contact_bases_previous[limb] = _wall_contact_bases[limb]
			_wall_contact_bases_target[limb] = _wall_contact_bases[limb]
			_wall_weights_previous[limb] = _wall_weights[limb]
			_wall_weights_target[limb] = _wall_weights[limb]
		_wall_pose_samples_valid = true


## Returns upper-arm/thigh joint origins relative to the CharacterBody3D feet origin,
## in actor-local axes (+X right, +Y up, +Z outward when facing a wall).
func get_wall_climb_limb_offsets() -> Array[Vector3]:
	var result: Array[Vector3] = []
	if not _bones_ready:
		_init_bones()
	var skel := get_skeleton()
	if skel == null or not _bones_ready or runner_body == null:
		return result

	var body_from_skeleton := runner_body.global_transform.affine_inverse() * skel.global_transform
	for limb in 4:
		var bones: PackedInt32Array = _arms[limb].bones if limb < 2 else _leg_bones[limb - 2]
		result.append((body_from_skeleton * skel.get_bone_global_rest(bones[0])).origin)
	return result


## Returns total two-bone reach for L hand, R hand, L foot, R foot in actor-local metres.
func get_wall_climb_limb_lengths() -> Array[float]:
	var result: Array[float] = []
	if not _bones_ready:
		_init_bones()
	var skel := get_skeleton()
	if skel == null or not _bones_ready or runner_body == null:
		return result

	var body_from_skeleton := runner_body.global_transform.affine_inverse() * skel.global_transform
	for limb in 4:
		var bones: PackedInt32Array = _arms[limb].bones if limb < 2 else _leg_bones[limb - 2]
		var upper := (body_from_skeleton * skel.get_bone_global_rest(bones[0])).origin
		var lower := (body_from_skeleton * skel.get_bone_global_rest(bones[1])).origin
		var tip := (body_from_skeleton * skel.get_bone_global_rest(bones[2])).origin
		result.append(upper.distance_to(lower) + lower.distance_to(tip))
	return result


## Static helper usable both live and in headless unit tests.
static func find_grip_in_space(
	space: PhysicsDirectSpaceState3D,
	exclude: Array[RID],
	edge: Vector3,
	inward: Vector3,
	collision_mask: int,
	min_top_up: float = 0.58
) -> GripFrame:
	var result := GripFrame.new()
	if space == null or inward.length_squared() < 1e-6:
		return result

	var in_dir := Vector3(inward.x, 0.0, inward.z).normalized()
	var face_hit: Dictionary = {}
	var support: Node3D = null

	# Locate the lower wall before scanning across the lip (handles beveled rims)
	for drop: float in [0.45, 0.24, 0.10]:
		var probe: Vector3 = edge - Vector3.UP * drop
		var q := PhysicsRayQueryParameters3D.create(probe - in_dir * 0.80, probe + in_dir * 0.45, collision_mask, exclude)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var n: Vector3 = hit["normal"]
			if (-n).dot(in_dir) > 0.35:
				face_hit = hit
				support = hit["collider"] as Node3D
				break

	if support == null:
		return result

	var face_n: Vector3 = face_hit["normal"]
	var facing := Vector3(-face_n.x, 0.0, -face_n.z)
	if facing.length_squared() > 1e-6:
		facing = facing.normalized()
	if facing.dot(in_dir) < 0.5:
		facing = in_dir

	var face_pt: Vector3 = face_hit["position"]
	var start := Vector3(face_pt.x, edge.y, face_pt.z)
	var best_hit: Dictionary = {}
	var found_top := false
	var best_dist_sq := INF
	var search_end := 48 # cm increments of 2 cm -> 0.02 m

	var depth := -4
	while depth <= search_end:
		var sample := start + facing * (float(depth) * 0.01)
		var hit := _raycast_specific_collider(
			space,
			sample + Vector3.UP * 0.30,
			sample - Vector3.UP * 0.65,
			collision_mask,
			exclude,
			support
		)
		if not hit.is_empty():
			var top_n: Vector3 = hit["normal"]
			if top_n.y >= min_top_up:
				if not found_top:
					search_end = mini(search_end, depth + (8 if min_top_up < 0.58 else 12))
				found_top = true
				var dsq := edge.distance_squared_to(hit["position"])
				if dsq < best_dist_sq:
					best_dist_sq = dsq
					best_hit = hit
		depth += 2

	if not found_top:
		return result

	var best_n: Vector3 = best_hit["normal"].normalized()
	var tangent := (facing - best_n * facing.dot(best_n))
	tangent = tangent.normalized() if tangent.length_squared() > 1e-6 else facing
	var inv_t := support.global_transform.affine_inverse()
	result.support = support
	result.local_point = inv_t * (best_hit["position"] as Vector3)
	result.local_inward = (inv_t.basis * tangent).normalized()
	result.local_normal = (inv_t.basis * best_n).normalized()
	return result


## Finds the nearest reachable point on the same visible ledge bevel using direct vertical rays.
## The controller edge is the origin for each hand fan; offsets run from just outside the rim inward.
static func find_outer_bevel_grip_in_space(
	space: PhysicsDirectSpaceState3D,
	exclude: Array[RID],
	edge: Vector3,
	inward: Vector3,
	collision_mask: int,
	support: Node3D,
	shoulder_world: Vector3
) -> GripFrame:
	var result := GripFrame.new()
	if space == null or not is_instance_valid(support) or inward.length_squared() < 1e-6:
		return result

	var in_dir := Vector3(inward.x, 0.0, inward.z).normalized()
	var best_hit: Dictionary = {}
	var best_tangent := in_dir
	var best_score := INF
	for inset: float in [-0.04, -0.02, 0.0, 0.01, 0.02, 0.03, 0.04, 0.05, 0.06]:
		var probe := edge + in_dir * inset
		var hit := _raycast_specific_collider(
			space,
			probe + Vector3.UP * 0.24,
			probe - Vector3.UP * 0.28,
			collision_mask,
			exclude,
			support
		)
		if hit.is_empty():
			continue
		var normal: Vector3 = (hit["normal"] as Vector3).normalized()
		var point: Vector3 = hit["position"]
		if normal.y < LEDGE_OUTER_BEVEL_MIN_UP or point.y < edge.y - 0.16:
			continue
		var tangent := in_dir.slide(normal)
		if tangent.length_squared() < 1e-6:
			continue
		tangent = tangent.normalized()
		if tangent.dot(in_dir) < 0.0:
			tangent = -tangent

		# Score the palm target rather than the surface point so finger length is included.
		var palm_target := point + normal * (LEDGE_BEVEL_SURFACE_ALLOWANCE + 0.0278) - tangent * 0.0342
		var score := shoulder_world.distance_to(palm_target) + maxf(inset, 0.0) * 0.10
		if score >= best_score:
			continue
		best_score = score
		best_hit = hit
		best_tangent = tangent

	if best_hit.is_empty():
		return result

	var best_normal: Vector3 = (best_hit["normal"] as Vector3).normalized()
	var inv_support := support.global_transform.affine_inverse()
	result.support = support
	result.local_point = inv_support * ((best_hit["position"] as Vector3) + best_normal * LEDGE_BEVEL_SURFACE_ALLOWANCE)
	result.local_inward = (inv_support.basis * best_tangent).normalized()
	result.local_normal = (inv_support.basis * best_normal).normalized()
	return result


static func _raycast_specific_collider(
	space: PhysicsDirectSpaceState3D,
	from_pos: Vector3,
	to_pos: Vector3,
	mask: int,
	base_exclude: Array[RID],
	target_collider: Object
) -> Dictionary:
	var exc := base_exclude.duplicate()
	for _attempt in 4:
		var q := PhysicsRayQueryParameters3D.create(from_pos, to_pos, mask, exc)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return {}
		if hit["collider"] == target_collider:
			return hit
		var rid: RID = hit["rid"]
		if rid.is_valid():
			exc.append(rid)
		else:
			return {}
	return {}


func _has_smooth_rounded_ledge(space: PhysicsDirectSpaceState3D, exclude: Array[RID]) -> bool:
	var support: Node3D = null
	for arm in _arms:
		if arm.grip.is_valid():
			support = arm.grip.support
			break
	if not is_instance_valid(support):
		return false

	var outward := Vector3(ledge_wall_normal_world.x, 0.0, ledge_wall_normal_world.z).normalized()
	if outward.length_squared() < 1e-6:
		return false
	var tangent := Vector3(-outward.z, 0.0, outward.x).normalized()
	var turn_angles: Array[float] = []
	for side_sign: float in [-1.0, 1.0]:
		var sample_outward := Vector3.ZERO
		var sample_center := ledge_edge_world + tangent * (LEDGE_CURVE_PROBE_DISTANCE * side_sign)
		for drop: float in [0.12, 0.18, 0.08, 0.22]:
			var lower := sample_center - Vector3.UP * drop
			var hit := _raycast_specific_collider(
				space,
				lower + outward * 0.40,
				lower - outward * 0.40,
				ledge_collision_mask,
				exclude,
				support
			)
			if hit.is_empty():
				continue
			var wall_normal: Vector3 = hit["normal"]
			if absf(wall_normal.y) > 0.65:
				continue
			var candidate := wall_normal.slide(Vector3.UP).normalized()
			if candidate.dot(outward) < 0.35:
				continue
			sample_outward = candidate
			break
		if sample_outward.length_squared() < 1e-6:
			return false
		turn_angles.append(atan2(outward.cross(sample_outward).y, outward.dot(sample_outward)))

	if turn_angles.size() != 2 or turn_angles[0] * turn_angles[1] >= 0.0:
		return false
	for turn in turn_angles:
		var degrees := absf(rad_to_deg(turn))
		if degrees < LEDGE_CURVE_MIN_NORMAL_TURN or degrees > LEDGE_CURVE_MAX_NORMAL_TURN:
			return false
	return true


func update_ledge_targets(delta: float) -> void:
	_last_delta = delta
	if not _bones_ready:
		_init_bones()
	if not _bones_ready or runner_body == null:
		return

	var is_hang := parkour_state == "LedgeHang"
	var is_shimmy := parkour_state == "LedgeShimmy"
	var is_mantle := parkour_state == "MantleUp"
	var is_vault := parkour_state == "SpeedVault"
	var on_edge := is_hang or is_shimmy
	var acquiring := on_edge or is_vault or (is_mantle and mantle_alpha < 0.16)

	if not acquiring and not is_mantle:
		_ledge_weight = 0.0
		_was_holding = false
		_prev_shimmy_phase = -1.0
		for arm in _arms:
			arm.grip.clear()
			arm.from_grip.clear()
			arm.target_grip.clear()
			arm.shimmy_path.clear()
			arm.shimmy_reaching = false
			arm.shimmy_curved = false
			arm.rounded_grip_initialized = false
			arm.active = false
		rounded_ledge_pose_weight = 0.0
		return

	var inward := Vector3(-ledge_wall_normal_world.x, 0.0, -ledge_wall_normal_world.z)
	if inward.length_squared() > 1e-6:
		inward = inward.normalized()
	else:
		return

	var target_w := 1.0 if on_edge else (
		1.0 - smoothstep(MANTLE_HAND_RELEASE_START, MANTLE_HAND_RELEASE_END, mantle_alpha)
	)
	if is_vault:
		target_w = smoothstep(0.05, 0.19, vault_alpha) * (1.0 - smoothstep(0.27, 0.40, vault_alpha))
	if not _was_holding and acquiring:
		for arm in _arms:
			arm.grip.clear()
			arm.from_grip.clear()
			arm.target_grip.clear()
			arm.shimmy_path.clear()
			arm.shimmy_reaching = false
			arm.shimmy_curved = false
			arm.rounded_grip_initialized = false
	_was_holding = acquiring
	_ledge_weight = minf(target_w, _ledge_weight + delta * 14.0)

	# Godot right-handed: across_right = inward.cross(UP) points to Chibi's RIGHT when facing inward!
	var across_right := inward.cross(Vector3.UP).normalized()
	var step_phase := shimmy_phase if is_shimmy else -1.0
	var start_edge := shimmy_start_edge if is_shimmy else ledge_edge_world
	var end_edge := shimmy_end_edge if is_shimmy else ledge_edge_world
	var completing_shimmy := is_hang and _prev_shimmy_phase >= 0.0 and shimmy_phase >= 1.0
	var new_step := is_shimmy and (_prev_shimmy_phase < 0.0 or step_phase < _prev_shimmy_phase)
	_prev_shimmy_phase = step_phase
	var lead_hand := 1 if (end_edge - start_edge).dot(across_right) >= 0.0 else 0

	var space := runner_body.get_world_3d().direct_space_state
	var exclude: Array[RID] = [runner_body.get_rid()]
	var rounded_ledge_active := on_edge and (
		ledge_curve_weight > 0.05 or _has_smooth_rounded_ledge(space, exclude)
	)
	rounded_ledge_pose_weight = 1.0 if rounded_ledge_active else 0.0
	var skel := get_skeleton()
	var skel_world := skel.get_global_transform_interpolated()
	var mesh_scale := skel.global_transform.basis.get_scale().abs().max_axis_index()
	var scale_val := skel.global_transform.basis.get_scale().abs()[mesh_scale]
	var min_top_up := LEDGE_OUTER_BEVEL_MIN_UP if rounded_ledge_active else 0.58

	for side in 2:
		var arm := _arms[side]
		var shoulder_world := (skel_world * skel.get_bone_global_pose(arm.bones[0])).origin
		if completing_shimmy and arm.target_grip.is_valid() \
				and arm.target_grip.support == arm.grip.support:
			arm.grip.copy_from(arm.target_grip)
			arm.rounded_grip_initialized = true
			arm.target_grip.clear()
			arm.shimmy_path.clear()
			arm.shimmy_reaching = false
		if acquiring and not arm.grip.is_valid():
			var hand_offset := across_right * (0.11 if side == 1 else -0.11)
			var grip_edge := start_edge + hand_offset
			if is_vault:
				grip_edge += inward * 0.06
			arm.grip = find_grip_in_space(space, exclude, grip_edge, inward, ledge_collision_mask, min_top_up)

		if rounded_ledge_active and arm.grip.is_valid() and not arm.rounded_grip_initialized:
			var grip_offset := across_right * (0.11 if side == 1 else -0.11)
			var outer_grip := find_outer_bevel_grip_in_space(
				space, exclude, ledge_edge_world + grip_offset, inward, ledge_collision_mask,
				arm.grip.support, shoulder_world
			)
			if outer_grip.is_valid():
				arm.grip.copy_from(outer_grip)
				arm.rounded_grip_initialized = true

		if new_step:
			arm.from_grip.copy_from(arm.grip)
			arm.target_grip.clear()
			arm.shimmy_path.clear()
			arm.shimmy_reaching = false
			arm.shimmy_curved = rounded_ledge_active
			if arm.grip.is_valid() and shimmy_path_samples.size() >= 2:
				var hand_path: Array[GripFrame] = []
				var start_grip := GripFrame.new()
				start_grip.copy_from(arm.grip)
				hand_path.append(start_grip)
				var midpoint_index := maxi(1, roundi(float(shimmy_path_samples.size() - 1) * 0.5))
				var grip_sample_indices := [midpoint_index, shimmy_path_samples.size() - 1]
				var path_valid := true
				for sample_index: int in grip_sample_indices:
					var rim_sample: Dictionary = shimmy_path_samples[sample_index]
					var sample_edge: Vector3 = rim_sample["edge"]
					var sample_normal: Vector3 = rim_sample["normal"]
					var sample_inward := -sample_normal
					var sample_right := sample_inward.cross(Vector3.UP).normalized()
					var hand_offset := sample_right * (0.11 if side == 1 else -0.11)
					var current_outward := Vector3(-inward.x, 0.0, -inward.z).normalized()
					var sample_outward := -sample_inward.normalized()
					var yaw_delta := atan2(current_outward.cross(sample_outward).y, current_outward.dot(sample_outward))
					var sample_shoulder := sample_edge + (shoulder_world - ledge_edge_world).rotated(Vector3.UP, yaw_delta)
					var next_grip := find_outer_bevel_grip_in_space(
						space, exclude, sample_edge + hand_offset, sample_inward, ledge_collision_mask,
						arm.grip.support, sample_shoulder
					)
					if not next_grip.is_valid() or next_grip.support != arm.grip.support:
						path_valid = false
						break
					hand_path.append(next_grip)
				if path_valid and hand_path.size() == grip_sample_indices.size() + 1:
					arm.shimmy_path = hand_path
					arm.target_grip.copy_from(hand_path[hand_path.size() - 1])

		arm.active = arm.grip.is_valid()
		arm.shimmy_reaching = false
		if not arm.active:
			continue

		var frame := arm.grip.world_transform()
		if is_shimmy and arm.target_grip.is_valid() and arm.shimmy_path.size() >= 2:
			var reach_start := 0.04 if side == lead_hand else 0.54
			var reach_end := 0.46 if side == lead_hand else 0.96
			var reach := smoothstep(reach_start, reach_end, step_phase)
			if step_phase >= reach_end:
				arm.grip.copy_from(arm.target_grip)
				arm.rounded_grip_initialized = arm.shimmy_curved
				frame = arm.grip.world_transform()
			elif step_phase > reach_start:
				arm.shimmy_reaching = true
				frame = _sample_shimmy_grip_path(arm.shimmy_path, reach)
				var from_t := arm.from_grip.world_transform()
				var lift := LEDGE_CURVED_HAND_ARC if arm.shimmy_curved \
					else minf(0.02, 0.18 * from_t.origin.distance_to(frame.origin))
				frame.origin += frame.basis.y * (4.0 * reach * (1.0 - reach) * lift)

		var fwd := (-frame.basis.z).normalized()
		var nrm := frame.basis.y.normalized()
		arm.hand_basis_world = (frame.basis * arm.rest_basis.inverse()).orthonormalized()
		arm.active_frame_world = frame
		# Mitten contact marker in bind pose: 3.42 cm along fingers and 2.78 cm toward palm
		var palm_height := 0.014 if is_vault else 0.0278
		arm.wrist_world = frame.origin + (nrm * palm_height - fwd * 0.0342) * scale_val


func _sample_shimmy_grip_path(path: Array[GripFrame], phase: float) -> Transform3D:
	if path.is_empty():
		return Transform3D.IDENTITY
	if path.size() == 1:
		return path[0].world_transform()
	var position := clampf(phase, 0.0, 1.0) * float(path.size() - 1)
	var index := mini(floori(position), path.size() - 2)
	var weight := clampf(position - float(index), 0.0, 1.0)
	var from_frame := path[index].world_transform()
	var to_frame := path[index + 1].world_transform()
	var basis := Basis(from_frame.basis.get_rotation_quaternion().slerp(to_frame.basis.get_rotation_quaternion(), weight))
	return Transform3D(basis, from_frame.origin.lerp(to_frame.origin, weight))


func settle_shimmy_grips() -> void:
	if runner_body == null:
		return
	var space := runner_body.get_world_3d().direct_space_state
	var exclude: Array[RID] = [runner_body.get_rid()]
	var skel := get_skeleton()
	var skel_world := skel.get_global_transform_interpolated()
	for arm in _arms:
		if arm.shimmy_reaching:
			var target_inward := -arm.active_frame_world.basis.z
			target_inward.y = 0.0
			var shoulder_world := (skel_world * skel.get_bone_global_pose(arm.bones[0])).origin
			var current_grip := find_outer_bevel_grip_in_space(
				space, exclude, arm.active_frame_world.origin, target_inward, ledge_collision_mask,
				arm.grip.support, shoulder_world
			)
			if current_grip.is_valid() and current_grip.support == arm.grip.support:
				arm.grip.copy_from(current_grip)
				arm.rounded_grip_initialized = true
			else:
				var active_point := arm.active_frame_world.origin
				var from_distance := active_point.distance_squared_to(arm.from_grip.world_transform().origin) \
					if arm.from_grip.is_valid() else INF
				var target_distance := active_point.distance_squared_to(arm.target_grip.world_transform().origin) \
					if arm.target_grip.is_valid() else INF
				if target_distance < from_distance:
					arm.grip.copy_from(arm.target_grip)
				elif arm.from_grip.is_valid():
					arm.grip.copy_from(arm.from_grip)
		arm.target_grip.clear()
		arm.shimmy_path.clear()
		arm.shimmy_reaching = false
		arm.shimmy_curved = false


## Capture the naturally leading reachable boot when a dry scarf glide lands into a run.
## The controller aligns that side's strike phase, then update_ground_targets promotes
## this anchor through only its matched stance.
func begin_scarf_landing_contact(travel: Vector3) -> int:
	_scarf_landing_support_side = -1
	if runner_body == null or not runner_body.scarf_glide_touchdown \
		or parkour_state != "Locomotion" or not _can_use_ground_contacts():
		return -1
	if not _bones_ready:
		_init_bones()
	var skel := get_skeleton()
	if skel == null or not _bones_ready:
		return -1
	if _ground_feet.size() != 2:
		_ground_feet = [GroundFootContact.new(), GroundFootContact.new()]
	reset_ground_contacts()

	var travel_direction := travel
	travel_direction.y = 0.0
	if travel_direction.length_squared() < 0.0025:
		travel_direction = runner_body.get_real_velocity() - runner_body.get_platform_velocity()
		travel_direction.y = 0.0
	if travel_direction.length_squared() < 0.0025:
		travel_direction = -runner_body.global_basis.z
		travel_direction.y = 0.0
	travel_direction = travel_direction.normalized()

	var chosen_side := -1
	var best_lead := -INF
	for side in 2:
		_capture_ground_foot(skel, side)
		var foot := _ground_feet[side]
		if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
			continue
		# Test reach at the intended planted load, then fall back to the un-biased
		# ground projection if the usual stride lead pushes this first contact too far.
		foot.weight = SCARF_LANDING_CONTACT_FULL_WEIGHT
		if not _ground_foot_reachable(skel, side, foot):
			_clear_ground_foot(side)
			_capture_ground_foot(skel, side, false)
			foot = _ground_feet[side]
			if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
				continue
			foot.weight = SCARF_LANDING_CONTACT_FULL_WEIGHT
			if not _ground_foot_reachable(skel, side, foot):
				_clear_ground_foot(side)
				continue
		var target_ankle := foot.sole_world() - foot.ankle_to_sole_world()
		var lead := (target_ankle - runner_body.global_position).dot(travel_direction)
		if lead > best_lead:
			best_lead = lead
			chosen_side = side

	if chosen_side < 0:
		reset_ground_contacts()
		return -1
	for side in 2:
		if side != chosen_side:
			_clear_ground_foot(side)
	var support := _ground_feet[chosen_side]
	support.landing_promotion = true
	support.landing_promotion_elapsed = 0.0
	support.weight = SCARF_LANDING_CONTACT_START_WEIGHT
	support.step_emitted = false
	support.blocked_until_swing = false
	_scarf_landing_support_side = chosen_side
	_wind_support_side = -1
	return chosen_side


func begin_rope_swing_landing_bounce(travel: Vector3) -> int:
	clear_rope_swing_landing_bounce()
	if runner_body == null or parkour_state != "Locomotion" or not _can_use_ground_contacts():
		return -1
	if not _bones_ready:
		_init_bones()
	var skel := get_skeleton()
	if skel == null or not _bones_ready:
		return -1
	if _ground_feet.size() != 2:
		_ground_feet = [GroundFootContact.new(), GroundFootContact.new()]
	reset_ground_contacts()

	var travel_direction := travel.slide(Vector3.UP)
	if travel_direction.length_squared() < 0.0025:
		travel_direction = (runner_body.get_real_velocity() - runner_body.get_platform_velocity()).slide(Vector3.UP)
	if travel_direction.length_squared() < 0.0025:
		travel_direction = -runner_body.global_basis.z.slide(Vector3.UP)
	travel_direction = travel_direction.normalized()

	var chosen_side := -1
	var best_lead := -INF
	for side in 2:
		_capture_ground_foot(skel, side, false)
		var foot := _ground_feet[side]
		if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
			continue
		foot.weight = 1.0
		if not _ground_foot_reachable(skel, side, foot):
			_clear_ground_foot(side)
			continue
		var target_ankle := foot.sole_world() - foot.ankle_to_sole_world()
		var lead := (target_ankle - runner_body.global_position).dot(travel_direction)
		if lead > best_lead:
			best_lead = lead
			chosen_side = side
	for side in 2:
		if side != chosen_side:
			_clear_ground_foot(side)
	if chosen_side >= 0:
		_ground_feet[chosen_side].weight = 1.0
		_ground_feet[chosen_side].gait_contact_active = false

	_rope_swing_landing_bounce_active = true
	_rope_swing_landing_bounce_elapsed = 0.0
	_rope_swing_landing_support_side = chosen_side
	return chosen_side


func clear_rope_swing_landing_bounce() -> void:
	if _rope_swing_landing_support_side >= 0:
		_clear_ground_foot(_rope_swing_landing_support_side)
	_rope_swing_landing_bounce_active = false
	_rope_swing_landing_bounce_elapsed = 0.0
	_rope_swing_landing_support_side = -1


func clear_rope_swing_release_pose() -> void:
	_rope_swing_release_pose_valid = false
	_rope_swing_release_blend_active = false
	_rope_swing_release_blend_elapsed = 0.0


static func rope_swing_landing_bounce_weights(elapsed: float) -> Vector2:
	var t := clampf(elapsed / ROPE_SWING_LANDING_BOUNCE_DURATION, 0.0, 1.0)
	var compression := 1.0 - smoothstep(0.0, 0.11, t)
	var rebound := smoothstep(0.07, 0.17, t) * (1.0 - smoothstep(0.17, 1.0, t))
	return Vector2(compression, rebound)


func _rope_swing_landing_plant_weight() -> float:
	if not _rope_swing_landing_bounce_active or _rope_swing_landing_support_side < 0:
		return 0.0
	return 1.0 - smoothstep(0.0, ROPE_SWING_LANDING_FOOT_PLANT_DURATION, _rope_swing_landing_bounce_elapsed)


## Called once after CharacterBody3D movement on the physics tick. Contact points are
## stored in support-local space so a moving floor carries a planted sole with it.
func update_ground_targets(delta: float) -> void:
	if not _bones_ready:
		_init_bones()
	if _ground_feet.size() != 2:
		_ground_feet = [GroundFootContact.new(), GroundFootContact.new()]
	if delta <= 0.0 or not _can_use_ground_contacts():
		reset_ground_contacts()
		return
	var skel := get_skeleton()
	if skel == null or runner_body == null:
		reset_ground_contacts()
		return

	var anim_ctrl := runner_body.anim_ctrl
	if anim_ctrl == null:
		reset_ground_contacts()
		return

	var phase := fposmod(anim_ctrl.get_ground_phase(), 1.0)
	var contact_duration := clampf(anim_ctrl.get_ground_contact_duration(), 0.0, 0.48)
	var gait_weight := clampf(anim_ctrl.get_ground_gait_weight(), 0.0, 1.0)
	var adaptive_idle_support := _is_adaptive_idle_support()
	var adaptive_tap_support_side := _update_adaptive_tap_support(delta, adaptive_idle_support)
	if adaptive_idle_support and _adaptive_ground_profile_enabled() and not _adaptive_ducking():
		for side in 2:
			var idle_foot := _ground_feet[side]
			if idle_foot.anchored and idle_foot.releasing \
				and not _adaptive_idle_reposition_pending[side] \
				and side != _adaptive_tap_swing_release_side:
				idle_foot.releasing = false
				idle_foot.planted = false
				idle_foot.release_elapsed = 0.0
	var adaptive_idle_facing := _adaptive_facing_requested() and adaptive_idle_support
	var adaptive_turn_step := _advance_adaptive_turn_step(delta, adaptive_idle_facing)
	var adaptive_idle_contact := adaptive_idle_support and not adaptive_turn_step
	if adaptive_idle_contact and not _adaptive_ducking():
		_prepare_adaptive_idle_recenter()
	else:
		for side in 2:
			if not _adaptive_idle_reposition_pending[side] \
				and not _adaptive_idle_reposition_arrival[side]:
				continue
			_adaptive_idle_reposition_pending[side] = false
			_adaptive_idle_reposition_target_valid[side] = false
			_adaptive_idle_reposition_targets[side] = Vector3.ZERO
			_adaptive_idle_reposition_arrival[side] = false
			_adaptive_idle_reposition_elapsed[side] = 0.0
			var recenter_foot := _ground_feet[side]
			if recenter_foot.anchored and recenter_foot.releasing:
				recenter_foot.releasing = false
				recenter_foot.planted = false
				recenter_foot.release_elapsed = 0.0
	_update_adaptive_brake_contact(skel, delta, adaptive_idle_support)
	var pivot_weight := clampf(runner_body.ground_pivot_weight, 0.0, 1.0)
	var pivot_side := runner_body.ground_pivot_side
	var backflip_plant_weight := _rope_swing_landing_plant_weight()
	var landing_support_active := _scarf_landing_support_side >= 0 \
		and _scarf_landing_support_side < _ground_feet.size() \
		and _ground_feet[_scarf_landing_support_side].landing_promotion \
		and _ground_feet[_scarf_landing_support_side].anchored \
		and runner_body.scarf_glide_touchdown
	if not landing_support_active:
		_scarf_landing_support_side = -1
	var raw_wind_support := maxf(runner_body.wind_brace_weight, runner_body.wind_recoil_weight)
	var wind_support_requested := not landing_support_active and backflip_plant_weight <= 0.001 \
		and (raw_wind_support >= WIND_SUPPORT_WEIGHT_THRESHOLD or wind_pose_recoil_blend >= 0.18)
	if landing_support_active:
		# The first landing shoe owns its strike; wind brace may choose a support
		# after that shoe reaches toe-off and releases its anchor.
		_wind_support_side = -1
	if wind_support_requested and _wind_support_side < 0:
		_wind_support_side = _choose_wind_support_side(phase, gait_weight, contact_duration)
		_ground_feet[_wind_support_side].blocked_until_swing = false
		if not _ground_feet[_wind_support_side].anchored:
			_capture_ground_foot(skel, _wind_support_side)

	for side in 2:
		var foot := _ground_feet[side]
		var adaptive_tap_support_contact := adaptive_tap_support_side == side
		var adaptive_turn_pivot_contact := adaptive_turn_step \
			and side == _adaptive_turn_step_pivot_side
		if foot.anchored and foot.support != null and not is_instance_valid(foot.support):
			_clear_ground_foot(side)
			foot = _ground_feet[side]
		var backflip_landing_contact := side == _rope_swing_landing_support_side \
			and backflip_plant_weight > 0.001
		if backflip_landing_contact and not foot.anchored:
			_capture_ground_foot(skel, side, false)
			foot = _ground_feet[side]

		# Curves show contact starting ~0.02 cycle before each measured strike.
		var strike_phase := ChibiAnimController.LEFT_STRIKE_PHASE if side == 0 else ChibiAnimController.RIGHT_STRIKE_PHASE
		var cycle_phase := fposmod(phase - strike_phase + 0.025, 1.0)
		var landing_contact_active := side == _scarf_landing_support_side \
			and foot.landing_promotion and runner_body.scarf_glide_touchdown
		# The chosen strike is already aligned in physics. It can plant before
		# AnimationTree presents its first gait sample at a lower render rate.
		var stance_active := (landing_contact_active or gait_weight > 0.04) \
			and contact_duration > 0.005 and cycle_phase < contact_duration
		foot.gait_contact_active = stance_active and not adaptive_idle_contact
		var landing_contact_weight := 0.0
		if landing_contact_active:
			if stance_active:
				foot.landing_promotion_elapsed += delta
				var stance_fraction := cycle_phase / contact_duration
				var time_ramp := smoothstep(
					0.0, SCARF_LANDING_CONTACT_RAMP, foot.landing_promotion_elapsed
				)
				# A faster gait needs to finish the plant before its earlier toe-off.
				var ramp := maxf(time_ramp, smoothstep(0.23, 0.50, stance_fraction))
				var toe_off := 1.0 - smoothstep(SCARF_LANDING_TOE_OFF_START, 1.0, stance_fraction)
				landing_contact_weight = lerpf(
					SCARF_LANDING_CONTACT_START_WEIGHT,
					SCARF_LANDING_CONTACT_FULL_WEIGHT,
					ramp
				) * toe_off
			else:
				# Normal stance teardown below drops the anchor at toe-off.
				foot.landing_promotion = false
				foot.landing_promotion_elapsed = 0.0
				_scarf_landing_support_side = -1
				landing_contact_active = false
		if landing_contact_active and foot.anchored and stance_active \
			and foot.landing_promotion_elapsed >= SCARF_LANDING_CONTACT_RAMP * 0.8:
			# Validate against the promoted load while the real IK weight ramps up.
			# A partial weight alone can make a reachable, early-strike ankle look too long.
			var sampled_weight := foot.weight
			foot.weight = SCARF_LANDING_CONTACT_FULL_WEIGHT
			var landing_reachable := _ground_foot_reachable(skel, side, foot)
			foot.weight = sampled_weight
			if not landing_reachable:
				_clear_ground_foot(side)
				_scarf_landing_support_side = -1
				landing_contact_active = false
				landing_contact_weight = 0.0
		var pivot_active := pivot_side == side and pivot_weight > 0.001
		if _wind_support_side == side and not wind_support_requested:
			if not stance_active and not pivot_active and foot.anchored and not foot.releasing:
				_start_ground_foot_release(side)
			_wind_support_side = -1
		var wind_support_active := wind_support_requested and _wind_support_side == side
		if not stance_active:
			foot.blocked_until_swing = false
		elif not foot.stance_was_active:
			foot.blocked_until_swing = false
		foot.stance_was_active = stance_active
		if foot.adaptive_brake_contact and not _adaptive_move_input_is_neutral():
			foot.adaptive_brake_contact = false
			foot.adaptive_brake_elapsed = 0.0
			if not stance_active and not pivot_active:
				_start_ground_foot_release(side)

		if foot.releasing:
			if wind_support_active and foot.anchored:
				foot.releasing = false
				foot.release_elapsed = 0.0
			else:
				var blocked := foot.blocked_until_swing and stance_active
				foot.release_elapsed += delta
				foot.weight = foot.release_start_weight * (1.0 - smoothstep(0.0, 0.055, foot.release_elapsed))
				if foot.weight <= 0.005:
					_clear_ground_foot(side)
					foot = _ground_feet[side]
					foot.blocked_until_swing = blocked
					foot.stance_was_active = stance_active
				if foot.releasing:
					continue

		wind_support_active = wind_support_requested and _wind_support_side == side
		var adaptive_brake_weight := 0.0
		if foot.adaptive_brake_contact:
			foot.adaptive_brake_elapsed += delta
			adaptive_brake_weight = smoothstep(
				0.0, ADAPTIVE_BRAKE_PLANT_RAMP, foot.adaptive_brake_elapsed
			)
		var wants_contact := pivot_active or stance_active or wind_support_active \
			or landing_contact_active or backflip_landing_contact or adaptive_idle_contact \
			or adaptive_turn_pivot_contact or adaptive_tap_support_contact \
			or foot.adaptive_brake_contact
		if not wants_contact:
			if foot.anchored:
				_clear_ground_foot(side)
			continue

		if wind_support_active and not foot.anchored and not foot.releasing:
			foot.blocked_until_swing = false
			_capture_ground_foot(skel, side)
			foot = _ground_feet[side]
		if not foot.anchored and not foot.blocked_until_swing and not wind_support_active:
			var idle_recenter_wait := _adaptive_idle_reposition_pending[side] \
				and gait_weight > ADAPTIVE_IDLE_RECENTER_GAIT_WEIGHT
			if not idle_recenter_wait:
				var planted_reposition_target := false
				if _adaptive_idle_reposition_pending[side] \
					and _adaptive_idle_reposition_target_valid[side]:
					_capture_ground_foot(
						skel, side, false,
						_adaptive_idle_reposition_targets[side], true
					)
					planted_reposition_target = foot.anchored \
						and _ground_foot_reachable(skel, side, foot, 1.0)
					if not planted_reposition_target:
						_clear_ground_foot(side)
						_capture_ground_foot(skel, side, false)
				else:
					_capture_ground_foot(skel, side)
				if foot.anchored and _adaptive_idle_reposition_pending[side]:
					_adaptive_idle_reposition_pending[side] = false
					_adaptive_idle_reposition_target_valid[side] = false
					_adaptive_idle_reposition_targets[side] = Vector3.ZERO
					if planted_reposition_target:
						_adaptive_idle_reposition_arrival[side] = true
						_adaptive_idle_reposition_elapsed[side] = 0.0

		if not foot.anchored:
			continue
		var stance_weight := _ground_stance_weight(cycle_phase, contact_duration) * gait_weight if stance_active else 0.0
		foot.weight = maxf(
			stance_weight,
			maxf(
				pivot_weight if pivot_active else 0.0,
				maxf(
					maxf(
						maxf(1.0 if wind_support_active else 0.0, landing_contact_weight),
						maxf(
							1.0 if adaptive_idle_contact else 0.0,
							maxf(
								1.0 if adaptive_turn_pivot_contact else 0.0,
								adaptive_brake_weight
							)
						)
					),
					backflip_plant_weight if backflip_landing_contact else 0.0
				)
			)
		)
		if adaptive_tap_support_contact:
			foot.weight = maxf(foot.weight, 1.0)
		if _adaptive_idle_reposition_arrival[side]:
			_adaptive_idle_reposition_elapsed[side] += maxf(delta, 0.0)
			var reposition_progress := clampf(
				_adaptive_idle_reposition_elapsed[side]
				/ ADAPTIVE_IDLE_REPOSITION_BLEND_DURATION,
				0.0, 1.0
			)
			foot.weight = smoothstep(0.0, 1.0, reposition_progress)
			if reposition_progress >= 1.0:
				_adaptive_idle_reposition_arrival[side] = false
				_adaptive_idle_reposition_elapsed[side] = 0.0
				foot.weight = 1.0
		if adaptive_idle_contact and not _adaptive_ducking():
			_align_adaptive_idle_foot(side)
		if pivot_active and foot.weight >= 0.80 and not _ground_foot_reachable(skel, side, foot):
			foot.blocked_until_swing = stance_active
			_start_ground_foot_release(side)


func reset_ground_contacts() -> void:
	if _ground_feet.size() != 2:
		_ground_feet = [GroundFootContact.new(), GroundFootContact.new()]
	_wind_support_side = -1
	_scarf_landing_support_side = -1
	for side in 2:
		_clear_ground_foot(side)
		_ground_actual_valid[side] = false
	_reset_adaptive_ground_pose()


func _choose_wind_support_side(phase: float, gait_weight: float, contact_duration: float) -> int:
	for side in 2:
		var foot := _ground_feet[side]
		if foot.planted and foot.weight >= 0.85:
			return side
	if absf(_ground_feet[0].weight - _ground_feet[1].weight) > 0.04:
		return 0 if _ground_feet[0].weight > _ground_feet[1].weight else 1
	var stance: Array[bool] = [false, false]
	if gait_weight > 0.04 and contact_duration > 0.005:
		for side in 2:
			var strike_phase := ChibiAnimController.LEFT_STRIKE_PHASE if side == 0 \
				else ChibiAnimController.RIGHT_STRIKE_PHASE
			var cycle_phase := fposmod(phase - strike_phase + 0.025, 1.0)
			stance[side] = cycle_phase < contact_duration
	if stance[0] != stance[1]:
		return 0 if stance[0] else 1
	return 0 if fposmod(phase, 1.0) < 0.5 else 1


## Minimal observable contact API for focused runtime drift sampling.
func is_ground_foot_planted(side: int) -> bool:
	if side < 0 or side >= _ground_feet.size():
		return false
	var foot := _ground_feet[side]
	if not foot.planted or not foot.anchored or foot.weight < 0.85 \
		or (foot.support != null and not is_instance_valid(foot.support)) \
		or not _ground_actual_valid[side]:
		return false
	return _ground_actual_sole_world[side].distance_to(foot.sole_world()) <= 0.025


func get_ground_sole_world(side: int) -> Vector3:
	if side < 0 or side >= _ground_feet.size() or not _ground_actual_valid[side]:
		return Vector3.ZERO
	var foot := _ground_feet[side]
	if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
		return Vector3.ZERO
	return _ground_actual_sole_world[side]


func get_ground_contact_target_world(side: int, missing: Vector3 = Vector3.ZERO) -> Vector3:
	if side < 0 or side >= _ground_feet.size():
		return missing
	var foot := _ground_feet[side]
	if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
		return missing
	return foot.sole_world()


func get_ground_foot_contact_normal_world(side: int) -> Vector3:
	if side < 0 or side >= _ground_feet.size():
		return Vector3.ZERO
	var foot := _ground_feet[side]
	if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
		return Vector3.ZERO
	return foot.normal_world()


## The current support IK blend for an accepted foot contact, before fully planted.
func get_ground_foot_contact_weight(side: int) -> float:
	if side < 0 or side >= _ground_feet.size():
		return 0.0
	var foot := _ground_feet[side]
	if not foot.anchored or foot.releasing \
		or (foot.support != null and not is_instance_valid(foot.support)):
		return 0.0
	return clampf(foot.weight, 0.0, 1.0)


## Read-only presentation telemetry. Side is 0 for left, 1 for right, -1 for none.
func get_adaptive_brake_pose_weight() -> float:
	return _adaptive_brake_pose_weight


func get_adaptive_stop_settle_weight() -> float:
	return _adaptive_stop_settle_weight


func get_adaptive_brake_support_side() -> int:
	return _adaptive_brake_support_side


func get_ground_press_contact(side: int) -> Dictionary:
	if side < 0 or side >= _ground_feet.size():
		return {}
	var foot := _ground_feet[side]
	if not _can_use_ground_contacts() or not foot.anchored or foot.releasing \
			or foot.weight < 0.3 or not _ground_actual_valid[side] or not is_instance_valid(foot.support) \
			or _ground_actual_sole_world[side].distance_squared_to(foot.sole_world()) > 0.002025:
		return {}
	return {"support": foot.support, "point": foot.sole_world(), "normal": foot.normal_world()}


func get_hand_press_contact(side: int) -> Dictionary:
	if _traversal_one_hand_catch_weight >= 0.5 \
		and side == 1 - _traversal_one_hand_catch_side:
		return {}
	if _ledge_weight < 0.5 or side < 0 or side >= _arms.size():
		return {}
	var arm := _arms[side]
	if not arm.active or arm.shimmy_reaching or not arm.grip.is_valid():
		return {}
	var grip := arm.grip
	var frame := grip.world_transform()
	# During a shimmy, the moving palm can lift away from its next grip target.
	if arm.wrist_world.distance_squared_to(frame.origin) > 0.0064:
		return {}
	return {"support": grip.support, "point": frame.origin, "normal": frame.basis.y}


func _adaptive_ground_profile_enabled() -> bool:
	return runner_body != null and runner_body.adaptive_grounded_movement


func _adaptive_facing_requested() -> bool:
	return runner_body != null and runner_body.chibi_input != null \
		and runner_body.chibi_input.is_adaptive_facing_active()


func _adaptive_ducking() -> bool:
	return runner_body != null and runner_body.is_adaptive_ducking()


func _adaptive_support_normal() -> Vector3:
	if runner_body != null and runner_body.is_on_floor():
		var normal := runner_body.get_floor_normal().normalized()
		if normal.length_squared() > 0.5:
			return normal
	return Vector3.UP


func get_adaptive_visual_forward() -> Vector3:
	if runner_body == null:
		return Vector3.ZERO
	var normal := _adaptive_support_normal()
	var actor_forward := (-runner_body.global_basis.z).slide(normal).normalized()
	if actor_forward.length_squared() <= 1e-8:
		return Vector3.ZERO
	return actor_forward.rotated(normal, _adaptive_facing_offset).slide(normal).normalized()


func _adaptive_relative_ground_velocity() -> Vector3:
	if runner_body == null:
		return Vector3.ZERO
	var relative_velocity := runner_body.get_real_velocity() - runner_body.get_platform_velocity()
	return relative_velocity.slide(_adaptive_support_normal())


func _adaptive_move_input_is_neutral() -> bool:
	return runner_body != null and runner_body.chibi_input != null \
		and runner_body.chibi_input.move_vec.length_squared() <= 0.0001


func _adaptive_brake_prep_requested() -> bool:
	if not _adaptive_ground_profile_enabled() or parkour_state != "Locomotion" \
		or runner_body == null or not runner_body.is_on_floor() \
		or not _adaptive_move_input_is_neutral():
		return false
	var speed := _adaptive_support_velocity.length()
	return speed >= ADAPTIVE_BRAKE_PREP_MIN_SPEED \
		and speed <= ADAPTIVE_BRAKE_PREP_MAX_SPEED \
		and _adaptive_braking_magnitude >= ADAPTIVE_BRAKE_ACCEL_START


func _find_adaptive_brake_support_side(skel: Skeleton3D, travel_direction: Vector3) -> int:
	if runner_body == null or travel_direction.length_squared() < 1e-8:
		return -1
	var normal := _adaptive_support_normal()
	var direction := travel_direction.slide(normal).normalized()
	var best_side := -1
	var best_forward := ADAPTIVE_BRAKE_LEAD_AHEAD_MIN
	for side in 2:
		var foot := _ground_feet[side]
		if not foot.anchored or foot.releasing or foot.weight < 0.06 \
			or not foot.gait_contact_active and not foot.adaptive_brake_contact \
			or (foot.support != null and not is_instance_valid(foot.support)):
			continue
		var brake_reach_budget := foot.adaptive_brake_reach_validated \
			and (foot.adaptive_brake_contact or foot.releasing)
		var reach_validated_during_ramp := foot.adaptive_brake_contact \
			and foot.adaptive_brake_reach_validated and foot.weight < 0.85
		if not reach_validated_during_ramp \
			and not _ground_foot_reachable_at_weight(
				skel, side, foot, 1.0,
				ADAPTIVE_BRAKE_PELVIS_REACH_MAX if brake_reach_budget
				else GROUND_PELVIS_COMPRESSION_MAX
			):
			continue
		var forward_distance := (foot.sole_world() - runner_body.global_position) \
			.slide(normal).dot(direction)
		if forward_distance <= best_forward:
			continue
		best_forward = forward_distance
		best_side = side
	return best_side


func _try_capture_adaptive_brake_foot(
	skel: Skeleton3D, travel_direction: Vector3, speed: float
) -> int:
	if runner_body == null or travel_direction.length_squared() < 1e-8:
		return -1
	var direction := travel_direction.normalized()
	var selected_side := -1
	var selected_forward := -INF
	var selected_sole := Vector3.ZERO
	for side in 2:
		var foot := _ground_feet[side]
		if foot.anchored or foot.releasing or foot.blocked_until_swing:
			continue
		var ankle_bone := _leg_bones[side][2]
		var ankle_world := skel.get_global_transform_interpolated() \
			* skel.get_bone_global_pose(ankle_bone)
		var sole_world := _raw_ground_sole_world(skel, side, ankle_world.origin, true)
		var forward_distance := (sole_world - runner_body.global_position).dot(direction)
		if forward_distance <= selected_forward:
			continue
		selected_side = side
		selected_forward = forward_distance
		selected_sole = sole_world
	if selected_side < 0:
		return -1

	var desired_lead := lerpf(
		0.10, 0.13,
		smoothstep(ADAPTIVE_BRAKE_PREP_MIN_SPEED, ADAPTIVE_BRAKE_PREP_MAX_SPEED, speed)
	)
	var lead_offset := clampf(
		desired_lead - selected_forward,
		-ADAPTIVE_BRAKE_LEAD_AHEAD_MIN,
		ADAPTIVE_BRAKE_LEAD_AHEAD_MAX
	)
	_capture_ground_foot(
		skel, selected_side, false, selected_sole + direction * lead_offset, true
	)
	var foot := _ground_feet[selected_side]
	if not foot.anchored:
		return -1
	var normal := _adaptive_support_normal()
	var forward_target := (foot.sole_world() - runner_body.global_position) \
		.slide(normal).dot(direction)
	var reachable := _ground_foot_reachable_at_weight(
		skel, selected_side, foot, 1.0, ADAPTIVE_BRAKE_PELVIS_REACH_MAX
	)
	if forward_target <= 0.025 or not reachable:
		_clear_ground_foot(selected_side)
		return -1
	foot.adaptive_brake_contact = true
	foot.adaptive_brake_elapsed = 0.0
	foot.adaptive_brake_reach_validated = true
	foot.weight = 0.0
	foot.planted = false
	foot.gait_contact_active = false
	_ground_actual_valid[selected_side] = false
	return selected_side


func _update_adaptive_brake_contact(
	skel: Skeleton3D, delta: float, adaptive_idle_support: bool
) -> void:
	if not _adaptive_ground_profile_enabled() or parkour_state != "Locomotion" \
		or runner_body == null or not runner_body.is_on_floor():
		for side in 2:
			var stale_foot := _ground_feet[side]
			if stale_foot.adaptive_brake_contact:
				stale_foot.adaptive_brake_contact = false
				stale_foot.adaptive_brake_reach_validated = false
				_start_ground_foot_release(side)
		return
	var speed := _adaptive_support_velocity.length()
	var neutral_input := _adaptive_move_input_is_neutral()
	var in_brake_window := neutral_input and _adaptive_braking_seen \
		and speed > ADAPTIVE_IDLE_FOOT_SPEED \
		and speed <= ADAPTIVE_BRAKE_PREP_MAX_SPEED + 0.35
	var waiting_for_idle_pair := neutral_input and adaptive_idle_support \
		and speed <= ADAPTIVE_IDLE_FOOT_SPEED
	for side in 2:
		var foot := _ground_feet[side]
		if not foot.adaptive_brake_contact:
			continue
		var brake_reach_budget := foot.adaptive_brake_reach_validated \
			and (foot.adaptive_brake_contact or foot.releasing)
		var reach_validated_during_ramp := foot.adaptive_brake_contact \
			and foot.adaptive_brake_reach_validated and foot.weight < 0.85
		var reachable := _ground_foot_reachable_at_weight(
			skel, side, foot, 1.0,
			ADAPTIVE_BRAKE_PELVIS_REACH_MAX if brake_reach_budget
			else GROUND_PELVIS_COMPRESSION_MAX
		)
		if foot.support != null and not is_instance_valid(foot.support) \
			or not reach_validated_during_ramp and not reachable:
			foot.adaptive_brake_contact = false
			_start_ground_foot_release(side)
			continue
		var other_foot := _ground_feet[1 - side]
		if waiting_for_idle_pair and other_foot.anchored and not other_foot.releasing:
			# The ordinary dual-idle contacts now own both shoes. Keep the front
			# anchor in place and hand off its hold without extending its contact.
			foot.adaptive_brake_contact = false
			foot.adaptive_brake_elapsed = 0.0
			foot.adaptive_brake_reach_validated = false
			continue
		if not neutral_input or not (in_brake_window or waiting_for_idle_pair) \
			or foot.adaptive_brake_elapsed >= ADAPTIVE_BRAKE_PLANT_MAX_AGE:
			foot.adaptive_brake_contact = false
			_start_ground_foot_release(side)

	if not _adaptive_brake_prep_requested():
		return
	var direction := _adaptive_support_velocity.normalized()
	if _find_adaptive_brake_support_side(skel, direction) >= 0:
		return
	for side in 2:
		if _ground_feet[side].adaptive_brake_contact:
			return
	_try_capture_adaptive_brake_foot(skel, direction, speed)


func _update_adaptive_stop_pose(delta: float) -> void:
	if not _adaptive_ground_profile_enabled() or parkour_state != "Locomotion" \
		or runner_body == null or not runner_body.is_on_floor():
		_adaptive_braking_magnitude = 0.0
		_adaptive_brake_pose_weight = 0.0
		_adaptive_brake_lean_weight = 0.0
		_adaptive_stop_settle_weight = 0.0
		_adaptive_stop_settle_elapsed = 0.0
		_adaptive_braking_seen = false
		_adaptive_brake_support_side = -1
		return

	var speed := _adaptive_support_velocity.length()
	var neutral_input := _adaptive_move_input_is_neutral()
	var opposing_acceleration := 0.0
	if speed > 1e-5:
		opposing_acceleration = maxf(
			0.0, -_adaptive_support_acceleration.dot(_adaptive_support_velocity / speed)
		)
	if neutral_input and speed > ADAPTIVE_IDLE_FOOT_SPEED \
		and opposing_acceleration >= ADAPTIVE_BRAKE_ACCEL_START:
		_adaptive_braking_seen = true
		_adaptive_stop_settle_elapsed = 0.0
		_adaptive_stop_settle_weight = 0.0

	var skel := get_skeleton()
	_adaptive_brake_support_side = -1
	if neutral_input and speed > ADAPTIVE_IDLE_FOOT_SPEED and skel != null:
		_adaptive_brake_support_side = _find_adaptive_brake_support_side(
			skel, _adaptive_support_velocity
		)
	var target_brake_weight := 0.0
	if _adaptive_brake_prep_requested() and _adaptive_brake_support_side >= 0:
		var support_weight := get_ground_foot_contact_weight(_adaptive_brake_support_side)
		var speed_weight := smoothstep(ADAPTIVE_IDLE_FOOT_SPEED, ADAPTIVE_BRAKE_PREP_MIN_SPEED, speed)
		var decel_weight := smoothstep(
			ADAPTIVE_BRAKE_ACCEL_START, ADAPTIVE_BRAKE_ACCEL_FULL,
			opposing_acceleration
		)
		target_brake_weight = decel_weight * speed_weight * support_weight
	var brake_blend := 1.0 - exp(-20.0 * maxf(delta, 0.0))
	_adaptive_brake_pose_weight = lerpf(
		_adaptive_brake_pose_weight, target_brake_weight, brake_blend
	)
	var lean_target := target_brake_weight
	if speed <= ADAPTIVE_IDLE_FOOT_SPEED and _adaptive_braking_seen:
		lean_target = 0.0
	var lean_blend_rate := 10.0 if lean_target <= 0.001 else 18.0
	_adaptive_brake_lean_weight = lerpf(
		_adaptive_brake_lean_weight, lean_target,
		1.0 - exp(-lean_blend_rate * maxf(delta, 0.0))
	)

	if not neutral_input:
		_adaptive_braking_seen = false
		_adaptive_stop_settle_elapsed = 0.0
		_adaptive_stop_settle_weight = 0.0
	elif _adaptive_stop_settle_elapsed > 0.0 and speed > ADAPTIVE_STOP_RESUME_SPEED:
		_adaptive_braking_seen = false
		_adaptive_stop_settle_elapsed = 0.0
		_adaptive_stop_settle_weight = 0.0
	elif speed <= ADAPTIVE_IDLE_FOOT_SPEED and _adaptive_braking_seen \
		and is_ground_foot_planted(0) and is_ground_foot_planted(1):
		_adaptive_stop_settle_elapsed += maxf(delta, 0.0)
		var settle_in := smoothstep(0.0, ADAPTIVE_STOP_SETTLE_RAMP, _adaptive_stop_settle_elapsed)
		var settle_out := 1.0 - smoothstep(
			ADAPTIVE_STOP_SETTLE_DURATION * 0.62,
			ADAPTIVE_STOP_SETTLE_DURATION,
			_adaptive_stop_settle_elapsed
		)
		_adaptive_stop_settle_weight = settle_in * settle_out
		if _adaptive_stop_settle_elapsed >= ADAPTIVE_STOP_SETTLE_DURATION:
			_adaptive_braking_seen = false
			_adaptive_stop_settle_weight = 0.0
	else:
		_adaptive_stop_settle_weight = 0.0


func _adaptive_camera_heading(normal: Vector3) -> Vector3:
	if runner_body != null and runner_body.camera_ctrl != null:
		var heading := runner_body.camera_ctrl.get_forward_xz().slide(normal)
		if heading.length_squared() > 1e-8:
			return heading.normalized()
	if runner_body != null:
		var forward := (-runner_body.global_basis.z).slide(normal)
		if forward.length_squared() > 1e-8:
			return forward.normalized()
	return Vector3.FORWARD


func _advance_adaptive_ground_pose(delta: float) -> void:
	if not _adaptive_ground_profile_enabled() or parkour_state != "Locomotion" \
		or runner_body == null or not runner_body.is_on_floor():
		_reset_adaptive_ground_pose()
		return

	var normal := _adaptive_support_normal()
	_adaptive_support_velocity = _adaptive_relative_ground_velocity()
	var raw_acceleration := Vector3.ZERO
	if _adaptive_previous_support_velocity_valid and delta > 1e-5:
		raw_acceleration = (_adaptive_support_velocity - _adaptive_previous_support_velocity) / delta
	_adaptive_previous_support_velocity = _adaptive_support_velocity
	_adaptive_previous_support_velocity_valid = true
	var acceleration_limit := 14.0
	if raw_acceleration.length() > acceleration_limit:
		raw_acceleration = raw_acceleration.normalized() * acceleration_limit
	var response := 1.0 - exp(-14.0 * maxf(delta, 0.0))
	_adaptive_support_acceleration = _adaptive_support_acceleration.lerp(raw_acceleration, response)
	var speed := _adaptive_support_velocity.length()
	var opposing_acceleration := 0.0
	if speed > 1e-5:
		opposing_acceleration = maxf(
			0.0, -_adaptive_support_acceleration.dot(_adaptive_support_velocity / speed)
		)
	_adaptive_braking_magnitude = lerpf(
		_adaptive_braking_magnitude, opposing_acceleration, response
	)
	_adaptive_ground_weight = lerpf(_adaptive_ground_weight, 1.0, 1.0 - exp(-16.0 * maxf(delta, 0.0)))
	_adaptive_duck_weight = lerpf(
		_adaptive_duck_weight, 1.0 if _adaptive_ducking() else 0.0,
		1.0 - exp(-18.0 * maxf(delta, 0.0))
	)
	_update_adaptive_stop_pose(delta)

	var target_offset := 0.0
	if _adaptive_facing_requested():
		var actor_forward := (-runner_body.global_basis.z).slide(normal).normalized()
		var camera_heading := _adaptive_camera_heading(normal)
		if actor_forward.length_squared() > 1e-8 and camera_heading.length_squared() > 1e-8:
			target_offset = actor_forward.signed_angle_to(camera_heading, normal)
	_adaptive_facing_offset = lerp_angle(
		_adaptive_facing_offset, target_offset,
		1.0 - exp(-ADAPTIVE_FACING_BLEND_RATE * maxf(delta, 0.0))
	)


func _reset_adaptive_ground_pose() -> void:
	_adaptive_ground_weight = 0.0
	_adaptive_facing_offset = 0.0
	_adaptive_duck_weight = 0.0
	_adaptive_idle_pelvis_reach = 0.0
	_adaptive_support_velocity = Vector3.ZERO
	_adaptive_support_acceleration = Vector3.ZERO
	_adaptive_previous_support_velocity = Vector3.ZERO
	_adaptive_previous_support_velocity_valid = false
	_adaptive_tap_support_side = -1
	_adaptive_tap_support_elapsed = 0.0
	_adaptive_tap_support_distance = 0.0
	_adaptive_tap_other_swing_seen = false
	_adaptive_tap_recenter_allowed = false
	_adaptive_tap_previous_support_side = -1
	_adaptive_tap_previous_direction = Vector3.ZERO
	_adaptive_tap_history_elapsed = 0.0
	_adaptive_tap_swing_release_side = -1
	_adaptive_was_idle_support = false
	for side in 2:
		_adaptive_idle_reposition_pending[side] = false
		_adaptive_idle_reposition_target_valid[side] = false
		_adaptive_idle_reposition_targets[side] = Vector3.ZERO
		_adaptive_idle_reposition_arrival[side] = false
		_adaptive_idle_reposition_elapsed[side] = 0.0
	_adaptive_braking_magnitude = 0.0
	_adaptive_brake_pose_weight = 0.0
	_adaptive_brake_lean_weight = 0.0
	_adaptive_brake_lean_right = Vector3.ZERO
	_adaptive_brake_pelvis_reach = 0.0
	_adaptive_stop_settle_weight = 0.0
	_adaptive_stop_settle_elapsed = 0.0
	_adaptive_braking_seen = false
	_adaptive_brake_support_side = -1
	_adaptive_crouch_support_offset = Vector3.ZERO
	_adaptive_turn_step_remaining = 0.0
	_adaptive_turn_step_cooldown = 0.0
	_adaptive_turn_step_pivot_side = -1
	_adaptive_duck_targets_valid = false


func _is_adaptive_idle_support() -> bool:
	if not _adaptive_ground_profile_enabled() \
		or parkour_state != "Locomotion" or runner_body == null or not runner_body.is_on_floor():
		return false
	return _adaptive_relative_ground_velocity().length() <= ADAPTIVE_IDLE_FOOT_SPEED


func _update_adaptive_tap_support(delta: float, adaptive_idle_support: bool) -> int:
	if not _adaptive_ground_profile_enabled() or parkour_state != "Locomotion" \
		or runner_body == null or not runner_body.is_on_floor() or _adaptive_ducking():
		_adaptive_tap_support_side = -1
		_adaptive_tap_support_elapsed = 0.0
		_adaptive_tap_support_distance = 0.0
		_adaptive_tap_other_swing_seen = false
		_adaptive_tap_recenter_allowed = false
		_adaptive_tap_previous_support_side = -1
		_adaptive_tap_previous_direction = Vector3.ZERO
		_adaptive_tap_history_elapsed = 0.0
		_adaptive_tap_swing_release_side = -1
		_adaptive_was_idle_support = false
		return -1
	if _adaptive_tap_previous_support_side >= 0:
		_adaptive_tap_history_elapsed += maxf(delta, 0.0)
		if _adaptive_tap_history_elapsed >= ADAPTIVE_TAP_STEP_HISTORY_DURATION:
			_adaptive_tap_previous_support_side = -1
			_adaptive_tap_previous_direction = Vector3.ZERO
			_adaptive_tap_history_elapsed = 0.0
	var travel := _adaptive_relative_ground_velocity()
	var speed := travel.length()
	if adaptive_idle_support:
		# Preserve the selected tap support through the handoff. The opposite shoe's
		# short takeoff release is allowed to finish before it catches the ground again.
		if _adaptive_tap_support_side >= 0:
			var prior_support := _ground_feet[_adaptive_tap_support_side]
			if prior_support.anchored:
				prior_support.releasing = false
				prior_support.release_elapsed = 0.0
		_adaptive_tap_support_side = -1
		_adaptive_tap_support_elapsed = 0.0
		_adaptive_tap_support_distance = 0.0
		_adaptive_tap_other_swing_seen = false
		_adaptive_was_idle_support = true
		return -1

	if _adaptive_was_idle_support:
		_adaptive_was_idle_support = false
		if speed > ADAPTIVE_IDLE_FOOT_SPEED:
			var direction := travel.normalized()
			var candidate_leads := [INF, INF]
			for side in 2:
				var candidate := _ground_feet[side]
				if not candidate.anchored or candidate.releasing or candidate.weight < 0.55 \
					or (candidate.support != null and not is_instance_valid(candidate.support)):
					continue
				candidate_leads[side] = (candidate.sole_world() - runner_body.global_position) \
					.slide(_adaptive_support_normal()).dot(direction)
			var has_recent_step := _adaptive_tap_previous_support_side >= 0 \
				and _adaptive_tap_previous_direction.length_squared() > 0.5
			var direction_similarity := direction.dot(_adaptive_tap_previous_direction) \
				if has_recent_step else 0.0
			if has_recent_step and direction_similarity >= 0.5:
				# On a quick same-way tap, keep the shoe that just advanced planted so
				# the rear shoe can make the next short step.
				var advanced_side := 1 - _adaptive_tap_previous_support_side
				if candidate_leads[advanced_side] != INF:
					_adaptive_tap_support_side = advanced_side
			elif has_recent_step and direction_similarity <= -0.5:
				# After reversing, pivot from the stable shoe closest to the hips.
				var centered_distance := INF
				for side in 2:
					if candidate_leads[side] == INF:
						continue
					var distance := absf(candidate_leads[side])
					if distance < centered_distance:
						centered_distance = distance
						_adaptive_tap_support_side = side
			if _adaptive_tap_support_side < 0:
				var trailing_distance := INF
				for side in 2:
					if candidate_leads[side] < trailing_distance:
						trailing_distance = candidate_leads[side]
						_adaptive_tap_support_side = side
			if _adaptive_tap_support_side >= 0:
				_adaptive_tap_other_swing_seen = not _ground_feet[1 - _adaptive_tap_support_side].anchored
				_adaptive_tap_recenter_allowed = true
				_adaptive_tap_previous_support_side = _adaptive_tap_support_side
				_adaptive_tap_previous_direction = direction
				_adaptive_tap_history_elapsed = 0.0
				var swing_side := 1 - _adaptive_tap_support_side
				var swing_foot := _ground_feet[swing_side]
				if swing_foot.anchored and swing_foot.weight >= 0.55 \
					and (swing_foot.support == null or is_instance_valid(swing_foot.support)):
					_adaptive_tap_swing_release_side = swing_side
					if not swing_foot.releasing:
						_start_ground_foot_release(swing_side)
			_adaptive_tap_support_elapsed = 0.0
			_adaptive_tap_support_distance = 0.0

	if _adaptive_tap_support_side < 0:
		return -1
	var support := _ground_feet[_adaptive_tap_support_side]
	if not support.anchored or support.releasing \
		or (support.support != null and not is_instance_valid(support.support)):
		_adaptive_tap_support_side = -1
		_adaptive_tap_support_elapsed = 0.0
		_adaptive_tap_support_distance = 0.0
		_adaptive_tap_other_swing_seen = false
		return -1
	var other := _ground_feet[1 - _adaptive_tap_support_side]
	if not other.anchored or other.releasing:
		_adaptive_tap_other_swing_seen = true
	var other_caught := _adaptive_tap_other_swing_seen and other.anchored \
		and other.planted and not other.releasing \
		and other.weight >= 0.85 \
		and (other.support == null or is_instance_valid(other.support))
	_adaptive_tap_support_elapsed += maxf(delta, 0.0)
	_adaptive_tap_support_distance += speed * maxf(delta, 0.0)
	if other_caught or speed >= ADAPTIVE_TAP_SUPPORT_MAX_SPEED \
		or _adaptive_tap_support_distance >= ADAPTIVE_TAP_SUPPORT_MAX_DISTANCE \
		or _adaptive_tap_support_elapsed >= ADAPTIVE_TAP_SUPPORT_MAX_DURATION:
		if speed >= ADAPTIVE_TAP_SUPPORT_MAX_SPEED:
			_adaptive_tap_recenter_allowed = false
		_start_ground_foot_release(_adaptive_tap_support_side)
		_adaptive_tap_support_side = -1
		_adaptive_tap_support_elapsed = 0.0
		_adaptive_tap_support_distance = 0.0
		_adaptive_tap_other_swing_seen = false
		return -1
	return _adaptive_tap_support_side


func _align_adaptive_idle_foot(side: int) -> void:
	if side < 0 or side >= _ground_feet.size() or runner_body == null:
		return
	var foot := _ground_feet[side]
	if not foot.anchored or foot.releasing \
		or (foot.support != null and not is_instance_valid(foot.support)):
		return
	var normal := foot.normal_world().normalized()
	if normal.length_squared() < 0.5:
		return
	var forward := (-runner_body.global_basis.z).slide(normal).normalized()
	if forward.length_squared() < 1e-8:
		forward = foot.foot_basis_world().z.slide(normal).normalized()
	if forward.length_squared() < 1e-8:
		return
	# Preserve a small, mirrored toe-out angle while keeping each shoe aligned to
	# its own support normal. The captured ankle-to-sole vector is expressed in
	# the old ankle frame, then carried into the new flat shoe frame.
	var side_sign := -1.0 if side == 0 else 1.0
	var toe_forward := forward.rotated(normal, -side_sign * deg_to_rad(5.0)).normalized()
	var shoe_basis := TwoBoneIK.basis_from_forward_up(toe_forward, normal)
	var ankle_basis := (shoe_basis * _balance_shoe_rest_basis[side].inverse()).orthonormalized()
	var old_ankle_basis := foot.foot_basis_world()
	var old_ankle_to_sole := foot.ankle_to_sole_world()
	var local_ankle_to_sole := old_ankle_basis.inverse() * old_ankle_to_sole
	var aligned_ankle_to_sole := ankle_basis * local_ankle_to_sole
	if is_instance_valid(foot.support):
		var support_basis := foot.support.global_transform.basis
		foot.local_foot_basis = (support_basis.inverse() * ankle_basis).orthonormalized()
		foot.local_ankle_to_sole = support_basis.inverse() * aligned_ankle_to_sole
	else:
		foot.world_foot_basis = ankle_basis
		foot.world_ankle_to_sole = aligned_ankle_to_sole


func _prepare_adaptive_idle_recenter() -> void:
	if runner_body == null or not _adaptive_tap_recenter_allowed \
		or _adaptive_brake_pose_weight > 0.05 or _adaptive_brake_lean_weight > 0.05 \
		or _adaptive_stop_settle_weight > 0.01:
		return
	for side in 2:
		if _adaptive_idle_reposition_pending[side] or _adaptive_idle_reposition_arrival[side] \
			or _ground_feet[side].adaptive_brake_contact:
			return
	var outlier_side := -1
	var reposition_target := Vector3.ZERO
	var reposition_target_valid := false
	var outlier_distance := ADAPTIVE_IDLE_RECENTER_DISTANCE
	for side in 2:
		var foot := _ground_feet[side]
		if not foot.anchored or foot.releasing or foot.weight < 0.85 \
			or (foot.support != null and not is_instance_valid(foot.support)):
			continue
		var normal := foot.normal_world().normalized()
		if normal.dot(Vector3.UP) < 0.995:
			continue
		var offset := (foot.sole_world() - runner_body.global_position).slide(normal)
		var distance := offset.length()
		if distance > outlier_distance:
			outlier_distance = distance
			outlier_side = side
	if outlier_side < 0:
		var left := _ground_feet[0]
		var right := _ground_feet[1]
		var both_flat_contacts := left.anchored and right.anchored \
			and not left.releasing and not right.releasing \
			and left.weight >= 0.85 and right.weight >= 0.85 \
			and (left.support == null or is_instance_valid(left.support)) \
			and (right.support == null or is_instance_valid(right.support))
		if both_flat_contacts:
			var left_normal := left.normal_world().normalized()
			var right_normal := right.normal_world().normalized()
			if left_normal.dot(Vector3.UP) >= 0.995 and right_normal.dot(Vector3.UP) >= 0.995:
				var lateral := runner_body.global_basis.x.slide(left_normal).normalized()
				var left_lateral := (left.sole_world() - runner_body.global_position).dot(lateral)
				var right_lateral := (right.sole_world() - runner_body.global_position).dot(lateral)
				var stance_width := right_lateral - left_lateral
				if stance_width < ADAPTIVE_IDLE_MIN_LATERAL_WIDTH:
					var left_error := absf(left_lateral + ADAPTIVE_IDLE_REPOSITION_HALF_WIDTH)
					var right_error := absf(right_lateral - ADAPTIVE_IDLE_REPOSITION_HALF_WIDTH)
					var left_move_score := left_error if right.planted else -INF
					var right_move_score := right_error if left.planted else -INF
					if left_move_score >= right_move_score and left_move_score >= 0.0:
						outlier_side = 0
					elif right_move_score >= 0.0:
						outlier_side = 1
					if outlier_side >= 0:
						var normal := left_normal if outlier_side == 0 else right_normal
						var actor_right := runner_body.global_basis.x.slide(normal).normalized()
						var actor_forward := (-runner_body.global_basis.z).slide(normal).normalized()
						var side_sign := -1.0 if outlier_side == 0 else 1.0
						reposition_target = runner_body.global_position \
							+ actor_right * side_sign * ADAPTIVE_IDLE_REPOSITION_HALF_WIDTH \
							+ actor_forward * ADAPTIVE_IDLE_REPOSITION_FORWARD
						reposition_target_valid = true
	if outlier_side < 0:
		return
	var other := _ground_feet[1 - outlier_side]
	if not other.anchored or other.releasing or not other.planted or other.weight < 0.85 \
		or (other.support != null and not is_instance_valid(other.support)):
		return
	_adaptive_idle_reposition_pending[outlier_side] = true
	_adaptive_idle_reposition_target_valid[outlier_side] = reposition_target_valid
	_adaptive_idle_reposition_targets[outlier_side] = reposition_target
	_start_ground_foot_release(outlier_side)


func _advance_adaptive_turn_step(delta: float, idle_facing: bool) -> bool:
	if not idle_facing or runner_body == null or runner_body.anim_ctrl == null:
		_adaptive_turn_step_remaining = 0.0
		_adaptive_turn_step_pivot_side = -1
		return false
	_adaptive_turn_step_cooldown = maxf(0.0, _adaptive_turn_step_cooldown - delta)
	var normal := _adaptive_support_normal()
	var actor_forward := (-runner_body.global_basis.z).slide(normal).normalized()
	var target_forward := _adaptive_camera_heading(normal)
	var current_forward := actor_forward.rotated(normal, _adaptive_facing_offset).slide(normal).normalized()
	if actor_forward.length_squared() < 1e-8 or target_forward.length_squared() < 1e-8:
		return false
	var heading_error := current_forward.signed_angle_to(target_forward, normal)
	if _adaptive_turn_step_remaining > 0.0:
		if absf(rad_to_deg(heading_error)) <= ADAPTIVE_FACING_TURN_SETTLE_DEG:
			_adaptive_turn_step_remaining = 0.0
			_adaptive_turn_step_pivot_side = -1
			return false
		runner_body.anim_ctrl.advance_adaptive_turn_step(delta)
		_adaptive_turn_step_remaining = maxf(0.0, _adaptive_turn_step_remaining - delta)
		return _adaptive_turn_step_remaining > 0.0
	if _adaptive_turn_step_cooldown <= 0.0 \
		and absf(rad_to_deg(heading_error)) >= ADAPTIVE_FACING_TURN_ENTRY_DEG:
		_adaptive_turn_step_remaining = ADAPTIVE_TURN_STEP_DURATION
		_adaptive_turn_step_cooldown = ADAPTIVE_TURN_STEP_DURATION + 0.18
		_adaptive_turn_step_pivot_side = 1 if heading_error > 0.0 else 0
		runner_body.anim_ctrl.align_ground_strike(_adaptive_turn_step_pivot_side)
		runner_body.anim_ctrl.advance_adaptive_turn_step(delta)
		_adaptive_turn_step_remaining = maxf(0.0, _adaptive_turn_step_remaining - delta)
		return _adaptive_turn_step_remaining > 0.0
	return false


func _apply_adaptive_ground_pose(skel: Skeleton3D) -> void:
	if runner_body == null or _adaptive_ground_weight <= 0.001:
		return
	var normal := _adaptive_support_normal()
	var facing := (-runner_body.global_basis.z).slide(normal).normalized()
	if facing.length_squared() < 1e-8:
		return
	var yaw := _adaptive_facing_offset * _adaptive_ground_weight
	if _root_bone >= 0 and absf(yaw) > 0.0005:
		var root_pose := skel.get_bone_global_pose(_root_bone)
		var pivot := skel.get_bone_global_pose(_pelvis_bone).origin if _pelvis_bone >= 0 else root_pose.origin
		var skeleton_up := skel.global_basis.orthonormalized().inverse() * normal
		if skeleton_up.length_squared() > 1e-8:
			var turn := Basis(skeleton_up.normalized(), yaw)
			root_pose.origin = pivot + turn * (root_pose.origin - pivot)
			root_pose.basis = (turn * root_pose.basis).orthonormalized()
			skel.set_bone_global_pose(_root_bone, root_pose)

	var visual_forward := facing.rotated(normal, yaw).slide(normal).normalized()
	var visual_right := visual_forward.cross(normal).normalized()
	var speed := _adaptive_support_velocity.length()
	var forward_load := clampf(_adaptive_support_acceleration.dot(visual_forward) / 9.0, -1.0, 1.0)
	var side_load := clampf(_adaptive_support_acceleration.dot(visual_right) / 9.0, -1.0, 1.0)
	var lateral_travel := clampf(
		_adaptive_support_velocity.dot(visual_right) / maxf(speed, 0.25), -1.0, 1.0
	)
	var grounded_weight := _adaptive_ground_weight
	var duck_contact_weight := _adaptive_duck_weight * grounded_weight
	_adaptive_duck_targets_valid = duck_contact_weight > 0.01
	if _adaptive_duck_targets_valid:
		var skel_world := skel.get_global_transform_interpolated()
		for side in 2:
			var ankle_bone := _leg_bones[side][2]
			var ankle_world := skel_world * skel.get_bone_global_pose(ankle_bone)
			_adaptive_duck_ankle_targets[side] = ankle_world
			_adaptive_duck_sole_targets[side] = _raw_ground_sole_world(skel, side, ankle_world.origin, true)
	var pitch := deg_to_rad(8.0) * forward_load * grounded_weight
	var roll := deg_to_rad(5.0) * side_load * grounded_weight
	var travel_twist := deg_to_rad(9.0) * lateral_travel \
		* smoothstep(0.15, 1.4, speed) * grounded_weight
	var crouch_clip_weight := 0.0
	if runner_body.anim_ctrl != null:
		var clip_state: Dictionary = runner_body.anim_ctrl.get_adaptive_crouch_clip_state()
		crouch_clip_weight = clampf(float(clip_state.get("blend_weight", 0.0)), 0.0, 1.0)
	# The authored crouch layer already supplies its pelvis and knee fold. Fade the
	# corresponding procedural fold as it enters so the two poses do not stack.
	var duck_pose_weight := duck_contact_weight * (1.0 - crouch_clip_weight)
	var duck_motion_weight := duck_pose_weight * smoothstep(0.20, 1.40, speed)
	var settle_weight := _adaptive_stop_settle_weight * grounded_weight
	if _pelvis_bone >= 0:
		var pelvis := skel.get_bone_pose(_pelvis_bone)
		var pelvis_down := skel.global_basis.orthonormalized().inverse() * (-normal * ADAPTIVE_DUCK_PELVIS_DROP)
		var settle_down := skel.global_basis.orthonormalized().inverse() * (-normal * 0.012)
		pelvis.origin += pelvis_down * duck_pose_weight + settle_down * settle_weight
		pelvis.basis = (
			pelvis.basis
			* Basis(Vector3.RIGHT, -pitch * 0.38 + deg_to_rad(10.0) * duck_pose_weight)
			* Basis(Vector3.FORWARD, roll * 0.45)
		).orthonormalized()
		skel.set_bone_pose(_pelvis_bone, pelvis)
	if _spine_bone >= 0:
		var spine := skel.get_bone_pose(_spine_bone)
		spine.basis = (
			spine.basis
			* Basis(Vector3.RIGHT, -pitch * 0.50 + deg_to_rad(ADAPTIVE_DUCK_SPINE_PITCH_DEG) * duck_pose_weight)
			* Basis(Vector3.UP, travel_twist)
			* Basis(Vector3.FORWARD, roll * 0.70)
		).orthonormalized()
		skel.set_bone_pose(_spine_bone, spine)
	for side in 2:
		var leg_bones := _leg_bones[side]
		var thigh := skel.get_bone_pose(leg_bones[0])
		thigh.basis = (
			thigh.basis * Basis(Vector3.RIGHT, deg_to_rad(8.0) * duck_pose_weight)
		).orthonormalized()
		skel.set_bone_pose(leg_bones[0], thigh)
		var calf := skel.get_bone_pose(leg_bones[1])
		calf.basis = (
			calf.basis * Basis(
				Vector3.RIGHT,
				-deg_to_rad(ADAPTIVE_DUCK_KNEE_BEND_DEG) * duck_pose_weight
				- deg_to_rad(4.0) * settle_weight
			)
		).orthonormalized()
		skel.set_bone_pose(leg_bones[1], calf)
	if _neck_bone >= 0:
		var neck := skel.get_bone_pose(_neck_bone)
		neck.basis = (neck.basis * Basis(Vector3.RIGHT, -deg_to_rad(5.0) * duck_pose_weight)).orthonormalized()
		skel.set_bone_pose(_neck_bone, neck)
	if _head_bone >= 0 and crouch_clip_weight > 0.001:
		var head := skel.get_bone_global_pose(_head_bone)
		head.origin += skel.global_basis.orthonormalized().inverse() \
			* (-normal * ADAPTIVE_CROUCH_HEAD_TUCK * crouch_clip_weight)
		skel.set_bone_global_pose(_head_bone, head)
	for side in 2:
		var clavicle := _clavicle_bones[side]
		if clavicle < 0:
			continue
		var sign_side := -1.0 if side == 0 else 1.0
		var shoulder := skel.get_bone_pose(clavicle)
		shoulder.basis = (
			shoulder.basis
			* Basis(Vector3.RIGHT, pitch * 0.18 + deg_to_rad(5.0) * duck_pose_weight)
			* Basis(Vector3.FORWARD, -sign_side * side_load * deg_to_rad(3.5) * grounded_weight)
		).orthonormalized()
		skel.set_bone_pose(clavicle, shoulder)
	_apply_adaptive_motion_body_pose(skel, normal, duck_motion_weight)


func _apply_adaptive_motion_body_pose(
	skel: Skeleton3D, support_normal: Vector3, duck_motion_weight: float
) -> void:
	if runner_body == null:
		return
	var support_total := 0.0
	var support_offset_target := Vector3.ZERO
	for side in 2:
		var foot := _ground_feet[side]
		if not foot.anchored or foot.releasing or foot.weight <= 0.12 \
			or (foot.support != null and not is_instance_valid(foot.support)):
			continue
		var contact_weight := clampf(foot.weight, 0.0, 1.0)
		support_offset_target += (
			foot.sole_world() - runner_body.global_position
		).slide(support_normal) * contact_weight
		support_total += contact_weight
	if support_total > 0.001:
		support_offset_target /= support_total
		support_offset_target *= duck_motion_weight * clampf(support_total, 0.0, 1.0)
	var transfer_blend := 1.0 - exp(-18.0 * maxf(_adaptive_modifier_delta, 0.0))
	_adaptive_crouch_support_offset = _adaptive_crouch_support_offset.lerp(
		support_offset_target, transfer_blend
	)
	var skeleton_basis := skel.global_basis.orthonormalized()
	var transfer := _adaptive_crouch_support_offset.limit_length(0.18)
	if _pelvis_bone >= 0 and transfer.length_squared() > 1e-7:
		var pelvis := skel.get_bone_global_pose(_pelvis_bone)
		pelvis.origin += skeleton_basis.inverse() * transfer * 0.16
		skel.set_bone_global_pose(_pelvis_bone, pelvis)

	var travel := _adaptive_support_velocity.slide(support_normal)
	var skeleton_right := Vector3.ZERO
	if travel.length_squared() > 1e-8:
		var world_right := travel.normalized().cross(support_normal).normalized()
		if world_right.length_squared() > 1e-8:
			_adaptive_brake_lean_right = world_right
	if _adaptive_brake_lean_right.length_squared() > 1e-8:
		var cached_right := _adaptive_brake_lean_right.slide(support_normal).normalized()
		if cached_right.length_squared() > 1e-8:
			skeleton_right = (skeleton_basis.inverse() * cached_right).normalized()
	var braking_weight := _adaptive_brake_lean_weight
	if skeleton_right.length_squared() > 1e-8:
		var lean_angle := -deg_to_rad(4.0) * duck_motion_weight \
			+ deg_to_rad(6.0) * braking_weight
		if _spine_bone >= 0 and absf(lean_angle) > 0.001:
			var spine := skel.get_bone_global_pose(_spine_bone)
			spine.basis = (Basis(skeleton_right, lean_angle) * spine.basis).orthonormalized()
			skel.set_bone_global_pose(_spine_bone, spine)

	if _spine_bone >= 0 and transfer.length_squared() > 1e-7:
		var support_axis_world := support_normal.cross(transfer.normalized()).normalized()
		var support_axis := (skeleton_basis.inverse() * support_axis_world).normalized()
		var support_angle := deg_to_rad(3.0) * clampf(transfer.length() / 0.18, 0.0, 1.0)
		var spine := skel.get_bone_global_pose(_spine_bone)
		spine.basis = (Basis(support_axis, support_angle) * spine.basis).orthonormalized()
		skel.set_bone_global_pose(_spine_bone, spine)

	if braking_weight > 0.001 and _adaptive_brake_support_side >= 0 \
		and _adaptive_brake_support_side < _ground_feet.size() and _pelvis_bone >= 0:
		var support_point := _ground_feet[_adaptive_brake_support_side].sole_world()
		var toward_support := (support_point - runner_body.global_position).slide(support_normal)
		var pelvis := skel.get_bone_global_pose(_pelvis_bone)
		pelvis.origin += skeleton_basis.inverse() * toward_support * (0.16 * braking_weight)
		skel.set_bone_global_pose(_pelvis_bone, pelvis)

	var arm_forward := deg_to_rad(5.0) * duck_motion_weight \
		+ deg_to_rad(7.0) * braking_weight
	if arm_forward <= 0.001 or skeleton_right.length_squared() <= 1e-8:
		return
	for side in _arms.size():
		var arm := _arms[side]
		for segment in 2:
			var bone := arm.bones[segment]
			if bone < 0:
				continue
			var pose := skel.get_bone_global_pose(bone)
			var segment_weight := 0.70 if segment == 0 else 0.30
			pose.basis = (
				Basis(skeleton_right, arm_forward * segment_weight) * pose.basis
			).orthonormalized()
			skel.set_bone_global_pose(bone, pose)


func _apply_adaptive_duck_leg_ik(skel: Skeleton3D) -> void:
	if runner_body == null or not _adaptive_duck_targets_valid \
		or _adaptive_duck_weight <= 0.01 or parkour_state != "Locomotion":
		return
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inverse := skel_world.affine_inverse()
	var actor_basis := runner_body.get_global_transform_interpolated().basis.orthonormalized()
	var support_normal := _adaptive_support_normal()
	var duck_weight := clampf(_adaptive_duck_weight * _adaptive_ground_weight, 0.0, 1.0)
	var swing_pose_weight := smoothstep(0.0, 0.85, _adaptive_duck_weight)
	var travel := _adaptive_support_velocity.slide(support_normal)
	var travel_speed := travel.length()
	var travel_direction := travel.normalized() if travel_speed > 0.15 else Vector3.ZERO
	if travel_direction.length_squared() < 1e-8:
		travel_direction = (-actor_basis.z).slide(support_normal).normalized()
	var swing_lead := Vector3.ZERO
	if travel_speed > 0.15:
		swing_lead = travel_direction * (
			0.075 * smoothstep(0.20, 1.40, travel_speed)
		)
	for side in 2:
		var foot := _ground_feet[side]
		# The shared ground-contact pass owns every anchored shoe, including its
		# weighted release. Duck IK only shapes a genuinely free swing leg.
		if foot.anchored:
			continue
		var bones := _leg_bones[side]
		var chain: Array[Transform3D] = []
		for bone in bones:
			chain.append(skel_world * skel.get_bone_global_pose(bone))
		var target_ankle: Transform3D = _adaptive_duck_ankle_targets[side]
		target_ankle.origin += swing_lead
		var first_hit := _raycast_adaptive_duck_swing_ground(
			_adaptive_duck_target_sole_world(side, target_ankle)
		)
		var contact_normal := support_normal
		if not first_hit.is_empty():
			contact_normal = (first_hit["normal"] as Vector3).normalized()
		target_ankle = _limit_adaptive_duck_swing_ankle_tilt(
			side, target_ankle, contact_normal, travel_direction
		)
		# Apply position limits after rotation because the foot's ankle-to-sole
		# offset changes when its pitch or roll changes.
		var constrained_target := _limit_adaptive_duck_swing_position(
			side, target_ankle, support_normal, travel_direction
		)
		target_ankle = constrained_target["ankle"] as Transform3D
		contact_normal = constrained_target["normal"] as Vector3

		target_ankle = _limit_adaptive_duck_swing_knee_flexion(
			side, chain, target_ankle, contact_normal, travel_direction
		)
		var side_sign := -1.0 if side == 0 else 1.0
		var pole_world := (-contact_normal + actor_basis.x * side_sign * 0.06).normalized()
		var solved := TwoBoneIK.solve_chain(
			chain[0], chain[1], chain[2], target_ankle.origin, pole_world,
			true, GROUND_LEG_PROTRACTION_MAX
		)
		var solved_knee_height := ((solved["lower"] as Transform3D).origin \
			- (solved["upper"] as Transform3D).origin).dot(contact_normal)
		if solved_knee_height > -0.01:
			for pole_depth in [0.15, -0.15, -0.45]:
				var lower_knee_pole := (actor_basis \
					* Vector3(side_sign * 0.14, -1.0, pole_depth)).normalized()
				var lower_knee_solve := TwoBoneIK.solve_chain(
					chain[0], chain[1], chain[2], target_ankle.origin, lower_knee_pole,
					true, GROUND_LEG_PROTRACTION_MAX
				)
				var lower_knee_height := ((lower_knee_solve["lower"] as Transform3D).origin \
					- (lower_knee_solve["upper"] as Transform3D).origin).dot(contact_normal)
				if lower_knee_height < solved_knee_height:
					solved = lower_knee_solve
					solved_knee_height = lower_knee_height
		var upper := _blend_world_pose(chain[0], solved["upper"] as Transform3D, swing_pose_weight)
		var lower := _blend_world_pose(chain[1], solved["lower"] as Transform3D, swing_pose_weight)
		var ankle := _blend_world_pose(chain[2], solved["tip"] as Transform3D, swing_pose_weight)
		ankle.basis = Basis(chain[2].basis.get_rotation_quaternion().slerp(
			target_ankle.basis.get_rotation_quaternion(), swing_pose_weight
		)).orthonormalized()
		skel.set_bone_global_pose(bones[0], skel_inverse * upper)
		skel.set_bone_global_pose(bones[1], skel_inverse * lower)
		skel.set_bone_global_pose(bones[2], skel_inverse * ankle)


func _adaptive_duck_target_sole_world(side: int, ankle_world: Transform3D) -> Vector3:
	var captured_ankle := _adaptive_duck_ankle_targets[side]
	var captured_basis := captured_ankle.basis.orthonormalized()
	var sole_offset_local := captured_basis.inverse() \
		* (_adaptive_duck_sole_targets[side] - captured_ankle.origin)
	return ankle_world.origin + ankle_world.basis.orthonormalized() * sole_offset_local


func _raycast_adaptive_duck_swing_ground(point: Vector3) -> Dictionary:
	if runner_body == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.12,
		point - Vector3.UP * ADAPTIVE_DUCK_SWING_GROUND_RAY_DEPTH,
		1,
		[runner_body.get_rid()]
	)
	query.collide_with_areas = false
	var hit := runner_body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var normal := (hit["normal"] as Vector3).normalized()
	if normal.dot(Vector3.UP) < cos(runner_body.floor_max_angle):
		return {}
	return hit


func _limit_adaptive_duck_swing_position(
	side: int,
	ankle_world: Transform3D,
	fallback_normal: Vector3,
	travel_direction: Vector3
) -> Dictionary:
	if runner_body == null:
		return {"ankle": ankle_world, "normal": fallback_normal}
	var normal := fallback_normal.normalized()
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var sole := _adaptive_duck_target_sole_world(side, ankle_world)
	var rendered_runner_origin := runner_body.get_global_transform_interpolated().origin
	var reach := (sole - rendered_runner_origin).slide(normal).dot(travel_direction)
	var bounded_reach := clampf(
		reach,
		-ADAPTIVE_DUCK_SWING_REACH_BACK_MAX,
		ADAPTIVE_DUCK_SWING_REACH_FORWARD_MAX
	)
	if not is_equal_approx(reach, bounded_reach):
		ankle_world.origin += travel_direction * (bounded_reach - reach)
	sole = _adaptive_duck_target_sole_world(side, ankle_world)
	var hit := _raycast_adaptive_duck_swing_ground(sole)
	if hit.is_empty():
		return {"ankle": ankle_world, "normal": normal}
	normal = (hit["normal"] as Vector3).normalized()
	var clearance := (sole - (hit["position"] as Vector3)).dot(normal)
	var bounded_clearance := clampf(
		clearance,
		ADAPTIVE_DUCK_SWING_CLEARANCE_MIN,
		ADAPTIVE_DUCK_SWING_CLEARANCE_MAX
	)
	if not is_equal_approx(clearance, bounded_clearance):
		ankle_world.origin += normal * (bounded_clearance - clearance)
	return {"ankle": ankle_world, "normal": normal}


func _limit_adaptive_duck_swing_ankle_tilt(
	side: int,
	ankle_world: Transform3D,
	support_normal: Vector3,
	travel_direction: Vector3
) -> Transform3D:
	if side < 0 or side >= _balance_shoe_rest_basis.size():
		return ankle_world
	var normal := support_normal.normalized()
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var shoe_rest_basis := _balance_shoe_rest_basis[side].orthonormalized()
	var shoe_basis := (ankle_world.basis.orthonormalized() * shoe_rest_basis).orthonormalized()
	var toe_forward := (-shoe_basis.z).slide(normal).normalized()
	if toe_forward.length_squared() < 1e-8:
		toe_forward = travel_direction.slide(normal).normalized()
	if toe_forward.length_squared() < 1e-8 and runner_body != null:
		toe_forward = (-runner_body.global_basis.z).slide(normal).normalized()
	if toe_forward.length_squared() < 1e-8:
		return ankle_world
	var support_basis := TwoBoneIK.basis_from_forward_up(toe_forward, normal)
	var max_tilt := deg_to_rad(ADAPTIVE_DUCK_SWING_ANKLE_TILT_MAX_DEG - 2.0)
	var support_q := support_basis.get_rotation_quaternion()
	for _attempt in 3:
		var sole_up := shoe_basis.y.normalized()
		var sole_forward := -shoe_basis.z.normalized()
		var sole_right := shoe_basis.x.normalized()
		var pitch := absf(atan2(sole_forward.dot(normal), sole_up.dot(normal)))
		var roll := absf(atan2(sole_right.dot(normal), sole_up.dot(normal)))
		var weight := 1.0
		if pitch > max_tilt:
			weight = minf(weight, max_tilt / pitch)
		if roll > max_tilt:
			weight = minf(weight, max_tilt / roll)
		if weight >= 0.999:
			break
		var animated_q := shoe_basis.get_rotation_quaternion()
		shoe_basis = Basis(support_q.slerp(animated_q, weight)).orthonormalized()
	ankle_world.basis = (shoe_basis * shoe_rest_basis.inverse()).orthonormalized()
	return ankle_world


func _limit_adaptive_duck_swing_knee_flexion(
	side: int,
	chain: Array[Transform3D],
	ankle_world: Transform3D,
	support_normal: Vector3,
	travel_direction: Vector3
) -> Transform3D:
	if side < 0 or side >= _leg_bones.size() or chain.size() < 3:
		return ankle_world
	var upper_length := chain[0].origin.distance_to(chain[1].origin)
	var lower_length := chain[1].origin.distance_to(chain[2].origin)
	if upper_length <= 0.001 or lower_length <= 0.001:
		return ankle_world
	var minimum_internal_angle := deg_to_rad(180.0 - ADAPTIVE_DUCK_SWING_MAX_KNEE_FLEXION_DEG)
	var minimum_reach_squared := upper_length * upper_length + lower_length * lower_length \
		- 2.0 * upper_length * lower_length * cos(minimum_internal_angle)
	var minimum_reach := sqrt(maxf(0.0, minimum_reach_squared))
	var hip := chain[0].origin
	var hip_to_ankle := ankle_world.origin - hip
	var current_reach := hip_to_ankle.length()
	if current_reach >= minimum_reach or current_reach <= 0.001:
		return ankle_world
	var normal := support_normal.normalized()
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var vertical_delta := hip_to_ankle.dot(normal)
	var horizontal_delta := hip_to_ankle - normal * vertical_delta
	var required_horizontal_squared := minimum_reach_squared - vertical_delta * vertical_delta
	if required_horizontal_squared <= horizontal_delta.length_squared():
		return ankle_world
	var direction := horizontal_delta.normalized()
	if direction.length_squared() < 1e-8:
		direction = travel_direction.slide(normal).normalized()
	if direction.length_squared() < 1e-8:
		return ankle_world
	var candidate := ankle_world
	candidate.origin += direction * (sqrt(required_horizontal_squared) - horizontal_delta.length())
	if _adaptive_duck_swing_candidate_valid(side, candidate, normal, travel_direction):
		return candidate

	# A short, outward adjustment can reach a bent knee without extending the
	# shoe farther along travel. Keep it small and accept it only over walkable floor.
	var lateral_direction := travel_direction.cross(normal).normalized()
	if lateral_direction.length_squared() < 1e-8:
		return ankle_world
	var forward_component := horizontal_delta.dot(travel_direction)
	var outward_sign := -1.0 if side == 0 else 1.0
	var outward_component := horizontal_delta.dot(lateral_direction) * outward_sign
	var required_outward_squared := minimum_reach_squared \
		- vertical_delta * vertical_delta - forward_component * forward_component
	if required_outward_squared <= outward_component * outward_component:
		return ankle_world
	var outward_shift := sqrt(required_outward_squared) - outward_component
	if outward_shift <= 0.0 or outward_shift > ADAPTIVE_DUCK_SWING_KNEE_OUTWARD_MAX:
		return ankle_world
	candidate = ankle_world
	candidate.origin += lateral_direction * outward_sign * outward_shift
	if _adaptive_duck_swing_candidate_valid(side, candidate, normal, travel_direction):
		return candidate
	return ankle_world


func _adaptive_duck_swing_candidate_valid(
	side: int,
	ankle_world: Transform3D,
	normal: Vector3,
	travel_direction: Vector3
) -> bool:
	if runner_body == null:
		return false
	var sole := _adaptive_duck_target_sole_world(side, ankle_world)
	var hit := _raycast_adaptive_duck_swing_ground(sole)
	if hit.is_empty():
		return false
	var hit_normal := (hit["normal"] as Vector3).normalized()
	var clearance := (sole - (hit["position"] as Vector3)).dot(hit_normal)
	var rendered_runner_origin := runner_body.get_global_transform_interpolated().origin
	var candidate_reach := (sole - rendered_runner_origin).slide(normal).dot(travel_direction)
	return clearance >= ADAPTIVE_DUCK_SWING_CLEARANCE_MIN \
		and clearance <= ADAPTIVE_DUCK_SWING_CLEARANCE_MAX \
		and candidate_reach >= -ADAPTIVE_DUCK_SWING_REACH_BACK_MAX \
		and candidate_reach <= ADAPTIVE_DUCK_SWING_REACH_FORWARD_MAX


func _apply_adaptive_swing_direction(skel: Skeleton3D) -> void:
	if runner_body == null or _adaptive_ground_weight <= 0.05 \
		or not _adaptive_facing_requested() or _adaptive_duck_weight > 0.1 \
		or not runner_body.is_on_floor() or parkour_state != "Locomotion":
		return
	var travel := _adaptive_support_velocity
	if travel.length() < 0.45:
		return
	var normal := _adaptive_support_normal()
	var actor_forward := (-runner_body.global_basis.z).slide(normal).normalized()
	var visual_forward := actor_forward.rotated(normal, _adaptive_facing_offset).normalized()
	var visual_right := visual_forward.cross(normal).normalized()
	var travel_direction := travel.normalized()
	var lateral := clampf(travel_direction.dot(visual_right), -1.0, 1.0)
	var backward := clampf(travel_direction.dot(-visual_forward), 0.0, 1.0)
	var target_shift := visual_right * lateral * 0.095 - visual_forward * backward * 0.085
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inverse := skel_world.affine_inverse()
	var actor_basis := runner_body.get_global_transform_interpolated().basis.orthonormalized()
	for side in 2:
		var foot := _ground_feet[side]
		if foot.anchored and foot.weight >= 0.25:
			continue
		var bones := _leg_bones[side]
		var chain: Array[Transform3D] = []
		for bone in bones:
			chain.append(skel_world * skel.get_bone_global_pose(bone))
		var target_ankle := chain[2].origin + target_shift
		var side_sign := -1.0 if side == 0 else 1.0
		var pole_world := (actor_basis * Vector3(side_sign * 0.36, -0.08, -1.0)).normalized()
		var solved := TwoBoneIK.solve_chain(
			chain[0], chain[1], chain[2], target_ankle, pole_world, true, GROUND_LEG_PROTRACTION_MAX
		)
		var upper := _blend_world_pose(chain[0], solved["upper"] as Transform3D, 0.48)
		var lower := _blend_world_pose(chain[1], solved["lower"] as Transform3D, 0.48)
		var ankle := _blend_world_pose(chain[2], solved["tip"] as Transform3D, 0.48)
		if _ball_bones[side] >= 0:
			var ball_world := (skel_world * skel.get_bone_global_pose(_ball_bones[side])).origin
			var toe_forward := (ball_world - chain[2].origin).slide(normal).normalized()
			if toe_forward.length_squared() > 1e-8:
				var toe_turn := clampf(toe_forward.signed_angle_to(travel_direction, normal), -0.65, 0.65)
				var toe_basis := Basis(normal, toe_turn * 0.45) * chain[2].basis
				ankle.basis = Basis(chain[2].basis.get_rotation_quaternion().slerp(
					toe_basis.orthonormalized().get_rotation_quaternion(), 0.45
				)).orthonormalized()
		skel.set_bone_global_pose(bones[0], skel_inverse * upper)
		skel.set_bone_global_pose(bones[1], skel_inverse * lower)
		skel.set_bone_global_pose(bones[2], skel_inverse * ankle)


func get_visible_sole_world(side: int) -> Vector3:
	var skel := get_skeleton()
	if not _bones_ready or skel == null or side < 0 or side >= _leg_bones.size():
		return Vector3.INF
	var ankle := (skel.get_global_transform_interpolated() * skel.get_bone_global_pose(_leg_bones[side][2])).origin
	return _raw_ground_sole_world(skel, side, ankle, true)


func get_visible_sole_basis_world(side: int) -> Basis:
	var skel := get_skeleton()
	if not _bones_ready or skel == null or side < 0 or side >= _leg_bones.size():
		return Basis.IDENTITY
	var ankle := skel.get_global_transform_interpolated() \
		* skel.get_bone_global_pose(_leg_bones[side][2])
	return (ankle.basis.orthonormalized() * _balance_shoe_rest_basis[side]).orthonormalized()


func _can_use_ground_contacts() -> bool:
	return runner_body != null \
		and parkour_state == "Locomotion" \
		and not slide_dive_active \
		and runner_body.is_on_floor() \
		and runner_body.get_floor_normal().dot(Vector3.UP) >= cos(runner_body.floor_max_angle)


func _ground_stance_weight(cycle_phase: float, contact_duration: float) -> float:
	if contact_duration <= 0.0:
		return 0.0
	var fade := contact_duration * 0.20
	var plant_in := smoothstep(0.0, fade, cycle_phase)
	var toe_out := 1.0 - smoothstep(maxf(0.0, contact_duration - fade), contact_duration, cycle_phase)
	return clampf(minf(plant_in, toe_out), 0.0, 1.0)


func _capture_ground_foot(
	skel: Skeleton3D,
	side: int,
	apply_forward_bias: bool = true,
	query_point: Vector3 = Vector3.ZERO,
	use_query_point: bool = false
) -> void:
	var bones := _leg_bones[side]
	var skel_world := skel.get_global_transform_interpolated()
	var ankle_world := skel_world * skel.get_bone_global_pose(bones[2])
	var sole_world := _raw_ground_sole_world(skel, side, ankle_world.origin, true)
	var hit := _raycast_walkable_ground(query_point if use_query_point else sole_world)
	if hit.is_empty():
		return
	var normal := (hit["normal"] as Vector3).normalized()

	var contact_point: Vector3 = hit["position"] + normal * 0.004
	var travel := runner_body.get_real_velocity() - runner_body.get_platform_velocity()
	travel.y = 0.0
	var travel_speed := travel.length()
	if apply_forward_bias and travel_speed > 1.5:
		var travel_dir := travel / travel_speed
		var hip_world := skel_world * skel.get_bone_global_pose(bones[0])
		var ankle_to_sole := sole_world - ankle_world.origin
		var target_ankle := contact_point - ankle_to_sole
		var ahead := (target_ankle - hip_world.origin).dot(travel_dir)
		# The rendered body trails physics by up to one tick. Center the anchor in
		# the leg's reach across the visible plant and toe-off poses.
		var desired_ahead := lerpf(
			GROUND_TARGET_AHEAD_MIN,
			GROUND_TARGET_AHEAD_MAX,
			clampf(travel_speed / 7.8, 0.0, 1.0)
		) - travel_speed / float(Engine.physics_ticks_per_second)
		var forward_bias := clampf(desired_ahead - ahead, 0.0, 0.34)
		if forward_bias > 0.005:
			var biased_hit := _raycast_walkable_ground(sole_world + travel_dir * forward_bias)
			if not biased_hit.is_empty():
				hit = biased_hit
				normal = (hit["normal"] as Vector3).normalized()
				contact_point = hit["position"] + normal * 0.004

	var foot := _ground_feet[side]
	var collider := hit["collider"] as Node3D
	foot.support_rid = hit["rid"]
	foot.normal_in_support = normal
	foot.anchored = true
	foot.planted = false
	foot.weight = 0.0
	foot.releasing = false
	foot.blocked_until_swing = false
	foot.step_emitted = false
	_ground_actual_valid[side] = false
	if collider != null:
		var support_transform := collider.global_transform
		var inv := support_transform.affine_inverse()
		foot.support = collider
		foot.normal_in_support = inv.basis * normal
		foot.local_sole = inv * contact_point
		foot.local_ankle_to_sole = support_transform.basis.inverse() * (sole_world - ankle_world.origin)
		foot.local_foot_basis = (support_transform.basis.inverse() * ankle_world.basis).orthonormalized()
	else:
		foot.support = null
		foot.world_sole = contact_point
		foot.world_ankle_to_sole = sole_world - ankle_world.origin
		foot.world_foot_basis = ankle_world.basis


func _raycast_walkable_ground(point: Vector3) -> Dictionary:
	if runner_body == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(
		point + Vector3.UP * 0.12,
		point - Vector3.UP * 0.22,
		1,
		[runner_body.get_rid()]
	)
	query.collide_with_areas = false
	var hit := runner_body.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return {}
	var normal := (hit["normal"] as Vector3).normalized()
	if normal.dot(Vector3.UP) < cos(runner_body.floor_max_angle):
		return {}
	return hit


func _raw_ground_sole_world(
	skel: Skeleton3D,
	side: int,
	ankle_world: Vector3,
	use_interpolated_transform: bool = false
) -> Vector3:
	var ball_bone := _ball_bones[side]
	var skel_world := skel.get_global_transform_interpolated() if use_interpolated_transform else skel.global_transform
	var scale_vec := skel_world.basis.get_scale().abs()
	var max_axis := scale_vec.max_axis_index()
	var scale_val := scale_vec[max_axis]
	if ball_bone >= 0:
		var ball_world := skel_world * skel.get_bone_global_pose(ball_bone)
		return ball_world.origin - Vector3.UP * (0.022 * scale_val)
	return ankle_world - Vector3.UP * (0.035 * scale_val)


func _ground_foot_reachable(
	skel: Skeleton3D,
	side: int,
	foot: GroundFootContact,
	expected_weight: float = -1.0,
	max_pelvis_drop: float = GROUND_PELVIS_COMPRESSION_MAX
) -> bool:
	var bones := _leg_bones[side]
	var skel_world := skel.get_global_transform_interpolated()
	var hip := (skel_world * skel.get_bone_global_pose(bones[0])).origin
	var knee := (skel_world * skel.get_bone_global_pose(bones[1])).origin
	var ankle := (skel_world * skel.get_bone_global_pose(bones[2])).origin
	var reach := hip.distance_to(knee) + knee.distance_to(ankle)
	var target_ankle := foot.sole_world() - foot.ankle_to_sole_world()
	var reach_weight := foot.weight if expected_weight < 0.0 else clampf(expected_weight, 0.0, 1.0)
	hip -= Vector3.UP * _ground_pelvis_drop_required(
		skel, side, foot, reach_weight, true, max_pelvis_drop
	)
	var hip_to_target := target_ankle - hip
	var distance := hip_to_target.length()
	var max_reach := maxf(0.001, reach + GROUND_LEG_PROTRACTION_MAX - 0.003)
	return distance < max_reach + 0.002


func _ground_foot_reachable_at_weight(
	skel: Skeleton3D,
	side: int,
	foot: GroundFootContact,
	expected_weight: float,
	max_pelvis_drop: float = GROUND_PELVIS_COMPRESSION_MAX
) -> bool:
	return _ground_foot_reachable(
		skel, side, foot, expected_weight, max_pelvis_drop
	)


func _ground_pelvis_drop_required(
	skel: Skeleton3D,
	side: int,
	foot: GroundFootContact,
	weight: float,
	use_interpolated_transform: bool = false,
	max_drop: float = GROUND_PELVIS_COMPRESSION_MAX
) -> float:
	if _pelvis_bone < 0 or weight <= 0.0:
		return 0.0
	var bones := _leg_bones[side]
	var skel_world := skel.get_global_transform_interpolated() if use_interpolated_transform else skel.global_transform
	var hip := (skel_world * skel.get_bone_global_pose(bones[0])).origin
	var knee := (skel_world * skel.get_bone_global_pose(bones[1])).origin
	var ankle := (skel_world * skel.get_bone_global_pose(bones[2])).origin
	var reach := maxf(0.001, hip.distance_to(knee) + knee.distance_to(ankle) + GROUND_LEG_PROTRACTION_MAX - 0.003)
	var target_ankle := foot.sole_world() - foot.ankle_to_sole_world()
	var horizontal_delta := target_ankle - hip
	horizontal_delta.y = 0.0
	if horizontal_delta.length() >= reach:
		return max_drop * clampf(weight, 0.0, 1.0)
	var max_vertical := sqrt(maxf(0.0, reach * reach - horizontal_delta.length_squared()))
	var vertical_distance := maxf(0.0, hip.y - target_ankle.y)
	var required := maxf(0.0, vertical_distance - max_vertical + 0.002)
	return minf(required, max_drop) * clampf(weight, 0.0, 1.0)


func _start_ground_foot_release(side: int) -> void:
	var foot := _ground_feet[side]
	if not foot.anchored:
		return
	foot.planted = false
	foot.releasing = true
	foot.release_start_weight = foot.weight
	foot.release_elapsed = 0.0


func _clear_ground_foot(side: int) -> void:
	if side < 0 or side >= _ground_feet.size():
		return
	var foot := _ground_feet[side]
	foot.clear()


func _process_modification_with_delta(_delta: float) -> void:
	_adaptive_modifier_delta = maxf(_delta, 0.0)
	_ledge_gaze_direction_blend = lerpf(
		_ledge_gaze_direction_blend,
		_ledge_gaze_direction_requested,
		1.0 - exp(-LEDGE_GAZE_BLEND_RATE * maxf(_delta, 0.0))
	)
	if not _bones_ready:
		_init_bones()
	var skel := get_skeleton()
	if skel == null or not _bones_ready:
		return
	if scarf_preview_model != null:
		_reset_adaptive_ground_pose()
		_apply_scarf_preview(skel, _delta)
		return
	_advance_adaptive_ground_pose(_delta)
	_advance_wind_pose(_delta)
	if parkour_state == "RopeSwing":
		_rope_swing_release_blend_active = false
		_rope_swing_release_blend_elapsed = 0.0
	elif parkour_state != "Locomotion":
		clear_rope_swing_release_pose()

	if dive_gear != null and runner_body != null:
		var depth := 0.0
		var water := runner_body.get_active_water()
		if is_instance_valid(water):
			depth = water.get_surface_height_at(runner_body.global_position) - runner_body.global_position.y
		dive_gear.advance(_delta, parkour_state, depth)

	_advance_wall_climb_pose(_delta)
	var swim_active := parkour_state == "PoolSwim" and runner_body != null
	if not swim_active:
		_clear_swim_pose_target()
	var swim_alpha := 1.0 - exp(-SWIM_POSE_BLEND_RATE * maxf(_delta, 0.0))
	_swim_pose_weight = lerpf(_swim_pose_weight, 1.0 if swim_active else 0.0, swim_alpha)
	_swim_turn = lerpf(_swim_turn, _swim_turn_target if swim_active else 0.0, swim_alpha)
	_swim_dive = lerpf(_swim_dive, _swim_dive_target if swim_active else 0.0, swim_alpha)
	_swim_rise = lerpf(_swim_rise, _swim_rise_target if swim_active else 0.0, swim_alpha)
	_swim_glide = lerpf(_swim_glide, _swim_glide_target if swim_active else 0.0, swim_alpha)
	_swim_scull_phase = fposmod(_swim_scull_phase + maxf(_delta, 0.0) * SWIM_SCULL_RATE, TAU)
	if parkour_state == "Locomotion" or parkour_state == "PoolSwim":
		_wade_weight = lerpf(_wade_weight, wade_weight_target, 1.0 - exp(-12.0 * _delta))
	else:
		reset_wade_pose()
	var wall_body_weight := _wall_body_weight * _wall_pose_blend
	var max_wall_limb_weight := 0.0
	for weight in _wall_weights:
		max_wall_limb_weight = maxf(max_wall_limb_weight, weight * _wall_pose_blend)
	if wall_body_weight > 0.005 or max_wall_limb_weight > 0.005 \
		or (_wall_leg_motion_enabled and _wall_pose_blend > 0.005):
		_apply_wall_climbing_ik(skel)
		_apply_scarf_glide_pose(skel, _delta)
		return

	if slide_dive_active and slide_dive_phase < 1.0:
		_apply_dive_arc(skel, slide_dive_phase)
		_apply_scarf_glide_pose(skel, _delta)
		return

	if _traversal_pose_blend > 0.001 and _traversal_snapshot_sample.active:
		_apply_traversal_snapshot_pose(skel)
	if _ledge_weight > 0.001 and (_arms[0].active or _arms[1].active):
		_apply_ledge_ik(skel)
	if absf(_ledge_gaze_direction_blend) > 0.001 \
		and parkour_state in ["LedgeHang", "LedgeShimmy", "LedgeCorner"]:
		_apply_ledge_gaze_pose(skel)
	if parkour_state == "RopeSwing" and runner_body != null:
		_apply_rope_swing_pump_pose(skel)
		_apply_rope_swing_grips(skel)
		_cache_rope_swing_release_pose(skel)
	if wind_pose_brace_blend > 0.001 or wind_pose_recoil_blend > 0.001:
		_apply_wind_brace_pose(skel)
	_apply_rope_swing_landing_bounce_pose(skel, _delta)
	if runner_body != null and runner_body.has_balance_footing():
		_balance_weight = move_toward(_balance_weight, 1.0, maxf(_delta, 0.0) * 18.0)
		_apply_balance_foot_ik(skel)
		if parkour_state == "BalanceRope":
			_apply_balance_rope_grip(skel)
	else:
		_balance_weight = 0.0
		if _adaptive_ground_weight > 0.001:
			_apply_adaptive_ground_pose(skel)
		_apply_adaptive_duck_leg_ik(skel)
		_apply_adaptive_swing_direction(skel)
		_apply_ground_foot_ik(skel)
		_fit_authored_free_duck_sole(skel)
	if wind_pose_brace_blend > 0.001 or wind_pose_recoil_blend > 0.001:
		_apply_wind_recoil_leg_pose(skel)
	if _wade_weight > 0.002 and runner_body != null:
		_apply_wade_arms(skel, _delta)
	if _swim_pose_weight > 0.002 and runner_body != null \
		and (parkour_state == "PoolSwim" or parkour_state == "Locomotion"):
		_apply_swim_pose(skel)
	if dive_gear != null and dive_gear.gesture_weight > 0.001 \
		and (parkour_state == "Locomotion" or parkour_state == "PoolSwim"):
		_apply_dive_gear_gesture(skel)
	_apply_scarf_glide_pose(skel, _delta)
	if runner_body != null:
		var backflip_progress := runner_body.get_rope_swing_backflip_progress()
		if backflip_progress >= 0.0:
			_apply_rope_swing_backflip_pose(skel, backflip_progress)
	_apply_rope_swing_release_blend(skel, _delta)
	if parkour_state == "RopeLine" and _head_bone >= 0:
		var head_pose := skel.get_bone_global_pose(_head_bone)
		head_pose.origin += skel.global_transform.basis.inverse() * Vector3.DOWN * SLOTH_HEAD_CLEARANCE
		skel.set_bone_global_pose(_head_bone, head_pose)


func get_carry_hand_targets(
	skel: Skeleton3D,
	prop_bottom_world: Vector3
) -> PackedVector3Array:
	var targets := PackedVector3Array()
	if not _bones_ready:
		_init_bones()
	if skel == null or runner_body == null or not _bones_ready:
		return targets

	var actor_basis := runner_body.global_basis.orthonormalized()
	var skel_world := skel.global_transform
	var wrist_y := prop_bottom_world.y - CARRY_HAND_BELOW_PROP_BOTTOM
	for side in _arms.size():
		var arm := _arms[side]
		var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
		var shoulder_local := actor_basis.inverse() * (upper.origin - runner_body.global_position)
		var side_sign := signf(shoulder_local.x)
		if is_zero_approx(side_sign):
			side_sign = -1.0 if side == 0 else 1.0
		var target := prop_bottom_world \
			+ actor_basis.x * side_sign * CARRY_HAND_SIDE_OFFSET \
			+ actor_basis.z * CARRY_HAND_BACK_OFFSET
		target.y = wrist_y
		targets.append(target)
	return targets


func _apply_carry_pose(skel: Skeleton3D, targets: PackedVector3Array, weight: float) -> void:
	if targets.size() != _arms.size():
		return
	var skel_world := skel.global_transform
	var skel_inverse := skel_world.affine_inverse()
	var actor_basis := runner_body.global_basis.orthonormalized()
	var side_signs: Array[float] = []
	for side in _arms.size():
		var arm := _arms[side]
		var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
		var shoulder_local := actor_basis.inverse() * (upper.origin - runner_body.global_position)
		var side_sign := signf(shoulder_local.x)
		if is_zero_approx(side_sign):
			side_sign = -1.0 if side == 0 else 1.0
		side_signs.append(side_sign)
		var clavicle_bone := _clavicle_bones[side]
		if clavicle_bone < 0:
			continue
		var clavicle := skel_world * skel.get_bone_global_pose(clavicle_bone)
		var raised_basis := (
			Basis(Quaternion(actor_basis.z, deg_to_rad(side_sign * CARRY_CLAVICLE_RAISE_DEGREES)))
			* clavicle.basis
		).orthonormalized()
		clavicle.basis = Basis(
			clavicle.basis.get_rotation_quaternion().slerp(raised_basis.get_rotation_quaternion(), weight)
		).orthonormalized()
		clavicle.origin += Vector3.UP * CARRY_CLAVICLE_LIFT * weight
		skel.set_bone_global_pose(clavicle_bone, skel_inverse * clavicle)

	for side in _arms.size():
		var arm := _arms[side]
		var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
		var elbow := skel_world * skel.get_bone_global_pose(arm.bones[1])
		var wrist := skel_world * skel.get_bone_global_pose(arm.bones[2])
		var side_sign: float = side_signs[side]
		var target: Vector3 = targets[side]
		var reach := upper.origin.distance_to(elbow.origin) + elbow.origin.distance_to(wrist.origin)
		var pole := actor_basis.x * side_sign * 0.15 - actor_basis.y * 0.42 - actor_basis.z * 0.55
		var upper_segment := elbow.origin - upper.origin
		var lower_segment := wrist.origin - elbow.origin
		var extension := clampf(
			upper.origin.distance_to(target) - reach + 0.015,
			0.0,
			CARRY_MAX_CHAIN_EXTENSION
		)
		var reach_elbow := elbow
		reach_elbow.origin += upper_segment.normalized() * (extension * 0.48)
		var reach_wrist := wrist
		reach_wrist.origin += reach_elbow.origin - elbow.origin + lower_segment.normalized() * (extension * 0.52)
		var solved := TwoBoneIK.solve_chain(
			upper, reach_elbow, reach_wrist, target, pole.normalized()
		)
		var hand: Transform3D = solved["tip"]
		var fingers := (
			-actor_basis.x * side_sign * 0.58 + actor_basis.y * 0.12 - actor_basis.z * 0.80
		).normalized()
		var palm_back := (-actor_basis.y + actor_basis.x * side_sign * 0.16).normalized()
		var desired_palm_world := TwoBoneIK.basis_from_forward_up(fingers, palm_back)
		var desired_palm_local := (
			skel_world.basis.orthonormalized().inverse() * desired_palm_world
		).orthonormalized()
		var hand_local := skel_inverse * hand
		hand_local.basis = desired_palm_local * arm.rest_basis.inverse()
		hand = skel_world * hand_local
		skel.set_bone_global_pose(
			arm.bones[0], skel_inverse * _blend_world_pose(upper, solved["upper"] as Transform3D, weight)
		)
		skel.set_bone_global_pose(
			arm.bones[1], skel_inverse * _blend_world_pose(elbow, solved["lower"] as Transform3D, weight)
		)
		skel.set_bone_global_pose(arm.bones[2], skel_inverse * _blend_world_pose(wrist, hand, weight))


func _advance_wind_pose(delta: float) -> void:
	if runner_body == null:
		wind_pose_brace_blend = 0.0
		wind_pose_recoil_blend = 0.0
		_last_wind_reset_serial = -1
		_wind_pose_direction = Vector3.ZERO
		return
	if _last_wind_reset_serial != runner_body.wind_reset_serial:
		_last_wind_reset_serial = runner_body.wind_reset_serial
		wind_pose_brace_blend = 0.0
		wind_pose_recoil_blend = 0.0
		_wind_pose_phase = 0.0
		_wind_pose_direction = Vector3.ZERO
		return

	var can_brace := parkour_state == "Locomotion" \
		and runner_body.current_state == "Locomotion" \
		and runner_body.is_on_floor() \
		and runner_body.scarf_glide_phase == &"stowed" \
		and _scarf_pose_blend <= 0.005 \
		and _wade_weight <= 0.002 \
		and _swim_pose_weight <= 0.002 \
		and (dive_gear == null or dive_gear.gesture_weight <= 0.001) \
		and _wall_pose_blend <= 0.005 \
		and not slide_dive_active \
		and not (_ledge_weight > 0.001 and (_arms[0].active or _arms[1].active))
	var brace_target := clampf(runner_body.wind_brace_weight, 0.0, 1.0) if can_brace else 0.0
	var recoil_target := clampf(runner_body.wind_recoil_weight, 0.0, 1.0) if can_brace else 0.0
	var safe_delta := maxf(delta, 0.0)
	wind_pose_brace_blend = lerpf(
		wind_pose_brace_blend,
		brace_target,
		1.0 - exp(-WIND_POSE_BLEND_RATE * safe_delta)
	)
	wind_pose_recoil_blend = lerpf(
		wind_pose_recoil_blend,
		recoil_target,
		1.0 - exp(-WIND_RECOIL_BLEND_RATE * safe_delta)
	)
	if runner_body.wind_velocity.length_squared() > 0.0001:
		var target_direction := runner_body.wind_velocity.normalized()
		if _wind_pose_direction.length_squared() <= 0.0001:
			_wind_pose_direction = target_direction
		else:
			_wind_pose_direction = _wind_pose_direction.slerp(
				target_direction,
				1.0 - exp(-WIND_POSE_BLEND_RATE * safe_delta)
			).normalized()
	elif wind_pose_brace_blend <= 0.001 and wind_pose_recoil_blend <= 0.001:
		_wind_pose_direction = Vector3.ZERO
	if wind_pose_brace_blend > 0.001 or wind_pose_recoil_blend > 0.001:
		_wind_pose_phase = fposmod(_wind_pose_phase + safe_delta * 4.2, TAU)
	else:
		_wind_pose_phase = 0.0


func _apply_wind_brace_pose(skel: Skeleton3D) -> void:
	if runner_body == null or parkour_state != "Locomotion" or not runner_body.is_on_floor() \
		or (wind_pose_brace_blend <= 0.001 and wind_pose_recoil_blend <= 0.001):
		return
	var actor_transform := runner_body.get_global_transform_interpolated()
	var actor_basis := actor_transform.basis.orthonormalized()
	var actor_forward := -actor_basis.z.normalized()
	if _wind_pose_direction.length_squared() < 0.0001:
		return
	var wind_direction := _wind_pose_direction
	var local_wind := actor_basis.inverse() * wind_direction
	var brace := clampf(wind_pose_brace_blend, 0.0, 1.0)
	var recoil := clampf(wind_pose_recoil_blend, 0.0, 1.0)
	var phase_sway := sin(_wind_pose_phase) * brace
	var skeleton_world := skel.get_global_transform_interpolated()
	var skeleton_inverse := skeleton_world.affine_inverse()

	# Load through the hips, then let the chest yield as recoil takes over. Wind pose
	# runs before foot IK below so the existing world-space support anchor can solve
	# again after this crouch and keep the supporting shoe planted.
	if _pelvis_bone >= 0:
		var pelvis_world := skeleton_world * skel.get_bone_global_pose(_pelvis_bone)
		var pelvis_roll := deg_to_rad((-1.8 * brace - 2.8 * recoil) * local_wind.x)
		pelvis_world.basis = (
			Basis(Quaternion(actor_forward, pelvis_roll)) * pelvis_world.basis
		).orthonormalized()
		pelvis_world.origin += wind_direction * (0.006 * brace + 0.026 * recoil) \
			- Vector3.UP * (0.014 * brace + 0.026 * recoil)
		skel.set_bone_global_pose(_pelvis_bone, skeleton_inverse * pelvis_world)

	# The steady lean loads her right palm; only a strong loss of progress throws her
	# chest downwind. Local wind components keep lateral gusts from flipping the pose.
	if _spine_bone >= 0:
		var spine_world := skeleton_world * skel.get_bone_global_pose(_spine_bone)
		var headwind := maxf(local_wind.z, 0.22)
		var pitch := deg_to_rad((-8.0 * brace + 16.0 * recoil) * headwind)
		var roll := deg_to_rad((-3.8 * brace - 6.5 * recoil) * local_wind.x)
		var lean := Basis(Quaternion(actor_basis.x, pitch)) \
			* Basis(Quaternion(actor_forward, roll + phase_sway * deg_to_rad(1.6)))
		spine_world.basis = (lean * spine_world.basis).orthonormalized()
		spine_world.origin += wind_direction * (0.018 * brace + 0.075 * recoil)
		skel.set_bone_global_pose(_spine_bone, skeleton_inverse * spine_world)

	# The right shoulder reaches into the gust; the other shoulder rocks to balance.
	for side in 2:
		var clavicle_bone := _clavicle_bones[side]
		if clavicle_bone < 0:
			continue
		var side_sign := 1.0 if side == 1 else -1.0
		var clavicle_world := skeleton_world * skel.get_bone_global_pose(clavicle_bone)
		var shoulder_push := deg_to_rad((-4.5 * brace - 3.0 * recoil) if side == 1 else (2.8 * brace + 2.0 * recoil))
		var shoulder_sway := deg_to_rad(side_sign * phase_sway * 2.0 - local_wind.x * 2.4 * recoil)
		clavicle_world.basis = (
			Basis(Quaternion(actor_basis.x, shoulder_push))
			* Basis(Quaternion(actor_forward, shoulder_sway))
			* clavicle_world.basis
		).orthonormalized()
		clavicle_world.origin += wind_direction * (0.004 * brace + 0.014 * recoil)
		skel.set_bone_global_pose(clavicle_bone, skeleton_inverse * clavicle_world)

	# Solve only the right arm. Its palm faces upwind, and the left arm remains in gait.
	var arm := _arms[1]
	if arm.bones[2] >= 0:
		var upper := skeleton_world * skel.get_bone_global_pose(arm.bones[0])
		var elbow := skeleton_world * skel.get_bone_global_pose(arm.bones[1])
		var wrist := skeleton_world * skel.get_bone_global_pose(arm.bones[2])
		var shoulder_side := (actor_basis.inverse() * (upper.origin - actor_transform.origin)).x
		var side_sign := signf(shoulder_side)
		if is_zero_approx(side_sign):
			side_sign = -1.0
		var hand_weight := maxf(smoothstep(0.0, 0.42, brace), recoil * 0.68)
		var target := actor_transform.origin \
			+ actor_basis.x * (side_sign * 0.16) \
			+ actor_basis.y * 0.74 \
			- wind_direction * (0.32 + 0.09 * brace + 0.05 * recoil)
		var upper_segment := elbow.origin - upper.origin
		var lower_segment := wrist.origin - elbow.origin
		var reach := upper_segment.length() + lower_segment.length()
		var extension := clampf(upper.origin.distance_to(target) - reach + 0.012, 0.0, 0.065)
		var reach_elbow := elbow
		reach_elbow.origin += upper_segment.normalized() * (extension * 0.48)
		var reach_wrist := wrist
		reach_wrist.origin += reach_elbow.origin - elbow.origin + lower_segment.normalized() * (extension * 0.52)
		var pole := actor_basis * Vector3(side_sign * 0.62, -0.24, 0.50)
		var solved := TwoBoneIK.solve_chain(upper, reach_elbow, reach_wrist, target, pole, true, 0.04)
		var hand: Transform3D = solved["tip"]
		var fingers := (
			actor_basis.y * 0.82
			- wind_direction * 0.20
			+ actor_basis.x * (side_sign * 0.06)
		).normalized()
		var palm_back := (-wind_direction + actor_basis.y * 0.10).normalized()
		hand.basis = TwoBoneIK.basis_from_forward_up(fingers, palm_back) * arm.rest_basis.inverse()
		skel.set_bone_global_pose(
			arm.bones[0],
			skeleton_inverse * _blend_world_pose(upper, solved["upper"] as Transform3D, hand_weight)
		)
		skel.set_bone_global_pose(
			arm.bones[1],
			skeleton_inverse * _blend_world_pose(elbow, solved["lower"] as Transform3D, hand_weight)
		)
		skel.set_bone_global_pose(arm.bones[2], skeleton_inverse * _blend_world_pose(wrist, hand, hand_weight))



func _apply_wind_recoil_leg_pose(skel: Skeleton3D) -> void:
	if runner_body == null or parkour_state != "Locomotion" or not runner_body.is_on_floor():
		return
	var recoil := clampf(wind_pose_recoil_blend, 0.0, 1.0)
	if recoil <= 0.001 or _wind_pose_direction.length_squared() < 0.0001:
		return
	var actor_transform := runner_body.get_global_transform_interpolated()
	var actor_basis := actor_transform.basis.orthonormalized()
	var wind_direction := _wind_pose_direction
	# Let the planted shoe retain its world anchor. Only the less-loaded leg trails
	# behind, then the smoothed recoil weight lets it recover with the next stride.
	var free_side := 0
	if _wind_support_side >= 0:
		free_side = 1 - _wind_support_side
	else:
		var left_load := _ground_feet[0].weight + (1.0 if _ground_feet[0].planted else 0.0)
		var right_load := _ground_feet[1].weight + (1.0 if _ground_feet[1].planted else 0.0)
		free_side = 0 if left_load <= right_load else 1
	var free_foot := _ground_feet[free_side]
	var free_leg_weight := recoil
	if free_foot.planted or free_leg_weight <= 0.001:
		return
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inverse := skel_world.affine_inverse()
	var leg_bones := _leg_bones[free_side]
	var chain := [
		skel_world * skel.get_bone_global_pose(leg_bones[0]),
		skel_world * skel.get_bone_global_pose(leg_bones[1]),
		skel_world * skel.get_bone_global_pose(leg_bones[2]),
	]
	var side_sign := -1.0 if free_side == 0 else 1.0
	var ankle_from_hip := (chain[2] as Transform3D).origin - (chain[0] as Transform3D).origin
	var ankle_downwind := ankle_from_hip.dot(wind_direction)
	var ankle_height := ankle_from_hip.dot(Vector3.UP)
	var ankle_lateral := ankle_from_hip \
		- wind_direction * ankle_downwind \
		- Vector3.UP * ankle_height
	var trailing_distance := maxf(ankle_downwind, 0.12 + 0.12 * recoil)
	var trailing_ankle := (chain[0] as Transform3D).origin \
		+ ankle_lateral \
		+ wind_direction * trailing_distance \
		+ Vector3.UP * (ankle_height + 0.045 + 0.050 * recoil)
	var pole := (actor_basis * Vector3(side_sign * 0.58, -0.20, 0.64)).normalized()
	var solved := TwoBoneIK.solve_chain(
		chain[0], chain[1], chain[2], trailing_ankle, pole, true, 0.035
	)
	skel.set_bone_global_pose(
		leg_bones[0],
		skel_inverse * _blend_world_pose(chain[0], solved["upper"] as Transform3D, free_leg_weight)
	)
	skel.set_bone_global_pose(
		leg_bones[1],
		skel_inverse * _blend_world_pose(chain[1], solved["lower"] as Transform3D, free_leg_weight)
	)
	skel.set_bone_global_pose(
		leg_bones[2],
		skel_inverse * _blend_world_pose(chain[2], solved["tip"] as Transform3D, free_leg_weight)
	)


func _apply_scarf_preview(skel: Skeleton3D, delta: float) -> void:
	if not scarf_preview_gliding:
		scarf_glider.update_pose(&"stowed", 0.0, 0.0, 0.0, delta)
		return
	var airflow := Vector3(0.0, -2.0, -4.4)
	_scarf_motion_phase = fposmod(_scarf_motion_phase + delta * 2.1, TAU)
	var bank := sin(_scarf_motion_phase * 0.5) * 0.18
	_apply_scarf_glide_body_pose(skel, 1.0, bank, airflow, 1.0, false)
	_apply_scarf_hand_ik(skel, 1.0, 1.0, &"glide", 1.0, 0.0, bank)
	scarf_glider.update_pose(&"glide", 1.0, 0.0, bank, delta, airflow)
	scarf_glider.update_hand_pins()


func _scarf_actor_transform() -> Transform3D:
	if scarf_preview_model != null:
		return scarf_preview_model.global_transform.rotated_local(Vector3.UP, PI)
	return runner_body.global_transform


func _apply_scarf_glide_pose(skel: Skeleton3D, delta: float) -> void:
	if scarf_glider == null:
		return
	var phase: StringName = runner_body.scarf_glide_phase if runner_body != null else &"stowed"
	var progress := clampf(runner_body.scarf_glide_progress, 0.0, 1.0) if runner_body != null else 0.0
	var stow_open := clampf(runner_body.scarf_glide_stow_open, 0.0, 1.0) if runner_body != null else 0.0
	var bank := clampf(runner_body.scarf_glide_bank, -1.0, 1.0) if runner_body != null else 0.0
	var local_velocity := Vector3.ZERO
	if runner_body != null:
		var actor_basis := runner_body.global_transform.basis.orthonormalized()
		local_velocity = actor_basis.inverse() * runner_body.get_real_velocity()
	var other_hands_own_pose := parkour_state != "Locomotion" \
		or _wall_pose_blend > 0.005 \
		or (slide_dive_active and slide_dive_phase < 1.0) \
		or (_ledge_weight > 0.001 and (_arms[0].active or _arms[1].active)) \
		or _wade_weight > 0.002 or _swim_pose_weight > 0.002 \
		or (dive_gear != null and dive_gear.gesture_weight > 0.001)
	var touchdown_wrap := runner_body != null \
		and runner_body.scarf_glide_touchdown \
		and phase == &"stow" \
		and not other_hands_own_pose
	var scarf_wind_load := 0.0
	var scarf_wind_velocity := Vector3.ZERO
	if not other_hands_own_pose and runner_body != null and phase in [&"deploy", &"glide"]:
		scarf_wind_load = clampf(runner_body.scarf_wind_load, 0.0, 1.0)
		scarf_wind_velocity = runner_body.scarf_wind_velocity

	if other_hands_own_pose:
		# A catch, climb, swim stroke, or dive gesture takes the wrists immediately.
		_scarf_pose_blend = 0.0
		_scarf_pose_open = 0.0
		_scarf_body_weight = 0.0
		phase = &"stowed"
	else:
		var pose_open := 0.0
		var pose_target := 0.0
		var body_target := 0.0
		match phase:
			&"deploy":
				pose_open = smoothstep(0.0, 1.0, progress)
				pose_target = 1.0
				body_target = smoothstep(0.08, 0.48, progress)
			&"glide":
				pose_open = 1.0
				pose_target = 1.0
				body_target = 1.0
			&"stow":
				var eased_stow_open := smoothstep(0.0, 1.0, stow_open)
				pose_open = eased_stow_open * (1.0 - smoothstep(0.0, 1.0, progress))
				# Keep both hands pinned while the canopy gathers; release the throw hand first.
				pose_target = lerpf(0.55, 1.0, eased_stow_open)
				body_target = eased_stow_open * (1.0 - smoothstep(0.0, 0.48, progress))
			&"cancel":
				pose_open = smoothstep(0.0, 1.0, stow_open) * (1.0 - smoothstep(0.0, 1.0, progress))
				pose_target = 1.0 - smoothstep(0.35, 0.9, progress)

		var blend_rate := 1.0 - exp(-16.0 * maxf(delta, 0.0))
		var open_rate := 1.0 - exp(-18.0 * maxf(delta, 0.0))
		var body_rate := 1.0 - exp(-9.0 * maxf(delta, 0.0))
		if phase == &"stowed":
			_scarf_pose_blend = 0.0
			_scarf_pose_open = 0.0
		else:
			_scarf_pose_blend = lerpf(_scarf_pose_blend, pose_target, blend_rate)
			_scarf_pose_open = lerpf(_scarf_pose_open, pose_open, open_rate)
		_scarf_body_weight = lerpf(_scarf_body_weight, body_target, body_rate)
		if _scarf_body_weight > 0.001:
			_scarf_motion_phase = fposmod(_scarf_motion_phase + maxf(delta, 0.0) * 2.1, TAU)
			var leg_weight := _scarf_body_weight \
				if runner_body != null and not runner_body.is_on_floor() else 0.0
			# On a dry scarf landing, let each boot's real ground anchor take over
			# its glide pose as that foot loads. The other leg can finish the next step.
			if touchdown_wrap and runner_body.is_on_floor():
				leg_weight = _scarf_body_weight
			_apply_scarf_glide_body_pose(
				skel, _scarf_body_weight, bank, local_velocity, leg_weight, touchdown_wrap
			)
		if _scarf_pose_blend > 0.001:
			_apply_scarf_wind_load_pose(skel, scarf_wind_load, scarf_wind_velocity)
			_apply_scarf_hand_ik(
				skel, _scarf_pose_open, _scarf_pose_blend, phase, progress, stow_open, bank
			)

	scarf_glider.update_pose(
		phase, progress, stow_open, bank, delta, local_velocity,
		scarf_wind_load, scarf_wind_velocity, touchdown_wrap
	)
	scarf_glider.update_hand_pins()


func _apply_scarf_wind_load_pose(
	skel: Skeleton3D, wind_load: float, wind_velocity_world: Vector3
) -> void:
	if runner_body == null or wind_load <= 0.001 or wind_velocity_world.length_squared() <= 0.0001:
		return
	var actor_basis := runner_body.get_global_transform_interpolated().basis.orthonormalized()
	var actor_forward := -actor_basis.z.normalized()
	var flow_direction := wind_velocity_world.normalized()
	var flow_local := actor_basis.inverse() * flow_direction
	var headwind := maxf(flow_local.z, 0.0)
	var lateral := clampf(flow_local.x, -1.0, 1.0)
	var skeleton_world := skel.get_global_transform_interpolated()
	var skeleton_inverse := skeleton_world.affine_inverse()

	# The deployed canopy loads both shoulders. Flow direction tilts the chest and
	# pulls the crosswind shoulder a touch farther; the hand IK below then re-pins
	# all four cloth corners to the hands after this shoulder movement.
	if _spine_bone >= 0:
		var spine_world := skeleton_world * skel.get_bone_global_pose(_spine_bone)
		var pitch := deg_to_rad(-2.6 * wind_load * headwind)
		var roll := deg_to_rad(2.8 * wind_load * lateral)
		spine_world.basis = (
			Basis(Quaternion(actor_basis.x, pitch))
			* Basis(Quaternion(actor_forward, roll))
			* spine_world.basis
		).orthonormalized()
		spine_world.origin += flow_direction * (0.009 * wind_load)
		skel.set_bone_global_pose(_spine_bone, skeleton_inverse * spine_world)

	for side in 2:
		var clavicle_bone := _clavicle_bones[side]
		if clavicle_bone < 0:
			continue
		var side_sign := 1.0 if side == 1 else -1.0
		var clavicle_world := skeleton_world * skel.get_bone_global_pose(clavicle_bone)
		var shrug := deg_to_rad(1.8 * wind_load + 1.0 * absf(lateral) * wind_load)
		var tug_roll := deg_to_rad(side_sign * lateral * 3.0 * wind_load)
		clavicle_world.basis = (
			Basis(Quaternion(actor_basis.x, -shrug))
			* Basis(Quaternion(actor_forward, tug_roll))
			* clavicle_world.basis
		).orthonormalized()
		clavicle_world.origin += flow_direction * (0.008 * wind_load) \
			+ actor_basis.x * (side_sign * lateral * 0.006 * wind_load)
		skel.set_bone_global_pose(clavicle_bone, skeleton_inverse * clavicle_world)


func _apply_scarf_hand_ik(
	skel: Skeleton3D, open_amount: float, weight: float,
	phase: StringName, progress: float, stow_open: float, bank: float
) -> void:
	var skeleton_world := skel.global_transform
	var actor_transform := _scarf_actor_transform()
	var actor_basis := actor_transform.basis.orthonormalized()
	var actor_forward := -actor_basis.z.normalized()
	var skeleton_inverse := skeleton_world.affine_inverse()
	for side in 2:
		var arm := _arms[side]
		if arm.bones[2] < 0:
			continue
		var hand_weight := weight
		if phase == &"stow":
			if runner_body != null and runner_body.scarf_glide_touchdown:
				hand_weight *= 1.0 - ChibiScarfGlider.touchdown_hand_release(progress, side)
			else:
				var hand_release_start := 0.79 if side == 1 else 0.86
				hand_weight *= 1.0 - smoothstep(hand_release_start, 1.0, progress)
		elif phase == &"cancel":
			# Both hands release into the fall as the fold reaches the collar.
			hand_weight *= 1.0 - smoothstep(0.45, 1.0, progress)
		var upper := skeleton_world * skel.get_bone_global_pose(arm.bones[0])
		var elbow := skeleton_world * skel.get_bone_global_pose(arm.bones[1])
		var wrist := skeleton_world * skel.get_bone_global_pose(arm.bones[2])
		var shoulder_side := (actor_basis.inverse() * (upper.origin - actor_transform.origin)).x
		var side_sign := signf(shoulder_side)
		if is_zero_approx(side_sign):
			side_sign = 1.0 if side == 0 else -1.0

		# One hand catches the collar first; the other joins the same smooth sweep overhead.
		var hand_open := open_amount
		if phase == &"deploy":
			hand_open = smoothstep(0.0, 0.76, open_amount) if side == 0 \
				else smoothstep(0.18, 1.0, open_amount)
		var lateral := lerpf(0.12, 0.325, hand_open)
		var height := lerpf(0.535, 0.73, hand_open)
		var forward := lerpf(0.035, 0.105, hand_open)
		# A bank lets the outside hand float a little higher while the inside hand follows.
		height -= side_sign * bank * 0.024 * hand_open
		var target := actor_transform.origin \
			+ actor_basis.x * (side_sign * lateral) \
			+ actor_basis.y * height \
			+ actor_forward * forward
		if phase == &"stow" and side == 1:
			# Flick the loose end outward and up past the shoulder, clear of the bob.
			var eased_stow := smoothstep(0.0, 1.0, progress)
			var flick := smoothstep(0.02, 0.30, eased_stow) \
				* (1.0 - smoothstep(0.48, 0.82, eased_stow)) * smoothstep(0.12, 0.75, stow_open)
			target += actor_basis.x * (side_sign * 0.11 * flick) \
				+ actor_basis.y * (0.075 * flick) - actor_forward * (0.035 * flick)

		var upper_segment := elbow.origin - upper.origin
		var lower_segment := wrist.origin - elbow.origin
		var reach := upper_segment.length() + lower_segment.length()
		var extension := clampf(upper.origin.distance_to(target) - reach + 0.015, 0.0, 0.075)
		var reach_elbow := elbow
		reach_elbow.origin += upper_segment.normalized() * (extension * 0.48)
		var reach_wrist := wrist
		reach_wrist.origin += reach_elbow.origin - elbow.origin + lower_segment.normalized() * (extension * 0.52)
		var pole := actor_basis * Vector3(side_sign * 0.72, -0.20, 0.44)
		var solved := TwoBoneIK.solve_chain(upper, reach_elbow, reach_wrist, target, pole, true, 0.045)
		var hand: Transform3D = solved["tip"]
		var fingers := (actor_basis * Vector3(-0.30 * side_sign, 0.90, -0.21)).normalized()
		var palm_back := actor_basis * Vector3(0.37 * side_sign, 0.10, 0.92)
		hand.basis = TwoBoneIK.basis_from_forward_up(fingers, palm_back) * arm.rest_basis.inverse()
		skel.set_bone_global_pose(arm.bones[0], skeleton_inverse * _blend_world_pose(upper, solved["upper"] as Transform3D, hand_weight))
		skel.set_bone_global_pose(arm.bones[1], skeleton_inverse * _blend_world_pose(elbow, solved["lower"] as Transform3D, hand_weight))
		skel.set_bone_global_pose(arm.bones[2], skeleton_inverse * _blend_world_pose(wrist, hand, hand_weight))


func _apply_scarf_glide_body_pose(
	skel: Skeleton3D, weight: float, bank: float, local_velocity: Vector3,
	leg_weight: float, touchdown: bool
) -> void:
	if runner_body == null and scarf_preview_model == null:
		return
	var actor_transform := _scarf_actor_transform()
	var actor_basis := actor_transform.basis.orthonormalized()
	var actor_forward := -actor_basis.z
	var skeleton_world := skel.global_transform
	var skeleton_inverse := skeleton_world.affine_inverse()
	var forward_ratio := clampf(-local_velocity.z / 7.8, 0.0, 1.0)
	var descent_ratio := clampf(-local_velocity.y / 8.0, 0.0, 1.0)
	var pitch := deg_to_rad(1.2 + 1.3 * forward_ratio + 0.3 * descent_ratio) * weight
	var roll := deg_to_rad(bank * 2.6) * weight
	var pitch_follow := Basis(Quaternion(actor_basis.x, -pitch))
	var bank_follow := Basis(Quaternion(actor_forward, roll))
	if _spine_bone >= 0:
		var spine_world := skeleton_world * skel.get_bone_global_pose(_spine_bone)
		spine_world.basis = (bank_follow * pitch_follow * spine_world.basis).orthonormalized()
		spine_world.origin += actor_basis.y * (sin(_scarf_motion_phase * 0.5) * 0.0025 * weight)
		skel.set_bone_global_pose(_spine_bone, skeleton_inverse * spine_world)
	if leg_weight > 0.001 and _pelvis_bone >= 0 and absf(roll) > 0.001:
		var pelvis_world := skeleton_world * skel.get_bone_global_pose(_pelvis_bone)
		var counter_roll := Basis(Quaternion(actor_forward, -roll * 0.22))
		pelvis_world.basis = (counter_roll * pelvis_world.basis).orthonormalized()
		skel.set_bone_global_pose(_pelvis_bone, skeleton_inverse * pelvis_world)

	# Keep the airborne legs soft and the boots just behind the forward path.
	if leg_weight <= 0.001:
		return
	for side in 2:
		var side_leg_weight := leg_weight
		if touchdown and runner_body.is_on_floor():
			var support_weight := _ground_contact_weight(side)
			side_leg_weight *= 1.0 - smoothstep(0.08, 0.92, support_weight)
		if side_leg_weight <= 0.001:
			continue
		var thigh_bone := _leg_bones[side][0]
		var calf_bone := _leg_bones[side][1]
		var foot_bone := _leg_bones[side][2]
		var sway := sin(_scarf_motion_phase + PI * side)
		var thigh_pose := skel.get_bone_pose_rotation(thigh_bone)
		var calf_pose := skel.get_bone_pose_rotation(calf_bone)
		var foot_pose := skel.get_bone_pose_rotation(foot_bone)
		var thigh_delta := -2.6 - 1.7 * forward_ratio + 2.3 * sway
		var calf_delta := 5.0 + 2.6 * descent_ratio + 3.4 * sway
		var foot_delta := -2.0 * forward_ratio
		skel.set_bone_pose_rotation(
			thigh_bone,
			(thigh_pose * Quaternion(Vector3.RIGHT, deg_to_rad(thigh_delta) * side_leg_weight)).normalized()
		)
		skel.set_bone_pose_rotation(
			calf_bone,
			(calf_pose * Quaternion(Vector3.RIGHT, deg_to_rad(calf_delta) * side_leg_weight)).normalized()
		)
		skel.set_bone_pose_rotation(
			foot_bone,
			(foot_pose * Quaternion(Vector3.RIGHT, deg_to_rad(foot_delta) * side_leg_weight)).normalized()
		)


func _ground_contact_weight(side: int) -> float:
	if side < 0 or side >= _ground_feet.size():
		return 0.0
	var foot := _ground_feet[side]
	if not foot.anchored or not _ground_actual_valid[side] \
		or (foot.support != null and not is_instance_valid(foot.support)):
		return 0.0
	return clampf(foot.weight, 0.0, 1.0)


func _apply_dive_gear_gesture(skel: Skeleton3D) -> void:
	var weight := dive_gear.gesture_weight
	var head := skel.get_bone_global_pose(dive_gear.head_bone)
	# Meet her hands halfway with a small nod while the frame passes her eyes.
	head.origin += head.basis * Vector3(0.0, -0.028, 0.015) * weight
	head.basis *= Basis(Vector3.RIGHT, 0.19 * weight)
	skel.set_bone_global_pose(dive_gear.head_bone, head)
	var face := head * dive_gear.rest_to_head
	for side in 2:
		var arm := _arms[side]
		var lateral := 1.0 if side == 0 else -1.0
		var upper := skel.get_bone_global_pose(arm.bones[0])
		var elbow := skel.get_bone_global_pose(arm.bones[1])
		var wrist := skel.get_bone_global_pose(arm.bones[2])
		var fingers := face.basis * Vector3(-0.30 * lateral, 0.90, -0.21).normalized()
		var palm_back := face.basis * Vector3(0.37 * lateral, 0.10, 0.92)
		var grip := face * dive_gear.get_grip(lateral)
		var target := grip - fingers * 0.044 + face.basis * Vector3(lateral * 0.02, 0.0, 0.017)
		var pole := face.basis * Vector3(lateral * 0.75, -0.50, 0.29)
		var upper_segment := elbow.origin - upper.origin
		var lower_segment := wrist.origin - elbow.origin
		var reach := upper_segment.length() + lower_segment.length()
		var extension := clampf(upper.origin.distance_to(target) - reach - 0.032, 0.0, 0.075)
		var reach_elbow := elbow
		reach_elbow.origin += upper_segment.normalized() * (extension * 0.48)
		var reach_wrist := wrist
		reach_wrist.origin += reach_elbow.origin - elbow.origin + lower_segment.normalized() * (extension * 0.52)
		var solved := TwoBoneIK.solve_chain(upper, reach_elbow, reach_wrist, target, pole, true, 0.038)
		var hand: Transform3D = solved["tip"]
		hand.basis = TwoBoneIK.basis_from_forward_up(fingers, palm_back) * arm.rest_basis.inverse()
		skel.set_bone_global_pose(arm.bones[0], _blend_world_pose(upper, solved["upper"] as Transform3D, weight))
		skel.set_bone_global_pose(arm.bones[1], _blend_world_pose(elbow, solved["lower"] as Transform3D, weight))
		skel.set_bone_global_pose(arm.bones[2], _blend_world_pose(wrist, hand, weight))


func reset_wade_pose() -> void:
	wade_weight_target = 0.0
	_wade_weight = 0.0
	_wade_move = 0.0
	_wade_idle_phase = 0.0


func get_wade_wrist_world(side: int) -> Vector3:
	return _wade_wrists[side] if _wade_weight > 0.25 else Vector3.INF


func set_swim_pose(turn: float, dive: float, rise: float, glide: float) -> void:
	if parkour_state != "PoolSwim":
		_clear_swim_pose_target()
		return
	_swim_turn_target = clampf(turn, -1.0, 1.0)
	_swim_dive_target = clampf(dive, 0.0, 1.0)
	_swim_rise_target = clampf(rise, 0.0, 1.0)
	_swim_glide_target = clampf(glide, 0.0, 1.0)


func _clear_swim_pose_target() -> void:
	_swim_turn_target = 0.0
	_swim_dive_target = 0.0
	_swim_rise_target = 0.0
	_swim_glide_target = 0.0


func reset_swim_pose() -> void:
	if dive_gear != null:
		dive_gear.reset()
	_clear_swim_pose_target()
	_swim_pose_weight = 0.0
	_swim_turn = 0.0
	_swim_dive = 0.0
	_swim_rise = 0.0
	_swim_glide = 0.0
	_swim_scull_phase = 0.0


func _apply_wade_arms(skel: Skeleton3D, delta: float) -> void:
	var speed := Vector2(runner_body.velocity.x, runner_body.velocity.z).length()
	_wade_move = lerpf(_wade_move, smoothstep(0.07, 0.92, speed), 1.0 - exp(-9.0 * delta))
	_wade_idle_phase = fposmod(_wade_idle_phase + delta * 2.6, TAU)
	var stride := runner_body.anim_ctrl.get_interpolated_ground_phase() * TAU if runner_body.anim_ctrl != null else 0.0
	var actor := runner_body.get_global_transform_interpolated().basis.orthonormalized()
	var skel_world := skel.global_transform

	for side in 2:
		var arm := _arms[side]
		var sign_side := -1.0 if side == 0 else 1.0
		var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
		var lower := skel_world * skel.get_bone_global_pose(arm.bones[1])
		var wrist := skel_world * skel.get_bone_global_pose(arm.bones[2])
		# Short alternating pushes. At rest the wrists trace smaller, slower arcs.
		var walk_phase := stride + PI * side
		var idle_phase := _wade_idle_phase + 1.1 * side
		var outward := lerpf(0.19 + 0.035 * cos(idle_phase), 0.21 + 0.070 * cos(walk_phase), _wade_move)
		var ahead := lerpf(0.055 + 0.045 * sin(idle_phase), 0.035 + 0.14 * sin(walk_phase), _wade_move)
		var ripple_height := lerpf(0.016 * sin(idle_phase + 0.6), 0.027 * cos(walk_phase), _wade_move)
		var target := upper.origin + actor.x * (sign_side * outward) - actor.z * ahead
		var surface_y := wade_surface_y
		var water := runner_body.get_active_water()
		if is_instance_valid(water):
			var sampled_surface_y := water.get_surface_height_at(target)
			if is_finite(sampled_surface_y):
				surface_y = sampled_surface_y
			elif not is_finite(surface_y):
				# River-only bodies intentionally return NaN outside their strip and
				# across waterfall gaps. Keep the IK target on the body's base plane.
				surface_y = water.get_surface_height()
		if not is_finite(surface_y):
			surface_y = upper.origin.y - 0.17
		target.y = clampf(surface_y + 0.018 + ripple_height, upper.origin.y - 0.30, upper.origin.y - 0.045)

		var elbow := actor * Vector3(sign_side * 0.58, -0.60, 0.52)
		var solved := TwoBoneIK.solve_chain(upper, lower, wrist, target, elbow)
		var solved_upper: Transform3D = solved["upper"]
		var solved_lower: Transform3D = solved["lower"]
		var fingers := actor * Vector3(sign_side * (0.82 - 0.24 * sin(walk_phase) * _wade_move), -0.06, -0.62)
		var palm := TwoBoneIK.basis_from_forward_up(fingers, Vector3.UP) * arm.rest_basis.inverse()
		var parent := skel_world * skel.get_bone_global_pose(skel.get_bone_parent(arm.bones[0]))
		# Blend the solved rotations in local space so partial influence keeps limb lengths.
		var local_bases: Array[Basis] = [
			parent.basis.inverse() * solved_upper.basis,
			solved_upper.basis.inverse() * solved_lower.basis,
			solved_lower.basis.inverse() * palm,
		]
		for joint in 3:
			var bone := arm.bones[joint]
			var pose := skel.get_bone_pose_rotation(bone)
			var target_rotation := local_bases[joint].orthonormalized().get_rotation_quaternion()
			skel.set_bone_pose_rotation(bone, pose.slerp(target_rotation, _wade_weight))
		_wade_wrists[side] = skel_world * skel.get_bone_global_pose(arm.bones[2]).origin


func _apply_swim_pose(skel: Skeleton3D) -> void:
	if runner_body == null:
		return
	var speed := runner_body.get_real_velocity().length()
	var idle_weight := 1.0 - smoothstep(0.08, 0.85, speed)
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	var actor := skel_world.basis.orthonormalized()
	var forward := -actor.z
	var pose_strength := clampf(_swim_pose_weight, 0.0, 1.0)

	# Add short wrist arcs to the slow horizontal idle and small asymmetric pulls into turns.
	# The target offsets stay local to the animated wrist so the existing stroke remains readable.
	var arm_intent := maxf(idle_weight, maxf(absf(_swim_turn), maxf(_swim_dive, maxf(_swim_rise, _swim_glide))))
	var arm_weight := pose_strength * clampf(arm_intent, 0.0, 1.0) * 0.82
	if arm_weight > 0.001:
		for side in 2:
			var arm := _arms[side]
			var sign_side := -1.0 if side == 0 else 1.0
			var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
			var lower := skel_world * skel.get_bone_global_pose(arm.bones[1])
			var wrist := skel_world * skel.get_bone_global_pose(arm.bones[2])
			var phase := _swim_scull_phase + PI * side
			var lateral := sign_side * (0.016 * idle_weight + 0.020 * _swim_rise - 0.018 * _swim_dive)
			var ahead := 0.014 * cos(phase) * idle_weight
			ahead += 0.043 * _swim_dive + 0.040 * _swim_glide + 0.025 * _swim_rise
			ahead += 0.040 * _swim_turn * sign_side
			var lift := 0.010 * sin(phase + 0.45) * idle_weight + 0.025 * _swim_rise
			var target := wrist.origin + actor.x * lateral + forward * ahead + actor.y * lift
			var current_pole := (lower.origin - upper.origin).normalized()
			var target_pole := (actor * Vector3(sign_side * 0.58, -0.48, 0.68)).normalized()
			var directed_intent := maxf(absf(_swim_turn), maxf(_swim_dive, maxf(_swim_rise, _swim_glide)))
			var pole_blend := clampf(0.18 * idle_weight + 0.42 * directed_intent, 0.0, 0.55)
			var pole := current_pole.lerp(target_pole, pole_blend).normalized()
			var solved := TwoBoneIK.solve_chain(upper, lower, wrist, target, pole)
			var solved_upper := _blend_world_pose(upper, solved["upper"] as Transform3D, arm_weight)
			var solved_lower := _blend_world_pose(lower, solved["lower"] as Transform3D, arm_weight)
			var solved_wrist := _blend_world_pose(wrist, solved["tip"] as Transform3D, arm_weight)
			skel.set_bone_global_pose(arm.bones[0], skel_inv * solved_upper)
			skel.set_bone_global_pose(arm.bones[1], skel_inv * solved_lower)
			skel.set_bone_global_pose(arm.bones[2], skel_inv * solved_wrist)

	# Soft knees at rest; the first dive kick curls each leg in turn, then rise and glide
	# lengthen the legs again without changing Chibi's horizontal body orientation.
	var leg_intent := maxf(idle_weight, maxf(_swim_dive, maxf(_swim_rise, _swim_glide)))
	var leg_weight := pose_strength * clampf(leg_intent, 0.0, 1.0)
	if leg_weight <= 0.001:
		return
	for side in 2:
		var phase := _swim_scull_phase * 3.0 + PI * side
		var kick := _swim_dive * (0.5 + 0.5 * sin(phase))
		var thigh_bone := _leg_bones[side][0]
		var calf_bone := _leg_bones[side][1]
		var thigh_pose := skel.get_bone_pose_rotation(thigh_bone)
		var calf_pose := skel.get_bone_pose_rotation(calf_bone)
		var thigh_delta := 3.0 * idle_weight + 5.0 * kick - 2.0 * _swim_rise - 3.0 * _swim_glide
		var calf_delta := 6.0 * idle_weight + 11.0 * kick - 6.0 * _swim_rise - 3.0 * _swim_glide
		var thigh_target := (thigh_pose * Quaternion(Vector3.RIGHT, deg_to_rad(thigh_delta))).normalized()
		var calf_target := (calf_pose * Quaternion(Vector3.RIGHT, deg_to_rad(calf_delta))).normalized()
		skel.set_bone_pose_rotation(thigh_bone, thigh_pose.slerp(thigh_target, leg_weight))
		skel.set_bone_pose_rotation(calf_bone, calf_pose.slerp(calf_target, leg_weight))


func _advance_wall_climb_pose(delta: float) -> void:
	# SkeletonModifier3D runs on render frames while the climbing planner submits once
	# per physics tick. Sample the same previous/current interval Godot uses for the actor
	# and skeleton transforms so planted world contacts do not acquire render-rate steps.
	var safe_delta := maxf(delta, 0.0)
	var traversal_fraction := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	if _tower_hanging_idle_requested or _tower_hanging_idle_blend > TOWER_HANGING_IDLE_RESET_BLEND:
		_tower_hanging_idle_elapsed += safe_delta
	else:
		_tower_hanging_idle_elapsed = 0.0
	var idle_rate := 5.0 if _tower_hanging_idle_requested else 15.0
	var idle_alpha := 1.0 - exp(-idle_rate * safe_delta)
	_tower_hanging_idle_blend = lerpf(
		_tower_hanging_idle_blend,
		1.0 if _tower_hanging_idle_requested else 0.0,
		idle_alpha
	)
	var alpha := 1.0 - exp(-WALL_CLIMB_POSE_BLEND_RATE * safe_delta)
	if _wall_pose_samples_valid and (_wall_pose_requested or _wall_pose_blend > 0.001):
		var fraction := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
		var frame_q := _wall_frame_previous.get_rotation_quaternion().slerp(
			_wall_frame_target.get_rotation_quaternion(), fraction
		)
		_wall_frame = Basis(frame_q).orthonormalized()
		# Gaze and shoulder roll can ease through a change in intent while the
		# world-space hand and foot targets stay aligned to the sampled body.
		_wall_lean = lerpf(_wall_lean, lerpf(_wall_lean_previous, _wall_lean_target, fraction), alpha)
		_wall_look = _wall_look.lerp(_wall_look_previous.lerp(_wall_look_target, fraction), alpha)
		_wall_body_weight = lerpf(_wall_body_weight_previous, _wall_body_weight_target, fraction)
		_wall_leg_motion = _wall_leg_motion.lerp(
			_wall_leg_motion_previous.lerp(_wall_leg_motion_target, fraction), alpha
		)
		_wall_leg_lead_hand = lerpf(
			_wall_leg_lead_hand,
			lerpf(_wall_leg_lead_hand_previous, _wall_leg_lead_hand_target, fraction),
			alpha
		)
		_wall_pelvis_shift = _wall_pelvis_shift_previous.lerp(
			_wall_pelvis_shift_target, fraction
		)
		_wall_lateral_step = _wall_lateral_step.lerp(
			_wall_lateral_step_previous.lerp(_wall_lateral_step_target, fraction), alpha
		)
		_wall_lateral_step_weight = lerpf(
			_wall_lateral_step_weight,
			lerpf(_wall_lateral_step_weight_previous, _wall_lateral_step_weight_target, fraction),
			alpha
		)
		for limb in 4:
			_wall_targets[limb] = _wall_targets_previous[limb].lerp(
				_wall_targets_target[limb], fraction
			)
			var contact_q := _wall_contact_bases_previous[limb].get_rotation_quaternion().slerp(
				_wall_contact_bases_target[limb].get_rotation_quaternion(), fraction
			)
			_wall_contact_bases[limb] = Basis(contact_q).orthonormalized()
			_wall_weights[limb] = lerpf(
				_wall_weights_previous[limb], _wall_weights_target[limb], fraction
			)
			var support := _wall_locked_supports[limb]
			_wall_limb_locked[limb] = is_instance_valid(support) and support.is_inside_tree()
			if _wall_limb_locked[limb]:
				var target := support.get_global_transform_interpolated() * _wall_locked_frames[limb]
				_wall_targets[limb] = target.origin
				_wall_contact_bases[limb] = target.basis.orthonormalized()

	_wall_pose_blend = lerpf(_wall_pose_blend, 1.0 if _wall_pose_requested else 0.0, alpha)
	_advance_traversal_snapshot(traversal_fraction, alpha, safe_delta)


func _advance_traversal_snapshot(fraction: float, alpha: float, delta: float) -> void:
	if not _traversal_snapshot_samples_valid:
		return
	var t := clampf(fraction, 0.0, 1.0)
	var previous := _traversal_snapshot_previous
	var target := _traversal_snapshot_target
	var sample := _traversal_snapshot_sample
	var keep_previous_phase := not target.active and previous.active and _traversal_pose_blend > 0.005
	sample.active = target.active or keep_previous_phase
	sample.phase = previous.phase if (t < 0.5 or keep_previous_phase) else target.phase
	sample.support_side = previous.support_side if t < 0.5 else target.support_side
	sample.lead_limb = previous.lead_limb if t < 0.5 else target.lead_limb
	var source_support: Node3D = target.source_support if is_instance_valid(target.source_support) else null
	if source_support == null and is_instance_valid(previous.source_support):
		source_support = previous.source_support
	var destination_support: Node3D = target.destination_support \
		if is_instance_valid(target.destination_support) else null
	if destination_support == null and is_instance_valid(previous.destination_support):
		destination_support = previous.destination_support
	sample.source_support = source_support
	sample.destination_support = destination_support
	sample.source_local_anchor = previous.source_local_anchor.lerp(target.source_local_anchor, t)
	sample.source_world_anchor = previous.source_world_anchor.lerp(target.source_world_anchor, t)
	sample.destination_local_anchor = previous.destination_local_anchor.lerp(target.destination_local_anchor, t)
	sample.destination_world_anchor = previous.destination_world_anchor.lerp(target.destination_world_anchor, t)
	if is_instance_valid(sample.source_support):
		sample.source_world_anchor = sample.source_support.get_global_transform_interpolated() \
			* sample.source_local_anchor
	if is_instance_valid(sample.destination_support):
		sample.destination_world_anchor = sample.destination_support.get_global_transform_interpolated() \
			* sample.destination_local_anchor
	sample.progress = lerpf(previous.progress, target.progress, t)
	sample.preload_progress = lerpf(previous.preload_progress, target.preload_progress, t)
	sample.committed = previous.committed if t < 0.5 else target.committed
	sample.catch_hand_count = previous.catch_hand_count if (t < 0.5 or keep_previous_phase) \
		else target.catch_hand_count
	sample.direction_world = previous.direction_world.lerp(target.direction_world, t).normalized()
	if sample.catch_hand_count == 1 and sample.lead_limb >= 0 and sample.lead_limb < 2:
		_traversal_one_hand_catch_side = sample.lead_limb
	var single_hand_catch_requested := sample.active \
		and sample.phase in [&"catch", &"hang"] \
		and sample.catch_hand_count == 1 \
		and _traversal_one_hand_catch_side >= 0
	var catch_blend_rate := TRAVERSAL_ONE_HAND_CATCH_IN_RATE
	if not single_hand_catch_requested:
		catch_blend_rate = TRAVERSAL_ONE_HAND_CATCH_TWO_HAND_RATE \
			if sample.catch_hand_count == 2 else TRAVERSAL_ONE_HAND_CATCH_RELEASE_RATE
	_traversal_one_hand_catch_weight = move_toward(
		_traversal_one_hand_catch_weight,
		1.0 if single_hand_catch_requested else 0.0,
		catch_blend_rate * maxf(delta, 0.0)
	)
	if _traversal_one_hand_catch_weight <= 0.001:
		_traversal_one_hand_catch_side = -1
	var catch_target := 0.0
	if target.active and target.phase in [&"push", &"catch"]:
		catch_target = smoothstep(0.78, 0.92, target.progress)
	elif target.active and target.phase == &"hang" and previous.phase == &"catch":
		# Preserve one loaded frame as the new hang arrives, then let the hips settle.
		catch_target = 1.0
	_traversal_catch_settle_weight = lerpf(
		_traversal_catch_settle_weight, catch_target, alpha
	)
	_traversal_pose_blend = lerpf(
		_traversal_pose_blend, 1.0 if target.active else 0.0, alpha
	)


func _apply_ground_foot_ik(skel: Skeleton3D) -> void:
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	var actor_basis := runner_body.get_global_transform_interpolated().basis if runner_body != null else skel_world.basis
	var pelvis_drop := 0.0
	var adaptive_idle_pair := _is_adaptive_idle_support() \
		and _ground_feet[0].anchored and _ground_feet[1].anchored \
		and not _ground_feet[0].releasing and not _ground_feet[1].releasing \
		and _ground_feet[0].weight >= 0.85 and _ground_feet[1].weight >= 0.85
	var adaptive_idle_reach_target := 0.0
	var adaptive_brake_reach_target := 0.0
	for side in 2:
		var foot := _ground_feet[side]
		if foot.anchored and foot.weight > 0.001:
			var base_drop := _ground_pelvis_drop_required(
				skel, side, foot, foot.weight, true
			)
			pelvis_drop = maxf(pelvis_drop, base_drop)
			if adaptive_idle_pair:
				var reach_drop := _ground_pelvis_drop_required(
					skel, side, foot, foot.weight, true,
					ADAPTIVE_IDLE_SUPPORT_PELVIS_REACH_MAX
				)
				adaptive_idle_reach_target = maxf(adaptive_idle_reach_target, reach_drop)
			if foot.adaptive_brake_reach_validated:
				var brake_reach_drop := _ground_pelvis_drop_required(
					skel, side, foot, 1.0, true,
					ADAPTIVE_BRAKE_PELVIS_REACH_MAX
				)
				var brake_reach_weight := 1.0 if foot.adaptive_brake_contact \
					else clampf(foot.weight, 0.0, 1.0)
				adaptive_brake_reach_target = maxf(
					adaptive_brake_reach_target, brake_reach_drop * brake_reach_weight
				)
	if _adaptive_ground_profile_enabled():
		var reach_blend := 1.0 - exp(
			-ADAPTIVE_IDLE_SUPPORT_PELVIS_BLEND_RATE * _adaptive_modifier_delta
		)
		_adaptive_idle_pelvis_reach = lerpf(
			_adaptive_idle_pelvis_reach, adaptive_idle_reach_target, reach_blend
		)
		var brake_reach_blend := 1.0 - exp(
			-ADAPTIVE_BRAKE_PELVIS_REACH_BLEND_RATE * _adaptive_modifier_delta
		)
		_adaptive_brake_pelvis_reach = lerpf(
			_adaptive_brake_pelvis_reach, adaptive_brake_reach_target, brake_reach_blend
		)
	else:
		_adaptive_idle_pelvis_reach = 0.0
		_adaptive_brake_pelvis_reach = 0.0
	pelvis_drop = maxf(pelvis_drop, _adaptive_idle_pelvis_reach)
	pelvis_drop = maxf(pelvis_drop, _adaptive_brake_pelvis_reach)
	if _pelvis_bone >= 0 and pelvis_drop > 0.001:
		var pelvis_world := skel_world * skel.get_bone_global_pose(_pelvis_bone)
		pelvis_world.origin -= Vector3.UP * pelvis_drop
		skel.set_bone_global_pose(_pelvis_bone, skel_inv * pelvis_world)

	for side in 2:
		var foot := _ground_feet[side]
		if not foot.anchored or (foot.support != null and not is_instance_valid(foot.support)):
			_ground_actual_valid[side] = false
			continue

		var bones := _leg_bones[side]
		var chain: Array[Transform3D] = []
		for bone in bones:
			chain.append(skel_world * skel.get_bone_global_pose(bone))
		if foot.weight > 0.001:
			var target_ankle := foot.sole_world() - foot.ankle_to_sole_world()
			var target_foot_basis := foot.foot_basis_world()
			var crouch_clip_weight := _adaptive_crouch_clip_weight()
			if _adaptive_ducking() and crouch_clip_weight > 0.05:
				var support_normal := foot.normal_world().normalized()
				target_foot_basis = _adaptive_duck_flat_ankle_basis(
					side, target_foot_basis, support_normal
				)
				if _ball_bones[side] >= 0:
					var ball_world := skel_world * skel.get_bone_global_pose(_ball_bones[side])
					var ankle_to_ball_local := chain[2].basis.orthonormalized().inverse() \
						* (ball_world.origin - chain[2].origin)
					var scale_vec := skel_world.basis.get_scale().abs()
					var scale_value := scale_vec[scale_vec.max_axis_index()]
					target_ankle = foot.sole_world() + Vector3.UP * (0.022 * scale_value) \
						- target_foot_basis * ankle_to_ball_local
			var side_sign := -1.0 if side == 0 else 1.0
			var pole_world := (actor_basis * Vector3(side_sign * 0.36, -0.08, -1.0)).normalized()
			var solved := TwoBoneIK.solve_chain(
				chain[0], chain[1], chain[2], target_ankle, pole_world, true, GROUND_LEG_PROTRACTION_MAX
			)
			var blend := clampf(foot.weight, 0.0, 1.0)
			var upper := _blend_world_pose(chain[0], solved["upper"] as Transform3D, blend)
			var lower := _blend_world_pose(chain[1], solved["lower"] as Transform3D, blend)
			var ankle := _blend_world_pose(chain[2], solved["tip"] as Transform3D, blend)
			ankle.basis = Basis(chain[2].basis.get_rotation_quaternion().slerp(
				target_foot_basis.get_rotation_quaternion(), blend
			)).orthonormalized()
			skel.set_bone_global_pose(bones[0], skel_inv * upper)
			skel.set_bone_global_pose(bones[1], skel_inv * lower)
			skel.set_bone_global_pose(bones[2], skel_inv * ankle)

		_ground_actual_sole_world[side] = _raw_ground_sole_world(
			skel,
			side,
			(skel_world * skel.get_bone_global_pose(bones[2])).origin,
			true
		)
		_ground_actual_valid[side] = true
		var actual_error := _ground_actual_sole_world[side].distance_to(foot.sole_world())
		if foot.planted and (foot.weight < 0.85 or actual_error > 0.025):
			foot.planted = false
		if not foot.planted and foot.weight >= 0.85 and actual_error <= 0.025:
			foot.planted = true
			if _adaptive_tap_swing_release_side == side:
				_adaptive_tap_swing_release_side = -1
			if foot.gait_contact_active and not foot.step_emitted \
				and runner_body != null and runner_body.anim_ctrl != null:
				foot.step_emitted = true
				var side_name := &"foot_l" if side == 0 else &"foot_r"
				runner_body.anim_ctrl.ground_foot_contact.emit(side_name)
				var normal := foot.normal_world()
				var ankle := (skel_world * skel.get_bone_global_pose(bones[2])).origin
				var forward := (_ground_actual_sole_world[side] - ankle).slide(normal)
				if _ball_bones[side] < 0 or forward.length_squared() < 0.0001:
					forward = (-actor_basis.z).slide(normal)
				runner_body.report_ground_footstep(side_name, foot.sole_world() - normal * 0.004,
					normal, forward.normalized(), foot.support, foot.support_rid)


func _adaptive_crouch_clip_weight() -> float:
	if runner_body == null or runner_body.anim_ctrl == null:
		return 0.0
	var clip_state: Dictionary = runner_body.anim_ctrl.get_adaptive_crouch_clip_state()
	return clampf(float(clip_state.get("blend_weight", 0.0)), 0.0, 1.0)


func _adaptive_duck_flat_ankle_basis(
	side: int, cached_ankle_basis: Basis, support_normal: Vector3
) -> Basis:
	if side < 0 or side >= _balance_shoe_rest_basis.size():
		return cached_ankle_basis
	var normal := support_normal.normalized()
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var shoe_rest_basis := _balance_shoe_rest_basis[side].orthonormalized()
	var cached_shoe_basis := (cached_ankle_basis * shoe_rest_basis).orthonormalized()
	var toe_forward := (-cached_shoe_basis.z).slide(normal).normalized()
	if toe_forward.length_squared() < 1e-8:
		if runner_body != null:
			toe_forward = (-runner_body.global_basis.z).slide(normal).normalized()
	if toe_forward.length_squared() < 1e-8:
		toe_forward = Vector3.BACK
	var flat_shoe_basis := TwoBoneIK.basis_from_forward_up(toe_forward, normal)
	return (flat_shoe_basis * shoe_rest_basis.inverse()).orthonormalized()


func _fit_authored_free_duck_sole(skel: Skeleton3D) -> void:
	if not _adaptive_ducking() or _adaptive_duck_weight < 0.65 \
		or _adaptive_crouch_clip_weight() < 0.65:
		return
	var world := skel.get_global_transform_interpolated()
	var inverse := world.affine_inverse()
	for side in 2:
		if _ground_feet[side].anchored:
			continue
		var chain := _leg_bones[side]
		var upper := world * skel.get_bone_global_pose(chain[0])
		var lower := world * skel.get_bone_global_pose(chain[1])
		var ankle := world * skel.get_bone_global_pose(chain[2])
		var sole := _raw_ground_sole_world(skel, side, ankle.origin, true)
		var hit := _raycast_walkable_ground(sole)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit.normal
		var floor_point: Vector3 = hit.position
		var gap := (sole - floor_point).dot(normal)
		var step := clampf(gap, 0.010, 0.097) - gap
		if absf(step) < 0.001:
			continue
		var target := ankle.origin + normal * step
		var bend := (lower.origin - upper.origin).slide((ankle.origin - upper.origin).normalized())
		var solved := TwoBoneIK.solve_chain(
			upper, lower, ankle, target, bend, true, GROUND_LEG_PROTRACTION_MAX
		)
		var fitted_foot: Transform3D = solved["tip"]
		fitted_foot.basis = ankle.basis
		skel.set_bone_global_pose(chain[0], inverse * (solved["upper"] as Transform3D))
		skel.set_bone_global_pose(chain[1], inverse * (solved["lower"] as Transform3D))
		skel.set_bone_global_pose(chain[2], inverse * fitted_foot)


func _apply_balance_foot_ik(skel: Skeleton3D) -> void:
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	var actor_basis := runner_body.get_global_transform_interpolated().basis
	var facing := -actor_basis.z.normalized()
	var ankle_targets: Array[Transform3D] = []
	var pelvis_drop := 0.0
	for side in 2:
		var bones := _leg_bones[side]
		var hip := (skel_world * skel.get_bone_global_pose(bones[0])).origin
		var knee := (skel_world * skel.get_bone_global_pose(bones[1])).origin
		var ankle := skel_world * skel.get_bone_global_pose(bones[2])
		var surface := runner_body.get_balance_foot_target(side)
		var normal := surface.basis.y.normalized()
		var contacts_forward := facing.slide(normal).normalized()
		var contact_basis := TwoBoneIK.basis_from_forward_up(contacts_forward, normal)
		var shoe_basis := (contact_basis * _balance_shoe_rest_basis[side].inverse()).orthonormalized()

		var ball := _ball_bones[side]
		var sole_depth := 0.035
		var ankle_to_ball := Vector3.ZERO
		if ball >= 0:
			var ball_position := (skel_world * skel.get_bone_global_pose(ball)).origin
			ankle_to_ball = ankle.basis.orthonormalized().inverse() * (ball_position - ankle.origin)
			sole_depth = 0.022
		var scale_value := skel_world.basis.get_scale().abs().length() / sqrt(3.0)
		var target := surface.origin + normal * (sole_depth * scale_value) - shoe_basis * ankle_to_ball
		ankle_targets.append(Transform3D(shoe_basis, target))

		var reach := hip.distance_to(knee) + knee.distance_to(ankle.origin) - 0.008
		var hip_offset := hip - target
		var max_height := sqrt(maxf(0.0, reach * reach - Vector2(hip_offset.x, hip_offset.z).length_squared()))
		pelvis_drop = maxf(pelvis_drop, hip_offset.y - max_height)

	if _pelvis_bone >= 0 and pelvis_drop > 0.0:
		var pelvis := skel_world * skel.get_bone_global_pose(_pelvis_bone)
		pelvis.origin.y -= minf(pelvis_drop, BALANCE_PELVIS_COMPRESSION_MAX) * _balance_weight
		skel.set_bone_global_pose(_pelvis_bone, skel_inv * pelvis)

	for side in 2:
		var bones := _leg_bones[side]
		var hip := skel_world * skel.get_bone_global_pose(bones[0])
		var knee := skel_world * skel.get_bone_global_pose(bones[1])
		var ankle := skel_world * skel.get_bone_global_pose(bones[2])
		var pole := (facing + actor_basis.x * (-0.20 if side == 0 else 0.20)).normalized()
		var target := ankle_targets[side]
		var solved := TwoBoneIK.solve_chain(hip, knee, ankle, target.origin, pole, true, GROUND_LEG_PROTRACTION_MAX)
		var corrected_foot: Transform3D = solved["tip"]
		corrected_foot.basis = target.basis
		skel.set_bone_global_pose(bones[0], skel_inv * _blend_world_pose(hip, solved["upper"], _balance_weight))
		skel.set_bone_global_pose(bones[1], skel_inv * _blend_world_pose(knee, solved["lower"], _balance_weight))
		skel.set_bone_global_pose(bones[2], skel_inv * _blend_world_pose(ankle, corrected_foot, _balance_weight))


func _blend_world_pose(from_pose: Transform3D, to_pose: Transform3D, weight: float) -> Transform3D:
	var basis := Basis(from_pose.basis.get_rotation_quaternion().slerp(
		to_pose.basis.get_rotation_quaternion(), weight
	))
	return Transform3D(basis, from_pose.origin.lerp(to_pose.origin, weight))


func _apply_dive_arc(skel: Skeleton3D, phase: float) -> void:
	if _root_bone < 0 or _pelvis_bone < 0 or runner_body == null:
		return
	var pelvis_pose := skel.get_bone_global_pose(_pelvis_bone)
	var pivot := pelvis_pose.origin
	var skel_inv_basis := skel.global_transform.basis.inverse().orthonormalized()
	var actor_basis := runner_body.global_transform.basis
	var local_right := (skel_inv_basis * actor_basis.x).normalized()
	var local_fwd := (skel_inv_basis * (-actor_basis.z)).normalized()
	var local_up := (skel_inv_basis * Vector3.UP).normalized()
	var arc := sin(PI * clampf(phase, 0.0, 1.0))
	arc = arc * arc
	var pitch_q := Quaternion(local_right, deg_to_rad(-34.0 * arc))
	var root_pose := skel.get_bone_global_pose(_root_bone)
	var new_origin := pivot + pitch_q * (root_pose.origin - pivot) + (local_fwd * 0.13 + local_up * 0.10) * arc
	var new_basis := (Basis(pitch_q) * root_pose.basis).orthonormalized()
	skel.set_bone_global_pose(_root_bone, Transform3D(new_basis, new_origin))


func _wall_hanging_idle_weight_shift(time: float) -> float:
	return 0.68 * sin(time * 0.72 + 0.45) + 0.32 * sin(time * 0.43 + 2.1)


func _wall_hanging_idle_breath(time: float) -> float:
	return sin(time * 1.32 + 0.16 * sin(time * 0.29 + 0.7))


func _wall_hanging_idle_choose_peek_side() -> float:
	var lateral_gaze := _wall_look.dot(_wall_frame.x)
	if absf(lateral_gaze) > 0.05:
		return -1.0 if lateral_gaze > 0.0 else 1.0
	# Near center, alternate between fresh holds instead of letting tiny gaze noise
	# choose a side or replaying the same large first glance on every entry.
	return -_tower_hanging_idle_peek_side


func _wall_hanging_idle_pulse(
	time: float, cycle: float, rise_start: float, rise_end: float,
	fall_start: float, fall_end: float
) -> float:
	var phase := fposmod(time, cycle)
	return smoothstep(rise_start, rise_end, phase) * (1.0 - smoothstep(fall_start, fall_end, phase))


func _apply_wall_climbing_ik(skel: Skeleton3D) -> void:
	# The modifier runs for rendered frames while anchors are authored on physics ticks.
	# Use the interpolated skeleton root so world-space contacts stay aligned to the view.
	var skel_world := skel.get_global_transform_interpolated()
	# Convert solved world poses back through the same interpolated transform. Mixing this
	# with the raw inverse makes rendered contacts drift whenever the actor is moving.
	var skel_inv := skel_world.affine_inverse()
	var wall_mix := clampf(_wall_pose_blend, 0.0, 1.0)
	var body_weight := clampf(_wall_body_weight * wall_mix, 0.0, 1.0)
	var wall_frame := _wall_frame.orthonormalized()
	var wall_right := wall_frame.x.normalized()
	var wall_up := wall_frame.y.normalized()
	var wall_outward := wall_frame.z.normalized()
	var lean_weighted := _wall_lean * body_weight
	var lean_ratio := clampf(_wall_lean / 55.0, -1.0, 1.0)
	var idle_weight := clampf(_tower_hanging_idle_blend, 0.0, 1.0)
	var idle_time := _tower_hanging_idle_elapsed
	var idle_shift := _wall_hanging_idle_weight_shift(idle_time)
	var idle_breath := _wall_hanging_idle_breath(idle_time)
	var idle_settle := _wall_hanging_idle_pulse(idle_time, 18.4, 0.025, 0.14, 0.52, 0.88)
	var step_weight := _wall_lateral_step_weight
	var step_progress := _wall_lateral_step.x
	var support_hand := int(round(_wall_lateral_step.z))
	var support_sign := -1.0 if support_hand == 0 else 1.0
	var step_sign := signf(_wall_lateral_step.y)
	var step_load := smoothstep(0.0, 0.18, step_progress) \
		* (1.0 - smoothstep(0.31, 0.55, step_progress)) * step_weight
	var step_follow := smoothstep(0.55, 0.74, step_progress) \
		* (1.0 - smoothstep(0.86, 0.99, step_progress)) * step_weight

	# Rest-like body pose prevents the locomotion clip from fighting the contacts. This
	# inset moves only the visual skeleton toward the surface; CharacterBody3D stays put.
	if body_weight > 0.001:
		var rest_weight := body_weight
		if runner_body != null and runner_body.adaptive_grounded_movement:
			# Leave the authored posture visible beneath the contact solve.
			rest_weight *= 0.55
		for i in skel.get_bone_count():
			var rest := skel.get_bone_rest(i)
			var cur := skel.get_bone_pose(i)
			if rest_weight >= 0.999:
				skel.set_bone_pose(i, rest)
			else:
				skel.set_bone_pose(i, Transform3D(
					Basis(cur.basis.get_rotation_quaternion().slerp(rest.basis.get_rotation_quaternion(), rest_weight)),
					cur.origin.lerp(rest.origin, rest_weight)
				))

		if _root_bone >= 0:
			var root_world := skel_world * skel.get_bone_global_pose(_root_bone)
			root_world.origin -= wall_outward * (WALL_CLIMB_BODY_INSET * body_weight)
			skel.set_bone_global_pose(_root_bone, skel_inv * root_world)

	# Hips counterbalance the shoulder roll. The shoulder line rolls toward the higher
	# hand, while a small lateral/down shift keeps the torso visually loaded on the wall.
	if _pelvis_bone >= 0 and body_weight > 0.001:
		var pelvis_world := skel_world * skel.get_bone_global_pose(_pelvis_bone)
		var idle_load := idle_weight * body_weight
		var fixed_hand := -1
		if step_weight > 0.5:
			fixed_hand = support_hand if step_progress < 0.55 else 1 - support_hand
		var requested_shift := wall_frame * _wall_pelvis_shift * body_weight
		var transfer_shift := _limit_wall_transfer_shift(skel, skel_world, requested_shift, fixed_hand)
		pelvis_world.origin += transfer_shift + wall_right * (-0.014 * lean_ratio * body_weight \
			+ 0.020 * idle_shift * idle_load + 0.008 * idle_settle * idle_load) \
			- wall_up * (0.008 * body_weight) \
			+ wall_up * (0.005 * idle_breath * idle_load) \
			+ wall_outward * (0.004 * idle_shift * idle_load + 0.003 * idle_settle * idle_load)
		var pelvis_roll := Quaternion(
			wall_outward,
			deg_to_rad(-lean_weighted * 0.14 - 1.8 * idle_shift * idle_weight
				- 2.2 * idle_settle * idle_weight)
		)
		var pelvis_turn := Quaternion(
			wall_up, deg_to_rad((support_sign * 2.0 * step_load + step_sign * 3.0 * step_follow) * body_weight)
		)
		pelvis_world.basis = (Basis(pelvis_turn * pelvis_roll) * pelvis_world.basis).orthonormalized()
		skel.set_bone_global_pose(_pelvis_bone, skel_inv * pelvis_world)

	# A softly lowered pelvis gives a supported shoe a little knee bend while the
	# contact IK keeps its ankle on the authored hold. Keep this tower-only and ease it
	# as the foot weight comes on so a catch cannot tick the pelvis.
	var brace_drop := 0.0
	var brace_contact_weight := 0.0
	if _wall_leg_motion_enabled and body_weight > 0.001:
		for side in 2:
			var limb := side + 2
			var limb_weight := clampf(_wall_weights[limb] * wall_mix, 0.0, 1.0)
			var brace_weight := smoothstep(0.63, 0.91, limb_weight)
			if brace_weight <= 0.001:
				continue
			brace_contact_weight = maxf(brace_contact_weight, brace_weight)
			var bones := _leg_bones[side]
			var hip := (skel_world * skel.get_bone_global_pose(bones[0])).origin
			var knee := (skel_world * skel.get_bone_global_pose(bones[1])).origin
			var ankle := (skel_world * skel.get_bone_global_pose(bones[2])).origin
			var reach := hip.distance_to(knee) + knee.distance_to(ankle)
			var to_target := _wall_targets[limb] - hip
			if reach < 0.001 or to_target.dot(wall_up) > -0.06:
				continue
			var direction := to_target.normalized()
			var downward_gain := maxf(0.55, -direction.dot(wall_up))
			var needed := maxf(0.0, to_target.length() - reach * 0.978)
			brace_drop = maxf(brace_drop, minf(0.028, needed / downward_gain) * brace_weight)
	if _pelvis_bone >= 0 and (brace_drop > 0.001 or brace_contact_weight > 0.001):
		var pelvis_world := skel_world * skel.get_bone_global_pose(_pelvis_bone)
		var push_rise := 0.008 * _wall_leg_motion.x * brace_contact_weight * wall_mix
		pelvis_world.origin += wall_up * (push_rise - brace_drop * body_weight)
		skel.set_bone_global_pose(_pelvis_bone, skel_inv * pelvis_world)

	if _spine_bone >= 0 and (absf(lean_weighted) > 0.01 or idle_weight > 0.001
		or step_load > 0.001 or step_follow > 0.001):
		var spine_world := skel_world * skel.get_bone_global_pose(_spine_bone)
		var spine_roll := Quaternion(
			wall_outward,
			deg_to_rad(lean_weighted + 3.4 * idle_shift * idle_weight
				+ 3.2 * idle_settle * idle_weight)
		)
		var spine_turn := Quaternion(
			wall_up, deg_to_rad((-support_sign * 6.0 * step_load + step_sign * 5.0 * step_follow) * body_weight)
		)
		spine_world.basis = (Basis(spine_turn * spine_roll) * spine_world.basis).orthonormalized()
		spine_world.origin += wall_right * (0.006 * lean_ratio * body_weight \
			- 0.006 * idle_shift * idle_weight * body_weight - 0.008 * idle_settle * idle_weight * body_weight) \
			+ wall_outward * (0.008 * idle_breath * idle_weight * body_weight) \
			+ wall_up * (0.003 * idle_breath * idle_weight * body_weight \
				+ 0.002 * idle_settle * idle_weight * body_weight)
		skel.set_bone_global_pose(_spine_bone, skel_inv * spine_world)

	_fit_locked_wall_contacts(skel, skel_world, skel_inv, wall_outward)
	_apply_wall_climb_gaze(skel, skel_world, skel_inv, wall_frame, wall_mix, body_weight, lean_weighted)

	# Solve each limb independently so locked contacts, reaches, and airborne limbs can
	# carry different weights. Contact bases orient palms and shoes to their real support.
	for limb in 4:
		var one_hand_free_arm := limb < 2 \
			and _traversal_one_hand_catch_weight > 0.001 \
			and limb != _traversal_one_hand_catch_side
		var limb_weight := clampf(_wall_weights[limb] * wall_mix, 0.0, 1.0)
		if _wall_limb_locked[limb] and not one_hand_free_arm:
			limb_weight = 1.0
		if one_hand_free_arm:
			limb_weight = maxf(limb_weight, _traversal_one_hand_catch_weight)
		var free_leg_pose := limb >= 2 and _wall_leg_motion_enabled and wall_mix > 0.001
		if limb_weight <= 0.001 and not free_leg_pose:
			continue

		var bones: PackedInt32Array = _arms[limb].bones if limb < 2 else _leg_bones[limb - 2]
		var upper := skel_world * skel.get_bone_global_pose(bones[0])
		var lower := skel_world * skel.get_bone_global_pose(bones[1])
		var tip := skel_world * skel.get_bone_global_pose(bones[2])
		var target := tip.origin.lerp(_wall_targets[limb], limb_weight)
		var side_sign := 1.0 if (limb % 2) == 1 else -1.0
		if one_hand_free_arm:
			var off_grip_start := _wall_targets[limb] if _wall_weights[limb] > 0.001 else tip.origin
			var off_grip_target := upper.origin + wall_outward * 0.12 \
				+ wall_right * (side_sign * 0.095) + wall_up * 0.015
			target = off_grip_start.lerp(off_grip_target, _traversal_one_hand_catch_weight)
		var pole_local := Vector3(side_sign, -1.0, 0.6) if limb < 2 else Vector3(side_sign * 0.72, 0.08, 1.0)
		var free_idle_weight := 0.0
		if limb >= 2 and free_leg_pose:
			var reach := upper.origin.distance_to(lower.origin) + lower.origin.distance_to(tip.origin)
			free_idle_weight = idle_weight * (1.0 - smoothstep(0.20, 0.55, limb_weight))
			var free_target := _wall_climb_free_foot_target(
				upper.origin, reach, limb - 2, wall_right, wall_up, wall_outward,
				free_idle_weight
			)
			var free_blend := (1.0 - smoothstep(0.62, 0.88, limb_weight)) * wall_mix
			target = target.lerp(free_target, free_blend)
		var pole_world := (wall_frame * pole_local).normalized()
		var allow_protract := true
		var max_protract := WALL_HAND_PROTRACTION if limb < 2 else WALL_SHOE_PROTRACTION
		var solved := TwoBoneIK.solve_chain(upper, lower, tip, target, pole_world, allow_protract, max_protract)

		var contact_basis := _wall_contact_bases[limb].orthonormalized()
		var desired_tip_basis: Basis
		var tip_basis_weight := limb_weight
		if limb < 2:
			desired_tip_basis = contact_basis * _arms[limb].rest_basis.inverse()
			if one_hand_free_arm:
				tip_basis_weight *= 1.0 - _traversal_one_hand_catch_weight
		else:
			var foot_side := limb - 2
			# Plant the toe into the lip, with the shoe top following the support's up axis.
			var foot_frame := TwoBoneIK.basis_from_forward_up(-contact_basis.z, contact_basis.y)
			desired_tip_basis = foot_frame * _foot_contact_rest_basis[foot_side].inverse()
		var solved_tip: Transform3D = solved["tip"]
		solved_tip.basis = Basis(tip.basis.get_rotation_quaternion().slerp(
			desired_tip_basis.get_rotation_quaternion(), tip_basis_weight
		)).orthonormalized()
		if limb >= 2 and free_idle_weight > 0.001:
			# A loose shoe softly points and rolls at the ankle. Contact-weighted
			# gating above leaves a planted shoe's authored basis completely alone.
			var ankle_phase := idle_time * (1.08 if limb == 2 else 0.79) \
				+ (0.45 if limb == 2 else 2.20)
			var ankle_pitch := 5.5 * sin(ankle_phase + 0.28) \
				+ 2.0 * pow(maxf(0.0, sin(ankle_phase * 0.71 + 1.1)), 2.0)
			var ankle_roll := side_sign * (2.0 * sin(ankle_phase * 0.63 + 0.9) \
				+ 1.1 * pow(maxf(0.0, sin(ankle_phase * 1.17 + 0.4)), 2.0))
			var ankle_accent := Quaternion(wall_right, deg_to_rad(ankle_pitch * free_idle_weight)) \
				* Quaternion(wall_up, deg_to_rad(ankle_roll * free_idle_weight))
			solved_tip.basis = (Basis(ankle_accent) * solved_tip.basis).orthonormalized()

		skel.set_bone_global_pose(bones[0], skel_inv * (solved["upper"] as Transform3D))
		skel.set_bone_global_pose(bones[1], skel_inv * (solved["lower"] as Transform3D))
		skel.set_bone_global_pose(bones[2], skel_inv * solved_tip)


func _fit_locked_wall_contacts(
	skel: Skeleton3D, skel_world: Transform3D, skel_inverse: Transform3D, outward: Vector3
) -> void:
	if _root_bone < 0 or not _wall_limb_locked.has(true):
		return
	var shift := Vector3.ZERO
	# Bring the animated shoulder/hip back in reach before posing a loaded limb.
	# Free limbs retain their authored motion. The correction is visual and bounded.
	for _pass in 3:
		for limb in 4:
			if not _wall_limb_locked[limb]:
				continue
			if limb < 2 and _traversal_one_hand_catch_weight > 0.001 \
					and limb != _traversal_one_hand_catch_side:
				continue
			var bones: PackedInt32Array = _arms[limb].bones if limb < 2 else _leg_bones[limb - 2]
			var joint := skel_world * skel.get_bone_global_pose(bones[0]).origin
			var middle := skel_world * skel.get_bone_global_pose(bones[1]).origin
			var tip := skel_world * skel.get_bone_global_pose(bones[2]).origin
			var protraction := WALL_HAND_PROTRACTION if limb < 2 else WALL_SHOE_PROTRACTION
			var reach := joint.distance_to(middle) + middle.distance_to(tip) + protraction * 0.80
			var to_target := _wall_targets[limb] - joint - shift
			var distance := to_target.length()
			if distance > reach:
				shift += to_target * ((distance - reach) / distance)
	# Keep the head and torso outside the wall while accommodating animated reach.
	shift += outward * maxf(0.0, -shift.dot(outward) - 0.025)
	shift = shift.limit_length(0.07)
	if shift.length_squared() > 1e-8:
		var root := skel.get_bone_global_pose(_root_bone)
		root.origin += skel_inverse.basis * shift
		skel.set_bone_global_pose(_root_bone, root)


func _limit_wall_transfer_shift(
	skel: Skeleton3D, skel_world: Transform3D, shift: Vector3, fixed_hand: int
) -> Vector3:
	if shift.length_squared() < 0.000001:
		return shift
	var scale := 1.0
	for limb in 4:
		if _wall_weights[limb] < 0.98 or (limb < 2 and fixed_hand >= 0 and limb != fixed_hand):
			continue
		var bones: PackedInt32Array = _arms[limb].bones if limb < 2 else _leg_bones[limb - 2]
		var upper := skel_world * skel.get_bone_global_pose(bones[0]).origin
		var lower := skel_world * skel.get_bone_global_pose(bones[1]).origin
		var tip := skel_world * skel.get_bone_global_pose(bones[2]).origin
		var target := _wall_targets[limb]
		var reach := upper.distance_to(lower) + lower.distance_to(tip)
		var extension := 0.04 if limb < 2 else 0.015
		var distance_limit := maxf(reach + extension, upper.distance_to(target))
		if (upper + shift * scale).distance_to(target) <= distance_limit:
			continue
		var low := 0.0
		var high := scale
		for iteration in 6:
			var middle := (low + high) * 0.5
			if (upper + shift * middle).distance_to(target) <= distance_limit:
				low = middle
			else:
				high = middle
		scale = low
	return shift * scale


func _wall_climb_free_foot_target(
	hip: Vector3, reach: float, side: int,
	wall_right: Vector3, wall_up: Vector3, wall_outward: Vector3,
	idle_weight: float
) -> Vector3:
	var side_sign := -1.0 if side == 0 else 1.0
	# Keep this left/right difference steady when the lead hand changes. Only the
	# movement envelopes below alternate the stepping leg.
	var hang_direction := (-wall_up * 0.98 + wall_outward * 0.15 + wall_right * side_sign * 0.08).normalized()
	var hang_ratio := 0.958 if side == 0 else 0.970
	var hanging := hip + hang_direction * (reach * hang_ratio)
	var lead_foot := 1.0 - clampf(_wall_leg_lead_hand, 0.0, 1.0)
	var lead_match := clampf(1.0 - absf(float(side) - lead_foot), 0.0, 1.0)

	var push_direction := (-wall_up * 0.985 + wall_outward * 0.13 + wall_right * side_sign * 0.05).normalized()
	var pushed := hip + push_direction * (reach * 0.982)
	hanging = hanging.lerp(pushed, _wall_leg_motion.x * (0.72 + 0.28 * lead_match))

	var tuck_direction := (-wall_up * 0.78 + wall_outward * 0.57 + wall_right * side_sign * 0.17).normalized()
	var tucked := hip + tuck_direction * (reach * 0.930)
	hanging = hanging.lerp(tucked, _wall_leg_motion.y * (0.76 + 0.24 * lead_match))

	var step_direction := (-wall_up * 0.80 + wall_outward * 0.48 + wall_right * side_sign * 0.36).normalized()
	var stepping := hip + step_direction * (reach * 0.945)
	hanging = hanging.lerp(stepping, _wall_leg_motion.w * lead_match * (1.0 - _wall_lateral_step_weight))
	hanging = hanging.lerp(hip + hang_direction * (reach * hang_ratio), _wall_leg_motion.z)
	if _wall_lateral_step_weight > 0.001 and absf(_wall_lateral_step.y) > 0.5:
		var direction := signf(_wall_lateral_step.y)
		var support_foot := int(round(_wall_lateral_step.w))
		var trailing := support_foot - 2
		if trailing < 0:
			trailing = 0 if direction > 0.0 else 1
		var swing_start := 0.69 if side == trailing else 0.52
		var swing_end := 0.99 if side == trailing else 0.81
		var swing_progress := smoothstep(swing_start, swing_end, _wall_lateral_step.x)
		var swing := sin(PI * swing_progress) * _wall_lateral_step_weight
		var swing_direction := (-wall_up * 0.85 + wall_outward * 0.36
			+ wall_right * (direction * 0.33 + side_sign * 0.10)).normalized()
		hanging = hanging.lerp(hip + swing_direction * (reach * 0.94), swing)
	if idle_weight > 0.001:
		# Let each loose shoe search on a different lazy rhythm. The supported shoe is
		# excluded by the contact-weighted blend above and keeps its world-space anchor.
		var idle_time := _tower_hanging_idle_elapsed
		var phase := idle_time * (0.84 if side == 0 else 0.67) \
			+ 0.13 * sin(idle_time * 0.23 + float(side) * 1.4) \
			+ (0.65 if side == 0 else 2.05)
		var sway := sin(phase) * 0.62 + sin(phase * 0.53 + float(side) * 0.8) * 0.38
		var kick := pow(maxf(0.0, sin(phase * 0.70 + 1.1)), 2.0)
		var secondary_kick := pow(maxf(0.0, sin(phase * 1.23 + float(side) * 1.7)), 3.0)
		var idle_offset := wall_right * (side_sign * 0.016 * sway) \
			+ wall_outward * (0.026 * kick + 0.007 * secondary_kick) \
			+ wall_up * (0.014 * kick + 0.005 * secondary_kick)
		hanging += idle_offset * idle_weight
	return hanging


func _apply_wall_climb_gaze(
	skel: Skeleton3D, skel_world: Transform3D, skel_inv: Transform3D,
	wall_frame: Basis, wall_mix: float, body_weight: float, lean: float
) -> void:
	var inward := -wall_frame.z
	var look := _wall_look if _wall_look.length_squared() > 1e-8 else inward + wall_frame.y * 0.2
	var idle_weight := clampf(_tower_hanging_idle_blend, 0.0, 1.0)
	var idle_yaw_offset := 0.0
	var idle_pitch_offset := 0.0
	if idle_weight > 0.001:
		# Let Chibi look away from the current route gaze as her grip settles, then
		# vary the side, height, and length of later checks instead of twitching.
		var time := _tower_hanging_idle_elapsed
		var settle_glance := _wall_hanging_idle_pulse(time, 18.4, 0.07, 0.22, 0.58, 1.05)
		var nearby_check := _wall_hanging_idle_pulse(time, 18.4, 2.55, 2.92, 3.50, 4.02)
		var opposite_check := _wall_hanging_idle_pulse(time, 18.4, 5.42, 5.78, 6.44, 7.04)
		var look_up := _wall_hanging_idle_pulse(time, 18.4, 8.82, 9.18, 9.90, 10.56)
		var over_shoulder := _wall_hanging_idle_pulse(time, 18.4, 12.56, 12.94, 13.96, 14.68)
		var final_check := _wall_hanging_idle_pulse(time, 18.4, 16.22, 16.48, 16.98, 17.42)
		var peek_side := _tower_hanging_idle_peek_side
		idle_yaw_offset = peek_side * (
			28.0 * settle_glance - 16.0 * nearby_check + 13.0 * opposite_check
			- 7.0 * look_up - 30.0 * over_shoulder + 14.0 * final_check
		) * idle_weight
		idle_pitch_offset = (
			6.0 * settle_glance + 4.0 * nearby_check - 2.0 * opposite_check
			+ 15.0 * look_up + 3.0 * over_shoulder + 8.0 * final_check
		) * idle_weight
	var lateral := look.dot(wall_frame.x)
	var ahead := maxf(0.10, look.dot(inward))
	var yaw := clampf(atan2(lateral, ahead), deg_to_rad(-52.0), deg_to_rad(52.0))
	var pitch := clampf(
		atan2(look.dot(wall_frame.y), Vector2(lateral, ahead).length()),
		deg_to_rad(-22.0), deg_to_rad(43.0)
	)
	yaw = clampf(yaw + deg_to_rad(idle_yaw_offset), deg_to_rad(-52.0), deg_to_rad(52.0))
	var down_gaze_weight := maxf(-_ledge_gaze_direction_blend, 0.0)
	yaw = lerpf(yaw, LEDGE_GAZE_SIDE_TURN, down_gaze_weight)
	var base_pitch := clampf(
		pitch + deg_to_rad(idle_pitch_offset), deg_to_rad(-22.0), deg_to_rad(43.0)
	)
	var gaze_pitch := LEDGE_GAZE_PITCH * signf(_ledge_gaze_direction_blend)
	pitch = lerpf(base_pitch, gaze_pitch, absf(_ledge_gaze_direction_blend))
	var level := inward * cos(yaw) + wall_frame.x * sin(yaw)
	var facing := level * cos(pitch) + wall_frame.y * sin(pitch)
	var gaze_up := wall_frame.y.rotated(facing.normalized(), deg_to_rad(-lean * 0.22))
	var gaze_basis := TwoBoneIK.basis_from_forward_up(facing, gaze_up)
	if _neck_bone >= 0:
		var neck_world := skel_world * skel.get_bone_global_pose(_neck_bone)
		var neck_goal := gaze_basis * _wall_neck_bind_offset
		var neck_weight := wall_mix * (0.38 if _head_bone >= 0 else 1.0)
		neck_world.basis = neck_world.basis.orthonormalized().slerp(neck_goal, neck_weight)
		neck_world.origin += wall_frame.z * (0.018 * body_weight)
		skel.set_bone_global_pose(_neck_bone, skel_inv * neck_world)
	if _head_bone >= 0:
		var head_world := skel_world * skel.get_bone_global_pose(_head_bone)
		var head_goal := gaze_basis * _wall_head_bind_offset
		if idle_weight > 0.001:
			var time := _tower_hanging_idle_elapsed
			var shift := _wall_hanging_idle_weight_shift(time)
			var breath := _wall_hanging_idle_breath(time)
			var settle := _wall_hanging_idle_pulse(time, 18.4, 0.025, 0.14, 0.52, 0.88)
			var roll := deg_to_rad((1.8 * sin(time * 0.47 + 0.7) + 0.6 * sin(time * 0.21 + 2.2) \
				+ 0.9 * shift + 0.7 * settle) * idle_weight)
			var nod := deg_to_rad((0.5 + 0.5 * breath) * idle_weight)
			var head_tilt := Quaternion(facing.normalized(), roll) \
				* Quaternion(wall_frame.x.normalized(), nod)
			head_goal = Basis(head_tilt) * head_goal
		head_world.basis = head_world.basis.orthonormalized().slerp(head_goal, wall_mix)
		skel.set_bone_global_pose(_head_bone, skel_inv * head_world)


func _apply_ledge_ik(skel: Skeleton3D) -> void:
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	if runner_body != null and runner_body.adaptive_grounded_movement:
		# Landed hands follow the support seen at this render time. Reaching hands
		# still use their sampled path and deliberate lift above the surface.
		var scale := skel_world.basis.get_scale().abs()
		var scale_val := scale[scale.max_axis_index()]
		for arm in _arms:
			if not arm.active or arm.shimmy_reaching or not arm.grip.is_valid():
				continue
			var grip_frame := arm.grip.world_transform(true)
			var palm_height := 0.014 if parkour_state == "SpeedVault" else 0.0278
			arm.wrist_world = grip_frame.origin + (
				grip_frame.basis.y * palm_height + grip_frame.basis.z * 0.0342
			) * scale_val
			arm.hand_basis_world = (grip_frame.basis * arm.rest_basis.inverse()).orthonormalized()

	var chains: Array = [[], []]
	var arm_reach := [0.0, 0.0]
	var one_hand_free_side := -1
	if _traversal_one_hand_catch_weight > 0.001 \
		and _traversal_one_hand_catch_side >= 0 and _traversal_one_hand_catch_side < 2:
		one_hand_free_side = 1 - _traversal_one_hand_catch_side
	for side in 2:
		if not _arms[side].active and side != one_hand_free_side:
			continue
		var c: Array[Transform3D] = []
		for i in 3:
			c.append(skel_world * skel.get_bone_global_pose(_arms[side].bones[i]))
		chains[side] = c
		var length := c[0].origin.distance_to(c[1].origin) + c[1].origin.distance_to(c[2].origin)
		arm_reach[side] = 0.95 * length

	# 3-pass chest reach projection so rounded corners never leave a hand hovering
	var body_shift := Vector3.ZERO
	var reach_order: Array[int] = [0, 1]
	if _can_override_traversal_lead_hand() \
		and _traversal_pose_blend > 0.005 and _traversal_snapshot_sample.active \
		and _traversal_snapshot_sample.lead_limb >= 0 \
		and _traversal_snapshot_sample.lead_limb < 2:
		var traversal_lead := _traversal_snapshot_sample.lead_limb
		reach_order = [traversal_lead, 1 - traversal_lead]
	elif _arms[0].shimmy_reaching != _arms[1].shimmy_reaching:
		var reaching_side := 0 if _arms[0].shimmy_reaching else 1
		reach_order = [reaching_side, 1 - reaching_side]
	for _pass in 3:
		for side: int in reach_order:
			if not _arms[side].active or side == one_hand_free_side:
				continue
			var shoulder_pos: Vector3 = chains[side][0].origin
			var reach_vec := _arms[side].wrist_world - shoulder_pos - body_shift
			var dist := reach_vec.length()
			if dist > arm_reach[side] and dist > 1e-6:
				body_shift += (reach_vec / dist) * (dist - arm_reach[side])

	var support_reach := 0.0
	for side in 2:
		if side != one_hand_free_side and _arms[side].active:
			support_reach = maxf(support_reach, arm_reach[side])
	var max_shift := 3.5 * support_reach
	if body_shift.length() > max_shift and max_shift > 0.0:
		body_shift = body_shift.normalized() * max_shift
	body_shift *= _ledge_weight
	var rounded_ledge_active := parkour_state in ["LedgeHang", "LedgeShimmy"] and rounded_ledge_pose_weight > 0.05
	if rounded_ledge_active:
		var outward := Vector3(ledge_wall_normal_world.x, 0.0, ledge_wall_normal_world.z).normalized()
		if outward.length_squared() > 1e-6:
			var inward_shift := maxf(0.0, -body_shift.dot(outward))
			var max_inward := LEDGE_MAX_INWARD_ROOT_SHIFT * rounded_ledge_pose_weight
			if inward_shift > max_inward:
				body_shift += outward * (inward_shift - max_inward)
		var max_root_shift := LEDGE_MAX_TOTAL_ROOT_SHIFT * rounded_ledge_pose_weight
		if body_shift.length() > max_root_shift and max_root_shift > 0.0:
			body_shift = body_shift.normalized() * max_root_shift

	if _root_bone >= 0 and body_shift.length_squared() > 1e-8:
		var root_pose := skel.get_bone_global_pose(_root_bone)
		root_pose.origin += skel_inv.basis * body_shift
		skel.set_bone_global_pose(_root_bone, root_pose)

	var actor_basis := runner_body.get_global_transform_interpolated().basis if runner_body else skel_world.basis
	for side: int in reach_order:
		var free_hand_catch := side == one_hand_free_side
		if not _arms[side].active and not free_hand_catch:
			continue
		var c: Array = chains[side]
		for i in 3:
			var t: Transform3D = c[i]
			t.origin += body_shift
			c[i] = t

		var wrist_target := (c[2] as Transform3D).origin
		if _arms[side].active:
			wrist_target = wrist_target.lerp(_arms[side].wrist_world, _ledge_weight)
			if parkour_state == "MantleUp" and runner_body != null \
					and runner_body.adaptive_grounded_movement and mantle_alpha > MANTLE_HAND_RELEASE_START:
				# Lift away from the lip while the authored recovery takes over.
				var release_lift := 0.035 * sin(PI * (1.0 - _ledge_weight))
				wrist_target += _arms[side].active_frame_world.basis.y * release_lift
		if free_hand_catch:
			var outward := Vector3(ledge_wall_normal_world.x, 0.0, ledge_wall_normal_world.z).normalized()
			if outward.length_squared() < 1e-6:
				outward = actor_basis.z.normalized()
			var side_sign := -1.0 if side == 0 else 1.0
			var off_grip_target := (c[0] as Transform3D).origin \
				+ actor_basis.x.normalized() * (side_sign * 0.12) \
				+ actor_basis.y.normalized() * 0.015 + outward * 0.055
			wrist_target = wrist_target.lerp(off_grip_target, _traversal_one_hand_catch_weight)
		# Elbow pole points back (+Z), outward (+/-X), and slightly down (-Y) in Godot actor space
		var pole_local := Vector3(0.13 if side == 1 else -0.13, -0.09, 0.10)
		var pole_world := actor_basis * pole_local
		if rounded_ledge_active:
			var outward := Vector3(ledge_wall_normal_world.x, 0.0, ledge_wall_normal_world.z).normalized()
			var side_sign := 1.0 if side == 1 else -1.0
			pole_world = outward * 0.18 + actor_basis.x.normalized() * side_sign * 0.08 - Vector3.UP * 0.05

		var solved := TwoBoneIK.solve_chain(
			c[0], c[1], c[2], wrist_target, pole_world,
			rounded_ledge_active, LEDGE_MAX_SHOULDER_PROTRACTION * rounded_ledge_pose_weight
		)
		var hand_grip_weight := _ledge_weight if _arms[side].active else 0.0
		if free_hand_catch:
			hand_grip_weight *= 1.0 - _traversal_one_hand_catch_weight
		var hand_q := (c[2] as Transform3D).basis.get_rotation_quaternion().slerp(
			_arms[side].hand_basis_world.get_rotation_quaternion(), hand_grip_weight
		)
		var tip_t: Transform3D = solved["tip"]
		tip_t.basis = Basis(hand_q).orthonormalized()

		skel.set_bone_global_pose(_arms[side].bones[0], skel_inv * (solved["upper"] as Transform3D))
		skel.set_bone_global_pose(_arms[side].bones[1], skel_inv * (solved["lower"] as Transform3D))
		skel.set_bone_global_pose(_arms[side].bones[2], skel_inv * tip_t)


func _apply_ledge_gaze_pose(skel: Skeleton3D) -> void:
	var inward := Vector3(-ledge_wall_normal_world.x, 0.0, -ledge_wall_normal_world.z).normalized()
	if inward.length_squared() <= 1e-8:
		return
	var gaze_direction := _ledge_gaze_direction_blend
	var right := inward.cross(Vector3.UP).normalized()
	if right.length_squared() <= 1e-8:
		return
	var side_turn := LEDGE_GAZE_SIDE_TURN if gaze_direction < 0.0 else 0.0
	var pitch := LEDGE_GAZE_PITCH * signf(gaze_direction)
	var level := inward * cos(side_turn) + right * sin(side_turn)
	var facing := (level * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
	var gaze_weight := absf(gaze_direction)
	var gaze_basis := TwoBoneIK.basis_from_forward_up(facing, Vector3.UP)
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	if _neck_bone >= 0:
		var neck_world := skel_world * skel.get_bone_global_pose(_neck_bone)
		var neck_goal := gaze_basis * _wall_neck_bind_offset
		var neck_weight := gaze_weight * (0.38 if _head_bone >= 0 else 1.0)
		neck_world.basis = neck_world.basis.orthonormalized().slerp(neck_goal, neck_weight)
		skel.set_bone_global_pose(_neck_bone, skel_inv * neck_world)
	if _head_bone >= 0:
		var head_world := skel_world * skel.get_bone_global_pose(_head_bone)
		var head_goal := gaze_basis * _wall_head_bind_offset
		head_world.basis = head_world.basis.orthonormalized().slerp(head_goal, gaze_weight)
		skel.set_bone_global_pose(_head_bone, skel_inv * head_world)


func _apply_traversal_snapshot_pose(skel: Skeleton3D) -> void:
	var snapshot := _traversal_snapshot_sample
	if runner_body == null or not snapshot.active \
		or snapshot.phase not in [&"shimmy", &"preload", &"push", &"catch", &"hang"]:
		return
	var pose_weight := clampf(_traversal_pose_blend, 0.0, 1.0)
	var actor_basis := runner_body.get_global_transform_interpolated().basis.orthonormalized()
	var direction := snapshot.direction_world
	if direction.length_squared() < 0.0001:
		direction = snapshot.destination_world_anchor - snapshot.source_world_anchor
	direction = direction.normalized() if direction.length_squared() > 0.0001 else -actor_basis.z
	var local_direction := actor_basis.inverse() * direction
	var travel_sign := signf(local_direction.x)
	if is_zero_approx(travel_sign):
		travel_sign = -1.0 if snapshot.support_side == 0 else 1.0
	var support_sign := -1.0 if snapshot.support_side == 0 else 1.0
	var progress := clampf(snapshot.progress, 0.0, 1.0)
	var load := 0.0
	var followthrough := 0.0
	var push := 0.0
	var catch := 0.0
	match snapshot.phase:
		&"shimmy":
			load = smoothstep(0.0, 0.18, progress) * (1.0 - smoothstep(0.31, 0.55, progress))
			followthrough = smoothstep(ParkourTraversalSnapshot.SHIMMY_CATCH_PROGRESS, 0.88, progress) \
				* (1.0 - smoothstep(0.93, 1.0, progress))
			if not snapshot.committed:
				followthrough = 0.0
			catch = smoothstep(0.86, 0.99, progress)
		&"preload":
			load = smoothstep(0.0, 1.0, clampf(snapshot.preload_progress, 0.0, 1.0))
		&"push":
			load = 1.0 - smoothstep(0.0, 0.24, progress)
			push = sin(PI * smoothstep(0.0, 0.90, progress))
			catch = smoothstep(0.78, 0.92, progress)
		&"catch":
			catch = maxf(smoothstep(0.78, 0.92, progress), _traversal_catch_settle_weight)
		&"hang":
			catch = _traversal_catch_settle_weight
	if snapshot.support_side < 0:
		load = 0.0
		followthrough = 0.0
	var shift := actor_basis.x * (support_sign * 0.052 * load) \
		+ direction * (0.025 * followthrough + 0.012 * push) \
		- actor_basis.y * (0.012 * load + 0.030 * catch)
	if shift.length() > 0.060:
		shift = shift.normalized() * 0.060
	shift = _limit_traversal_shift_by_support_arm(skel, shift, snapshot.support_side)
	if _pelvis_bone >= 0 and shift.length_squared() > 0.000001:
		var skel_world := skel.get_global_transform_interpolated()
		var skel_inv := skel_world.affine_inverse()
		var pelvis_world := skel_world * skel.get_bone_global_pose(_pelvis_bone)
		pelvis_world.origin += shift * pose_weight
		var pelvis_yaw := Quaternion(
			actor_basis.y,
			deg_to_rad(support_sign * 2.0 * load + travel_sign * 3.0 * followthrough) * pose_weight
		)
		pelvis_world.basis = (Basis(pelvis_yaw) * pelvis_world.basis).orthonormalized()
		skel.set_bone_global_pose(_pelvis_bone, skel_inv * pelvis_world)
	if _spine_bone >= 0 and (load > 0.001 or followthrough > 0.001 or push > 0.001):
		var skel_world := skel.get_global_transform_interpolated()
		var skel_inv := skel_world.affine_inverse()
		var spine_world := skel_world * skel.get_bone_global_pose(_spine_bone)
		var counterturn := Quaternion(
			actor_basis.y,
			deg_to_rad(-support_sign * 5.0 * load - travel_sign * 3.0 * followthrough) * pose_weight
		)
		spine_world.basis = (Basis(counterturn) * spine_world.basis).orthonormalized()
		skel.set_bone_global_pose(_spine_bone, skel_inv * spine_world)
	_apply_traversal_trailing_shoe(skel, actor_basis, direction, maxf(load, maxf(push, catch)) * pose_weight, snapshot.lead_limb, travel_sign)


func _limit_traversal_shift_by_support_arm(skel: Skeleton3D, shift: Vector3, support_side: int) -> Vector3:
	if shift.length_squared() < 0.000001 or support_side < 0 or support_side >= 2 \
		or not _arms[support_side].active:
		return shift
	var arm := _arms[support_side]
	var skel_world := skel.get_global_transform_interpolated()
	var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
	var elbow := skel_world * skel.get_bone_global_pose(arm.bones[1])
	var hand := skel_world * skel.get_bone_global_pose(arm.bones[2])
	var reach := upper.origin.distance_to(elbow.origin) + elbow.origin.distance_to(hand.origin)
	if reach < 0.001:
		return Vector3.ZERO
	var target := arm.wrist_world
	if target.length_squared() < 0.0001:
		target = _traversal_snapshot_sample.source_world_anchor
	var max_shift := shift.length()
	var direction := shift / max_shift
	var low := 0.0
	var high := max_shift
	for _iteration in 7:
		var probe := (low + high) * 0.5
		if target.distance_to(upper.origin + direction * probe) <= reach * 0.96:
			low = probe
		else:
			high = probe
	return direction * low


func _apply_traversal_trailing_shoe(
	skel: Skeleton3D, actor_basis: Basis, direction: Vector3,
	weight: float, lead_limb: int, travel_sign: float
) -> void:
	if weight <= 0.001 or _leg_bones.size() != 2:
		return
	var side := 0 if travel_sign > 0.0 else 1
	if absf((actor_basis.inverse() * direction).x) < 0.18:
		side = 0 if _traversal_snapshot_sample.support_side == 1 else 1
	if lead_limb >= 2 and lead_limb <= 3 and side == lead_limb - 2:
		side = 1 - side
	var bones := _leg_bones[side]
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	var upper := skel_world * skel.get_bone_global_pose(bones[0])
	var lower := skel_world * skel.get_bone_global_pose(bones[1])
	var ankle := skel_world * skel.get_bone_global_pose(bones[2])
	var side_sign := -1.0 if side == 0 else 1.0
	var trailing_target := ankle.origin - direction * (0.050 * weight) \
		+ actor_basis.z * (0.018 * weight) + actor_basis.y * (0.012 * weight)
	var pole := (actor_basis * Vector3(side_sign * 0.72, 0.08, 1.0)).normalized()
	var solved := TwoBoneIK.solve_chain(upper, lower, ankle, trailing_target, pole, true, 0.02)
	var blend := clampf(weight * 0.55, 0.0, 0.55)
	skel.set_bone_global_pose(bones[0], skel_inv * _blend_world_pose(upper, solved["upper"] as Transform3D, blend))
	skel.set_bone_global_pose(bones[1], skel_inv * _blend_world_pose(lower, solved["lower"] as Transform3D, blend))
	skel.set_bone_global_pose(bones[2], skel_inv * _blend_world_pose(ankle, solved["tip"] as Transform3D, blend))


func _apply_balance_rope_grip(skel: Skeleton3D) -> void:
	var skel_world := skel.get_global_transform_interpolated()
	var skel_inv := skel_world.affine_inverse()
	for side in 2:
		var grip := runner_body.get_balance_rope_grip(side)
		if grip.w <= 0.001:
			continue
		var arm := _arms[side]
		var upper := skel_world * skel.get_bone_global_pose(arm.bones[0])
		var lower := skel_world * skel.get_bone_global_pose(arm.bones[1])
		var wrist := skel_world * skel.get_bone_global_pose(arm.bones[2])
		var target := Vector3(grip.x, grip.y, grip.z)
		var normal := runner_body.get_balance_rope_grip_normal(target)
		var elbow := (-runner_body.global_basis.z * 0.22 - Vector3.UP * 0.6)
		var solved := TwoBoneIK.solve_chain(upper, lower, wrist, wrist.origin.lerp(target, grip.w), elbow, true, 0.05)
		var hand: Transform3D = solved["tip"]
		var fingers := Vector3.DOWN.rotated(normal, 0.30 if side == 0 else -0.30)
		var palm := TwoBoneIK.basis_from_forward_up(fingers, normal) * arm.rest_basis.inverse()
		hand.basis = wrist.basis.orthonormalized().slerp(palm.orthonormalized(), grip.w)
		skel.set_bone_global_pose(arm.bones[0], skel_inv * (solved["upper"] as Transform3D))
		skel.set_bone_global_pose(arm.bones[1], skel_inv * (solved["lower"] as Transform3D))
		skel.set_bone_global_pose(arm.bones[2], skel_inv * hand)


static func rope_swing_backflip_pose_weights(progress: float) -> Vector3:
	var t := clampf(progress, 0.0, 1.0)
	var extension := 1.0 - smoothstep(0.0, 0.14, t)
	var tuck := smoothstep(0.02, 0.16, t) * (1.0 - smoothstep(0.38, 0.78, t))
	var opening := smoothstep(0.30, 0.98, t)
	return Vector3(extension, tuck, opening)


static func rope_swing_backflip_arm_open_weight(progress: float) -> float:
	var t := clampf(progress, 0.0, 1.0)
	var opening := rope_swing_backflip_pose_weights(t).z
	return maxf(opening, smoothstep(0.02, 0.13, t))


func _cache_rope_swing_release_pose(skel: Skeleton3D) -> void:
	if _rope_swing_release_local_poses.size() != 6:
		_rope_swing_release_local_poses.resize(6)
	for side in 2:
		for joint in 3:
			_rope_swing_release_local_poses[side * 3 + joint] = skel.get_bone_global_pose(_arms[side].bones[joint])
	_rope_swing_release_pose_valid = true


func _apply_rope_swing_release_blend(skel: Skeleton3D, delta: float) -> void:
	if parkour_state != "Locomotion" or not _rope_swing_release_pose_valid:
		return
	if not _rope_swing_release_blend_active:
		_rope_swing_release_blend_active = true
		_rope_swing_release_blend_elapsed = 0.0
	var weight := 1.0 - smoothstep(
		0.0, ROPE_SWING_RELEASE_BLEND_DURATION, _rope_swing_release_blend_elapsed
	)
	for side in 2:
		for joint in 3:
			var bone := _arms[side].bones[joint]
			var current := skel.get_bone_global_pose(bone)
			var release_pose := _rope_swing_release_local_poses[side * 3 + joint]
			skel.set_bone_global_pose(bone, _blend_world_pose(current, release_pose, weight))
	_rope_swing_release_blend_elapsed += maxf(delta, 0.0)
	if _rope_swing_release_blend_elapsed >= ROPE_SWING_RELEASE_BLEND_DURATION:
		clear_rope_swing_release_pose()


func _apply_rope_swing_landing_bounce_pose(skel: Skeleton3D, delta: float) -> void:
	if not _rope_swing_landing_bounce_active:
		return
	if runner_body == null or parkour_state != "Locomotion" or not runner_body.is_on_floor():
		clear_rope_swing_landing_bounce()
		return
	var weights := rope_swing_landing_bounce_weights(_rope_swing_landing_bounce_elapsed)
	var compression := weights.x
	var rebound := weights.y
	var skeleton_world := skel.global_transform
	var skeleton_inverse := skeleton_world.affine_inverse()
	var actor_right := skeleton_world.basis.orthonormalized().x.normalized()
	if _pelvis_bone >= 0:
		var pelvis := skeleton_world * skel.get_bone_global_pose(_pelvis_bone)
		pelvis.origin += Vector3.UP * (-0.012 * compression + 0.008 * rebound)
		skel.set_bone_global_pose(_pelvis_bone, skeleton_inverse * pelvis)
	_rotate_bone_pose_world(
		skel, skeleton_world, skeleton_inverse, _spine_bone, actor_right,
		deg_to_rad(-2.0 * compression + 1.5 * rebound)
	)
	for side in 2:
		var bones := _leg_bones[side]
		var hip_pitch := deg_to_rad(2.0 * compression - 1.0 * rebound)
		var knee_pitch := deg_to_rad(-12.0 * compression + 4.0 * rebound)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, bones[0], actor_right, hip_pitch)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, bones[1], actor_right, knee_pitch)
	_rope_swing_landing_bounce_elapsed += maxf(delta, 0.0)
	if _rope_swing_landing_bounce_elapsed >= ROPE_SWING_LANDING_BOUNCE_DURATION:
		clear_rope_swing_landing_bounce()


func _apply_rope_swing_pump_pose(skel: Skeleton3D) -> void:
	if runner_body == null:
		return
	var sample := runner_body.get_rope_swing_pump_sample()
	var angle_phase := clampf(sample.x, -1.0, 1.0)
	var speed_phase := clampf(sample.y, -1.0, 1.0)
	var load := smoothstep(0.10, 0.78, absf(speed_phase))
	var skeleton_world := skel.global_transform
	var skeleton_inverse := skeleton_world.affine_inverse()
	var actor_basis := skeleton_world.basis.orthonormalized()
	var right := actor_basis.x.normalized()
	var spine_pitch := deg_to_rad(8.0 * angle_phase - 2.5 * speed_phase)
	var pelvis_pitch := deg_to_rad(-3.0 * angle_phase)
	_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, _pelvis_bone, right, pelvis_pitch)
	_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, _spine_bone, right, spine_pitch)
	for side in 2:
		var bones := _leg_bones[side]
		var hip_pitch := deg_to_rad(ROPE_SWING_MAX_PUMP_TUCK_DEG * load - 4.0 * (1.0 - load))
		var knee_pitch := deg_to_rad(-42.0 * load)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, bones[0], right, hip_pitch)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, bones[1], right, knee_pitch)


func _apply_rope_swing_backflip_pose(skel: Skeleton3D, progress: float) -> void:
	var weights := rope_swing_backflip_pose_weights(progress)
	var extension := weights.x
	var tuck := weights.y
	var opening := weights.z
	var arm_opening := rope_swing_backflip_arm_open_weight(progress)
	var skeleton_world := skel.global_transform
	var skeleton_inverse := skeleton_world.affine_inverse()
	var actor_basis := skeleton_world.basis.orthonormalized()
	var right := actor_basis.x.normalized()
	var forward := -actor_basis.z.normalized()
	var spine_pitch := deg_to_rad(5.0 * extension - 15.0 * tuck + 2.0 * opening)
	var pelvis_pitch := deg_to_rad(-5.0 * tuck + 2.0 * opening)
	_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, _pelvis_bone, right, pelvis_pitch)
	_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, _spine_bone, right, spine_pitch)
	for side in 2:
		var bones := _leg_bones[side]
		var hip_pitch := deg_to_rad(-8.0 * extension + BACKFLIP_HIP_TUCK_DEG * tuck)
		var knee_pitch := deg_to_rad(-BACKFLIP_KNEE_TUCK_DEG * tuck)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, bones[0], right, hip_pitch)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, bones[1], right, knee_pitch)
		var side_sign := -1.0 if side == 0 else 1.0
		var upper_arm := _arms[side].bones[0]
		var lower_arm := _arms[side].bones[1]
		var arm_pitch := deg_to_rad(-BACKFLIP_ARM_TUCK_DEG * tuck)
		var elbow_pitch := deg_to_rad(BACKFLIP_ELBOW_TUCK_DEG * tuck)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, upper_arm, right, arm_pitch)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, lower_arm, right, elbow_pitch)
		var arm_open := deg_to_rad(26.0 * arm_opening * -side_sign)
		_rotate_bone_pose_world(skel, skeleton_world, skeleton_inverse, upper_arm, forward, arm_open)


func _rotate_bone_pose_world(
	skel: Skeleton3D,
	skeleton_world: Transform3D,
	skeleton_inverse: Transform3D,
	bone: int,
	axis: Vector3,
	angle: float
) -> void:
	if bone < 0 or absf(angle) < 0.0001 or axis.length_squared() < 0.0001:
		return
	var bone_world := skeleton_world * skel.get_bone_global_pose(bone)
	bone_world.basis = (Basis(Quaternion(axis.normalized(), angle)) * bone_world.basis).orthonormalized()
	skel.set_bone_global_pose(bone, skeleton_inverse * bone_world)


func _apply_rope_swing_grips(skel: Skeleton3D) -> void:
	var weight := runner_body.get_rope_swing_grip_weight()
	if weight <= 0.001:
		return
	var skel_world := skel.global_transform
	var skel_inv := skel_world.affine_inverse()
	for side in 2:
		var target := runner_body.get_rope_swing_hand_target(side)
		if not target.is_finite():
			continue
		var bones := _arms[side].bones
		var upper := skel_world * skel.get_bone_global_pose(bones[0])
		var lower := skel_world * skel.get_bone_global_pose(bones[1])
		var wrist := skel_world * skel.get_bone_global_pose(bones[2])
		var pole := skel_world.basis * Vector3(-0.2 if side == 0 else 0.2, -0.3, 0.05)
		var solved := TwoBoneIK.solve_chain(upper, lower, wrist, wrist.origin.lerp(target, weight), pole, true, 0.06)
		var hand: Transform3D = solved["tip"]
		hand.basis = wrist.basis
		skel.set_bone_global_pose(bones[0], skel_inv * (solved["upper"] as Transform3D))
		skel.set_bone_global_pose(bones[1], skel_inv * (solved["lower"] as Transform3D))
		skel.set_bone_global_pose(bones[2], skel_inv * hand)
