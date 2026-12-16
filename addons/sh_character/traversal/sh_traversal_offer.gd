class_name ShTraversalOffer
extends RefCounted

## Detached result of an adaptive traversal probe (kong vault, speed vault,
## pull-up mantle, ledge hang, wall run, or typed rejection).

enum Kind {
	NONE,
	VAULT_KONG,
	VAULT_SPEED,
	MANTLE,
	LEDGE_HANG,
	WALL_RUN,
}

var kind: Kind = Kind.NONE
var support: WeakRef = null
var support_id: int = 0
var support_rid: RID = RID()
var obstacle_height: float = 0.0
var obstacle_depth: float = 0.0
var front_hit_world: Vector3 = Vector3.ZERO
var front_normal_world: Vector3 = Vector3.UP
var top_point_world: Vector3 = Vector3.ZERO
var top_normal_world: Vector3 = Vector3.UP
var landing_point_world: Vector3 = Vector3.ZERO
var landing_normal_world: Vector3 = Vector3.UP
var travel_direction: Vector3 = Vector3.ZERO
var hand_left_local: Transform3D = Transform3D.IDENTITY
var hand_right_local: Transform3D = Transform3D.IDENTITY
## For one-hand vaults: +1.0 = right hand planted, -1.0 = left hand planted.
var hand_side: float = 1.0
## For wall runs: +1.0 = wall on character's right, -1.0 = wall on character's left.
var wall_side: float = 0.0
var rejection_reason: StringName = &""


static func rejected(reason: StringName) -> ShTraversalOffer:
	var offer := ShTraversalOffer.new()
	offer.kind = Kind.NONE
	offer.rejection_reason = reason
	return offer


func is_valid() -> bool:
	return kind != Kind.NONE and rejection_reason == &"" and get_support_node() != null


func is_vault() -> bool:
	return kind == Kind.VAULT_KONG or kind == Kind.VAULT_SPEED


func is_wall_run() -> bool:
	return kind == Kind.WALL_RUN


func get_support_node() -> Node3D:
	if support == null:
		return null
	var node := support.get_ref() as Node3D
	if node == null or not is_instance_valid(node) or node.is_queued_for_deletion():
		return null
	if not node.is_inside_tree():
		return null
	if support_id != 0 and node.get_instance_id() != support_id:
		return null
	return node
