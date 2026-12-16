class_name ShWallRunProbe
extends RefCounted

## Stateless physics probe that validates airborne side-wall run offers for a
## ShCharacter3D. Rejects non-vertical surfaces, short walls/fences, head-on
## approaches, insufficient speed/alignment, low floor clearance, and same-wall
## re-latches.

var detect_distance: float = 0.68
var continue_detect_distance: float = 0.82
var min_horizontal_speed: float = 2.4
var min_vertical_velocity: float = -7.8
var min_intent_along_wall: float = 0.38
var max_wall_slope_y: float = 0.28
var max_head_on_dot: float = 0.82
var min_wall_upper_check: float = 0.48
var min_floor_clearance: float = 0.22


func probe(
	character: ShCharacter3D,
	approach_direction: Vector3,
	collision_mask: int = 0,
	blocked_support_id: int = 0
) -> ShTraversalOffer:
	if character == null or not is_instance_valid(character) or not character.is_inside_tree():
		return ShTraversalOffer.rejected(&"no_character")
	var world := character.get_world_3d()
	if world == null:
		return ShTraversalOffer.rejected(&"no_world")
	var space := world.direct_space_state
	if space == null:
		return ShTraversalOffer.rejected(&"no_space")

	if character.get_locomotion_state_key() != ShCharacter3D.AIRBORNE_KEY and character.is_on_floor():
		return ShTraversalOffer.rejected(&"not_airborne")
	if character.velocity.y < min_vertical_velocity:
		return ShTraversalOffer.rejected(&"falling_too_fast")

	var horiz_vel := Vector3(character.velocity.x, 0.0, character.velocity.z)
	var horiz_speed := horiz_vel.length()
	if horiz_speed < min_horizontal_speed:
		return ShTraversalOffer.rejected(&"too_slow")

	var flat_intent := Vector3(approach_direction.x, 0.0, approach_direction.z)
	if flat_intent.length_squared() < 0.0001:
		return ShTraversalOffer.rejected(&"no_direction")
	flat_intent = flat_intent.normalized()

	var mask := collision_mask if collision_mask != 0 else character.collision_mask
	var exclude: Array[RID] = [character.get_rid()]
	var feet := character.global_position
	var height := character.get_standing_capsule_height()
	var center := feet + Vector3.UP * (height * 0.5)

	# Require clear space below feet so grounded or barely-airborne jumps don't snap to walls.
	if min_floor_clearance > 0.0:
		var floor_hit := _raycast(
			space,
			feet + Vector3.UP * 0.06,
			feet - Vector3.UP * min_floor_clearance,
			mask,
			exclude
		)
		if not floor_hit.is_empty():
			return ShTraversalOffer.rejected(&"too_close_to_floor")

	var horiz_dir := horiz_vel / horiz_speed
	var fwd := flat_intent
	var right := fwd.cross(Vector3.UP)
	if right.length_squared() < 0.0001:
		return ShTraversalOffer.rejected(&"no_direction")
	right = right.normalized()

	var side_rays: Array[Array] = [
		[right, detect_distance],
		[(right + fwd * 0.55).normalized(), detect_distance + 0.10],
		[-right, detect_distance],
		[(-right + fwd * 0.55).normalized(), detect_distance + 0.10],
	]

	var best_offer: ShTraversalOffer = null
	var best_dist := INF
	var last_reason: StringName = &"no_wall"

	for ray_spec: Array in side_rays:
		var ray_dir: Vector3 = ray_spec[0]
		var ray_len: float = ray_spec[1]
		var hit := _raycast(space, center, center + ray_dir * ray_len, mask, exclude)
		if hit.is_empty():
			continue

		var collider := hit.get("collider") as Node3D
		if collider == null or not is_instance_valid(collider) or not collider.is_inside_tree():
			last_reason = &"invalid_support"
			continue

		if blocked_support_id != 0 and collider.get_instance_id() == blocked_support_id:
			last_reason = &"same_wall_cooldown"
			continue

		var normal: Vector3 = hit["normal"]
		if absf(normal.y) >= max_wall_slope_y:
			last_reason = &"wall_too_steep"
			continue

		var wn_xz := Vector3(normal.x, 0.0, normal.z)
		if wn_xz.length_squared() < 0.0001:
			last_reason = &"wall_too_steep"
			continue
		wn_xz = wn_xz.normalized()

		var hit_pos: Vector3 = hit["position"]
		var wall_dist := (center - hit_pos).dot(wn_xz)
		if wall_dist > detect_distance:
			last_reason = &"wall_too_far"
			continue

		if absf(horiz_dir.dot(wn_xz)) >= max_head_on_dot:
			last_reason = &"too_head_on"
			continue

		var tangent := Vector3.UP.cross(wn_xz).normalized()
		var along_sign := 1.0 if tangent.dot(flat_intent) >= 0.0 else -1.0
		var run_dir := tangent * along_sign

		if flat_intent.dot(run_dir) < min_intent_along_wall:
			last_reason = &"not_aligned"
			continue

		if horiz_vel.dot(run_dir) < min_horizontal_speed * 0.55:
			last_reason = &"too_slow"
			continue

		# Verify wall continues above capsule center so short fences/bars are rejected.
		var upper_from := center + Vector3.UP * min_wall_upper_check
		var upper_hit := _raycast(
			space,
			upper_from,
			upper_from - wn_xz * (detect_distance + 0.16),
			mask,
			exclude
		)
		if upper_hit.is_empty():
			last_reason = &"wall_too_short"
			continue

		if wall_dist < best_dist:
			best_dist = wall_dist
			var run_right := run_dir.cross(Vector3.UP).normalized()
			var side := 1.0 if run_right.dot(-wn_xz) > 0.0 else -1.0
			var offer := ShTraversalOffer.new()
			offer.kind = ShTraversalOffer.Kind.WALL_RUN
			offer.support = weakref(collider)
			offer.support_id = collider.get_instance_id()
			offer.support_rid = hit.get("rid", RID())
			offer.front_hit_world = hit_pos
			offer.front_normal_world = wn_xz
			offer.travel_direction = run_dir
			offer.wall_side = side
			best_offer = offer

	if best_offer != null:
		return best_offer
	return ShTraversalOffer.rejected(last_reason)


func _raycast(
	space: PhysicsDirectSpaceState3D,
	from: Vector3,
	to: Vector3,
	mask: int,
	exclude: Array[RID]
) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	query.collide_with_areas = false
	query.hit_from_inside = false
	return space.intersect_ray(query)
