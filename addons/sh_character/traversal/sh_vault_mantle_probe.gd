class_name ShVaultMantleProbe
extends RefCounted

## Stateless physics probe that validates kong vault, one-hand speed vault,
## two-hand pull-up mantle, and jump-reachable ledge hang offers for a ShCharacter3D.

const RAY_MARGIN := 0.03
const TOP_INSET := 0.12
const DEPTH_STEP := 0.16
const CLEARANCE_SKIN := 0.04
const HAND_HALF_SPAN := 0.16
const HAND_FORWARD_INSET := 0.08
const MAX_LANDING_DROP := 1.45
## Ledge hang: each hand grips the lip found under it, unless that lip is
## further than this from the centre sample (then both keep the shared grip).
const LEDGE_HAND_MAX_LIP_DELTA := 0.14
const LEDGE_HAND_HALF_SPAN := 0.17
const LEDGE_HAND_EDGE_INSET := 0.035
const LEDGE_HAND_HOOK_DEGREES := -16.0
## Half the palm's width: a grip slides clear of a lip step under either side.
const LEDGE_HAND_HALF_WIDTH := 0.035
const LEDGE_HAND_LEVEL_TOLERANCE := 0.015

var probe_distance: float = 0.90
var min_height: float = 0.36
## Low thin obstacles (< max_kong_vault_height) use two-hand dive-through Kong Vault.
var max_kong_vault_height: float = 0.76
## Medium thin obstacles (<= max_speed_vault_height) use one-hand Speed Vault.
var max_speed_vault_height: float = 0.96
## High obstacles (<= max_mantle_height) use two-hand pull-up Mantle onto the top.
var max_mantle_height: float = 1.38
## Higher jump-reachable ledges (<= max_ledge_grab_height above feet while airborne) catch & hang.
var max_ledge_grab_height: float = 1.85
var min_ledge_grab_height: float = 0.98
var max_vault_depth: float = 0.96
var max_surface_slope_degrees: float = 35.0
var min_approach_dot: float = 0.55
var vault_apex_clearance: float = 0.72

var _clearance_capsule: CapsuleShape3D = CapsuleShape3D.new()


func probe(
	character: ShCharacter3D,
	approach_direction: Vector3,
	collision_mask: int = 0,
	allow_ledge_hang: bool = false,
	mantle_only: bool = false
) -> ShTraversalOffer:
	if character == null or not is_instance_valid(character) or not character.is_inside_tree():
		return ShTraversalOffer.rejected(&"no_character")
	var world := character.get_world_3d()
	if world == null:
		return ShTraversalOffer.rejected(&"no_world")
	var space := world.direct_space_state
	if space == null:
		return ShTraversalOffer.rejected(&"no_space")

	var flat_dir := Vector3(approach_direction.x, 0.0, approach_direction.z)
	if flat_dir.length_squared() < 0.0001:
		return ShTraversalOffer.rejected(&"no_direction")
	flat_dir = flat_dir.normalized()

	var mask := collision_mask if collision_mask != 0 else character.collision_mask
	var exclude: Array[RID] = [character.get_rid()]
	var feet := character.global_position
	var radius := character.get_standing_capsule_radius()
	var height := character.get_standing_capsule_height()
	var max_slope_rad := deg_to_rad(max_surface_slope_degrees)
	var max_reach_height := max_ledge_grab_height if allow_ledge_hang else max_mantle_height

	# 1. Detect the front obstacle face at knee/waist/chest/reach height.
	var front_hit := _probe_front_face(space, feet, flat_dir, radius, max_reach_height, mask, exclude)
	if front_hit.is_empty():
		return ShTraversalOffer.rejected(&"no_obstacle")

	var collider := front_hit.get("collider") as Node3D
	if collider == null or not is_instance_valid(collider) or not collider.is_inside_tree():
		return ShTraversalOffer.rejected(&"invalid_support")

	var front_pos: Vector3 = front_hit["position"]
	var front_normal: Vector3 = front_hit["normal"]
	var flat_normal := Vector3(front_normal.x, 0.0, front_normal.z)
	if flat_normal.length_squared() < 0.0001:
		return ShTraversalOffer.rejected(&"not_a_wall")
	flat_normal = flat_normal.normalized()

	var approach_dot := flat_dir.dot(-flat_normal)
	if approach_dot < min_approach_dot:
		return ShTraversalOffer.rejected(&"not_facing")

	var travel_dir := (-flat_normal).normalized()

	# 2. Check overhead ceiling above both the actor and the obstacle front face so a
	#    low ceiling over a bar is never mistaken for a higher mantleable roof.
	var max_probe_top_y := feet.y + max_reach_height + 0.35
	var front_ceiling_xz := Vector3(front_pos.x, 0.0, front_pos.z) + flat_normal * 0.04
	for ceil_xz: Vector3 in [Vector3(feet.x, 0.0, feet.z), front_ceiling_xz]:
		var ceiling_hit := _raycast(
			space,
			Vector3(ceil_xz.x, feet.y + min_height * 0.85, ceil_xz.z),
			Vector3(ceil_xz.x, max_probe_top_y, ceil_xz.z),
			mask,
			exclude
		)
		if not ceiling_hit.is_empty():
			max_probe_top_y = minf(max_probe_top_y, float(ceiling_hit["position"].y) - 0.02)

	# 3. Measure the obstacle top surface just past the front edge.
	var top_probe_xz := Vector3(front_pos.x, 0.0, front_pos.z) + travel_dir * TOP_INSET
	var top_from := Vector3(top_probe_xz.x, max_probe_top_y, top_probe_xz.z)
	var top_to := Vector3(top_probe_xz.x, feet.y + min_height * 0.5, top_probe_xz.z)
	var top_hit := _raycast(space, top_from, top_to, mask, exclude)
	if top_hit.is_empty():
		return ShTraversalOffer.rejected(&"no_top_surface")

	var top_pos: Vector3 = top_hit["position"]
	var top_normal: Vector3 = top_hit["normal"]
	if top_normal.angle_to(Vector3.UP) > max_slope_rad:
		return ShTraversalOffer.rejected(&"top_too_steep")

	var obstacle_height := top_pos.y - feet.y
	if obstacle_height < min_height:
		return ShTraversalOffer.rejected(&"too_low")
	if obstacle_height > max_reach_height:
		return ShTraversalOffer.rejected(&"too_high")

	# 4. Verify overhead clearance above the obstacle top.
	var apex_height := minf(height, maxf(vault_apex_clearance, radius * 2.0 + 0.04))
	var apex_feet := Vector3(top_pos.x, top_pos.y + CLEARANCE_SKIN, top_pos.z)
	if not _is_capsule_clear(space, apex_feet, radius * 0.92, apex_height, mask, exclude):
		return ShTraversalOffer.rejected(&"no_top_clearance")

	# 5. Measure obstacle depth along travel_dir.
	var depth_result := _measure_obstacle_depth(
		space, front_pos, travel_dir, top_pos.y, mask, exclude
	)
	var ends_within_vault_depth: bool = depth_result["ends_within_limit"]
	var measured_depth: float = depth_result["depth"]

	var offer := ShTraversalOffer.new()
	offer.support = weakref(collider)
	offer.support_id = collider.get_instance_id()
	offer.support_rid = front_hit.get("rid", RID())
	offer.obstacle_height = obstacle_height
	offer.obstacle_depth = measured_depth
	offer.front_hit_world = front_pos
	offer.front_normal_world = flat_normal
	offer.top_point_world = top_pos
	offer.top_normal_world = top_normal
	offer.travel_direction = travel_dir

	# A. Thin, low-to-medium obstacles -> Kong Vault (< 0.76 m) or 1-Hand Speed Vault (<= 0.96 m).
	if not mantle_only and ends_within_vault_depth and obstacle_height <= max_speed_vault_height:
		var far_xz := Vector3(front_pos.x, 0.0, front_pos.z) + travel_dir * (measured_depth + radius + 0.20)
		var land_from := Vector3(far_xz.x, top_pos.y + 0.35, far_xz.z)
		var land_to := Vector3(far_xz.x, feet.y - MAX_LANDING_DROP, far_xz.z)
		var land_hit := _raycast(space, land_from, land_to, mask, exclude)
		if land_hit.is_empty():
			return ShTraversalOffer.rejected(&"no_landing_floor")
		var land_pos: Vector3 = land_hit["position"]
		var land_normal: Vector3 = land_hit["normal"]
		if land_normal.angle_to(Vector3.UP) > max_slope_rad:
			return ShTraversalOffer.rejected(&"landing_too_steep")
		if not _is_capsule_clear(space, land_pos + Vector3.UP * CLEARANCE_SKIN, radius * 0.94, height, mask, exclude):
			return ShTraversalOffer.rejected(&"no_landing_clearance")
		var mid_apex := Vector3(
			front_pos.x + travel_dir.x * (measured_depth * 0.5),
			top_pos.y + CLEARANCE_SKIN,
			front_pos.z + travel_dir.z * (measured_depth * 0.5)
		)
		if not _is_capsule_clear(space, mid_apex, radius * 0.90, apex_height, mask, exclude):
			return ShTraversalOffer.rejected(&"blocked_path")

		if obstacle_height < max_kong_vault_height:
			offer.kind = ShTraversalOffer.Kind.VAULT_KONG
		else:
			offer.kind = ShTraversalOffer.Kind.VAULT_SPEED
			offer.hand_side = 1.0
		offer.landing_point_world = land_pos
		offer.landing_normal_world = land_normal
		_populate_hand_targets(offer, collider)
		return offer

	# B. High bars (like VaultBar_High at 1.04 m), deep blocks, or jump-reachable ledges:
	#    verify standing landing clearance on top!
	var mantle_inset := minf(measured_depth * 0.5, radius + 0.14) if ends_within_vault_depth else (radius + 0.14)
	mantle_inset = maxf(TOP_INSET, mantle_inset)
	var mantle_xz := Vector3(front_pos.x, 0.0, front_pos.z) + travel_dir * mantle_inset
	var mantle_from := Vector3(mantle_xz.x, top_pos.y + 0.45, mantle_xz.z)
	var mantle_to := Vector3(mantle_xz.x, top_pos.y - 0.35, mantle_xz.z)
	var mantle_hit := _raycast(space, mantle_from, mantle_to, mask, exclude)
	if mantle_hit.is_empty():
		return ShTraversalOffer.rejected(&"no_landing_floor")
	var mantle_pos: Vector3 = mantle_hit["position"]
	var mantle_normal: Vector3 = mantle_hit["normal"]
	if mantle_normal.angle_to(Vector3.UP) > max_slope_rad:
		return ShTraversalOffer.rejected(&"landing_too_steep")
	if not _is_capsule_clear(space, mantle_pos + Vector3.UP * CLEARANCE_SKIN, radius * 0.94, height, mask, exclude):
		return ShTraversalOffer.rejected(&"no_landing_clearance")

	# Airborne approach to a higher ledge -> catch & hang first, then climb up on W + Jump!
	if not mantle_only and allow_ledge_hang and obstacle_height >= min_ledge_grab_height:
		offer.kind = ShTraversalOffer.Kind.LEDGE_HANG
		offer.landing_point_world = mantle_pos
		offer.landing_normal_world = mantle_normal
		_populate_hand_targets(offer, collider)
		_fit_ledge_hands_to_lip(offer, collider, space, mask, exclude)
		return offer

	if obstacle_height > max_mantle_height:
		return ShTraversalOffer.rejected(&"too_high")

	offer.kind = ShTraversalOffer.Kind.MANTLE
	offer.landing_point_world = mantle_pos
	offer.landing_normal_world = mantle_normal
	_populate_hand_targets(offer, collider)
	return offer


func _probe_front_face(
	space: PhysicsDirectSpaceState3D,
	feet: Vector3,
	flat_dir: Vector3,
	radius: float,
	max_reach_height: float,
	mask: int,
	exclude: Array[RID]
) -> Dictionary:
	var reach := radius + probe_distance
	var probe_heights: Array[float] = [
		min_height * 0.85,
		0.70,
		1.06,
		minf(1.48, max_reach_height * 0.85),
	]
	for h: float in probe_heights:
		var from: Vector3 = feet + Vector3.UP * h - flat_dir * RAY_MARGIN
		var to: Vector3 = feet + Vector3.UP * h + flat_dir * reach
		var hit := _raycast(space, from, to, mask, exclude)
		if not hit.is_empty():
			return hit
	return {}


func _measure_obstacle_depth(
	space: PhysicsDirectSpaceState3D,
	front_pos: Vector3,
	travel_dir: Vector3,
	top_y: float,
	mask: int,
	exclude: Array[RID]
) -> Dictionary:
	var max_check := max_vault_depth + DEPTH_STEP
	var d := TOP_INSET
	var last_solid := TOP_INSET
	while d <= max_check:
		var sample_xz := Vector3(front_pos.x, 0.0, front_pos.z) + travel_dir * d
		var from := Vector3(sample_xz.x, top_y + 0.28, sample_xz.z)
		var to := Vector3(sample_xz.x, top_y - 0.22, sample_xz.z)
		var hit := _raycast(space, from, to, mask, exclude)
		if hit.is_empty() or (top_y - float(hit["position"].y)) > 0.18:
			return {
				"ends_within_limit": last_solid <= max_vault_depth,
				"depth": last_solid,
			}
		last_solid = d
		d += DEPTH_STEP
	return {
		"ends_within_limit": false,
		"depth": max_vault_depth,
	}


func _populate_hand_targets(offer: ShTraversalOffer, support: Node3D) -> void:
	var up := offer.top_normal_world.normalized()
	var forward := (offer.travel_direction - up * offer.travel_direction.dot(up)).normalized()
	if forward.length_squared() < 0.0001:
		forward = offer.travel_direction.normalized()
	# #129 support-target axis convention: +Y = outward normal, -Z = forward along fingers, +X = right.
	var right := forward.cross(up).normalized()
	if right.length_squared() < 0.0001:
		right = Vector3.RIGHT
	var basis := Basis(right, up, -forward).orthonormalized()

	var half_span := HAND_HALF_SPAN
	var center: Vector3
	if offer.kind == ShTraversalOffer.Kind.LEDGE_HANG:
		# Grip right on the front lip edge so curled fingers hook cleanly onto the ledge top.
		half_span = LEDGE_HAND_HALF_SPAN
		center = Vector3(
			offer.front_hit_world.x,
			offer.top_point_world.y,
			offer.front_hit_world.z
		) + forward * LEDGE_HAND_EDGE_INSET
		basis = basis.rotated(right, deg_to_rad(LEDGE_HAND_HOOK_DEGREES)).orthonormalized()
	else:
		center = offer.top_point_world + forward * HAND_FORWARD_INSET
	var left_world := Transform3D(basis, center - right * half_span)
	var right_world := Transform3D(basis, center + right * half_span)
	var inv_support := support.global_transform.affine_inverse()
	offer.hand_left_local = inv_support * left_world
	offer.hand_right_local = inv_support * right_world


## Place each ledge-hang hand on the lip directly under it: find the front face
## at the hand's lateral offset, then the top just behind that edge, and orient
## the palm to that hand's own top normal. Leaves the shared placement in place
## when either hand's lip cannot be found or is out of reach of the centre.
func _fit_ledge_hands_to_lip(
	offer: ShTraversalOffer,
	support: Node3D,
	space: PhysicsDirectSpaceState3D,
	mask: int,
	exclude: Array[RID]
) -> void:
	var forward := Vector3(offer.travel_direction.x, 0.0, offer.travel_direction.z)
	if forward.length_squared() < 0.0001:
		return
	var lateral := forward.normalized().cross(Vector3.UP).normalized()
	var edge := Vector3(offer.front_hit_world.x, 0.0, offer.front_hit_world.z)
	var fitted: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var grip := fit_ledge_hand(
			space, mask, exclude, support, edge + lateral * (LEDGE_HAND_HALF_SPAN * side),
			forward, offer.top_point_world.y
		)
		if grip.is_empty():
			return
		fitted.append(grip["transform"])
	var inv_support := support.global_transform.affine_inverse()
	offer.hand_left_local = inv_support * fitted[0]
	offer.hand_right_local = inv_support * fitted[1]


## World grip for one ledge-hang hand near `edge_xz` (a point on the lip's front
## line; its y is ignored), within LEDGE_HAND_MAX_LIP_DELTA of `top_y`. Returns
## {"transform": Transform3D} with the #129 axes (+Y lip normal, -Z fingers over
## the top, hooked LEDGE_HAND_HOOK_DEGREES), or {} when there is no lip to grip.
func fit_ledge_hand(
	space: PhysicsDirectSpaceState3D,
	mask: int,
	exclude: Array[RID],
	support: Node3D,
	edge_xz: Vector3,
	travel_direction: Vector3,
	top_y: float
) -> Dictionary:
	var grip := _fit_ledge_hand_once(space, mask, exclude, support, edge_xz, travel_direction, top_y)
	if grip.is_empty():
		return grip
	# A palm straddling a step in the lip slides onto the level under its centre.
	var lateral := Vector3(travel_direction.x, 0.0, travel_direction.z).normalized().cross(Vector3.UP).normalized()
	var center_y: float = (grip["transform"] as Transform3D).origin.y
	for side: float in [-1.0, 1.0]:
		var edge := _fit_ledge_hand_once(
			space, mask, exclude, support, edge_xz + lateral * (LEDGE_HAND_HALF_WIDTH * side),
			travel_direction, top_y
		)
		var edge_y: float = (edge["transform"] as Transform3D).origin.y if not edge.is_empty() else -INF
		if absf(edge_y - center_y) > LEDGE_HAND_LEVEL_TOLERANCE:
			var moved := _fit_ledge_hand_once(
				space, mask, exclude, support, edge_xz - lateral * (LEDGE_HAND_HALF_WIDTH * 1.5 * side),
				travel_direction, top_y
			)
			if moved.is_empty() or absf((moved["transform"] as Transform3D).origin.y - center_y) > LEDGE_HAND_LEVEL_TOLERANCE:
				return {}
			return moved
	return grip


func _fit_ledge_hand_once(
	space: PhysicsDirectSpaceState3D,
	mask: int,
	exclude: Array[RID],
	support: Node3D,
	edge_xz: Vector3,
	travel_direction: Vector3,
	top_y: float
) -> Dictionary:
	var forward := Vector3(travel_direction.x, 0.0, travel_direction.z)
	if forward.length_squared() < 0.0001 or space == null:
		return {}
	forward = forward.normalized()
	var hand_xz := Vector3(edge_xz.x, 0.0, edge_xz.z)
	# Front face at this hand, below the lowest lip it may grip.
	var face_y := top_y - LEDGE_HAND_MAX_LIP_DELTA - 0.04
	var face_hit := _raycast(
		space,
		Vector3(hand_xz.x, face_y, hand_xz.z) - forward * 0.30,
		Vector3(hand_xz.x, face_y, hand_xz.z) + forward * 0.30,
		mask,
		exclude
	)
	var face := hand_xz
	if not face_hit.is_empty() and _is_grip_surface(face_hit.get("collider"), support):
		var face_pos: Vector3 = face_hit["position"]
		face = Vector3(face_pos.x, 0.0, face_pos.z)
	var grip_xz := face + forward * LEDGE_HAND_EDGE_INSET
	var lip_hit := _raycast(
		space,
		Vector3(grip_xz.x, top_y + LEDGE_HAND_MAX_LIP_DELTA + 0.10, grip_xz.z),
		Vector3(grip_xz.x, top_y - LEDGE_HAND_MAX_LIP_DELTA - 0.10, grip_xz.z),
		mask,
		exclude
	)
	if lip_hit.is_empty() or not _is_grip_surface(lip_hit.get("collider"), support):
		return {}
	var lip_pos: Vector3 = lip_hit["position"]
	var lip_normal: Vector3 = (lip_hit["normal"] as Vector3).normalized()
	if absf(lip_pos.y - top_y) > LEDGE_HAND_MAX_LIP_DELTA \
			or lip_normal.angle_to(Vector3.UP) > deg_to_rad(max_surface_slope_degrees):
		return {}
	var hand_forward := (forward - lip_normal * forward.dot(lip_normal)).normalized()
	var hand_right := hand_forward.cross(lip_normal).normalized()
	var basis := Basis(hand_right, lip_normal, -hand_forward).orthonormalized()
	basis = basis.rotated(hand_right, deg_to_rad(LEDGE_HAND_HOOK_DEGREES)).orthonormalized()
	return {"transform": Transform3D(basis, Vector3(grip_xz.x, lip_pos.y, grip_xz.z))}


## A hand may grip the support itself or static geometry butted against it.
## Moving supports only accept themselves, since targets follow the support.
func _is_grip_surface(collider: Object, support: Node3D) -> bool:
	if collider == support:
		return true
	if support is AnimatableBody3D or not support is StaticBody3D:
		return false
	return collider is StaticBody3D and not collider is AnimatableBody3D


func _raycast(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	mask: int,
	exclude: Array[RID]
) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	query.hit_from_inside = false
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space.intersect_ray(query)


func _is_capsule_clear(
	space: PhysicsDirectSpaceState3D,
	feet_world: Vector3,
	radius: float,
	height: float,
	mask: int,
	exclude: Array[RID]
) -> bool:
	_clearance_capsule.radius = maxf(0.12, radius)
	_clearance_capsule.height = maxf(_clearance_capsule.radius * 2.0 + 0.02, height)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _clearance_capsule
	query.transform = Transform3D(
		Basis.IDENTITY,
		feet_world + Vector3.UP * (_clearance_capsule.height * 0.5)
	)
	query.collision_mask = mask
	query.exclude = exclude
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space.intersect_shape(query, 1).is_empty()
