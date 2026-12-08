@tool
class_name BarkClimbCorner
extends Node3D

## Climbable rounded-corner bark buttress at First Steps Grove station F -> G.
## Uses the shared WallClimbCapability corner/leap system with collision bodies
## matched to the Blender Life Oak climb lips.

const WallClimbCapability := preload("res://features/runner/climbing/wall_climb_capability.gd")

const CORE_HALF_X := 2.30
const CORE_HALF_Z := 2.30
const OUTER_HALF_X := 2.38
const OUTER_HALF_Z := 2.38
const BODY_HEIGHT := 3.70
const SUMMIT_DECK_THICKNESS := 0.10
const HOLD_THICKNESS := 0.14
const HOLD_DEPTH := 0.16

## Hold specs: [node_name, face_id (+Z=0, -X=1), along_coord, top_y, span_length, depth]
const HOLD_SPECS := [
	["ApproachFoot_R0", 0, -0.30, 0.34, 1.60, 0.14],
	["ApproachHold_R0_Main", 0, 0.00, 0.78, 2.40, 0.16],
	["ApproachHold_R1_Step", 0, -0.70, 1.14, 1.70, 0.16],
	["ApproachHold_R2_Approach", 0, -1.05, 1.92, 0.64, 0.16],
	["ApproachHold_R2_Corner", 0, -1.97, 1.92, 0.82, 0.16],
	["SideFoot_R1", 1, 1.60, 1.14, 1.40, 0.14],
	["SideHold_R2_Corner", 1, 1.94, 1.92, 0.88, 0.16],
	["SideHold_R3_Offset", 1, 1.45, 2.70, 0.72, 0.16],
	["SideHold_R3_Mid", 1, 0.58, 2.70, 0.76, 0.16],
	["SideHold_R4_Top", 1, 0.95, 3.50, 1.50, 0.16],
]

@export var corner_route_enabled: bool = true:
	set(value):
		corner_route_enabled = value
		_sync_groups()

var _climb_capability: WallClimbCapability


func _ready() -> void:
	_sync_groups()
	ensure_collision_nodes(self)


func _sync_groups() -> void:
	if not is_in_group("climbable_wall"):
		add_to_group("climbable_wall")
	if corner_route_enabled:
		if not is_in_group("tower_corner_route"):
			add_to_group("tower_corner_route")
	elif is_in_group("tower_corner_route"):
		remove_from_group("tower_corner_route")


## Returns the world XZ corner selected by the outward normal and signed lateral
## direction, with world Y zeroed to match WallClimbMotion's horizontal check.
func get_corner_point(wall_normal: Vector3, lateral_direction: Vector3) -> Vector3:
	var local_normal := global_basis.inverse() * wall_normal
	var local_lateral := global_basis.inverse() * lateral_direction
	var sx := 1.0 if (local_normal.x if absf(local_normal.x) > 0.5 else local_lateral.x) >= 0.0 else -1.0
	var sz := 1.0 if (local_normal.z if absf(local_normal.z) > 0.5 else local_lateral.z) >= 0.0 else -1.0
	var local_corner := Vector3(sx * OUTER_HALF_X, 0.0, sz * OUTER_HALF_Z)
	var world_corner := to_global(local_corner)
	return Vector3(world_corner.x, 0.0, world_corner.z)


func get_climb_capability() -> WallClimbCapability:
	if not corner_route_enabled or not is_in_group("tower_corner_route"):
		return null
	if _climb_capability == null:
		_climb_capability = WallClimbCapability.new()
		_climb_capability.corner_point_query = Callable(self, "get_corner_point")
		_climb_capability.summit_marker = get_node_or_null("SummitMarker") as Marker3D
		_climb_capability.summit_group = &"grove_climb_summit"
		_climb_capability.summit_height_tolerance = 0.42
		_climb_capability.roof_reach = 0.34

		var short_leap := WallClimbCapability.LeapProfile.new()
		short_leap.stride = 0.48
		short_leap.search_radius = 0.54
		short_leap.min_forward_up = 0.24
		short_leap.min_forward_down = 0.24
		short_leap.max_forward = 0.86
		short_leap.max_side_lateral = 0.24
		short_leap.max_side_cardinal = 0.24
		short_leap.short_side_hop = true
		_climb_capability.short_side_leap = short_leap

		_climb_capability.leap_profiles = [
			_make_leap_profile(0.66, 0.92),
			_make_leap_profile(0.88, 1.24),
			_make_leap_profile(1.20, 1.60),
		]
	return _climb_capability


func _make_leap_profile(stride: float, max_forward: float) -> WallClimbCapability.LeapProfile:
	var profile := WallClimbCapability.LeapProfile.new()
	profile.stride = stride
	profile.search_radius = 0.72
	profile.min_forward_up = 0.37
	profile.min_forward_down = 0.22
	profile.max_forward = max_forward
	profile.max_side_lateral = 0.24
	profile.max_side_cardinal = 0.70
	return profile


func ensure_collision_nodes(owner_root: Node) -> void:
	var col_root := get_node_or_null("GeneratedCollision") as Node3D
	if col_root != null:
		var deck := col_root.get_node_or_null("SummitDeck")
		if deck != null and not deck.is_in_group("grove_climb_summit"):
			deck.add_to_group("grove_climb_summit", true)
		return
	col_root = Node3D.new()
	col_root.name = "GeneratedCollision"
	add_child(col_root)
	if owner_root != null:
		col_root.owner = owner_root

	var core_h := BODY_HEIGHT - SUMMIT_DECK_THICKNESS
	_add_col_box(
		col_root,
		owner_root,
		"ClimbCore",
		Vector3(0.0, core_h * 0.5, 0.0),
		Vector3(CORE_HALF_X * 2.0, core_h, CORE_HALF_Z * 2.0)
	)

	var summit := _add_col_box(
		col_root,
		owner_root,
		"SummitDeck",
		Vector3(0.62, BODY_HEIGHT - SUMMIT_DECK_THICKNESS * 0.5, -0.42),
		Vector3(6.00, SUMMIT_DECK_THICKNESS, 5.60)
	)
	summit.add_to_group("grove_climb_summit", true)

	for spec in HOLD_SPECS:
		var hold_name: String = spec[0]
		var face_id: int = spec[1]
		var along: float = spec[2]
		var top_y: float = spec[3]
		var span: float = spec[4]
		var depth: float = spec[5]
		var center: Vector3
		var size: Vector3
		if face_id == 0:
			# Approach face (+Z)
			center = Vector3(along, top_y - HOLD_THICKNESS * 0.5, OUTER_HALF_Z - depth * 0.5)
			size = Vector3(span, HOLD_THICKNESS, depth)
		else:
			# West side face (-X)
			center = Vector3(-OUTER_HALF_X + depth * 0.5, top_y - HOLD_THICKNESS * 0.5, along)
			size = Vector3(depth, HOLD_THICKNESS, span)
		_add_col_box(col_root, owner_root, hold_name, center, size)


func _add_col_box(parent: Node3D, owner_root: Node, body_name: String, center: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	body.position = center
	body.collision_layer = 1
	body.collision_mask = 1
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.name = "CollisionShape3D"
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)
	if owner_root != null:
		body.owner = owner_root
		col.owner = owner_root
	return body
