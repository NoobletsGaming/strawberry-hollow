class_name ShSupportTarget
extends RefCounted

## Detached, support-local contact target for one limb slot.
## Axis convention in support-local space:
##   +Y = outward surface normal
##   -Z = inward/forward direction along fingers or toes
##   +X = right (forward cross normal)
## Origin is the sole or palm contact point; rig-specific offsets live in the rig profile.

const SLOT_LEFT_FOOT: StringName = &"left_foot"
const SLOT_RIGHT_FOOT: StringName = &"right_foot"
const SLOT_LEFT_HAND: StringName = &"left_hand"
const SLOT_RIGHT_HAND: StringName = &"right_hand"
const SLOT_PELVIS: StringName = &"pelvis"

const VALID_SLOTS: Array[StringName] = [
	SLOT_LEFT_FOOT,
	SLOT_RIGHT_FOOT,
	SLOT_LEFT_HAND,
	SLOT_RIGHT_HAND,
	SLOT_PELVIS,
]

enum Intent {
	LOCKED,
	SOFT_BRACE,
}

enum Source {
	STATION,
	GROUND,
	TRAVERSAL,
	FIXTURE,
}

var slot: StringName = &""
var token: int = 0
var support_ref: WeakRef
var support_id: int = 0
var support_rid: RID = RID()
var shape_index: int = -1
var local_transform: Transform3D = Transform3D.IDENTITY
var pole_hint_local: Vector3 = Vector3.ZERO
var intent: Intent = Intent.LOCKED
var source: Source = Source.STATION
var weight: float = 1.0
var priority: int = 0
## -1 means a latched hold until explicitly released or invalidated.
## >= 0 expires on the first physics tick after this frame number.
var valid_until_physics_frame: int = -1
var use_interpolated_transform: bool = true
## Negative values use the rig's blend durations. Nonnegative values override
## the durations for this target, including its cached release pose.
var acquire_blend_seconds: float = -1.0
var release_blend_seconds: float = -1.0


func _init(
	slot_value: StringName = &"",
	support_node: Node3D = null,
	local_transform_value: Transform3D = Transform3D.IDENTITY,
	intent_value: Intent = Intent.LOCKED,
	source_value: Source = Source.STATION,
	priority_value: int = 0,
	valid_until_frame_value: int = -1,
	pole_hint_value: Vector3 = Vector3.ZERO,
	weight_value: float = 1.0
) -> void:
	slot = slot_value
	set_support(support_node)
	local_transform = local_transform_value
	intent = intent_value
	source = source_value
	priority = priority_value
	valid_until_physics_frame = valid_until_frame_value
	pole_hint_local = pole_hint_value
	weight = clampf(weight_value, 0.0, 1.0)


static func is_valid_slot(slot_name: StringName) -> bool:
	return VALID_SLOTS.has(slot_name)


func set_support(support_node: Node3D) -> void:
	if support_node != null and is_instance_valid(support_node):
		support_ref = weakref(support_node)
		support_id = support_node.get_instance_id()
		if support_node is CollisionObject3D:
			support_rid = (support_node as CollisionObject3D).get_rid()
		else:
			support_rid = RID()
	else:
		support_ref = null
		support_id = 0
		support_rid = RID()


func get_support() -> Node3D:
	if support_ref == null or support_id == 0:
		return null
	var candidate: Variant = support_ref.get_ref()
	if candidate == null or not is_instance_valid(candidate):
		return null
	var node := candidate as Node3D
	if node == null or not node.is_inside_tree():
		return null
	if node.get_instance_id() != support_id:
		return null
	return node


func is_expired(current_physics_frame: int) -> bool:
	return valid_until_physics_frame >= 0 and current_physics_frame >= 0 and current_physics_frame > valid_until_physics_frame


func is_valid(current_physics_frame: int = -1) -> bool:
	if not is_valid_slot(slot):
		return false
	if get_support() == null:
		return false
	if not local_transform.is_finite():
		return false
	if not pole_hint_local.is_finite():
		return false
	if is_expired(current_physics_frame):
		return false
	return true


func resolve_world_transform(allow_interpolation: bool = true) -> Transform3D:
	var support := get_support()
	if support == null:
		return Transform3D.IDENTITY
	var support_world := support.get_global_transform_interpolated() if (
		allow_interpolation and use_interpolated_transform
	) else support.global_transform
	return support_world * local_transform


func duplicate_target() -> ShSupportTarget:
	var copy := ShSupportTarget.new()
	copy.slot = slot
	copy.token = token
	copy.support_ref = support_ref
	copy.support_id = support_id
	copy.support_rid = support_rid
	copy.shape_index = shape_index
	copy.local_transform = local_transform
	copy.pole_hint_local = pole_hint_local
	copy.intent = intent
	copy.source = source
	copy.weight = weight
	copy.priority = priority
	copy.valid_until_physics_frame = valid_until_physics_frame
	copy.use_interpolated_transform = use_interpolated_transform
	copy.acquire_blend_seconds = acquire_blend_seconds
	copy.release_blend_seconds = release_blend_seconds
	return copy
