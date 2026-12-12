extends RefCounted

## Ray based geometry queries for climbable wall assemblies and collision-backed
## adaptive supports. Existing wall queries require an authored `climbable_wall`
## root; adaptive queries can also discover untagged physics bodies. These queries
## report geometry only and never move or authorize the runner.

const WORLD_MASK: int = 1
const FACE_MIN_ALIGNMENT: float = 0.72
const FACE_MAX_VERTICAL_NORMAL: float = 0.32
const CONTACT_SAMPLE_STEP: float = 0.105
const CONTACT_MAX_RADIUS: float = 0.72
const CONTACT_MAX_SAMPLES_PER_AXIS: int = 11
const FRONT_INSET: float = 0.025
const FACE_PROBE_DEPTH: float = 0.62
const TOP_SEARCH_ABOVE_FACE: float = 0.19
const TOP_SEARCH_BELOW_FACE: float = 0.07
const CONTACT_DEDUP_DISTANCE: float = 0.075
const CONTACT_WIDTH_MIN: float = 0.085
const ADAPTIVE_MAX_FACE_REACH: float = 1.15
const UNDERSIDE_EDGE_REACH: float = 0.23
const UNDERSIDE_CONTACT_SCAN_RADIUS: float = 0.40
const UNDERSIDE_EDGE_CHECK_COUNT: int = 4
const CONTACT_SURFACE_TOLERANCE: float = 0.03


static func owns_collider(collider: Object) -> bool:
	return _find_climbable_root(collider as Node) != null


## Finds the first visible wall face in `direction`. World layer 1 is queried so
## an unmarked collider in front of a climbable assembly blocks the grab.
## `direction` points from the runner toward the wall.
static func find_face(runner: CharacterBody3D, direction: Vector3, reach: float) -> Dictionary:
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree():
		return {}
	if reach <= 0.0:
		return {}
	return find_face_from(runner, _runner_center(runner), direction, reach)


## Finds a nearby collision-backed face for Adaptive traversal. Authored walls
## keep their root constraint; untagged StaticBody3D and AnimatableBody3D faces
## are returned with `wall == null` and their hit body in `support`.
static func find_adaptive_face(runner: CharacterBody3D, direction: Vector3, reach: float) -> Dictionary:
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree():
		return {}
	return find_adaptive_face_from(runner, _runner_center(runner), direction, reach)


## Queries a wall face from a chosen point. The tower corner route uses this to
## inspect the adjoining face before moving Chibi around the outside corner.
## `required_wall` can constrain the result to the same authored assembly.
static func find_face_from(runner: CharacterBody3D, origin: Vector3, direction: Vector3, reach: float, required_wall: Node3D = null) -> Dictionary:
	return _find_face_from(runner, origin, direction, reach, required_wall, false)


## Adaptive counterpart to `find_face_from`. The nearest World collider still
## occludes farther candidates. `required_support` constrains transfer queries.
static func find_adaptive_face_from(
	runner: CharacterBody3D, origin: Vector3, direction: Vector3, reach: float,
	required_support: Node3D = null
) -> Dictionary:
	if reach <= 0.0:
		return {}
	return _find_face_from(
		runner, origin, direction, minf(reach, ADAPTIVE_MAX_FACE_REACH),
		required_support, true
	)


static func _find_face_from(
	runner: CharacterBody3D, origin: Vector3, direction: Vector3, reach: float,
	required_support: Node3D, allow_untagged: bool
) -> Dictionary:
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree() or reach <= 0.0:
		return {}

	var heading := Vector3(direction.x, 0.0, direction.z)
	if heading.length_squared() < 0.0001:
		return {}
	heading = heading.normalized()
	var hit := _ray(runner, origin, origin + heading * reach)
	if hit.is_empty():
		return {}

	var collider := hit.get("collider") as Node3D
	var wall := _find_climbable_root(collider)
	if wall == null and not allow_untagged:
		return {}
	if required_support != null:
		if allow_untagged:
			if wall != required_support and collider != required_support:
				return {}
		elif wall != required_support:
			return {}
	var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
	var horizontal_normal := Vector3(hit_normal.x, 0.0, hit_normal.z)
	if horizontal_normal.length_squared() < 0.0001 or absf(hit_normal.normalized().dot(Vector3.UP)) > FACE_MAX_VERTICAL_NORMAL:
		return {}
	horizontal_normal = horizontal_normal.normalized()
	# Reject glancing hits at corners and side faces; a valid face points back
	# toward the approach vector with a clear margin.
	if heading.dot(horizontal_normal) > -FACE_MIN_ALIGNMENT:
		return {}

	var right := Vector3.UP.cross(horizontal_normal).normalized()
	if right.length_squared() < 0.5:
		return {}
	if allow_untagged and not _is_supported_body(collider):
		return {}
	var hit_point: Vector3 = hit.get("position", Vector3.ZERO)
	return {
		"wall": wall,
		"point": hit_point,
		"normal": horizontal_normal,
		"right": right,
		"up": Vector3.UP,
		"collider": collider,
		"support": collider,
		"local_point": wall.to_local(hit_point) if wall != null else Vector3.ZERO,
		"support_local_point": collider.to_local(hit_point) if collider != null else Vector3.ZERO,
		"support_local_normal": _world_normal_to_local(collider, horizontal_normal),
		"adaptive": allow_untagged,
		"root_constrained": wall != null,
	}


## Finds actual upward support faces close to a requested grip target. Samples
## stay in the face frame, but ray depth is clipped around the detected face so
## protrusions and seams can vary in depth without wandering behind the wall.
## Results are deterministically sorted and deduplicated.
static func find_contacts(runner: CharacterBody3D, face: Dictionary, center: Vector3, radius: float) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree() or face.is_empty():
		return contacts
	var wall := face.get("wall") as Node3D
	var adaptive := bool(face.get("adaptive", false))
	var root_constrained := bool(face.get("root_constrained", wall != null))
	if root_constrained and (wall == null or not is_instance_valid(wall)):
		return contacts
	var normal: Vector3 = face.get("normal", Vector3.ZERO)
	normal.y = 0.0
	if normal.length_squared() < 0.0001:
		return contacts
	normal = normal.normalized()
	var right: Vector3 = face.get("right", Vector3.UP.cross(normal))
	right.y = 0.0
	if right.length_squared() < 0.0001:
		right = Vector3.UP.cross(normal)
	right = right.normalized()
	var face_point: Vector3 = face.get("point", center)
	var sample_radius := clampf(absf(radius), 0.08, CONTACT_MAX_RADIUS)
	var sample_offsets := _sample_offsets(sample_radius)
	var center_depth := clampf((center - face_point).dot(normal), -0.18, 0.38)
	var scan_center := center - normal * ((center - face_point).dot(normal) - center_depth)
	var min_support_y := center.y - sample_radius - 0.035
	var max_support_y := center.y + sample_radius + 0.035

	var candidates: Array[Dictionary] = []
	for x_index in sample_offsets.size():
		var lateral: float = sample_offsets[x_index]
		for y_index in sample_offsets.size():
			var vertical: float = sample_offsets[y_index]
			var origin := scan_center + right * lateral + Vector3.UP * vertical + normal * FACE_PROBE_DEPTH
			var face_hit := _ray(runner, origin, origin - normal * (FACE_PROBE_DEPTH * 2.0 + 0.08))
			if face_hit.is_empty():
				continue
			var face_hit_collider := face_hit.get("collider") as Node3D
			if (root_constrained and _find_climbable_root(face_hit_collider) != wall) \
				or (not root_constrained and not adaptive):
				continue
			if adaptive and not _is_supported_body(face_hit_collider):
				continue
			var front_normal: Vector3 = face_hit.get("normal", Vector3.ZERO)
			if absf(front_normal.normalized().dot(Vector3.UP)) > FACE_MAX_VERTICAL_NORMAL:
				continue
			front_normal.y = 0.0
			if front_normal.length_squared() < 0.0001:
				continue
			front_normal = front_normal.normalized()
			if absf(front_normal.dot(normal)) < 0.72 or absf(front_normal.y) > FACE_MAX_VERTICAL_NORMAL:
				continue
			# Samples are close to the desired grip height. A downward column at
			# the front inset discovers the actual top cap/lip, not the broad wall.
			var front_edge: Vector3 = face_hit.get("position", Vector3.ZERO) - front_normal * FRONT_INSET
			# Search only close above this particular vertical sample. This finds
			# each tier independently instead of letting an upper lip hide lower ones.
			var support_from_y := minf(max_support_y + 0.08, face_hit["position"].y + TOP_SEARCH_ABOVE_FACE)
			var support_to_y := maxf(min_support_y - 0.08, face_hit["position"].y - TOP_SEARCH_BELOW_FACE)
			if support_from_y <= support_to_y:
				continue
			var support_from := Vector3(front_edge.x, support_from_y, front_edge.z)
			var support_to := Vector3(front_edge.x, support_to_y, front_edge.z)
			var support_hit := _ray(runner, support_from, support_to)
			if support_hit.is_empty():
				continue
			var support_collider := support_hit.get("collider") as Node3D
			if adaptive:
				if not _is_supported_body(support_collider) \
					or (root_constrained and _find_climbable_root(support_collider) != wall):
					continue
			else:
				if not support_collider is StaticBody3D or _find_climbable_root(support_collider) != wall:
					continue
			var support_point: Vector3 = support_hit.get("position", Vector3.ZERO)
			var top_normal: Vector3 = support_hit.get("normal", Vector3.ZERO).normalized()
			if top_normal.dot(Vector3.UP) < 0.84:
				continue
			if support_point.y < min_support_y or support_point.y > max_support_y:
				continue
			# Confirm the lip has a front face directly below the support and an
			# open approach above it. This filters top-like hits on backsides,
			# narrow corners, and distant top caps reached only by a long scan.
			if not _has_open_lip_approach(
				runner, wall, support_point, front_normal, root_constrained, adaptive
			):
				continue
			var face_edge_hit := _ray(
				runner,
				support_point + front_normal * 0.20 - Vector3.UP * 0.035,
				support_point - front_normal * 0.035 - Vector3.UP * 0.035
			)
			var edge_collider := face_edge_hit.get("collider") as Node3D
			if face_edge_hit.is_empty():
				continue
			if adaptive:
				if not _is_supported_body(edge_collider) \
					or (root_constrained and _find_climbable_root(edge_collider) != wall):
					continue
			elif _find_climbable_root(edge_collider) != wall:
				continue
			var edge_normal: Vector3 = face_edge_hit.get("normal", Vector3.ZERO)
			edge_normal.y = 0.0
			if edge_normal.length_squared() < 0.0001 or edge_normal.normalized().dot(front_normal) < 0.70:
				continue
			var face_point_hit: Vector3 = face_hit.get("position", Vector3.ZERO)
			candidates.append({
				"point": support_point,
				"normal": front_normal,
				"top_normal": top_normal,
				"collider": support_collider,
				"wall": wall,
				"local_point": wall.to_local(support_point) if wall != null else Vector3.ZERO,
				"collider_local_point": support_collider.to_local(support_point),
				"support_local_point": support_collider.to_local(support_point),
				"support_local_normal": _world_normal_to_local(support_collider, front_normal),
				"support_local_top_normal": _world_normal_to_local(support_collider, top_normal),
				"surface_normal": top_normal,
				"face_collider": face_hit_collider,
				"face_local_point": face_hit_collider.to_local(face_point_hit),
				"face_local_normal": _world_normal_to_local(face_hit_collider, front_normal),
				"contact_kind": &"lip",
				"depth": (support_point - face_point).dot(normal),
				"sample_x": x_index,
				"sample_y": y_index,
			})

	if candidates.is_empty():
		return contacts
	# Require a neighboring contact across at least a hand-sized width. Adjacent
	# samples may sit on separate box colliders, which is expected at seams.
	for candidate in candidates:
		var has_width := false
		for neighbor in candidates:
			if neighbor == candidate:
				continue
			var delta: Vector3 = neighbor["point"] - candidate["point"]
			var side_distance := absf(delta.dot(right))
			var vertical_distance := absf(delta.y)
			var depth_distance := absf(delta.dot(normal))
			if side_distance >= CONTACT_WIDTH_MIN and side_distance <= 0.24 and vertical_distance <= 0.12 and depth_distance <= 0.15:
				has_width = true
				break
		if has_width:
			var duplicate := false
			for existing in contacts:
				if existing["point"].distance_to(candidate["point"]) < CONTACT_DEDUP_DISTANCE:
					duplicate = true
					break
			if not duplicate:
				contacts.append(candidate)

	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_side: float = (a["point"] as Vector3).dot(right)
		var b_side: float = (b["point"] as Vector3).dot(right)
		if not is_equal_approx(a_side, b_side):
			return a_side < b_side
		if not is_equal_approx(a["point"].y, b["point"].y):
			return a["point"].y < b["point"].y
		return a["depth"] < b["depth"]
	)
	return contacts


## Explicit Adaptive wrapper so callers don't need to mutate or annotate a face.
static func find_adaptive_contacts(
	runner: CharacterBody3D, face: Dictionary, center: Vector3, radius: float
) -> Array[Dictionary]:
	if face.is_empty():
		return []
	var adaptive_face := face.duplicate()
	adaptive_face["adaptive"] = true
	return find_contacts(runner, adaptive_face, center, radius)


static func _has_open_lip_approach(
	runner: CharacterBody3D, wall: Node3D, support_point: Vector3, normal: Vector3,
	root_constrained: bool, adaptive: bool
) -> bool:
	# A short vertical probe above the support must be clear. The support ray
	# itself established the top; this detects shelves/ceilings right above it.
	var clear_from := support_point + Vector3.UP * 0.16
	var clear_to := support_point + Vector3.UP * 0.045
	var overhead := _ray(runner, clear_from, clear_to)
	if not overhead.is_empty():
		return false
	# Retread toward the lip at just below its top. The nearest surface must be
	# the same assembly, on the same outward-facing side.
	var approach_from := support_point + normal * 0.24 - Vector3.UP * 0.035
	var approach_to := support_point - normal * 0.04 - Vector3.UP * 0.035
	var approach := _ray(runner, approach_from, approach_to)
	var approach_collider := approach.get("collider") as Node3D
	if approach.is_empty():
		return false
	if adaptive:
		if not _is_supported_body(approach_collider) \
			or (root_constrained and _find_climbable_root(approach_collider) != wall):
			return false
	elif _find_climbable_root(approach_collider) != wall:
		return false
	var approach_normal: Vector3 = approach.get("normal", Vector3.ZERO)
	approach_normal.y = 0.0
	return approach_normal.length_squared() > 0.0001 and approach_normal.normalized().dot(normal) >= 0.70


## Finds reachable, collision-backed underside surfaces with a nearby real edge
## for the hand to wrap. Broad smooth undersides without an edge within 23 cm
## return no contact. This is a bounded geometry offer; the controller still
## checks rig reach, capsule clearance, state and input before accepting it.
static func find_adaptive_underside_contacts(
	runner: CharacterBody3D, center: Vector3, radius: float,
	outward_direction: Vector3 = Vector3.FORWARD
) -> Array[Dictionary]:
	var contacts: Array[Dictionary] = []
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree():
		return contacts
	# This query can run during repeated airborne catch probes. Keep its ray
	# budget bounded: at most 37 underside samples, then four candidates receive
	# at most four side-edge probes each.
	var requested_radius := clampf(absf(radius), 0.08, CONTACT_MAX_RADIUS)
	var sample_radius := minf(requested_radius, UNDERSIDE_CONTACT_SCAN_RADIUS)
	var offsets := _underside_sample_offsets(sample_radius)
	var vertical_reach := clampf(sample_radius, 0.08, 0.20)
	var up := Vector3.UP
	var desired_outward := Vector3(outward_direction.x, 0.0, outward_direction.z)
	if desired_outward.length_squared() < 0.0001:
		desired_outward = Vector3.FORWARD
	desired_outward = desired_outward.normalized()
	var horizontal_axes: Array[Vector3] = [Vector3.RIGHT, Vector3.FORWARD]
	var underside_hits: Array[Dictionary] = []
	for x_index in offsets.size():
		for z_index in offsets.size():
			var x_offset: float = offsets[x_index]
			var z_offset: float = offsets[z_index]
			var sample := center + Vector3(x_offset, 0.0, z_offset)
			if sample.distance_squared_to(center) > sample_radius * sample_radius:
				continue
			var hit := _ray(runner, sample - up * vertical_reach, sample + up * vertical_reach)
			if hit.is_empty():
				continue
			var collider := hit.get("collider") as Node3D
			if not _is_supported_body(collider):
				continue
			var surface_normal: Vector3 = hit.get("normal", Vector3.ZERO).normalized()
			if surface_normal.dot(Vector3.DOWN) < 0.84:
				continue
			var point: Vector3 = hit.get("position", Vector3.ZERO)
			var horizontal_delta := Vector2(point.x - center.x, point.z - center.z)
			if horizontal_delta.length_squared() > sample_radius * sample_radius + 0.001:
				continue
			var duplicate := false
			for existing in underside_hits:
				if existing["collider"] == collider \
						and existing["point"].distance_squared_to(point) < CONTACT_DEDUP_DISTANCE * CONTACT_DEDUP_DISTANCE:
					duplicate = true
					break
			if not duplicate:
				underside_hits.append({
					"point": point,
					"surface_normal": surface_normal,
					"collider": collider,
					"sample_x": x_index,
					"sample_y": z_index,
				})
	underside_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["point"] as Vector3).distance_squared_to(center) \
			< (b["point"] as Vector3).distance_squared_to(center)
	)
	var checked_edges := 0
	for underside_hit in underside_hits:
		if checked_edges >= UNDERSIDE_EDGE_CHECK_COUNT:
			break
		checked_edges += 1
		var collider := underside_hit["collider"] as Node3D
		var point: Vector3 = underside_hit["point"]
		var surface_normal: Vector3 = underside_hit["surface_normal"]
		var edge := _find_nearby_underside_edge(
			runner, collider, point, horizontal_axes, desired_outward
		)
		if edge.is_empty():
			continue
		var wall := _find_climbable_root(collider)
		var edge_point: Vector3 = edge["point"]
		var edge_normal: Vector3 = edge["normal"]
		var candidate := {
			"point": point,
			"normal": edge_normal,
			"top_normal": surface_normal,
			"surface_normal": surface_normal,
			"collider": collider,
			"wall": wall,
			"local_point": wall.to_local(point) if wall != null else Vector3.ZERO,
			"collider_local_point": collider.to_local(point),
			"support_local_point": collider.to_local(point),
			"support_local_normal": _world_normal_to_local(collider, edge_normal),
			"support_local_top_normal": _world_normal_to_local(collider, surface_normal),
			"face_collider": collider,
			"face_local_point": collider.to_local(edge_point),
			"face_local_normal": _world_normal_to_local(collider, edge_normal),
			"edge_point": edge_point,
			"edge_normal": edge_normal,
			"contact_kind": &"underside",
			"sample_x": underside_hit["sample_x"],
			"sample_y": underside_hit["sample_y"],
		}
		var duplicate := false
		for existing in contacts:
			if existing["point"].distance_to(candidate["point"]) < CONTACT_DEDUP_DISTANCE:
				duplicate = true
				break
		if not duplicate:
			contacts.append(candidate)
	contacts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_distance: float = (a["point"] as Vector3).distance_squared_to(center)
		var b_distance: float = (b["point"] as Vector3).distance_squared_to(center)
		if not is_equal_approx(a_distance, b_distance):
			return a_distance < b_distance
		return (a["point"] as Vector3).x < (b["point"] as Vector3).x
	)
	return contacts


## A flat shoe needs a continuous patch facing the hip. Keep this out of
## hand and mantle searches: a press is not an upward-facing grip.
static func find_wall_press(
	runner: CharacterBody3D, origin: Vector3, outward: Vector3, reach: float
) -> Dictionary:
	if reach <= 0.0 or not outward.is_normalized() or absf(outward.y) > FACE_MAX_VERTICAL_NORMAL:
		return {}
	var hit := _ray(runner, origin, origin - outward * reach)
	var body := hit.get("collider") as Node3D
	var normal: Vector3 = hit.get("normal", Vector3.ZERO)
	if not _is_supported_body(body) or normal.dot(outward) < 0.95:
		return {}
	var point: Vector3 = hit["position"]
	if not _press_patch_is_clear(runner, body, point, normal, point.distance_to(origin)):
		return {}
	var local_normal := _world_normal_to_local(body, normal)
	return {
		"collider": body, "point": point, "normal": normal,
		"top_normal": normal, "surface_normal": normal, "contact_kind": &"wall_press",
		"support_local_point": body.to_local(point), "collider_local_point": body.to_local(point),
		"support_local_normal": local_normal,
		"support_local_top_normal": local_normal,
	}


static func _press_patch_is_clear(
	runner: CharacterBody3D, body: Node3D, point: Vector3, normal: Vector3, depth: float
) -> bool:
	if absf(normal.y) > FACE_MAX_VERTICAL_NORMAL or depth <= 0.0:
		return false
	var right := Vector3.UP.cross(normal).normalized()
	var up := normal.cross(right)
	for offset: Vector3 in [right * 0.03, -right * 0.03, up * 0.04, -up * 0.04]:
		var target := point + offset
		var sample := _ray(runner, target + normal * depth, target - normal * 0.015)
		if sample.get("collider") != body or (sample.get("normal", Vector3.ZERO) as Vector3).dot(normal) < 0.95 \
				or (sample["position"] as Vector3).distance_to(target) > 0.015:
			return false
	return true


## Reprojects a previously accepted adaptive anchor through its physics body's
## current transform. Invalid, removed or occluded supports return an empty dict.
static func resolve_adaptive_contact(runner: CharacterBody3D, contact: Dictionary) -> Dictionary:
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree() or contact.is_empty():
		return {}
	var raw_collider: Variant = contact.get("collider")
	if not is_instance_valid(raw_collider):
		return {}
	var collider := raw_collider as Node3D
	if not _is_supported_body(collider):
		return {}
	var local_point: Vector3 = contact.get("support_local_point", contact.get("collider_local_point", Vector3.ZERO))
	var local_surface_normal: Vector3 = contact.get("support_local_top_normal", Vector3.ZERO)
	if local_surface_normal.length_squared() < 0.0001:
		local_surface_normal = contact.get("support_local_normal", Vector3.UP)
	var surface_normal := _local_normal_to_world(collider, local_surface_normal)
	if surface_normal.length_squared() < 0.5:
		return {}
	var resolved := contact.duplicate()
	resolved["point"] = collider.to_global(local_point)
	resolved["top_normal"] = surface_normal
	resolved["surface_normal"] = surface_normal
	if contact.has("support_local_normal"):
		resolved["normal"] = _local_normal_to_world(
			collider, contact.get("support_local_normal", Vector3.ZERO)
		)
	return resolved


## Reprojects an adaptive face query through its moving support transform and
## confirms the visible collision still presents the same outward-facing side.
static func resolve_adaptive_face(runner: CharacterBody3D, face: Dictionary) -> Dictionary:
	if runner == null or not is_instance_valid(runner) or not runner.is_inside_tree() or face.is_empty():
		return {}
	var raw_support: Variant = face.get("support", face.get("collider"))
	if not is_instance_valid(raw_support):
		return {}
	var support := raw_support as Node3D
	if not _is_supported_body(support) or not support.is_inside_tree():
		return {}
	var local_point: Vector3 = face.get("support_local_point", Vector3.ZERO)
	var local_normal: Vector3 = face.get("support_local_normal", Vector3.ZERO)
	var point := support.to_global(local_point)
	var normal := _local_normal_to_world(support, local_normal)
	var horizontal_normal := Vector3(normal.x, 0.0, normal.z)
	if horizontal_normal.length_squared() < 0.0001:
		return {}
	horizontal_normal = horizontal_normal.normalized()
	var hit := _ray(runner, point + horizontal_normal * 0.16, point - horizontal_normal * 0.04)
	if hit.get("collider") != support:
		return {}
	var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
	var hit_horizontal := Vector3(hit_normal.x, 0.0, hit_normal.z)
	if hit_horizontal.length_squared() < 0.0001 \
		or hit_horizontal.normalized().dot(horizontal_normal) < 0.70:
		return {}
	var resolved := face.duplicate()
	resolved["point"] = point
	resolved["normal"] = horizontal_normal
	resolved["right"] = Vector3.UP.cross(horizontal_normal).normalized()
	resolved["up"] = Vector3.UP
	return resolved


## Checks the resolved support surface against current world collision. This is
## suitable for revalidation on moving supports; it does not move the runner.
static func validate_adaptive_contact(runner: CharacterBody3D, contact: Dictionary) -> bool:
	var resolved := resolve_adaptive_contact(runner, contact)
	if resolved.is_empty():
		return false
	var collider := resolved.get("collider") as Node3D
	var point: Vector3 = resolved["point"]
	var surface_normal: Vector3 = resolved["surface_normal"]
	var hit := _ray(
		runner,
		point + surface_normal * CONTACT_SURFACE_TOLERANCE,
		point - surface_normal * CONTACT_SURFACE_TOLERANCE
	)
	if hit.is_empty() or hit.get("collider") != collider:
		return false
	var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO).normalized()
	if hit_normal.dot(surface_normal) < 0.84 \
		or (hit.get("position", point) as Vector3).distance_to(point) > CONTACT_SURFACE_TOLERANCE:
		return false
	if contact.get("contact_kind") == &"wall_press":
		return _press_patch_is_clear(runner, collider, point, surface_normal, 0.06)
	if contact.has("face_collider"):
		var face_collider := contact.get("face_collider") as Node3D
		if not _is_supported_body(face_collider) or not face_collider.is_inside_tree():
			return false
		var face_point := face_collider.to_global(contact.get("face_local_point", Vector3.ZERO))
		var face_normal := _local_normal_to_world(
			face_collider, contact.get("face_local_normal", Vector3.ZERO)
		)
		var face_hit := _ray(runner, face_point + face_normal * 0.16, face_point - face_normal * 0.04)
		if face_hit.get("collider") != face_collider:
			return false
		var resolved_face_normal: Vector3 = face_hit.get("normal", Vector3.ZERO).normalized()
		if resolved_face_normal.dot(face_normal) < 0.70:
			return false
	return true


static func _find_nearby_underside_edge(
	runner: CharacterBody3D, collider: Node3D, point: Vector3,
	axes: Array[Vector3], desired_outward: Vector3
) -> Dictionary:
	# Probe just above the underside plane from four nearby directions. A narrow
	# branch/bar exposes a side face within reach; an uninterrupted broad ceiling
	# does not.
	for axis in axes:
		for sign in [-1.0, 1.0]:
			var direction: Vector3 = axis * sign
			var from := point + direction * (UNDERSIDE_EDGE_REACH + 0.04) + Vector3.UP * 0.025
			var to := point + Vector3.UP * 0.025
			var hit := _ray(runner, from, to)
			if hit.get("collider") != collider:
				continue
			var edge_normal: Vector3 = hit.get("normal", Vector3.ZERO)
			edge_normal.y = 0.0
			if edge_normal.length_squared() < 0.0001:
				continue
			edge_normal = edge_normal.normalized()
			if edge_normal.dot(direction) < 0.70 or edge_normal.dot(desired_outward) < 0.70:
				continue
			var edge_point: Vector3 = hit.get("position", point)
			if edge_point.distance_to(point) <= UNDERSIDE_EDGE_REACH:
				return {"point": edge_point, "normal": edge_normal}
	return {}


static func _sample_offsets(radius: float) -> Array[float]:
	var count := clampi(int(ceil((radius * 2.0) / CONTACT_SAMPLE_STEP)) + 1, 3, CONTACT_MAX_SAMPLES_PER_AXIS)
	if count % 2 == 0:
		count = mini(count + 1, CONTACT_MAX_SAMPLES_PER_AXIS)
	var offsets: Array[float] = []
	for i in count:
		offsets.append(lerpf(-radius, radius, float(i) / float(count - 1)))
	return offsets


static func _underside_sample_offsets(radius: float) -> Array[float]:
	# Seven points per axis suffice for the 40 cm catch envelope while keeping a
	# narrow bar from falling between neighboring collision samples.
	var count := clampi(int(ceil((radius * 2.0) / 0.133)) + 1, 3, 7)
	if count % 2 == 0:
		count = mini(count + 1, 7)
	var offsets: Array[float] = []
	for index in count:
		offsets.append(lerpf(-radius, radius, float(index) / float(count - 1)))
	return offsets


static func _runner_center(runner: CharacterBody3D) -> Vector3:
	if runner.has_method("get_capsule_center"):
		return runner.call("get_capsule_center") as Vector3
	return runner.global_position + Vector3.UP * 0.60


static func _find_climbable_root(node: Node) -> Node3D:
	var current := node
	while current != null:
		if current is Node3D and current.is_in_group("climbable_wall"):
			return current as Node3D
		current = current.get_parent()
	return null


static func _is_supported_body(node: Object) -> bool:
	if node == null or not is_instance_valid(node) \
			or not (node is StaticBody3D or node is AnimatableBody3D):
		return false
	var current := node as Node
	while current != null:
		if current.has_meta(&"parkour_top_station"):
			return false
		current = current.get_parent()
	return true


static func _matches_support_root(node: Node, wall: Node3D, root_constrained: bool) -> bool:
	if not _is_supported_body(node):
		return false
	return not root_constrained or _find_climbable_root(node) == wall


## Map a world normal into an affine body's local normal frame. The transpose is
## the inverse normal transform for rigid and scaled collision supports.
static func _world_normal_to_local(support: Node3D, world_normal: Vector3) -> Vector3:
	if support == null or not is_instance_valid(support):
		return world_normal.normalized()
	var local_normal := support.global_basis.transposed() * world_normal
	return local_normal.normalized() if local_normal.length_squared() > 0.0001 else Vector3.ZERO


static func _local_normal_to_world(support: Node3D, local_normal: Vector3) -> Vector3:
	if support == null or not is_instance_valid(support):
		return local_normal.normalized()
	var world_normal := support.global_basis.inverse().transposed() * local_normal
	return world_normal.normalized() if world_normal.length_squared() > 0.0001 else Vector3.ZERO


static func _ray(runner: CharacterBody3D, from: Vector3, to: Vector3) -> Dictionary:
	var world := runner.get_world_3d()
	if world == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK, [runner.get_rid()])
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return world.direct_space_state.intersect_ray(query)
