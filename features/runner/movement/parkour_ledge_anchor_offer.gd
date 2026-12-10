class_name ParkourLedgeAnchorOffer
extends Marker3D

## Optional authored ledge catch point. Place this under the support's
## CollisionObject3D; its local transform follows a moving support.
## The origin is the top edge at hand height, +Z points away from the wall,
## and +X follows the ledge. Unmarked collision remains fully supported.

const GROUP: StringName = &"parkour_ledge_anchor_offers"

@export var enabled: bool = true


func _enter_tree() -> void:
	add_to_group(GROUP)


func get_support_node() -> Node3D:
	var ancestor := get_parent()
	while ancestor != null:
		if ancestor is CollisionObject3D:
			return ancestor as Node3D
		ancestor = ancestor.get_parent()
	return null
