class_name ChibiAnimController
extends Node

## Builds the AnimationTree over the imported GLB clips and maps gameplay actions to poses.

signal ground_foot_contact(side: StringName)

const GAIT_PATH := "parameters/LocomotionGait/"
const UAL_LIBRARY_PATH := "res://assets/characters/animations/chibi_ual_library.tres"
const UAL_LIBRARY_NAME: StringName = &"ual"
const UAL_FORWARD_WALK: StringName = &"ual/Walk_Fwd"
const UAL_FORWARD_JOG: StringName = &"ual/Jog_Fwd"
const ADAPTIVE_RUN_ANIMATION: StringName = &"Anim_Chibi_Run"
const ADAPTIVE_CROUCH_IDLE: StringName = &"ual/Crouch_Idle"
const ADAPTIVE_CROUCH_DIRECTIONAL_CLIPS := {
	Vector2(0.0, -1.0): &"ual/Crouch_Fwd",
	Vector2(1.0, -1.0): &"ual/Crouch_Fwd_R",
	Vector2(-1.0, -1.0): &"ual/Crouch_Fwd_L",
	Vector2(0.0, 1.0): &"ual/Crouch_Bwd",
	Vector2(1.0, 1.0): &"ual/Crouch_Bwd_R",
	Vector2(-1.0, 1.0): &"ual/Crouch_Bwd_L",
	Vector2(1.0, 0.0): &"ual/Crouch_Right",
	Vector2(-1.0, 0.0): &"ual/Crouch_Left",
}
const TRAVERSAL_STATES := [
	"SpeedVault", "MantleUp", "ShimmyL", "ShimmyR",
	"AdaptiveClimbLeft", "AdaptiveClimbRight", "AdaptiveClimbUp", "AdaptiveClimbDown",
	"AdaptiveMantle", "AdaptiveVault", "AdaptiveWallRunLeft", "AdaptiveWallRunRight",
]
const ROPE_CUT_STATES := ["RopeHang", "RopeClimb", "RopeDrop"]
const LEFT_STRIKE_PHASE := 0.0
const RIGHT_STRIKE_PHASE := 0.5
# The authored low-foot window is about 0.105 cycles. Include the approach and
# toe-off blends so a contact can span two rendered poses at 30 FPS.
const GROUND_CONTACT_DURATION := 0.15
const RUNNING_LANDING_DURATION := 0.14
const SCARF_RUNNING_LANDING_DURATION := 0.24
const SWIM_GAIT_BLEND_TIME := 0.26
const SWIM_IDLE_CADENCE := 0.32
const SWIM_GLIDE_CADENCE := 0.16
const WADE_CYCLE_DISTANCE := 1.24
const WADE_MAX_CYCLES_PER_SECOND := 1.42
# Walk_Fwd covers slow analog movement. Its reference pace follows the measured
# partial-strength playtest rather than the normal full-input run speed.
const WALK_REFERENCE_SPEED := 1.0
const WALK_TO_JOG_START_SPEED_RATIO := 0.20
const WALK_TO_JOG_END_SPEED_RATIO := 0.55
const ADAPTIVE_CROUCH_BLEND_RATE := 24.0
const ADAPTIVE_CROUCH_ENTRY_BLEND_RATE := 96.0
const ADAPTIVE_CROUCH_MOTION_BLEND_RATE := 18.0
const ADAPTIVE_MANTLE_CLIP_SPLIT_RISE_M := 0.4105
const ADAPTIVE_MANTLE_TALL_RISE_M := 0.619
const ADAPTIVE_CARRY_BLEND_RATE := 9.0

const ADAPTIVE_ROOTLESS_SOURCE_CLIPS := {
	"ClimbLedge_RM": "ClimbLedge",
	"Climb_Left_RM": "ClimbLeft",
	"Climb_Right_RM": "ClimbRight",
	"ClimbUp_1m_RM": "ClimbUp1m",
	"ClimbUp_2m_RM": "ClimbUp2m",
	"GetOffWall_2m_RM": "GetOffWall2m",
	"SafetyVault_RM": "SafetyVault",
}
const ADAPTIVE_STATE_CLIPS := {
	"JumpStart": "ual/Jump_Start",
	"LandSoft": "ual/Jump_Land",
	"LedgeHang": "ual/Climb_Idle",
	"MantleUp": "",
	"ShimmyL": "adaptive/ClimbLeft",
	"ShimmyR": "adaptive/ClimbRight",
	"SpeedVault": "adaptive/SafetyVault",
	"WallRunL": "ual/WallRun_L",
	"WallRunR": "ual/WallRun_R",
}
const ADAPTIVE_BEAT_STATES := {
	&"climb_enter": "AdaptiveClimbEnter",
	&"climb_idle": "AdaptiveClimbIdle",
	&"climb_left": "AdaptiveClimbLeft",
	&"climb_right": "AdaptiveClimbRight",
	&"climb_up": "AdaptiveClimbUp",
	&"climb_down": "AdaptiveClimbDown",
	&"climb_exit": "AdaptiveClimbExit",
	&"release": "AdaptiveRelease",
	&"mantle": "AdaptiveMantle",
	&"vault": "AdaptiveVault",
	&"wall_run_left": "AdaptiveWallRunLeft",
	&"wall_run_right": "AdaptiveWallRunRight",
	&"wallrun_jump_l": "AdaptiveWallRunJumpL",
	&"wallrun_jump_r": "AdaptiveWallRunJumpR",
	&"jump_flight": "AdaptiveJumpFlight",
	&"jump_start": "AdaptiveJumpStart",
	&"landing": "AdaptiveLanding",
}
const ADAPTIVE_BEAT_CLIPS := {
	&"climb_enter": "ual/Climb_Enter",
	&"climb_idle": "ual/Climb_Idle",
	&"climb_left": "adaptive/ClimbLeft",
	&"climb_right": "adaptive/ClimbRight",
	&"climb_up": "ual/Climb_Up",
	&"climb_down": "ual/Climb_Down",
	&"climb_exit": "ual/Climb_Exit",
	&"release": "adaptive/GetOffWall2m",
	&"mantle": "",
	&"vault": "adaptive/SafetyVault",
	&"wall_run_left": "ual/WallRun_L",
	&"wall_run_right": "ual/WallRun_R",
	&"wallrun_jump_l": "ual/WallRun_Jump_L",
	&"wallrun_jump_r": "ual/WallRun_Jump_R",
	&"jump_flight": "ual/Jump",
	&"jump_start": "ual/Jump_Start",
	&"landing": "ual/Jump_Land",
}
const ADAPTIVE_PHASE_BEATS := [
	&"climb_left", &"climb_right", &"climb_up", &"climb_down",
	&"mantle", &"vault", &"wall_run_left", &"wall_run_right",
	&"jump_flight",
]

const LOOPING_ANIMS := [
	"Anim_Chibi_Idle", "Anim_Chibi_Run", "Anim_Chibi_Sprint",
	"Anim_Chibi_FallLoop", "Anim_Chibi_FallFlail",
	"Anim_Chibi_LedgeHang", "Anim_Chibi_ShimmyL", "Anim_Chibi_ShimmyR",
	"Anim_Chibi_WallRunL", "Anim_Chibi_WallRunR",
	"Anim_Chibi_Slide",
	"Anim_Chibi_BounceAir", "Anim_Chibi_PolePerch",
	"Anim_Chibi_BeamIdle", "Anim_Chibi_BeamWalk",
	"Anim_Chibi_SlothHang", "Anim_Chibi_SlothCrawl",
	"Anim_Chibi_ZipGlide",
	"Anim_Chibi_RopeSwing", "Anim_Chibi_RopeSwingFwd", "Anim_Chibi_RopeSwingBack",
	"Anim_Chibi_Swim", "Anim_Chibi_SurfaceSwim", "Anim_Chibi_TreadWater",
]

const STATE_TO_ANIM := {
	"JumpStart": "Anim_Chibi_JumpStart",
	"FallLoop": "Anim_Chibi_FallLoop",
	"FallFlail": "Anim_Chibi_FallFlail",
	"LandSoft": "Anim_Chibi_LandSoft",
	"SpeedVault": "Anim_Chibi_SpeedVault",
	"LedgeHang": "Anim_Chibi_LedgeHang",
	"ShimmyL": "Anim_Chibi_ShimmyL",
	"ShimmyR": "Anim_Chibi_ShimmyR",
	"CornerL": "Anim_Chibi_CornerL",
	"CornerR": "Anim_Chibi_CornerR",
	"MantleUp": "Anim_Chibi_MantleUp",
	"WallRunL": "Anim_Chibi_WallRunL",
	"WallRunR": "Anim_Chibi_WallRunR",
	"WallKick": "Anim_Chibi_WallKick",
	"Slide": "Anim_Chibi_Slide",
	"LandRoll": "Anim_Chibi_LandRoll",
	"BounceAir": "Anim_Chibi_BounceAir",
	"PolePerch": "Anim_Chibi_PolePerch",
	"BeamIdle": "Anim_Chibi_BeamIdle",
	"BeamWalk": "Anim_Chibi_BeamWalk",
	"RopeHang": "Anim_Chibi_SlothHang",
	"RopeClimb": "Anim_Chibi_SlothCrawl",
	"RopeDrop": "Anim_Chibi_SlothDrop",
	"ZipGlide": "Anim_Chibi_ZipGlide",
	"RopeSwing": "Anim_Chibi_RopeSwing",
	"RopeSwingFwd": "Anim_Chibi_RopeSwingFwd",
	"RopeSwingBack": "Anim_Chibi_RopeSwingBack",
}

var anim_tree: AnimationTree
var anim_player: AnimationPlayer
var current_state: String = "LocomotionGait"

var _playback: AnimationNodeStateMachinePlayback
var _swim_gait_blend_curve: Curve
var _ground_weight: float = 0.0
var _walk_jog_blend: float = 0.0
var _sprint_blend: float = 0.0
var _run_clip_length: float = 1.0
var _walk_clip_length: float = 1.0
var _sprint_clip_length: float = 1.0
var _adaptive_run_clip_length: float = 1.0
var _run_animation_name: StringName = &"Anim_Chibi_Run"
var _walk_animation_available: bool = false
var _adaptive_crouch_animation_available := false
var _adaptive_ground_profile_enabled := false
var _adaptive_crouch_target_weight := 0.0
var _adaptive_crouch_blend_weight := 0.0
var _adaptive_crouch_motion_weight := 0.0
var _adaptive_crouch_direction := Vector2(0.0, -1.0)
var _adaptive_crouch_clip: StringName = ADAPTIVE_CROUCH_IDLE
var _adaptive_traversal_enabled := false
var _adaptive_mantle_rise_m := 0.0
var _adaptive_carry_requested := false
var _adaptive_carry_weight := 0.0
var _active_adaptive_beat: StringName = &""
var _ground_phase_previous: float = 0.0
var _ground_phase: float = 0.0
var _running_landing_elapsed: float = RUNNING_LANDING_DURATION
var _running_landing_strength: float = 0.0
var _running_landing_duration: float = RUNNING_LANDING_DURATION
var _skeleton: Skeleton3D
var _pelvis_bone: int = -1
var _spine_bone: int = -1
var _phase_state: String = ""
var _beam_clip_length := 0.0
var _beam_phase := 0.0
var _previous_beam_phase := 0.0
var _phase_length: float = 0.0
var _previous_action_phase: float = 0.0
var _action_phase: float = 0.0
var _phase_wrap_enabled := false


func setup(player: AnimationPlayer, tree: AnimationTree) -> void:
	anim_player = player
	anim_tree = tree
	if anim_player == null or anim_tree == null:
		return
	var search_root: Node = anim_player
	while search_root != null and _skeleton == null:
		_skeleton = _find_skeleton(search_root)
		search_root = search_root.get_parent()
	if _skeleton == null:
		search_root = anim_tree
		while search_root != null and _skeleton == null:
			_skeleton = _find_skeleton(search_root)
			search_root = search_root.get_parent()
	if _skeleton != null:
		_pelvis_bone = _skeleton.find_bone("pelvis")
		_spine_bone = _skeleton.find_bone("spine_01")

	# Ensure loop modes and continuous quaternion hemispheres on every imported clip
	for anim_name in anim_player.get_animation_list():
		# The UAL library carries its authored loop metadata. Avoid rewriting those
		# shared resource values; the live gait nodes below explicitly loop their clips.
		if String(anim_name).begins_with("ual/"):
			continue
		var anim := anim_player.get_animation(anim_name)
		if anim != null:
			anim.loop_mode = Animation.LOOP_LINEAR if (anim_name in LOOPING_ANIMS) else Animation.LOOP_NONE
			_rectify_anim_quaternions(anim)
	_mount_ual_library()
	_run_animation_name = _resolve_animation(UAL_FORWARD_JOG, &"Anim_Chibi_Run")
	_walk_animation_available = anim_player.has_animation(UAL_FORWARD_WALK)
	_adaptive_crouch_animation_available = anim_player.has_animation(ADAPTIVE_CROUCH_IDLE) \
		and anim_player.has_animation(&"ual/Crouch_Fwd")
	var run_clip := anim_player.get_animation(_run_animation_name)
	var adaptive_run_clip := anim_player.get_animation(ADAPTIVE_RUN_ANIMATION)
	var walk_clip := anim_player.get_animation(UAL_FORWARD_WALK) if _walk_animation_available else null
	var sprint_clip := anim_player.get_animation(&"Anim_Chibi_Sprint")
	if run_clip != null:
		_run_clip_length = maxf(run_clip.length, 0.001)
	if adaptive_run_clip != null:
		_adaptive_run_clip_length = maxf(adaptive_run_clip.length, 0.001)
	if walk_clip != null:
		_walk_clip_length = maxf(walk_clip.length, 0.001)
	if sprint_clip != null:
		_sprint_clip_length = maxf(sprint_clip.length, 0.001)

	var root_sm := AnimationNodeStateMachine.new()
	_swim_gait_blend_curve = Curve.new()
	_swim_gait_blend_curve.add_point(Vector2.ZERO)
	_swim_gait_blend_curve.add_point(Vector2.ONE)

	root_sm.add_node("LocomotionGait", _make_ground_gait(), Vector2.ZERO)

	# Keep the underwater idle on the horizontal swim pose. Blend2 sync keeps both
	# branches advancing during transitions; the slower idle cadence can still drift in phase.
	var swim_tree := AnimationNodeBlendTree.new()
	var n_swim := AnimationNodeAnimation.new()
	n_swim.animation = "Anim_Chibi_Swim"
	var n_idle_swim := AnimationNodeAnimation.new()
	n_idle_swim.animation = "Anim_Chibi_Swim"
	var n_swim_ual := AnimationNodeAnimation.new()
	n_swim_ual.animation = &"ual/Swim_Fwd"
	var n_idle_ual := AnimationNodeAnimation.new()
	n_idle_ual.animation = &"ual/Swim_Idle"
	var n_surface := AnimationNodeAnimation.new()
	n_surface.animation = "Anim_Chibi_SurfaceSwim"
	var n_tread := AnimationNodeAnimation.new()
	n_tread.animation = "Anim_Chibi_TreadWater"
	var b_tread := AnimationNodeBlend2.new()
	b_tread.sync = true
	var b_deep_idle := AnimationNodeBlend2.new()
	b_deep_idle.sync = true
	var b_swim_clip := AnimationNodeBlend2.new()
	b_swim_clip.sync = true
	var b_idle_clip := AnimationNodeBlend2.new()
	b_idle_clip.sync = true
	var b_surface := AnimationNodeBlend2.new()
	b_surface.sync = true
	var t_idle := AnimationNodeTimeScale.new()
	var t_tread := AnimationNodeTimeScale.new()
	var t_scale := AnimationNodeTimeScale.new()

	swim_tree.add_node("SwimClip", n_swim, Vector2(-420, -80))
	swim_tree.add_node("DeepIdleClip", n_idle_swim, Vector2(-420, 0))
	swim_tree.add_node("UALSwimForward", n_swim_ual, Vector2(-420, -180))
	swim_tree.add_node("UALSwimIdle", n_idle_ual, Vector2(-420, 80))
	swim_tree.add_node("SurfaceClip", n_surface, Vector2(-420, 60))
	swim_tree.add_node("TreadClip", n_tread, Vector2(-420, 180))
	swim_tree.add_node("DeepIdleSpeed", t_idle, Vector2(-220, -20))
	swim_tree.add_node("TreadSpeed", t_tread, Vector2(-220, 210))
	swim_tree.add_node("SwimClipBlend", b_swim_clip, Vector2(-220, -160))
	swim_tree.add_node("DeepIdleClipBlend", b_idle_clip, Vector2(-220, 40))
	swim_tree.add_node("DeepIdleBlend", b_deep_idle, Vector2(0, -100))
	swim_tree.add_node("TreadBlend", b_tread, Vector2(0, 130))
	swim_tree.add_node("SurfaceBlend", b_surface, Vector2(220, 0))
	swim_tree.add_node("SwimSpeed", t_scale, Vector2(180, 0))
	swim_tree.connect_node("SwimClipBlend", 0, "SwimClip")
	swim_tree.connect_node("SwimClipBlend", 1, "UALSwimForward")
	swim_tree.connect_node("DeepIdleClipBlend", 0, "DeepIdleClip")
	swim_tree.connect_node("DeepIdleClipBlend", 1, "UALSwimIdle")
	swim_tree.connect_node("DeepIdleSpeed", 0, "DeepIdleClipBlend")
	swim_tree.connect_node("TreadSpeed", 0, "TreadClip")
	swim_tree.connect_node("DeepIdleBlend", 0, "SwimClipBlend")
	swim_tree.connect_node("DeepIdleBlend", 1, "DeepIdleSpeed")
	swim_tree.connect_node("TreadBlend", 0, "SurfaceClip")
	swim_tree.connect_node("TreadBlend", 1, "TreadSpeed")
	swim_tree.connect_node("SurfaceBlend", 0, "DeepIdleBlend")
	swim_tree.connect_node("SurfaceBlend", 1, "TreadBlend")
	swim_tree.connect_node("SwimSpeed", 0, "SurfaceBlend")
	swim_tree.connect_node("output", 0, "SwimSpeed")
	root_sm.add_node("Swim", swim_tree, Vector2(0, 180))

	# Single-clip states can be retimed without changing the imported animations.
	var row := 0
	for state_key in STATE_TO_ANIM:
		var clip_name := _animation_path_for_state(state_key)
		if not anim_player.has_animation(clip_name):
			continue
		var sub := _make_single_animation_state(
			clip_name, state_key in TRAVERSAL_STATES or state_key == "BeamWalk"
		)
		root_sm.add_node(state_key, sub, Vector2(260 + (row % 4) * 180, (row / 4) * 90))
		row += 1
	for beat: StringName in ADAPTIVE_BEAT_STATES:
		var state_key: String = ADAPTIVE_BEAT_STATES[beat]
		var clip_path := _adaptive_clip_path_for_beat(beat)
		if not anim_player.has_animation(clip_path):
			continue
		var sub := _make_single_animation_state(clip_path, true)
		root_sm.add_node(state_key, sub, Vector2(1000 + (row % 4) * 180, (row / 4) * 90))
		row += 1

	# Default entry transition into LocomotionGait
	var start_tr := AnimationNodeStateMachineTransition.new()
	start_tr.advance_mode = AnimationNodeStateMachineTransition.ADVANCE_MODE_AUTO
	root_sm.add_transition("Start", "LocomotionGait", start_tr)

	anim_tree.tree_root = root_sm
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true
	_playback = anim_tree.get("parameters/playback") as AnimationNodeStateMachinePlayback
	process_priority = anim_tree.process_priority - 1
	anim_tree.mixer_applied.connect(_on_animation_applied)
	_apply_adaptive_state_clips()
	_apply_adaptive_swim_bindings()
	for state_key: String in TRAVERSAL_STATES:
		if root_sm.has_node(state_key):
			anim_tree.set("parameters/%s/Scale/scale" % state_key, 0.0)

	if root_sm.has_node("BeamWalk"):
		_beam_clip_length = anim_player.get_animation(STATE_TO_ANIM["BeamWalk"]).length
		anim_tree.set("parameters/BeamWalk/Scale/scale", 0.0)
	# Apply Unreal's rope-climb clip speed.
	if anim_tree.get("parameters/RopeClimb/Scale/scale") != null:
		anim_tree.set("parameters/RopeClimb/Scale/scale", 3.2)
	reset_for_respawn()


func _make_ground_gait() -> AnimationNodeBlendTree:
	var tree := AnimationNodeBlendTree.new()
	var idle := AnimationNodeAnimation.new()
	idle.animation = &"Anim_Chibi_Idle"
	var run := _make_stride_animation(_run_animation_name)
	var sprint := _make_stride_animation(&"Anim_Chibi_Sprint")
	var strides := AnimationNodeBlendSpace1D.new()
	strides.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	if _walk_animation_available:
		strides.min_space = 0.0
		strides.max_space = 2.0
		strides.add_blend_point(_make_stride_animation(UAL_FORWARD_WALK), 0.0, -1, "Walk")
		strides.add_blend_point(run, 1.0, -1, "Run")
		strides.add_blend_point(sprint, 2.0, -1, "Sprint")
	else:
		strides.min_space = 0.0
		strides.max_space = 1.0
		strides.add_blend_point(run, 0.0, -1, "Run")
		strides.add_blend_point(sprint, 1.0, -1, "Sprint")
	var idle_blend := AnimationNodeBlend2.new()
	idle_blend.sync = true
	var ground_phase := AnimationNodeTimeSeek.new()
	ground_phase.explicit_elapse = false

	# The course-only Adaptive profile keeps its accepted pre-Walk/Jog gait: the
	# production Run and Sprint clips with their distance-driven phase. The merged
	# Walk/Jog branch above remains active in every regular production route.
	var adaptive_strides := AnimationNodeBlendSpace1D.new()
	adaptive_strides.min_space = 0.0
	adaptive_strides.max_space = 1.0
	adaptive_strides.sync_mode = AnimationNodeBlendSpace1D.SYNC_MODE_CYCLIC_MUTABLE
	adaptive_strides.add_blend_point(
		_make_stride_animation(ADAPTIVE_RUN_ANIMATION), 0.0, -1, "Run"
	)
	adaptive_strides.add_blend_point(
		_make_stride_animation(&"Anim_Chibi_Sprint"), 1.0, -1, "Sprint"
	)
	var adaptive_phase := AnimationNodeTimeSeek.new()
	adaptive_phase.explicit_elapse = false
	var adaptive_idle := AnimationNodeAnimation.new()
	adaptive_idle.animation = &"Anim_Chibi_Idle"
	var adaptive_idle_blend := AnimationNodeBlend2.new()
	adaptive_idle_blend.sync = true
	var adaptive_profile_blend := AnimationNodeBlend2.new()
	adaptive_profile_blend.sync = true
	var adaptive_carry_clip := _make_stride_animation(&"ual/Walk_Carry")
	var adaptive_carry_phase := AnimationNodeTimeSeek.new()
	adaptive_carry_phase.explicit_elapse = false
	var adaptive_carry_blend := AnimationNodeBlend2.new()
	adaptive_carry_blend.sync = true

	var crouch_direction := AnimationNodeBlendSpace2D.new()
	crouch_direction.min_space = Vector2(-1.0, -1.0)
	crouch_direction.max_space = Vector2(1.0, 1.0)
	crouch_direction.blend_mode = AnimationNodeBlendSpace2D.BLEND_MODE_INTERPOLATED
	crouch_direction.sync = true
	crouch_direction.sync_mode = AnimationNodeBlendSpace2D.SYNC_MODE_CYCLIC_MUTABLE
	crouch_direction.cyclic_length = 1.0
	var crouch_point_count := 0
	for direction: Vector2 in ADAPTIVE_CROUCH_DIRECTIONAL_CLIPS:
		var clip_name: StringName = ADAPTIVE_CROUCH_DIRECTIONAL_CLIPS[direction]
		if anim_player.has_animation(clip_name):
			crouch_direction.add_blend_point(
				_make_stride_animation(clip_name), direction, -1,
				String(clip_name).trim_prefix("ual/Crouch_")
			)
			crouch_point_count += 1
	if crouch_point_count == 0:
		crouch_direction.add_blend_point(
			_make_stride_animation(_run_animation_name), Vector2(0.0, -1.0), -1, "Fallback"
		)
	var crouch_idle := AnimationNodeAnimation.new()
	crouch_idle.animation = ADAPTIVE_CROUCH_IDLE if anim_player.has_animation(ADAPTIVE_CROUCH_IDLE) \
		else &"Anim_Chibi_Idle"
	var crouch_phase := AnimationNodeTimeSeek.new()
	crouch_phase.explicit_elapse = false
	var crouch_motion_blend := AnimationNodeBlend2.new()
	crouch_motion_blend.sync = true
	var crouch_profile_blend := AnimationNodeBlend2.new()
	crouch_profile_blend.sync = true

	tree.add_node("Idle", idle, Vector2(-420, -60))
	tree.add_node("Strides", strides, Vector2(-420, 100))
	tree.add_node("GroundPhase", ground_phase, Vector2(-230, 100))
	tree.add_node("IdleBlend", idle_blend, Vector2(-50, 0))
	tree.add_node("AdaptiveStrides", adaptive_strides, Vector2(-420, 240))
	tree.add_node("AdaptiveGroundPhase", adaptive_phase, Vector2(-230, 240))
	tree.add_node("AdaptiveIdle", adaptive_idle, Vector2(-420, 360))
	tree.add_node("AdaptiveIdleBlend", adaptive_idle_blend, Vector2(-50, 160))
	tree.add_node("AdaptiveProfileBlend", adaptive_profile_blend, Vector2(160, 40))
	tree.add_node("AdaptiveCarryClip", adaptive_carry_clip, Vector2(-420, 720))
	tree.add_node("AdaptiveCarryPhase", adaptive_carry_phase, Vector2(-230, 720))
	tree.add_node("AdaptiveCarryBlend", adaptive_carry_blend, Vector2(360, 40))
	tree.add_node("CrouchIdle", crouch_idle, Vector2(-420, 440))
	tree.add_node("CrouchDirection", crouch_direction, Vector2(-420, 560))
	tree.add_node("CrouchPhase", crouch_phase, Vector2(-230, 560))
	tree.add_node("CrouchMotionBlend", crouch_motion_blend, Vector2(-50, 430))
	tree.add_node("CrouchBlend", crouch_profile_blend, Vector2(380, 180))
	tree.connect_node("GroundPhase", 0, "Strides")
	tree.connect_node("IdleBlend", 0, "Idle")
	tree.connect_node("IdleBlend", 1, "GroundPhase")
	tree.connect_node("AdaptiveGroundPhase", 0, "AdaptiveStrides")
	tree.connect_node("AdaptiveIdleBlend", 0, "AdaptiveIdle")
	tree.connect_node("AdaptiveIdleBlend", 1, "AdaptiveGroundPhase")
	tree.connect_node("AdaptiveProfileBlend", 0, "IdleBlend")
	tree.connect_node("AdaptiveProfileBlend", 1, "AdaptiveIdleBlend")
	tree.connect_node("AdaptiveCarryPhase", 0, "AdaptiveCarryClip")
	tree.connect_node("AdaptiveCarryBlend", 0, "AdaptiveProfileBlend")
	tree.connect_node("AdaptiveCarryBlend", 1, "AdaptiveCarryPhase")
	tree.connect_node("CrouchPhase", 0, "CrouchDirection")
	tree.connect_node("CrouchMotionBlend", 0, "CrouchIdle")
	tree.connect_node("CrouchMotionBlend", 1, "CrouchPhase")
	tree.connect_node("CrouchBlend", 0, "AdaptiveCarryBlend")
	tree.connect_node("CrouchBlend", 1, "CrouchMotionBlend")
	tree.connect_node("output", 0, "CrouchBlend")
	return tree


func _make_stride_animation(animation_name: StringName) -> AnimationNodeAnimation:
	var stride := AnimationNodeAnimation.new()
	stride.animation = animation_name
	stride.use_custom_timeline = true
	stride.timeline_length = 1.0
	stride.stretch_time_scale = true
	stride.loop_mode = Animation.LOOP_LINEAR
	return stride


func _mount_ual_library() -> void:
	if anim_player == null:
		return
	var library: AnimationLibrary
	if anim_player.has_animation_library(UAL_LIBRARY_NAME):
		library = anim_player.get_animation_library(UAL_LIBRARY_NAME)
	if library == null:
		if not ResourceLoader.exists(UAL_LIBRARY_PATH):
			return
		library = ResourceLoader.load(UAL_LIBRARY_PATH) as AnimationLibrary
	if library == null:
		push_warning("Chibi animation controller could not load the UAL library")
		return
	if not anim_player.has_animation_library(UAL_LIBRARY_NAME):
		var error := anim_player.add_animation_library(UAL_LIBRARY_NAME, library)
		if error != OK:
			push_warning("Chibi animation controller could not mount the UAL library: %s" % error_string(error))
			return
	_mount_adaptive_rootless_library(library)


func _mount_adaptive_rootless_library(source_library: AnimationLibrary) -> void:
	if anim_player == null or source_library == null \
		or anim_player.has_animation_library(&"adaptive"):
		return
	var adaptive_library := AnimationLibrary.new()
	for source_name: String in ADAPTIVE_ROOTLESS_SOURCE_CLIPS:
		var source_animation := source_library.get_animation(StringName(source_name))
		if source_animation == null:
			continue
		var rootless_animation := source_animation.duplicate(true) as Animation
		if rootless_animation == null:
			continue
		for track_index in range(rootless_animation.get_track_count() - 1, -1, -1):
			var path := rootless_animation.track_get_path(track_index)
			if path.get_subname_count() > 0 and StringName(path.get_subname(0)) == &"root":
				rootless_animation.remove_track(track_index)
		var alias_name := StringName(ADAPTIVE_ROOTLESS_SOURCE_CLIPS[source_name])
		rootless_animation.resource_name = String(alias_name)
		var error := adaptive_library.add_animation(alias_name, rootless_animation)
		if error != OK:
			push_warning("Could not register rootless Adaptive clip %s: %s" % [
				source_name, error_string(error)
			])
	if adaptive_library.get_animation_list().is_empty():
		return
	var error := anim_player.add_animation_library(&"adaptive", adaptive_library)
	if error != OK:
		push_warning("Chibi animation controller could not mount Adaptive clips: %s" % error_string(error))


func _make_single_animation_state(clip_path: StringName, with_phase: bool) -> AnimationNodeBlendTree:
	var sub := AnimationNodeBlendTree.new()
	var clip := AnimationNodeAnimation.new()
	clip.animation = clip_path
	var time_scale := AnimationNodeTimeScale.new()
	sub.add_node("Clip", clip, Vector2(-180, 0))
	sub.add_node("Scale", time_scale, Vector2(0, 0))
	sub.connect_node("Scale", 0, "Clip")
	if with_phase:
		var seek := AnimationNodeTimeSeek.new()
		seek.explicit_elapse = false
		sub.add_node("Phase", seek, Vector2(160, 0))
		sub.connect_node("Phase", 0, "Scale")
		sub.connect_node("output", 0, "Phase")
	else:
		sub.connect_node("output", 0, "Scale")
	return sub


func _resolve_animation(preferred: StringName, fallback: StringName) -> StringName:
	if anim_player != null and anim_player.has_animation(preferred):
		return preferred
	return fallback


func _animation_path_for_state(state_key: String) -> StringName:
	if _adaptive_traversal_enabled and ADAPTIVE_STATE_CLIPS.has(state_key):
		var adaptive_path := _adaptive_mantle_clip_path() if state_key == "MantleUp" \
			else StringName(ADAPTIVE_STATE_CLIPS[state_key])
		if anim_player != null and anim_player.has_animation(adaptive_path):
			return adaptive_path
	return StringName(STATE_TO_ANIM.get(state_key, ""))


func _adaptive_mantle_clip_path() -> StringName:
	if _adaptive_mantle_rise_m <= ADAPTIVE_MANTLE_CLIP_SPLIT_RISE_M:
		return &"adaptive/ClimbUp1m"
	if _adaptive_mantle_rise_m <= ADAPTIVE_MANTLE_TALL_RISE_M:
		return &"adaptive/ClimbUp2m"
	return &"adaptive/ClimbLedge"


func _adaptive_clip_path_for_beat(beat: StringName) -> StringName:
	if beat == &"mantle":
		return _adaptive_mantle_clip_path()
	return StringName(ADAPTIVE_BEAT_CLIPS.get(beat, ""))


func _set_state_clip(state_key: String, clip_path: StringName) -> bool:
	if anim_tree == null:
		return false
	var root_sm := anim_tree.tree_root as AnimationNodeStateMachine
	if root_sm == null or not root_sm.has_node(state_key):
		return false
	var state_tree := root_sm.get_node(state_key) as AnimationNodeBlendTree
	if state_tree == null:
		return false
	var clip_node := state_tree.get_node("Clip") as AnimationNodeAnimation
	if clip_node == null:
		return false
	clip_node.animation = clip_path
	return true


func _apply_adaptive_state_clips() -> void:
	for state_key: String in ADAPTIVE_STATE_CLIPS:
		var clip_path := _animation_path_for_state(state_key)
		if not clip_path.is_empty() and anim_player.has_animation(clip_path):
			_set_state_clip(state_key, clip_path)


func _is_adaptive_only_state(state_key: String) -> bool:
	for adaptive_state: String in ADAPTIVE_BEAT_STATES.values():
		if state_key == adaptive_state:
			return true
	return false


func set_adaptive_traversal_enabled(enabled: bool) -> void:
	if _adaptive_traversal_enabled == enabled:
		return
	var state_uses_adaptive_clip := ADAPTIVE_STATE_CLIPS.has(current_state)
	if not enabled and (_is_adaptive_only_state(current_state) or state_uses_adaptive_clip):
		clear_adaptive_traversal("LocomotionGait", 0.12)
	_adaptive_traversal_enabled = enabled
	_apply_adaptive_state_clips()
	_apply_adaptive_swim_bindings()
	_apply_ground_gait()
	if enabled and state_uses_adaptive_clip:
		play_state(current_state, 0.12, true)


func is_adaptive_traversal_enabled() -> bool:
	return _adaptive_traversal_enabled


func set_adaptive_mantle_rise(rise_m: float) -> void:
	_adaptive_mantle_rise_m = maxf(rise_m, 0.0)
	if _adaptive_traversal_enabled:
		_apply_adaptive_state_clips()


func get_adaptive_mantle_clip_for_rise(rise_m: float) -> StringName:
	var safe_rise := maxf(rise_m, 0.0)
	if safe_rise <= ADAPTIVE_MANTLE_CLIP_SPLIT_RISE_M:
		return &"adaptive/ClimbUp1m"
	if safe_rise <= ADAPTIVE_MANTLE_TALL_RISE_M:
		return &"adaptive/ClimbUp2m"
	return &"adaptive/ClimbLedge"


func set_adaptive_carry_animation(eligible: bool) -> void:
	_adaptive_carry_requested = eligible


func play_adaptive_traversal(
	beat: StringName, duration_s: float = 0.0, blend_s: float = 0.12,
	start_phase: float = 0.0
) -> bool:
	if not _adaptive_traversal_enabled or not ADAPTIVE_BEAT_STATES.has(beat):
		return false
	var state_key: String = ADAPTIVE_BEAT_STATES[beat]
	var clip_path := _adaptive_clip_path_for_beat(beat)
	var clip := anim_player.get_animation(clip_path) if anim_player != null else null
	if clip == null or anim_tree == null:
		return false
	var root_sm := anim_tree.tree_root as AnimationNodeStateMachine
	if root_sm == null or not root_sm.has_node(state_key):
		return false
	if not _set_state_clip(state_key, clip_path):
		return false
	var normalized_start := clampf(start_phase, 0.0, 0.999)
	var is_phase_driven := beat in ADAPTIVE_PHASE_BEATS
	var playback_scale := 1.0
	if duration_s > 0.0:
		playback_scale = maxf(0.01, clip.length * (1.0 - normalized_start) / duration_s)
	if is_phase_driven:
		playback_scale = 0.0
	anim_tree.set("parameters/%s/Scale/scale" % state_key, playback_scale)
	# Use the state machine's cross-fade even if the previous beat is still fading.
	# A repeated state keeps its current pose and receives the new phase request below.
	play_state(state_key, blend_s)
	anim_tree.set(
		"parameters/%s/Phase/seek_request" % state_key,
		clip.length * normalized_start
	)
	_active_adaptive_beat = beat
	if is_phase_driven:
		_phase_state = state_key
		_phase_length = clip.length
		_previous_action_phase = normalized_start
		_action_phase = normalized_start
		_phase_wrap_enabled = beat in [
			&"climb_left", &"climb_right", &"climb_up", &"climb_down",
			&"wall_run_left", &"wall_run_right",
		]
	else:
		_clear_traversal_phase()
	return true


func set_adaptive_traversal_phase(beat: StringName, normalized_phase: float) -> void:
	if not _adaptive_traversal_enabled or beat != _active_adaptive_beat \
		or beat not in ADAPTIVE_PHASE_BEATS:
		return
	var state_key: String = ADAPTIVE_BEAT_STATES.get(beat, "")
	if state_key.is_empty() or current_state != state_key or _phase_state != state_key:
		return
	set_traversal_phase(state_key, clampf(normalized_phase, 0.0, 1.0))


func clear_adaptive_traversal(
	fallback_state: String = "LocomotionGait", blend_s: float = 0.12
) -> void:
	var was_adaptive_state := _is_adaptive_only_state(current_state) \
		or (_adaptive_traversal_enabled and ADAPTIVE_STATE_CLIPS.has(current_state))
	_active_adaptive_beat = &""
	_clear_traversal_phase()
	if was_adaptive_state and current_state != fallback_state:
		play_state(fallback_state, blend_s, true)


func _clear_traversal_phase() -> void:
	_phase_state = ""
	_phase_length = 0.0
	_previous_action_phase = 0.0
	_action_phase = 0.0
	_phase_wrap_enabled = false


func _apply_adaptive_swim_bindings() -> void:
	if anim_tree == null:
		return
	var weight := 1.0 if _adaptive_traversal_enabled else 0.0
	anim_tree.set("parameters/Swim/SwimClipBlend/blend_amount", weight)
	anim_tree.set("parameters/Swim/DeepIdleClipBlend/blend_amount", weight)


func _rectify_anim_quaternions(anim: Animation) -> void:
	for ti in anim.get_track_count():
		if anim.track_get_type(ti) != Animation.TYPE_ROTATION_3D:
			continue
		var kc := anim.track_get_key_count(ti)
		if kc < 2:
			continue
		var prev_q: Quaternion = anim.track_get_key_value(ti, 0)
		for ki in range(1, kc):
			var q: Quaternion = anim.track_get_key_value(ti, ki)
			if prev_q.dot(q) < 0.0:
				q = -q
				anim.track_set_key_value(ti, ki, q)
			prev_q = q


func set_locomotion_gait(
	planar_speed: float, config: ParkourConfig, delta: float,
	wade_weight: float = 0.0, adaptive_profile: bool = false
) -> String:
	_adaptive_ground_profile_enabled = adaptive_profile
	var response := 1.0 - exp(-15.0 * delta)
	var move_weight := smoothstep(config.run_anim_threshold, config.base_run_speed * 0.55, planar_speed)
	move_weight = lerpf(move_weight, 0.60 * smoothstep(0.08, 1.45, planar_speed), wade_weight)
	_ground_weight = lerpf(_ground_weight, move_weight, response)
	var sprint_weight := smoothstep(config.sprint_anim_threshold, config.max_flow_speed, planar_speed)
	_sprint_blend = lerpf(_sprint_blend, sprint_weight, response)
	# A low-speed walk and jog share one continuous phase. The Walk-to-Jog blend uses
	# the existing idle-to-run speed band, so it adds presentation without a new input
	# or movement mode.
	if _walk_animation_available:
		var walk_jog_target := smoothstep(
			config.base_run_speed * WALK_TO_JOG_START_SPEED_RATIO,
			config.base_run_speed * WALK_TO_JOG_END_SPEED_RATIO,
			planar_speed
		)
		_walk_jog_blend = lerpf(_walk_jog_blend, walk_jog_target, response)
	else:
		_walk_jog_blend = 0.0
	# One shared phase follows traveled distance. Normalize each clip to a one-second
	# timeline, while its authored length × reference speed defines its cycle distance.
	var run_cycle_distance := _adaptive_run_clip_length * config.base_run_speed \
		if adaptive_profile else _run_clip_length * config.base_run_speed
	if _walk_animation_available and not adaptive_profile:
		var walk_cycle_distance := _walk_clip_length * WALK_REFERENCE_SPEED
		run_cycle_distance = lerpf(walk_cycle_distance, run_cycle_distance, _walk_jog_blend)
	var sprint_cycle_distance := _sprint_clip_length * config.max_flow_speed
	var cycle_distance := lerpf(run_cycle_distance, sprint_cycle_distance, _sprint_blend)
	var wade_cycle_distance := maxf(WADE_CYCLE_DISTANCE, planar_speed / WADE_MAX_CYCLES_PER_SECOND)
	cycle_distance = lerpf(cycle_distance, wade_cycle_distance, wade_weight)
	var phase_advance := planar_speed * delta / maxf(cycle_distance, 0.001)
	_ground_phase_previous = _ground_phase
	_ground_phase = fposmod(_ground_phase + phase_advance, 1.0)
	_apply_ground_gait()
	play_state("LocomotionGait", SWIM_GAIT_BLEND_TIME if current_state == "Swim" else 0.13)
	if _ground_weight < 0.12:
		return "Idle"
	return "Sprint" if _sprint_blend > 0.5 else "Run"


func _apply_ground_gait() -> void:
	if anim_tree == null:
		return
	anim_tree.set(GAIT_PATH + "IdleBlend/blend_amount", _ground_weight)
	var stride_position := _sprint_blend
	if _walk_animation_available:
		stride_position += _walk_jog_blend
	anim_tree.set(GAIT_PATH + "Strides/blend_position", stride_position)
	anim_tree.set(
		GAIT_PATH + "AdaptiveProfileBlend/blend_amount",
		1.0 if _adaptive_ground_profile_enabled else 0.0
	)
	anim_tree.set(GAIT_PATH + "AdaptiveIdleBlend/blend_amount", _ground_weight)
	anim_tree.set(GAIT_PATH + "AdaptiveStrides/blend_position", _sprint_blend)
	anim_tree.set(GAIT_PATH + "AdaptiveCarryBlend/blend_amount", _adaptive_carry_weight)
	anim_tree.set(GAIT_PATH + "CrouchBlend/blend_amount", _adaptive_crouch_blend_weight)
	anim_tree.set(GAIT_PATH + "CrouchMotionBlend/blend_amount", _adaptive_crouch_motion_weight)
	anim_tree.set(GAIT_PATH + "CrouchDirection/blend_position", _adaptive_crouch_direction)


func set_adaptive_crouch_animation(
	adaptive_profile: bool, ducking: bool, planar_speed: float,
	local_travel_direction: Vector2, delta: float
) -> void:
	## Blend the course-only duck presentation from collision-resolved travel.
	_adaptive_ground_profile_enabled = adaptive_profile
	var should_duck := _adaptive_crouch_animation_available and adaptive_profile and ducking
	_adaptive_crouch_target_weight = 1.0 if should_duck else 0.0
	var blend_rate := ADAPTIVE_CROUCH_ENTRY_BLEND_RATE if should_duck \
		else ADAPTIVE_CROUCH_BLEND_RATE
	var blend_alpha := 1.0 - exp(-blend_rate * maxf(delta, 0.0))
	_adaptive_crouch_blend_weight = lerpf(
		_adaptive_crouch_blend_weight, _adaptive_crouch_target_weight, blend_alpha
	)
	var target_motion_weight := smoothstep(0.10, 0.65, planar_speed) if should_duck else 0.0
	var motion_alpha := 1.0 - exp(-ADAPTIVE_CROUCH_MOTION_BLEND_RATE * maxf(delta, 0.0))
	_adaptive_crouch_motion_weight = lerpf(
		_adaptive_crouch_motion_weight, target_motion_weight, motion_alpha
	)
	if should_duck and local_travel_direction.length_squared() > 0.01:
		var direction_alpha := 1.0 - exp(-20.0 * maxf(delta, 0.0))
		_adaptive_crouch_direction = _adaptive_crouch_direction.lerp(
			local_travel_direction.normalized(), direction_alpha
		).limit_length(1.0)
	_adaptive_crouch_clip = ADAPTIVE_CROUCH_IDLE if _adaptive_crouch_motion_weight <= 0.5 \
		else _dominant_adaptive_crouch_clip(_adaptive_crouch_direction)
	_apply_ground_gait()


func _dominant_adaptive_crouch_clip(direction: Vector2) -> StringName:
	var selected_clip := ADAPTIVE_CROUCH_IDLE
	var selected_dot := -INF
	var normalized_direction := direction.normalized()
	for clip_direction: Vector2 in ADAPTIVE_CROUCH_DIRECTIONAL_CLIPS:
		var score := normalized_direction.dot(clip_direction.normalized())
		if score > selected_dot:
			selected_dot = score
			selected_clip = ADAPTIVE_CROUCH_DIRECTIONAL_CLIPS[clip_direction]
	return selected_clip


func get_adaptive_crouch_clip_state() -> Dictionary:
	## Readable clip diagnostic for focused capture and runtime regression checks.
	var state_is_locomotion := _playback != null \
		and _playback.get_current_node() == &"LocomotionGait"
	var branch_weight := _adaptive_crouch_blend_weight if _adaptive_crouch_animation_available \
		and _adaptive_ground_profile_enabled and state_is_locomotion \
		and anim_tree != null and anim_tree.active else 0.0
	return {
		"active": branch_weight > 0.05,
		"clip": String(_adaptive_crouch_clip),
		"blend_weight": branch_weight,
		"motion_weight": _adaptive_crouch_motion_weight,
		"direction": _adaptive_crouch_direction,
	}


func get_ground_phase() -> float:
	## Normalized shared stride phase. Left strike is 0; right strike is 0.5.
	return fposmod(_ground_phase, 1.0)


func align_ground_strike(side: int) -> void:
	## Enter the stride at the shoe chosen on contact, with no interpolation from the old gait.
	_ground_phase = LEFT_STRIKE_PHASE if side == 0 else RIGHT_STRIKE_PHASE
	_ground_phase_previous = _ground_phase


func advance_adaptive_turn_step(delta: float) -> void:
	## Play one restrained half stride while the grounded Adaptive pose turns in place.
	if current_state != "LocomotionGait" or anim_tree == null or delta <= 0.0:
		return
	_ground_weight = maxf(_ground_weight, 0.55)
	_sprint_blend = move_toward(_sprint_blend, 0.0, delta * 5.0)
	_ground_phase_previous = _ground_phase
	_ground_phase = fposmod(_ground_phase + delta * 1.4, 1.0)
	_apply_ground_gait()


func get_interpolated_ground_phase() -> float:
	var phase_delta := fposmod(_ground_phase - _ground_phase_previous, 1.0)
	var fraction := clampf(Engine.get_physics_interpolation_fraction(), 0.0, 1.0)
	return fposmod(_ground_phase_previous + phase_delta * fraction, 1.0)


func get_ground_contact_duration() -> float:
	## Fraction of one stride reserved for ground contact and its blends.
	return GROUND_CONTACT_DURATION


func get_ground_gait_weight() -> float:
	if current_state != "LocomotionGait" or _playback == null or _playback.get_current_node() != &"LocomotionGait":
		return 0.0
	return clampf(_ground_weight, 0.0, 1.0)


func begin_running_landing(
	impact_speed: float, duration: float = RUNNING_LANDING_DURATION
) -> void:
	## Enter locomotion immediately and blend a brief compression over its advancing gait.
	_running_landing_elapsed = 0.0
	_running_landing_strength = clampf(impact_speed / 8.0, 0.45, 1.0)
	_running_landing_duration = maxf(duration, 0.001)
	play_state("LocomotionGait", 0.08)


func end_running_landing() -> void:
	## A buffered or immediate jump should release the landing compression on takeoff.
	_running_landing_elapsed = _running_landing_duration
	_running_landing_strength = 0.0


func get_running_landing_weight() -> float:
	if _running_landing_elapsed >= _running_landing_duration:
		return 0.0
	var t := clampf(_running_landing_elapsed / _running_landing_duration, 0.0, 1.0)
	return _running_landing_strength * (1.0 - smoothstep(0.0, 1.0, t))


func _find_skeleton(root: Node) -> Skeleton3D:
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _apply_running_landing_pose() -> void:
	var weight := get_running_landing_weight()
	if weight <= 0.001 or _skeleton == null:
		return
	# These are local pose deltas applied after AnimationTree sampling. The following
	# sample replaces them, so the overlay does not accumulate or affect root motion.
	if _pelvis_bone >= 0:
		var pelvis := _skeleton.get_bone_pose(_pelvis_bone)
		var down_in_skeleton := _skeleton.global_transform.basis.inverse() * Vector3.DOWN
		var pelvis_parent := _skeleton.get_bone_parent(_pelvis_bone)
		var parent_basis := Basis.IDENTITY
		if pelvis_parent >= 0:
			parent_basis = _skeleton.get_bone_global_pose(pelvis_parent).basis
		pelvis.origin += parent_basis.inverse() * down_in_skeleton * (0.055 * weight)
		_skeleton.set_bone_pose(_pelvis_bone, pelvis)
	if _spine_bone >= 0:
		var spine := _skeleton.get_bone_pose(_spine_bone)
		spine.basis = (spine.basis * Basis(Vector3.RIGHT, deg_to_rad(-7.0 * weight))).orthonormalized()
		_skeleton.set_bone_pose(_spine_bone, spine)


func _on_animation_applied() -> void:
	_apply_running_landing_pose()


func set_swim_blend(surface_weight: float, tread_weight: float, speed_scale: float, glide_weight: float = 0.0) -> void:
	play_state("Swim", SWIM_GAIT_BLEND_TIME)
	if anim_tree == null:
		return
	_apply_adaptive_swim_bindings()
	var glide := clampf(glide_weight, 0.0, 1.0)
	var playback_scale := maxf(0.01, lerpf(speed_scale, SWIM_GLIDE_CADENCE, glide))
	var idle_scale := SWIM_IDLE_CADENCE / playback_scale
	anim_tree.set("parameters/Swim/SurfaceBlend/blend_amount", clampf(surface_weight, 0.0, 1.0))
	anim_tree.set("parameters/Swim/TreadBlend/blend_amount", clampf(tread_weight, 0.0, 1.0))
	anim_tree.set("parameters/Swim/DeepIdleBlend/blend_amount", clampf(tread_weight, 0.0, 1.0))
	anim_tree.set("parameters/Swim/SwimSpeed/scale", playback_scale)
	anim_tree.set("parameters/Swim/DeepIdleSpeed/scale", idle_scale)
	anim_tree.set("parameters/Swim/TreadSpeed/scale", idle_scale)


func play_state(state_key: String, xfade: float = 0.12, restart: bool = false) -> void:
	if _playback == null or anim_tree == null:
		return
	if current_state == state_key and not restart:
		return
	var sm := anim_tree.tree_root as AnimationNodeStateMachine
	if sm == null or not sm.has_node(state_key):
		return
	var from_state := _playback.get_current_node()
	if from_state != state_key and _is_adaptive_only_state(from_state):
		_active_adaptive_beat = &""
	current_state = state_key
	# Blending inverted sloth poses can rotate the pelvis upright through the rope.
	var rope_cut := state_key in ROPE_CUT_STATES or from_state in [&"RopeHang", &"RopeClimb"]
	# Gameplay actions must start on entry even if the previous fade is still active.
	if rope_cut or from_state.is_empty() or (restart and (from_state == state_key or not _playback.get_fading_from_node().is_empty())):
		_playback.start(state_key, true)
		return
	if from_state != state_key:
		var transition: AnimationNodeStateMachineTransition
		if sm.has_transition(from_state, state_key):
			for i in sm.get_transition_count():
				if sm.get_transition_from(i) == from_state and sm.get_transition_to(i) == state_key:
					transition = sm.get_transition(i)
					break
		else:
			transition = AnimationNodeStateMachineTransition.new()
			sm.add_transition(from_state, state_key, transition)
		if transition != null:
			transition.xfade_time = xfade
		var swim_handoff := (from_state == &"LocomotionGait" and state_key == "Swim") \
			or (from_state == &"Swim" and state_key == "LocomotionGait")
		if swim_handoff:
			transition.xfade_curve = _swim_gait_blend_curve
	_playback.travel(state_key)


func play_action(state_key: String, duration: float, xfade: float = 0.06, clip_fraction: float = 1.0) -> void:
	if anim_tree == null or not STATE_TO_ANIM.has(state_key):
		return
	var clip_name := _animation_path_for_state(state_key)
	if not anim_player.has_animation(clip_name):
		return
	var clip := anim_player.get_animation(clip_name)
	if state_key in TRAVERSAL_STATES:
		_phase_state = state_key
		_phase_length = clip.length
		_previous_action_phase = 0.0
		_action_phase = 0.0
		_phase_wrap_enabled = false
	else:
		anim_tree.set("parameters/%s/Scale/scale" % state_key, clip.length * clip_fraction / maxf(duration, 0.001))
	play_state(state_key, xfade, true)


func set_traversal_phase(state_key: String, phase: float) -> void:
	if state_key == _phase_state:
		_previous_action_phase = _action_phase
		_action_phase = phase


func set_balance_walk_phase(phase: float, starting: bool) -> void:
	_previous_beam_phase = phase if starting else _beam_phase
	_beam_phase = phase


func _process(delta: float) -> void:
	if _running_landing_elapsed < _running_landing_duration:
		_running_landing_elapsed = minf(
			_running_landing_elapsed + delta, _running_landing_duration
		)
	# Walk_Carry is a stride pose; fade it out when the runner stops or enters
	# the fast sprint band instead of treating it like a carry idle pose.
	var carry_target := _ground_weight * (1.0 - _sprint_blend) \
		if _adaptive_traversal_enabled and _adaptive_ground_profile_enabled \
		and _adaptive_carry_requested else 0.0
	_adaptive_carry_weight = lerpf(
		_adaptive_carry_weight, carry_target, 1.0 - exp(-ADAPTIVE_CARRY_BLEND_RATE * delta)
	)
	if anim_tree != null:
		# TimeSeek is downstream from a one-second normalized blend space, so this
		# render sample interpolates the same physics phase exposed to the foot solver.
		anim_tree.set(GAIT_PATH + "GroundPhase/seek_request", get_interpolated_ground_phase())
		anim_tree.set(GAIT_PATH + "AdaptiveGroundPhase/seek_request", get_interpolated_ground_phase())
		anim_tree.set(GAIT_PATH + "CrouchPhase/seek_request", get_interpolated_ground_phase())
		anim_tree.set(GAIT_PATH + "AdaptiveCarryPhase/seek_request", get_interpolated_ground_phase())
		anim_tree.set(GAIT_PATH + "AdaptiveCarryBlend/blend_amount", _adaptive_carry_weight)
		if current_state == "BeamWalk" and _beam_clip_length > 0.0:
			var advance := fposmod(_beam_phase - _previous_beam_phase, 1.0)
			var phase := fposmod(_previous_beam_phase + advance * Engine.get_physics_interpolation_fraction(), 1.0)
			anim_tree.set("parameters/BeamWalk/Phase/seek_request", phase * _beam_clip_length)
	if _phase_state.is_empty():
		return
	var phase := _action_phase
	if current_state == _phase_state:
		var fraction := Engine.get_physics_interpolation_fraction()
		var phase_end := _action_phase
		if _phase_wrap_enabled and _previous_action_phase > 0.75 and _action_phase < 0.25:
			phase_end += 1.0
		elif _phase_wrap_enabled and _previous_action_phase < 0.25 and _action_phase > 0.75:
			phase_end -= 1.0
		phase = lerpf(_previous_action_phase, phase_end, fraction)
		if _phase_wrap_enabled:
			phase = fposmod(phase, 1.0)
	anim_tree.set("parameters/%s/Phase/seek_request" % _phase_state, phase * _phase_length)
	if current_state != _phase_state:
		_active_adaptive_beat = &""
		_clear_traversal_phase()


func reset_for_respawn() -> void:
	_ground_weight = 0.0
	_walk_jog_blend = 0.0
	_sprint_blend = 0.0
	_ground_phase_previous = 0.0
	_ground_phase = 0.0
	_adaptive_ground_profile_enabled = false
	_adaptive_crouch_target_weight = 0.0
	_adaptive_crouch_blend_weight = 0.0
	_adaptive_crouch_motion_weight = 0.0
	_adaptive_crouch_direction = Vector2(0.0, -1.0)
	_adaptive_crouch_clip = ADAPTIVE_CROUCH_IDLE
	_adaptive_carry_requested = false
	_adaptive_carry_weight = 0.0
	_active_adaptive_beat = &""
	_running_landing_elapsed = RUNNING_LANDING_DURATION
	_running_landing_strength = 0.0
	_running_landing_duration = RUNNING_LANDING_DURATION
	_clear_traversal_phase()
	current_state = "LocomotionGait"
	_apply_ground_gait()
	if _playback != null:
		_playback.start("LocomotionGait", true)
