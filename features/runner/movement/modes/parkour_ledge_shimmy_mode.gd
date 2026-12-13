class_name ParkourLedgeShimmyMode
extends RefCounted

static func _try_start_shimmy(_actor: ParkourController, dir_sign: float) -> bool:
	var space := _actor.get_world_3d().direct_space_state
	var step_dist := _actor.config.ledge_shimmy_speed * _actor.config.ledge_shimmy_step_duration # ~0.35 m
	var samples := _sample_ledge_shimmy_path(_actor, space, dir_sign, step_dist)
	if samples.size() < 2:
		return false
	var start_normal: Vector3 = samples[0]["normal"]
	var end_normal: Vector3 = samples[samples.size() - 1]["normal"]
	_actor.shimmy_path_is_curved = start_normal.dot(end_normal) < cos(deg_to_rad(5.0))
	var step_duration := _actor.config.ledge_shimmy_step_duration
	var full_path_distance := _ledge_shimmy_path_distance(_actor, samples)
	if full_path_distance > 0.001 and full_path_distance < step_dist:
		step_duration *= full_path_distance / step_dist
	if _actor.shimmy_path_is_curved:
		var shorter_path := _trim_ledge_shimmy_path(_actor, samples, 0.21)
		var shorter_path_distance := _ledge_shimmy_path_distance(_actor, shorter_path)
		if shorter_path.size() >= 2 and full_path_distance > 0.001 and shorter_path_distance > 0.001:
			step_duration *= shorter_path_distance / full_path_distance
			samples = shorter_path
	_actor.shimmy_step_duration = step_duration
	_actor.shimmy_path_samples = samples
	_actor.shimmy_start_edge = samples[0]["edge"]
	_actor.shimmy_end_edge = samples[samples.size() - 1]["edge"]
	_actor.shimmy_phase = 0.0
	_actor._shimmy_direction_sign = dir_sign
	_actor._shimmy_returning = false
	_actor._ledge_transfer.clear_blocked_shimmy_direction()
	_actor._ledge_travel_velocity = (_actor.shimmy_end_edge - _actor.shimmy_start_edge).slide(Vector3.UP).normalized() * _actor.config.ledge_shimmy_speed
	if _actor.juice:
		_actor.juice.play_sfx("Shimmy")
	_actor._play_action("ShimmyR" if dir_sign > 0.0 else "ShimmyL", _actor.shimmy_step_duration)
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeShimmy"))
	return true

static func _ledge_shimmy_path_distance(_actor: ParkourController, samples: Array[Dictionary]) -> float:
	var distance := 0.0
	for index in range(1, samples.size()):
		var previous_feet: Vector3 = samples[index - 1]["feet"]
		var next_feet: Vector3 = samples[index]["feet"]
		distance += previous_feet.distance_to(next_feet)
	return distance

static func _trim_ledge_shimmy_path(_actor: ParkourController, samples: Array[Dictionary], max_distance: float) -> Array[Dictionary]:
	if samples.size() < 2 or max_distance <= 0.0 or _ledge_shimmy_path_distance(_actor, samples) <= max_distance:
		return samples.duplicate()

	var trimmed: Array[Dictionary] = [samples[0]]
	var travelled := 0.0
	for index in range(1, samples.size()):
		var previous: Dictionary = samples[index - 1]
		var next: Dictionary = samples[index]
		var previous_feet: Vector3 = previous["feet"]
		var next_feet: Vector3 = next["feet"]
		var segment_distance := previous_feet.distance_to(next_feet)
		if travelled + segment_distance >= max_distance:
			var previous_error := absf(max_distance - travelled)
			var next_error := absf(max_distance - travelled - segment_distance)
			if next_error < previous_error:
				trimmed.append(next)
			return trimmed
		trimmed.append(next)
		travelled += segment_distance
	return trimmed

static func _sample_ledge_shimmy_path(
	_actor: ParkourController,
	space: PhysicsDirectSpaceState3D, dir_sign: float, step_dist: float
) -> Array[Dictionary]:
	var samples: Array[Dictionary] = [_make_ledge_shimmy_sample(_actor,
		_actor.ledge_support, _actor.ledge_edge_point, _actor.ledge_wall_normal, _actor.ledge_wall_normal,
		_actor.ledge_capsule_pad, _actor.global_position
	)]
	var exclude: Array[RID] = [_actor.get_rid()]
	var previous_edge := _actor.ledge_edge_point
	var previous_raw_normal := _actor.ledge_wall_normal
	var previous_smooth_normal := _actor.ledge_wall_normal
	var previous_feet := _actor.global_position
	var support := _actor.ledge_support
	var sample_count := maxi(2, ceili(step_dist / 0.04))
	var sample_step := step_dist / float(sample_count)
	var candidate_steps := _ledge_shimmy_sample_steps(_actor, sample_step)

	for _sample_index in sample_count:
		var tangent := -previous_raw_normal.cross(Vector3.UP).normalized() * dir_sign
		var best: Dictionary = {}
		for candidate_step: float in candidate_steps:
			var expected_edge := previous_edge + tangent * candidate_step
			best = _sample_ledge_shimmy_candidate(_actor,
				space, exclude, support, previous_edge, tangent, previous_raw_normal,
				previous_smooth_normal, previous_feet, expected_edge, candidate_step, sample_step
			)
			if not best.is_empty():
				break

		if best.is_empty():
			if samples.size() >= 2:
				return samples
			return []
		var edge: Vector3 = best["edge"]
		support = best["support"] as Node3D
		var raw_normal: Vector3 = best["raw_normal"]
		var smooth_normal: Vector3 = best["normal"]
		previous_feet = best["feet"]
		samples.append(_make_ledge_shimmy_sample(_actor,
		support, edge, raw_normal, smooth_normal, float(best["pad"]), previous_feet
		))
		previous_edge = edge
		previous_raw_normal = raw_normal
		previous_smooth_normal = smooth_normal

	return samples

static func _ledge_shimmy_sample_steps(_actor: ParkourController, sample_step: float) -> Array[float]:
	var steps: Array[float] = []
	if sample_step <= ParkourController.MIN_LEDGE_SHIMMY_SAMPLE_STEP:
		steps.append(sample_step)
		return steps
	var candidate_step := sample_step
	while candidate_step > ParkourController.MIN_LEDGE_SHIMMY_SAMPLE_STEP:
		steps.append(candidate_step)
		candidate_step = maxf(candidate_step * 0.5, ParkourController.MIN_LEDGE_SHIMMY_SAMPLE_STEP)
	steps.append(ParkourController.MIN_LEDGE_SHIMMY_SAMPLE_STEP)
	return steps

static func _sample_ledge_shimmy_candidate(
	_actor: ParkourController,
	space: PhysicsDirectSpaceState3D,
	exclude: Array[RID],
	support: Node3D,
	previous_edge: Vector3,
	tangent: Vector3,
	previous_raw_normal: Vector3,
	previous_smooth_normal: Vector3,
	previous_feet: Vector3,
	expected_edge: Vector3,
	candidate_step: float,
	nominal_step: float
) -> Dictionary:
	var best: Dictionary = {}
	var best_score := INF
	var shortened_step := candidate_step < nominal_step - 0.0001
	var max_horizontal_error := 0.16
	if shortened_step:
		max_horizontal_error = maxf(0.008, candidate_step * 1.5)
	var min_advance := maxf(candidate_step * 0.20, ParkourController.MIN_LEDGE_SHIMMY_SAMPLE_ADVANCE)
	for drop: float in [0.12, 0.18, 0.08, 0.22, 0.27, 0.32, 0.04]:
		var lower := expected_edge - Vector3.UP * drop
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			lower + previous_raw_normal * 0.40,
			lower - previous_raw_normal * 0.40,
			ParkourController.WORLD_MASK,
			exclude
		))
		if wall_hit.is_empty():
			continue
		var hit_support := wall_hit["collider"] as Node3D
		if not is_instance_valid(hit_support):
			continue

		var wall_normal: Vector3 = wall_hit["normal"]
		var raw_normal := wall_normal.slide(Vector3.UP).normalized()
		var wall_point: Vector3 = wall_hit["position"]
		var horizontal_error := (wall_point - expected_edge).slide(Vector3.UP).length()
		if absf(wall_normal.y) > 0.65 or horizontal_error > max_horizontal_error \
				or raw_normal.dot(previous_raw_normal) < 0.50:
			continue
		var advance := (wall_point - previous_edge).slide(Vector3.UP).dot(tangent)
		if advance < min_advance or (shortened_step and advance > candidate_step * 1.75):
			continue

		for inset: float in [0.10, 0.14, 0.18, 0.07]:
			var top_probe := Vector3(wall_point.x, expected_edge.y, wall_point.z) - raw_normal * inset
			var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				top_probe + Vector3.UP * 0.30,
				top_probe - Vector3.UP * 0.30,
				ParkourController.WORLD_MASK,
				exclude
			))
			if top_hit.is_empty() or top_hit["collider"] != hit_support \
					or (top_hit["normal"] as Vector3).y < 0.65:
				continue
			var edge := Vector3(wall_point.x, (top_hit["position"] as Vector3).y, wall_point.z)
			var height_delta := absf(edge.y - previous_edge.y)
			if height_delta > 0.10:
				continue
			if hit_support != support and not _ledge_support_transition_is_continuous(_actor,
				space, support, hit_support, previous_edge, edge, previous_raw_normal
			):
				continue

			var smooth_normal := previous_smooth_normal.slerp(raw_normal, 0.48).normalized()
			var base_score := horizontal_error + height_delta * 0.35 \
				+ absf(wall_normal.y) * 0.05 + absf(0.10 - inset) * 0.10 \
				+ absf(0.12 - drop) * 0.20
			for pad: float in [0.0, 0.025, 0.055, 0.085]:
				var score := base_score + pad * 0.65
				if score >= best_score:
					break
				var target_feet := ParkourLedgeHangMode._ledge_feet(_actor, edge + smooth_normal * pad, smooth_normal)
				if not _actor.traversal_segment_clear(previous_feet, target_feet):
					continue
				best_score = score
				best = {
					"edge": edge,
					"support": hit_support,
					"raw_normal": raw_normal,
					"normal": smooth_normal,
					"pad": pad,
					"feet": target_feet,
				}
				break
	return best

static func _make_ledge_shimmy_sample(
	_actor: ParkourController,
	support: Node3D, edge: Vector3, raw_normal: Vector3, normal: Vector3,
	pad: float, feet: Vector3
) -> Dictionary:
	var sample := {
		"support": support,
		"edge": edge,
		"raw_normal": raw_normal,
		"normal": normal,
		"pad": pad,
		"feet": feet,
	}
	if is_instance_valid(support):
		sample["local_edge"] = support.to_local(edge)
		sample["local_raw_normal"] = (support.global_basis.inverse() * raw_normal).normalized()
		sample["local_normal"] = (support.global_basis.inverse() * normal).normalized()
	return sample

static func _resolve_ledge_shimmy_sample(_actor: ParkourController, sample: Dictionary) -> Dictionary:
	var resolved := sample.duplicate()
	var support_ref: Variant = sample.get("support")
	if not is_instance_valid(support_ref):
		return {}
	var support := support_ref as Node3D
	var edge: Vector3 = support.to_global(sample.get("local_edge", sample["edge"]))
	var local_raw_normal: Vector3 = sample.get("local_raw_normal", sample["raw_normal"])
	var local_normal: Vector3 = sample.get("local_normal", sample["normal"])
	var raw_normal: Vector3 = (support.global_basis * local_raw_normal).slide(Vector3.UP).normalized()
	var normal: Vector3 = (support.global_basis * local_normal).slide(Vector3.UP).normalized()
	var pad := float(sample.get("pad", 0.0))
	resolved["edge"] = edge
	resolved["raw_normal"] = raw_normal
	resolved["normal"] = normal
	resolved["feet"] = ParkourLedgeHangMode._ledge_feet(_actor, edge + normal * pad, normal)
	return resolved

static func _ledge_support_transition_is_continuous(
	_actor: ParkourController,
	space: PhysicsDirectSpaceState3D,
	from_support: Node3D,
	to_support: Node3D,
	from_edge: Vector3,
	to_edge: Vector3,
	expected_normal: Vector3
) -> bool:
	if from_support == to_support:
		return true
	if not is_instance_valid(from_support) or not is_instance_valid(to_support):
		return false
	var normal := expected_normal.slide(Vector3.UP).normalized()
	var planar_delta := (to_edge - from_edge).slide(Vector3.UP)
	if normal.is_zero_approx() or absf(to_edge.y - from_edge.y) > 0.10 \
			or planar_delta.length() > 0.12:
		return false
	var direction := planar_delta.normalized()
	var steps := maxi(2, ceili(planar_delta.length() / 0.005))
	var previous_feet := ParkourLedgeHangMode._ledge_feet(_actor, from_edge, normal)
	for step_index in range(1, steps + 1):
		var amount := float(step_index) / float(steps)
		var expected_edge := from_edge.lerp(to_edge, amount)
		var lower := expected_edge - Vector3.UP * 0.12
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			lower + normal * 0.40,
			lower - normal * 0.40,
			ParkourController.WORLD_MASK,
			[_actor.get_rid()]
		))
		if wall_hit.is_empty() and not direction.is_zero_approx():
			for nudge in [-0.002, 0.002]:
				var nudged := expected_edge + direction * float(nudge)
				var nudge_lower := nudged - Vector3.UP * 0.12
				wall_hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
					nudge_lower + normal * 0.40,
					nudge_lower - normal * 0.40,
					ParkourController.WORLD_MASK,
					[_actor.get_rid()]
				))
				if not wall_hit.is_empty():
					break
		if wall_hit.is_empty():
			return false
		var hit_support := wall_hit["collider"] as Node3D
		if hit_support != from_support and hit_support != to_support:
			return false
		var wall_normal: Vector3 = wall_hit["normal"]
		var raw_normal := wall_normal.slide(Vector3.UP).normalized()
		if absf(wall_normal.y) > 0.65 or raw_normal.dot(normal) < 0.97:
			return false
		var wall_point: Vector3 = wall_hit["position"]
		var top_hit: Dictionary = {}
		for inset: float in [0.10, 0.14, 0.18, 0.07]:
			var top_probe := Vector3(wall_point.x, expected_edge.y, wall_point.z) - raw_normal * inset
			var candidate_top := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				top_probe + Vector3.UP * 0.30,
				top_probe - Vector3.UP * 0.30,
				ParkourController.WORLD_MASK,
				[_actor.get_rid()]
			))
			if not candidate_top.is_empty() and candidate_top["collider"] == hit_support \
					and (candidate_top["normal"] as Vector3).y >= 0.65:
				top_hit = candidate_top
				break
		if top_hit.is_empty() \
				or absf((top_hit["position"] as Vector3).y - expected_edge.y) > 0.10:
			return false
		var sample_feet := ParkourLedgeHangMode._ledge_feet(_actor,
			Vector3(wall_point.x, (top_hit["position"] as Vector3).y, wall_point.z), raw_normal
		)
		if not _actor.traversal_segment_clear(previous_feet, sample_feet):
			return false
		previous_feet = sample_feet
	return true

static func _update_ledge_shimmy(_actor: ParkourController, delta: float) -> void:
	var step_duration := maxf(_actor.shimmy_step_duration, 0.001)
	var move_in := _actor.chibi_input.move_vec if _actor.chibi_input != null else Vector2.ZERO
	if _actor.shimmy_phase >= 0.76 and move_in.length() > 0.25:
		_actor._ledge_transfer.remember_direction(move_in)
	if not _actor._shimmy_returning and _actor._ledge_transfer.should_return_shimmy(
		_actor.shimmy_phase, move_in.x, _actor._shimmy_direction_sign
	):
		_actor._shimmy_returning = true
	if _actor._shimmy_returning:
		_actor.shimmy_phase = maxf(0.0, _actor.shimmy_phase - delta / step_duration)
	else:
		_actor.shimmy_phase = minf(1.0, _actor.shimmy_phase + delta / step_duration)
	if _actor.anim_ctrl != null:
		_actor.anim_ctrl.set_traversal_phase(_actor.current_anim_label, minf(_actor.shimmy_phase, 0.999))
	var body_phase := _actor.shimmy_phase
	if not _actor.shimmy_path_is_curved:
		body_phase = clampf(inverse_lerp(0.3, 0.7, _actor.shimmy_phase), 0.0, 1.0)
	var s := smoothstep(0.0, 1.0, body_phase)
	var sample_position := s * float(_actor.shimmy_path_samples.size() - 1)
	var sample_index := mini(floori(sample_position), _actor.shimmy_path_samples.size() - 2)
	var sample_weight := clampf(sample_position - float(sample_index), 0.0, 1.0)
	var from_sample := _resolve_ledge_shimmy_sample(_actor, _actor.shimmy_path_samples[sample_index])
	var to_sample := _resolve_ledge_shimmy_sample(_actor, _actor.shimmy_path_samples[sample_index + 1])
	if from_sample.is_empty() or to_sample.is_empty():
		ParkourLedgeHangMode._drop_ledge_traversal(_actor)
		return
	var from_support := from_sample["support"] as Node3D
	var to_support := to_sample["support"] as Node3D
	if from_support != to_support and not _ledge_support_transition_is_continuous(_actor,
		_actor.get_world_3d().direct_space_state, from_support, to_support,
		from_sample["edge"], to_sample["edge"], from_sample["raw_normal"]
	):
		var blocked_direction_sign := _actor._shimmy_direction_sign
		if _settle_ledge_shimmy_after_block(_actor):
			_actor._ledge_transfer.remember_blocked_shimmy_direction(blocked_direction_sign)
			return
		ParkourLedgeHangMode._drop_ledge_traversal(_actor)
		return
	var edge: Vector3 = (from_sample["edge"] as Vector3).lerp(to_sample["edge"], sample_weight)
	var normal: Vector3 = (from_sample["normal"] as Vector3).slerp(to_sample["normal"], sample_weight).normalized()
	var capsule_pad := lerpf(float(from_sample.get("pad", 0.0)), float(to_sample.get("pad", 0.0)), sample_weight)
	var target_feet: Vector3 = (from_sample["feet"] as Vector3).lerp(to_sample["feet"] as Vector3, sample_weight)
	var previous := _actor.global_position
	if not _actor.try_move_traversal(target_feet):
		var blocked_direction_sign := _actor._shimmy_direction_sign
		if _settle_ledge_shimmy_after_block(_actor):
			_actor._ledge_transfer.remember_blocked_shimmy_direction(blocked_direction_sign)
			return
		ParkourLedgeHangMode._drop_ledge_traversal(_actor)
		return
	var face := (-normal).normalized()
	_actor.rotation.y = atan2(-face.x, -face.z)
	if not _actor._shimmy_returning or absf(move_in.x) >= 0.18:
		ParkourLedgeCornerMode._remember_ledge_travel(_actor, previous, delta)
	_actor.ledge_support = from_support if sample_weight < 0.5 else to_support
	_actor.ledge_edge_point = edge
	_actor.ledge_wall_normal = normal
	_actor.ledge_capsule_pad = capsule_pad
	ParkourLedgeHangMode._capture_ledge_local_frame(_actor)
	if _actor._shimmy_returning and _actor.shimmy_phase <= 0.0:
		var start_sample := _resolve_ledge_shimmy_sample(_actor, _actor.shimmy_path_samples[0])
		if start_sample.is_empty():
			ParkourLedgeHangMode._drop_ledge_traversal(_actor)
			return
		_actor.ledge_support = start_sample["support"]
		_actor.ledge_edge_point = start_sample["edge"]
		_actor.ledge_wall_normal = start_sample["normal"]
		_actor.ledge_capsule_pad = float(start_sample.get("pad", 0.0))
		ParkourLedgeHangMode._capture_ledge_local_frame(_actor)
		_actor._shimmy_returning = false
		_actor._shimmy_direction_sign = 0.0
		_actor.shimmy_path_samples.clear()
		_actor._play_anim("LedgeHang")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))
		return
	if _actor.shimmy_phase >= 1.0:
		var end_sample := _resolve_ledge_shimmy_sample(_actor,
			_actor.shimmy_path_samples[_actor.shimmy_path_samples.size() - 1]
		)
		if end_sample.is_empty():
			ParkourLedgeHangMode._drop_ledge_traversal(_actor)
			return
		_actor.ledge_support = end_sample["support"]
		_actor.ledge_edge_point = end_sample["edge"]
		_actor.ledge_wall_normal = end_sample["normal"]
		_actor.ledge_capsule_pad = float(end_sample.get("pad", 0.0))
		ParkourLedgeHangMode._capture_ledge_local_frame(_actor)
		_actor._play_anim("LedgeHang")
		_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))

static func _ledge_supports_current_edge(_actor: ParkourController, check_cap_height: bool = false) -> bool:
	if not is_instance_valid(_actor.ledge_support):
		return false
	var space := _actor.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_actor.get_rid()]
	var expected_normal := _actor.ledge_wall_normal.normalized()
	for drop: float in [0.12, 0.18, 0.08, 0.22, 0.27, 0.32, 0.04]:
		var lower := _actor.ledge_edge_point - Vector3.UP * drop
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			lower + expected_normal * 0.40,
			lower - expected_normal * 0.40,
			ParkourController.WORLD_MASK,
			exclude
		))
		if wall_hit.is_empty() or wall_hit["collider"] != _actor.ledge_support:
			continue
		var wall_normal: Vector3 = wall_hit["normal"]
		var raw_normal := wall_normal.slide(Vector3.UP).normalized()
		if absf(wall_normal.y) > 0.65 or raw_normal.dot(expected_normal) < 0.35:
			continue
		var wall_point: Vector3 = wall_hit["position"]
		for inset: float in [0.10, 0.14, 0.18, 0.07]:
			var top_probe := Vector3(wall_point.x, _actor.ledge_edge_point.y, wall_point.z) - raw_normal * inset
			var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
				top_probe + Vector3.UP * 0.30,
				top_probe - Vector3.UP * 0.30,
				ParkourController.WORLD_MASK,
				exclude
			))
			if top_hit.is_empty() or (top_hit["normal"] as Vector3).y < 0.65:
				continue
			if check_cap_height:
				# An adjacent cap can supply the lip while the wall owns its frame.
				var top_height: float = (top_hit["position"] as Vector3).y
				if absf(top_height - _actor.ledge_edge_point.y) <= 0.06:
					return true
			elif top_hit["collider"] == _actor.ledge_support:
				return true
	return false

static func _settle_ledge_shimmy_after_block(_actor: ParkourController) -> bool:
	if not _ledge_supports_current_edge(_actor) or not _actor.traversal_segment_clear(_actor.global_position, _actor.global_position):
		return false
	var normal := _actor.ledge_wall_normal.normalized()
	var hang_edge := _actor.ledge_edge_point + normal * _actor.ledge_capsule_pad
	var hang_feet := ParkourLedgeHangMode._ledge_feet(_actor, hang_edge, normal)
	if not _actor.traversal_segment_clear(_actor.global_position, hang_feet) or not _actor.try_move_traversal(hang_feet):
		return false
	var face := (-normal).normalized()
	_actor.rotation.y = atan2(-face.x, -face.z)
	if _actor.pose_mod != null:
		_actor.pose_mod.settle_shimmy_grips()
	_actor.ledge_shimmy_cooldown = 0.30
	_actor.shimmy_phase = 0.0
	_actor.shimmy_path_samples.clear()
	_actor._play_anim("LedgeHang")
	_actor._request_motion_transition_to(ParkourController.ParkourMotionGraph.state_id(&"LedgeHang"))
	return true
