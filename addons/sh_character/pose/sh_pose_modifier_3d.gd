class_name ShPoseModifier3D
extends SkeletonModifier3D

## Single ordered post-animation pose modifier.
## Owns target validation, pelvis correction, foot IK, hand IK, post-IK secondary bones
## and post-write contact measurement in one deterministic pass.

var rig_profile: ShPoseRigProfile
var receiver: ShPoseReceiver
var acting_adapter: ShPoseActingAdapter

@export var body_alignment_enabled: bool = false
@export var foot_ik_enabled: bool = false
@export var hand_ik_enabled: bool = false
@export var use_physics_interpolation: bool = true

var _pelvis_bone_idx: int = -1
var _slot_tip_bones: Dictionary = {}
var _bound_skeleton_id: int = 0
var _last_pelvis_pose_position: Vector3 = Vector3.ZERO
var _last_slot_world_contacts: Dictionary = {}
var _foot_pull_cache: Dictionary = {}


func _init() -> void:
	receiver = ShPoseReceiver.new()


func _ready() -> void:
	_ensure_bound()


func on_character_reset() -> void:
	_foot_pull_cache.clear()
	if receiver != null:
		receiver.on_reset()


func last_pelvis_pose_position() -> Vector3:
	return _last_pelvis_pose_position


func measure_slot_contact_world(slot: StringName) -> Dictionary:
	if _last_slot_world_contacts.has(slot):
		return _last_slot_world_contacts[slot]
	var skeleton := get_skeleton()
	if skeleton == null or rig_profile == null:
		return {"valid": false}
	var tip_idx: int = _slot_tip_bones.get(slot, -1)
	if tip_idx < 0:
		return {"valid": false}
	var bone_global := skeleton.get_bone_global_pose(tip_idx)
	var offset := rig_profile.contact_offset_for_slot(slot)
	var skeleton_world := skeleton.get_global_transform_interpolated() if use_physics_interpolation else skeleton.global_transform
	var world_contact := skeleton_world * (bone_global * offset)
	return {"valid": true, "transform": world_contact, "position": world_contact.origin}


func _process_modification_with_delta(delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	_ensure_bound()

	# Stage 1: Target validation and anchor resolution.
	if receiver != null:
		var acquire_s := rig_profile.acquire_blend_seconds if rig_profile != null else 0.06
		var release_s := rig_profile.release_blend_seconds if rig_profile != null else 0.10
		receiver.validate_and_advance(
			delta,
			Engine.get_physics_frames(),
			acquire_s,
			release_s,
			use_physics_interpolation
		)

	# Stage 2: Pre-IK acting, single pelvis writer, and pre-IK torso/shoulder prep.
	var pelvis_offset := Vector3.ZERO
	if acting_adapter != null:
		acting_adapter.apply_pre_ik_acting(skeleton)
	if body_alignment_enabled:
		pelvis_offset += _solve_body_alignment(skeleton)
	if acting_adapter != null:
		pelvis_offset = acting_adapter.compute_pelvis_offset(skeleton, pelvis_offset)
	if _pelvis_bone_idx >= 0 and not pelvis_offset.is_zero_approx():
		var hips := skeleton.get_bone_pose_position(_pelvis_bone_idx)
		skeleton.set_bone_pose_position(_pelvis_bone_idx, hips + pelvis_offset)
	if acting_adapter != null:
		acting_adapter.apply_pre_ik_torso(skeleton)

	# Stage 3: Foot IK from corrected pelvis and torso pose (enabled in Step 2).
	if foot_ik_enabled:
		_solve_foot_ik(skeleton)

	# Stage 4: Hand IK from corrected pelvis, torso and shoulder pose (enabled in Step 3).
	if hand_ik_enabled:
		_solve_hand_ik(skeleton)

	# Stage 5: Independent secondary bones only (head, scarf, sprout).
	if acting_adapter != null:
		acting_adapter.apply_post_ik_secondary(skeleton)

	# Stage 6: Post-write contact measurement.
	_record_post_write_measurements(skeleton)


func _ensure_bound() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var current_id := skeleton.get_instance_id()
	if current_id == _bound_skeleton_id:
		return
	_bound_skeleton_id = current_id
	_foot_pull_cache.clear()
	_cache_bones(skeleton)
	if acting_adapter != null:
		acting_adapter.bind_skeleton(skeleton)


func _cache_bones(skeleton: Skeleton3D) -> void:
	_pelvis_bone_idx = -1
	_slot_tip_bones.clear()
	if rig_profile == null:
		return
	if rig_profile.pelvis_bone != &"":
		_pelvis_bone_idx = skeleton.find_bone(String(rig_profile.pelvis_bone))
	for slot_name in ShSupportTarget.VALID_SLOTS:
		var bone_name := rig_profile.tip_bone_for_slot(slot_name)
		if bone_name != &"":
			_slot_tip_bones[slot_name] = skeleton.find_bone(String(bone_name))


func _solve_body_alignment(skeleton: Skeleton3D) -> Vector3:
	if rig_profile == null or receiver == null:
		return Vector3.ZERO
	var skeleton_world := skeleton.get_global_transform_interpolated() if use_physics_interpolation else skeleton.global_transform
	return ShBodyAlignmentSolver.compute_pelvis_offset(
		skeleton, rig_profile, receiver, skeleton_world.affine_inverse(), _foot_pull_cache
	)


func _solve_foot_ik(skeleton: Skeleton3D) -> void:
	if rig_profile == null or receiver == null:
		return
	var skeleton_world := skeleton.get_global_transform_interpolated() if use_physics_interpolation else skeleton.global_transform
	ShFootIKSolver.solve_feet(skeleton, rig_profile, receiver, skeleton_world.affine_inverse())


func _solve_hand_ik(skeleton: Skeleton3D) -> void:
	if rig_profile == null or receiver == null:
		return
	var skeleton_world := skeleton.get_global_transform_interpolated() if use_physics_interpolation else skeleton.global_transform
	ShHandIKSolver.solve_hands(skeleton, rig_profile, receiver, skeleton_world.affine_inverse())


func _record_post_write_measurements(skeleton: Skeleton3D) -> void:
	if _pelvis_bone_idx >= 0:
		_last_pelvis_pose_position = skeleton.get_bone_pose_position(_pelvis_bone_idx)
	if rig_profile == null:
		return
	var skeleton_world := skeleton.get_global_transform_interpolated() if use_physics_interpolation else skeleton.global_transform
	for slot_name in ShSupportTarget.VALID_SLOTS:
		var tip_idx: int = _slot_tip_bones.get(slot_name, -1)
		if tip_idx < 0:
			continue
		var bone_global := skeleton.get_bone_global_pose(tip_idx)
		var offset := rig_profile.contact_offset_for_slot(slot_name)
		var world_contact := skeleton_world * (bone_global * offset)
		_last_slot_world_contacts[slot_name] = {
			"valid": true,
			"transform": world_contact,
			"position": world_contact.origin,
		}
		if receiver != null and receiver.slot_target(slot_name) != null:
			var target_world := receiver.slot_world_transform(slot_name).origin
			receiver.record_measurement(slot_name, world_contact.origin, target_world)
