class_name ParkourController
extends CharacterBody3D

signal ground_footstep_planted(side: StringName, position: Vector3, normal: Vector3, forward: Vector3, support: Node3D, support_rid: RID)
signal ground_footsteps_reset
signal parkour_state_changed(previous_state: String, new_state: String)


const ParkourMotionGraph := preload("res://features/runner/movement/parkour_motion_graph.gd")

const ExpressionDirector := preload("res://features/runner/expressions/scripts/expression_director.gd")

## Parkour controller coordinated with Godot State Charts, Phantom Camera,
## AnimationTree, and ChibiPoseModifier.

const WORLD_MASK := 1 # Layer 1: World
const TRAVERSAL_SOLID_MASK := WORLD_MASK | (1 << 2) # World and Climbable
const TRAVERSAL_CONTACT_SLOP := 0.002
const TRAVERSAL_PATH_SECTIONS := 24
const MIN_LEDGE_SHIMMY_SAMPLE_STEP := 0.004
const MIN_LEDGE_SHIMMY_SAMPLE_ADVANCE := 0.002
const ADAPTIVE_SUPPORT_SAMPLE_SPACING := 0.10
const ADAPTIVE_DUCK_PROBE_MIN := 0.32
const ADAPTIVE_DUCK_PROBE_MAX := 0.75
const UPWARD_CLIMB_INPUT_THRESHOLD := 0.42
const JUMP_POSE_DURATION := 0.27
const GROUND_PIVOT_DURATION := 0.18
const MIN_SOFT_LAND_IMPACT_SPEED := 2.1
const LEDGE_DROP_COAST_DURATION := 0.18
const LEDGE_DROP_LATERAL_BRAKE_SCALE := 0.30
const LEDGE_DROP_REGRAB_MIN_DROP := 0.25
const ROPE_SWING_BACKFLIP_ARC_RATIO := 0.65
const ROPE_SWING_BACKFLIP_ARC_MAX_RATIO := 0.90
const ROPE_SWING_BACKFLIP_RISING_MIN_ANGULAR_SPEED := 0.55
const ROPE_SWING_BACKFLIP_RISING_MAX_ANGULAR_SPEED := 1.80
const ROPE_SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE := 0.22
const ROPE_SWING_BACKFLIP_DURATION := 0.78
const ROPE_SWING_BACKFLIP_LANDING_WINDOW := 1.25
const ROPE_SWING_FORWARD_INPUT_DEADZONE := 0.15
const VAULT_PHASES := [0.0, 0.24, 0.42, 0.72, 1.0]
const WallClimbMotion := preload("res://features/runner/climbing/wall_climb_motion.gd")
const WallClimbGeometry := preload("res://features/runner/climbing/wall_climb_geometry.gd")
const ParkourContactSnapshot := preload("res://features/runner/movement/parkour_contact_snapshot.gd")
const ParkourLedgeTransfer := preload("res://features/runner/movement/parkour_ledge_transfer.gd")
const ParkourSwingSolver := preload("res://features/runner/movement/parkour_swing_solver.gd")
const ParkourStationOfferResolver := preload("res://features/runner/movement/parkour_station_offer_resolver.gd")
const RunnerWindField3D := preload("res://features/runner/movement/wind_field_3d.gd")
const PickupItem := preload("res://features/items/scripts/pickup_item.gd")
const PlayerInventory := preload("res://features/items/inventory/player_inventory.gd")
const PlayerHotbar := preload("res://features/items/inventory/player_hotbar.gd")
const ItemDefinition := preload("res://features/items/inventory/item_definition.gd")
const ParkourStationArbitrator := preload("res://features/stations/capabilities/parkour_station_arbitrator.gd")
const BALANCE_WALK_SPEED := 1.70
const BALANCE_TURN_SPEED := 10.5
const WIND_MAX_BACKSTEP_SPEED := 0.8
const WIND_TAILWIND_BONUS_RATIO := 0.12
const WIND_IDLE_CARRY_SPEED := 1.45
const WIND_SLIDE_CARRY_SPEED := 2.4
const WIND_SLIDE_MIN_SPEED := 3.5
const WIND_SLIDE_TURN_DURATION := 0.68
const WIND_SLIDE_SPEED_LIMIT := 8.2
const WIND_SCARF_GLIDE_MAX_CARRY_SPEED := 3.0
const WIND_SCARF_GLIDE_CARRY_ACCEL := 15.0
const WIND_SCARF_GLIDE_RELEASE_ACCEL := 4.5
const SCARF_RUNNING_LANDING_MIN_SPEED := 1.0
const LEDGE_CATCH_SNAPSHOT_WINDOW := 0.12
@export var config: ParkourConfig
@export var state_chart: StateChart
@export var chibi_input: ChibiInput
@export var camera_ctrl: ChibiCameraController
@export var anim_ctrl: ChibiAnimController
@export var pose_mod: ChibiPoseModifier
@export var juice: ChibiJuice
@export var collision_shape: CollisionShape3D
@export var visual_pivot: Node3D
@export var touch_hud: TouchControlsHUD

## Compatibility label for read-only consumers. The accepted mode is stored
## only by this runner's machine.
var current_state: String:
	get:
		var state_id := get_motion_state_id()
		return String(state_id.key) if state_id != null else "Locomotion"
var current_anim_label: String = "Idle"
var flow_level: float = 0.0
var _read_view: ChibiRunnerReadView
var _motion_machine: ShFsmMachine
var _motion_request_in_progress: bool = false
var external_walk_speed_cap: float = 99.0 # Used by ChibiPool wading slowdown
## Visit-local opt-in for the Nature Obstacle Course. Ordinary production routes
## leave this false and keep the shipped grounded movement unchanged.
var adaptive_grounded_movement: bool = false
var _adaptive_ducking: bool = false
var _adaptive_reset_in_progress: bool = false
var _adaptive_reset_check_pending: bool = false
var resolved_planar_speed: float = 0.0
# Read-only by convention: the active field sample and pose response shared with
# ChibiPoseModifier. A scene or station supplies any RunnerWindField3D provider.
var wind_field: RunnerWindField3D
var wind_velocity: Vector3 = Vector3.ZERO
var wind_brace_weight: float = 0.0
var wind_recoil_weight: float = 0.0
var wind_reset_serial: int = 0
var scarf_wind_load: float = 0.0
var scarf_wind_velocity: Vector3 = Vector3.ZERO
var _wind_field_inside: bool = false
var _wind_field_slide_latched: bool = false
var _wind_slide_elapsed: float = 0.0
var _scarf_wind_carry_velocity: Vector3 = Vector3.ZERO
var _scarf_wind_flow_attribution_velocity: Vector3 = Vector3.ZERO
var ground_pivot_weight: float = 0.0
var ground_pivot_side: int = 0
var _ground_pivot_elapsed: float = GROUND_PIVOT_DURATION

# Public scarf telemetry consumed by the character pose and touch HUD.
var scarf_glide_phase: StringName = &"stowed"
var scarf_glide_progress: float = 0.0
var scarf_glide_stow_open: float = 0.0
var scarf_glide_bank: float = 0.0
## True while an opened scarf is wrapping from a dry grounded touchdown.
## It remains latched through an immediate hop so the hand/cloth timeline can finish.
var scarf_glide_touchdown: bool = false
var _scarf_glide_used_this_airtime: bool = false
var _scarf_glide_clearance := BoxShape3D.new()
var _scarf_glide_cancel_action_frame: int = -1

# Core timers & feel buffers
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
enum JumpSequence { NONE, FIRST_JUMP, SECOND_JUMP }
var _jump_sequence := JumpSequence.NONE
var air_time: float = 0.0
var peak_fall_speed: float = 0.0
var was_falling: bool = false
var land_anim_timer: float = 0.0
var _air_anim_timer: float = 0.0
var bounce_anim_timer: float = 0.0
var roll_buffer_timer: float = 0.0
var super_bounce_active: bool = false
var super_bounce_grace_timer: float = 0.0
var last_trampoline_velocity: float = 0.0
var last_trampoline_super_mult: float = 1.22
var suppress_auto_roll: bool = false

# Cooldowns
var ledge_grab_cooldown: float = 0.0
var wall_run_cooldown: float = 0.0
var corner_turn_cooldown: float = 0.0
var trampoline_cooldown: float = 0.0
var pole_cooldown: float = 0.0
var beam_cooldown: float = 0.0
var line_cooldown: float = 0.0
var swing_cooldown: float = 0.0

# SpeedVault state
var _vault_alpha: float = 0.0
var _vault_duration: float = 0.80
var _vault_points := PackedVector3Array()
var _vault_exit_velocity := Vector3.ZERO

# Ledge / Shimmy / Corner / Mantle state
var ledge_edge_point: Vector3 = Vector3.ZERO
var ledge_wall_normal: Vector3 = Vector3.FORWARD
var ledge_support: Node3D = null
var ledge_capsule_pad: float = 0.0
var ledge_hang_time: float = 0.0
var _adaptive_ledge_entry_duration := 0.0
var ledge_shimmy_cooldown: float = 0.0
var mantle_alpha: float = 0.0
var _mantle_duration: float = 0.88
var _mantle_start: Vector3 = Vector3.ZERO
var _mantle_hang: Vector3 = Vector3.ZERO
var _mantle_lift: Vector3 = Vector3.ZERO
var _mantle_end: Vector3 = Vector3.ZERO
var _mantle_anchors: MantleAnchors
var _mantle_clip_start := 0.0
var shimmy_phase: float = 0.0
var shimmy_step_duration: float = 0.0
var shimmy_start_edge: Vector3 = Vector3.ZERO
var shimmy_end_edge: Vector3 = Vector3.ZERO
var shimmy_path_samples: Array[Dictionary] = []
var shimmy_path_is_curved: bool = false
var _ledge_travel_velocity := Vector3.ZERO
var _ledge_drop_coast_axis := Vector3.ZERO
var _ledge_drop_coast_time := 0.0
var _ledge_local_edge := Vector3.ZERO
var _ledge_local_normal := Vector3.FORWARD
var _ledge_local_frame_valid := false
var _shimmy_direction_sign := 0.0
var _shimmy_returning := false
var _ledge_transfer := ParkourLedgeTransfer.new()
var _ledge_catch_snapshot: ParkourContactSnapshot
var _ledge_catch_snapshot_time := 0.0
var _ledge_transfer_opposite_was_held := false
var _ledge_one_hand_horizontal_release_sign := 0.0
var _ledge_catch_settle_time := 0.0
var _manual_drop_recatch_active := false
var _manual_drop_recatch_requested := false
var _manual_drop_source_height := -INF
var _manual_drop_approach := Vector3.ZERO
var _auto_traversal_regrab_suppressed := false
var _corner_alpha: float = 0.0
var _corner_start_pos: Vector3 = Vector3.ZERO
var _corner_ctrl_pos: Vector3 = Vector3.ZERO
var _corner_end_pos: Vector3 = Vector3.ZERO
var _corner_start_yaw: float = 0.0
var _corner_end_yaw: float = 0.0
var _corner_new_edge: Vector3 = Vector3.ZERO
var _corner_new_normal: Vector3 = Vector3.FORWARD
var _corner_new_support: Node3D = null

# WallRun state
var _wall_run_entry_armed: bool = false
var _wall_run_timer: float = 0.0
var _wall_run_side: float = 1.0
var _wall_run_normal: Vector3 = Vector3.RIGHT
var _wall_run_dir: Vector3 = Vector3.FORWARD

# Slide & LandRoll state
var _slide_timer: float = 0.0
var _slide_dir: Vector3 = Vector3.FORWARD
var _slide_speed: float = 0.0
var _slide_dive_time: float = 0.0
var _standing_clearance := CapsuleShape3D.new()
var _adaptive_duck_clearance := CapsuleShape3D.new()
var _adaptive_overhead_clearance := CapsuleShape3D.new()
var _traversal_capsule := CapsuleShape3D.new()
var _roll_timer: float = 0.0
var _roll_dir: Vector3 = Vector3.FORWARD

# Interactive states
var _pole_top_pos: Vector3 = Vector3.ZERO
var _pole_hold_time: float = 0.0
var _pole_hop_start: Vector3 = Vector3.ZERO
var _pole_hop_end: Vector3 = Vector3.ZERO
var _pole_hop_source: ParkourStationPerchSupport
var _pole_hop_target: ParkourStationPerchSupport
var _pole_hop_alpha: float = 0.0
var _pole_hop_duration: float = 0.48
var _pole_hop_arc: float = 0.65

var _active_perch: ParkourStationPerchSupport
var _balance_support: ParkourStationBalanceSupport
var _rope_previous_progress := 0.0
var _rope_guide_bend: ParkourStationBalanceBend
var _rope_guide_bend_identity: int = -1
var _rope_guide_axis := Vector3.ZERO
var _beam_footing := preload("res://features/runner/movement/balance_footing.gd").new()
var _beam_progress: float = 0.0
var _beam_direction := 1.0

var _active_line: ParkourStationLineSupport
var _line_distance: float = 0.0
var _line_length: float = 9.0
var _line_is_zip: bool = false
var _line_facing_sign: float = 1.0
var _line_time: float = 0.0
var _rope_climb_sfx_timer: float = 0.0
var _zip_speed: float = 4.0
var _zip_min: float = 3.8
var _zip_max: float = 7.4

var _active_swing: ParkourStationSwingSupport
var _swing_anchor: Vector3 = Vector3.ZERO
var _swing_length: float = 2.4
var _swing_plane_fwd: Vector3 = Vector3.FORWARD
var _swing_angle: float = 0.0
var _swing_ang_vel: float = 0.0
var _swing_max_angle: float = deg_to_rad(56.0)
var _swing_pump_accel: float = 3.4
var _swing_launch_boost_up: float = 2.6
var _swing_time: float = 0.0
var _swing_entry_offset := Vector3.ZERO
var _rope_swing_backflip_active := false
var _rope_swing_backflip_elapsed := 0.0
var _rope_swing_backflip_release_pitch := 0.0
var _rope_swing_backflip_target_pitch := 0.0
var _rope_swing_backflip_initial_turn_slope := 0.0
var _rope_swing_backflip_start_center := Vector3.ZERO
var _rope_swing_backflip_landing_pending := false
var _rope_swing_backflip_landing_time_left := 0.0
var _rope_swing_drop_air_control_locked := false

# External controllers (Water / Climbing)
var _active_water_body: WaterBody3D = null
var _swim_controller := ChibiSwimController.new()
var _wall_climb := WallClimbMotion.new()
var _wall_climb_rig: ChibiPoseModifier
var _wall_climb_cooldown := 0.0
var _wall_climb_probe_timer := 0.0
var _air_wall_approach := Vector3.ZERO
var _wall_jump_buffer := 0.0
var _wall_jump_direction := Vector2.ZERO
var _wall_upward_leap := false
var _wall_lateral_gap_intent_pending := false
var _adaptive_wall_beat: StringName = &""
var _wall_lateral_gap_opposite_was_held := false
var _wall_lateral_gap_one_hand_request_sign := 0.0
var _wall_lateral_gap_one_hand_horizontal_release_sign := 0.0
var _wall_mantle_active := false
var _pool_surface_y: float = 0.0
var _pool_underwater_weight: float = 0.0
var _swim_recovery_time := 0.0
var _swim_exit_pose := Transform3D.IDENTITY

var _visual_rest_transform: Transform3D = Transform3D.IDENTITY
var _station_registry: ParkourStationRegistry
var _last_station_entry_physics_frame: int = -1


var expression_director: ExpressionDirector
## Quantities live on this actor; presentation and shortcut state read this owner.
var inventory: PlayerInventory = PlayerInventory.new()
var hotbar: PlayerHotbar = PlayerHotbar.new()


func _ready() -> void:
	_station_registry = ParkourStationRegistry.get_for_scene(_find_station_scene_root())
	var station_offer_resolver := ParkourStationOfferResolver.new()
	station_offer_resolver.name = "StationOfferResolver"
	station_offer_resolver.offer_consumer = Callable(self, "_consume_registered_station_offers")
	add_child(station_offer_resolver, false, Node.INTERNAL_MODE_BACK)
	expression_director = ExpressionDirector.new()
	expression_director.name = "ExpressionDirector"
	add_child(expression_director)
	_swim_controller.setup(self)
	if config == null:
		config = ParkourConfig.new()
	floor_max_angle = deg_to_rad(config.walkable_floor_angle_deg)
	floor_snap_length = 0.16
	var capsule := collision_shape.shape as CapsuleShape3D if collision_shape != null else null
	_standing_clearance.radius = capsule.radius if capsule != null else config.capsule_radius
	_standing_clearance.height = config.capsule_height
	_adaptive_duck_clearance.radius = _standing_clearance.radius
	_adaptive_duck_clearance.height = clampf(
		config.adaptive_duck_capsule_height,
		_standing_clearance.radius * 2.0,
		config.capsule_height
	)
	_adaptive_overhead_clearance.radius = _standing_clearance.radius
	_adaptive_overhead_clearance.height = maxf(
		_standing_clearance.height - _adaptive_duck_clearance.height,
		_adaptive_overhead_clearance.radius * 2.0
	)
	if visual_pivot != null:
		_visual_rest_transform = visual_pivot.transform
	if pose_mod != null:
		pose_mod.runner_body = self
	if anim_ctrl != null and juice != null:
		anim_ctrl.ground_foot_contact.connect(juice.play_ground_footstep)
	if chibi_input != null and camera_ctrl != null:
		if not chibi_input.camera_zoom_requested.is_connected(camera_ctrl.apply_wheel_zoom):
			chibi_input.camera_zoom_requested.connect(camera_ctrl.apply_wheel_zoom)
	if touch_hud != null and state_chart != null:
		touch_hud.bind_state_chart(state_chart)
	hotbar.bind_inventory(inventory)
	if touch_hud != null:
		touch_hud.bind_player_inventory(inventory, hotbar)
		touch_hud.setup_expression_picker(self)
	_ensure_motion_machine_started()


## Returns the accepted immutable mode ID for this runner. Before _ready has
## started its machine, this reports the graph's initial mode without storing
## a second mutable mode value.
func get_motion_state_id() -> ShFsmStateId:
	if _motion_machine != null:
		var accepted_state := _motion_machine.current_state()
		if accepted_state != null:
			return accepted_state
	return ParkourMotionGraph.initial_state_id()


## Requests a transition against an explicitly expected source. The result is
## direct request feedback; accepted modes are published through one adapter.
func request_motion_transition(
	expected_source: ShFsmStateId,
	target: ShFsmStateId
) -> ShFsmResult:
	return _dispatch_motion_transition(expected_source, target, [])


## Legacy string entry point kept for tests and setup. Production requests use
## typed target IDs through _request_motion_transition_to().
func transition_to(new_state: String) -> ShFsmResult:
	return _request_motion_transition_to(ParkourMotionGraph.state_id(StringName(new_state)))


func _request_motion_transition_to(
	target: ShFsmStateId,
	extra_chart_events: Array[StringName] = []
) -> ShFsmResult:
	return _dispatch_motion_transition(get_motion_state_id(), target, extra_chart_events)


func _dispatch_motion_transition(
	expected_source: ShFsmStateId,
	target: ShFsmStateId,
	extra_chart_events: Array[StringName]
) -> ShFsmResult:
	_ensure_motion_machine_started()
	if _motion_machine == null:
		return ShFsmResult.new(
			ShFsmResult.Code.INVALID_INPUT, &"invalid_motion_machine", &"",
			expected_source, ParkourMotionGraph.request_event_id(target), target
		)
	var current_id := get_motion_state_id()
	var event_id := ParkourMotionGraph.request_event_id(target)
	if _motion_request_in_progress:
		return ShFsmResult.new(
			ShFsmResult.Code.BUSY, &"busy", &"", current_id, null,
			null, &"", &"", _motion_machine.elapsed_seconds(), _motion_machine.snapshot().revision
		)
	if expected_source != null and current_id.key == expected_source.key \
			and target != null and current_id.key == target.key:
		return ShFsmResult.new(
			ShFsmResult.Code.ACCEPTED, &"same_state", &"", current_id, event_id,
			target, &"same_state", &"", _motion_machine.elapsed_seconds(),
			_motion_machine.snapshot().revision
		)
	_motion_request_in_progress = true
	var result := _motion_machine.send(
		ParkourMotionGraph.ParkourMotionRequest.new(expected_source, target)
	)
	if result.accepted:
		for chart_event: StringName in extra_chart_events:
			if state_chart != null:
				state_chart.send_event(String(chart_event))
	_motion_request_in_progress = false
	return result


func _ensure_motion_machine_started() -> void:
	if _motion_machine == null:
		var definition := ParkourMotionGraph.definition()
		if definition == null:
			return
		var hooks := ParkourMotionGraph.ParkourMotionHooks.new(_cleanup_motion_exit)
		_motion_machine = ShFsmMachine.new(definition, hooks)
		_motion_machine.transitioned.connect(_on_motion_transitioned)
	if _motion_machine.current_state() == null:
		_motion_machine.start()


func _on_motion_transitioned(change: ShFsmResult) -> void:
	# StateChart already starts in Locomotion. Its matching initial FSM entry is
	# intentionally silent to existing controller and chart observers.
	if change == null or change.source == null or change.target == null:
		return
	var previous_state := String(change.source.key)
	var new_state := String(change.target.key)
	if parkour_state_changed.has_connections():
		parkour_state_changed.emit(previous_state, new_state)
	if new_state != "Locomotion":
		land_anim_timer = 0.0
		_air_anim_timer = 0.0
		_clear_ground_pivot()
	if state_chart != null:
		state_chart.send_event("to_" + new_state.to_snake_case())


func _find_station_scene_root() -> Node:
	var cursor: Node = self
	while cursor.get_parent() != null and cursor.get_parent() != get_tree().root:
		cursor = cursor.get_parent()
	return cursor


## Returns this actor's cached, live read-only view for external systems.
func get_read_view() -> ChibiRunnerReadView:
	if _read_view == null or not is_instance_valid(_read_view):
		_read_view = ChibiRunnerReadView.new(self)
	return _read_view


func get_map_character_marker(level_root: Node3D) -> Dictionary:
	var rig_binder := get_node_or_null("ChibiRigBinder") as ChibiRigBinder
	if rig_binder == null or rig_binder.resolved_appearance_record.is_empty():
		return {}
	return {
		"id": &"local_player",
		"display_name": rig_binder.character_display_name,
		"appearance": rig_binder.resolved_appearance_record,
		"position": level_root.to_local(global_position),
	}


func accept_pickup(definition: ItemDefinition, count: int) -> int:
	var accepted_count := inventory.try_add(definition, count)
	if accepted_count <= 0 and definition != null and count > 0 and touch_hud != null:
		touch_hud.show_pickup_rejected("Pack full")
	return accepted_count


func get_capsule_center() -> Vector3:
	return global_position + Vector3(0.0, _current_half_height(), 0.0)


func report_ground_footstep(side: StringName, position: Vector3, normal: Vector3, forward: Vector3, support: Node3D, support_rid: RID) -> void:
	if not ground_footstep_planted.has_connections() or current_state != "Locomotion" \
		or not is_on_floor() or resolved_planar_speed < config.run_anim_threshold or not support_rid.is_valid():
		return
	if WaterBody3D.find_at(self, position, get_active_water()) != null:
		return
	ground_footstep_planted.emit(side, position, normal, forward, support, support_rid)


func _current_half_height() -> float:
	if collision_shape != null and collision_shape.shape is CapsuleShape3D:
		return (collision_shape.shape as CapsuleShape3D).height * 0.5
	return config.capsule_height * 0.5


func _set_capsule_slide(sliding: bool) -> void:
	if collision_shape == null or not (collision_shape.shape is CapsuleShape3D):
		return
	if sliding:
		_adaptive_ducking = false
		_set_capsule_height(config.slide_capsule_height)
		return
	if _adaptive_reset_in_progress and adaptive_grounded_movement:
		# Re-evaluate clearance at the destination on the next physics tick.
		_adaptive_ducking = false
		return
	if adaptive_grounded_movement \
		and not _adaptive_capsule_fits_at(global_position, _standing_clearance):
		# A slide can hand off beneath a roof lower than the duck capsule.
		# Keep its clearance until the grounded controller can safely expand.
		_adaptive_ducking = true
		var active_capsule := collision_shape.shape as CapsuleShape3D
		_set_capsule_height(minf(active_capsule.height, _adaptive_duck_clearance.height))
		return
	_adaptive_ducking = false
	_set_capsule_height(config.capsule_height)


func _set_capsule_height(height: float) -> void:
	if collision_shape == null or not (collision_shape.shape is CapsuleShape3D):
		return
	var cap := collision_shape.shape as CapsuleShape3D
	var target_h := clampf(height, cap.radius * 2.0, config.capsule_height)
	cap.height = target_h
	var shape_position := collision_shape.position
	shape_position.y = target_h * 0.5
	collision_shape.position = shape_position


func is_adaptive_ducking() -> bool:
	return _adaptive_ducking


func _set_world_collision(enabled: bool) -> void:
	set_collision_mask_value(1, enabled)


func traversal_segment_clear(from_feet: Vector3, to_feet: Vector3) -> bool:
	if collision_shape == null or not collision_shape.shape is CapsuleShape3D:
		return false
	var active := collision_shape.shape as CapsuleShape3D
	# Keep touching a floor or perch legal within the solver's contact tolerance.
	_traversal_capsule.radius = active.radius - TRAVERSAL_CONTACT_SLOP
	_traversal_capsule.height = active.height - TRAVERSAL_CONTACT_SLOP * 2.0
	var offset := collision_shape.global_position - global_position
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _traversal_capsule
	query.transform = Transform3D(collision_shape.global_basis, from_feet + offset)
	query.collision_mask = TRAVERSAL_SOLID_MASK
	query.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	var motion := to_feet - from_feet
	if motion.length_squared() > 0.00000001:
		if not space.intersect_shape(query, 1).is_empty():
			return false
		query.motion = motion
		var travel := space.cast_motion(query)
		if travel.size() != 2 or travel[0] < 0.999:
			return false
		query.motion = Vector3.ZERO
	query.transform = Transform3D(query.transform.basis, to_feet + offset)
	return space.intersect_shape(query, 1).is_empty()


func try_move_traversal(target_feet: Vector3) -> bool:
	if not traversal_segment_clear(global_position, target_feet):
		return false
	global_position = target_feet
	return true


func _traversal_path_clear(path: Callable) -> bool:
	var previous := global_position
	for step in range(1, TRAVERSAL_PATH_SECTIONS + 1):
		var target: Vector3 = path.call(float(step) / TRAVERSAL_PATH_SECTIONS)
		if not traversal_segment_clear(previous, target):
			return false
		previous = target
	return true


func _has_dedicated_traversal(collider: Object, shape_index: int = -1) -> bool:
	if WallClimbGeometry.owns_collider(collider):
		return true
	var body := collider as PhysicsBody3D
	if body == null or not is_instance_valid(_station_registry):
		return false
	for candidate in _station_registry.get_capabilities_for_body(body):
		var capability := candidate as ParkourStationCapability
		if is_instance_valid(capability) and capability.enabled and capability.is_available() \
			and capability.owns_support_contact(body, shape_index):
			return true
	return false


func add_flow_boost(amount: float) -> void:
	var prev := flow_level
	flow_level = clampf(flow_level + amount, 0.0, 1.0)
	if camera_ctrl != null:
		camera_ctrl.pop_fov(clampf(amount * 14.0, 0.8, 3.0))
	if juice != null and prev < 0.7 and flow_level >= 0.7:
		juice.play_sfx("FlowChime", 0.03)
		juice.spawn_flow_sparkle(get_capsule_center())


func _cleanup_motion_exit(new_state: String) -> void:
	if current_state == "PoleHop" and new_state != "PoleHop":
		_pole_hop_source = null
		_pole_hop_target = null
	if new_state != "Locomotion":
		_clear_manual_drop_recatch()
		_auto_traversal_regrab_suppressed = false
	if (_rope_swing_backflip_active or _rope_swing_backflip_landing_pending) \
		and new_state != "Locomotion":
		_clear_rope_swing_backflip()
	if new_state != "Locomotion" and pose_mod != null:
		pose_mod.clear_rope_swing_release_pose()
		pose_mod.clear_rope_swing_landing_bounce()
	if new_state != "Locomotion":
		_rope_swing_drop_air_control_locked = false
	_wall_run_entry_armed = false
	if current_state == "Locomotion" and new_state != "Locomotion":
		_jump_sequence = JumpSequence.NONE
		_ledge_drop_coast_time = 0.0
		# Keep the velocity already imparted by the gust, but do not carry its
		# Flow bookkeeping into an unrelated movement state.
		_scarf_wind_flow_attribution_velocity = Vector3.ZERO
		_scarf_wind_carry_velocity = Vector3.ZERO
	elif current_state != "Locomotion" and new_state == "Locomotion":
		_scarf_wind_carry_velocity = Vector3.ZERO
		_scarf_wind_flow_attribution_velocity = Vector3.ZERO
	if new_state == "PoolSwim":
		_clear_scarf_glide_phase()
	elif new_state != "Locomotion":
		_stow_scarf_glide()
		scarf_glide_touchdown = false
	# Cleanup previous state visuals/collision
	if current_state == "Slide":
		_wind_field_slide_latched = false
		_wind_slide_elapsed = 0.0
		_set_capsule_slide(false)
		if pose_mod != null:
			pose_mod.slide_dive_active = false
	elif current_state == "WallRun" and camera_ctrl != null:
		camera_ctrl.target_roll_deg = 0.0
	elif current_state == "RopeSwing":
		if is_instance_valid(_active_swing):
			_release_rope_swing()
		if visual_pivot != null:
			visual_pivot.transform = _visual_rest_transform
	elif current_state in ["BalanceBeam", "BalanceRope"]:
		_balance_support = null
		_rope_guide_bend = null
	elif current_state == "PolePerch":
		_active_perch = null
	if current_state == "Climbing" and is_wall_climbing():
		_clear_wall_climb(_wall_mantle_active)
	if current_state == "MantleUp":
		_mantle_anchors = null
		if _wall_mantle_active:
			_wall_mantle_active = false
			if camera_ctrl != null:
				camera_ctrl.set_climbing_camera(false)
	if current_state == "LedgeTransfer" and new_state != "LedgeTransfer":
		_ledge_transfer.reset()
		_ledge_transfer_opposite_was_held = false
	if current_state in ["LedgeHang", "LedgeShimmy", "LedgeCorner"] and new_state != "LedgeHang":
		_ledge_one_hand_horizontal_release_sign = 0.0
		_ledge_catch_settle_time = 0.0
		_ledge_catch_snapshot_time = 0.0
		_ledge_catch_snapshot = null
	if new_state == "LedgeTransfer":
		_ledge_transfer_opposite_was_held = false
		_ledge_catch_settle_time = 0.0

	if _swim_recovery_time > 0.0 and new_state != "Locomotion":
		_swim_recovery_time = 0.0
		visual_pivot.transform = _visual_rest_transform


func reset_for_respawn(spawn_position: Vector3) -> void:
	_clear_rope_swing_backflip()
	_adaptive_ledge_entry_duration = 0.0
	if expression_director != null:
		expression_director.clear_requests()
	wind_reset_serial += 1
	wind_velocity = Vector3.ZERO
	wind_brace_weight = 0.0
	wind_recoil_weight = 0.0
	scarf_wind_load = 0.0
	scarf_wind_velocity = Vector3.ZERO
	_scarf_wind_carry_velocity = Vector3.ZERO
	_scarf_wind_flow_attribution_velocity = Vector3.ZERO
	_wind_field_inside = false
	_wind_field_slide_latched = false
	_wind_slide_elapsed = 0.0
	_swim_controller.reset_for_respawn()
	_swim_recovery_time = 0.0
	if pose_mod != null:
		pose_mod.reset_wade_pose()
		pose_mod.reset_swim_pose()
		pose_mod.clear_rope_swing_release_pose()
		pose_mod.clear_rope_swing_landing_bounce()
	_rope_swing_drop_air_control_locked = false
	if is_instance_valid(_active_line):
		_active_line.notify_rider_release()
	if is_instance_valid(_active_swing):
		_active_swing.set_swing_ridden(false)
	_active_line = null
	_active_swing = null
	_pole_hop_source = null
	_pole_hop_target = null
	_active_perch = null
	_active_water_body = null
	_adaptive_reset_in_progress = true
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	_set_world_collision(true)
	_set_capsule_slide(false)
	_adaptive_ducking = false
	velocity = Vector3.ZERO
	resolved_planar_speed = 0.0
	_clear_ground_pivot()
	flow_level = 0.0
	external_walk_speed_cap = 99.0
	_pool_surface_y = 0.0
	_pool_underwater_weight = 0.0
	air_time = 0.0
	peak_fall_speed = 0.0
	was_falling = false
	suppress_auto_roll = false
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	_jump_sequence = JumpSequence.NONE
	scarf_glide_phase = &"stowed"
	scarf_glide_progress = 0.0
	scarf_glide_stow_open = 0.0
	scarf_glide_bank = 0.0
	scarf_glide_touchdown = false
	_scarf_glide_used_this_airtime = false
	_scarf_glide_cancel_action_frame = -1
	roll_buffer_timer = 0.0
	_air_anim_timer = 0.0
	land_anim_timer = 0.0
	bounce_anim_timer = 0.0
	super_bounce_grace_timer = 0.0
	super_bounce_active = false
	ledge_grab_cooldown = 0.0
	ledge_shimmy_cooldown = 0.0
	_ledge_travel_velocity = Vector3.ZERO
	ledge_support = null
	ledge_capsule_pad = 0.0
	_ledge_local_frame_valid = false
	_ledge_one_hand_horizontal_release_sign = 0.0
	_ledge_transfer_opposite_was_held = false
	_ledge_catch_settle_time = 0.0
	_shimmy_direction_sign = 0.0
	_shimmy_returning = false
	_ledge_transfer.reset()
	_ledge_catch_snapshot = null
	_ledge_catch_snapshot_time = 0.0
	_auto_traversal_regrab_suppressed = false
	shimmy_path_samples.clear()
	shimmy_path_is_curved = false
	shimmy_step_duration = 0.0
	_ledge_drop_coast_time = 0.0
	_clear_manual_drop_recatch()
	_wall_climb_cooldown = 0.0
	_wall_climb_probe_timer = 0.0
	_air_wall_approach = Vector3.ZERO
	_wall_lateral_gap_opposite_was_held = false
	_wall_lateral_gap_one_hand_request_sign = 0.0
	_wall_lateral_gap_one_hand_horizontal_release_sign = 0.0
	wall_run_cooldown = 0.0
	_wall_run_entry_armed = false
	corner_turn_cooldown = 0.0
	trampoline_cooldown = 0.0
	pole_cooldown = 0.0
	beam_cooldown = 0.0
	line_cooldown = 0.0
	swing_cooldown = 0.0
	current_anim_label = "Idle"
	if pose_mod != null:
		pose_mod.clear_wall_climb_pose(true)
		pose_mod.set_ledge_gaze(0.0)
		pose_mod.slide_dive_active = false
		pose_mod.reset_ground_contacts()
		_sync_pose_modifier(0.0)
	if camera_ctrl != null:
		camera_ctrl.set_ledge_look_down(false)
	if juice != null:
		juice.trigger_squash(1.0, 1.0)
		juice.clear_wind_trail()
	if visual_pivot != null:
		visual_pivot.transform = _visual_rest_transform
	if anim_ctrl != null:
		anim_ctrl.reset_for_respawn()
	global_position = spawn_position
	_adaptive_reset_in_progress = false
	_adaptive_reset_check_pending = true
	reset_physics_interpolation()
	if touch_hud != null:
		touch_hud.set_pickup_available(false)
	ground_footsteps_reset.emit()


func _physics_process(delta: float) -> void:
	if _motion_machine != null:
		_motion_machine.advance(delta)
	_consume_registered_station_offers()
	if chibi_input != null:
		chibi_input.poll(delta)
	if camera_ctrl != null and chibi_input != null:
		camera_ctrl.apply_look(chibi_input.look_delta)
	_swim_controller.prepare_physics()
	_sample_wind_field()

	_tick_cooldowns(delta)
	_handle_global_actions()
	_advance_scarf_glide(delta)
	if _adaptive_ducking and current_state != "Locomotion" and current_state != "Slide":
		_update_adaptive_duck_state(Vector3.ZERO, Vector3.ZERO, 0.0, is_on_floor())

	match current_state:
		"Locomotion":
			_update_locomotion(delta)
		"SpeedVault":
			_update_speed_vault(delta)
		"LedgeHang":
			_update_ledge_hang(delta)
		"LedgeShimmy":
			_update_ledge_shimmy(delta)
		"LedgeCorner":
			_update_ledge_corner(delta)
		"LedgeTransfer":
			_update_ledge_transfer(delta)
		"MantleUp":
			_update_mantle(delta)
		"WallRun":
			_update_wall_run(delta)
		"Slide":
			_update_slide(delta)
		"LandRoll":
			_update_land_roll(delta)
		"PolePerch":
			_update_pole_perch(delta)
		"PoleHop":
			_update_pole_hop(delta)
		"BalanceBeam":
			_update_balance_beam(delta)
		"BalanceRope":
			_update_balance_rope(delta)
		"RopeLine":
			_update_rope_line(delta)
		"ZipLine":
			_update_zip_line(delta)
		"RopeSwing":
			_update_rope_swing(delta)
		"PoolSwim":
			_swim_controller.swim_physics(delta)
		"Climbing":
			if is_wall_climbing():
				_update_wall_climb(delta)
	_update_rope_swing_backflip(delta)

	var attribution_decel := 0.0
	if not _is_scarf_wind_glide_active():
		attribution_decel = maxf(config.air_decel, 0.0)
		if is_on_floor():
			attribution_decel = maxf(config.ground_decel, 0.0)
	elif not _wind_field_inside:
		# Outside the field the carry becomes normal glide momentum. Let the usual
		# steering/coast rates dissolve its Flow attribution instead of braking it.
		var opening := _scarf_glide_open_amount()
		attribution_decel = config.scarf_glide_coast_decel * maxf(opening, 0.10)
		if chibi_input != null and chibi_input.move_vec.length_squared() > 0.0001:
			attribution_decel = config.scarf_glide_steer_accel * opening
	if attribution_decel > 0.0:
		_scarf_wind_carry_velocity = _scarf_wind_carry_velocity.move_toward(
			Vector3.ZERO, attribution_decel * delta
		)
		_scarf_wind_flow_attribution_velocity = _scarf_wind_flow_attribution_velocity.move_toward(
			Vector3.ZERO, attribution_decel * delta
		)

	_swim_controller.finish_physics(delta)
	_update_swim_recovery(delta)
	_sample_wind_field()
	_update_ledge_gaze()
	_sync_pose_modifier(delta)

	var planar_speed := resolved_planar_speed if current_state == "Locomotion" else Vector2(velocity.x, velocity.z).length()
	if camera_ctrl != null:
		camera_ctrl.update_camera(delta, flow_level, velocity.y, _pool_surface_y, _pool_underwater_weight)
	if juice != null:
		juice.update_juice(delta, current_state, current_anim_label, flow_level, planar_speed, super_bounce_active, bounce_anim_timer)
	if touch_hud != null:
		touch_hud.update_hud(
			current_state, flow_level, planar_speed, is_wall_climbing(), can_deploy_scarf(),
			scarf_glide_phase in [&"deploy", &"glide"]
		)
		var nearest_pickup := _nearest_pickup()
		touch_hud.set_pickup_available(
			nearest_pickup != null,
			nearest_pickup.item_definition.icon if nearest_pickup != null and nearest_pickup.item_definition != null else null,
			nearest_pickup.item_definition.display_name if nearest_pickup != null and nearest_pickup.item_definition != null else ""
		)


func _update_ledge_gaze() -> void:
	var hanging := current_state in ["LedgeHang", "LedgeShimmy", "LedgeCorner"]
	if current_state == "Climbing":
		hanging = is_wall_climbing() and _wall_climb.phase == WallClimbMotion.Phase.HOLD
	var move_y := chibi_input.move_vec.y if chibi_input != null else 0.0
	var look_down := hanging and move_y > 0.65
	var gaze_direction := 0.0
	if hanging:
		if move_y > 0.65:
			gaze_direction = -1.0
		elif move_y < -UPWARD_CLIMB_INPUT_THRESHOLD:
			gaze_direction = 1.0
	if camera_ctrl != null:
		camera_ctrl.set_ledge_look_down(look_down)
	if pose_mod != null:
		pose_mod.set_ledge_gaze(gaze_direction)


func _tick_cooldowns(delta: float) -> void:
	ledge_grab_cooldown = maxf(0.0, ledge_grab_cooldown - delta)
	_ledge_drop_coast_time = maxf(0.0, _ledge_drop_coast_time - delta)
	_wall_climb_cooldown = maxf(0.0, _wall_climb_cooldown - delta)
	_wall_climb_probe_timer = maxf(0.0, _wall_climb_probe_timer - delta)
	_wall_jump_buffer = maxf(0.0, _wall_jump_buffer - delta)
	wall_run_cooldown = maxf(0.0, wall_run_cooldown - delta)
	corner_turn_cooldown = maxf(0.0, corner_turn_cooldown - delta)
	ledge_shimmy_cooldown = maxf(0.0, ledge_shimmy_cooldown - delta)
	_ledge_catch_settle_time = maxf(0.0, _ledge_catch_settle_time - delta)
	_ledge_transfer.tick_direction_buffer(delta)
	_ledge_catch_snapshot_time = maxf(0.0, _ledge_catch_snapshot_time - delta)
	if _ledge_catch_snapshot != null and _ledge_catch_snapshot_time <= 0.0 \
			and _ledge_catch_snapshot.catch_hand_count != 1:
		_ledge_catch_snapshot = null
	_air_anim_timer = maxf(0.0, _air_anim_timer - delta)
	roll_buffer_timer = maxf(0.0, roll_buffer_timer - delta)
	trampoline_cooldown = maxf(0.0, trampoline_cooldown - delta)
	bounce_anim_timer = maxf(0.0, bounce_anim_timer - delta)
	pole_cooldown = maxf(0.0, pole_cooldown - delta)
	beam_cooldown = maxf(0.0, beam_cooldown - delta)
	line_cooldown = maxf(0.0, line_cooldown - delta)
	swing_cooldown = maxf(0.0, swing_cooldown - delta)
	if _rope_swing_backflip_landing_pending:
		_rope_swing_backflip_landing_time_left = maxf(0.0, _rope_swing_backflip_landing_time_left - delta)
		if _rope_swing_backflip_landing_time_left <= 0.0:
			_rope_swing_backflip_landing_pending = false
	super_bounce_grace_timer = maxf(0.0, super_bounce_grace_timer - delta)
	land_anim_timer = maxf(0.0, land_anim_timer - delta)


func _sample_wind_field() -> void:
	var sample_position := get_capsule_center()
	var field := wind_field if is_instance_valid(wind_field) else null
	var inside := field != null and field.contains_point(sample_position)
	_wind_field_inside = inside
	if inside:
		wind_velocity = field.flow_velocity_at(sample_position)
		wind_velocity.y = 0.0
		if current_state == "Slide" and not _wind_field_slide_latched:
			_wind_field_slide_latched = true
			_wind_slide_elapsed = 0.0
	else:
		wind_velocity = Vector3.ZERO
		if _wind_field_slide_latched:
			_wind_field_slide_latched = false
			_wind_slide_elapsed = 0.0
			if current_state == "Slide":
				_try_end_slide()
	_update_scarf_wind_readouts()
	_update_wind_pose_weights()


func _is_scarf_wind_glide_active() -> bool:
	return current_state == "Locomotion" and not is_on_floor() \
		and scarf_glide_phase in [&"deploy", &"glide"]


func _update_scarf_wind_readouts() -> void:
	scarf_wind_load = 0.0
	scarf_wind_velocity = Vector3.ZERO
	if not _is_scarf_wind_glide_active():
		return
	var opening := _scarf_glide_open_amount()
	if opening <= 0.0:
		return
	scarf_wind_load = _wind_gust_weight() * opening
	scarf_wind_velocity = wind_velocity * opening


func _wind_flow_direction() -> Vector3:
	if not is_instance_valid(wind_field):
		return Vector3.ZERO
	var direction := wind_field.get_flow_direction()
	direction.y = 0.0
	return direction.normalized() if direction.length_squared() > 1e-5 else Vector3.ZERO


func _wind_gust_weight() -> float:
	if not _wind_field_inside or not is_instance_valid(wind_field):
		return 0.0
	# Lull flow remains gameplay-relevant: it braces and slows an upwind walk,
	# while the peak still brings a full push to the specified 0.8 m/s backstep.
	return clampf(wind_velocity.length() / maxf(wind_field.get_reference_speed(), 0.001), 0.0, 1.0)


func _run_speed_limit(sprinting: bool) -> float:
	var flow_speed := lerpf(config.base_run_speed, config.max_flow_speed, flow_level)
	if sprinting:
		flow_speed = config.max_flow_speed
	if _adaptive_ducking:
		flow_speed = minf(flow_speed, config.base_run_speed)
	return minf(flow_speed, external_walk_speed_cap)


func _adaptive_duck_speed_cap() -> float:
	return maxf(0.0, minf(config.base_run_speed, external_walk_speed_cap))


func _update_wind_pose_weights() -> void:
	wind_brace_weight = 0.0
	wind_recoil_weight = 0.0
	if not _wind_field_inside or current_state != "Locomotion" or not is_on_floor() \
		or chibi_input == null:
		return
	var gust_weight := _wind_gust_weight()
	if gust_weight <= 0.001:
		return
	var flow_direction := _wind_flow_direction()
	if flow_direction.is_zero_approx():
		return
	var move_in := chibi_input.move_vec
	var camera_forward := camera_ctrl.get_forward_xz() if camera_ctrl != null else -global_transform.basis.z
	var camera_right := camera_ctrl.get_right_xz() if camera_ctrl != null else global_transform.basis.x
	var wish := camera_right * move_in.x - camera_forward * move_in.y
	var input_strength := minf(wish.length(), 1.0)
	if input_strength <= 0.01:
		return
	var move_direction := wish.normalized()
	var headwind_alignment := clampf(-move_direction.dot(flow_direction), 0.0, 1.0)
	if headwind_alignment <= 0.001:
		return
	wind_brace_weight = gust_weight * headwind_alignment * input_strength
	var sprinting := chibi_input.sprint_held and chibi_input.move_vec.length_squared() > 1e-4
	var requested_speed := _run_speed_limit(sprinting) * input_strength
	var actual_planar := Vector3(get_real_velocity().x, 0.0, get_real_velocity().z)
	var actual_progress := actual_planar.dot(move_direction)
	var progress_loss := clampf(
		(requested_speed - actual_progress) / maxf(requested_speed + WIND_MAX_BACKSTEP_SPEED, 0.01),
		0.0,
		1.0
	)
	wind_recoil_weight = wind_brace_weight * progress_loss


func _wind_tailwind_bonus(max_speed: float, heading_alignment: float, input_strength: float) -> float:
	return max_speed * WIND_TAILWIND_BONUS_RATIO * _wind_gust_weight() \
		* clampf(heading_alignment, 0.0, 1.0) * clampf(input_strength, 0.0, 1.0)


func _wind_adjusted_flow_speed(
	actual_planar_speed: float, actual_velocity: Vector3, wish: Vector3, sprinting: bool = false
) -> float:
	var player_velocity := actual_velocity - _scarf_wind_flow_attribution_velocity
	var player_planar_speed := Vector2(player_velocity.x, player_velocity.z).length()
	if not _wind_field_inside or not is_on_floor():
		return player_planar_speed
	var gust_weight := _wind_gust_weight()
	if gust_weight <= 0.001:
		return player_planar_speed
	var flow_direction := _wind_flow_direction()
	if flow_direction.is_zero_approx():
		return player_planar_speed
	var planar_velocity := Vector3(player_velocity.x, 0.0, player_velocity.z)
	var input_strength := minf(wish.length(), 1.0)
	var assistance_speed := 0.0
	if input_strength <= 0.01:
		assistance_speed = minf(
			WIND_IDLE_CARRY_SPEED * gust_weight,
			maxf(planar_velocity.dot(flow_direction), 0.0)
		)
	else:
		var alignment := wish.normalized().dot(flow_direction)
		var max_speed := _run_speed_limit(sprinting)
		if alignment > 0.0:
			assistance_speed = _wind_tailwind_bonus(max_speed, alignment, input_strength)
			if sprinting:
				var bonus_room := maxf(external_walk_speed_cap - max_speed * input_strength, 0.0)
				assistance_speed = minf(assistance_speed, bonus_room)
		elif alignment < 0.0:
			var headwind_push := (max_speed + WIND_MAX_BACKSTEP_SPEED) * gust_weight \
				* -alignment * input_strength
			assistance_speed = minf(maxf(planar_velocity.dot(flow_direction), 0.0), headwind_push)
	return maxf(0.0, player_planar_speed - assistance_speed)


func _handle_global_actions() -> void:
	if chibi_input == null:
		return
	var hanging_drop_chord := chibi_input.jump_just_pressed and _can_drop_with_down_jump()
	var manual_recatch_press := _manual_drop_recatch_active \
		and current_state == "Locomotion" and chibi_input.jump_just_pressed and not is_on_floor()
	if chibi_input.pickup_just_pressed:
		var pickup := _nearest_pickup()
		if pickup != null:
			pickup.take(self, get_capsule_center())
	if chibi_input.jump_just_pressed:
		if hanging_drop_chord:
			_begin_manual_drop_recatch()
			request_slide_or_roll()
		elif manual_recatch_press:
			_manual_drop_recatch_requested = true
		else:
			request_jump()
	if chibi_input.slide_just_pressed and not hanging_drop_chord:
		request_slide_or_roll()
	if chibi_input.slide_just_released and current_state == "Slide" and not _wind_field_slide_latched:
		_try_end_slide()


func _can_drop_with_down_jump() -> bool:
	if chibi_input == null or chibi_input.move_vec.y <= 0.65:
		return false
	match current_state:
		"LedgeHang", "LedgeShimmy", "LedgeCorner":
			return true
		"Climbing":
			return is_wall_climbing() and _wall_climb.phase in [
				WallClimbMotion.Phase.ATTACH,
				WallClimbMotion.Phase.HOLD,
				WallClimbMotion.Phase.REACH,
				WallClimbMotion.Phase.CORNER,
			]
	return false


func _begin_manual_drop_recatch() -> void:
	_manual_drop_recatch_active = true
	_manual_drop_recatch_requested = false
	_manual_drop_source_height = global_position.y
	var outward := Vector3.ZERO
	match current_state:
		"LedgeHang", "LedgeShimmy":
			_manual_drop_source_height = ledge_edge_point.y
			outward = ledge_wall_normal
		"LedgeCorner":
			_manual_drop_source_height = ledge_edge_point.y
			outward = global_basis.z
		"Climbing":
			if is_wall_climbing():
				_manual_drop_source_height = _wall_climb.get_drop_source_hand_height()
				outward = _wall_climb.frame.z
	_manual_drop_approach = -outward.normalized() if not outward.is_zero_approx() else -global_basis.z.normalized()


func _clear_manual_drop_recatch() -> void:
	_manual_drop_recatch_active = false
	_manual_drop_recatch_requested = false
	_manual_drop_source_height = -INF
	_manual_drop_approach = Vector3.ZERO


func _manual_drop_max_target_height() -> float:
	return _manual_drop_source_height - LEDGE_DROP_REGRAB_MIN_DROP


func _try_manual_drop_recatch() -> bool:
	var approach := _manual_drop_approach
	if approach.length_squared() <= 0.25:
		approach = _air_wall_approach if not _air_wall_approach.is_zero_approx() else -global_basis.z
	if velocity.y < 2.6 and _try_mount_wall(approach, false, false, true):
		return true
	if velocity.y < 2.4 and try_grab_ledge(true):
		return true
	return false


func _nearest_pickup() -> PickupItem:
	var origin := get_capsule_center()
	var nearest: PickupItem = null
	var nearest_distance := INF
	for node in get_tree().get_nodes_in_group(PickupItem.GROUP):
		var item := node as PickupItem
		if item == null:
			continue
		var distance := origin.distance_squared_to(item.global_position)
		if distance < nearest_distance and item.is_reachable(self, origin):
			nearest_distance = distance
			nearest = item
	return nearest


func request_jump() -> void:
	# Super-bounce grace window right after trampoline hit
	if super_bounce_grace_timer > 0.0 and not super_bounce_active:
		super_bounce_active = true
		super_bounce_grace_timer = 0.0
		velocity.y = last_trampoline_velocity * last_trampoline_super_mult
		bounce_anim_timer = 0.75
		add_flow_boost(0.18)
		if juice:
			juice.trigger_squash(0.84, 1.24)
			juice.play_sfx("Whee")
			juice.spawn_super_bounce_wind(global_position)
		return
	if _consume_scarf_glide_cancel_action():
		return

	match current_state:
		"Locomotion":
			if is_on_floor() or coyote_timer > 0.0:
				_execute_ground_jump()
			elif _jump_sequence == JumpSequence.FIRST_JUMP:
				_execute_midair_jump()
			elif can_deploy_scarf():
				_start_scarf_deploy()
			else:
				jump_buffer_timer = config.jump_buffer_duration
		"Slide":
			if _has_headroom():
				_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
				_execute_ground_jump()
		"WallRun":
			_start_wall_kick()
		"LedgeHang", "LedgeShimmy":
			_request_ledge_traversal_jump()
		"LedgeTransfer":
			if _ledge_transfer.launch_input_matches(chibi_input.move_vec):
				_ledge_transfer.request_two_hand_catch()
		"PolePerch":
			_jump_or_hop_off_pole()
		"BalanceBeam", "BalanceRope":
			_jump_off_beam()
		"RopeLine":
			_jump_off_rope_line()
		"ZipLine":
			_jump_off_zip_line()
		"RopeSwing":
			_jump_off_rope_swing()
		"Climbing":
			if is_wall_climbing():
				if _wall_climb.get_lateral_gap_catch_hand_count() == 2:
					return
				var move := chibi_input.move_vec if chibi_input != null else Vector2.ZERO
				var upward_request := _has_upward_climb_input(move)
				# A HOLD processes Up + Jump through the regular mantle/reach planner.
				if _wall_climb.is_lateral_gap_flight() \
						or (not upward_request and _wall_climb.has_pending_lateral_gap()) \
						or (upward_request and _wall_climb.phase != WallClimbMotion.Phase.HOLD):
					_request_wall_climb_jump()


func _has_upward_climb_input(move: Vector2) -> bool:
	return move.y < -UPWARD_CLIMB_INPUT_THRESHOLD


func request_slide_or_roll() -> void:
	if _consume_scarf_glide_cancel_action():
		return
	match current_state:
		"Locomotion":
			if is_on_floor():
				var planar := Vector2(velocity.x, velocity.z).length()
				if planar >= config.slide_min_speed:
					_start_slide()
			else:
				roll_buffer_timer = config.roll_buffer_window
		"LedgeHang", "LedgeShimmy", "LedgeCorner":
			var outward := global_basis.z.normalized() if current_state == "LedgeCorner" else ledge_wall_normal
			var carry := _ledge_travel_velocity.slide(outward)
			_ledge_drop_coast_axis = carry.normalized()
			_ledge_drop_coast_time = LEDGE_DROP_COAST_DURATION if not carry.is_zero_approx() else 0.0
			_drop_ledge_traversal(carry + outward * 1.4 + Vector3.DOWN * 1.2)
			_play_adaptive_air_beat(&"release", "FallLoop", 0.23, 0.35)
		"RopeLine", "ZipLine":
			_drop_from_parkour_line()
		"Climbing":
			if is_wall_climbing():
				_drop_from_wall(_wall_climb.frame.z * 1.05 + Vector3.DOWN * 0.5)
				_play_adaptive_air_beat(&"climb_exit", "FallLoop", 0.23, 0.70)


func _execute_ground_jump() -> void:
	_air_wall_approach = -global_basis.z
	_wall_run_entry_armed = Vector2(velocity.x, velocity.z).length() >= config.wall_run_entry_min_speed
	jump_buffer_timer = 0.0
	coyote_timer = 0.0
	_rope_swing_drop_air_control_locked = false
	if pose_mod != null:
		pose_mod.clear_rope_swing_landing_bounce()
	_jump_sequence = JumpSequence.FIRST_JUMP
	if anim_ctrl != null:
		anim_ctrl.end_running_landing()
	velocity.y = config.jump_velocity
	_clear_ground_pivot()
	add_flow_boost(0.05)
	if juice:
		juice.trigger_squash(0.91, 1.13)
		juice.play_sfx("Jump")
		juice.spawn_dust(global_position)
	var rise_duration := clampf(config.jump_velocity / maxf(config.gravity, 0.001), 0.12, 0.45)
	_start_air_animation("JumpStart", rise_duration, 0.62)


func _execute_midair_jump() -> void:
	_jump_sequence = JumpSequence.SECOND_JUMP
	jump_buffer_timer = 0.0
	if _rope_swing_backflip_landing_pending:
		_rope_swing_backflip_landing_pending = false
		_rope_swing_backflip_landing_time_left = 0.0
	velocity.y = config.jump_velocity
	if juice:
		juice.trigger_squash(0.91, 1.13)
		juice.play_sfx("Jump")
		juice.spawn_dust(global_position, 0.55)
	var rise_duration := clampf(config.jump_velocity / maxf(config.gravity, 0.001), 0.12, 0.45)
	_start_air_animation("JumpStart", rise_duration, 0.62)


## Read-only eligibility check shared by Jump input and the touch HUD.
func can_deploy_scarf() -> bool:
	if not is_inside_tree() or config == null or current_state != "Locomotion":
		return false
	if is_on_floor() or coyote_timer > 0.0 or _jump_sequence == JumpSequence.FIRST_JUMP or _scarf_glide_used_this_airtime:
		return false
	if scarf_glide_phase != &"stowed":
		return false
	if velocity.y >= 0.0 and _jump_sequence != JumpSequence.SECOND_JUMP:
		return false
	if _swim_recovery_time > 0.0:
		return false
	if pose_mod != null and is_instance_valid(pose_mod.dive_gear) and pose_mod.dive_gear.gesture_weight > 0.001:
		return false
	var space := get_world_3d().direct_space_state
	# After the double jump, a quick third tap can deploy during the second rise.
	# Always check directly below Chibi so a nearby deck also blocks an ascent.
	var floor_clearance := PhysicsRayQueryParameters3D.create(
		global_position + Vector3.UP * 0.04,
		global_position - Vector3.UP * config.scarf_glide_floor_buffer,
		WORLD_MASK,
		[get_rid()]
	)
	if not space.intersect_ray(floor_clearance).is_empty():
		return false
	var capsule_height := _current_half_height() * 2.0
	# Allow the cloth to pass over both hands and inflate above the capsule.
	var clearance_size := Vector3(1.9, maxf(config.scarf_glide_headroom, 0.01), 1.30)
	if _scarf_glide_clearance.size != clearance_size:
		_scarf_glide_clearance.size = clearance_size
	var overhead_clearance := PhysicsShapeQueryParameters3D.new()
	overhead_clearance.shape = _scarf_glide_clearance
	overhead_clearance.transform = Transform3D(
		global_basis.orthonormalized(), global_position + Vector3.UP * (capsule_height + clearance_size.y * 0.5)
	)
	overhead_clearance.collision_mask = WORLD_MASK
	overhead_clearance.exclude = [get_rid()]
	return space.intersect_shape(overhead_clearance, 1).is_empty()


func _start_scarf_deploy() -> void:
	_jump_sequence = JumpSequence.NONE
	_wall_run_entry_armed = false
	_scarf_glide_used_this_airtime = true
	scarf_glide_phase = &"deploy"
	scarf_glide_progress = 0.0
	scarf_glide_stow_open = 0.0


func _consume_scarf_glide_cancel_action() -> bool:
	var physics_frame := Engine.get_physics_frames()
	if _scarf_glide_cancel_action_frame == physics_frame:
		return true
	if current_state != "Locomotion" or is_on_floor():
		return false
	if scarf_glide_phase not in [&"deploy", &"glide"]:
		return false

	if scarf_glide_phase == &"deploy":
		scarf_glide_stow_open = clampf(scarf_glide_progress, 0.0, 1.0)
	else:
		scarf_glide_stow_open = 1.0
	scarf_glide_phase = &"cancel"
	scarf_glide_progress = 0.0
	_scarf_glide_cancel_action_frame = physics_frame
	return true


func _consume_registered_station_offers() -> bool:
	if not is_instance_valid(_station_registry):
		return false
	var offers := _station_registry.take_offers_for_actor(self, Engine.get_physics_frames())
	if offers.is_empty():
		return false
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _stow_scarf_glide() -> void:
	if scarf_glide_phase == &"deploy":
		scarf_glide_stow_open = clampf(scarf_glide_progress, 0.0, 1.0)
	elif scarf_glide_phase == &"glide":
		scarf_glide_stow_open = 1.0
	else:
		return
	scarf_glide_phase = &"stow"
	scarf_glide_progress = 0.0


func _clear_scarf_glide_phase(preserve_stow_open: bool = false, reset_used: bool = false) -> void:
	if preserve_stow_open and scarf_glide_phase == &"deploy":
		scarf_glide_stow_open = clampf(scarf_glide_progress, 0.0, 1.0)
	elif preserve_stow_open and scarf_glide_phase == &"glide":
		scarf_glide_stow_open = 1.0
	elif preserve_stow_open and scarf_glide_phase == &"cancel":
		scarf_glide_stow_open = 0.0
	elif not preserve_stow_open:
		scarf_glide_stow_open = 0.0
	scarf_glide_phase = &"stowed"
	scarf_glide_progress = 0.0
	scarf_glide_bank = 0.0
	scarf_glide_touchdown = false
	if reset_used:
		_scarf_glide_used_this_airtime = false


func _advance_scarf_glide(delta: float) -> void:
	if current_state != "Locomotion" and scarf_glide_phase in [&"deploy", &"glide"]:
		_stow_scarf_glide()
	match scarf_glide_phase:
		&"deploy":
			scarf_glide_progress = minf(
				scarf_glide_progress + delta / maxf(config.scarf_glide_deploy_duration, 0.001), 1.0
			)
			if scarf_glide_progress >= 1.0:
				scarf_glide_phase = &"glide"
				scarf_glide_progress = 1.0
		&"glide":
			scarf_glide_progress = 1.0
		&"stow":
			scarf_glide_progress = minf(
				scarf_glide_progress + delta / maxf(config.scarf_glide_stow_duration, 0.001), 1.0
			)
			if scarf_glide_progress >= 1.0:
				scarf_glide_phase = &"stowed"
				scarf_glide_progress = 0.0
				scarf_glide_touchdown = false
		&"cancel":
			scarf_glide_progress = minf(
				scarf_glide_progress + delta / maxf(config.scarf_glide_cancel_duration, 0.001), 1.0
			)
			if scarf_glide_progress >= 1.0:
				scarf_glide_phase = &"stowed"
				scarf_glide_progress = 0.0
				scarf_glide_stow_open = 0.0
	if current_state != "Locomotion" or scarf_glide_phase in [&"stowed", &"stow", &"cancel"]:
		_update_scarf_bank(0.0, delta, 0.0)


func _scarf_glide_open_amount() -> float:
	if scarf_glide_phase == &"glide":
		return 1.0
	if scarf_glide_phase == &"deploy":
		return clampf(scarf_glide_progress, 0.0, 1.0)
	return 0.0


func _update_scarf_bank(lateral_input: float, delta: float, glide_open: float) -> void:
	var target := clampf(lateral_input, -1.0, 1.0) * clampf(glide_open, 0.0, 1.0)
	var response := maxf(config.scarf_glide_bank_response, 0.0)
	scarf_glide_bank = clampf(
		lerpf(scarf_glide_bank, target, 1.0 - exp(-response * delta)), -1.0, 1.0
	)


# ---------------------------------------------------------------------------
# LOCOMOTION
# ---------------------------------------------------------------------------
func _update_locomotion(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_rope_swing_drop_air_control_locked = false
	var move_in := chibi_input.move_vec if chibi_input else Vector2.ZERO
	if _manual_drop_recatch_active and move_in.y > 0.0:
		move_in.y = 0.0
	if _rope_swing_drop_air_control_locked and not on_floor:
		move_in = Vector2.ZERO
	var cam_fwd := camera_ctrl.get_forward_xz() if camera_ctrl else -global_transform.basis.z
	var cam_right := camera_ctrl.get_right_xz() if camera_ctrl else global_transform.basis.x
	var wish := cam_right * move_in.x - cam_fwd * move_in.y
	var has_move_input := wish.length_squared() > 1e-4
	var sprinting := on_floor and chibi_input != null and chibi_input.sprint_held and has_move_input

	var max_speed := _run_speed_limit(sprinting)
	var prior_horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if adaptive_grounded_movement or _adaptive_ducking:
		_update_adaptive_duck_state(wish, prior_horizontal, max_speed, on_floor)
		if _adaptive_ducking:
			max_speed = minf(max_speed, config.base_run_speed)
	var horiz := prior_horizontal
	var scarf_glide_control_velocity := Vector3.ZERO
	var scarf_wind_carry_requested := Vector3.ZERO
	var scarf_wind_carry_direction := Vector3.ZERO
	var glide_open := _scarf_glide_open_amount()
	if on_floor:
		_scarf_wind_carry_velocity = Vector3.ZERO
		var snap_sprint_speed := sprinting and _can_snap_sprint_speed(horiz, wish)
		if _wind_field_inside and _wind_gust_weight() > 0.001:
			horiz = _steer_ground_with_wind(horiz, wish, max_speed, delta, snap_sprint_speed)
		else:
			horiz = _steer_ground(horiz, wish, max_speed, delta, snap_sprint_speed)
		if sprinting:
			# Keep the environment cap hard while allowing the authored tailwind bonus.
			horiz = horiz.limit_length(external_walk_speed_cap)
		if glide_open > 0.0:
			_update_scarf_bank(0.0, delta, 0.0)
	else:
		if glide_open > 0.0:
			var inside_wind_field := _wind_field_inside
			if inside_wind_field:
				# Separate the previous wind contribution before the normal
				# camera-relative control step, preserving full steer authority.
				horiz -= _scarf_wind_carry_velocity
			var terminal_speed := maxf(config.scarf_glide_terminal_speed, 0.01)
			var fall_ratio := clampf(maxf(-velocity.y, 0.0) / terminal_speed, 0.0, config.scarf_glide_max_drag_ratio)
			var aerodynamic_open := smoothstep(0.0, 1.0, glide_open)
			velocity.y -= config.gravity * delta
			velocity.y += config.gravity * fall_ratio * aerodynamic_open * delta
			if has_move_input:
				var input_strength := minf(wish.length(), 1.0)
				var target_v := wish.normalized() * config.scarf_glide_steer_speed * input_strength
				horiz = horiz.move_toward(target_v, config.scarf_glide_steer_accel * glide_open * delta)
			else:
				horiz = horiz.move_toward(Vector3.ZERO, config.scarf_glide_coast_decel * maxf(glide_open, 0.10) * delta)
			_update_scarf_bank(move_in.x, delta, glide_open)

			if inside_wind_field:
				var wind_target := _wind_flow_direction() * WIND_SCARF_GLIDE_MAX_CARRY_SPEED \
					* _wind_gust_weight() * glide_open
				var carry_accel := WIND_SCARF_GLIDE_CARRY_ACCEL
				if wind_target.length_squared() < _scarf_wind_carry_velocity.length_squared():
					carry_accel = WIND_SCARF_GLIDE_RELEASE_ACCEL
				_scarf_wind_carry_velocity = _scarf_wind_carry_velocity.move_toward(
					wind_target, carry_accel * delta
				).limit_length(WIND_SCARF_GLIDE_MAX_CARRY_SPEED)
				_scarf_wind_flow_attribution_velocity = _scarf_wind_carry_velocity
				scarf_glide_control_velocity = horiz
				scarf_wind_carry_requested = _scarf_wind_carry_velocity
				scarf_wind_carry_direction = _wind_flow_direction()
				horiz += _scarf_wind_carry_velocity
		else:
			# Cancelling/stowing stops assistance at once but leaves the horizontal
			# momentum already imparted to ordinary air movement.
			_scarf_wind_carry_velocity = Vector3.ZERO
			velocity.y -= config.gravity * delta
			var drift := wind_velocity * wind_field.airborne_drift_fraction if _wind_field_inside else Vector3.ZERO
			horiz -= drift
			if has_move_input:
				var target_v := wish * max_speed
				horiz = horiz.move_toward(target_v, config.ground_accel * config.air_control * delta)
			else:
				var braking := config.air_decel * delta
				var braked := horiz.move_toward(Vector3.ZERO, braking)
				if _ledge_drop_coast_time > 0.0:
					var side_speed := horiz.dot(_ledge_drop_coast_axis)
					var coast_speed := move_toward(side_speed, 0.0, braking * LEDGE_DROP_LATERAL_BRAKE_SCALE)
					braked += _ledge_drop_coast_axis * (coast_speed - braked.dot(_ledge_drop_coast_axis))
				horiz = braked
			horiz += drift
			if not drift.is_zero_approx():
				var control_target := wish * max_speed
				var direction := drift.normalized()
				var carried := clampf((horiz - control_target).dot(direction), 0.0, drift.length())
				scarf_wind_carry_direction = direction
				scarf_wind_carry_requested = direction * carried
				scarf_glide_control_velocity = horiz - scarf_wind_carry_requested
	if _adaptive_ducking:
		horiz = horiz.limit_length(_adaptive_duck_speed_cap())

	velocity.x = horiz.x
	velocity.z = horiz.z

	if not on_floor:
		# Airborne actions retain their input-facing and wall-kick impulse.
		var facing := horiz if current_anim_label == "WallKick" and _air_anim_timer > 0.0 else wish
		if facing.length_squared() > 1e-4:
			var target_yaw := atan2(-facing.x, -facing.z)
			rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))

	# Small-curb stair step-up when grounded and moving into a step
	if on_floor and horiz.length() > 0.3:
		_try_step_up(horiz * delta)

	var vertical_speed_before_slide := velocity.y
	move_and_slide()
	var auto_traversal_regrab_suppressed := _tick_auto_traversal_regrab_suppression()

	var now_falling := not is_on_floor()
	if not now_falling:
		_clear_manual_drop_recatch()
	if not now_falling and _rope_swing_backflip_active:
		_clear_rope_swing_backflip(false)
	var actual_velocity := get_real_velocity()
	if scarf_wind_carry_requested.length_squared() > 1e-6 \
		and not scarf_wind_carry_direction.is_zero_approx():
		# A wall may cancel some or all of the requested drift. Store only the
		# part present in the resolved movement, so next frame cannot subtract an
		# unrealized carry and create an opposite impulse.
		var actual_planar_velocity := Vector3(actual_velocity.x, 0.0, actual_velocity.z)
		var requested_carry_speed := scarf_wind_carry_requested.dot(scarf_wind_carry_direction)
		var realized_carry_speed := maxf(
			(actual_planar_velocity - scarf_glide_control_velocity).dot(scarf_wind_carry_direction),
			0.0
		)
		realized_carry_speed = minf(realized_carry_speed, requested_carry_speed)
		_scarf_wind_carry_velocity = scarf_wind_carry_direction * realized_carry_speed
		_scarf_wind_flow_attribution_velocity = _scarf_wind_carry_velocity
	if not now_falling:
		_jump_sequence = JumpSequence.NONE
		_wall_run_entry_armed = false
		_ledge_drop_coast_time = 0.0
		if _try_land_top_station(vertical_speed_before_slide, on_floor):
			return
		if _try_mount_balance_rope_from_approach(wish, vertical_speed_before_slide, on_floor):
			return
	var scarf_glide_was_used := _scarf_glide_used_this_airtime
	resolved_planar_speed = Vector2(actual_velocity.x, actual_velocity.z).length()
	var planar_speed := resolved_planar_speed
	var ground_speed := planar_speed
	var ground_motion := Vector3.ZERO
	if not now_falling:
		if not auto_traversal_regrab_suppressed and on_floor \
				and wish.length_squared() > 0.18 and _try_mount_wall(wish, false, true):
			return
		if not on_floor and _landed_on_climbing_lip():
			var landing_heading := _air_wall_approach if not _air_wall_approach.is_zero_approx() else -global_basis.z
			if _try_mount_wall(landing_heading, false):
				return
		_air_wall_approach = Vector3.ZERO
	if now_falling:
		_clear_ground_pivot()
	else:
		var relative_ground_velocity := actual_velocity - get_platform_velocity()
		ground_motion = Vector3(relative_ground_velocity.x, 0.0, relative_ground_velocity.z)
		ground_speed = ground_motion.length()
		_update_ground_heading(prior_horizontal, ground_motion, wish, delta)

	if now_falling:
		coyote_timer = maxf(0.0, coyote_timer - delta)
		air_time += delta
		peak_fall_speed = minf(peak_fall_speed, velocity.y)
	else:
		coyote_timer = config.coyote_time_duration
		air_time = 0.0
		var dry_scarf_touchdown := false
		if was_falling and scarf_glide_phase in [&"deploy", &"glide"]:
			_stow_scarf_glide()
			dry_scarf_touchdown = get_active_water() == null
			scarf_glide_touchdown = dry_scarf_touchdown
		_scarf_glide_used_this_airtime = false
		_air_anim_timer = 0.0
		bounce_anim_timer = 0.0
		super_bounce_active = false
		super_bounce_grace_timer = 0.0
		if was_falling:
			var backflip_landing := _rope_swing_backflip_landing_pending
			_rope_swing_backflip_landing_pending = false
			_rope_swing_backflip_landing_time_left = 0.0
			var landing_fall_speed := peak_fall_speed
			if scarf_glide_was_used:
				landing_fall_speed = minf(vertical_speed_before_slide, 0.0)
			var do_roll := (
				(not suppress_auto_roll and landing_fall_speed < config.auto_roll_fall_speed)
				or (landing_fall_speed < config.roll_min_fall_speed and roll_buffer_timer > 0.0)
			)
			suppress_auto_roll = false
			var scarf_run_landing := dry_scarf_touchdown and ground_speed >= SCARF_RUNNING_LANDING_MIN_SPEED
			var landed_with_impact := landing_fall_speed <= -MIN_SOFT_LAND_IMPACT_SPEED
			if do_roll:
				_start_land_roll()
				peak_fall_speed = 0.0
				was_falling = false
				return
			if backflip_landing and jump_buffer_timer <= 0.0 and pose_mod != null:
				pose_mod.begin_rope_swing_landing_bounce(ground_motion)
			if jump_buffer_timer <= 0.0 and (landed_with_impact or scarf_run_landing):
				land_anim_timer = config.soft_land_anim_duration
				var seeded_scarf_strike := false
				if ground_speed < 2.2 and not scarf_run_landing:
					_play_action("LandSoft", land_anim_timer, 0.06)
				elif anim_ctrl != null:
					if scarf_run_landing and pose_mod != null:
						var strike_side := pose_mod.begin_scarf_landing_contact(ground_motion)
						if strike_side >= 0:
							anim_ctrl.align_ground_strike(strike_side)
							seeded_scarf_strike = true
					var landing_duration := ChibiAnimController.SCARF_RUNNING_LANDING_DURATION \
						if scarf_run_landing else ChibiAnimController.RUNNING_LANDING_DURATION
					anim_ctrl.begin_running_landing(-landing_fall_speed, landing_duration)
				if juice and landed_with_impact:
					if ground_speed < 2.2 and not scarf_run_landing:
						juice.trigger_squash(1.15, 0.85)
					juice.spawn_dust(global_position)
					# A scarf strike uses the planted shoe's contact sound.
					if not seeded_scarf_strike:
						juice.play_sfx("Land")
		peak_fall_speed = 0.0

	was_falling = now_falling

	# After checking a vault, give marked surfaces their wall catch before generic ledges.
	if now_falling:
		if _manual_drop_recatch_active:
			if _manual_drop_recatch_requested:
				_manual_drop_recatch_requested = false
				if _try_manual_drop_recatch():
					return
		else:
			if planar_speed > 1.2 and air_time < 0.55 and velocity.y > -2.2:
				if _try_start_speed_vault():
					return
			if wish.length_squared() > 0.08:
				_air_wall_approach = wish.normalized()
			var approach := _air_wall_approach if air_time < 0.64 and not _air_wall_approach.is_zero_approx() else horiz
			if not auto_traversal_regrab_suppressed and velocity.y < 2.6 \
					and approach.length_squared() > 0.25 and _wall_climb_cooldown <= 0.0:
				if _try_mount_wall(approach, false):
					return
			if not auto_traversal_regrab_suppressed and velocity.y < 2.4:
				if try_grab_ledge():
					return
			if _wall_run_entry_armed and _try_start_wall_run(wish):
				return

	# Buffered jump on touchdown
	if jump_buffer_timer > 0.0:
		if not now_falling:
			_execute_ground_jump()
			return
		else:
			jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)

	# Flow build / decay
	var flow_scoring_speed := _wind_adjusted_flow_speed(planar_speed, actual_velocity, wish, sprinting)
	if flow_scoring_speed > 3.0:
		flow_level = clampf(flow_level + config.flow_build_rate * delta, 0.0, 1.0)
	elif flow_scoring_speed < 1.2 and not now_falling:
		flow_level = clampf(flow_level - config.flow_decay_rate * delta, 0.0, 1.0)

	# Drive animations
	if now_falling:
		if _swim_recovery_time > 0.0 and current_anim_label == "Swim" and get_active_water() != null and velocity.y <= 0.0:
			return # Finish the stroke until the nearby bank actually supports her.
		if bounce_anim_timer > 0.0 and velocity.y > -1.8:
			_play_anim("BounceAir")
		elif _air_anim_timer > 0.0:
			return
		elif current_anim_label == "FallFlail" or _should_flail():
			_play_anim("FallFlail")
		else:
			_play_anim("FallLoop")
	elif land_anim_timer <= 0.0 or ground_speed >= 2.2 or current_anim_label != "LandSoft":
		if anim_ctrl != null:
			current_anim_label = anim_ctrl.set_locomotion_gait(
				ground_speed, config, delta, _swim_controller.get_wade_pose_weight(),
				adaptive_grounded_movement
			)

	if not now_falling and anim_ctrl != null:
		var support_normal := get_floor_normal() if is_on_floor() else Vector3.UP
		var visual_forward := (-global_basis.z).slide(support_normal).normalized()
		if pose_mod != null:
			visual_forward = pose_mod.get_adaptive_visual_forward()
		var local_travel_direction := Vector2.ZERO
		if adaptive_grounded_movement and _adaptive_ducking and ground_motion.length() > 0.05 \
			and visual_forward.length_squared() > 0.001:
			var tangent_travel := ground_motion.slide(support_normal).normalized()
			var visual_right := visual_forward.cross(support_normal).normalized()
			local_travel_direction = Vector2(
				tangent_travel.dot(visual_right), -tangent_travel.dot(visual_forward)
			).limit_length(1.0)
		anim_ctrl.set_adaptive_crouch_animation(
			adaptive_grounded_movement, _adaptive_ducking, ground_speed,
			local_travel_direction, delta
		)
	elif anim_ctrl != null:
		anim_ctrl.set_adaptive_crouch_animation(
			adaptive_grounded_movement, false, 0.0, Vector2.ZERO, delta
		)


func _steer_ground(
	horizontal: Vector3, wish: Vector3, max_speed: float, delta: float, sprint_immediate: bool = false
) -> Vector3:
	var input_strength := minf(wish.length(), 1.0)
	if input_strength < 0.01:
		return horizontal.move_toward(Vector3.ZERO, config.ground_decel * delta)
	var direction := wish.normalized()
	var target_speed := max_speed * input_strength
	var speed := horizontal.length()
	if sprint_immediate and speed < target_speed:
		return direction * target_speed
	if speed > target_speed * 1.01:
		horizontal = horizontal.move_toward(horizontal.normalized() * target_speed, config.ground_decel * delta)
		speed = horizontal.length()

	# Retain some momentum while steering its direction toward the held input.
	var traction := minf(config.ground_directional_friction * delta, 1.0)
	horizontal = horizontal.lerp(direction * speed, traction)
	var speed_limit := maxf(horizontal.length(), target_speed)
	return (horizontal + direction * input_strength * config.ground_accel * delta).limit_length(speed_limit)


func _can_snap_sprint_speed(horizontal: Vector3, wish: Vector3) -> bool:
	# Sprint adds speed immediately from rest or along the current heading. A sharp
	# turn keeps the usual ground traction and acceleration response.
	if horizontal.length_squared() <= 0.01:
		return true
	return horizontal.normalized().dot(wish.normalized()) >= 0.98


func _steer_ground_with_wind(
	horizontal: Vector3, wish: Vector3, max_speed: float, delta: float, sprint_immediate: bool = false
) -> Vector3:
	var flow_direction := _wind_flow_direction()
	var gust_weight := _wind_gust_weight()
	if flow_direction.is_zero_approx() or gust_weight <= 0.001:
		return _steer_ground(horizontal, wish, max_speed, delta, sprint_immediate)
	var input_strength := minf(wish.length(), 1.0)
	if input_strength <= 0.01:
		var carry_target := flow_direction * WIND_IDLE_CARRY_SPEED * gust_weight
		return _steer_ground_toward_velocity(horizontal, carry_target, gust_weight, delta)

	var input_direction := wish.normalized()
	var wind_alignment := input_direction.dot(flow_direction)
	var headwind_alignment := maxf(-wind_alignment, 0.0)
	var tailwind_bonus := _wind_tailwind_bonus(max_speed, wind_alignment, input_strength)
	var desired_velocity := input_direction * max_speed * input_strength
	if tailwind_bonus > 0.0:
		desired_velocity += input_direction * tailwind_bonus
	# At the gust peak, a full upwind push settles just 0.8 m/s downwind. The
	# directional term leaves lateral steering intact and keeps the player's facing on input.
	desired_velocity += flow_direction * (max_speed + WIND_MAX_BACKSTEP_SPEED) \
		* gust_weight * headwind_alignment * input_strength
	return _steer_ground_toward_velocity(
		horizontal, desired_velocity, input_strength, delta, sprint_immediate
	)


func _steer_ground_toward_velocity(
	horizontal: Vector3, target_velocity: Vector3, acceleration_scale: float, delta: float,
	sprint_immediate: bool = false
) -> Vector3:
	var target_speed := target_velocity.length()
	if target_speed <= 0.001:
		return horizontal.move_toward(Vector3.ZERO, config.ground_decel * delta)
	var speed := horizontal.length()
	if sprint_immediate and speed < target_speed:
		return target_velocity
	var target_direction := target_velocity / target_speed
	if speed > target_speed * 1.01:
		horizontal = horizontal.move_toward(horizontal.normalized() * target_speed, config.ground_decel * delta)
		speed = horizontal.length()
	var traction := minf(config.ground_directional_friction * delta, 1.0)
	horizontal = horizontal.lerp(target_direction * speed, traction)
	var speed_limit := maxf(horizontal.length(), target_speed)
	return (horizontal + target_direction * acceleration_scale * config.ground_accel * delta).limit_length(speed_limit)


func _update_ground_heading(previous: Vector3, travel: Vector3, wish: Vector3, delta: float) -> void:
	var direction := wish.normalized() if wish.length_squared() > 1e-4 else Vector3.ZERO
	if direction == Vector3.ZERO:
		_clear_ground_pivot()
	elif _ground_pivot_elapsed >= GROUND_PIVOT_DURATION and previous.length_squared() > 2.2 * 2.2 and previous.normalized().dot(direction) < -0.65:
		_ground_pivot_elapsed = 0.0
		var stride_phase := anim_ctrl.get_ground_phase() if anim_ctrl != null else 0.0
		ground_pivot_side = 0 if stride_phase < 0.25 or stride_phase >= 0.75 else 1

	var speed := travel.length()
	var facing := travel
	if _ground_pivot_elapsed < GROUND_PIVOT_DURATION:
		_ground_pivot_elapsed += delta
		var settle := smoothstep(0.015, 0.055, _ground_pivot_elapsed)
		var release := 1.0 - smoothstep(0.10, GROUND_PIVOT_DURATION, _ground_pivot_elapsed)
		ground_pivot_weight = settle * release * (1.0 - smoothstep(1.4, 4.0, speed))
		facing = direction
	else:
		ground_pivot_weight = 0.0
		if direction != Vector3.ZERO and wind_brace_weight <= 0.001:
			facing = direction if speed < 0.25 else travel + direction * minf(speed * 0.4, 1.6)
		elif direction != Vector3.ZERO:
			facing = direction

	if facing.length_squared() > 0.01:
		var target_yaw := atan2(-facing.x, -facing.z)
		rotation.y = rotate_toward(rotation.y, target_yaw, deg_to_rad(config.ground_turn_rate_deg) * delta)


func _clear_ground_pivot() -> void:
	_ground_pivot_elapsed = GROUND_PIVOT_DURATION
	ground_pivot_weight = 0.0


func _should_flail() -> bool:
	if velocity.y >= 0.0 or (velocity.y >= config.flail_fall_speed_threshold and air_time <= config.flail_air_time_threshold):
		return false
	# Avoid flashing the long-fall pose just before an everyday jump touches down.
	var landing_check := PhysicsRayQueryParameters3D.create(
		global_position, global_position + Vector3.DOWN * 0.30, WORLD_MASK, [get_rid()]
	)
	return get_world_3d().direct_space_state.intersect_ray(landing_check).is_empty()


func _try_step_up(motion: Vector3) -> void:
	if _adaptive_ducking:
		# Use the reduced capsule's actual lift and travel path under a roof.
		_try_step_up_adaptive(motion)
		return
	var motion_xz := Vector3(motion.x, 0.0, motion.z)
	if motion_xz.length_squared() < 1e-6:
		return
	if not test_move(global_transform, motion_xz):
		return
	var raised := global_transform
	raised.origin.y += config.max_step_height
	if test_move(raised, motion_xz):
		return
	var space := get_world_3d().direct_space_state
	var probe := global_position + motion_xz.normalized() * (config.capsule_radius + 0.08)
	var q := PhysicsRayQueryParameters3D.create(
		probe + Vector3.UP * config.max_step_height,
		probe - Vector3.UP * 0.05,
		WORLD_MASK, [get_rid()]
	)
	var hit := space.intersect_ray(q)
	if not hit.is_empty() and (hit["normal"] as Vector3).y > 0.75:
		var step_h: float = (hit["position"] as Vector3).y - global_position.y
		if step_h > 0.02 and step_h <= config.max_step_height:
			try_move_traversal(global_position + Vector3.UP * step_h)


func _try_step_up_adaptive(motion: Vector3) -> void:
	var motion_xz := Vector3(motion.x, 0.0, motion.z)
	if motion_xz.length_squared() < 1e-6 or not test_move(global_transform, motion_xz):
		return
	var max_step := maxf(config.max_step_height, 0.0)
	if max_step <= 0.0:
		return
	var direction := motion_xz.normalized()
	var active_capsule := collision_shape.shape as CapsuleShape3D if collision_shape != null else null
	for candidate: Dictionary in _adaptive_step_candidates(
		direction, max_step, motion_xz.length() + config.capsule_radius + 0.02
	):
		if not _adaptive_step_path_clear(
			direction, candidate, motion_xz, active_capsule
		):
			continue
		try_move_traversal(global_position + Vector3.UP * float(candidate["step_h"]))
		return



func _adaptive_step_candidates(
	direction: Vector3, max_step: float, min_probe_distance: float = 0.0
) -> Array[Dictionary]:
	var candidates: Array[Dictionary] = []
	var space := get_world_3d().direct_space_state
	var max_walkable_y := cos(deg_to_rad(config.walkable_floor_angle_deg))
	var probe_distances: Array[float] = [
		config.capsule_radius + 0.04,
		config.capsule_radius + 0.14,
		config.capsule_radius + 0.24,
	]
	if min_probe_distance > config.capsule_radius + 0.24:
		probe_distances.append(min_probe_distance)
	for probe_distance: float in probe_distances:
		var probe := global_position + direction * probe_distance
		var ray := PhysicsRayQueryParameters3D.create(
			probe + Vector3.UP * (max_step + 0.05),
			probe - Vector3.UP * 0.08,
			WORLD_MASK, [get_rid()]
		)
		var hit := space.intersect_ray(ray)
		if hit.is_empty():
			continue
		var normal: Vector3 = hit["normal"]
		if normal.dot(Vector3.UP) + 0.001 < max_walkable_y:
			continue
		var support: Vector3 = hit["position"]
		var step_h := support.y - global_position.y
		if step_h <= 0.02 or step_h > max_step + 0.005:
			continue
		candidates.append({
			"probe_distance": probe_distance,
			"support": support,
			"step_h": step_h,
		})
	return candidates


func _adaptive_step_path_clear(
	direction: Vector3, candidate: Dictionary, motion_xz: Vector3,
	capsule: CapsuleShape3D = null
) -> bool:
	var active_capsule := capsule
	if active_capsule == null and collision_shape != null:
		active_capsule = collision_shape.shape as CapsuleShape3D
	if active_capsule == null:
		return false
	var step_h := float(candidate["step_h"])
	var probe_distance := float(candidate["probe_distance"])
	var support: Vector3 = candidate["support"]
	var lift_target := global_position + Vector3.UP * step_h
	if not bool(_adaptive_capsule_sweep(active_capsule, global_position, lift_target - global_position).get("clear", false)):
		return false
	var travel_target := lift_target + motion_xz
	if not bool(_adaptive_capsule_sweep(active_capsule, lift_target, motion_xz).get("clear", false)):
		return false
	var probe_xz := global_position + direction * probe_distance
	var landing_target := Vector3(probe_xz.x, support.y, probe_xz.z)
	return bool(_adaptive_capsule_sweep(
		active_capsule, travel_target, landing_target - travel_target
	).get("clear", false))


func _update_adaptive_duck_state(
	wish: Vector3, prior_horizontal: Vector3, max_speed: float, on_floor: bool
) -> void:
	var active_capsule := collision_shape.shape as CapsuleShape3D if collision_shape != null else null
	var reduced_capsule_active := active_capsule != null \
		and active_capsule.height < _standing_clearance.height - 0.001
	if not adaptive_grounded_movement and not _adaptive_ducking and not reduced_capsule_active:
		return
	if not _adaptive_ducking and not reduced_capsule_active \
		and (not on_floor or (wish.length_squared() <= 0.0001 and not _adaptive_reset_check_pending)):
		return
	var probe_motion := Vector3.ZERO
	if on_floor and wish.length_squared() > 0.0001:
		var input_strength := minf(wish.length(), 1.0)
		var predicted_speed := maxf(prior_horizontal.length(), max_speed * input_strength)
		var probe_distance := clampf(predicted_speed * 0.16, ADAPTIVE_DUCK_PROBE_MIN, ADAPTIVE_DUCK_PROBE_MAX)
		probe_motion = wish.normalized() * probe_distance
		var platform_motion := get_platform_velocity()
		platform_motion.y = 0.0
		probe_motion += platform_motion * 0.16
		probe_motion = probe_motion.limit_length(ADAPTIVE_DUCK_PROBE_MAX)

	var standing_result := _adaptive_capsule_sweep(
		_standing_clearance, global_position, probe_motion
	)
	var obstruction_normal: Vector3 = standing_result.get("normal", Vector3.ZERO)
	var overhead_blocked: bool = not bool(standing_result.get("clear", false)) \
		and (obstruction_normal.dot(Vector3.DOWN) > 0.20 or _adaptive_overhead_obstructs(probe_motion))
	var should_duck := adaptive_grounded_movement and on_floor and overhead_blocked \
		and _adaptive_duck_route_clear(probe_motion)
	_adaptive_reset_check_pending = false
	if should_duck:
		_adaptive_ducking = true
		_set_capsule_height(_adaptive_duck_clearance.height)
		return
	if (_adaptive_ducking or reduced_capsule_active) \
		and _adaptive_capsule_fits_at(global_position, _standing_clearance):
		_adaptive_ducking = false
		_set_capsule_height(config.capsule_height)


func _adaptive_duck_route_clear(motion: Vector3) -> bool:
	var direct_clear := bool(
		_adaptive_capsule_sweep(_adaptive_duck_clearance, global_position, motion).get("clear", false)
	)
	if direct_clear:
		return _adaptive_support_path_clear(motion)
	var motion_xz := Vector3(motion.x, 0.0, motion.z)
	if motion_xz.length_squared() < 0.0001:
		return false
	var direction := motion_xz.normalized()
	var landing_probe_distance := motion_xz.length() + _adaptive_duck_clearance.radius + 0.02
	for candidate: Dictionary in _adaptive_step_candidates(
		direction, maxf(config.max_step_height, 0.0), landing_probe_distance
	):
		if not _adaptive_step_path_clear(
			direction, candidate, motion_xz, _adaptive_duck_clearance
		):
			continue
		var support_distance := float(candidate["probe_distance"])
		if _adaptive_support_path_clear(direction * support_distance):
			return true
	return false


func _adaptive_overhead_obstructs(motion: Vector3) -> bool:
	if collision_shape == null or not collision_shape.shape is CapsuleShape3D:
		return false
	var active_capsule := collision_shape.shape as CapsuleShape3D
	var query := PhysicsShapeQueryParameters3D.new()
	_traversal_capsule.radius = maxf(
		_adaptive_overhead_clearance.radius - TRAVERSAL_CONTACT_SLOP, 0.01
	)
	_traversal_capsule.height = maxf(
		_adaptive_overhead_clearance.height - TRAVERSAL_CONTACT_SLOP * 2.0,
		_traversal_capsule.radius * 2.0
	)
	query.shape = _traversal_capsule
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var query_basis := collision_shape.global_basis
	var center_offset := collision_shape.global_position - global_position
	var clearance_center_y := (
		_standing_clearance.height + _adaptive_duck_clearance.height
	) * 0.5
	center_offset += query_basis.y.normalized() * (clearance_center_y - active_capsule.height * 0.5)
	var space := get_world_3d().direct_space_state
	var sample_count := maxi(1, ceili(motion.length() / 0.06))
	for sample_index in range(sample_count + 1):
		var point := global_position + motion * (float(sample_index) / float(sample_count))
		query.transform = Transform3D(query_basis, point + center_offset)
		if not space.intersect_shape(query, 1).is_empty():
			return true
	return false


func _adaptive_support_path_clear(motion: Vector3) -> bool:
	var distance := motion.length()
	var sample_count := maxi(1, ceili(distance / ADAPTIVE_SUPPORT_SAMPLE_SPACING))
	var previous_support_y := global_position.y
	var max_walkable_y := cos(deg_to_rad(config.walkable_floor_angle_deg))
	var max_step := maxf(config.max_step_height, 0.0) + 0.02
	for sample_index in range(sample_count + 1):
		var point := global_position + motion * (float(sample_index) / float(sample_count))
		var ray_from := point + Vector3.UP * (max_step + 0.06)
		var ray_to := point - Vector3.UP * (max_step + 0.12)
		var ray := PhysicsRayQueryParameters3D.create(ray_from, ray_to, WORLD_MASK, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(ray)
		if hit.is_empty():
			return false
		var normal: Vector3 = hit["normal"]
		if normal.dot(Vector3.UP) + 0.001 < max_walkable_y:
			return false
		var support: Vector3 = hit["position"]
		if sample_index > 0 and absf(support.y - previous_support_y) > max_step:
			return false
		previous_support_y = support.y
	return true


func _adaptive_capsule_fits_at(feet_position: Vector3, capsule: CapsuleShape3D) -> bool:
	return bool(_adaptive_capsule_sweep(capsule, feet_position, Vector3.ZERO).get("clear", false))


func _adaptive_capsule_sweep(
	capsule: CapsuleShape3D, from_feet: Vector3, motion: Vector3
) -> Dictionary:
	if collision_shape == null or capsule == null:
		return {"clear": false, "normal": Vector3.ZERO}
	var query := PhysicsShapeQueryParameters3D.new()
	_traversal_capsule.radius = maxf(capsule.radius - TRAVERSAL_CONTACT_SLOP, 0.01)
	_traversal_capsule.height = maxf(
		capsule.height - TRAVERSAL_CONTACT_SLOP * 2.0, _traversal_capsule.radius * 2.0
	)
	query.shape = _traversal_capsule
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	var active_capsule := collision_shape.shape as CapsuleShape3D
	var center_offset := collision_shape.global_position - global_position
	if active_capsule != null:
		center_offset += collision_shape.global_basis.y.normalized() \
			* (capsule.height - active_capsule.height) * 0.5
	var query_basis := collision_shape.global_basis
	query.transform = Transform3D(query_basis, from_feet + center_offset)
	var space := get_world_3d().direct_space_state
	if not space.intersect_shape(query, 1).is_empty():
		var current_contact := space.get_rest_info(query)
		return {"clear": false, "normal": current_contact.get("normal", Vector3.ZERO)}
	if motion.length_squared() > 0.00000001:
		query.motion = motion
		var travel := space.cast_motion(query)
		query.motion = Vector3.ZERO
		if travel.size() != 2 or travel[0] < 0.999:
			var collision_fraction := float(travel[1]) if travel.size() == 2 else 0.0
			var contact_origin := from_feet + center_offset + motion * collision_fraction
			var contact_transform := Transform3D(query_basis, contact_origin + motion.normalized() * 0.004)
			query.transform = contact_transform
			var contact := space.get_rest_info(query)
			return {"clear": false, "normal": contact.get("normal", Vector3.ZERO)}
	query.transform = Transform3D(query_basis, from_feet + motion + center_offset)
	if not space.intersect_shape(query, 1).is_empty():
		var end_contact := space.get_rest_info(query)
		return {"clear": false, "normal": end_contact.get("normal", Vector3.ZERO)}
	return {"clear": true, "normal": Vector3.ZERO}


# ---------------------------------------------------------------------------
# SPEED VAULT
# ---------------------------------------------------------------------------
func _try_start_speed_vault() -> bool:
	var space := get_world_3d().direct_space_state
	var exc: Array[RID] = [get_rid()]
	var center := get_capsule_center()
	var feet_y := global_position.y
	var fwd := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()

	var low_origin := center - Vector3(0.0, 0.36, 0.0)
	var hit_front := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		low_origin, low_origin + fwd * config.vault_detect_distance, WORLD_MASK, exc
	))
	if hit_front.is_empty():
		return false
	if _has_dedicated_traversal(hit_front["collider"], int(hit_front.get("shape", -1))):
		return false
	var n: Vector3 = hit_front["normal"]
	if fwd.dot(n) >= -0.45:
		return false

	var vault_dir := Vector3(-n.x, 0.0, -n.z).normalized()
	var pt_front: Vector3 = hit_front["position"]

	# Top surface ray 30 cm into obstacle
	var top_xz := pt_front + vault_dir * 0.30
	var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(top_xz.x, feet_y + 1.35, top_xz.z),
		Vector3(top_xz.x, feet_y + 0.05, top_xz.z),
		WORLD_MASK, exc
	))
	if hit_top.is_empty():
		return false
	if hit_top["collider"] != hit_front["collider"] or (hit_top["normal"] as Vector3).y < 0.7:
		return false
	var top_pt: Vector3 = hit_top["position"]
	var obs_h := top_pt.y - feet_y
	if obs_h < config.vault_min_height or obs_h > config.vault_max_height:
		return false

	# Far-side clearance ray
	var far_xz := pt_front + vault_dir * config.vault_clearance_depth
	var hit_far := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(far_xz.x, top_pt.y + 0.70, far_xz.z),
		Vector3(far_xz.x, top_pt.y - 1.60, far_xz.z),
		WORLD_MASK, exc
	))
	if hit_far.is_empty() or (hit_far["normal"] as Vector3).y < 0.7:
		return false
	var far_pt: Vector3 = hit_far["position"]
	if far_pt.y >= top_pt.y - 0.25:
		return false

	var front := Vector3(pt_front.x, top_pt.y, pt_front.z)
	var back_probe := front - Vector3.UP * 0.08
	var hit_back := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		back_probe + vault_dir * config.vault_clearance_depth, back_probe, WORLD_MASK, exc
	))
	if hit_back.is_empty() or hit_back["collider"] != hit_front["collider"]:
		return false
	var back: Vector3 = hit_back["position"]
	var plant := front - vault_dir * (config.capsule_radius - 0.045)
	plant.y = maxf(global_position.y, top_pt.y - 0.12)
	var lift := Vector3(plant.x, maxf(plant.y, top_pt.y + 0.025), plant.z)
	var clear := back + vault_dir * (config.capsule_radius + 0.03)
	clear.y = lift.y
	var finish := far_pt + Vector3.UP * 0.02
	if (finish - clear).dot(vault_dir) <= 0.0:
		return false
	_vault_points = PackedVector3Array([global_position, plant, lift, clear, finish])
	if not _traversal_path_clear(_vault_position):
		return false

	_vault_alpha = 0.0
	_vault_duration = clampf(lerpf(config.vault_base_duration, config.vault_base_duration * 0.88, flow_level), 0.25, 2.0)
	var entry_speed := Vector2(velocity.x, velocity.z).length()
	var exit_speed := clampf(entry_speed, config.base_run_speed, config.max_flow_speed)
	_vault_exit_velocity = vault_dir * exit_speed
	ledge_edge_point = front
	ledge_wall_normal = -vault_dir

	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	rotation.y = atan2(-vault_dir.x, -vault_dir.z)
	velocity = Vector3.ZERO
	add_flow_boost(config.vault_flow_boost)
	if juice:
		juice.play_sfx("Vault")
	_play_action("SpeedVault", _vault_duration)
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"SpeedVault"))
	return true


func _vault_position(phase: float) -> Vector3:
	for segment in range(VAULT_PHASES.size() - 1):
		if phase <= VAULT_PHASES[segment + 1]:
			var progress := smoothstep(VAULT_PHASES[segment], VAULT_PHASES[segment + 1], phase)
			return _vault_points[segment].lerp(_vault_points[segment + 1], progress)
	return _vault_points[-1]


func _update_speed_vault(delta: float) -> void:
	var phase := minf(1.0, _vault_alpha + delta / _vault_duration)
	if not try_move_traversal(_vault_position(phase)):
		_finish_traversal(Vector3.DOWN)
		return
	_vault_alpha = phase
	if anim_ctrl != null:
		anim_ctrl.set_traversal_phase("SpeedVault", _vault_alpha)
	if _vault_alpha >= 1.0:
		_finish_traversal(_vault_exit_velocity)
		if adaptive_grounded_movement and anim_ctrl != null:
			_begin_adaptive_vault_landing()


func _begin_adaptive_vault_landing() -> void:
	var floor := get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(
			global_position + Vector3.UP * 0.06, global_position - Vector3.UP * 0.14,
			WORLD_MASK, [get_rid()]
		)
	)
	var normal: Vector3 = floor.get("normal", Vector3.ZERO)
	if normal.y < cos(floor_max_angle):
		return
	var drop := maxf(0.0, _vault_points[-2].y - (floor["position"] as Vector3).y)
	var descent_time := (1.0 - VAULT_PHASES[-2]) * _vault_duration
	var arrival := _vault_exit_velocity - Vector3.UP * (drop / maxf(descent_time, 0.01))
	var impact := maxf(0.0, -arrival.dot(normal))
	if impact > 0.2 and jump_buffer_timer <= 0.0:
		anim_ctrl.begin_running_landing(impact)


# ---------------------------------------------------------------------------
# LEDGE GRAB, HANG, SHIMMY, CORNER TURN & MANTLE
# ---------------------------------------------------------------------------
func try_grab_ledge(manual_drop_recatch: bool = false) -> bool:
	if current_state != "Locomotion" \
			or (not manual_drop_recatch and (ledge_grab_cooldown > 0.0 or _auto_traversal_regrab_suppressed)):
		return false
	var maximum_edge_y := _manual_drop_max_target_height() if manual_drop_recatch else INF
	var ledge := _find_ledge(maximum_edge_y)
	if ledge.is_empty() or not _try_move_to_ledge(ledge["edge"], ledge["normal"]):
		return false
	ledge_edge_point = ledge["edge"]
	ledge_wall_normal = ledge["normal"]
	ledge_support = ledge.get("support") as Node3D
	_ledge_transfer.clear_blocked_shimmy_direction()
	_capture_ledge_local_frame()
	ledge_capsule_pad = 0.0
	ledge_shimmy_cooldown = 0.0
	shimmy_path_is_curved = false
	ledge_hang_time = 0.0
	_ledge_travel_velocity = Vector3.ZERO
	_ledge_catch_snapshot = null
	_ledge_catch_snapshot_time = 0.0
	shimmy_phase = 0.0
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	velocity = Vector3.ZERO
	add_flow_boost(0.06)
	if juice:
		juice.play_sfx("LedgeGrab")
	_play_ledge_catch_animation()
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))
	return true


func _find_ledge(maximum_edge_y: float = INF) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var exc: Array[RID] = [get_rid()]
	var center := get_capsule_center()
	var fwd := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()

	for offset_y in [0.16, -0.02, -0.20, -0.57]:
		var ray_start := center + Vector3(0.0, offset_y, 0.0)
		var hit_wall := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			ray_start, ray_start + fwd * config.ledge_detect_distance, WORLD_MASK, exc
		))
		if hit_wall.is_empty():
			continue
		if _has_dedicated_traversal(hit_wall["collider"], int(hit_wall.get("shape", -1))):
			continue
		var wn: Vector3 = hit_wall["normal"]
		if absf(wn.y) >= 0.35:
			continue
		var wn_xz := Vector3(wn.x, 0.0, wn.z).normalized()
		if fwd.dot(wn_xz) >= -0.35:
			continue

		var wp: Vector3 = hit_wall["position"]
		var top_xz := wp - wn_xz * 0.10
		var top_hi := minf(center.y + 0.52, wp.y + 0.48)
		var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(top_xz.x, top_hi, top_xz.z),
			Vector3(top_xz.x, wp.y - 0.04, top_xz.z),
			WORLD_MASK, exc
		))
		if hit_top.is_empty():
			continue
		var tn: Vector3 = hit_top["normal"]
		var tp: Vector3 = hit_top["position"]
		if tn.y <= 0.7:
			continue
		if tp.y > maximum_edge_y:
			continue
		var dy := tp.y - center.y
		var in_band := (dy >= -0.18 and dy <= 0.44) or (dy >= -0.575 and dy < -0.18 and velocity.y <= 1.5)
		if not in_band:
			continue

		var edge := Vector3(wp.x, tp.y, wp.z)
		if traversal_segment_clear(global_position, _ledge_feet(edge, wn_xz)):
			return {"edge": edge, "normal": wn_xz, "support": hit_wall["collider"] as Node3D}
	return {}


func _ledge_feet(edge: Vector3, wn: Vector3) -> Vector3:
	return edge + wn * (config.capsule_radius + 0.015) + Vector3.UP * (0.06 - _current_half_height())


func _try_move_to_ledge(edge: Vector3, wn: Vector3, capsule_pad: float = 0.0) -> bool:
	var target_edge := edge + wn.normalized() * capsule_pad
	if not try_move_traversal(_ledge_feet(target_edge, wn)):
		return false
	var face := (-wn).normalized()
	rotation.y = atan2(-face.x, -face.z)
	return true


func _capture_ledge_local_frame() -> void:
	if not is_instance_valid(ledge_support):
		_ledge_local_frame_valid = false
		return
	_ledge_local_edge = ledge_support.to_local(ledge_edge_point)
	_ledge_local_normal = (ledge_support.global_basis.inverse() * ledge_wall_normal).normalized()
	_ledge_local_frame_valid = true


func _refresh_ledge_local_frame() -> bool:
	if not _ledge_local_frame_valid:
		if is_instance_valid(ledge_support):
			_capture_ledge_local_frame()
		return true
	if not is_instance_valid(ledge_support):
		return false
	ledge_edge_point = ledge_support.to_global(_ledge_local_edge)
	ledge_wall_normal = (ledge_support.global_basis * _ledge_local_normal).slide(Vector3.UP).normalized()
	return not ledge_wall_normal.is_zero_approx()


func _ledge_move_direction(move_input: Vector2) -> Vector3:
	var camera_forward := camera_ctrl.get_forward_xz() if camera_ctrl != null else -global_transform.basis.z
	var camera_right := camera_ctrl.get_right_xz() if camera_ctrl != null else global_transform.basis.x
	return (camera_right * move_input.x - camera_forward * move_input.y).slide(Vector3.UP)


func _ledge_transfer_hand_separation() -> float:
	if pose_mod == null:
		return 0.28
	var offsets := pose_mod.get_wall_climb_limb_offsets()
	if offsets.size() < 2:
		return 0.28
	return clampf(offsets[0].distance_to(offsets[1]), 0.18, 0.48)


func _request_ledge_traversal_jump() -> void:
	var raw_input := chibi_input.move_vec if chibi_input != null else Vector2.ZERO
	var upward_request := _has_upward_climb_input(raw_input)
	if upward_request:
		start_ledge_mantle()
		return
	if current_state != "LedgeHang":
		return
	if raw_input.length() >= 0.25 and absf(raw_input.x) < 0.35:
		return
	var blocked_direction := _ledge_transfer.get_blocked_shimmy_direction()
	if blocked_direction.is_zero_approx():
		return
	var direction_sign := signf(blocked_direction.x)
	if absf(raw_input.x) > 0.35 and raw_input.x * direction_sign < -0.28:
		direction_sign = signf(raw_input.x)
		if _try_start_shimmy(direction_sign):
			return
		if corner_turn_cooldown <= 0.0 and _try_start_ledge_corner(direction_sign):
			return
		_ledge_transfer.remember_blocked_shimmy_direction(direction_sign)
		return
	var samples := _sample_ledge_shimmy_path(
		get_world_3d().direct_space_state, direction_sign,
		config.ledge_shimmy_speed * config.ledge_shimmy_step_duration
	)
	if samples.size() >= 2:
		_try_start_shimmy(direction_sign)
		return
	if corner_turn_cooldown <= 0.0 and _try_start_ledge_corner(direction_sign):
		return
	var direction := -ledge_wall_normal.cross(Vector3.UP).normalized() * direction_sign
	if direction.is_zero_approx():
		return
	var hand_separation := _ledge_transfer_hand_separation()
	var target := _ledge_transfer.find_best_target(
		self, ledge_edge_point, ledge_wall_normal, ledge_support, direction,
		Callable(self, "_ledge_feet"), Callable(self, "traversal_segment_clear"), hand_separation
	)
	if target.is_empty():
		if current_state == "LedgeShimmy":
			_hold_current_ledge()
		return
	if not _ledge_transfer.begin(
		self, ledge_support, ledge_edge_point, ledge_wall_normal, global_position, target, direction,
		direction_sign, hand_separation
	):
		return
	_ledge_transfer.clear_blocked_shimmy_direction()
	velocity = Vector3.ZERO
	_play_anim("LedgeHang")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeTransfer"))


func _hold_current_ledge() -> void:
	if not _try_move_to_ledge(ledge_edge_point, ledge_wall_normal, ledge_capsule_pad):
		_drop_ledge_traversal()
		return
	shimmy_path_samples.clear()
	shimmy_phase = 0.0
	_shimmy_direction_sign = 0.0
	_shimmy_returning = false
	_play_anim("LedgeHang")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))


func _update_ledge_transfer(delta: float) -> void:
	var move_input := chibi_input.move_vec if chibi_input != null else Vector2.ZERO
	var previous_flight_progress := _ledge_transfer.progress
	var was_committed := _ledge_transfer.committed
	var opposite_held := _ledge_transfer.opposite_launch_input_matches(move_input)
	var opposite_pressed := opposite_held and not _ledge_transfer_opposite_was_held
	if _ledge_transfer.is_in_flight() and opposite_pressed:
		_ledge_transfer.arm_one_hand_catch()
	_ledge_transfer_opposite_was_held = opposite_held
	var result := _ledge_transfer.advance(
		delta, _ledge_move_direction(move_input), Callable(self, "_ledge_feet"),
		Callable(self, "traversal_segment_clear")
	)
	var kind: StringName = result.get("kind", &"lost")
	if kind == &"lost" or kind == &"missed":
		_arm_auto_traversal_regrab_suppression()
		_drop_ledge_traversal(result.get("velocity", _ledge_transfer.get_airborne_velocity()))
		return
	if kind == &"hold" or kind == &"move":
		var target_feet: Vector3 = result.get("feet", global_position)
		if not try_move_traversal(target_feet):
			_drop_ledge_traversal(_ledge_transfer.get_airborne_velocity())
			return
		if _ledge_transfer.committed:
			velocity = _ledge_transfer.get_airborne_velocity()
			rotation.y = _ledge_transfer.get_facing_yaw()
			if adaptive_grounded_movement and anim_ctrl != null:
				_update_adaptive_ledge_flight(was_committed, previous_flight_progress)
		return
	if kind == &"cancel":
		ledge_edge_point = result["edge"]
		ledge_wall_normal = result["normal"]
		ledge_support = result["support"]
		_capture_ledge_local_frame()
		velocity = Vector3.ZERO
		if not try_move_traversal(result["feet"]):
			_drop_ledge_traversal()
			return
		shimmy_path_samples.clear()
		_shimmy_returning = false
		_play_anim("LedgeHang")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))
		return
	if kind == &"caught":
		ledge_edge_point = result["edge"]
		ledge_wall_normal = result["normal"]
		ledge_support = result["support"]
		ledge_capsule_pad = 0.0
		_capture_ledge_local_frame()
		if not try_move_traversal(result["feet"]):
			_drop_ledge_traversal(_ledge_transfer.get_airborne_velocity())
			return
		rotation.y = _ledge_transfer.get_facing_yaw()
		velocity = Vector3.ZERO
		ledge_hang_time = 0.0
		shimmy_path_samples.clear()
		_ledge_catch_snapshot = _ledge_transfer.make_contact_snapshot()
		_ledge_catch_snapshot.phase = &"hang"
		_ledge_catch_snapshot.active = true
		_ledge_catch_snapshot.source_support = ledge_support
		_ledge_catch_snapshot.source_local_anchor = _ledge_local_edge
		_ledge_catch_snapshot.source_world_anchor = ledge_edge_point
		_ledge_catch_snapshot.destination_support = ledge_support
		_ledge_catch_snapshot.destination_local_anchor = _ledge_local_edge
		_ledge_catch_snapshot.destination_world_anchor = ledge_edge_point
		_ledge_catch_snapshot.progress = 1.0
		_ledge_catch_snapshot.preload_progress = 1.0
		_ledge_catch_snapshot.committed = true
		_ledge_catch_snapshot.catch_hand_count = _ledge_transfer.catch_hand_count
		_ledge_catch_snapshot_time = LEDGE_CATCH_SNAPSHOT_WINDOW
		var catch_hand_count := _ledge_transfer.catch_hand_count
		_ledge_one_hand_horizontal_release_sign = signf(move_input.x) \
			if catch_hand_count == 1 and _ledge_transfer.opposite_launch_input_matches(move_input) else 0.0
		_ledge_catch_settle_time = 0.14 if catch_hand_count == 2 else 0.0
		_play_ledge_catch_animation()
		if juice != null:
			juice.play_sfx("LedgeGrab", 0.03)
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))


func _play_ledge_catch_animation() -> void:
	_adaptive_ledge_entry_duration = 0.0
	if adaptive_grounded_movement and anim_ctrl != null \
			and anim_ctrl.play_adaptive_traversal(&"climb_enter", 0.18, 0.10, 0.74):
		current_anim_label = "LedgeHang"
		_adaptive_ledge_entry_duration = 0.18
	else:
		_play_anim("LedgeHang")


func _update_adaptive_ledge_flight(was_committed: bool, previous_progress: float) -> void:
	var push_end := 0.30
	var progress := _ledge_transfer.progress
	if not was_committed:
		var push_duration := _ledge_transfer.get_flight_duration() * push_end
		anim_ctrl.play_adaptive_traversal(&"jump_start", push_duration, 0.09, 0.72)
	if progress < push_end:
		return
	if previous_progress < push_end:
		anim_ctrl.play_adaptive_traversal(&"jump_flight", 0.0, 0.10, 0.10)
	var flight_pose := lerpf(0.10, 0.72, inverse_lerp(push_end, 1.0, progress))
	anim_ctrl.set_adaptive_traversal_phase(&"jump_flight", flight_pose)


func _update_ledge_hang(delta: float) -> void:
	ledge_hang_time += delta
	_ledge_travel_velocity = Vector3.ZERO
	if not _refresh_ledge_local_frame():
		_drop_ledge_traversal()
		return
	if adaptive_grounded_movement and not _ledge_supports_current_edge(true):
		_drop_ledge_traversal()
		return
	if not _try_move_to_ledge(ledge_edge_point, ledge_wall_normal, ledge_capsule_pad):
		_drop_ledge_traversal()
		return
	if ledge_hang_time >= _adaptive_ledge_entry_duration:
		_play_anim("LedgeHang")

	var move_in := chibi_input.move_vec if chibi_input else Vector2.ZERO
	if not is_zero_approx(_ledge_one_hand_horizontal_release_sign):
		if absf(move_in.x) <= 0.35 or signf(move_in.x) != _ledge_one_hand_horizontal_release_sign:
			_ledge_one_hand_horizontal_release_sign = 0.0
		else:
			move_in.x = 0.0
	if _ledge_catch_settle_time > 0.0:
		move_in.x = 0.0
	if absf(move_in.x) > 0.35 and ledge_shimmy_cooldown <= 0.0:
		var sign_x := 1.0 if move_in.x > 0.0 else -1.0
		if not _try_start_shimmy(sign_x):
			_ledge_transfer.remember_blocked_shimmy_direction(sign_x)
			_ledge_transfer.remember_direction(move_in)
			if corner_turn_cooldown <= 0.0 and _try_start_ledge_corner(sign_x):
				return


func _try_start_shimmy(dir_sign: float) -> bool:
	var space := get_world_3d().direct_space_state
	var step_dist := config.ledge_shimmy_speed * config.ledge_shimmy_step_duration # ~0.35 m
	var samples := _sample_ledge_shimmy_path(space, dir_sign, step_dist)
	if samples.size() < 2:
		return false
	var start_normal: Vector3 = samples[0]["normal"]
	var end_normal: Vector3 = samples[samples.size() - 1]["normal"]
	shimmy_path_is_curved = start_normal.dot(end_normal) < cos(deg_to_rad(5.0))
	var step_duration := config.ledge_shimmy_step_duration
	var full_path_distance := _ledge_shimmy_path_distance(samples)
	if full_path_distance > 0.001 and full_path_distance < step_dist:
		step_duration *= full_path_distance / step_dist
	if shimmy_path_is_curved:
		var shorter_path := _trim_ledge_shimmy_path(samples, 0.21)
		var shorter_path_distance := _ledge_shimmy_path_distance(shorter_path)
		if shorter_path.size() >= 2 and full_path_distance > 0.001 and shorter_path_distance > 0.001:
			step_duration *= shorter_path_distance / full_path_distance
			samples = shorter_path
	shimmy_step_duration = step_duration
	shimmy_path_samples = samples
	shimmy_start_edge = samples[0]["edge"]
	shimmy_end_edge = samples[samples.size() - 1]["edge"]
	shimmy_phase = 0.0
	_shimmy_direction_sign = dir_sign
	_shimmy_returning = false
	_ledge_transfer.clear_blocked_shimmy_direction()
	_ledge_travel_velocity = (shimmy_end_edge - shimmy_start_edge).slide(Vector3.UP).normalized() * config.ledge_shimmy_speed
	if juice:
		juice.play_sfx("Shimmy")
	_play_action("ShimmyR" if dir_sign > 0.0 else "ShimmyL", shimmy_step_duration)
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeShimmy"))
	return true


func _ledge_shimmy_path_distance(samples: Array[Dictionary]) -> float:
	var distance := 0.0
	for index in range(1, samples.size()):
		var previous_feet: Vector3 = samples[index - 1]["feet"]
		var next_feet: Vector3 = samples[index]["feet"]
		distance += previous_feet.distance_to(next_feet)
	return distance


func _trim_ledge_shimmy_path(samples: Array[Dictionary], max_distance: float) -> Array[Dictionary]:
	if samples.size() < 2 or max_distance <= 0.0 or _ledge_shimmy_path_distance(samples) <= max_distance:
		return samples.duplicate()

	var trimmed: Array[Dictionary] = [samples[0]]
	var travelled := 0.0
	for index in range(1, samples.size()):
		var previous: Dictionary = samples[index - 1]
		var next: Dictionary = samples[index]
		var previous_feet: Vector3 = previous["feet"]
		var next_feet: Vector3 = next["feet"]
		var segment_distance := previous_feet.distance_to(next_feet)
		if travelled + segment_distance >= max_distance:
			var previous_error := absf(max_distance - travelled)
			var next_error := absf(max_distance - travelled - segment_distance)
			if next_error < previous_error:
				trimmed.append(next)
			return trimmed
		trimmed.append(next)
		travelled += segment_distance
	return trimmed


func _sample_ledge_shimmy_path(
	space: PhysicsDirectSpaceState3D, dir_sign: float, step_dist: float
) -> Array[Dictionary]:
	var samples: Array[Dictionary] = [_make_ledge_shimmy_sample(
		ledge_support, ledge_edge_point, ledge_wall_normal, ledge_wall_normal,
		ledge_capsule_pad, global_position
	)]
	var exclude: Array[RID] = [get_rid()]
	var previous_edge := ledge_edge_point
	var previous_raw_normal := ledge_wall_normal
	var previous_smooth_normal := ledge_wall_normal
	var previous_feet := global_position
	var support := ledge_support
	var sample_count := maxi(2, ceili(step_dist / 0.04))
	var sample_step := step_dist / float(sample_count)
	var candidate_steps := _ledge_shimmy_sample_steps(sample_step)

	for _sample_index in sample_count:
		var tangent := -previous_raw_normal.cross(Vector3.UP).normalized() * dir_sign
		var best: Dictionary = {}
		for candidate_step: float in candidate_steps:
			var expected_edge := previous_edge + tangent * candidate_step
			best = _sample_ledge_shimmy_candidate(
				space, exclude, support, previous_edge, tangent, previous_raw_normal,
				previous_smooth_normal, previous_feet, expected_edge, candidate_step, sample_step
			)
			if not best.is_empty():
				break

		if best.is_empty():
			if samples.size() >= 2:
				return samples
			return []
		var edge: Vector3 = best["edge"]
		support = best["support"] as Node3D
		var raw_normal: Vector3 = best["raw_normal"]
		var smooth_normal: Vector3 = best["normal"]
		previous_feet = best["feet"]
		samples.append(_make_ledge_shimmy_sample(
		support, edge, raw_normal, smooth_normal, float(best["pad"]), previous_feet
		))
		previous_edge = edge
		previous_raw_normal = raw_normal
		previous_smooth_normal = smooth_normal

	return samples


func _ledge_shimmy_sample_steps(sample_step: float) -> Array[float]:
	var steps: Array[float] = []
	if sample_step <= MIN_LEDGE_SHIMMY_SAMPLE_STEP:
		steps.append(sample_step)
		return steps
	var candidate_step := sample_step
	while candidate_step > MIN_LEDGE_SHIMMY_SAMPLE_STEP:
		steps.append(candidate_step)
		candidate_step = maxf(candidate_step * 0.5, MIN_LEDGE_SHIMMY_SAMPLE_STEP)
	steps.append(MIN_LEDGE_SHIMMY_SAMPLE_STEP)
	return steps


func _sample_ledge_shimmy_candidate(
	space: PhysicsDirectSpaceState3D,
	exclude: Array[RID],
	support: Node3D,
	previous_edge: Vector3,
	tangent: Vector3,
	previous_raw_normal: Vector3,
	previous_smooth_normal: Vector3,
	previous_feet: Vector3,
	expected_edge: Vector3,
	candidate_step: float,
	nominal_step: float
) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	var shortened_step := candidate_step < nominal_step - 0.0001
	var max_horizontal_error := 0.16
	if shortened_step:
		max_horizontal_error = maxf(0.008, candidate_step * 1.5)
	var min_advance := maxf(candidate_step * 0.20, MIN_LEDGE_SHIMMY_SAMPLE_ADVANCE)
	for drop: float in [0.12, 0.18, 0.08, 0.22, 0.27, 0.32, 0.04]:
		var lower := expected_edge - Vector3.UP * drop
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			lower + previous_raw_normal * 0.40,
			lower - previous_raw_normal * 0.40,
			WORLD_MASK,
			exclude
		))
		if wall_hit.is_empty():
			continue
		var hit_support := wall_hit["collider"] as Node3D
		if not is_instance_valid(hit_support):
			continue

		var wall_normal: Vector3 = wall_hit["normal"]
		var raw_normal := wall_normal.slide(Vector3.UP).normalized()
		var wall_point: Vector3 = wall_hit["position"]
		var horizontal_error := (wall_point - expected_edge).slide(Vector3.UP).length()
		if absf(wall_normal.y) > 0.65 or horizontal_error > max_horizontal_error \
				or raw_normal.dot(previous_raw_normal) < 0.50:
			continue
		var advance := (wall_point - previous_edge).slide(Vector3.UP).dot(tangent)
		if advance < min_advance or (shortened_step and advance > candidate_step * 1.75):
			continue

		for inset: float in [0.10, 0.14, 0.18, 0.07]:
			var top_probe := Vector3(wall_point.x, expected_edge.y, wall_point.z) - raw_normal * inset
			var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				top_probe + Vector3.UP * 0.30,
				top_probe - Vector3.UP * 0.30,
				WORLD_MASK,
				exclude
			))
			if top_hit.is_empty() or top_hit["collider"] != hit_support \
					or (top_hit["normal"] as Vector3).y < 0.65:
				continue
			var edge := Vector3(wall_point.x, (top_hit["position"] as Vector3).y, wall_point.z)
			var height_delta := absf(edge.y - previous_edge.y)
			if height_delta > 0.10:
				continue
			if hit_support != support and not _ledge_support_transition_is_continuous(
				space, support, hit_support, previous_edge, edge, previous_raw_normal
			):
				continue

			var smooth_normal := previous_smooth_normal.slerp(raw_normal, 0.48).normalized()
			var base_score := horizontal_error + height_delta * 0.35 \
				+ absf(wall_normal.y) * 0.05 + absf(0.10 - inset) * 0.10 \
				+ absf(0.12 - drop) * 0.20
			for pad: float in [0.0, 0.025, 0.055, 0.085]:
				var score := base_score + pad * 0.65
				if score >= best_score:
					break
				var target_feet := _ledge_feet(edge + smooth_normal * pad, smooth_normal)
				if not traversal_segment_clear(previous_feet, target_feet):
					continue
				best_score = score
				best = {
					"edge": edge,
					"support": hit_support,
					"raw_normal": raw_normal,
					"normal": smooth_normal,
					"pad": pad,
					"feet": target_feet,
				}
				break
	return best


func _make_ledge_shimmy_sample(
	support: Node3D, edge: Vector3, raw_normal: Vector3, normal: Vector3,
	pad: float, feet: Vector3
) -> Dictionary:
	var sample := {
		"support": support,
		"edge": edge,
		"raw_normal": raw_normal,
		"normal": normal,
		"pad": pad,
		"feet": feet,
	}
	if is_instance_valid(support):
		sample["local_edge"] = support.to_local(edge)
		sample["local_raw_normal"] = (support.global_basis.inverse() * raw_normal).normalized()
		sample["local_normal"] = (support.global_basis.inverse() * normal).normalized()
	return sample


func _resolve_ledge_shimmy_sample(sample: Dictionary) -> Dictionary:
	var resolved := sample.duplicate()
	var support_ref: Variant = sample.get("support")
	if not is_instance_valid(support_ref):
		return {}
	var support := support_ref as Node3D
	var edge: Vector3 = support.to_global(sample.get("local_edge", sample["edge"]))
	var local_raw_normal: Vector3 = sample.get("local_raw_normal", sample["raw_normal"])
	var local_normal: Vector3 = sample.get("local_normal", sample["normal"])
	var raw_normal: Vector3 = (support.global_basis * local_raw_normal).slide(Vector3.UP).normalized()
	var normal: Vector3 = (support.global_basis * local_normal).slide(Vector3.UP).normalized()
	var pad := float(sample.get("pad", 0.0))
	resolved["edge"] = edge
	resolved["raw_normal"] = raw_normal
	resolved["normal"] = normal
	resolved["feet"] = _ledge_feet(edge + normal * pad, normal)
	return resolved


func _ledge_support_transition_is_continuous(
	space: PhysicsDirectSpaceState3D,
	from_support: Node3D,
	to_support: Node3D,
	from_edge: Vector3,
	to_edge: Vector3,
	expected_normal: Vector3
) -> bool:
	if from_support == to_support:
		return true
	if not is_instance_valid(from_support) or not is_instance_valid(to_support):
		return false
	var normal := expected_normal.slide(Vector3.UP).normalized()
	var planar_delta := (to_edge - from_edge).slide(Vector3.UP)
	if normal.is_zero_approx() or absf(to_edge.y - from_edge.y) > 0.10 \
			or planar_delta.length() > 0.12:
		return false
	var direction := planar_delta.normalized()
	var steps := maxi(2, ceili(planar_delta.length() / 0.005))
	var previous_feet := _ledge_feet(from_edge, normal)
	for step_index in range(1, steps + 1):
		var amount := float(step_index) / float(steps)
		var expected_edge := from_edge.lerp(to_edge, amount)
		var lower := expected_edge - Vector3.UP * 0.12
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			lower + normal * 0.40,
			lower - normal * 0.40,
			WORLD_MASK,
			[get_rid()]
		))
		if wall_hit.is_empty() and not direction.is_zero_approx():
			for nudge in [-0.002, 0.002]:
				var nudged := expected_edge + direction * float(nudge)
				var nudge_lower := nudged - Vector3.UP * 0.12
				wall_hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
					nudge_lower + normal * 0.40,
					nudge_lower - normal * 0.40,
					WORLD_MASK,
					[get_rid()]
				))
				if not wall_hit.is_empty():
					break
		if wall_hit.is_empty():
			return false
		var hit_support := wall_hit["collider"] as Node3D
		if hit_support != from_support and hit_support != to_support:
			return false
		var wall_normal: Vector3 = wall_hit["normal"]
		var raw_normal := wall_normal.slide(Vector3.UP).normalized()
		if absf(wall_normal.y) > 0.65 or raw_normal.dot(normal) < 0.97:
			return false
		var wall_point: Vector3 = wall_hit["position"]
		var top_hit: Dictionary = {}
		for inset: float in [0.10, 0.14, 0.18, 0.07]:
			var top_probe := Vector3(wall_point.x, expected_edge.y, wall_point.z) - raw_normal * inset
			var candidate_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				top_probe + Vector3.UP * 0.30,
				top_probe - Vector3.UP * 0.30,
				WORLD_MASK,
				[get_rid()]
			))
			if not candidate_top.is_empty() and candidate_top["collider"] == hit_support \
					and (candidate_top["normal"] as Vector3).y >= 0.65:
				top_hit = candidate_top
				break
		if top_hit.is_empty() \
				or absf((top_hit["position"] as Vector3).y - expected_edge.y) > 0.10:
			return false
		var sample_feet := _ledge_feet(
			Vector3(wall_point.x, (top_hit["position"] as Vector3).y, wall_point.z), raw_normal
		)
		if not traversal_segment_clear(previous_feet, sample_feet):
			return false
		previous_feet = sample_feet
	return true


func _update_ledge_shimmy(delta: float) -> void:
	var step_duration := maxf(shimmy_step_duration, 0.001)
	var move_in := chibi_input.move_vec if chibi_input != null else Vector2.ZERO
	if shimmy_phase >= 0.76 and move_in.length() > 0.25:
		_ledge_transfer.remember_direction(move_in)
	if not _shimmy_returning and _ledge_transfer.should_return_shimmy(
		shimmy_phase, move_in.x, _shimmy_direction_sign
	):
		_shimmy_returning = true
	if _shimmy_returning:
		shimmy_phase = maxf(0.0, shimmy_phase - delta / step_duration)
	else:
		shimmy_phase = minf(1.0, shimmy_phase + delta / step_duration)
	if anim_ctrl != null:
		anim_ctrl.set_traversal_phase(current_anim_label, minf(shimmy_phase, 0.999))
	var body_phase := shimmy_phase
	if not shimmy_path_is_curved:
		body_phase = clampf(inverse_lerp(0.3, 0.7, shimmy_phase), 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, body_phase)
	var sample_position := s * float(shimmy_path_samples.size() - 1)
	var sample_index := mini(floori(sample_position), shimmy_path_samples.size() - 2)
	var sample_weight := clampf(sample_position - float(sample_index), 0.0, 1.0)
	var from_sample := _resolve_ledge_shimmy_sample(shimmy_path_samples[sample_index])
	var to_sample := _resolve_ledge_shimmy_sample(shimmy_path_samples[sample_index + 1])
	if from_sample.is_empty() or to_sample.is_empty():
		_drop_ledge_traversal()
		return
	var from_support := from_sample["support"] as Node3D
	var to_support := to_sample["support"] as Node3D
	if from_support != to_support and not _ledge_support_transition_is_continuous(
		get_world_3d().direct_space_state, from_support, to_support,
		from_sample["edge"], to_sample["edge"], from_sample["raw_normal"]
	):
		var blocked_direction_sign := _shimmy_direction_sign
		if _settle_ledge_shimmy_after_block():
			_ledge_transfer.remember_blocked_shimmy_direction(blocked_direction_sign)
			return
		_drop_ledge_traversal()
		return
	var edge: Vector3 = (from_sample["edge"] as Vector3).lerp(to_sample["edge"], sample_weight)
	var normal: Vector3 = (from_sample["normal"] as Vector3).slerp(to_sample["normal"], sample_weight).normalized()
	var capsule_pad := lerpf(float(from_sample.get("pad", 0.0)), float(to_sample.get("pad", 0.0)), sample_weight)
	var target_feet: Vector3 = (from_sample["feet"] as Vector3).lerp(to_sample["feet"] as Vector3, sample_weight)
	var previous := global_position
	if not try_move_traversal(target_feet):
		var blocked_direction_sign := _shimmy_direction_sign
		if _settle_ledge_shimmy_after_block():
			_ledge_transfer.remember_blocked_shimmy_direction(blocked_direction_sign)
			return
		_drop_ledge_traversal()
		return
	var face := (-normal).normalized()
	rotation.y = atan2(-face.x, -face.z)
	if not _shimmy_returning or absf(move_in.x) >= 0.18:
		_remember_ledge_travel(previous, delta)
	ledge_support = from_support if sample_weight < 0.5 else to_support
	ledge_edge_point = edge
	ledge_wall_normal = normal
	ledge_capsule_pad = capsule_pad
	_capture_ledge_local_frame()
	if _shimmy_returning and shimmy_phase <= 0.0:
		var start_sample := _resolve_ledge_shimmy_sample(shimmy_path_samples[0])
		if start_sample.is_empty():
			_drop_ledge_traversal()
			return
		ledge_support = start_sample["support"]
		ledge_edge_point = start_sample["edge"]
		ledge_wall_normal = start_sample["normal"]
		ledge_capsule_pad = float(start_sample.get("pad", 0.0))
		_capture_ledge_local_frame()
		_shimmy_returning = false
		_shimmy_direction_sign = 0.0
		shimmy_path_samples.clear()
		_play_anim("LedgeHang")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))
		return
	if shimmy_phase >= 1.0:
		var end_sample := _resolve_ledge_shimmy_sample(
			shimmy_path_samples[shimmy_path_samples.size() - 1]
		)
		if end_sample.is_empty():
			_drop_ledge_traversal()
			return
		ledge_support = end_sample["support"]
		ledge_edge_point = end_sample["edge"]
		ledge_wall_normal = end_sample["normal"]
		ledge_capsule_pad = float(end_sample.get("pad", 0.0))
		_capture_ledge_local_frame()
		_play_anim("LedgeHang")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))


func _ledge_supports_current_edge(check_cap_height: bool = false) -> bool:
	if not is_instance_valid(ledge_support):
		return false
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	var expected_normal := ledge_wall_normal.normalized()
	for drop: float in [0.12, 0.18, 0.08, 0.22, 0.27, 0.32, 0.04]:
		var lower := ledge_edge_point - Vector3.UP * drop
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			lower + expected_normal * 0.40,
			lower - expected_normal * 0.40,
			WORLD_MASK,
			exclude
		))
		if wall_hit.is_empty() or wall_hit["collider"] != ledge_support:
			continue
		var wall_normal: Vector3 = wall_hit["normal"]
		var raw_normal := wall_normal.slide(Vector3.UP).normalized()
		if absf(wall_normal.y) > 0.65 or raw_normal.dot(expected_normal) < 0.35:
			continue
		var wall_point: Vector3 = wall_hit["position"]
		for inset: float in [0.10, 0.14, 0.18, 0.07]:
			var top_probe := Vector3(wall_point.x, ledge_edge_point.y, wall_point.z) - raw_normal * inset
			var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				top_probe + Vector3.UP * 0.30,
				top_probe - Vector3.UP * 0.30,
				WORLD_MASK,
				exclude
			))
			if top_hit.is_empty() or (top_hit["normal"] as Vector3).y < 0.65:
				continue
			if check_cap_height:
				# An adjacent cap can supply the lip while the wall owns its frame.
				var top_height: float = (top_hit["position"] as Vector3).y
				if absf(top_height - ledge_edge_point.y) <= 0.06:
					return true
			elif top_hit["collider"] == ledge_support:
				return true
	return false


func _settle_ledge_shimmy_after_block() -> bool:
	if not _ledge_supports_current_edge() or not traversal_segment_clear(global_position, global_position):
		return false
	var normal := ledge_wall_normal.normalized()
	var hang_edge := ledge_edge_point + normal * ledge_capsule_pad
	var hang_feet := _ledge_feet(hang_edge, normal)
	if not traversal_segment_clear(global_position, hang_feet) or not try_move_traversal(hang_feet):
		return false
	var face := (-normal).normalized()
	rotation.y = atan2(-face.x, -face.z)
	if pose_mod != null:
		pose_mod.settle_shimmy_grips()
	ledge_shimmy_cooldown = 0.30
	shimmy_phase = 0.0
	shimmy_path_samples.clear()
	_play_anim("LedgeHang")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))
	return true


func _try_start_ledge_corner(dir_sign: float) -> bool:
	var space := get_world_3d().direct_space_state
	var exc: Array[RID] = [get_rid()]
	var inward := (-ledge_wall_normal).normalized()
	var side := inward.cross(Vector3.UP).normalized() * dir_sign

	# Outer 90-degree corner probe: step past edge and trace back toward side face
	var around := ledge_edge_point + side * 0.34 + inward * 0.34
	var hit_side := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		around + side * 0.25 - Vector3.UP * 0.14,
		around - side * 0.45 - Vector3.UP * 0.14,
		WORLD_MASK, exc
	))
	if hit_side.is_empty():
		return false
	var new_wn: Vector3 = hit_side["normal"]
	var new_wn_xz := Vector3(new_wn.x, 0.0, new_wn.z).normalized()
	if absf(new_wn_xz.dot(ledge_wall_normal)) > 0.45:
		return false
	var sp: Vector3 = hit_side["position"]
	var top_xz := sp - new_wn_xz * 0.10
	var hit_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(top_xz.x, ledge_edge_point.y + 0.30, top_xz.z),
		Vector3(top_xz.x, ledge_edge_point.y - 0.30, top_xz.z),
		WORLD_MASK, exc
	))
	if hit_top.is_empty() or (hit_top["normal"] as Vector3).y < 0.65:
		return false

	_corner_new_edge = Vector3(sp.x, (hit_top["position"] as Vector3).y, sp.z)
	_corner_new_normal = new_wn_xz
	_corner_new_support = hit_side["collider"] as Node3D
	_corner_start_pos = global_position
	_corner_end_pos = _ledge_feet(_corner_new_edge, _corner_new_normal)
	var away_from_corner := (ledge_wall_normal + _corner_new_normal).normalized()
	_corner_ctrl_pos = _corner_start_pos.lerp(_corner_end_pos, 0.5) + away_from_corner * (config.capsule_radius * 2.2)
	_corner_start_yaw = rotation.y
	var end_face := (-_corner_new_normal).normalized()
	_corner_end_yaw = atan2(-end_face.x, -end_face.z)
	_corner_alpha = 0.0
	if not _traversal_path_clear(_ledge_corner_position):
		return false

	_ledge_travel_velocity = (_corner_ctrl_pos - _corner_start_pos).normalized() * config.ledge_shimmy_speed
	_ledge_transfer.clear_blocked_shimmy_direction()
	if juice:
		juice.play_sfx("Shimmy")
	_play_anim("CornerR" if dir_sign > 0.0 else "CornerL")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeCorner"))
	return true


func _update_ledge_corner(delta: float) -> void:
	_corner_alpha = minf(1.0, _corner_alpha + delta / config.ledge_corner_duration)
	var s := _corner_alpha * _corner_alpha * (3.0 - 2.0 * _corner_alpha)
	var previous := global_position
	if not try_move_traversal(_ledge_corner_position(_corner_alpha)):
		_drop_ledge_traversal()
		return
	_remember_ledge_travel(previous, delta)
	rotation.y = lerp_angle(_corner_start_yaw, _corner_end_yaw, s)
	if _corner_alpha >= 1.0:
		ledge_edge_point = _corner_new_edge
		ledge_wall_normal = _corner_new_normal
		ledge_support = _corner_new_support
		ledge_capsule_pad = 0.0
		_capture_ledge_local_frame()
		shimmy_path_is_curved = false
		corner_turn_cooldown = 0.16
		shimmy_phase = 0.0
		_shimmy_direction_sign = 0.0
		_shimmy_returning = false
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))


func _ledge_corner_position(phase: float) -> Vector3:
	return _quad_bezier(_corner_start_pos, _corner_ctrl_pos, _corner_end_pos, smoothstep(0.0, 1.0, phase))


func _remember_ledge_travel(previous: Vector3, delta: float) -> void:
	var travel := (global_position - previous).slide(Vector3.UP)
	# Keep the direction through the brief planted poses at each end of a step.
	if not travel.is_zero_approx():
		var speed := maxf(config.ledge_shimmy_speed, travel.length() / delta)
		_ledge_travel_velocity = travel.normalized() * speed


func _drop_ledge_traversal(exit_velocity: Vector3 = Vector3.DOWN) -> void:
	ledge_grab_cooldown = 0.42
	ledge_capsule_pad = 0.0
	_ledge_transfer.clear_blocked_shimmy_direction()
	_finish_traversal(exit_velocity)


func _arm_auto_traversal_regrab_suppression() -> void:
	_auto_traversal_regrab_suppressed = true


func _tick_auto_traversal_regrab_suppression() -> bool:
	if _auto_traversal_regrab_suppressed and is_on_floor():
		_auto_traversal_regrab_suppressed = false
	return _auto_traversal_regrab_suppressed


func get_contact_snapshot() -> ParkourContactSnapshot:
	if current_state == "LedgeTransfer" and _ledge_transfer.phase != ParkourLedgeTransfer.Phase.NONE:
		return _ledge_transfer.make_contact_snapshot()
	if current_state == "LedgeHang" and _ledge_catch_snapshot != null \
			and is_instance_valid(_ledge_catch_snapshot.destination_support):
		return _ledge_catch_snapshot
	if is_wall_climbing() and _wall_climb.has_method("get_contact_snapshot"):
		var wall_snapshot: Variant = _wall_climb.call("get_contact_snapshot")
		if wall_snapshot is ParkourContactSnapshot:
			return wall_snapshot as ParkourContactSnapshot
	var snapshot := ParkourContactSnapshot.new()
	if current_state not in ["LedgeHang", "LedgeShimmy", "LedgeCorner"]:
		return snapshot
	if not is_instance_valid(ledge_support):
		return snapshot
	snapshot.active = true
	snapshot.phase = &"hang"
	snapshot.source_support = ledge_support
	snapshot.destination_support = ledge_support
	snapshot.source_world_anchor = ledge_edge_point
	snapshot.destination_world_anchor = ledge_edge_point
	if _ledge_local_frame_valid:
		snapshot.source_local_anchor = _ledge_local_edge
		snapshot.destination_local_anchor = _ledge_local_edge
	if current_state == "LedgeShimmy":
		snapshot.phase = &"shimmy"
		snapshot.progress = shimmy_phase
		snapshot.destination_world_anchor = shimmy_end_edge
		snapshot.destination_local_anchor = ledge_support.to_local(shimmy_end_edge)
		snapshot.committed = not _shimmy_returning \
			and shimmy_phase >= ParkourContactSnapshot.SHIMMY_CATCH_PROGRESS
		snapshot.direction_world = -ledge_wall_normal.cross(Vector3.UP).normalized() * _shimmy_direction_sign
		var lead_side := 1 if _shimmy_direction_sign > 0.0 else 0
		snapshot.lead_limb = lead_side
		snapshot.support_side = 1 - lead_side
	elif current_state == "LedgeCorner":
		snapshot.phase = &"shimmy"
		snapshot.progress = _corner_alpha
		if is_instance_valid(_corner_new_support):
			snapshot.destination_support = _corner_new_support
		snapshot.destination_local_anchor = snapshot.destination_support.to_local(_corner_new_edge)
		snapshot.destination_world_anchor = _corner_new_edge
	return snapshot


func start_ledge_mantle() -> bool:
	_ledge_transfer.clear_blocked_shimmy_direction()
	return _try_ledge_mantle(ledge_edge_point, ledge_wall_normal, ledge_support)


func _try_ledge_mantle(edge: Vector3, normal: Vector3, grip_support: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	_mantle_start = global_position
	var hang_edge := edge
	if edge.distance_squared_to(ledge_edge_point) <= 0.000001:
		hang_edge += normal.normalized() * ledge_capsule_pad
	_mantle_hang = _ledge_feet(hang_edge, normal)
	for inset in [0.44, 0.32, 0.24, 0.16]:
		var landing_probe: Vector3 = edge - normal * inset
		var floor := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			landing_probe + Vector3.UP * 0.40, landing_probe - Vector3.UP * 0.08, WORLD_MASK, [get_rid()]
		))
		if floor.is_empty() or (floor["normal"] as Vector3).y < cos(floor_max_angle):
			continue
		_mantle_end = (floor["position"] as Vector3) + Vector3.UP * 0.025
		_mantle_lift = Vector3(_mantle_hang.x, _mantle_end.y, _mantle_hang.z)
		if not _traversal_path_clear(_mantle_position):
			continue
		ledge_edge_point = edge
		ledge_wall_normal = normal
		ledge_capsule_pad = 0.0
		var facing := -normal
		rotation.y = atan2(-facing.x, -facing.z)
		_capture_mantle_anchors(grip_support, floor.get("collider") as Node3D)
		_begin_mantle()
		return true
	return false


func _capture_mantle_anchors(grip_support: Node3D, landing_support: Node3D) -> void:
	_mantle_anchors = null
	if not adaptive_grounded_movement or not is_instance_valid(grip_support) \
			or not is_instance_valid(landing_support):
		return
	_mantle_anchors = MantleAnchors.new()
	_mantle_anchors.grip = grip_support
	_mantle_anchors.landing = landing_support
	_mantle_anchors.start_local = grip_support.to_local(_mantle_start)
	_mantle_anchors.hang_local = grip_support.to_local(_mantle_hang)
	_mantle_anchors.lift_local = grip_support.to_local(_mantle_lift)
	_mantle_anchors.edge_local = grip_support.to_local(ledge_edge_point)
	_mantle_anchors.normal_local = grip_support.global_basis.transposed() * ledge_wall_normal
	_mantle_anchors.landing_local = landing_support.to_local(_mantle_end)


class MantleAnchors:
	var grip: Node3D
	var landing: Node3D
	var start_local: Vector3
	var hang_local: Vector3
	var lift_local: Vector3
	var edge_local: Vector3
	var normal_local: Vector3
	var landing_local: Vector3


func _refresh_mantle_anchors() -> bool:
	if _mantle_anchors == null:
		return true
	var grip := _mantle_anchors.grip
	var landing := _mantle_anchors.landing
	if not is_instance_valid(grip) or not grip.is_inside_tree() \
			or not is_instance_valid(landing) or not landing.is_inside_tree():
		return false
	_mantle_start = grip.to_global(_mantle_anchors.start_local)
	_mantle_hang = grip.to_global(_mantle_anchors.hang_local)
	_mantle_end = landing.to_global(_mantle_anchors.landing_local)
	_mantle_lift = grip.to_global(_mantle_anchors.lift_local)
	_mantle_lift.y = _mantle_end.y
	ledge_edge_point = grip.to_global(_mantle_anchors.edge_local)
	var normal := grip.global_basis.inverse().transposed() * _mantle_anchors.normal_local
	ledge_wall_normal = normal.slide(Vector3.UP).normalized()
	if ledge_wall_normal.length_squared() < 0.5:
		return false
	if grip is AnimatableBody3D or landing is AnimatableBody3D:
		var query := PhysicsRayQueryParameters3D.create(
			_mantle_end + Vector3.UP * 0.08, _mantle_end - Vector3.UP * 0.10,
			WORLD_MASK, [get_rid()]
		)
		var floor := get_world_3d().direct_space_state.intersect_ray(query)
		if floor.get("collider") != landing \
				or (floor.get("normal", Vector3.ZERO) as Vector3).y < cos(floor_max_angle):
			return false
	rotation.y = atan2(ledge_wall_normal.x, ledge_wall_normal.z)
	return true


func _begin_mantle() -> void:
	mantle_alpha = 0.0
	_mantle_duration = clampf(lerpf(config.mantle_base_duration, config.mantle_base_duration * 0.85, flow_level), 0.25, 2.0)
	_mantle_clip_start = 0.0
	if adaptive_grounded_movement and anim_ctrl != null:
		var rise := maxf(0.0, _mantle_end.y - _mantle_start.y)
		var lift_amount := smoothstep(0.22, 0.72, rise)
		_mantle_duration *= lerpf(0.86, 1.15, lift_amount)
		_mantle_clip_start = lerpf(0.15, 0.02, lift_amount)
		anim_ctrl.set_adaptive_mantle_rise(rise)
	velocity = Vector3.ZERO
	add_flow_boost(config.ledge_flow_boost)
	if juice:
		juice.play_sfx("Mantle")
	if adaptive_grounded_movement and anim_ctrl != null and anim_ctrl.play_adaptive_traversal(
		&"mantle", _mantle_duration, 0.12, _mantle_clip_start
	):
		current_anim_label = "MantleUp"
	else:
		_play_action("MantleUp", _mantle_duration)
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"MantleUp"))


func _mantle_position(phase: float) -> Vector3:
	var lift_start := 0.0
	if not _wall_mantle_active and not _mantle_start.is_equal_approx(_mantle_hang):
		lift_start = 0.16
		if phase < lift_start:
			return _mantle_start.lerp(_mantle_hang, smoothstep(0.0, lift_start, phase))
	var start := _mantle_start if _wall_mantle_active else _mantle_hang
	if phase < 0.58:
		return start.lerp(_mantle_lift, smoothstep(lift_start, 0.58, phase))
	return _mantle_lift.lerp(_mantle_end, smoothstep(0.58, 1.0, phase))


func _update_mantle(delta: float) -> void:
	var phase := minf(1.0, mantle_alpha + delta / _mantle_duration)
	if not _refresh_mantle_anchors() or not try_move_traversal(_mantle_position(phase)):
		if not _try_recover_mantle_grip():
			_drop_ledge_traversal()
		return
	mantle_alpha = phase
	if anim_ctrl != null:
		anim_ctrl.set_traversal_phase("MantleUp", mantle_alpha)
		if adaptive_grounded_movement:
			var clip_phase := lerpf(_mantle_clip_start, 1.0, mantle_alpha)
			anim_ctrl.set_adaptive_traversal_phase(&"mantle", clip_phase)
	if mantle_alpha >= 1.0:
		_finish_traversal(Vector3.ZERO)


func _try_recover_mantle_grip() -> bool:
	if _mantle_anchors == null or mantle_alpha >= 0.20 or _wall_mantle_active \
			or not _refresh_ledge_local_frame() or not _ledge_supports_current_edge():
		return false
	var hang_offset := _mantle_hang - _ledge_feet(ledge_edge_point, ledge_wall_normal)
	var source_pad := maxf(0.0, hang_offset.dot(ledge_wall_normal))
	if not _try_move_to_ledge(ledge_edge_point, ledge_wall_normal, source_pad):
		return false
	ledge_capsule_pad = source_pad
	_play_anim("LedgeHang")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LedgeHang"))
	return true


func _finish_traversal(exit_velocity: Vector3) -> void:
	velocity = exit_velocity
	air_time = 0.0
	peak_fall_speed = 0.0
	was_falling = false
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


# ---------------------------------------------------------------------------
# WALL RUN & WALL KICK
# ---------------------------------------------------------------------------
func _try_start_wall_run(wish: Vector3) -> bool:
	if wall_run_cooldown > 0.0 or air_time <= 0.06 or air_time > config.wall_run_entry_window:
		return false
	if wish.length_squared() < config.wall_run_entry_min_input * config.wall_run_entry_min_input:
		return false
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	if horiz.length_squared() < config.wall_run_entry_min_speed * config.wall_run_entry_min_speed or velocity.y < -7.80:
		return false
	var horiz_dir := horiz.normalized()
	var space := get_world_3d().direct_space_state
	var exc: Array[RID] = [get_rid()]
	var center := get_capsule_center()
	var right := global_transform.basis.x.normalized()
	var fwd := (-global_transform.basis.z).normalized()
	var d := config.wall_run_entry_distance

	var probes := [
		[right, d],
		[(right + fwd * 0.6).normalized(), d + 0.08],
		[-right, d],
		[(-right + fwd * 0.6).normalized(), d + 0.08],
	]
	for p in probes:
		var dir: Vector3 = p[0]
		var dist: float = p[1]
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			center, center + dir * dist, WORLD_MASK, exc
		))
		if hit.is_empty():
			continue
		var wn: Vector3 = hit["normal"]
		if absf(wn.y) >= 0.28:
			continue
		var wn_xz := Vector3(wn.x, 0.0, wn.z).normalized()
		var wall_point: Vector3 = hit["position"]
		if (center - wall_point).dot(wn_xz) > d or absf(horiz_dir.dot(wn_xz)) >= 0.78:
			continue
		var tangent := Vector3.UP.cross(wn_xz).normalized()
		var along_speed := horiz.dot(tangent)
		if absf(along_speed) < config.wall_run_entry_min_speed:
			continue
		var run_dir := tangent * signf(along_speed)
		if wish.dot(run_dir) < config.wall_run_entry_min_input:
			continue
		# Confirm wall extends upward (+0.58 m)
		var hi_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			center + Vector3.UP * 0.58, center + Vector3.UP * 0.58 - wn_xz * (d + 0.16), WORLD_MASK, exc
		))
		if hi_hit.is_empty():
			continue

		# Wall is on Chibi's RIGHT if right_of_run.dot(-wn) > 0
		var run_right := run_dir.cross(Vector3.UP).normalized()
		var wall_on_right := 1.0 if run_right.dot(-wn_xz) > 0.0 else -1.0

		_wall_run_normal = wn_xz
		_wall_run_dir = run_dir
		_wall_run_side = wall_on_right
		_wall_run_timer = 0.0
		air_time = 0.0
		peak_fall_speed = 0.0
		coyote_timer = 0.0
		jump_buffer_timer = 0.0
		if camera_ctrl:
			camera_ctrl.target_roll_deg = config.wall_run_camera_roll_deg * wall_on_right
		add_flow_boost(0.10)
		_play_anim("WallRunR" if wall_on_right > 0.0 else "WallRunL")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"WallRun"))
		return true
	return false


func _update_wall_run(delta: float) -> void:
	_wall_run_timer += delta
	var speed := lerpf(config.wall_run_base_speed, config.wall_run_base_speed * 1.28, flow_level)
	var arc_y := lerpf(0.85, -1.15, clampf(_wall_run_timer / config.wall_run_max_duration, 0.0, 1.0))
	var move_y := chibi_input.move_vec.y if chibi_input else 0.0
	var space := get_world_3d().direct_space_state
	var center := get_capsule_center()
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		center, center - _wall_run_normal * config.wall_run_detect_distance, WORLD_MASK, [get_rid()]
	))
	if hit.is_empty() or _wall_run_timer >= config.wall_run_max_duration or move_y > 0.55:
		wall_run_cooldown = 0.28
		velocity = _wall_run_dir * speed + Vector3(0.0, arc_y, 0.0)
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
		return

	var hit_n: Vector3 = hit["normal"]
	if absf(hit_n.y) >= 0.28:
		wall_run_cooldown = 0.28
		velocity = _wall_run_dir * speed + Vector3(0.0, arc_y, 0.0)
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
		return

	var wn := Vector3(hit_n.x, 0.0, hit_n.z).normalized()
	var tangent := Vector3.UP.cross(wn).normalized()
	var run_dir := tangent * (1.0 if tangent.dot(_wall_run_dir) >= 0.0 else -1.0)
	_wall_run_normal = wn
	_wall_run_dir = run_dir

	# Keep the capsule clear of the wall and approach over several physics ticks.
	var hit_pt: Vector3 = hit["position"]
	var wall_distance := (global_position - hit_pt).dot(wn)
	var capsule := collision_shape.shape as CapsuleShape3D if collision_shape != null else null
	var clearance := (capsule.radius if capsule != null else config.capsule_radius) + maxf(safe_margin, 0.015)
	var approach := (clearance - wall_distance) * (1.0 - exp(-24.0 * delta)) / delta
	velocity = run_dir * speed + Vector3.UP * arc_y + wn * clampf(approach, -3.0, 3.0)
	move_and_slide()
	rotation.y = lerp_angle(rotation.y, atan2(-run_dir.x, -run_dir.z), 1.0 - exp(-16.0 * delta))
	add_flow_boost(0.24 * delta)
	if is_on_floor():
		wall_run_cooldown = 0.25
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


func _start_wall_kick() -> void:
	wall_run_cooldown = 0.16
	air_time = 0.0
	peak_fall_speed = 0.0
	var run_spd := lerpf(config.wall_run_base_speed, config.max_flow_speed, flow_level) * 0.94
	var kick_horiz := _wall_run_normal * config.wall_kick_side_force + _wall_run_dir * run_spd
	velocity = Vector3(kick_horiz.x, config.wall_kick_up_force, kick_horiz.z)
	add_flow_boost(config.wall_run_flow_boost)
	if juice:
		juice.trigger_squash(0.86, 1.18)
		juice.play_sfx("WallKick")
		juice.spawn_dust(get_capsule_center() - _wall_run_normal * 0.28)
		juice.spawn_flow_sparkle(get_capsule_center())
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	_wall_run_entry_armed = true
	var beat := &"wallrun_jump_r" if _wall_run_side > 0.0 else &"wallrun_jump_l"
	if not _play_adaptive_air_beat(beat, "WallKick", 0.42):
		_start_air_animation("WallKick", 0.42)


# ---------------------------------------------------------------------------
# SLIDE & LAND ROLL
# ---------------------------------------------------------------------------
func _start_slide() -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	_slide_dir = horiz.normalized() if horiz.length_squared() > 0.01 else (-global_transform.basis.z).normalized()
	_slide_speed = maxf(horiz.length() + 1.2, config.slide_boost_speed)
	_slide_timer = config.slide_duration
	_wind_field_slide_latched = _wind_field_inside
	_wind_slide_elapsed = 0.0
	_slide_dive_time = 0.0
	_set_capsule_slide(true)
	if pose_mod:
		pose_mod.slide_dive_active = true
		pose_mod.slide_dive_phase = 0.0
	add_flow_boost(config.slide_flow_boost)
	if juice:
		juice.trigger_squash(1.15, 0.85)
		juice.play_sfx("Slide")
		juice.spawn_dust(global_position)
	_play_action("Slide", 0.53)
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Slide"))


func _has_headroom() -> bool:
	var standing := PhysicsShapeQueryParameters3D.new()
	standing.shape = _standing_clearance
	standing.collision_mask = WORLD_MASK
	standing.exclude = [get_rid()]
	# A slight lift keeps the floor outside the check at a settled slide height.
	var center := global_position + Vector3.UP * (_standing_clearance.height * 0.5 + 0.025)
	standing.transform = Transform3D(Basis.IDENTITY, center)
	return get_world_3d().direct_space_state.intersect_shape(standing, 1).is_empty()


func _try_end_slide() -> void:
	if _has_headroom():
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


func _update_slide(delta: float) -> void:
	var wind_field_slide := _wind_field_slide_latched and _wind_field_inside
	var steer_x := chibi_input.move_vec.x if chibi_input else 0.0
	_slide_dir = _slide_dir.rotated(Vector3.UP, deg_to_rad(-steer_x * 65.0 * delta)).normalized()

	var space := get_world_3d().direct_space_state
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		global_position + Vector3(0.0, 0.25, 0.0),
		global_position - Vector3(0.0, 0.45, 0.0),
		WORLD_MASK, [get_rid()]
	))
	var floor_n := (floor_hit["normal"] as Vector3) if not floor_hit.is_empty() else Vector3.UP
	var slope_dot := _slide_dir.dot(floor_n)
	var downhill := slope_dot > 0.08
	if downhill:
		_slide_speed = clampf(_slide_speed + slope_dot * 5.4 * delta, 2.6, 8.2)
		if not wind_field_slide:
			_slide_timer = maxf(_slide_timer, 0.30)
	else:
		_slide_speed = clampf(_slide_speed - 3.2 * delta, 1.8, 8.2)
		if not wind_field_slide:
			_slide_timer -= delta

	var low_ceiling := not _has_headroom()
	if low_ceiling:
		_slide_speed = maxf(_slide_speed, 2.8)
	if wind_field_slide:
		_slide_speed = maxf(_slide_speed, WIND_SLIDE_MIN_SPEED)

	var slide_velocity := _slide_dir * _slide_speed
	if wind_field_slide:
		var flow_direction := _wind_flow_direction()
		if not flow_direction.is_zero_approx():
			var side_direction := flow_direction.cross(Vector3.UP).normalized()
			var target_speed := WIND_SLIDE_MIN_SPEED + WIND_SLIDE_CARRY_SPEED * _wind_gust_weight()
			var target_side_speed := _slide_dir.dot(side_direction) * target_speed * 0.65
			var downwind_target := flow_direction * target_speed + side_direction * target_side_speed
			var turn_weight := smoothstep(0.0, WIND_SLIDE_TURN_DURATION, _wind_slide_elapsed)
			slide_velocity = slide_velocity.lerp(downwind_target, turn_weight)
			_wind_slide_elapsed += delta
		slide_velocity = slide_velocity.limit_length(WIND_SLIDE_SPEED_LIMIT)
	velocity.x = slide_velocity.x
	velocity.z = slide_velocity.z
	velocity.y -= config.gravity * delta
	move_and_slide()

	var facing_direction := _slide_dir
	if wind_field_slide and slide_velocity.length_squared() > 0.25 * 0.25:
		facing_direction = slide_velocity.normalized()
	var target_yaw := atan2(-facing_direction.x, -facing_direction.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))

	# Dive arc progress (0.38s matching ChibiLedgeAnimInstance)
	_slide_dive_time += delta
	if pose_mod:
		pose_mod.slide_dive_phase = clampf(_slide_dive_time / 0.38, 0.0, 1.0)
		if _slide_dive_time >= 0.38:
			pose_mod.slide_dive_active = false

	if juice and juice.slide_dust_cooldown <= 0.0:
		juice.slide_dust_cooldown = 0.11
		juice.spawn_dust(global_position)

	if not is_on_floor():
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	elif not wind_field_slide and not low_ceiling and (_slide_timer <= 0.0 or _slide_speed <= 2.1):
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


func _start_land_roll() -> void:
	var horiz := Vector3(velocity.x, 0.0, velocity.z)
	_roll_dir = horiz.normalized() if horiz.length_squared() > 0.05 else (-global_transform.basis.z).normalized()
	_roll_timer = config.roll_duration
	roll_buffer_timer = 0.0
	add_flow_boost(config.roll_flow_boost)
	if juice:
		juice.trigger_squash(1.20, 0.78)
		juice.play_sfx("Roll")
		juice.spawn_dust(global_position)
	_play_action("LandRoll", config.roll_duration, 0.05)
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"LandRoll"))


func _update_land_roll(delta: float) -> void:
	_roll_timer -= delta
	velocity.x = _roll_dir.x * config.roll_speed
	velocity.z = _roll_dir.z * config.roll_speed
	velocity.y -= config.gravity * delta
	move_and_slide()
	if _roll_timer <= 0.0:
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


# ---------------------------------------------------------------------------
# INTERACTIVE STATIONS: TRAMPOLINE, POLE, BEAM, LINES, ROPE SWING
# ---------------------------------------------------------------------------
func capture_station_contact(
	opportunity: ParkourStationContact.Opportunity = ParkourStationContact.Opportunity.APPROACH,
	impact_velocity: float = 0.0,
	was_on_floor: bool = false,
	approach_direction: Vector3 = Vector3.ZERO,
	position: Vector3 = Vector3.INF,
	normal: Vector3 = Vector3.UP
) -> ParkourStationContact:
	var contact := ParkourStationContact.new(
		opportunity, global_position if position == Vector3.INF else position,
		normal, velocity, approach_direction, impact_velocity, was_on_floor
	)
	contact.actor_position = global_position
	contact.capsule_center = get_capsule_center()
	contact.actor_velocity = velocity
	contact.actor_forward = -global_basis.z.normalized()
	contact.capsule_radius = config.capsule_radius if config != null else 0.32
	contact.movement_mode = StringName(current_state)
	contact.physics_frame = Engine.get_physics_frames()
	return contact


func choose_station_offer(offers: Array[ParkourStationOffer]) -> ParkourStationOffer:
	var eligible: Array[ParkourStationOffer] = []
	var seen_source_modes: Dictionary[int, int] = {}
	for offer in offers:
		if offer == null or offer.contact == null or not is_instance_valid(offer.source) \
			or offer.source.is_queued_for_deletion() or not offer.target.is_finite():
			continue
		var source_id := offer.source.get_instance_id()
		var mode_bit := 1 << int(offer.mode)
		var seen_modes: int = int(seen_source_modes.get(source_id, 0))
		if (seen_modes & mode_bit) != 0:
			continue
		if evaluate_station_offer(offer).accepted:
			seen_source_modes[source_id] = seen_modes | mode_bit
			eligible.append(offer)
	return ParkourStationArbitrator.select_winner(eligible)


func evaluate_station_offer(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	if offer == null or not is_instance_valid(offer.source) or offer.contact == null \
		or offer.source.is_queued_for_deletion() or not is_instance_valid(offer.support) \
		or offer.support.is_queued_for_deletion():
		return ParkourStationEntryResult.reject(&"invalid_offer")
	if not offer.source.enabled or not offer.source.is_available() \
		or not offer.support.is_available():
		return ParkourStationEntryResult.reject(&"invalid_support")
	if offer.contact.physics_frame != Engine.get_physics_frames() \
		or offer.contact.movement_mode != StringName(current_state):
		return ParkourStationEntryResult.reject(&"stale_offer")
	if _last_station_entry_physics_frame == Engine.get_physics_frames():
		return ParkourStationEntryResult.reject(&"already_accepted")
	if current_state != "Locomotion":
		return ParkourStationEntryResult.reject(&"wrong_state")
	if not offer.source.accepts_contact(offer.contact):
		return ParkourStationEntryResult.reject(&"invalid_contact")

	match offer.mode:
		ParkourStationOffer.Mode.TRAMPOLINE:
			var support := offer.support as ParkourStationTrampolineSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if trampoline_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if offer.contact.was_on_floor or offer.contact.impact_velocity >= -0.1:
				return ParkourStationEntryResult.reject(&"wrong_contact")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.PERCH:
			var support := offer.support as ParkourStationPerchSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if pole_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if not offer.contact.was_on_floor and offer.contact.impact_velocity > 1.8:
				return ParkourStationEntryResult.reject(&"impact_too_fast")
			if velocity.y > 1.8:
				return ParkourStationEntryResult.reject(&"moving_up")
			var target := support.get_perch_attachment_world()
			if not traversal_segment_clear(global_position, target):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.BALANCE_BEAM, ParkourStationOffer.Mode.BALANCE_ROPE:
			var support := offer.support as ParkourStationBalanceSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if beam_cooldown > 0.0:
				return ParkourStationEntryResult.reject(&"cooldown")
			if velocity.y > 1.5 or support.get_balance_length() <= 0.0:
				return ParkourStationEntryResult.reject(&"wrong_contact")
			var progress := _balance_entry_progress(offer.mode, support, offer.contact.actor_position)
			var target := support.get_balance_feet_at(progress)
			if not traversal_segment_clear(global_position, target):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			var support := offer.support as ParkourStationLineSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if line_cooldown > 0.0 or support.is_line_occupied():
				return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
			var plan := support.make_line_entry_plan(offer.contact)
			if not plan.valid:
				return ParkourStationEntryResult.reject(&"invalid_contact")
			if global_position.distance_to(plan.target_feet) > 0.65 \
				or not traversal_segment_clear(global_position, plan.target_feet):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
		ParkourStationOffer.Mode.ROPE_SWING:
			var support := offer.support as ParkourStationSwingSupport
			if support == null:
				return ParkourStationEntryResult.reject(&"invalid_support")
			if swing_cooldown > 0.0 or support.is_swing_occupied():
				return ParkourStationEntryResult.reject(&"cooldown_or_occupied")
			var plan := support.make_swing_entry_plan(offer.contact)
			if not plan.valid or not traversal_segment_clear(global_position, plan.target_feet):
				return ParkourStationEntryResult.reject(&"blocked")
			return ParkourStationEntryResult.accept()
	return ParkourStationEntryResult.reject(&"invalid_mode")


func request_station_entry(offer: ParkourStationOffer) -> ParkourStationEntryResult:
	var decision := evaluate_station_offer(offer)
	if not decision.accepted:
		return decision
	var previous_accepted_frame := _last_station_entry_physics_frame
	_last_station_entry_physics_frame = Engine.get_physics_frames()
	if not _commit_station_offer(offer):
		_last_station_entry_physics_frame = previous_accepted_frame
		return ParkourStationEntryResult.reject(&"blocked")
	return ParkourStationEntryResult.accept()


func _commit_station_offer(offer: ParkourStationOffer) -> bool:
	match offer.mode:
		ParkourStationOffer.Mode.TRAMPOLINE:
			var support := offer.support as ParkourStationTrampolineSupport
			if not _commit_trampoline_bounce(support.get_base_bounce_velocity(), support.get_super_bounce_multiplier()):
				return false
			support.on_bounce_accepted()
			return true
		ParkourStationOffer.Mode.PERCH:
			return _commit_perch_entry(offer, offer.support as ParkourStationPerchSupport)
		ParkourStationOffer.Mode.BALANCE_BEAM, ParkourStationOffer.Mode.BALANCE_ROPE:
			return _commit_balance_entry(offer, offer.support as ParkourStationBalanceSupport)
		ParkourStationOffer.Mode.SLOTH_LINE, ParkourStationOffer.Mode.ZIP_LINE:
			return _commit_line_entry(offer, offer.support as ParkourStationLineSupport)
		ParkourStationOffer.Mode.ROPE_SWING:
			return _commit_swing_entry(offer, offer.support as ParkourStationSwingSupport)
	return false


func _balance_entry_progress(
	mode: ParkourStationOffer.Mode,
	support: ParkourStationBalanceSupport,
	position: Vector3
) -> float:
	var length := support.get_balance_length()
	if mode == ParkourStationOffer.Mode.BALANCE_BEAM:
		var margin := minf(0.15, length * 0.25)
		return clampf(support.get_balance_progress(position), margin, length - margin)
	return clampf(support.get_balance_progress(position), 0.08, length - 0.08)


func _commit_trampoline_bounce(base_velocity: float, super_multiplier: float) -> bool:
	_wall_run_entry_armed = false
	_clear_scarf_glide_phase(true, true)
	trampoline_cooldown = 0.25
	_jump_sequence = JumpSequence.NONE
	coyote_timer = 0.0
	last_trampoline_velocity = base_velocity
	last_trampoline_super_mult = super_multiplier
	var is_super := jump_buffer_timer > 0.0 or (chibi_input != null and chibi_input.jump_held)
	jump_buffer_timer = 0.0
	super_bounce_active = is_super
	super_bounce_grace_timer = 0.0 if is_super else 0.18
	velocity.y = base_velocity * (super_multiplier if is_super else 1.0)
	bounce_anim_timer = 0.72
	suppress_auto_roll = true
	add_flow_boost(0.18 if is_super else 0.10)
	if juice:
		juice.trigger_squash(0.84, 1.22)
		juice.play_sfx("Whee" if is_super else "Jump")
		if is_super:
			juice.spawn_super_bounce_wind(global_position)
		else:
			juice.spawn_dust(global_position)
	_play_anim("BounceAir")
	return true


func _commit_perch_entry(
	offer: ParkourStationOffer, support: ParkourStationPerchSupport
) -> bool:
	if support == null:
		return false
	var target := support.get_perch_attachment_world()
	if not try_move_traversal(target):
		return false
	_active_perch = support
	_pole_top_pos = target
	_pole_hold_time = 0.0
	velocity = Vector3.ZERO
	add_flow_boost(0.08)
	if juice:
		juice.trigger_squash(1.12, 0.88)
		juice.play_sfx("Land")
	_play_anim("PolePerch")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"PolePerch"))
	return true


func _commit_balance_entry(
	offer: ParkourStationOffer, support: ParkourStationBalanceSupport
) -> bool:
	if support == null:
		return false
	var progress := _balance_entry_progress(offer.mode, support, offer.contact.actor_position)
	var target := support.get_balance_feet_at(progress)
	if not try_move_traversal(target):
		return false
	_balance_support = support
	_beam_progress = progress
	_rope_previous_progress = progress
	_beam_direction = 1.0 if (-global_basis.z).dot(support.get_balance_axis_at(progress)) >= 0.0 else -1.0
	_beam_footing.reset(progress, _beam_direction, support.get_balance_length())
	_rope_guide_bend = null
	velocity = Vector3.ZERO
	_play_anim("BeamIdle")
	var target_id := ParkourMotionGraph.state_id(
		&"BalanceBeam" if offer.mode == ParkourStationOffer.Mode.BALANCE_BEAM else &"BalanceRope"
	)
	_request_motion_transition_to(target_id)
	return true


func _commit_line_entry(
	offer: ParkourStationOffer, support: ParkourStationLineSupport
) -> bool:
	if support == null:
		return false
	var plan := support.make_line_entry_plan(offer.contact)
	if not plan.valid or not traversal_segment_clear(global_position, plan.target_feet):
		return false
	_active_line = support
	_line_is_zip = offer.mode == ParkourStationOffer.Mode.ZIP_LINE
	_line_length = plan.length
	_line_distance = clampf(plan.progress * _line_length, 0.28, maxf(0.28, _line_length - 0.28))
	_line_time = 0.0
	_rope_climb_sfx_timer = 0.0
	var line_xz := Vector3(plan.direction.x, 0.0, plan.direction.z).normalized()
	var facing := Vector3(-global_transform.basis.z.x, 0.0, -global_transform.basis.z.z).normalized()
	_line_facing_sign = 1.0 if facing.dot(line_xz) >= 0.0 else -1.0
	_zip_min = plan.speed_limits.x
	_zip_max = plan.speed_limits.y
	_zip_speed = clampf(Vector2(velocity.x, velocity.z).length(), _zip_min, _zip_max)
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	velocity = Vector3.ZERO
	support.notify_rider_attach(clampf(_line_distance / _line_length, 0.0, 1.0))
	add_flow_boost(0.08)
	if juice:
		juice.trigger_squash(0.92, 1.10)
		juice.play_sfx("LedgeGrab")
	if _line_is_zip:
		_play_anim("ZipGlide")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"ZipLine"))
	else:
		_play_anim("RopeHang")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"RopeLine"))
	return true


func _commit_swing_entry(
	offer: ParkourStationOffer, support: ParkourStationSwingSupport
) -> bool:
	if support == null:
		return false
	var plan := support.make_swing_entry_plan(offer.contact)
	if not plan.valid or not traversal_segment_clear(global_position, plan.target_feet):
		return false
	_active_swing = support
	_swing_anchor = plan.anchor
	_swing_length = plan.length
	_swing_max_angle = plan.max_angle
	_swing_plane_fwd = plan.plane_forward
	_swing_angle = plan.angle
	_swing_pump_accel = plan.pump_accel
	_swing_launch_boost_up = plan.launch_boost_up
	_swing_time = 0.0
	_swing_entry_offset = plan.entry_offset
	_swing_ang_vel = plan.angular_velocity
	velocity = Vector3.ZERO
	support.set_swing_ridden(true)
	support.set_swing_ridden_pose(plan.connector, _swing_plane_fwd)
	add_flow_boost(0.10)
	if juice:
		juice.play_sfx("LedgeGrab")
	_play_anim("RopeSwing")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"RopeSwing"))
	return true


func _try_land_top_station(impact_velocity: float, was_on_floor: bool) -> bool:
	var offers: Array[ParkourStationOffer] = []
	for index in get_slide_collision_count():
		var collision := get_slide_collision(index)
		for contact_index in collision.get_collision_count():
			var normal := collision.get_normal(contact_index)
			if normal.dot(Vector3.UP) < cos(floor_max_angle):
				continue
			var collider := collision.get_collider(contact_index)
			var body := collider as PhysicsBody3D
			if not is_instance_valid(body) or not is_instance_valid(_station_registry):
				continue
			var capabilities := _station_registry.get_capabilities_for_body(body)
			if capabilities.is_empty():
				continue
			var station_contact := capture_station_contact(
				ParkourStationContact.Opportunity.LANDING,
				impact_velocity,
				was_on_floor,
				velocity.slide(Vector3.UP).normalized(),
				collision.get_position(contact_index),
				normal
			)
			station_contact.support_body = body
			station_contact.support_shape_index = collision.get_collider_shape_index(contact_index)
			for candidate in capabilities:
				var capability := candidate as ParkourStationCapability
				if not is_instance_valid(capability) or not capability.enabled \
					or not capability.is_available() or not capability.owns_support_contact(
						body, station_contact.support_shape_index
					):
					continue
				var offer := capability.make_landing_offer(station_contact)
				if offer != null:
					offers.append(offer)
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _try_mount_balance_rope_from_approach(
	wish: Vector3, impact_velocity: float, was_on_floor: bool
) -> bool:
	if wish.length_squared() < 0.16 or (not was_on_floor and impact_velocity > 1.5):
		return false
	if _station_registry == null:
		return false
	var contact := capture_station_contact(
		ParkourStationContact.Opportunity.ENDPOINT,
		impact_velocity,
		was_on_floor,
		Vector3(wish.x, 0.0, wish.z).normalized()
	)
	var offers: Array[ParkourStationOffer] = []
	for candidate in _station_registry.get_balance_endpoint_capabilities():
		var support := candidate as ParkourStationBalanceSupport
		if support == null or support.get_station_mode() != ParkourStationOffer.Mode.BALANCE_ROPE:
			continue
		for offer in support.make_endpoint_offers(contact):
			if offer != null:
				offers.append(offer)
	var winner := choose_station_offer(offers)
	return request_station_entry(winner).accepted if winner != null else false


func _update_pole_perch(delta: float) -> void:
	if not is_instance_valid(_active_perch) or not _active_perch.is_available():
		_active_perch = null
		_pole_hop_target = null
		pole_cooldown = 0.35
		suppress_auto_roll = true
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	_pole_hold_time += delta
	velocity = Vector3.ZERO
	var move_in := chibi_input.move_vec if chibi_input else Vector2.ZERO
	if move_in.length() > 0.25 and camera_ctrl != null:
		var aim := (camera_ctrl.get_right_xz() * move_in.x - camera_ctrl.get_forward_xz() * move_in.y).normalized()
		rotation.y = lerp_angle(rotation.y, atan2(-aim.x, -aim.z), 1.0 - exp(-10.0 * delta))


func _jump_or_hop_off_pole() -> void:
	var aim_dir := (-global_transform.basis.z).normalized()
	if chibi_input != null and chibi_input.move_vec.length() > 0.2 and camera_ctrl != null:
		aim_dir = (camera_ctrl.get_right_xz() * chibi_input.move_vec.x - camera_ctrl.get_forward_xz() * chibi_input.move_vec.y).normalized()

	var best_perch: ParkourStationPerchSupport
	if is_instance_valid(_active_perch) and _active_perch.is_available() \
		and _active_perch.can_hop_from():
		best_perch = _find_best_pole_target(aim_dir)
	if best_perch != null:
		_pole_hop_start = global_position
		_pole_hop_source = _active_perch
		_pole_hop_target = best_perch
		_pole_hop_end = best_perch.get_perch_attachment_world()
		_pole_hop_alpha = 0.0
		var dist := _pole_hop_start.distance_to(_pole_hop_end)
		_pole_hop_duration = clampf(dist / 7.2, 0.28, 0.65)
		_pole_hop_arc = clampf(dist * 0.22, 0.45, 1.10)
		var dir := (_pole_hop_end - _pole_hop_start)
		dir.y = 0.0
		if dir.length_squared() > 0.01:
			rotation.y = atan2(-dir.x, -dir.z)
		add_flow_boost(0.12)
		if juice:
			juice.trigger_squash(0.90, 1.15)
			juice.play_sfx("Jump")
		_play_action("JumpStart", _pole_hop_duration, 0.055)
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"PoleHop"))
	else:
		pole_cooldown = 0.35
		velocity = aim_dir * maxf(config.base_run_speed, 5.2) + Vector3(0.0, config.jump_velocity * 1.05, 0.0)
		if juice:
			juice.play_sfx("Jump")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
		_start_air_animation("JumpStart", JUMP_POSE_DURATION, 0.62)


func _find_best_pole_target(aim_dir: Vector3) -> ParkourStationPerchSupport:
	if _station_registry == null:
		return null
	var contact := capture_station_contact(
		ParkourStationContact.Opportunity.HOP_TARGET, 0.0, false, aim_dir
	)
	var offers: Array[ParkourStationOffer] = []
	for node in _station_registry.get_perch_hop_capabilities():
		var support := node as ParkourStationPerchSupport
		if support == null or not support.can_hop_to() or not support.is_available():
			continue
		var top := support.get_perch_attachment_world()
		var diff := top - _pole_top_pos
		var distance := diff.length()
		if distance < 0.8 or distance > 6.5:
			continue
		var horizontal := Vector3(diff.x, 0.0, diff.z).normalized()
		var alignment := aim_dir.dot(horizontal)
		if alignment < 0.45:
			continue
		var score := alignment * 3.0 - distance * 0.25
		var offer := support.make_hop_offer(contact, score)
		if offer == null:
			continue
		var arc := clampf(global_position.distance_to(top) * 0.22, 0.45, 1.10)
		if not _traversal_path_clear(_pole_hop_position.bind(global_position, top, arc)):
			continue
		offers.append(offer)
	var winner := ParkourStationArbitrator.select_winner(offers)
	return winner.support as ParkourStationPerchSupport if winner != null else null


func _pole_hop_position(phase: float, start: Vector3, finish: Vector3, arc: float) -> Vector3:
	return start.lerp(finish, phase) + Vector3.UP * (sin(PI * phase) * arc)


func _update_pole_hop(delta: float) -> void:
	if not is_instance_valid(_pole_hop_source) or not _pole_hop_source.is_available() \
		or not _pole_hop_source.can_hop_from() \
		or not is_instance_valid(_pole_hop_target) or not _pole_hop_target.is_available() \
		or not _pole_hop_target.can_hop_to():
		_active_perch = null
		_pole_hop_source = null
		_pole_hop_target = null
		pole_cooldown = 0.35
		suppress_auto_roll = true
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	_pole_hop_alpha = minf(1.0, _pole_hop_alpha + delta / maxf(0.15, _pole_hop_duration))
	if not try_move_traversal(_pole_hop_position(_pole_hop_alpha, _pole_hop_start, _pole_hop_end, _pole_hop_arc)):
		_active_perch = null
		_pole_hop_source = null
		_pole_hop_target = null
		pole_cooldown = 0.35
		_finish_traversal(Vector3.DOWN)
		return
	if _pole_hop_alpha >= 1.0:
		_pole_top_pos = _pole_hop_end
		_active_perch = _pole_hop_target
		_pole_hop_target = null
		_pole_hold_time = 0.0
		if juice:
			juice.trigger_squash(1.12, 0.88)
			juice.play_sfx("Land")
		_play_anim("PolePerch")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"PolePerch"))


func has_balance_footing() -> bool:
	return current_state in ["BalanceBeam", "BalanceRope"] and is_instance_valid(_balance_support) \
		and _balance_support.is_available()


func get_balance_foot_target(side: int) -> Transform3D:
	var foot := _beam_footing.foot_at(side, Engine.get_physics_interpolation_fraction())
	return _balance_support.get_balance_foot_surface(foot) if is_instance_valid(_balance_support) else Transform3D.IDENTITY


func _update_balance_rope(delta: float) -> void:
	if not is_instance_valid(_balance_support) or not _balance_support.is_available() \
		or _balance_support.get_balance_length() <= 0.0:
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	_rope_previous_progress = _beam_progress
	var move_input := chibi_input.move_vec if chibi_input else Vector2.ZERO
	var wish := Vector3.ZERO
	if move_input.length() > 0.1 and camera_ctrl != null:
		wish = camera_ctrl.get_right_xz() * move_input.x - camera_ctrl.get_forward_xz() * move_input.y
	var axis := _balance_support.get_balance_axis_at(_beam_progress)
	var along := wish.dot(axis)
	var bend := _balance_support.get_balance_bend_at(
		_beam_progress, _balance_support.get_balance_bend_exit_distance()
	)
	var bend_identity := bend.identity if bend != null else -1
	if bend_identity != _rope_guide_bend_identity:
		_rope_guide_bend = bend
		_rope_guide_bend_identity = bend_identity
		if bend != null:
			var entry := bend.start - 0.14 if _beam_direction > 0.0 else bend.end + 0.14
			_rope_guide_axis = _balance_support.get_balance_axis_at(entry)
	if bend != null:
		var guide := wish.dot(_rope_guide_axis)
		if absf(guide) >= absf(along):
			along = guide
	var speed := 0.0
	if absf(along) > 0.12:
		_beam_direction = signf(along)
		speed = clampf(along, -1.0, 1.0) * BALANCE_WALK_SPEED
	var face := axis * _beam_direction
	var yaw := atan2(-face.x, -face.z)
	var turn_angle := absf(angle_difference(rotation.y, yaw))
	if turn_angle > 0.65:
		if _beam_footing.prepare_turn(_beam_progress):
			rotation.y = rotate_toward(rotation.y, yaw, BALANCE_TURN_SPEED * delta)
		speed = 0.0
	else:
		rotation.y = rotate_toward(rotation.y, yaw, BALANCE_TURN_SPEED * delta)
	if _beam_footing.is_settling():
		speed = 0.0
	var balance_length := _balance_support.get_balance_length()
	var next := clampf(_beam_progress + speed * delta, 0.0, balance_length)
	if not is_zero_approx(speed) and try_move_traversal(_balance_support.get_balance_feet_at(next)):
		_beam_progress = next
	_beam_footing.advance(_rope_previous_progress, _beam_progress, delta)
	if not is_equal_approx(_beam_progress, _rope_previous_progress):
		if anim_ctrl != null:
			anim_ctrl.set_balance_walk_phase(_beam_footing.walk_phase(), current_anim_label != "BeamWalk")
		_play_anim("BeamWalk")
		if _beam_progress <= 0.001 or _beam_progress >= balance_length - 0.001:
			beam_cooldown = 0.35
			velocity = _balance_support.get_balance_axis_at(_beam_progress) * speed
			_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	else:
		_play_anim("BeamIdle")


func get_balance_rope_grip(side: int) -> Vector4:
	if current_state != "BalanceRope" or not is_instance_valid(_balance_support):
		return Vector4.ZERO
	var progress := lerpf(_rope_previous_progress, _beam_progress, Engine.get_physics_interpolation_fraction())
	return _balance_support.get_balance_grip(side, _rope_previous_progress, progress, _beam_direction)


func get_balance_rope_grip_normal(wrist: Vector3) -> Vector3:
	if not is_instance_valid(_balance_support):
		return global_basis.x
	return _balance_support.get_balance_grip_normal(wrist, _beam_progress)


func _update_balance_beam(delta: float) -> void:
	if not is_instance_valid(_balance_support) or not _balance_support.is_available() \
		or _balance_support.get_balance_length() <= 0.0:
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	var axis := _balance_support.get_balance_axis_at(_beam_progress)
	var move_in := chibi_input.move_vec if chibi_input else Vector2.ZERO
	var wish := Vector3.ZERO
	if move_in.length() > 0.1 and camera_ctrl != null:
		wish = camera_ctrl.get_right_xz() * move_in.x - camera_ctrl.get_forward_xz() * move_in.y
	var along := clampf(wish.dot(axis), -1.0, 1.0)
	var speed := 0.0
	if absf(along) > 0.12:
		_beam_direction = signf(along)
		speed = along * BALANCE_WALK_SPEED
	var face := axis * _beam_direction
	var yaw := atan2(-face.x, -face.z)
	var turn_angle := absf(angle_difference(rotation.y, yaw))
	if turn_angle > 0.01:
		# Give the swing foot time to settle, then turn over two fixed contacts.
		var ready := _beam_footing.prepare_turn(_beam_progress) if turn_angle > 0.65 else _beam_footing.is_settled()
		if ready:
			rotation.y = rotate_toward(rotation.y, yaw, BALANCE_TURN_SPEED * delta)
		speed = 0.0
	elif _beam_footing.is_settling():
		speed = 0.0

	var previous_progress := _beam_progress
	var balance_length := _balance_support.get_balance_length()
	var next_progress := clampf(_beam_progress + speed * delta, 0.0, balance_length)
	if not try_move_traversal(_balance_support.get_balance_feet_at(next_progress)):
		speed = 0.0
	else:
		_beam_progress = next_progress
	_beam_footing.advance(previous_progress, _beam_progress, delta)

	if not is_zero_approx(speed):
		if anim_ctrl != null:
			anim_ctrl.set_balance_walk_phase(_beam_footing.walk_phase(), current_anim_label != "BeamWalk")
		_play_anim("BeamWalk")
	else:
		_play_anim("BeamIdle")

	if not is_zero_approx(speed) and (_beam_progress <= 0.05 or _beam_progress >= balance_length - 0.05):
		beam_cooldown = 0.35
		velocity = axis * speed
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


func _jump_off_beam() -> void:
	beam_cooldown = 0.35
	var fwd := (-global_transform.basis.z).normalized()
	velocity = fwd * 3.8 + Vector3(0.0, config.jump_velocity, 0.0)
	if juice:
		juice.play_sfx("Jump")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	_start_air_animation("JumpStart", JUMP_POSE_DURATION, 0.62)


func _line_feet_at(line: ParkourStationLineSupport, progress: float, is_zip: bool) -> Vector3:
	return line.get_line_feet_at(progress, is_zip)


func _move_line_rider(progress: float, is_zip: bool, delta: float) -> bool:
	var target := _line_feet_at(_active_line, progress, is_zip)
	var settle_time := 0.08 if is_zip else 0.10
	if _line_time < settle_time:
		var settle_rate := 30.0 if is_zip else 24.0
		target = global_position.lerp(target, 1.0 - exp(-settle_rate * delta))
	if not try_move_traversal(target):
		_drop_from_parkour_line()
		velocity = Vector3.DOWN
		return false
	_active_line.set_rider_progress(progress)
	return true


func _update_rope_line(delta: float) -> void:
	if not is_instance_valid(_active_line) or not _active_line.is_available():
		_release_parkour_line()
		line_cooldown = 0.50
		suppress_auto_roll = true
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	var line_dir := _active_line.get_line_direction()
	var line_xz := Vector3(line_dir.x, 0.0, line_dir.z).normalized()
	var move_in := chibi_input.move_vec if chibi_input else Vector2.ZERO
	var wish := Vector3.ZERO
	if move_in.length() > 0.1 and camera_ctrl != null:
		wish = camera_ctrl.get_right_xz() * move_in.x - camera_ctrl.get_forward_xz() * move_in.y
	var along := clampf(wish.dot(line_xz), -1.0, 1.0)
	var step_dir := 1.0 if along > 0.22 else (-1.0 if along < -0.22 else 0.0)

	_line_time += delta
	_rope_climb_sfx_timer -= delta
	if step_dir != 0.0:
		_line_facing_sign = step_dir

	_line_distance = clampf(_line_distance + step_dir * 0.92 * delta, 0.0, _line_length)

	# End-of-line dismount launch (matches Unreal UpdateRopeLine at 0.24 m from ends)
	if _line_distance <= 0.24 or _line_distance >= _line_length - 0.24:
		var exit_sign := 1.0 if _line_distance >= _line_length - 0.24 else -1.0
		_release_parkour_line()
		suppress_auto_roll = true
		line_cooldown = 0.50
		velocity = line_xz * (exit_sign * 2.10) + Vector3(0.0, 2.30, 0.0)
		add_flow_boost(0.08)
		if juice:
			juice.play_sfx("Jump")
		_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
		_start_air_animation("RopeDrop", 0.28)
		return

	var t := clampf(_line_distance / _line_length, 0.0, 1.0)
	if not _move_line_rider(t, false, delta):
		return

	if absf(step_dir) > 0.5:
		_play_anim("RopeClimb")
		if _rope_climb_sfx_timer <= 0.0:
			_rope_climb_sfx_timer = 0.25
			if juice:
				juice.play_sfx("Shimmy")
	else:
		_play_anim("RopeHang")

	var face := line_xz * _line_facing_sign
	rotation.y = lerp_angle(rotation.y, atan2(-face.x, -face.z), 1.0 - exp(-18.0 * delta))


func _release_parkour_line() -> void:
	if is_instance_valid(_active_line):
		_active_line.notify_rider_release()
	_active_line = null


func _drop_from_parkour_line() -> void:
	var was_on_zipline := current_state == "ZipLine"
	var drop_velocity := Vector3.ZERO
	if was_on_zipline and is_instance_valid(_active_line):
		var line_dir := _active_line.get_line_direction()
		drop_velocity = Vector3(line_dir.x, 0.0, line_dir.z) * _zip_speed
	_release_parkour_line()
	line_cooldown = 0.50
	suppress_auto_roll = true
	velocity = drop_velocity
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	if was_on_zipline:
		_play_anim("FallLoop")
	else:
		_start_air_animation("RopeDrop", 0.28)


func _jump_off_rope_line() -> void:
	_release_parkour_line()
	line_cooldown = 0.45
	var fwd := (-global_transform.basis.z).normalized()
	velocity = fwd * 3.2 + Vector3(0.0, 2.8, 0.0)
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	_start_air_animation("RopeDrop", 0.28)


func _update_zip_line(delta: float) -> void:
	if not is_instance_valid(_active_line) or not _active_line.is_available():
		_release_parkour_line()
		line_cooldown = 0.50
		suppress_auto_roll = true
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	var line_dir := _active_line.get_line_direction()
	var line_xz := Vector3(line_dir.x, 0.0, line_dir.z).normalized()
	_line_time += delta
	_zip_speed = clampf(_zip_speed + 3.6 * delta, _zip_min, _zip_max)
	_line_distance += _zip_speed * delta
	var t := clampf(_line_distance / _line_length, 0.0, 1.0)
	if _line_distance >= _line_length - 0.36:
		_finish_zip_line(false)
		return
	if not _move_line_rider(t, true, delta):
		return
	rotation.y = lerp_angle(rotation.y, atan2(-line_xz.x, -line_xz.z), 1.0 - exp(-22.0 * delta))
	_play_anim("ZipGlide")


func _jump_off_zip_line() -> void:
	_finish_zip_line(true)


func _finish_zip_line(jumped_off: bool) -> void:
	var dir := (-global_transform.basis.z).normalized()
	if is_instance_valid(_active_line):
		var ld := _active_line.get_line_direction()
		dir = Vector3(ld.x, 0.0, ld.z).normalized()
	_release_parkour_line()
	line_cooldown = 0.50 if jumped_off else 0.55
	suppress_auto_roll = true
	# Exact Unreal JumpOffZipLine (0.85x + 4.40 m/s up) vs UpdateZipLine end dismount (0.72x + 1.90 m/s up)
	var fwd_mult := 0.85 if jumped_off else 0.72
	var up_vel := 4.40 if jumped_off else 1.90
	velocity = Vector3(dir.x * _zip_speed * fwd_mult, up_vel, dir.z * _zip_speed * fwd_mult)
	add_flow_boost(0.14 if jumped_off else 0.22)
	if juice:
		juice.trigger_squash(0.88 if jumped_off else 0.90, 1.18 if jumped_off else 1.14)
		juice.spawn_dust(global_position)
		juice.spawn_flow_sparkle(get_capsule_center())
		juice.play_sfx("Jump" if jumped_off else "Whee")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	_start_air_animation("JumpStart", JUMP_POSE_DURATION, 0.62)


func _update_rope_swing(delta: float) -> void:
	if not is_instance_valid(_active_swing) or not _active_swing.is_available():
		_release_rope_swing()
		_finish_traversal(Vector3.DOWN * 1.5)
		return
	var move_in := chibi_input.move_vec if chibi_input else Vector2.ZERO
	var cam_fwd := camera_ctrl.get_forward_xz() if camera_ctrl else _swing_plane_fwd
	var cam_right := camera_ctrl.get_right_xz() if camera_ctrl else _swing_plane_fwd.cross(Vector3.UP).normalized()
	var wish := cam_right * move_in.x - cam_fwd * move_in.y
	var pump_in := clampf(wish.dot(_swing_plane_fwd), -1.0, 1.0)
	var plane_right := _swing_plane_fwd.cross(Vector3.UP).normalized()
	var steer_in := clampf(wish.dot(plane_right), -1.0, 1.0)
	_swing_plane_fwd = _swing_plane_fwd.rotated(Vector3.UP, deg_to_rad(-steer_in * 55.0 * delta)).normalized()

	var res := ParkourSwingSolver.advance(
		delta, _swing_angle, _swing_ang_vel, _swing_length, pump_in, _swing_pump_accel, _swing_max_angle
	)
	_swing_angle = res.x
	_swing_ang_vel = res.y
	_swing_time += delta

	var rope_dir := _swing_plane_fwd * sin(_swing_angle) - Vector3.UP * cos(_swing_angle)
	var lean := _swing_angle + 0.42 + (pump_in * (0.14 if pump_in >= 0.0 else 0.07))
	var knot := _swing_anchor + rope_dir * _swing_length
	var entering := _swing_time < 0.08
	if entering:
		knot += _swing_entry_offset * (1.0 - smoothstep(0.0, 0.08, _swing_time))
	var target_feet := ParkourSwingSolver.feet_at(_swing_plane_fwd, knot, lean)
	if entering:
		target_feet = global_position.lerp(target_feet, 1.0 - exp(-32.0 * delta))
	if not try_move_traversal(target_feet):
		_release_rope_swing()
		_finish_traversal(Vector3.DOWN)
		return
	rotation.y = lerp_angle(rotation.y, atan2(-_swing_plane_fwd.x, -_swing_plane_fwd.z), 1.0 - exp(-24.0 * delta))
	if visual_pivot != null:
		visual_pivot.rotation = Vector3(lean, 0.0, 0.0)

	if pump_in > 0.25:
		_play_anim("RopeSwingFwd")
	elif pump_in < -0.25:
		_play_anim("RopeSwingBack")
	else:
		_play_anim("RopeSwing")

	_active_swing.set_swing_ridden_pose(knot, _swing_plane_fwd)
func get_rope_swing_grip_weight() -> float:
	return smoothstep(0.03, 0.13, _swing_time) if current_state == "RopeSwing" else 0.0


func get_rope_swing_pump_sample() -> Vector2:
	if current_state != "RopeSwing":
		return Vector2.ZERO
	var angle_unit := clampf(_swing_angle / maxf(_swing_max_angle, 0.1), -1.0, 1.0)
	var natural_frequency := sqrt(9.8 / maxf(_swing_length, 0.8))
	var peak_speed := maxf(0.35, natural_frequency * maxf(_swing_max_angle, 0.25))
	var speed_unit := clampf(_swing_ang_vel / peak_speed, -1.0, 1.0)
	return Vector2(angle_unit, speed_unit)


func get_rope_swing_hand_target(side: int) -> Vector3:
	if not is_instance_valid(_active_swing):
		return Vector3.INF
	return _active_swing.get_swing_hand_grip_world(side)


func get_rope_swing_backflip_progress() -> float:
	if not _rope_swing_backflip_active:
		return -1.0
	return clampf(_rope_swing_backflip_elapsed / ROPE_SWING_BACKFLIP_DURATION, 0.0, 1.0)


func _release_rope_swing() -> void:
	if is_instance_valid(_active_swing):
		_active_swing.set_swing_ridden(false)
	_active_swing = null
	swing_cooldown = 0.45
	suppress_auto_roll = true


func _jump_off_rope_swing() -> void:
	var has_forward_input := _has_rope_swing_forward_input()
	var do_backflip := has_forward_input and _is_rope_swing_backflip_release_eligible()
	var do_jump_boost := has_forward_input and _is_rope_swing_low_jump_release()
	_rope_swing_drop_air_control_locked = not do_backflip and not do_jump_boost
	var release_pose := visual_pivot.transform if do_backflip and visual_pivot != null else _visual_rest_transform
	_release_rope_swing()
	var tangent := _swing_plane_fwd * cos(_swing_angle) + Vector3.UP * sin(_swing_angle)
	var lin_vel := tangent * (_swing_ang_vel * _swing_length)
	velocity = lin_vel
	if do_jump_boost:
		velocity.y += _swing_launch_boost_up
	elif _rope_swing_drop_air_control_locked:
		velocity.y = minf(velocity.y, 0.0)
	if juice:
		juice.play_sfx("Whee")
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	if do_backflip:
		_start_rope_swing_backflip(release_pose)
	elif do_jump_boost:
		_start_air_animation("JumpStart", JUMP_POSE_DURATION, 0.62)


func _has_rope_swing_forward_input() -> bool:
	return chibi_input != null \
		and chibi_input.move_vec.y < -ROPE_SWING_FORWARD_INPUT_DEADZONE


func _is_rope_swing_low_jump_release() -> bool:
	var full_arc := ParkourSwingSolver.maximum_arc(_swing_max_angle)
	if absf(_swing_angle) >= full_arc * ROPE_SWING_BACKFLIP_ARC_RATIO:
		return false
	var rising_away_from_bottom := _swing_angle * _swing_ang_vel > 0.0
	var near_bottom_touch_release := absf(_swing_angle) < deg_to_rad(10.0)
	return rising_away_from_bottom or near_bottom_touch_release


func _is_rope_swing_backflip_release_eligible() -> bool:
	var full_arc := ParkourSwingSolver.maximum_arc(_swing_max_angle)
	var arc_ratio := absf(_swing_angle) / maxf(full_arc, 0.1)
	if arc_ratio < ROPE_SWING_BACKFLIP_ARC_RATIO \
		or arc_ratio >= ROPE_SWING_BACKFLIP_ARC_MAX_RATIO:
		return false
	var angular_speed := absf(_swing_ang_vel)
	var rising_away_from_bottom := _swing_angle * _swing_ang_vel > 0.0
	return rising_away_from_bottom \
		and angular_speed >= ROPE_SWING_BACKFLIP_RISING_MIN_ANGULAR_SPEED \
		and angular_speed <= ROPE_SWING_BACKFLIP_RISING_MAX_ANGULAR_SPEED


func _start_rope_swing_backflip(release_pose: Transform3D) -> void:
	if visual_pivot == null:
		return
	_rope_swing_backflip_active = true
	_rope_swing_backflip_elapsed = 0.0
	_rope_swing_backflip_landing_pending = true
	_rope_swing_backflip_landing_time_left = ROPE_SWING_BACKFLIP_LANDING_WINDOW
	var release_rotation := (_visual_rest_transform.basis.inverse() * release_pose.basis).orthonormalized()
	_rope_swing_backflip_release_pitch = atan2(release_rotation.y.z, release_rotation.y.y)
	var turn_direction := -1.0 if _swing_ang_vel < 0.0 else 1.0
	_rope_swing_backflip_target_pitch = turn_direction * TAU
	var remaining_turn := absf(_rope_swing_backflip_target_pitch - _rope_swing_backflip_release_pitch)
	_rope_swing_backflip_initial_turn_slope = clampf(
		0.60 * absf(_swing_ang_vel) * ROPE_SWING_BACKFLIP_DURATION / maxf(remaining_turn, 0.1),
		0.0,
		ROPE_SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE
	)
	var center := Vector3.UP * config.capsule_height * 0.5
	_rope_swing_backflip_start_center = release_pose * center
	_set_rope_swing_backflip_pose(0.0)


func _update_rope_swing_backflip(delta: float) -> void:
	if not _rope_swing_backflip_active:
		return
	if current_state != "Locomotion" or visual_pivot == null:
		_clear_rope_swing_backflip()
		return
	if is_on_floor():
		_clear_rope_swing_backflip(false)
		return
	_rope_swing_backflip_elapsed += delta
	var progress := get_rope_swing_backflip_progress()
	_set_rope_swing_backflip_pose(progress)
	if progress >= 1.0:
		_clear_rope_swing_backflip(false)
		# A full airborne turn counts as the first jump in the sequence.
		_jump_sequence = JumpSequence.FIRST_JUMP


func _set_rope_swing_backflip_pose(progress: float) -> void:
	var t := clampf(progress, 0.0, 1.0)
	var angle := lerpf(
		_rope_swing_backflip_release_pitch,
		_rope_swing_backflip_target_pitch,
		_rope_swing_backflip_turn_progress(t, _rope_swing_backflip_initial_turn_slope)
	)
	var flip_basis := _visual_rest_transform.basis * Basis(Vector3.RIGHT, angle)
	var center := Vector3.UP * config.capsule_height * 0.5
	var rest_center := _visual_rest_transform * center
	var turn_center := _rope_swing_backflip_start_center.lerp(rest_center, smoothstep(0.0, 1.0, t))
	visual_pivot.transform = Transform3D(flip_basis, turn_center - flip_basis * center)


static func _rope_swing_backflip_turn_progress(progress: float, initial_slope: float = 0.0) -> float:
	var t := clampf(progress, 0.0, 1.0)
	# Carry a little release pitch rate into a fast main turn and a slow upright finish.
	var front_loaded := 1.0 - pow(1.0 - t, 5.0) * (1.0 + 5.0 * t)
	return clampf(
		front_loaded + clampf(initial_slope, 0.0, ROPE_SWING_BACKFLIP_MAX_INITIAL_TURN_SLOPE) \
		* t * pow(1.0 - t, 5.0),
		0.0,
		1.0
	)


func _clear_rope_swing_backflip(clear_landing_pending: bool = true) -> void:
	_rope_swing_backflip_active = false
	_rope_swing_backflip_elapsed = 0.0
	_rope_swing_backflip_release_pitch = 0.0
	_rope_swing_backflip_target_pitch = 0.0
	_rope_swing_backflip_initial_turn_slope = 0.0
	_rope_swing_backflip_start_center = Vector3.ZERO
	if visual_pivot != null:
		visual_pivot.transform = _visual_rest_transform
	if clear_landing_pending:
		_rope_swing_backflip_landing_pending = false
		_rope_swing_backflip_landing_time_left = 0.0


# ---------------------------------------------------------------------------
# DYNAMIC WALL CLIMBING
# ---------------------------------------------------------------------------
func is_wall_climbing() -> bool:
	return _wall_climb.phase != WallClimbMotion.Phase.IDLE


func _landed_on_climbing_lip() -> bool:
	for index in get_slide_collision_count():
		var hit := get_slide_collision(index)
		if hit.get_normal().y > 0.65 and WallClimbGeometry.owns_collider(hit.get_collider()):
			return true
	return false


func _try_mount_wall(
	direction: Vector3, manual: bool, grounded_approach: bool = false,
	manual_drop_recatch: bool = false
) -> bool:
	if not manual and not manual_drop_recatch and _auto_traversal_regrab_suppressed:
		return false
	if (not manual_drop_recatch and _wall_climb_cooldown > 0.0) or pose_mod == null:
		return false
	if not manual_drop_recatch and not manual and _wall_climb_probe_timer > 0.0:
		return false
	_wall_climb_probe_timer = 0.05
	if _wall_climb_rig != pose_mod:
		var offsets := pose_mod.get_wall_climb_limb_offsets()
		var lengths := pose_mod.get_wall_climb_limb_lengths()
		if offsets.size() != 4 or lengths.size() != 4:
			return false
		_wall_climb.setup(self, collision_shape, offsets, lengths, ChibiPoseModifier.WALL_CLIMB_BODY_INSET)
		_wall_climb_rig = pose_mod
	var maximum_hand_height := _manual_drop_max_target_height() if manual_drop_recatch else INF
	if not _wall_climb.try_attach(
		direction, manual, grounded_approach, maximum_hand_height, adaptive_grounded_movement
	):
		return false
	_set_world_collision(true)
	velocity = Vector3.ZERO
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	super_bounce_grace_timer = 0.0
	_air_wall_approach = Vector3.ZERO
	if anim_ctrl != null:
		anim_ctrl.set_locomotion_gait(0.0, config, 0.2)
	var normal: Vector3 = _wall_climb.frame.z
	if camera_ctrl != null:
		camera_ctrl.set_climbing_camera(true, normal, 17.0)
	_request_motion_transition_to(
		ParkourMotionGraph.state_id(&"Climbing"), [&"to_climb_wall"]
	)
	return true


func _update_wall_climb(delta: float) -> void:
	var raw_move := chibi_input.move_vec if chibi_input != null else Vector2.ZERO
	var move := raw_move
	var lateral_gap_flight := _wall_climb.is_lateral_gap_flight()
	var opposite_held := lateral_gap_flight and _wall_climb.is_lateral_gap_opposite_input(raw_move)
	var opposite_pressed := opposite_held and not _wall_lateral_gap_opposite_was_held
	if lateral_gap_flight and opposite_pressed \
			and _wall_climb.request_lateral_gap_opposite_catch(raw_move):
		_wall_lateral_gap_one_hand_request_sign = signf(raw_move.x)
	_wall_lateral_gap_opposite_was_held = opposite_held
	if not lateral_gap_flight:
		_wall_lateral_gap_opposite_was_held = false
		_wall_lateral_gap_one_hand_request_sign = 0.0
	if not is_zero_approx(_wall_lateral_gap_one_hand_horizontal_release_sign):
		if absf(raw_move.x) <= WallClimbMotion.MIN_DIRECTION \
				or signf(raw_move.x) != _wall_lateral_gap_one_hand_horizontal_release_sign:
			_wall_lateral_gap_one_hand_horizontal_release_sign = 0.0
		else:
			move.x = 0.0
	var settling_two_handed := _wall_climb.get_lateral_gap_catch_hand_count() == 2
	if settling_two_handed:
		move.x = 0.0
	var before := _wall_climb.phase
	var upward_jump_pressed := chibi_input != null and chibi_input.jump_just_pressed \
		and _has_upward_climb_input(move) and not settling_two_handed
	if before == WallClimbMotion.Phase.HOLD:
		if move.y > 0.65 or (move.y < -WallClimbMotion.MIN_DIRECTION and not upward_jump_pressed):
			move.y = 0.0
	var climbing_up := upward_jump_pressed
	if before == WallClimbMotion.Phase.HOLD and climbing_up \
		and _try_start_wall_mantle(_wall_climb.has_route_profile()):
		return
	var wall_normal_before: Vector3 = _wall_climb.frame.z
	var previous_contacts := _wall_climb.contacts
	var result := _wall_climb.tick(move, delta, _wall_jump_buffer <= 0.0)
	if _wall_climb.phase != WallClimbMotion.Phase.HOLD \
			or absf(move.y) > WallClimbMotion.MIN_DIRECTION:
		_wall_lateral_gap_intent_pending = false
	elif absf(move.x) > WallClimbMotion.MIN_DIRECTION:
		_wall_lateral_gap_intent_pending = _wall_climb.has_route_profile()
	if result == WallClimbMotion.Result.FALL:
		if _wall_climb.did_lateral_gap_miss():
			_arm_auto_traversal_regrab_suppression()
		_drop_from_wall(_wall_climb.outward_velocity)
		return
	if before != WallClimbMotion.Phase.JUMP and _wall_climb.phase == WallClimbMotion.Phase.JUMP:
		_wall_upward_leap = climbing_up
		_play_wall_climb_jump_pose()
	if before != WallClimbMotion.Phase.CORNER and _wall_climb.phase == WallClimbMotion.Phase.CORNER:
		if juice != null and _wall_climb.has_route_profile():
			juice.play_tower_foley("TowerCloth", global_position + Vector3.UP * 0.8, -19.0)
	var normal := _wall_climb.get_presentation_normal()
	var turning_corner := before == WallClimbMotion.Phase.CORNER or _wall_climb.phase == WallClimbMotion.Phase.CORNER
	if camera_ctrl != null and (turning_corner or wall_normal_before.dot(normal) < 0.999):
		camera_ctrl.set_climbing_camera(true, normal, 17.0)
	var facing_yaw := atan2(normal.x, normal.z)
	rotation.y = facing_yaw if turning_corner else lerp_angle(rotation.y, facing_yaw, 1.0 - exp(-20.0 * delta))
	velocity = _wall_climb.outward_velocity
	if pose_mod != null:
		_wall_climb.present(pose_mod)
	if adaptive_grounded_movement and anim_ctrl != null:
		_update_adaptive_wall_animation()
	if result == WallClimbMotion.Result.CAUGHT:
		if _wall_climb.get_lateral_gap_catch_hand_count() == 1 \
				and not is_zero_approx(_wall_lateral_gap_one_hand_request_sign) \
				and signf(raw_move.x) == _wall_lateral_gap_one_hand_request_sign:
			_wall_lateral_gap_one_hand_horizontal_release_sign = _wall_lateral_gap_one_hand_request_sign
		_wall_lateral_gap_one_hand_request_sign = 0.0
		if juice != null:
			if _wall_climb.has_route_profile() or adaptive_grounded_movement:
				_play_climb_contact_foley(before, previous_contacts)
			else:
				juice.play_sfx("LedgeGrab", 0.03)
		var caught_upward_leap := before == WallClimbMotion.Phase.JUMP and _wall_upward_leap
		_wall_upward_leap = false
		if (climbing_up or caught_upward_leap) \
			and _try_start_wall_mantle(_wall_climb.has_route_profile()):
			return
		if _wall_jump_buffer > 0.0:
			_begin_wall_climb_jump(_wall_jump_direction)


func _update_adaptive_wall_animation() -> void:
	var beat: StringName
	var duration := 0.0
	var contact := _wall_climb.get_contact_snapshot()
	match _wall_climb.phase:
		WallClimbMotion.Phase.ATTACH:
			beat = &"climb_enter"
			duration = 0.22
		WallClimbMotion.Phase.HOLD:
			beat = &"climb_idle"
		WallClimbMotion.Phase.REACH, WallClimbMotion.Phase.CORNER:
			var direction := contact.direction_world
			var lateral := direction.dot(_wall_climb.frame.x)
			var vertical := direction.dot(_wall_climb.frame.y)
			if absf(lateral) > absf(vertical):
				beat = &"climb_right" if lateral > 0.0 else &"climb_left"
			else:
				beat = &"climb_up" if vertical >= 0.0 else &"climb_down"
		_:
			_adaptive_wall_beat = &""
			return
	var start_phase := 0.70 if beat == &"climb_enter" else 0.0
	if beat != _adaptive_wall_beat and anim_ctrl.play_adaptive_traversal(beat, duration, 0.10, start_phase):
		_adaptive_wall_beat = beat
	anim_ctrl.set_adaptive_traversal_phase(beat, contact.progress)


func _play_climb_contact_foley(phase: int, previous_contacts: Array[Dictionary]) -> void:
	var light_catch := phase == WallClimbMotion.Phase.REACH or phase == WallClimbMotion.Phase.CORNER
	juice.play_tower_foley("Shimmy" if light_catch else "LedgeGrab", _wall_climb._hand_center(), -7.0)
	# The completed stance can keep an old shoe planted or leave it free.
	for limb in range(2, 4):
		var contact := _wall_climb.contacts[limb]
		if contact.is_empty():
			continue
		var point: Vector3 = contact["point"]
		var previous := previous_contacts[limb]
		var same_plant := not previous.is_empty() and point.distance_squared_to(previous["point"]) <= 0.0009
		if adaptive_grounded_movement and not previous.is_empty() and contact.get("collider") == previous.get("collider"):
			var local_point: Vector3 = contact["collider_local_point"]
			same_plant = local_point.distance_squared_to(previous["collider_local_point"]) <= 0.0009
		if not same_plant:
			juice.play_tower_foley("Step2", point, -13.0)
			break


func _request_wall_climb_jump() -> void:
	var direction := chibi_input.move_vec if chibi_input != null else Vector2.ZERO
	if _wall_climb.is_lateral_gap_flight():
		_wall_climb.request_lateral_gap_two_hand_catch(direction)
		_wall_lateral_gap_intent_pending = false
		return
	var upward_request := _has_upward_climb_input(direction)
	if not upward_request and (_wall_climb.has_pending_lateral_gap() \
			or _wall_lateral_gap_intent_pending):
		if _wall_climb.has_pending_lateral_gap() \
				and _wall_climb.try_start_pending_lateral_gap():
			_wall_lateral_gap_intent_pending = false
			_wall_upward_leap = false
			_play_wall_climb_jump_pose()
		return
	if _wall_climb.phase == WallClimbMotion.Phase.ATTACH or _wall_climb.phase == WallClimbMotion.Phase.REACH or _wall_climb.phase == WallClimbMotion.Phase.CORNER:
		_wall_jump_buffer = 0.20
		_wall_jump_direction = direction
		return
	_begin_wall_climb_jump(direction)


func _begin_wall_climb_jump(direction: Vector2) -> void:
	_wall_jump_buffer = 0.0
	if direction.length() <= WallClimbMotion.MIN_DIRECTION:
		return
	var climbing_up := _has_upward_climb_input(direction)
	if climbing_up:
		_wall_lateral_gap_intent_pending = false
	if climbing_up and _try_start_wall_mantle():
		return
	if _wall_climb.try_jump(direction):
		_wall_upward_leap = climbing_up
		_play_wall_climb_jump_pose()


func _try_start_wall_mantle(summit_only: bool = false) -> bool:
	var lip := _wall_climb.find_mantle_edge(summit_only)
	if lip.is_empty():
		return false
	ledge_edge_point = lip["edge"]
	ledge_wall_normal = _wall_climb.frame.z
	_mantle_start = global_position
	_mantle_hang = global_position
	_mantle_lift = lip["lift"]
	_mantle_end = lip["landing"]
	_wall_mantle_active = true
	_capture_mantle_anchors(lip.get("support") as Node3D, lip.get("landing_support") as Node3D)
	_begin_mantle()
	return true


func _play_wall_climb_jump_pose() -> void:
	var tower_leap_duration := _wall_climb.get_tower_leap_duration()
	var clip_duration := tower_leap_duration if tower_leap_duration > 0.0 else 0.40
	_play_action("JumpStart", clip_duration, 0.10, 0.72)
	if tower_leap_duration > 0.0 and juice != null:
		juice.play_tower_foley("TowerCloth", global_position + Vector3.UP * 0.8, -17.0)


func _clear_wall_climb(keep_camera: bool) -> void:
	_wall_climb.reset()
	_adaptive_wall_beat = &""
	_wall_lateral_gap_intent_pending = false
	_wall_lateral_gap_opposite_was_held = false
	_wall_lateral_gap_one_hand_request_sign = 0.0
	_wall_lateral_gap_one_hand_horizontal_release_sign = 0.0
	_wall_jump_buffer = 0.0
	_wall_upward_leap = false
	if pose_mod != null:
		pose_mod.clear_wall_climb_pose()
	if not keep_camera and camera_ctrl != null:
		camera_ctrl.set_climbing_camera(false)


func _drop_from_wall(exit_velocity: Vector3) -> void:
	var push := exit_velocity if exit_velocity.length_squared() > 0.01 else _wall_climb.frame.z * 0.55
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))
	velocity = push
	air_time = 0.0
	coyote_timer = 0.0
	_wall_climb_cooldown = 0.36
	ledge_grab_cooldown = maxf(ledge_grab_cooldown, 0.36)
	wall_run_cooldown = maxf(wall_run_cooldown, 0.26)


# ---------------------------------------------------------------------------
# EXTERNAL STATION HOOKS (POOL)
# ---------------------------------------------------------------------------
func get_active_water() -> WaterBody3D:
	return _active_water_body if is_instance_valid(_active_water_body) else null


func set_active_water_body(water_body: WaterBody3D) -> void:
	_active_water_body = water_body if is_instance_valid(water_body) else null
	_pool_surface_y = _active_water_body.get_surface_height_at(global_position) if _active_water_body != null else 0.0


func enter_pool_swim(water_body: WaterBody3D, surface_y: float) -> void:
	set_active_water_body(water_body)
	_pool_surface_y = surface_y
	_swim_recovery_time = 0.0
	# Preserve the last grounded stride. Swim acceleration takes over from this velocity.
	was_falling = false
	peak_fall_speed = 0.0
	air_time = 0.0
	coyote_timer = 0.0
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"PoolSwim"))


func update_pool_swim_visuals(
	surface_y: float, surface_weight: float, tread_weight: float, swim_pitch_deg: float,
	speed_ratio: float, turn: float, dive: float, rise: float, glide: float
) -> void:
	_pool_surface_y = surface_y
	_pool_underwater_weight = 1.0 - surface_weight
	if anim_ctrl:
		var cadence := 0.46 + 0.70 * clampf(speed_ratio, 0.0, 1.0)
		anim_ctrl.set_swim_blend(surface_weight, tread_weight, cadence, glide)
		current_anim_label = "Swim"
	if pose_mod != null:
		pose_mod.set_swim_pose(turn, dive, rise, glide)
	if visual_pivot != null:
		var pivot := Vector3(0.0, 0.52, 0.0)
		var tilt := Basis(Vector3.RIGHT, deg_to_rad(swim_pitch_deg))
		tilt *= Basis(Vector3.BACK, deg_to_rad(8.0 * turn))
		var origin := pivot + tilt * (_visual_rest_transform.origin - pivot)
		visual_pivot.transform = Transform3D(tilt * _visual_rest_transform.basis, origin)


func exit_pool_swim(clear_active_water: bool = true) -> void:
	if clear_active_water:
		set_active_water_body(null)
	_pool_underwater_weight = 0.0
	if visual_pivot != null:
		_swim_exit_pose = visual_pivot.transform
		_swim_recovery_time = ChibiAnimController.SWIM_GAIT_BLEND_TIME
	_request_motion_transition_to(ParkourMotionGraph.state_id(&"Locomotion"))


func _update_swim_recovery(delta: float) -> void:
	if _swim_recovery_time <= 0.0:
		return
	_swim_recovery_time = maxf(0.0, _swim_recovery_time - delta)
	if current_state != "Locomotion":
		_swim_recovery_time = 0.0
		return
	var weight := 1.0 - _swim_recovery_time / ChibiAnimController.SWIM_GAIT_BLEND_TIME
	visual_pivot.transform = _swim_exit_pose.interpolate_with(_visual_rest_transform, smoothstep(0.0, 1.0, weight))


func try_climb_out_of_pool() -> bool:
	if ledge_grab_cooldown > 0.0:
		return false
	var ledge := _find_ledge()
	if ledge.is_empty() or not _try_ledge_mantle(ledge["edge"], ledge["normal"], ledge.get("support") as Node3D):
		return false
	add_flow_boost(0.06)
	set_active_water_body(null)
	_pool_underwater_weight = 0.0
	if visual_pivot != null:
		visual_pivot.transform = _visual_rest_transform
	return true


# ---------------------------------------------------------------------------
# HELPERS
# ---------------------------------------------------------------------------
func _sync_pose_modifier(delta: float) -> void:
	if pose_mod == null:
		return
	pose_mod.parkour_state = current_state
	pose_mod.ledge_edge_world = ledge_edge_point
	pose_mod.ledge_wall_normal_world = ledge_wall_normal
	pose_mod.mantle_alpha = mantle_alpha
	pose_mod.vault_alpha = _vault_alpha
	pose_mod.shimmy_start_edge = shimmy_start_edge
	pose_mod.shimmy_end_edge = shimmy_end_edge
	pose_mod.shimmy_phase = shimmy_phase
	pose_mod.shimmy_path_samples = shimmy_path_samples
	pose_mod.ledge_curve_weight = 1.0 if shimmy_path_is_curved else 0.0
	pose_mod.wade_weight_target = _swim_controller.get_wade_pose_weight() if current_state == "Locomotion" and is_on_floor() else 0.0
	var water := get_active_water()
	if is_instance_valid(water):
		pose_mod.wade_surface_y = water.get_surface_height_at(global_position)
	pose_mod.update_ledge_targets(delta)
	pose_mod.update_ground_targets(delta)
	if pose_mod.has_method("set_traversal_snapshot"):
		pose_mod.call("set_traversal_snapshot", get_contact_snapshot())


func _play_anim(key: String) -> void:
	current_anim_label = key
	if anim_ctrl != null:
		anim_ctrl.play_state(key)


func _play_action(key: String, duration: float, xfade: float = 0.065, clip_fraction: float = 1.0) -> void:
	current_anim_label = key
	if anim_ctrl != null:
		anim_ctrl.play_action(key, duration, xfade, clip_fraction)


func _start_air_animation(key: String, duration: float, clip_fraction: float = 1.0) -> void:
	_air_anim_timer = duration
	land_anim_timer = 0.0
	_play_action(key, duration, 0.055, clip_fraction)


func _play_adaptive_air_beat(
	beat: StringName, label: String, duration: float, start_phase: float = 0.0
) -> bool:
	if not adaptive_grounded_movement or anim_ctrl == null \
			or not anim_ctrl.play_adaptive_traversal(beat, duration, 0.09, start_phase):
		return false
	_air_anim_timer = duration
	land_anim_timer = 0.0
	current_anim_label = label
	return true


static func _quad_bezier(a: Vector3, b: Vector3, c: Vector3, t: float) -> Vector3:
	return a.lerp(b, t).lerp(b.lerp(c, t), t)
