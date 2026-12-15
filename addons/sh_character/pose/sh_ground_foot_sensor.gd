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
const MAX_STANCE_STRETCH := 0.26

var mode: Mode = Mode.IDLE_AND_SLOPES
var collision_mask: int = 1
var _ground_tokens: Dictionary = {
	ShSupportTarget.SLOT_LEFT_FOOT: 0,
	ShSupportTarget.SLOT_RIGHT_FOOT: 0,
}


func clear(receiver: ShPoseReceiver) -> void:
	if receiver != null:
		receiver.release_source(ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.Source.GROUND)
		receiver.release_source(ShSupportTarget.SLOT_RIGHT_FOOT, ShSupportTarget.Source.GROUND)
	_ground_tokens[ShSupportTarget.SLOT_LEFT_FOOT] = 0
	_ground_tokens[ShSupportTarget.SLOT_RIGHT_FOOT] = 0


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
	if mode == Mode.OFF or state == null or state.was_reset or not state.grounded \
			or state.sliding or state.rolling or state.jump_anticipation > 0.0:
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
		space, exclude, skeleton, rig_profile, receiver, state, stride_phase, cut_active,
		physics_frame, ShSupportTarget.SLOT_LEFT_FOOT, true
	)
	_update_foot(
		space, exclude, skeleton, rig_profile, receiver, state, stride_phase, cut_active,
		physics_frame, ShSupportTarget.SLOT_RIGHT_FOOT, false
	)


func _update_foot(
	space: PhysicsDirectSpaceState3D,
	exclude: Array[RID],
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
	if existing != null and existing.source != ShSupportTarget.Source.GROUND:
		_ground_tokens[slot] = 0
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
		_release_ground(receiver, slot)
		return

	var collider := hit.get("collider") as Node3D
	if collider == null or not is_instance_valid(collider) or not collider.is_inside_tree():
		_release_ground(receiver, slot)
		return

	var hit_pos: Vector3 = hit["position"]
	var hit_normal: Vector3 = (hit["normal"] as Vector3).normalized()
	if hit_normal.y < 0.35:
		_release_ground(receiver, slot)
		return

	var is_idle := state.speed < IDLE_SPEED_THRESHOLD
	var is_slope := hit_normal.y < SLOPE_NORMAL_Y_THRESHOLD
	var is_moving_support := collider is AnimatableBody3D or collider is RigidBody3D

	if mode == Mode.IDLE_AND_SLOPES:
		if not (is_idle or is_slope or is_moving_support):
			_release_ground(receiver, slot)
			return
		_acquire_or_update_idle_ground(receiver, slot, collider, hit_pos, hit_normal, state.facing, physics_frame)
		return

	# Mode.FULL: stationary locks both feet; moving uses stride-phase + contact-height hysteresis.
	if is_idle:
		_acquire_or_update_idle_ground(receiver, slot, collider, hit_pos, hit_normal, state.facing, physics_frame)
		return

	if cut_active:
		_release_ground(receiver, slot)
		return

	var in_stance := _in_stance_window(stride_phase, is_left)
	var sole_height_above_hit := foot_world.origin.y - hit_pos.y
	var planted_token: int = _ground_tokens.get(slot, 0)
	var is_planted := planted_token > 0 and receiver.slot_token(slot) == planted_token

	if is_planted:
		var latched_world := receiver.slot_world_transform(slot).origin
		var stretch := Vector2(foot_world.origin.x - latched_world.x, foot_world.origin.z - latched_world.z).length()
		if not in_stance or sole_height_above_hit > PLANT_HEIGHT_EXIT or stretch > MAX_STANCE_STRETCH:
			_release_ground(receiver, slot)
		return

	if in_stance and sole_height_above_hit <= PLANT_HEIGHT_ENTER:
		var local_contact := _build_local_contact(collider, hit_pos, hit_normal, state.facing)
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


func _acquire_or_update_idle_ground(
	receiver: ShPoseReceiver,
	slot: StringName,
	collider: Node3D,
	hit_pos: Vector3,
	hit_normal: Vector3,
	facing: Vector3,
	physics_frame: int
) -> void:
	var existing := receiver.slot_target(slot)
	var local_contact := _build_local_contact(collider, hit_pos, hit_normal, facing)
	if existing != null and existing.source == ShSupportTarget.Source.GROUND \
			and existing.get_support() == collider:
		# On a moving/rotating support while idle, keep the latched local contact so the sole follows without sliding!
		if collider is AnimatableBody3D or collider is RigidBody3D:
			return
		receiver.update_local_transform(slot, existing.token, local_contact)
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
	receiver.release_source(slot, ShSupportTarget.Source.GROUND)
	_ground_tokens[slot] = 0


func _build_local_contact(collider: Node3D, hit_pos: Vector3, hit_normal: Vector3, facing: Vector3) -> Transform3D:
	var forward := facing if facing.length_squared() > 1e-4 else Vector3.FORWARD
	var world_basis := ShTwoBoneIK.basis_from_forward_up(forward, hit_normal)
	var world_contact := Transform3D(world_basis, hit_pos)
	return collider.global_transform.affine_inverse() * world_contact


static func _in_stance_window(stride_phase: float, is_left: bool) -> bool:
	var p := fposmod(stride_phase, 1.0)
	if is_left:
		return p <= 0.36 or p >= 0.94
	return p >= 0.44 and p <= 0.86
