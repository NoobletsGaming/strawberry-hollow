class_name ShGroundFootSensor
extends RefCounted

## Physics-validated grounded foot contact sensor.
## Submits Source.GROUND targets to ShPoseReceiver without moving the capsule
## and without ever preempting or releasing a Source.STATION lock.

enum Mode {
	OFF,
	IDLE_AND_SLOPES,
	FULL,
}

const IDLE_SPEED_THRESHOLD := 0.25
const SLOPE_NORMAL_Y_THRESHOLD := 0.995
const RAY_START_HEIGHT := 0.38
const RAY_DEPTH := 0.55
const PLANT_HEIGHT_ENTER := 0.065
const PLANT_HEIGHT_EXIT := 0.095
const MAX_STANCE_STRETCH := 0.14
const MOVING_SUPPORT_STRETCH := 0.26
const MAX_TRAILING_DISTANCE := 0.12
const TRANSFER_PHASE_MARGIN := 0.14
const TRANSFER_MAX_SOLE_SPEED := 0.75
const TRANSFER_MAX_CLEARANCE := 0.04
const SUPPORT_MOTION_EPSILON := 0.0001
const SUPPORT_MOTION_GRACE_FRAMES := 6
const TRAVEL_ACQUIRE_SECONDS := 0.02
const FAST_ACQUIRE_SECONDS := 0.016
const TRAVEL_RELEASE_SECONDS := 0.025
const MAX_PLANT_SPEED := 2.5
const FAST_TRAVEL_SPEED := 3.5
const TOE_OFF_CLEARANCE := 0.008
const TOE_OFF_RISE_SPEED := 0.65
const TOE_OFF_PHASE_START := 0.14
const TOE_OFF_PHASE_END := 0.22
const SLIDE_UPHILL_DOT_THRESHOLD := -0.10
const SLIDE_CLEARANCE_TOLERANCE := 0.0005
const SLIDE_SETTLE_FRAMES := 3
const SLIDE_RECOVERY_SECONDS := 0.15

var mode: Mode = Mode.IDLE_AND_SLOPES
var collision_mask: int = 1
var _ground_tokens: Dictionary = {
	ShSupportTarget.SLOT_LEFT_FOOT: 0,
	ShSupportTarget.SLOT_RIGHT_FOOT: 0,
}

# Keep a short motion history even when no foot is planted, so flat static
# travel stays authored and moving supports become eligible on their own.
var _support_motion: Dictionary = {}
var _blocked_stance: Dictionary = {}
var _travel_tokens: Dictionary = {}
var _sole_samples: Dictionary = {}
var _slide_recovery: Dictionary = {}


func clear(receiver: ShPoseReceiver) -> void:
	if receiver != null:
		_release_ground(receiver, ShSupportTarget.SLOT_LEFT_FOOT)
		_release_ground(receiver, ShSupportTarget.SLOT_RIGHT_FOOT)
	_ground_tokens[ShSupportTarget.SLOT_LEFT_FOOT] = 0
	_ground_tokens[ShSupportTarget.SLOT_RIGHT_FOOT] = 0
	_support_motion.clear()
	_blocked_stance.clear()
	_travel_tokens.clear()
	_sole_samples.clear()
	_slide_recovery.clear()


func update(
	actor: CharacterBody3D,
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	state: ShCharacterSnapshot,
	stride_phase: float,
	cut_active: bool = false
) -> void:
	if receiver == null or actor == null or skeleton == null or rig_profile == null:
		return
	if mode == Mode.OFF or state == null or state.was_reset:
		clear(receiver)
		return
	if state.sliding:
		clear(receiver)
		var frame := Engine.get_physics_frames()
		_slide_recovery[ShSupportTarget.SLOT_LEFT_FOOT] = {"start": frame}
		_slide_recovery[ShSupportTarget.SLOT_RIGHT_FOOT] = {"start": frame}
		return
	if not state.grounded \
			or state.rolling or state.jump_anticipation > 0.0:
		clear(receiver)
		return

	var world := actor.get_world_3d()
	if world == null:
		clear(receiver)
		return
	var space := world.direct_space_state
	if space == null:
		clear(receiver)
		return

	var exclude: Array[RID] = [actor.get_rid()]
	var physics_frame := Engine.get_physics_frames()
	_update_foot(
		space, exclude, actor.global_position, skeleton, rig_profile, receiver, state, stride_phase, cut_active,
		physics_frame, ShSupportTarget.SLOT_LEFT_FOOT, true
	)
	_update_foot(
		space, exclude, actor.global_position, skeleton, rig_profile, receiver, state, stride_phase, cut_active,
		physics_frame, ShSupportTarget.SLOT_RIGHT_FOOT, false
	)


func _update_foot(
	space: PhysicsDirectSpaceState3D,
	exclude: Array[RID],
	actor_position: Vector3,
	skeleton: Skeleton3D,
	rig_profile: ShPoseRigProfile,
	receiver: ShPoseReceiver,
	state: ShCharacterSnapshot,
	stride_phase: float,
	cut_active: bool,
	physics_frame: int,
	slot: StringName,
	is_left: bool
) -> void:
	# Never interfere with an active station lock on this foot.
	var existing := receiver.slot_target(slot)
	if existing != null and (existing.source != ShSupportTarget.Source.GROUND \
			or existing.token != int(_ground_tokens.get(slot, 0))):
		_ground_tokens[slot] = 0
		_slide_recovery.erase(slot)
		return

	var tip_bone := rig_profile.tip_bone_for_slot(slot)
	var tip_idx := skeleton.find_bone(String(tip_bone))
	if tip_idx < 0:
		_release_ground(receiver, slot)
		return

	var sole_offset := rig_profile.contact_offset_for_slot(slot)
	var foot_world := skeleton.global_transform * (skeleton.get_bone_global_pose(tip_idx) * sole_offset)
	var ray_from := foot_world.origin + Vector3.UP * RAY_START_HEIGHT
	var ray_to := foot_world.origin - Vector3.UP * RAY_DEPTH
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, collision_mask, exclude)
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		if _slide_recovery.has(slot):
			_slide_recovery[slot] = {"start": _slide_recovery[slot]["start"]}
		_support_motion.erase(slot)
		_sole_samples.erase(slot)
		_blocked_stance.erase(slot)
		_release_ground(receiver, slot)
		return

	var collider := hit.get("collider") as Node3D
	if collider == null or not is_instance_valid(collider) or not collider.is_inside_tree():
		_sole_samples.erase(slot)
		_blocked_stance.erase(slot)
		_release_ground(receiver, slot)
		return

	var hit_pos: Vector3 = hit["position"]
	var hit_normal: Vector3 = (hit["normal"] as Vector3).normalized()
	if hit_normal.y < 0.35:
		_sole_samples.erase(slot)
		_blocked_stance.erase(slot)
		_release_ground(receiver, slot)
		return

	var support_moving := _support_is_moving(slot, collider, physics_frame)
	var sole_clearance := foot_world.origin.y - hit_pos.y
	var sole_speed := _sample_sole_speed(slot, collider, foot_world.origin, sole_clearance, physics_frame)
	var is_idle := state.speed < IDLE_SPEED_THRESHOLD
	var is_slope := hit_normal.y < SLOPE_NORMAL_Y_THRESHOLD

	# A contact on a different collider cannot retain the old support anchor.
	# If eligible, acquire the replacement directly so the receiver can blend.
	var support_changed := existing != null and existing.get_support() != collider

	if mode == Mode.IDLE_AND_SLOPES and not (is_idle or is_slope or support_moving):
		_blocked_stance.erase(slot)
		_slide_recovery.erase(slot)
		_release_ground(receiver, slot)
		return

	if cut_active:
		_release_ground(receiver, slot)
		return

	# A slide-to-walk blend can pass a low sole through the uphill surface
	# while it is still rising. Require settling relative to that surface
	# before allowing this foot to acquire a new lock.
	if not _slide_recovery_ready(slot, state.facing, hit_normal, collider, sole_clearance, physics_frame):
		_release_ground(receiver, slot)
		return

	if is_idle:
		_blocked_stance.erase(slot)
		var idle_height := foot_world.origin.y - hit_pos.y
		var idle_planted := int(_ground_tokens.get(slot, 0)) > 0
		var idle_limit := PLANT_HEIGHT_EXIT if idle_planted else PLANT_HEIGHT_ENTER
		if idle_height > idle_limit + _lateral_height_allowance(actor_position, foot_world.origin, state.facing, hit_normal) \
				or (not idle_planted and is_finite(sole_speed) and sole_speed > MAX_PLANT_SPEED):
			_release_ground(receiver, slot)
			return
		_acquire_or_update_idle_ground(receiver, slot, collider, hit_pos, hit_normal, state.facing, physics_frame, support_moving)
		_slide_recovery.erase(slot)
		return

	var sole_height_above_hit := foot_world.origin.y - hit_pos.y
	var in_stance := _in_stance_window(stride_phase, is_left, state.facing, hit_normal)
	var lateral_height := _lateral_height_allowance(actor_position, foot_world.origin, state.facing, hit_normal)
	var planted_token: int = _ground_tokens.get(slot, 0)
	var is_planted := not support_changed and planted_token > 0 and receiver.slot_token(slot) == planted_token
	# Near the next strike, a slow, low incoming sole can accept weight while
	# the outgoing foot is still within reach. Never acquire a moving swing.
	var transfer_safe := sole_speed <= TRANSFER_MAX_SOLE_SPEED \
		and sole_height_above_hit <= TRANSFER_MAX_CLEARANCE
	if not in_stance and transfer_safe:
		var other_slot := ShSupportTarget.SLOT_RIGHT_FOOT if is_left else ShSupportTarget.SLOT_LEFT_FOOT
		var other_token := int(_ground_tokens.get(other_slot, 0))
		var other_planted := other_token > 0 and receiver.slot_token(other_slot) == other_token
		var phase := fposmod(stride_phase - (0.0 if is_left else 0.5), 1.0)
		var bounds := _stance_bounds(state.facing, hit_normal)
		# Retain an existing outgoing contact for a few ticks. An incoming
		# contact requires the opposite foot to already be supporting weight.
		in_stance = (is_planted and phase > bounds.y and phase <= bounds.y + TRANSFER_PHASE_MARGIN) \
			or ((is_planted or other_planted) and phase < bounds.x and phase >= bounds.x - TRANSFER_PHASE_MARGIN)
	if not in_stance:
		_blocked_stance.erase(slot)
	# Fast clips can lift the sole before the broad stance window ends.
	# Release on a rising sole during active travel, and prevent relatching
	# it until the next stance. Braking keeps its existing support anchor.
	var local_phase := fposmod(stride_phase - (0.0 if is_left else 0.5), 1.0)
	var rise_speed := float(_sole_samples.get(slot, {}).get("rise_speed", 0.0))
	var fast_toe_off := is_planted and receiver.is_slot_loaded(slot) \
		and state.speed >= FAST_TRAVEL_SPEED and not state.local_intent.is_zero_approx() \
		and local_phase >= TOE_OFF_PHASE_START and local_phase <= TOE_OFF_PHASE_END \
		and sole_clearance >= TOE_OFF_CLEARANCE \
		and rise_speed >= TOE_OFF_RISE_SPEED
	if in_stance and fast_toe_off:
		_blocked_stance[slot] = true
		_release_ground(receiver, slot)
		return
	# Keep a valid idle anchor on departure, but use travel blend durations.
	if is_planted and int(_travel_tokens.get(slot, 0)) != planted_token:
		var travel := receiver.slot_target(slot).duplicate_target()
		travel.acquire_blend_seconds = _travel_acquire_seconds(state.speed)
		travel.release_blend_seconds = TRAVEL_RELEASE_SECONDS
		if receiver.update_target(slot, planted_token, travel):
			_travel_tokens[slot] = planted_token

	if is_planted:
		var active := receiver.slot_target(slot)
		var latched_world := active.resolve_world_transform(false).origin
		var stretch := Vector2(foot_world.origin.x - latched_world.x, foot_world.origin.z - latched_world.z).length()
		var trailing := _trailing_distance(actor_position, latched_world, state.facing)
		var reach := MOVING_SUPPORT_STRETCH if support_moving else MAX_STANCE_STRETCH
		if not in_stance or sole_height_above_hit > PLANT_HEIGHT_EXIT or stretch > reach \
				or trailing > MAX_TRAILING_DISTANCE:
			# A lifted or overextended foot must wait for the next stance.
			if in_stance:
				_blocked_stance[slot] = true
			_release_ground(receiver, slot)
		return

	if in_stance and not _blocked_stance.has(slot) and sole_speed <= MAX_PLANT_SPEED \
			and sole_height_above_hit <= PLANT_HEIGHT_ENTER + lateral_height \
			and _trailing_distance(actor_position, hit_pos, state.facing) <= MAX_TRAILING_DISTANCE:
		var local_contact := _build_local_contact(collider, hit_pos, hit_normal, state.facing)
		var target := _travel_target(slot, collider, local_contact, state.speed)
		_ground_tokens[slot] = receiver.acquire(target, physics_frame)
		_travel_tokens[slot] = _ground_tokens[slot]
		_slide_recovery.erase(slot)
	elif support_changed or (planted_token > 0 and not is_planted):
		_release_ground(receiver, slot)


func _slide_recovery_ready(
	slot: StringName, facing: Vector3, normal: Vector3, collider: Node3D, clearance: float, frame: int
) -> bool:
	if not _slide_recovery.has(slot):
		return true
	var previous: Dictionary = _slide_recovery[slot]
	var start_frame := int(previous["start"])
	if frame - start_frame > ceili(SLIDE_RECOVERY_SECONDS * Engine.physics_ticks_per_second):
		_slide_recovery.erase(slot)
		return true
	var forward := Vector3(facing.x, 0.0, facing.z).normalized()
	if forward.dot(normal) >= SLIDE_UPHILL_DOT_THRESHOLD:
		# Preserve the usual gait on flat, downhill and cross-slope surfaces.
		_slide_recovery.erase(slot)
		return true
	var settled := 0
	if int(previous.get("id", 0)) == collider.get_instance_id():
		var elapsed := frame - int(previous["frame"])
		if elapsed == 0:
			return int(previous["settled"]) >= SLIDE_SETTLE_FRAMES and clearance <= PLANT_HEIGHT_ENTER + 0.04
		if elapsed == 1 and clearance <= float(previous["clearance"]) + SLIDE_CLEARANCE_TOLERANCE:
			settled = int(previous["settled"]) + 1
	_slide_recovery[slot] = {
		"start": start_frame, "id": collider.get_instance_id(), "frame": frame,
		"clearance": clearance, "settled": settled,
	}
	return settled >= SLIDE_SETTLE_FRAMES and clearance <= PLANT_HEIGHT_ENTER + 0.04


func _travel_target(slot: StringName, collider: Node3D, local_contact: Transform3D, speed: float) -> ShSupportTarget:
	var target := ShSupportTarget.new(
		slot, collider, local_contact, ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.GROUND, -10, -1
	)
	target.acquire_blend_seconds = _travel_acquire_seconds(speed)
	target.release_blend_seconds = TRAVEL_RELEASE_SECONDS
	return target


static func _travel_acquire_seconds(speed: float) -> float:
	return FAST_ACQUIRE_SECONDS if speed >= 3.5 else TRAVEL_ACQUIRE_SECONDS


func _sample_sole_speed(slot: StringName, collider: Node3D, point: Vector3, clearance: float, frame: int) -> float:
	var local_point := collider.global_transform.affine_inverse() * point
	var previous: Dictionary = _sole_samples.get(slot, {})
	var speed := INF
	var rise_speed := 0.0
	if int(previous.get("id", 0)) == collider.get_instance_id():
		var elapsed := frame - int(previous["frame"])
		if elapsed == 0:
			return float(previous["speed"])
		if elapsed == 1:
			var delta: Vector3 = collider.global_basis * (local_point - (previous["point"] as Vector3))
			speed = Vector2(delta.x, delta.z).length() * Engine.physics_ticks_per_second
			rise_speed = (clearance - float(previous["clearance"])) * Engine.physics_ticks_per_second
	_sole_samples[slot] = {"id": collider.get_instance_id(), "point": local_point, "frame": frame,
		"speed": speed, "clearance": clearance, "rise_speed": rise_speed}
	return speed


static func _lateral_height_allowance(actor_position: Vector3, foot: Vector3, facing: Vector3, normal: Vector3) -> float:
	var forward := Vector3(facing.x, 0.0, facing.z).normalized()
	var right := forward.cross(Vector3.UP)
	var lateral := (foot - actor_position).dot(right)
	return clampf(normal.dot(right) * lateral / maxf(normal.y, 0.35), 0.0, 0.04)


static func _trailing_distance(actor_position: Vector3, contact: Vector3, facing: Vector3) -> float:
	var forward := Vector3(facing.x, 0.0, facing.z).normalized()
	return maxf(0.0, (actor_position - contact).dot(forward))


func _acquire_or_update_idle_ground(
	receiver: ShPoseReceiver,
	slot: StringName,
	collider: Node3D,
	hit_pos: Vector3,
	hit_normal: Vector3,
	facing: Vector3,
	physics_frame: int,
	support_moving: bool,
) -> void:
	var existing := receiver.slot_target(slot)
	var local_contact := _build_local_contact(collider, hit_pos, hit_normal, facing)
	if existing != null and existing.source == ShSupportTarget.Source.GROUND \
			and existing.token == int(_ground_tokens.get(slot, 0)) \
			and existing.get_support() == collider:
		# Keep the same support-local anchor while braking and at idle. A
		# per-frame ray retarget would drag the planted foot along the surface.
		var anchor := existing.resolve_world_transform(false).origin
		var stretch := Vector2(hit_pos.x - anchor.x, hit_pos.z - anchor.z).length()
		if int(_travel_tokens.get(slot, 0)) == existing.token and not receiver.is_slot_transferring(slot):
			var idle_target := existing.duplicate_target()
			idle_target.acquire_blend_seconds = -1.0
			idle_target.release_blend_seconds = -1.0
			receiver.update_target(slot, existing.token, idle_target)
			_travel_tokens.erase(slot)
		var reach := MOVING_SUPPORT_STRETCH if support_moving else MAX_STANCE_STRETCH
		if stretch <= reach:
			return
		# A large displacement needs a new contact identity and a transfer.
		var replacement := ShSupportTarget.new(
			slot, collider, local_contact, ShSupportTarget.Intent.LOCKED,
			ShSupportTarget.Source.GROUND, -10, -1
		)
		_ground_tokens[slot] = receiver.acquire(replacement, physics_frame)
		return

	var target := ShSupportTarget.new(
		slot,
		collider,
		local_contact,
		ShSupportTarget.Intent.LOCKED,
		ShSupportTarget.Source.GROUND,
		-10,
		-1
	)
	_ground_tokens[slot] = receiver.acquire(target, physics_frame)


func _release_ground(receiver: ShPoseReceiver, slot: StringName) -> void:
	var token: int = _ground_tokens.get(slot, 0)
	if token > 0:
		receiver.release(slot, token)
	_ground_tokens[slot] = 0
	_travel_tokens.erase(slot)


func _support_is_moving(slot: StringName, collider: Node3D, physics_frame: int) -> bool:
	var previous: Dictionary = _support_motion.get(slot, {})
	var transform := collider.global_transform
	var moving_until := -1
	if int(previous.get("id", 0)) == collider.get_instance_id():
		moving_until = int(previous.get("moving_until", -1))
		var last: Transform3D = previous["transform"]
		if last.origin.distance_to(transform.origin) > SUPPORT_MOTION_EPSILON \
				or not last.basis.is_equal_approx(transform.basis):
			moving_until = physics_frame + SUPPORT_MOTION_GRACE_FRAMES
	_support_motion[slot] = {
		"id": collider.get_instance_id(),
		"transform": transform,
		"moving_until": moving_until,
	}
	return physics_frame <= moving_until


func _build_local_contact(collider: Node3D, hit_pos: Vector3, hit_normal: Vector3, facing: Vector3) -> Transform3D:
	var forward := facing if facing.length_squared() > 1e-4 else Vector3.FORWARD
	# The sole normal is authoritative. Project the heading onto the surface
	# before building the frame so a slope cannot tilt the normal toward facing.
	var normal := hit_normal.normalized()
	var tangent := forward - normal * forward.dot(normal)
	if tangent.length_squared() < 1e-6:
		var fallback := Vector3.RIGHT if absf(normal.x) < 0.9 else Vector3.FORWARD
		tangent = fallback - normal * fallback.dot(normal)
	var world_basis := ShTwoBoneIK.basis_from_forward_up(tangent.normalized(), normal)
	var world_contact := Transform3D(world_basis, hit_pos)
	return collider.global_transform.affine_inverse() * world_contact


static func _in_stance_window(stride_phase: float, is_left: bool, facing: Vector3, normal: Vector3) -> bool:
	var bounds := _stance_bounds(facing, normal)
	var local_phase := fposmod(stride_phase - (0.0 if is_left else 0.5), 1.0)
	return local_phase >= bounds.x or local_phase <= bounds.y


static func _stance_bounds(facing: Vector3, normal: Vector3) -> Vector2:
	# The animated sole is low near phase 0 (left) or 0.5 (right).
	# Downhill contact occurs later in the cycle than uphill contact.
	var horizontal_facing := Vector3(facing.x, 0.0, facing.z).normalized()
	var slope := clampf(horizontal_facing.dot(normal) / 0.34, -1.0, 1.0)
	var lateral_slope := clampf(absf(horizontal_facing.cross(Vector3.UP).dot(normal)) / 0.34, 0.0, 1.0)
	# Allow several physics ticks for acquisition before the loaded interval.
	var start := 0.86 + maxf(slope, 0.0) * 0.08 + maxf(-slope, 0.0) * 0.02 + lateral_slope * 0.06
	var end := 0.16 + slope * 0.05 + lateral_slope * 0.06
	return Vector2(start, end)
