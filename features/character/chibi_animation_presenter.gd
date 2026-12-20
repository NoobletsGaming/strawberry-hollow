class_name ChibiAnimationPresenter
extends Node

## Poses the rig from resolved motion. The motor owns all collision and root movement.

const ChibiStrideStateScript := preload("res://features/character/chibi_stride_state.gd")
const ChibiWalkContact := preload("res://features/character/chibi_walk_contact.gd")
const ChibiJogContact := preload("res://features/character/chibi_jog_contact.gd")
const ChibiAccessoryMotionScript := preload("res://features/character/chibi_accessory_motion.gd")
const HeroFaceScript := preload("res://features/character/hero_face.gd")
const ChibiSlothMountScript := preload("res://features/character/chibi_sloth_mount.gd")
const ChibiSlothDismountScript := preload("res://features/character/chibi_sloth_dismount.gd")
const CHARACTER_LIBRARY_NAME: StringName = &"chibi"
const UAL_LIBRARY_PATH := "res://assets/characters/animations/chibi_ual_library.tres"
const WALK_SPEED := 1.8
const JOG_SPEED := 3.2
const RUN_SPEED := 4.8
const IDLE_BLEND_SPEED := 0.16
const GAIT_BLEND_RESPONSE := 12.0
const WALK_JOG_CLEARANCE := 0.026
const JOG_RUN_CLEARANCE := 0.032
const GAIT_DECELERATION := 30.0
const AIRBORNE_SPEED_EPSILON := 0.02
const LAND_BLEND_OUT_SECONDS := 0.46
const BLEND_TIME := 0.12
const BALANCE_BLEND_TIME := 0.14
const TAKEOFF_BLEND_TIME := 0.06
const MAX_LEAN_RADIANS := deg_to_rad(25.0)
const LEAN_RESPONSE := 12.0
const TRAVEL_TURN_RATE := deg_to_rad(720.0)
const CRUISE_TURN_RESPONSE := 14.0
const TRAVEL_HEADING_EPSILON := deg_to_rad(0.05)
const PIVOT_OPPOSITION_DOT := -0.65
const PIVOT_INPUT_COHERENCE_DOT := 0.95
const FRONTAL_WALL_DOT := 0.94
const TRAVEL_BANK_MAX := deg_to_rad(18.0)
const START_LOAD_MAX := deg_to_rad(9.0)
const BRAKE_RECOVERY_MAX := deg_to_rad(6.0)
const BRAKE_PRESENTATION_SECONDS := 0.20
const DIRECTION_CHANGE_THRESHOLD := deg_to_rad(12.0)
const DIRECTION_BLEND_PHASES := 0.25
const REST_BEFORE_PUSH := 0.18
const MAX_DIRECTION_RATE := 21.0
const CUT_INTENT_DOT := 0.7071068
const CUT_TRAVEL_DOT := 0.6427876
const CUT_MIN_SPEED := 0.8
const CUT_PLANT_SECONDS := 0.10
const CUT_PUSH_SECONDS := 0.20
const CUT_COOLDOWN_SECONDS := 0.34
const CUT_PLANT_WEIGHT := 0.64
const CUT_PUSH_WEIGHT := 0.36
const CUT_RELEASE_SECONDS := 0.06
const UAL_PELVIS_LIFT_M := 0.064
const UAL_MAX_RATE := 2.0
const NATIVE_RUN_CYCLE_METRES := 1.52448
const PRACTICE_RUN_CYCLE_METRES := 1.92
const CUT_OVERLAY_BONES: Array[StringName] = [
	&"pelvis", &"spine_01", &"spine_02",
	&"thigh_l", &"calf_l", &"foot_l", &"ball_l",
	&"thigh_r", &"calf_r", &"foot_r", &"ball_r",
]

const MODEL_CLIPS: Dictionary = {
	&"Idle": &"Anim_Chibi_Idle",
	&"Run_Fwd": &"Anim_Chibi_Run",
	&"Jump_Start": &"Anim_Chibi_JumpStart",
	&"Jump": &"Anim_Chibi_FallLoop",
	&"Jump_Land": &"Anim_Chibi_LandSoft",
	&"Slide": &"Anim_Chibi_Slide",
	&"LandRoll": &"Anim_Chibi_LandRoll",
	&"BeamIdle": &"Anim_Chibi_BeamIdle",
	&"BeamWalk": &"Anim_Chibi_BeamWalk",
	&"ZipGlide": &"Anim_Chibi_ZipGlide",
	&"SlothHang": &"Anim_Chibi_SlothHang",
	&"LedgeHang": &"Anim_Chibi_LedgeHang",
	&"SlothCrawl": &"Anim_Chibi_SlothCrawl",
	&"RopeSwing": &"Anim_Chibi_RopeSwing",
	&"RopeSwingFwd": &"Anim_Chibi_RopeSwingFwd",
	&"RopeSwingBack": &"Anim_Chibi_RopeSwingBack",
	&"Swim_Fwd": &"Anim_Chibi_Swim",
	&"Swim_Idle": &"Anim_Chibi_Swim",
	&"SurfaceSwim": &"Anim_Chibi_SurfaceSwim",
	&"TreadWater": &"Anim_Chibi_TreadWater",
}
const UAL_CLIPS: Dictionary = {
	&"Swim_Fwd": &"Swim_Fwd",
	&"Swim_Idle": &"Swim_Idle",
	&"Pivot_Left": &"Turn90_L",
	&"Pivot_Right": &"Turn90_R",
	&"Walk_Fwd": &"Walk_Fwd",
	&"Walk_Back": &"Walk_Bwd",
	&"Walk_Left": &"Walk_L",
	&"Walk_Right": &"Walk_R",
	&"Walk_FL": &"Walk_Fwd_L",
	&"Walk_FR": &"Walk_Fwd_R",
	&"Walk_BL": &"Walk_Bwd_L",
	&"Walk_BR": &"Walk_Bwd_R",
	&"Jog_Fwd": &"Jog_Fwd",
	&"Jog_Back": &"Jog_Bwd",
	&"Jog_Left": &"Jog_Left",
	&"Jog_Right": &"Jog_Right",
	&"Jog_FL": &"Jog_Fwd_L",
	&"Jog_FR": &"Jog_Fwd_R",
	&"Jog_BL": &"Jog_Bwd_L",
	&"Jog_BR": &"Jog_Bwd_R",
}
const PRACTICE_CLIPS: Dictionary = {
	&"Walk_Fwd": "res://assets/characters/animations/practice/Walk_Fwd.res",
	&"Walk_Back": "res://assets/characters/animations/practice/Walk_Back.res",
	&"Walk_Left": "res://assets/characters/animations/practice/Walk_Left.res",
	&"Walk_Right": "res://assets/characters/animations/practice/Walk_Right.res",
	&"Walk_FL": "res://assets/characters/animations/practice/Walk_FL.res",
	&"Walk_FR": "res://assets/characters/animations/practice/Walk_FR.res",
	&"Walk_BL": "res://assets/characters/animations/practice/Walk_BL.res",
	&"Walk_BR": "res://assets/characters/animations/practice/Walk_BR.res",
	&"Jog_Left": "res://assets/characters/animations/practice/Jog_Left.res",
	&"Jog_Right": "res://assets/characters/animations/practice/Jog_Right.res",
	&"Run_Fwd": "res://assets/characters/animations/practice/Run_Fwd.res",
	&"Run_Back": "res://assets/characters/animations/practice/Run_Back.res",
	&"Run_Left": "res://assets/characters/animations/practice/Run_Left.res",
	&"Run_Right": "res://assets/characters/animations/practice/Run_Right.res",
	&"Run_FL": "res://assets/characters/animations/practice/Run_FL.res",
	&"Run_FR": "res://assets/characters/animations/practice/Run_FR.res",
	&"Run_BL": "res://assets/characters/animations/practice/Run_BL.res",
	&"Run_BR": "res://assets/characters/animations/practice/Run_BR.res",
	&"Brake_L": "res://assets/characters/animations/practice/Brake_L.res",
	&"Brake_R": "res://assets/characters/animations/practice/Brake_R.res",
	&"Push_L": "res://assets/characters/animations/practice/Push_L.res",
	&"Push_R": "res://assets/characters/animations/practice/Push_R.res",
	&"Plant_L": "res://assets/characters/animations/practice/Plant_L.res",
	&"Plant_R": "res://assets/characters/animations/practice/Plant_R.res",
}
const DIRECTION_SUFFIXES: Array[StringName] = [
	&"Fwd", &"Back", &"Left", &"Right", &"FL", &"FR", &"BL", &"BR",
]
const DIRECTION_POSITIONS: Dictionary = {
	&"Fwd": Vector2(0.0, 1.0),
	&"Back": Vector2(0.0, -1.0),
	&"Left": Vector2(-1.0, 0.0),
	&"Right": Vector2(1.0, 0.0),
	&"FL": Vector2(-0.7071068, 0.7071068),
	&"FR": Vector2(0.7071068, 0.7071068),
	&"BL": Vector2(-0.7071068, -0.7071068),
	&"BR": Vector2(0.7071068, -0.7071068),
}
const DIRECTION_RING: Array[StringName] = [
	&"Fwd", &"FR", &"Right", &"BR", &"Back", &"BL", &"Left", &"FL",
]
const CONTACT_PHASE: Dictionary = {
	# UAL's measured left-foot contact phase; custom clips use 0 and 0.5.
	&"Walk_Fwd": 0.36, &"Walk_Back": 0.63,
	&"Walk_Left": 0.68, &"Walk_Right": 0.68,
	&"Walk_FL": 0.36, &"Walk_FR": 0.36,
	&"Walk_BL": 0.60, &"Walk_BR": 0.63,
	&"Jog_Fwd": 0.12, &"Jog_Back": 0.84,
	&"Jog_Left": 0.20, &"Jog_Right": 0.65,
	&"Jog_FL": 0.12, &"Jog_FR": 0.12,
	&"Jog_BL": 0.84, &"Jog_BR": 0.85,
	&"Run_Fwd": 0.0, &"Run_Back": 0.0,
	&"Run_Left": 0.0, &"Run_Right": 0.0,
	&"Run_FL": 0.0, &"Run_FR": 0.0,
	&"Run_BL": 0.0, &"Run_BR": 0.0,
}
const CYCLE_DISTANCE: Dictionary = {
	&"Walk": {
		&"Fwd": 1.35, &"Back": 1.35, &"Left": 0.715, &"Right": 0.715,
		&"FL": 0.855, &"FR": 0.855, &"BL": 0.98, &"BR": 0.98,
	},
	&"Jog": {
		&"Fwd": 1.68, &"Back": 1.06, &"Left": 1.12, &"Right": 1.12,
		&"FL": 1.68, &"FR": 1.68, &"BL": 1.12, &"BR": 1.12,
	},
	&"Run": {
		&"Fwd": NATIVE_RUN_CYCLE_METRES, &"Back": 1.68,
		&"Left": 1.68, &"Right": 1.68, &"FL": 1.68, &"FR": 1.68,
		&"BL": 1.68, &"BR": 1.68,
	},
}
const LOOPING_CLIPS: Array[StringName] = [
	&"Idle", &"Walk_Fwd", &"Walk_Back", &"Walk_Left", &"Walk_Right",
	&"Walk_FL", &"Walk_FR", &"Walk_BL", &"Walk_BR",
	&"Jog_Fwd", &"Jog_Back", &"Jog_Left", &"Jog_Right",
	&"Jog_FL", &"Jog_FR", &"Jog_BL", &"Jog_BR",
	&"Run_Fwd", &"Run_Back", &"Run_Left", &"Run_Right",
	&"Run_FL", &"Run_FR", &"Run_BL", &"Run_BR",
	&"Jump", &"Slide", &"BeamIdle", &"BeamWalk", &"ZipGlide", &"SlothHang", &"SlothCrawl",
	&"RopeSwing", &"RopeSwingFwd", &"RopeSwingBack",
	&"Swim_Fwd", &"Swim_Idle", &"SurfaceSwim", &"TreadWater", &"LedgeHang",
]
const OPTIONAL_POSE_CLIP_NAMES: Array[StringName] = [
	&"BeamIdle", &"BeamWalk", &"ZipGlide", &"SlothHang", &"SlothCrawl",
	&"RopeSwing", &"RopeSwingFwd", &"RopeSwingBack",
	&"Swim_Fwd", &"Swim_Idle", &"SurfaceSwim", &"TreadWater", &"LedgeHang",
]
const BASE_CLIP_NAMES: Array[StringName] = [
	&"Idle", &"Run_Fwd", &"Walk_Fwd", &"Jog_Fwd",
	&"Jump_Start", &"Jump", &"Jump_Land", &"Slide", &"LandRoll",
]
# Retain optional library keys for previews and overrides. Only ACTION_STATES
# may replace the moving gait in the playback graph.
const ACTION_CLIP_NAMES: Array[StringName] = [
	&"Plant_L", &"Plant_R", &"Pivot_Left", &"Pivot_Right",
	&"Brake_L", &"Brake_R", &"Push_L", &"Push_R",
]
const ACTION_STATES: Array[StringName] = [
	&"Push_L", &"Push_R",
]
const TRANSIENT_ACTION_SECONDS: Dictionary = {
	&"Push_L": 0.20, &"Push_R": 0.20,
}

@export var use_ual_library := true
## Optional per-instance Animation overrides keyed by stable local StringName keys.
@export var clip_overrides: Dictionary[StringName, Animation] = {}
## Optional ambient wind in world-space metres per second, for visual follow-through.
@export var wind_velocity := Vector3.ZERO
## Local players present a forward gait aligned with resolved travel.
var face_travel := false

@onready var character: ShCharacter3D = get_parent() as ShCharacter3D
@onready var animation_tree: AnimationTree = get_node("../AnimationTree") as AnimationTree
@onready var visual_pivot: Node3D = get_node("../VisualPivot") as Node3D
@onready var model: Node3D = get_node("../VisualPivot/ChibiModel") as Node3D
@onready var hero_face: HeroFaceScript = get_node_or_null("../HeroFace") as HeroFaceScript

var animation_player: AnimationPlayer
var local_animation_library: AnimationLibrary
var _ual_library: AnimationLibrary
var _playback: AnimationNodeStateMachinePlayback
var _stride_state := ChibiStrideStateScript.new()
var _accessory_motion: ChibiAccessoryMotionScript
## Public diagnostics and independent tuft control after the actor is ready.
var tuft_controller:
	get:
		return _accessory_motion.tuft_controller if _accessory_motion != null else null
var _pose_modifier: ShPoseModifier3D
var _ground_foot_sensor: ShGroundFootSensor
var _was_external_control := false
var _skeleton: Skeleton3D
var ground_foot_mode: ChibiPosePreset.GroundFootMode = ChibiPosePreset.default_ground_foot_mode():
	set(value):
		ground_foot_mode = value
		if _ground_foot_sensor != null:
			_ground_foot_sensor.mode = value as ShGroundFootSensor.Mode
var pose_modifier: ShPoseModifier3D:
	get:
		return _pose_modifier
var pose_receiver: ShPoseReceiver:
	get:
		return _pose_modifier.receiver if _pose_modifier != null else null
var _clip_sources: Dictionary = {}
var _clip_lengths: Dictionary = {}
var _clip_contact_phase: Dictionary = {}
var _clip_contact_key: Dictionary = {}
var _base_pivot_rotation := Vector3.ZERO
var _base_pivot_position := Vector3.ZERO
var _travel_heading := 0.0
var _has_travel_heading := false
var _travel_yaw_offset := 0.0
var _travel_pivot_direction := Vector3.ZERO
var _travel_turn_sign := 1.0
var _travel_body_lean := Vector2.ZERO
var _has_snapshot := false
var _was_grounded := false
var _resolved_speed := 0.0
var _gait_speed := 0.0
var _gait_clearance := 0.0
var _previous_world_velocity := Vector3.ZERO
var _previous_world_intent := Vector3.ZERO
var _action_start_intent := Vector3.ZERO
var _brake_latched := false
var _brake_elapsed := -1.0
var _brake_gait_weight := 0.0
var _brake_recovering := false
var _rest_seconds := 1.0
var _cut_elapsed := 0.0
var _cut_cooldown := 0.0
var _cut_overlay_nodes: Dictionary = {}
var _cut_release_weights: Dictionary = {}
var _cut_release_elapsed := 0.0
var cut_accent_side: StringName = &""
var cut_accent_stage: StringName = &""
var cut_accent_serial := 0
var _has_gait_direction := false
var _direction_blend_active := false
var _display_direction := Vector2(0.0, 1.0)
var _direction_blend_start_phase := 0.0
var _land_elapsed := 0.0
var _action_elapsed := 0.0
var _requested_state: StringName = &"Locomotion"
var _balance_pose_active := false
var _balance_walk_active := false
var _balance_walk_phase := 0.0
var _hang_pose_mode: StringName = &""
var sloth_mount := ChibiSlothMountScript.new()
var _sloth_dismount := ChibiSlothDismountScript.new()
var _hang_swing_amount := 0.0
var _hang_crawl_phase := -1.0
var _climb_kind: StringName = &""
var _climb_progress := 0.0
var _climb_hand_side := 0.0
var _climb_shimmy_velocity := 0.0
var _climb_shimmy_phase := 0.0
var _climb_reach := 0.0
var _swing_pose_mode: StringName = &""
var _swing_lean_radians := 0.0
var _swing_pump_sample := Vector2.ZERO
var _aerial_flip_active := false
var _aerial_flip_pitch := 0.0
var _aerial_flip_progress := 0.0
var _aerial_flip_pivot_height := 0.68
var _pivot_override_active := false
var dive_gear: ChibiDiveGear
var _water: Dictionary = {}
var _hand_tokens: Array[int] = [0, 0]
var _hand_rest_frames: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _swim_ik_suspended := false
var _previous_foot_ik := true
var _previous_body_alignment := true


## Submit the resolved water pose from the movement owner each physics tick.
func set_water_presentation(state: Dictionary) -> void:
	_water = state.duplicate()


## Clear presentation immediately on reset or when the water adapter unbinds.
func clear_water_presentation() -> void:
	_water.clear()
	_release_gear_hands()
	if dive_gear != null:
		dive_gear.reset()
	_set_swim_ik_suspended(false)


func _set_swim_ik_suspended(suspended: bool) -> void:
	if _pose_modifier == null or suspended == _swim_ik_suspended:
		return
	_swim_ik_suspended = suspended
	if suspended:
		_previous_foot_ik = _pose_modifier.foot_ik_enabled
		_previous_body_alignment = _pose_modifier.body_alignment_enabled
		_pose_modifier.foot_ik_enabled = false
		_pose_modifier.body_alignment_enabled = false
	else:
		_pose_modifier.foot_ik_enabled = _previous_foot_ik
		_pose_modifier.body_alignment_enabled = _previous_body_alignment


func get_snorkel_outlet_world() -> Vector3:
	return dive_gear.get_snorkel_outlet_world() if dive_gear != null else Vector3.INF


func _is_swimming() -> bool:
	return bool(_water.get("swimming", false))


func _update_water_gear(delta: float) -> void:
	if dive_gear == null:
		return
	var gear_state := "PoolSwim" if _is_swimming() else "Locomotion"
	if bool(_water.get("gear_fitted", false)):
		gear_state = "SwimMantle"
	dive_gear.advance(delta, gear_state, float(_water.get("wet_depth", 0.0)))
	var receiver := pose_receiver
	if receiver == null or dive_gear.gesture_weight <= 0.001:
		_release_gear_hands()
		return
	for side in 2:
		var lateral := 1.0 if side == 0 else -1.0
		var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
		var fingers := Vector3(-0.30 * lateral, 0.90, -0.21).normalized()
		var normal := Vector3(0.37 * lateral, 0.10, 0.92).normalized()
		var z_axis := -fingers
		var x_axis := normal.cross(z_axis).normalized()
		var y_axis := z_axis.cross(x_axis).normalized()
		var frame := dive_gear.get_grip_frame()
		# The rig's fingers point along their authored rest frame. Rotate that
		# frame toward the rim before submitting the palm contact.
		var palm_basis := frame.basis * Basis(x_axis, y_axis, z_axis) * _hand_rest_frames[side].inverse()
		var point := dive_gear.get_grip(lateral) - frame.basis * fingers * 0.095 + palm_basis * Vector3(0.0, -0.035, 0.0)
		var target := ShSupportTarget.new(
			slot, dive_gear, Transform3D(palm_basis, point),
			ShSupportTarget.Intent.LOCKED, ShSupportTarget.Source.FIXTURE, 30, -1,
			Vector3(lateral * 0.75, -0.50, 0.29), dive_gear.gesture_weight
		)
		target.use_interpolated_transform = false
		if _hand_tokens[side] == 0 or not receiver.update_target(slot, _hand_tokens[side], target):
			_hand_tokens[side] = receiver.acquire(target)


func _release_gear_hands() -> void:
	var receiver := pose_receiver
	if receiver != null:
		for side in 2:
			var slot := ShSupportTarget.SLOT_LEFT_HAND if side == 0 else ShSupportTarget.SLOT_RIGHT_HAND
			if _hand_tokens[side] > 0:
				receiver.release(slot, _hand_tokens[side])
	_hand_tokens = [0, 0]


func _cache_hand_rest_frames(skeleton: Skeleton3D) -> void:
	for side in 2:
		var suffix := "l" if side == 0 else "r"
		var hand := skeleton.find_bone("hand_" + suffix)
		var middle := skeleton.find_bone("hand_" + suffix + "_middle_03")
		var index := skeleton.find_bone("hand_" + suffix + "_index_01")
		var pinky := skeleton.find_bone("hand_" + suffix + "_pinky_01")
		if mini(mini(hand, middle), mini(index, pinky)) < 0:
			continue
		var z := (skeleton.get_bone_global_rest(hand).origin - skeleton.get_bone_global_rest(middle).origin).normalized()
		var spread := skeleton.get_bone_global_rest(pinky).origin - skeleton.get_bone_global_rest(index).origin
		if side == 1:
			spread = -spread
		var y := z.cross(spread).normalized()
		var x := y.cross(z).normalized()
		if x.length_squared() > 0.5 and y.length_squared() > 0.5:
			_hand_rest_frames[side] = Basis(x, y, z)


## Optional posture override for narrow-surface balancing when the model provides
## BeamIdle and BeamWalk clips. Pass walk_phase < 0.0 for the idle balance stance.
func set_balance_presentation(active: bool, walk_phase: float = -1.0) -> void:
	_balance_pose_active = active
	if _accessory_motion != null:
		_accessory_motion.balance_presentation_active = active
	if not active:
		_balance_walk_active = false
		_balance_walk_phase = 0.0
		return
	_balance_walk_active = walk_phase >= 0.0
	if _balance_walk_active:
		_balance_walk_phase = fposmod(walk_phase, 1.0)


## Optional posture override for overhead glide or hang traversal when the model provides
## ZipGlide, SlothHang, or SlothCrawl clips.
## `mode`: `&"zip_glide"`, `&"sloth_hang"`, `&"sloth_crawl"`, or `&""` (off).
## `phase_or_swing`: for `&"zip_glide"`, normalized 0..1 flying/paragliding leg swing amount;
## for `&"sloth_crawl"`, normalized 0..1 crawl cycle phase (< 0 lets the clip loop freely).
func set_hang_presentation(mode: StringName = &"", phase_or_swing: float = 0.0) -> void:
	_hang_pose_mode = mode
	if mode not in [&"sloth_hang", &"sloth_crawl"]:
		sloth_mount.reset()
	if mode == &"zip_glide":
		_hang_swing_amount = clampf(phase_or_swing, 0.0, 1.0)
		_hang_crawl_phase = -1.0
	elif mode == &"sloth_crawl":
		_hang_swing_amount = 0.0
		_hang_crawl_phase = fposmod(phase_or_swing, 1.0) if phase_or_swing >= 0.0 else -1.0
	else:
		_hang_swing_amount = 0.0
		_hang_crawl_phase = -1.0


## Optional posture override for pendulum swing traversal when the model provides
## RopeSwing, RopeSwingFwd, or RopeSwingBack clips.
## `mode`: `&"rope_swing"`, `&"rope_swing_fwd"`, `&"rope_swing_back"`, or `&""` (off).
## Climb-wall station hang and climb-out, shown through the same ledge acting as
## the general traversal: `kind` is `&"ledge_hang"`, `&"mantle"` or `&""` (off).
func set_climb_presentation(
	kind: StringName = &"", progress: float = 0.0, hand_side: float = 0.0,
	shimmy_velocity: float = 0.0, shimmy_phase: float = 0.0, reach: float = 0.0
) -> void:
	_climb_kind = kind
	_climb_reach = clampf(reach, 0.0, 1.0)
	_climb_progress = clampf(progress, 0.0, 1.0)
	_climb_hand_side = hand_side
	_climb_shimmy_velocity = clampf(shimmy_velocity, -1.0, 1.0)
	_climb_shimmy_phase = fposmod(shimmy_phase, 1.0)


func set_swing_presentation(
	mode: StringName = &"",
	lean_radians: float = 0.0,
	pump_sample: Vector2 = Vector2.ZERO
) -> void:
	_swing_pose_mode = mode
	if mode.is_empty():
		_swing_lean_radians = 0.0
		_swing_pump_sample = Vector2.ZERO
	else:
		_swing_lean_radians = lean_radians if is_finite(lean_radians) else 0.0
		_swing_pump_sample = pump_sample if pump_sample.is_finite() else Vector2.ZERO


## Optional visual 360-degree aerial flip pitch and tuck/open acting override.
func set_aerial_flip_presentation(
	active: bool,
	pitch_radians: float = 0.0,
	progress: float = 0.0,
	pivot_height: float = 0.68
) -> void:
	_aerial_flip_active = active
	if not active:
		_aerial_flip_pitch = 0.0
		_aerial_flip_progress = 0.0
		return
	_aerial_flip_pitch = pitch_radians if is_finite(pitch_radians) else 0.0
	_aerial_flip_progress = clampf(progress, 0.0, 1.0) if is_finite(progress) else 0.0
	_aerial_flip_pivot_height = clampf(pivot_height, 0.25, 1.20) if is_finite(pivot_height) else 0.68


func _ready() -> void:
	if character == null or animation_tree == null or visual_pivot == null or model == null:
		push_error("ChibiAnimationPresenter requires a ShCharacter3D, AnimationTree, VisualPivot, and ChibiModel.")
		return
	_base_pivot_rotation = visual_pivot.rotation
	_base_pivot_position = visual_pivot.position
	animation_player = _find_animation_player(model)
	if animation_player == null:
		push_error("ChibiAnimationPresenter could not find Chibi's AnimationPlayer.")
		return
	if animation_player.root_node != NodePath(".."):
		push_error("Chibi's AnimationPlayer root must remain the imported model root (..).")
		return
	if not _mount_character_animations():
		return
	animation_tree.anim_player = animation_tree.get_path_to(animation_player)
	animation_tree.tree_root = _build_animation_graph()
	animation_tree.process_priority = 10
	animation_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	animation_tree.active = true
	_playback = animation_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	if _playback == null:
		push_error("ChibiAnimationPresenter could not access AnimationTree playback.")
		return
	_playback.start(&"Locomotion", true)
	_set_direction(Vector2(0.0, 1.0), 0.0, 0.0)
	_set_locomotion_parameters(0.0)
	_skeleton = model.get_node_or_null("Armature/Skeleton3D") as Skeleton3D
	if _skeleton != null:
		_cache_hand_rest_frames(_skeleton)
		_accessory_motion = ChibiAccessoryMotionScript.new()
		_pose_modifier = ShPoseModifier3D.new()
		_pose_modifier.name = "PoseModifier"
		_pose_modifier.rig_profile = ChibiPosePreset.build_rig_profile(_skeleton)
		_pose_modifier.acting_adapter = _accessory_motion
		_accessory_motion.traversal_receiver = _pose_modifier.receiver
		_accessory_motion.traversal_rig = _pose_modifier.rig_profile
		_pose_modifier.body_alignment_enabled = true
		_pose_modifier.foot_ik_enabled = true
		_pose_modifier.hand_ik_enabled = true
		_skeleton.add_child(_pose_modifier)
		_ground_foot_sensor = ShGroundFootSensor.new()
		_ground_foot_sensor.mode = ground_foot_mode as ShGroundFootSensor.Mode
		_ground_foot_sensor.collision_mask = character.collision_mask
		var gear := ChibiDiveGear.new()
		gear.fit_current_rig = true
		var eyewear := model.find_children("eyewear | *", "MeshInstance3D", true, false)
		if not eyewear.is_empty():
			gear.use_wardrobe_eyewear(eyewear)
		if gear.attach_to(_skeleton):
			dive_gear = gear
		else:
			gear.free()
	character.motion_updated.connect(_on_motion_updated)


## Hold a tuft mood independently of the face. Intensity affects emotion and
## attention; wind and movement follow-through remain active at zero intensity.
func set_tuft_emotion(name: String, intensity: float = 1.0) -> bool:
	return tuft_controller.set_emotion(name, intensity) if tuft_controller != null else false


func clear_tuft_emotion_override() -> void:
	if tuft_controller != null:
		tuft_controller.clear_emotion_override()


func set_tuft_follow_face(enabled: bool) -> void:
	if tuft_controller != null:
		tuft_controller.set_follow_face(enabled)


func set_tuft_attention_target(target: Node3D) -> void:
	if tuft_controller != null:
		tuft_controller.set_attention_target(target)


func set_tuft_intensity(value: float) -> bool:
	return tuft_controller.set_intensity(value) if tuft_controller != null else false


func get_tuft_emotion() -> String:
	return tuft_controller.get_emotion() if tuft_controller != null else "neutral"


func _on_motion_updated(state: ShCharacterSnapshot) -> void:
	_gait_clearance = 0.0
	var delta := get_physics_process_delta_time()
	if delta <= 0.0:
		delta = 1.0 / 60.0
	var external_control := character.is_external_control_active()
	var traversal_node := character.get_node_or_null("TraversalController")
	var traversal_kind: StringName = &""
	if traversal_node != null and traversal_node.has_method("get_active_kind_key"):
		traversal_kind = traversal_node.call("get_active_kind_key") as StringName
	var climbing := traversal_kind.is_empty() and not _climb_kind.is_empty()
	if climbing:
		traversal_kind = _climb_kind
	if hero_face != null:
		hero_face.set_gameplay_state(state, delta, {
			"balancing": _balance_pose_active,
			"traversal": traversal_kind,
			"hang_mode": _hang_pose_mode,
			"swinging": not _swing_pose_mode.is_empty(),
			"flipping": _aerial_flip_active,
		})
	if _accessory_motion != null:
		_accessory_motion.set_expression(hero_face.get_expression() if hero_face != null else "neutral")
	if _pose_modifier != null:
		if state.just_jumped or (external_control and not _was_external_control):
			_pose_modifier.clear_alignment_recovery()
		_pose_modifier.ground_alignment_enabled = state.grounded and not state.just_jumped \
			and not state.rolling and not state.sliding and state.jump_anticipation <= 0.0 \
			and not external_control
	_was_external_control = external_control
	if state.was_reset:
		_was_external_control = false
		clear_water_presentation()
		if _ground_foot_sensor != null and pose_receiver != null:
			_ground_foot_sensor.clear(pose_receiver)
		if _pose_modifier != null:
			_pose_modifier.on_character_reset()
		if _accessory_motion != null:
			_accessory_motion.update_motion(state, wind_velocity, 0.0, delta)
		_has_travel_heading = false
		_travel_yaw_offset = 0.0
		_travel_pivot_direction = Vector3.ZERO
		_travel_turn_sign = 1.0
		_travel_body_lean = Vector2.ZERO
		if face_travel:
			visual_pivot.rotation = _base_pivot_rotation
		visual_pivot.position = _base_pivot_position
		_resolved_speed = 0.0
		_action_start_intent = Vector3.ZERO
		_land_elapsed = 0.0
		_action_elapsed = 0.0
		_brake_latched = false
		_clear_brake_presentation()
		_rest_seconds = 1.0
		_previous_world_velocity = Vector3.ZERO
		_previous_world_intent = Vector3.ZERO
		_cut_elapsed = 0.0
		_cut_cooldown = 0.0
		_abort_cut_overlays()
		_has_gait_direction = false
		_direction_blend_active = false
		_display_direction = Vector2(0.0, 1.0)
		_direction_blend_start_phase = 0.0
		_has_snapshot = false
		_was_grounded = false
		_requested_state = &"Locomotion"
		_balance_pose_active = false
		if _accessory_motion != null:
			_accessory_motion.balance_presentation_active = false
		_balance_walk_active = false
		_balance_walk_phase = 0.0
		_hang_pose_mode = &""
		sloth_mount.reset()
		_sloth_dismount.reset()
		_hang_swing_amount = 0.0
		_hang_crawl_phase = -1.0
		_climb_kind = &""
		_swing_pose_mode = &""
		_swing_lean_radians = 0.0
		_swing_pump_sample = Vector2.ZERO
		_aerial_flip_active = false
		_aerial_flip_pitch = 0.0
		_aerial_flip_progress = 0.0
		_pivot_override_active = false
		_stride_state.reset()
		_set_locomotion_parameters(0.0)
		_set_phase(0.0)
		_playback.start(&"Locomotion", true)
		_apply_weight_visuals(delta)
		_advance_animation_tree(delta)
		return

	_update_water_gear(delta)
	_set_swim_ik_suspended(_is_swimming())
	if _is_swimming() and _ground_foot_sensor != null and pose_receiver != null:
		_ground_foot_sensor.clear(pose_receiver)

	var previous_speed := _resolved_speed
	var current_world_intent := _to_world_vector(state.local_intent, state.facing)
	var current_world_velocity := _to_world_vector(state.local_velocity, state.facing)
	if _rest_seconds >= REST_BEFORE_PUSH and previous_speed < 0.10:
		_has_gait_direction = false
	var direction := Vector2.DOWN if face_travel else _resolved_direction(state)
	var visible_yaw_delta := state.yaw_delta
	if face_travel:
		visible_yaw_delta = _update_travel_heading(state, current_world_velocity, current_world_intent, delta)
	var cycle_direction := _display_direction if _has_gait_direction and not face_travel else direction
	var cycle_distance := _cycle_distance_for(state, cycle_direction)
	_stride_state.update(state, delta, cycle_distance)
	# A drop or a new controller immediately takes over the pose.
	var interrupted := state.grounded or state.sliding or state.rolling or not _hang_pose_mode.is_empty() \
			or character.is_external_control_active() or _aerial_flip_active or not _swing_pose_mode.is_empty()
	var launched := state.just_jumped and _requested_state in [&"SlothHang", &"SlothCrawl"]
	_sloth_dismount.update(_skeleton, launched, interrupted, delta)
	sloth_mount.update(_hang_pose_mode in [&"sloth_hang", &"sloth_crawl"], delta)
	if _accessory_motion != null:
		_accessory_motion.sloth_mount = sloth_mount
		_accessory_motion.sloth_dismount_progress = _sloth_dismount.progress()
		_update_action_support(state)
		_accessory_motion.hang_glide_swing = _hang_swing_amount if _hang_pose_mode == &"zip_glide" else 0.0
		_accessory_motion.swing_pump_active = not _swing_pose_mode.is_empty()
		_accessory_motion.swing_pump_sample = _swing_pump_sample
		_accessory_motion.aerial_flip_progress = _aerial_flip_progress if _aerial_flip_active else -1.0
		if climbing:
			_accessory_motion.traversal_kind = traversal_kind
			_accessory_motion.traversal_progress = _climb_progress
			_accessory_motion.traversal_hand_side = _climb_hand_side
			_accessory_motion.traversal_wall_side = 0.0
			_accessory_motion.traversal_shimmy_velocity = _climb_shimmy_velocity
			_accessory_motion.traversal_shimmy_phase = _climb_shimmy_phase
			_accessory_motion.traversal_reach_weight = _climb_reach
		elif traversal_node != null and traversal_node.has_method("get_active_kind_key"):
			_accessory_motion.traversal_reach_weight = 0.0
			_accessory_motion.traversal_kind = traversal_kind
			_accessory_motion.traversal_progress = float(traversal_node.call("get_traversal_progress"))
			_accessory_motion.traversal_hand_side = float(traversal_node.call("get_hand_side"))
			_accessory_motion.traversal_wall_side = float(traversal_node.call("get_wall_side")) if traversal_node.has_method("get_wall_side") else 0.0
			_accessory_motion.traversal_shimmy_velocity = float(traversal_node.call("get_shimmy_velocity"))
			_accessory_motion.traversal_shimmy_phase = float(traversal_node.call("get_shimmy_phase"))
		else:
			_accessory_motion.traversal_kind = &""
			_accessory_motion.traversal_progress = 0.0
			_accessory_motion.traversal_wall_side = 0.0
			_accessory_motion.traversal_shimmy_velocity = 0.0
			_accessory_motion.traversal_shimmy_phase = 0.0
		_accessory_motion.update_motion(
			state, wind_velocity, _stride_state.phase, delta, _travel_yaw_offset, visible_yaw_delta
		)
		if face_travel:
			_accessory_motion.torso_lean = _travel_lean(state, visible_yaw_delta / delta, delta)
	if _accessory_motion != null and _accessory_motion.traversal_kind == &"ledge_hang":
		_clear_brake_presentation()
		_accessory_motion.torso_lean = Vector2.ZERO
		if _ground_foot_sensor != null and pose_receiver != null:
			_ground_foot_sensor.clear(pose_receiver)
		_set_locomotion_parameters(0.0, 0.0)
		var hang_clip := local_animation_library.has_animation(&"LedgeHang")
		_accessory_motion.ledge_hang_clip_active = hang_clip
		_request_state(&"LedgeHang" if hang_clip else &"Locomotion")
		_was_grounded = false
		_previous_world_velocity = current_world_velocity
		_previous_world_intent = current_world_intent
		_apply_weight_visuals(delta)
		_advance_animation_tree(delta)
		return
	if _accessory_motion != null and _accessory_motion.traversal_kind == &"wall_run":
		_clear_brake_presentation()
		_accessory_motion.torso_lean = Vector2.ZERO
		if _ground_foot_sensor != null and pose_receiver != null:
			_ground_foot_sensor.clear(pose_receiver)
		_resolved_speed = state.speed
		var wall_stride_speed := maxf(state.speed * 1.15, 5.4)
		_set_locomotion_parameters(wall_stride_speed, delta)
		_set_direction(Vector2.UP, _stride_state.phase_total, wall_stride_speed)
		_set_phase(_stride_state.phase)
		_request_state(&"Locomotion")
		_was_grounded = true
		_previous_world_velocity = current_world_velocity
		_previous_world_intent = current_world_intent
		_apply_weight_visuals(delta)
		_advance_animation_tree(delta)
		return
	if _is_swimming():
		_resolved_speed = state.speed
		_request_state(&"Swim")
		if _current_state() == &"Swim":
			animation_tree.set("parameters/Swim/IdleBlend/blend_amount", clampf(float(_water.get("tread_weight", 0.0)), 0.0, 1.0))
			if local_animation_library.has_animation(&"SurfaceSwim") and local_animation_library.has_animation(&"TreadWater"):
				animation_tree.set("parameters/Swim/TreadBlend/blend_amount", clampf(float(_water.get("tread_weight", 0.0)), 0.0, 1.0))
				animation_tree.set("parameters/Swim/SurfaceBlend/blend_amount", clampf(float(_water.get("surface_weight", 0.0)), 0.0, 1.0))
			animation_tree.set("parameters/Swim/Speed/scale", 0.46 + 0.70 * clampf(float(_water.get("speed", 0.0)), 0.0, 1.0))
		_was_grounded = false
		_previous_world_velocity = current_world_velocity
		_previous_world_intent = current_world_intent
		_apply_weight_visuals(delta)
		_advance_animation_tree(delta)
		return
	_resolved_speed = state.speed
	# The outgoing gait remains visible during the jump crossfade. Keep its
	# last grounded weights until the character lands, as with stride phase.
	if state.grounded and not state.just_jumped:
		_set_locomotion_parameters(state.speed, delta, state.local_intent.length_squared() > 0.0025)
	_set_direction(direction, _stride_state.phase_total, state.speed)
	_set_phase(_stride_state.phase)
	if _ground_foot_sensor != null and _pose_modifier != null and _skeleton != null:
		_ground_foot_sensor.mode = ground_foot_mode as ShGroundFootSensor.Mode
		_ground_foot_sensor.update(
			character,
			_skeleton,
			_pose_modifier.rig_profile,
			_pose_modifier.receiver,
			state,
			_stride_state.phase,
			cut_accent_stage != &""
		)

	if not _has_snapshot:
		_has_snapshot = true
		_was_grounded = state.grounded
		_previous_world_velocity = current_world_velocity
		_previous_world_intent = current_world_intent
		if state.rolling:
			_request_state(&"LandRoll")
		elif state.sliding:
			_request_state(&"Slide")
		elif not state.grounded:
			var started_jump := state.just_jumped or state.vertical_speed > AIRBORNE_SPEED_EPSILON
			_request_state(&"JumpStart" if started_jump else &"Fall")
		_apply_weight_visuals(delta)
		_advance_animation_tree(delta)
		return

	_update_cut_accent(state, current_world_intent, delta)

	var current := _current_state()
	var timed_return := false
	if current == &"Land":
		if state.speed > AIRBORNE_SPEED_EPSILON or state.local_intent.length() > 0.05:
			timed_return = true
		else:
			_land_elapsed += delta
			timed_return = _land_elapsed >= LAND_BLEND_OUT_SECONDS
	elif current in ACTION_STATES:
		_action_elapsed += delta
		timed_return = _action_elapsed >= float(TRANSIENT_ACTION_SECONDS[current])

	var desired_state: StringName = &""
	if state.rolling:
		desired_state = &"LandRoll"
	elif state.sliding:
		desired_state = &"Slide"
	elif _hang_pose_mode == &"zip_glide" and local_animation_library.has_animation(&"ZipGlide"):
		desired_state = &"ZipGlide"
	elif _hang_pose_mode == &"sloth_crawl" and local_animation_library.has_animation(&"SlothCrawl"):
		if sloth_mount.entering_hang() and local_animation_library.has_animation(&"SlothHang"):
			desired_state = &"SlothHang"
		else:
			desired_state = &"SlothCrawl"
			if _hang_crawl_phase >= 0.0:
				animation_tree.set("parameters/SlothCrawl/Phase/seek_request", _hang_crawl_phase)
	elif _hang_pose_mode == &"sloth_hang" and local_animation_library.has_animation(&"SlothHang"):
		desired_state = &"SlothHang"
	elif _swing_pose_mode == &"rope_swing_fwd" and local_animation_library.has_animation(&"RopeSwingFwd"):
		desired_state = &"RopeSwingFwd"
	elif _swing_pose_mode == &"rope_swing_back" and local_animation_library.has_animation(&"RopeSwingBack"):
		desired_state = &"RopeSwingBack"
	elif not _swing_pose_mode.is_empty() and local_animation_library.has_animation(&"RopeSwing"):
		desired_state = &"RopeSwing"
	elif not state.grounded:
		if _aerial_flip_active:
			desired_state = &"Fall"
		else:
			var rising := state.vertical_speed > AIRBORNE_SPEED_EPSILON
			var started_jump := state.just_jumped or (rising and (_was_grounded or current == &"JumpStart"))
			desired_state = &"JumpStart" if started_jump else &"Fall"
	elif _balance_pose_active and local_animation_library.has_animation(&"BeamIdle"):
		if _balance_walk_active and local_animation_library.has_animation(&"BeamWalk"):
			desired_state = &"BeamWalk"
			animation_tree.set("parameters/BeamWalk/Phase/seek_request", _balance_walk_phase)
		else:
			desired_state = &"BeamIdle"
	elif state.jump_anticipation > 0.0:
		desired_state = &"Locomotion"
	elif not _was_grounded:
		desired_state = &"Land"
	elif current in [&"Slide", &"LandRoll", &"BeamIdle", &"BeamWalk", &"ZipGlide", &"SlothHang", &"SlothCrawl", &"RopeSwing", &"RopeSwingFwd", &"RopeSwingBack"]:
		desired_state = &"Locomotion"
	elif current == &"Land":
		desired_state = &"Locomotion" if timed_return else &"Land"

	if not desired_state.is_empty():
		if desired_state == &"Land" and current != &"Land":
			_land_elapsed = 0.0
		_request_state(desired_state)
	else:
		var action := _choose_transient_action(
			state, previous_speed, current_world_intent
		)
		if current in ACTION_STATES:
			if not action.is_empty() and action != current:
				_request_action(action, current_world_intent)
			elif timed_return or _should_interrupt_action(current, state, previous_speed, current_world_intent):
				_request_state(&"Locomotion")
		elif not action.is_empty():
			_request_action(action, current_world_intent)
		else:
			_request_state(&"Locomotion")

	_update_brake_presentation(state, current_world_intent, previous_speed, delta)
	if state.grounded and not state.sliding and not state.rolling \
			and state.local_intent.length_squared() > 0.0025 \
			and _requested_state == &"Locomotion" and _current_state() == &"Locomotion" \
			and _brake_elapsed < 0.0 and not _balance_pose_active \
			and _hang_pose_mode.is_empty() and _swing_pose_mode.is_empty() \
			and not _aerial_flip_active and not external_control:
		_gait_clearance = _forward_gait_clearance()
	_was_grounded = state.grounded
	_previous_world_velocity = current_world_velocity
	_previous_world_intent = current_world_intent
	_apply_weight_visuals(delta)
	_advance_animation_tree(delta)


func _update_action_support(state: ShCharacterSnapshot) -> void:
	_accessory_motion.action_floor_normal = Vector3.ZERO
	if character == null or not state.grounded or character.is_external_control_active():
		return
	if not (state.sliding or state.rolling or _accessory_motion.action_is_active()):
		return
	if not character.is_on_floor() or character.get_world_3d() == null:
		return
	var space := character.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
		character.global_position + Vector3.UP * 0.35,
		character.global_position - Vector3.UP * 0.7,
		character.collision_mask, [character.get_rid()]
	)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		return
	var normal: Vector3 = hit["normal"]
	if normal.dot(character.get_floor_normal()) < 0.85:
		return
	_accessory_motion.action_floor_normal = normal
	_accessory_motion.action_floor_point = hit["position"]
	_accessory_motion.action_slide_duration = character.slide_duration
	_accessory_motion.action_roll_duration = character.roll_duration


func _mount_character_animations() -> bool:
	local_animation_library = AnimationLibrary.new()
	if use_ual_library and ResourceLoader.exists(UAL_LIBRARY_PATH):
		_ual_library = ResourceLoader.load(UAL_LIBRARY_PATH) as AnimationLibrary

	var names: Array[StringName] = BASE_CLIP_NAMES.duplicate()
	for gait: StringName in [&"Walk", &"Jog", &"Run"]:
		for suffix: StringName in DIRECTION_SUFFIXES:
			var local_name := StringName(String(gait) + "_" + String(suffix))
			if not names.has(local_name):
				names.append(local_name)
	names.append_array(ACTION_CLIP_NAMES)
	names.append_array(OPTIONAL_POSE_CLIP_NAMES)

	for local_name: StringName in names:
		var resolved := _resolve_source_clip(local_name)
		if resolved.is_empty():
			resolved = _resolve_fallback(local_name)
		if resolved.is_empty():
			if local_name in ACTION_CLIP_NAMES or local_name in OPTIONAL_POSE_CLIP_NAMES:
				continue
			push_error("Chibi could not resolve a source animation for %s." % local_name)
			return false
		var source_clip := resolved.get("animation") as Animation
		var source_type := StringName(resolved.get("source", ""))
		var contact_key := StringName(resolved.get("contact_key", local_name))
		var already_prepared := bool(resolved.get("already_prepared", false))
		if not _copy_animation(
			local_name, source_clip, source_type, contact_key, already_prepared
		):
			return false

	if animation_player.has_animation_library(CHARACTER_LIBRARY_NAME):
		animation_player.remove_animation_library(CHARACTER_LIBRARY_NAME)
	var error := animation_player.add_animation_library(CHARACTER_LIBRARY_NAME, local_animation_library)
	if error != OK:
		push_error("Chibi could not mount local animation clips (error %d)." % error)
		return false
	return true


func _resolve_source_clip(local_name: StringName) -> Dictionary:
	if clip_overrides.has(local_name):
		var override_clip := clip_overrides[local_name] as Animation
		if override_clip != null:
			return {
				"animation": override_clip, "source": &"custom",
				"contact_key": local_name,
			}

	var practice_path := String(PRACTICE_CLIPS.get(local_name, ""))
	if not practice_path.is_empty() and ResourceLoader.exists(practice_path):
		var practice_clip := ResourceLoader.load(practice_path) as Animation
		if practice_clip != null:
			return {
				"animation": practice_clip, "source": &"practice",
				"contact_key": local_name,
			}

	if _ual_library != null and UAL_CLIPS.has(local_name):
		var ual_name: StringName = UAL_CLIPS[local_name]
		if _ual_library.has_animation(ual_name):
			return {
				"animation": _ual_library.get_animation(ual_name), "source": &"ual",
				"contact_key": local_name,
			}

	var model_name: StringName = MODEL_CLIPS.get(local_name, &"")
	if not model_name.is_empty() and animation_player.has_animation(model_name):
		return {
			"animation": animation_player.get_animation(model_name), "source": &"native",
			"contact_key": local_name,
		}
	return {}


func _resolve_fallback(local_name: StringName) -> Dictionary:
	var candidates: Array[StringName] = []
	var label := String(local_name)
	if label.begins_with("Walk_"):
		candidates = [&"Walk_Fwd", &"Run_Fwd"]
	elif label.begins_with("Jog_"):
		var suffix := label.trim_prefix("Jog_")
		var walk_suffix := StringName("Walk_" + suffix)
		candidates = [walk_suffix, &"Jog_Fwd", &"Run_Fwd"]
	elif label.begins_with("Run_"):
		var suffix := label.trim_prefix("Run_")
		var jog_suffix := StringName("Jog_" + suffix)
		var walk_suffix := StringName("Walk_" + suffix)
		candidates = [jog_suffix, walk_suffix, &"Run_Fwd"]
	for candidate: StringName in candidates:
		if local_animation_library.has_animation(candidate):
			return {
				"animation": local_animation_library.get_animation(candidate),
				"source": _clip_sources.get(candidate, &"fallback"),
				"contact_key": _clip_contact_key.get(candidate, candidate),
				"already_prepared": true,
			}
	return {}


func _copy_animation(
	local_name: StringName,
	source_clip: Animation,
	source_type: StringName,
	contact_key: StringName,
	already_prepared: bool
) -> bool:
	if source_clip == null:
		push_error("Chibi could not find source animation for %s." % local_name)
		return false
	var clip := source_clip.duplicate(true) as Animation
	if clip == null:
		push_error("Chibi could not make a local copy of %s." % local_name)
		return false
	_clip_lengths[local_name] = source_clip.length
	_clip_contact_key[local_name] = contact_key
	_clip_contact_phase[local_name] = CONTACT_PHASE.get(contact_key, 0.0)
	if source_type == &"ual" and not already_prepared:
		_lift_ual_pelvis(clip)
		if String(local_name).begins_with("Jog_"):
			_fit_jog_arms(clip, local_name)
		if local_name == &"Jog_Fwd":
			ChibiJogContact.fit(clip, float(_clip_contact_phase[local_name]))
	if source_type == &"practice" and local_name == &"Walk_Fwd" and not already_prepared:
		ChibiWalkContact.fit(clip)
	_strip_root_bone_tracks(clip)
	clip.loop_mode = Animation.LOOP_LINEAR if local_name in LOOPING_CLIPS else Animation.LOOP_NONE
	clip.resource_name = String(local_name)
	var result := local_animation_library.add_animation(local_name, clip)
	if result != OK:
		push_error("Chibi could not register local clip %s (error %d)." % [local_name, result])
		return false
	_clip_sources[local_name] = source_type
	return true


# The imported jog tucks the elbows inside Chibi's jacket. Reuse only the
# fitted arm swing at the same foot phase, preserving the jog's lower body.
func _fit_jog_arms(jog: Animation, local_name: StringName) -> void:
	var walk_name := StringName(String(local_name).replace("Jog_", "Walk_"))
	if _clip_sources.get(walk_name) != &"practice":
		return
	var walk := local_animation_library.get_animation(walk_name)
	var contact := float(_clip_contact_phase[local_name])
	for joint in ["clavicle", "upperarm", "lowerarm", "hand"]:
		for side in ["l", "r"]:
			var path := NodePath("Armature/Skeleton3D:%s_%s" % [joint, side])
			var source := walk.find_track(path, Animation.TYPE_ROTATION_3D)
			if source < 0:
				continue
			var old := jog.find_track(path, Animation.TYPE_ROTATION_3D)
			if old >= 0:
				jog.remove_track(old)
			var target := jog.add_track(Animation.TYPE_ROTATION_3D)
			jog.track_set_path(target, path)
			var samples := maxi(2, walk.track_get_key_count(source) - 1)
			for sample in range(samples + 1):
				var t := float(sample) / samples
				var time := fposmod(t - contact, 1.0) * walk.length
				jog.rotation_track_insert_key(target, t * jog.length, walk.rotation_track_interpolate(source, time))


func _lift_ual_pelvis(clip: Animation) -> void:
	for track_index in clip.get_track_count():
		var path := clip.track_get_path(track_index)
		if path.get_subname_count() == 0 or StringName(path.get_subname(0)) != &"pelvis":
			continue
		if clip.track_get_type(track_index) != Animation.TYPE_POSITION_3D:
			continue
		for key_index in clip.track_get_key_count(track_index):
			var value: Variant = clip.track_get_key_value(track_index, key_index)
			if value is Vector3:
				value.y += UAL_PELVIS_LIFT_M
				clip.track_set_key_value(track_index, key_index, value)


func _set_locomotion_parameters(speed: float, delta := 0.0, has_intent := true) -> void:
	# The motor can cross a gait boundary in a few ticks. Ease the pose
	# weights in both directions while resolved travel continues to drive phase.
	var resolved := clampf(speed, 0.0, RUN_SPEED)
	if delta > 0.0 and resolved > 0.0 and has_intent:
		_gait_speed = lerpf(_gait_speed, resolved, 1.0 - exp(-GAIT_BLEND_RESPONSE * delta))
		if absf(_gait_speed - resolved) < 0.0001:
			_gait_speed = resolved
	elif delta > 0.0 and resolved > 0.0:
		_gait_speed = maxf(resolved, _gait_speed - GAIT_DECELERATION * delta)
	else:
		_gait_speed = resolved
	animation_tree.set(
		"parameters/Locomotion/WalkJog/blend_amount",
		clampf(inverse_lerp(WALK_SPEED, JOG_SPEED, _gait_speed), 0.0, 1.0)
	)
	animation_tree.set(
		"parameters/Locomotion/JogRun/blend_amount",
		clampf(inverse_lerp(JOG_SPEED, RUN_SPEED, _gait_speed), 0.0, 1.0)
	)
	animation_tree.set(
		"parameters/Locomotion/IdleBlend/blend_amount",
		clampf(resolved / IDLE_BLEND_SPEED, 0.0, 1.0)
	)


func _forward_gait_clearance() -> float:
	# Intermediate forward poses can lower the sole between the authored gaits.
	# Keep the correction zero at each authored speed and outside forward travel.
	var forward := smoothstep(0.8, 0.99, _display_direction.dot(Vector2.DOWN))
	var walk_jog := clampf(inverse_lerp(WALK_SPEED, JOG_SPEED, _gait_speed), 0.0, 1.0)
	var jog_run := clampf(inverse_lerp(JOG_SPEED, RUN_SPEED, _gait_speed), 0.0, 1.0)
	return forward * (
		WALK_JOG_CLEARANCE * pow(sin(PI * walk_jog), 2.0)
		+ JOG_RUN_CLEARANCE * pow(sin(PI * jog_run), 2.0)
	)


func _set_direction(direction: Vector2, phase_total: float, speed: float) -> void:
	if direction.length_squared() < 0.0001:
		return
	direction = direction.normalized()
	if face_travel:
		_display_direction = direction
	elif speed > ChibiStrideStateScript.MIN_TRAVEL_SPEED:
		var gap := _display_direction.angle_to(direction)
		if not _has_gait_direction or absf(gap) <= DIRECTION_CHANGE_THRESHOLD:
			# Small differences already follow the motor's eased body rotation.
			_display_direction = direction
			_direction_blend_active = false
			_has_gait_direction = true
		elif not _direction_blend_active:
			# Keep the current contact on the redirect tick, then transfer the
			# stride toward live travel without waiting for another footfall.
			_direction_blend_start_phase = phase_total
			_direction_blend_active = true
		else:
			var progress := smoothstep(0.0, DIRECTION_BLEND_PHASES, phase_total - _direction_blend_start_phase)
			var limit := MAX_DIRECTION_RATE * get_physics_process_delta_time()
			var turn := clampf(gap * progress, -limit, limit)
			_display_direction = _display_direction.rotated(turn).normalized()
			if is_equal_approx(turn, gap):
				_direction_blend_active = false
	animation_tree.set(
		"parameters/Locomotion/WalkDirections/blend_position", _display_direction
	)
	animation_tree.set(
		"parameters/Locomotion/JogDirections/blend_position", _display_direction
	)
	animation_tree.set(
		"parameters/Locomotion/RunDirections/blend_position", _display_direction
	)


func _set_phase(phase: float) -> void:
	if animation_tree == null:
		return
	animation_tree.set("parameters/Locomotion/Phase/seek_request", fposmod(phase, 1.0))


func _resolved_direction(state: ShCharacterSnapshot) -> Vector2:
	if state.local_velocity.length_squared() > 0.0004:
		return state.local_velocity.normalized()
	if state.local_intent.length_squared() > 0.0004:
		return state.local_intent.normalized()
	return Vector2(0.0, 1.0)


func _update_travel_heading(
	state: ShCharacterSnapshot, world_velocity: Vector3, world_intent: Vector3, delta: float
) -> float:
	var motor_heading := atan2(-state.facing.x, -state.facing.z)
	if not _has_travel_heading:
		_travel_heading = motor_heading - state.yaw_delta
		_has_travel_heading = true
	var desired_heading := _travel_heading
	var cruise_easing := 0.0
	if not state.grounded or state.sliding or state.rolling or _faces_into_wall(world_intent) \
			or (character != null and character.is_external_control_active()):
		_travel_pivot_direction = Vector3.ZERO
		desired_heading = motor_heading
	elif world_intent.length_squared() > 0.0025:
		var wish := world_intent.normalized()
		if _travel_pivot_direction.dot(wish) < PIVOT_INPUT_COHERENCE_DOT:
			_travel_pivot_direction = Vector3.ZERO
		var visual_forward := Vector3.FORWARD.rotated(Vector3.UP, _travel_heading)
		if _travel_pivot_direction.is_zero_approx() and (
			world_velocity.normalized().dot(wish) < PIVOT_OPPOSITION_DOT
			or _previous_world_velocity.normalized().dot(wish) < PIVOT_OPPOSITION_DOT
			or visual_forward.dot(wish) < PIVOT_OPPOSITION_DOT
		):
			# Keep the chosen pivot target through traction changes until Chibi
			# faces it or the player redirects.
			_travel_pivot_direction = wish
		var facing := wish
		if not _travel_pivot_direction.is_zero_approx():
			facing = _travel_pivot_direction
		elif state.speed >= 0.25:
			# Match Rooftop Gym's grounded heading away from reversals.
			facing = world_velocity + wish * minf(state.speed * 0.4, 1.6)
			cruise_easing = smoothstep(WALK_SPEED, JOG_SPEED, minf(state.speed, _resolved_speed))
		desired_heading = atan2(-facing.x, -facing.z)
	else:
		_travel_pivot_direction = Vector3.ZERO
	var remaining := angle_difference(_travel_heading, desired_heading)
	if absf(remaining) >= PI - 0.001:
		var turn_sign := signf(state.yaw_delta) if not is_zero_approx(state.yaw_delta) else _travel_turn_sign
		desired_heading = _travel_heading + turn_sign * (PI - 0.001)
	var previous_heading := _travel_heading
	var limit := TRAVEL_TURN_RATE * delta
	if absf(remaining) > TRAVEL_HEADING_EPSILON:
		# Ease the closing angle on linked running turns. Starts and opposing
		# pivots keep the full turn rate.
		var eased_step := absf(remaining) * (1.0 - exp(-CRUISE_TURN_RESPONSE * delta))
		limit = lerpf(limit, minf(limit, eased_step), cruise_easing)
	_travel_heading = wrapf(rotate_toward(_travel_heading, desired_heading, limit), -PI, PI)
	var step := angle_difference(previous_heading, _travel_heading)
	if not is_zero_approx(step):
		_travel_turn_sign = signf(step)
	if absf(angle_difference(_travel_heading, desired_heading)) < 0.001:
		_travel_pivot_direction = Vector3.ZERO
	_travel_yaw_offset = angle_difference(motor_heading, _travel_heading)
	visual_pivot.rotation.y = _base_pivot_rotation.y + _travel_yaw_offset
	return step


func _faces_into_wall(world_intent: Vector3) -> bool:
	if not character.is_on_wall():
		return false
	var normal := character.get_wall_normal()
	normal.y = 0.0
	# Match the motor's frontal wall cone so a small sideways input does not
	# make the character face along the collision.
	return -world_intent.normalized().dot(normal.normalized()) >= FRONTAL_WALL_DOT


func _travel_lean(state: ShCharacterSnapshot, visible_yaw_rate: float, delta: float) -> Vector2:
	var target := Vector2.ZERO
	if state.grounded and not state.sliding and not state.rolling \
			and not (character != null and character.is_external_control_active()):
		var acceleration := _stride_state.lean.rotated(-_travel_yaw_offset) / ChibiStrideStateScript.WEIGHT
		if state.local_intent.length_squared() > 0.0025:
			var turn_load := clampf(visible_yaw_rate / 7.0, -1.0, 1.0) * minf(state.speed / JOG_SPEED, 1.0)
			target.x = clampf(acceleration.x * 0.55 - turn_load, -1.0, 1.0) * TRAVEL_BANK_MAX
			# Leave steady forward pitch to the authored run. Redirecting
			# velocity through a bend does not count as braking the chest.
			var start_weight := 1.0 - smoothstep(JOG_SPEED, RUN_SPEED, state.speed)
			target.y = maxf(acceleration.y, 0.0) * START_LOAD_MAX * start_weight
		else:
			target.y = -_stride_state.braking * BRAKE_RECOVERY_MAX
	_travel_body_lean = _travel_body_lean.lerp(target, 1.0 - exp(-LEAN_RESPONSE * delta))
	return _travel_body_lean


func _cycle_distance_for(state: ShCharacterSnapshot, direction: Vector2) -> float:
	var speed := maxf(state.speed, 0.0)
	var walk_distance := _directional_cycle_distance(&"Walk", direction, speed)
	var jog_distance := _directional_cycle_distance(&"Jog", direction, speed)
	var run_distance := _directional_cycle_distance(&"Run", direction, speed)
	if speed <= WALK_SPEED:
		return walk_distance
	if speed <= JOG_SPEED:
		return lerpf(walk_distance, jog_distance, inverse_lerp(WALK_SPEED, JOG_SPEED, speed))
	return lerpf(jog_distance, run_distance, inverse_lerp(JOG_SPEED, RUN_SPEED, speed))


func _directional_cycle_distance(gait: StringName, direction: Vector2, speed: float) -> float:
	if direction.length_squared() < 0.0001:
		direction = Vector2(0.0, 1.0)
	var angle := fposmod(atan2(direction.x, direction.y), TAU)
	var sector_size := TAU / float(DIRECTION_RING.size())
	var lower_index := int(floor(angle / sector_size)) % DIRECTION_RING.size()
	var upper_index := (lower_index + 1) % DIRECTION_RING.size()
	var blend := fposmod(angle, sector_size) / sector_size
	var lower_suffix: StringName = DIRECTION_RING[lower_index]
	var upper_suffix: StringName = DIRECTION_RING[upper_index]
	var lower_name := StringName(String(gait) + "_" + String(lower_suffix))
	var upper_name := StringName(String(gait) + "_" + String(upper_suffix))
	var lower := _rate_limited_cycle_distance(gait, lower_suffix, lower_name, speed)
	var upper := _rate_limited_cycle_distance(gait, upper_suffix, upper_name, speed)
	return lerpf(lower, upper, blend)


func _rate_limited_cycle_distance(
	gait: StringName,
	suffix: StringName,
	local_name: StringName,
	speed: float
) -> float:
	var resolved_key := StringName(_clip_contact_key.get(local_name, local_name))
	var source := StringName(_clip_sources.get(local_name, &""))
	if resolved_key == &"Run_Fwd" and source == &"practice":
		return PRACTICE_RUN_CYCLE_METRES
	var source_label := String(resolved_key)
	var separator := source_label.find("_")
	var source_gait := gait
	var source_suffix := suffix
	if separator >= 0:
		source_gait = StringName(source_label.left(separator))
		source_suffix = StringName(source_label.substr(separator + 1))
	var source_distances: Dictionary = CYCLE_DISTANCE.get(source_gait, {})
	var distance := float(source_distances.get(source_suffix, CYCLE_DISTANCE[gait][suffix]))
	if source == &"ual":
		var source_length := float(_clip_lengths.get(local_name, 0.0))
		if source_length > 0.0:
			distance = maxf(distance, speed * source_length / UAL_MAX_RATE)
	return distance


func _choose_transient_action(
	state: ShCharacterSnapshot,
	previous_speed: float,
	current_world_intent: Vector3
) -> StringName:
	if not state.grounded or state.sliding or state.rolling:
		return &""
	var side := _supporting_side()
	if current_world_intent.length() < 0.05 and state.speed < 0.16:
		_brake_latched = false
	if current_world_intent.length() > 0.05 and state.speed > previous_speed + 0.04:
		_brake_latched = false
	var rested := _rest_seconds >= REST_BEFORE_PUSH
	if current_world_intent.length() < 0.05 and state.speed < 0.10:
		_rest_seconds += get_physics_process_delta_time()
	else:
		_rest_seconds = 0.0
	var forward_start := state.local_intent.length() > 0.05 \
		and state.local_intent.normalized().dot(Vector2(0.0, 1.0)) >= 0.85
	if not _brake_latched and previous_speed > 0.9 \
			and state.speed < previous_speed - 0.04 \
			and _stride_state.braking > 0.035 \
			and current_world_intent.length() < 0.05:
		return &"Brake"
	if rested and forward_start and current_world_intent.length() > 0.05 \
			and previous_speed < 0.10 and state.speed > 0.03 \
			and state.local_travel.length() > 0.002:
		return StringName("Push_" + side) if local_animation_library.has_animation(StringName("Push_" + side)) else &""
	return &""


func _update_cut_accent(
	state: ShCharacterSnapshot, intent: Vector3, delta: float
) -> void:
	_cut_cooldown = maxf(_cut_cooldown - delta, 0.0)
	_update_cut_release(delta)
	if not state.grounded or state.sliding or state.rolling or _balance_pose_active \
			or not _hang_pose_mode.is_empty() or not _swing_pose_mode.is_empty() \
			or _aerial_flip_active or intent.length() < 0.05:
		_abort_cut_overlays()
		return
	var heading := intent.normalized()
	var redirect := _previous_world_intent.length() > 0.05 \
		and _previous_world_intent.normalized().dot(heading) < CUT_INTENT_DOT \
		and _previous_world_velocity.normalized().dot(heading) < CUT_TRAVEL_DOT
	if not cut_accent_stage.is_empty():
		if redirect or state.speed < 0.001:
			_abort_cut_overlays(true)
			return
		_cut_elapsed += delta
		if _cut_elapsed >= CUT_PLANT_SECONDS + CUT_PUSH_SECONDS:
			_abort_cut_overlays()
			return
		if _cut_elapsed >= CUT_PLANT_SECONDS:
			cut_accent_stage = &"push"
	elif redirect and _cut_cooldown <= 0.0 \
			and _current_state() in [&"Locomotion", &"Push_L", &"Push_R"] \
			and _previous_world_velocity.length() >= CUT_MIN_SPEED and state.speed >= CUT_MIN_SPEED:
		# Choose the foot near contact, not the delayed visual body sway.
		var side := "L" if cos(_stride_state.phase * TAU) >= 0.0 else "R"
		if not _cut_overlay_nodes.has(StringName("Plant_" + side)) \
				or not _cut_overlay_nodes.has(StringName("Push_" + side)):
			return
		if _current_state() != &"Locomotion":
			# A cut can arrive during the fade into a standing push. Travel
			# would queue behind that fade. Resume the shared phase immediately.
			_playback.start(&"Locomotion", false)
			_requested_state = &"Locomotion"
		cut_accent_side = StringName(side)
		cut_accent_stage = &"plant"
		cut_accent_serial += 1
		_cut_elapsed = 0.0
		_cut_cooldown = CUT_COOLDOWN_SECONDS
	else:
		return

	# Keep the gait advancing underneath. Overlap the two poses briefly so
	# the supporting knee can unload without passing through a neutral pose.
	var plant := clampf(_cut_elapsed / (CUT_PLANT_SECONDS * 1.5), 0.0, 1.0)
	var push := clampf((_cut_elapsed - CUT_PLANT_SECONDS) / CUT_PUSH_SECONDS, 0.0, 1.0)
	_sample_cut_pose("Plant", plant, CUT_PLANT_WEIGHT)
	_sample_cut_pose("Push", push, CUT_PUSH_WEIGHT)


func _sample_cut_pose(action: String, progress: float, strength: float) -> void:
	var key := StringName(action + "_" + String(cut_accent_side))
	var path: String = _cut_overlay_nodes[key]
	var weight := strength * sin(PI * progress)
	animation_tree.set(path + "Blend/blend_amount", weight)
	if weight > 0.001:
		animation_tree.set(path + "Seek/seek_request", progress * float(_clip_lengths[key]))


func _abort_cut_overlays(smooth_release := false) -> void:
	if not smooth_release:
		for key: StringName in _cut_release_weights:
			var path: String = _cut_overlay_nodes[key]
			animation_tree.set(path + "Blend/blend_amount", 0.0)
		_cut_release_weights.clear()
	if cut_accent_side.is_empty():
		return
	if smooth_release:
		# Hold the sampled poses while their weights fall away. A second
		# redirect can arrive at the peak of the first plant.
		_cut_release_weights.clear()
		_cut_release_elapsed = 0.0
		for action in ["Plant", "Push"]:
			var key := StringName(action + "_" + String(cut_accent_side))
			var path: String = _cut_overlay_nodes[key]
			var weight := float(animation_tree.get(path + "Blend/blend_amount"))
			if weight > 0.0:
				var progress := clampf(_cut_elapsed / (CUT_PLANT_SECONDS * 1.5), 0.0, 1.0) \
					if action == "Plant" else clampf((_cut_elapsed - CUT_PLANT_SECONDS) / CUT_PUSH_SECONDS, 0.0, 1.0)
				_cut_release_weights[key] = {
					"weight": weight, "seek": progress * float(_clip_lengths[key])
				}
				animation_tree.set(path + "Seek/seek_request", float(_cut_release_weights[key]["seek"]))
	else:
		_sample_cut_pose("Plant", 0.0, 0.0)
		_sample_cut_pose("Push", 0.0, 0.0)
	cut_accent_stage = &""
	cut_accent_side = &""
	_cut_elapsed = 0.0


func _update_cut_release(delta: float) -> void:
	if _cut_release_weights.is_empty():
		return
	_cut_release_elapsed += delta
	var remaining := 1.0 - smoothstep(0.0, CUT_RELEASE_SECONDS, _cut_release_elapsed)
	for key: StringName in _cut_release_weights:
		var path: String = _cut_overlay_nodes[key]
		var sample: Dictionary = _cut_release_weights[key]
		animation_tree.set(path + "Blend/blend_amount", float(sample["weight"]) * remaining)
		if remaining > 0.0:
			animation_tree.set(path + "Seek/seek_request", float(sample["seek"]))
	if remaining <= 0.0:
		_cut_release_weights.clear()


func _should_interrupt_action(
	current: StringName,
	state: ShCharacterSnapshot,
	previous_speed: float,
	current_world_intent: Vector3
) -> bool:
	var intent_released := current_world_intent.length() < 0.05
	var intent_changed := not intent_released and _action_start_intent.length() > 0.05 \
		and _action_start_intent.normalized().dot(current_world_intent.normalized()) < 0.4
	if String(current).begins_with("Push_"):
		return intent_released or intent_changed or state.speed <= previous_speed
	return intent_released


func _supporting_side() -> String:
	if _stride_state.support < -0.01:
		return "L"
	if _stride_state.support > 0.01:
		return "R"
	return "L" if _stride_state.phase < 0.5 else "R"


func _to_world_vector(local_vector: Vector2, facing: Vector3) -> Vector3:
	var forward := Vector3(facing.x, 0.0, facing.z).normalized()
	if forward.length_squared() < 0.0001:
		return Vector3.ZERO
	var right := forward.cross(Vector3.UP).normalized()
	return right * local_vector.x + forward * local_vector.y


func _request_action(state_name: StringName, start_intent: Vector3) -> void:
	_action_elapsed = 0.0
	_action_start_intent = start_intent
	if state_name == &"Brake":
		_brake_latched = true
		_brake_elapsed = 0.0
		_brake_gait_weight = 1.0
		_brake_recovering = false
		if _current_state() != &"Locomotion":
			_playback.start(&"Locomotion", false)
			_requested_state = &"Locomotion"
		return
	_request_state(state_name)


func _update_brake_presentation(
	state: ShCharacterSnapshot, intent: Vector3, previous_speed: float, delta: float
) -> void:
	if _brake_elapsed < 0.0:
		return
	if not state.grounded or state.sliding or state.rolling or _current_state() != &"Locomotion" \
			or _balance_pose_active or not _hang_pose_mode.is_empty() or not _swing_pose_mode.is_empty():
		_clear_brake_presentation()
		return
	if intent.length() > 0.05 or state.speed > previous_speed + 0.04:
		_brake_recovering = true
	if _brake_recovering:
		var target := clampf(state.speed / IDLE_BLEND_SPEED, 0.0, 1.0)
		_brake_gait_weight = move_toward(_brake_gait_weight, target, 20.0 * delta)
		animation_tree.set("parameters/Locomotion/IdleBlend/blend_amount", _brake_gait_weight)
		if is_equal_approx(_brake_gait_weight, target):
			_clear_brake_presentation()
		return
	var progress := clampf(_brake_elapsed / BRAKE_PRESENTATION_SECONDS, 0.0, 1.0)
	if progress >= 1.0:
		_clear_brake_presentation()
		return
	# Keep the outgoing contact visible as travel ends, then settle into idle.
	# The motor and gait phase remain entirely driven by resolved movement.
	_brake_gait_weight = 1.0 - smoothstep(0.0, 1.0, progress)
	animation_tree.set("parameters/Locomotion/IdleBlend/blend_amount", _brake_gait_weight)
	_brake_elapsed += delta


func _clear_brake_presentation() -> void:
	_brake_elapsed = -1.0
	_brake_gait_weight = 0.0
	_brake_recovering = false


func _advance_animation_tree(delta: float) -> void:
	if animation_tree != null and animation_tree.active:
		animation_tree.advance(delta)
		_sloth_dismount.blend(_skeleton)


func _apply_weight_visuals(delta: float) -> void:
	if visual_pivot == null:
		return
	var yaw := _base_pivot_rotation.y + (_travel_yaw_offset if face_travel else 0.0)
	var base_basis := Basis(Vector3.UP, yaw)
	if _is_swimming():
		var pitch := clampf(float(_water.get("pitch_degrees", 0.0)), -58.0, 49.0)
		var turn := clampf(float(_water.get("turn", 0.0)), -1.0, 1.0)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(pitch)) * Basis(Vector3.BACK, deg_to_rad(8.0 * turn))
		var center := Vector3.UP * 0.52
		visual_pivot.basis = tilt * base_basis
		visual_pivot.position = center + tilt * (_base_pivot_position - center)
		_pivot_override_active = true
		return
	if not _swing_pose_mode.is_empty():
		visual_pivot.basis = (Basis(Vector3.RIGHT, _swing_lean_radians) * base_basis).orthonormalized()
		visual_pivot.position = _base_pivot_position
		_pivot_override_active = true
		return
	if _aerial_flip_active:
		var flip_basis := (Basis(Vector3.RIGHT, _aerial_flip_pitch) * base_basis).orthonormalized()
		var center := Vector3.UP * _aerial_flip_pivot_height
		visual_pivot.basis = flip_basis
		visual_pivot.position = _base_pivot_position + center - flip_basis * center
		_pivot_override_active = true
		return
	if _pivot_override_active:
		visual_pivot.basis = base_basis
		visual_pivot.position = _base_pivot_position
		_pivot_override_active = false
	if face_travel:
		visual_pivot.position.y = _base_pivot_position.y + _gait_clearance
		return
	var target_pitch: float = _stride_state.lean.y * MAX_LEAN_RADIANS
	var target_roll: float = _stride_state.lean.x * MAX_LEAN_RADIANS
	var blend := 1.0 - exp(-LEAN_RESPONSE * delta)
	visual_pivot.rotation.x = lerpf(visual_pivot.rotation.x, _base_pivot_rotation.x + target_pitch, blend)
	visual_pivot.rotation.y = _base_pivot_rotation.y
	visual_pivot.rotation.z = lerpf(visual_pivot.rotation.z, _base_pivot_rotation.z + target_roll, blend)
	visual_pivot.position = _base_pivot_position + Vector3(
		_stride_state.support * 0.025,
		-absf(_stride_state.support) * 0.015 + _gait_clearance,
		0.0
	)


func _request_state(state_name: StringName) -> void:
	if _playback == null or _current_state() == state_name:
		return
	_playback.travel(state_name)
	_requested_state = state_name


func _current_state() -> StringName:
	# Travel is queued before AnimationTree reports its current node; decisions
	# and timed exits use the request so stale render-frame state cannot win.
	return _requested_state


func _build_animation_graph() -> AnimationNodeStateMachine:
	var graph := AnimationNodeStateMachine.new()
	graph.add_node(&"Locomotion", _build_locomotion_graph(), Vector2(0.0, 0.0))
	graph.add_node(&"JumpStart", _animation(&"chibi/Jump_Start"), Vector2(260.0, -220.0))
	graph.add_node(&"Fall", _animation(&"chibi/Jump"), Vector2(500.0, -100.0))
	graph.add_node(&"Land", _animation(&"chibi/Jump_Land"), Vector2(740.0, 20.0))
	graph.add_node(&"Slide", _animation(&"chibi/Slide"), Vector2(260.0, 180.0))
	graph.add_node(&"LandRoll", _animation(&"chibi/LandRoll"), Vector2(500.0, 180.0))

	var state_names: Array[StringName] = [
		&"Locomotion", &"JumpStart", &"Fall", &"Land", &"Slide", &"LandRoll",
	]
	if local_animation_library.has_animation(&"Swim_Fwd") and local_animation_library.has_animation(&"Swim_Idle"):
		graph.add_node(&"Swim", _build_swim_graph(), Vector2(-260.0, -160.0))
		state_names.append(&"Swim")
	if local_animation_library.has_animation(&"BeamIdle"):
		graph.add_node(&"BeamIdle", _animation(&"chibi/BeamIdle"), Vector2(260.0, -40.0))
		state_names.append(&"BeamIdle")
	if local_animation_library.has_animation(&"BeamWalk"):
		var beam_walk := AnimationNodeBlendTree.new()
		beam_walk.add_node(&"Anim", _animation(&"chibi/BeamWalk", true), Vector2(-180.0, 0.0))
		var beam_phase := AnimationNodeTimeSeek.new()
		beam_phase.explicit_elapse = false
		beam_walk.add_node(&"Phase", beam_phase, Vector2(40.0, 0.0))
		beam_walk.connect_node(&"Phase", 0, &"Anim")
		beam_walk.connect_node(&"output", 0, &"Phase")
		graph.add_node(&"BeamWalk", beam_walk, Vector2(500.0, -40.0))
		state_names.append(&"BeamWalk")
	if local_animation_library.has_animation(&"ZipGlide"):
		graph.add_node(&"ZipGlide", _animation(&"chibi/ZipGlide"), Vector2(740.0, -140.0))
		state_names.append(&"ZipGlide")
	if local_animation_library.has_animation(&"SlothHang"):
		graph.add_node(&"SlothHang", _animation(&"chibi/SlothHang"), Vector2(740.0, -40.0))
		state_names.append(&"SlothHang")
	if local_animation_library.has_animation(&"LedgeHang"):
		graph.add_node(&"LedgeHang", _animation(&"chibi/LedgeHang"), Vector2(740.0, -240.0))
		state_names.append(&"LedgeHang")
	if local_animation_library.has_animation(&"SlothCrawl"):
		var sloth_crawl := AnimationNodeBlendTree.new()
		sloth_crawl.add_node(&"Anim", _animation(&"chibi/SlothCrawl", true), Vector2(-180.0, 0.0))
		var sloth_phase := AnimationNodeTimeSeek.new()
		sloth_phase.explicit_elapse = false
		sloth_crawl.add_node(&"Phase", sloth_phase, Vector2(40.0, 0.0))
		sloth_crawl.connect_node(&"Phase", 0, &"Anim")
		sloth_crawl.connect_node(&"output", 0, &"Phase")
		graph.add_node(&"SlothCrawl", sloth_crawl, Vector2(980.0, -40.0))
		state_names.append(&"SlothCrawl")
	if local_animation_library.has_animation(&"RopeSwing"):
		graph.add_node(&"RopeSwing", _animation(&"chibi/RopeSwing"), Vector2(740.0, 120.0))
		state_names.append(&"RopeSwing")
	if local_animation_library.has_animation(&"RopeSwingFwd"):
		graph.add_node(&"RopeSwingFwd", _animation(&"chibi/RopeSwingFwd"), Vector2(980.0, 120.0))
		state_names.append(&"RopeSwingFwd")
	if local_animation_library.has_animation(&"RopeSwingBack"):
		graph.add_node(&"RopeSwingBack", _animation(&"chibi/RopeSwingBack"), Vector2(980.0, 220.0))
		state_names.append(&"RopeSwingBack")
	for action_name: StringName in ACTION_STATES:
		if not local_animation_library.has_animation(action_name):
			continue
		var node := _animation(StringName("chibi/" + String(action_name)))
		node.use_custom_timeline = true
		node.timeline_length = float(TRANSIENT_ACTION_SECONDS.get(action_name, 0.20))
		node.stretch_time_scale = true
		graph.add_node(action_name, node, Vector2(260.0 + state_names.size() * 170.0, 360.0))
		state_names.append(action_name)
	for from_state: StringName in state_names:
		for to_state: StringName in state_names:
			if from_state != to_state:
				_add_transition(graph, from_state, to_state)
	return graph


func _build_swim_graph() -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()
	graph.add_node(&"Forward", _animation(&"chibi/Swim_Fwd", true), Vector2(-480.0, -100.0))
	graph.add_node(&"Idle", _animation(&"chibi/Swim_Idle", true), Vector2(-480.0, 40.0))
	var idle := AnimationNodeBlend2.new()
	idle.sync = true
	graph.add_node(&"IdleBlend", idle, Vector2(-220.0, -80.0))
	graph.connect_node(&"IdleBlend", 0, &"Forward")
	graph.connect_node(&"IdleBlend", 1, &"Idle")
	var output: StringName = &"IdleBlend"
	if local_animation_library.has_animation(&"SurfaceSwim") and local_animation_library.has_animation(&"TreadWater"):
		graph.add_node(&"Surface", _animation(&"chibi/SurfaceSwim", true), Vector2(-480.0, 180.0))
		graph.add_node(&"Tread", _animation(&"chibi/TreadWater", true), Vector2(-480.0, 320.0))
		var tread := AnimationNodeBlend2.new()
		tread.sync = true
		graph.add_node(&"TreadBlend", tread, Vector2(-220.0, 180.0))
		graph.connect_node(&"TreadBlend", 0, &"Surface")
		graph.connect_node(&"TreadBlend", 1, &"Tread")
		var surface := AnimationNodeBlend2.new()
		surface.sync = true
		graph.add_node(&"SurfaceBlend", surface, Vector2(0.0, 0.0))
		graph.connect_node(&"SurfaceBlend", 0, &"IdleBlend")
		graph.connect_node(&"SurfaceBlend", 1, &"TreadBlend")
		output = &"SurfaceBlend"
	var speed := AnimationNodeTimeScale.new()
	graph.add_node(&"Speed", speed, Vector2(220.0, 0.0))
	graph.connect_node(&"Speed", 0, output)
	graph.connect_node(&"output", 0, &"Speed")
	return graph


func _build_locomotion_graph() -> AnimationNodeBlendTree:
	var graph := AnimationNodeBlendTree.new()
	graph.add_node(&"Idle", _animation(&"chibi/Idle"), Vector2(-500.0, -80.0))
	graph.add_node(&"WalkDirections", _direction_space(&"Walk"), Vector2(-500.0, 100.0))
	graph.add_node(&"JogDirections", _direction_space(&"Jog"), Vector2(-500.0, 280.0))
	graph.add_node(&"RunDirections", _direction_space(&"Run"), Vector2(-500.0, 460.0))

	var walk_jog := AnimationNodeBlend2.new()
	walk_jog.sync = true
	graph.add_node(&"WalkJog", walk_jog, Vector2(-260.0, 180.0))
	graph.connect_node(&"WalkJog", 0, &"WalkDirections")
	graph.connect_node(&"WalkJog", 1, &"JogDirections")

	var jog_run := AnimationNodeBlend2.new()
	jog_run.sync = true
	graph.add_node(&"JogRun", jog_run, Vector2(-40.0, 300.0))
	graph.connect_node(&"JogRun", 0, &"WalkJog")
	graph.connect_node(&"JogRun", 1, &"RunDirections")

	var phase := AnimationNodeTimeSeek.new()
	phase.explicit_elapse = false
	graph.add_node(&"Phase", phase, Vector2(180.0, 300.0))
	graph.connect_node(&"Phase", 0, &"JogRun")
	var gait_output: StringName = &"Phase"
	for action: StringName in [&"Plant_L", &"Plant_R", &"Push_L", &"Push_R"]:
		if local_animation_library.has_animation(action):
			gait_output = _add_cut_overlay_layer(graph, gait_output, action)

	var idle_blend := AnimationNodeBlend2.new()
	idle_blend.sync = false
	graph.add_node(&"IdleBlend", idle_blend, Vector2(400.0, 120.0))
	graph.connect_node(&"IdleBlend", 0, &"Idle")
	graph.connect_node(&"IdleBlend", 1, gait_output)
	graph.connect_node(&"output", 0, &"IdleBlend")
	return graph


func _add_cut_overlay_layer(
	graph: AnimationNodeBlendTree,
	base_node: StringName,
	clip_name: StringName
) -> StringName:
	var token := "Cut" + String(clip_name).replace("_", "")
	var pose := StringName(token + "Pose")
	var seek := StringName(token + "Seek")
	var blend := StringName(token + "Blend")
	var pos := Vector2(220.0 + 210.0 * _cut_overlay_nodes.size(), 500.0)
	graph.add_node(pose, _animation(StringName("chibi/" + String(clip_name))), pos)
	graph.add_node(seek, AnimationNodeTimeSeek.new(), pos + Vector2(0, 140))
	graph.connect_node(seek, 0, pose)
	var layer := AnimationNodeBlend2.new()
	layer.filter_enabled = true
	layer.sync = true
	for bone in CUT_OVERLAY_BONES:
		layer.set_filter_path(NodePath("Armature/Skeleton3D:" + String(bone)), true)
	graph.add_node(blend, layer, pos + Vector2(0, 280))
	graph.connect_node(blend, 0, base_node)
	graph.connect_node(blend, 1, seek)
	_cut_overlay_nodes[clip_name] = "parameters/Locomotion/" + token
	return blend


func _direction_space(gait: StringName) -> AnimationNodeBlendSpace2D:
	var space := AnimationNodeBlendSpace2D.new()
	space.min_space = Vector2(-1.0, -1.0)
	space.max_space = Vector2(1.0, 1.0)
	space.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	space.sync = true
	space.sync_mode = AnimationNodeBlendSpace2D.SYNC_MODE_CYCLIC_MUTABLE
	space.cyclic_length = 1.0
	for suffix: StringName in DIRECTION_SUFFIXES:
		var local_name := StringName(String(gait) + "_" + String(suffix))
		space.add_blend_point(
			_animation(StringName("chibi/" + String(local_name)), true),
			DIRECTION_POSITIONS[suffix],
			-1,
			local_name
		)
	return space


func _animation(animation_name: StringName, cyclic := false) -> AnimationNodeAnimation:
	var animation_node := AnimationNodeAnimation.new()
	animation_node.animation = animation_name
	if cyclic:
		animation_node.use_custom_timeline = true
		animation_node.timeline_length = 1.0
		animation_node.stretch_time_scale = true
		animation_node.loop_mode = Animation.LOOP_LINEAR
		var local_name := StringName(String(animation_name).trim_prefix("chibi/"))
		if _clip_sources.get(local_name, &"") == &"ual":
			var source_length := float(_clip_lengths.get(local_name, 0.0))
			animation_node.start_offset = float(_clip_contact_phase.get(local_name, 0.0)) * source_length
		if _clip_sources.get(local_name, &"") == &"native" \
				and (String(local_name).begins_with("Walk_") \
				or String(local_name).begins_with("Jog_") \
				or String(local_name).begins_with("Run_")):
			animation_node.play_mode = AnimationNodeAnimation.PLAY_MODE_BACKWARD
	return animation_node


func _add_transition(
	graph: AnimationNodeStateMachine,
	from: StringName,
	to: StringName
) -> void:
	var transition := AnimationNodeStateMachineTransition.new()
	var from_sloth := from in [&"SlothHang", &"SlothCrawl"]
	var to_sloth := to in [&"SlothHang", &"SlothCrawl"]
	if to_sloth and not from_sloth:
		transition.xfade_time = ChibiSlothMountScript.HANG_ENTRY_SECONDS
	elif from_sloth or to_sloth:
		# The departure helper handles the jump blend.
		transition.xfade_time = 0.0
	elif to == &"JumpStart":
		transition.xfade_time = TAKEOFF_BLEND_TIME
	elif to in [&"BeamIdle", &"BeamWalk"] and not (from in [&"BeamIdle", &"BeamWalk"]):
		transition.xfade_time = BALANCE_BLEND_TIME
	else:
		transition.xfade_time = BLEND_TIME
	transition.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
	transition.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_ENABLED
	graph.add_transition(from, to, transition)


func _strip_root_bone_tracks(clip: Animation) -> void:
	for track_index in range(clip.get_track_count() - 1, -1, -1):
		var path := clip.track_get_path(track_index)
		if path.get_name_count() < 2 or path.get_subname_count() == 0:
			continue
		var parent_name := path.get_name(path.get_name_count() - 1)
		if parent_name == "Skeleton3D" and path.get_subname(0) == "root":
			clip.remove_track(track_index)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null
