class_name ParkourLedgeTransfer
extends RefCounted

## Finds reachable ledges and owns the staged transfer plan for one runner.
## Geometry stays ordinary-collision-first; authored markers only add offers.

const ParkourContactSnapshot := preload("res://features/runner/movement/parkour_contact_snapshot.gd")
const ParkourLedgeAnchorOffer := preload("res://features/runner/movement/parkour_ledge_anchor_offer.gd")

const WORLD_MASK := 1
const MIN_RANGE := 0.52
const MAX_RANGE := 4.30
const MIN_ALIGNMENT := 0.48
const PRELOAD_MIN := 0.14
const PRELOAD_MAX := 0.27
const DIRECTION_BUFFER_DURATION := 0.18
const PATH_SECTIONS := 24
const PUSH_RATIO := 0.30
const MANUAL_CATCH_MIN_PROGRESS := 0.84
const MANUAL_CATCH_MAX_DISTANCE := 0.70
const MANUAL_CATCH_FINISH_DISTANCE := 0.12
const TWO_HAND_CATCH_BUFFER_MIN_PROGRESS := 0.70
const TWO_HAND_CATCH_BUFFER_SECONDS := 0.10
const MANUAL_CATCH_ARRIVAL_GRACE_SECONDS := 0.08
const LAUNCH_INPUT_DEADZONE := 0.35
## Up and Down hops between stacked ledges on one wall face.
const CLIMB_HOP_MIN_RISE := 0.22
const CLIMB_HOP_MAX_RISE := 1.10
const CLIMB_HOP_COLUMN_INSET := 0.07
const CLIMB_HOP_LATERAL_STEPS: Array[float] = [0.0, -0.12, 0.12, -0.24, 0.24, -0.36, 0.36, -0.48, 0.48]
const CLIMB_HOP_UP_ARC := 0.10
const CLIMB_HOP_DOWN_ARC := 0.04

enum Phase { NONE, PRELOAD, PUSH, CATCH }

var phase: Phase = Phase.NONE
var progress: float = 0.0
var preload_progress: float = 0.0
var committed: bool = false
var direction_world: Vector3 = Vector3.ZERO
var lead_limb: int = -1
var catch_hand_count := 0
## +1 while hopping to a ledge above, -1 to a ledge below, 0 for sideways transfers.
var vertical_sign := 0.0
var _launch_input_sign := 0.0
var _hand_separation := 0.28

var _runner: CharacterBody3D
var _elapsed: float = 0.0
var _preload_duration: float = 0.0
var _flight_duration: float = 0.0
var _arc_height: float = 0.0
var _source_support: Node3D
var _source_local_edge: Vector3 = Vector3.ZERO
var _source_local_normal: Vector3 = Vector3.FORWARD
var _source_world_edge: Vector3 = Vector3.ZERO
var _source_world_normal: Vector3 = Vector3.FORWARD
var _source_yaw: float = 0.0
var _flight_start: Vector3 = Vector3.ZERO
var _target_support: Node3D
var _target_local_edge: Vector3 = Vector3.ZERO
var _target_local_normal: Vector3 = Vector3.FORWARD
var _last_live_target_edge: Vector3 = Vector3.ZERO
var _last_velocity: Vector3 = Vector3.ZERO
var _direction_buffer: Vector2 = Vector2.ZERO
var _direction_buffer_time: float = 0.0
var _last_blocked_shimmy_direction: Vector2 = Vector2.ZERO
var _requested_catch_hand_count := 0
var _two_hand_catch_buffer_time := 0.0
var _arrival_catch_grace_remaining := -1.0
var _arrival_catch_grace_velocity: Vector3 = Vector3.ZERO
var _auto_catch := false
var _climb_hop_last_lead := 0


func reset() -> void:
	phase = Phase.NONE
	progress = 0.0
	preload_progress = 0.0
	committed = false
	direction_world = Vector3.ZERO
	lead_limb = -1
	catch_hand_count = 0
	_launch_input_sign = 0.0
	_hand_separation = 0.28
	_elapsed = 0.0
	_preload_duration = 0.0
	_flight_duration = 0.0
	_arc_height = 0.0
	_source_support = null
	_source_local_edge = Vector3.ZERO
	_source_local_normal = Vector3.FORWARD
	_source_world_edge = Vector3.ZERO
	_source_world_normal = Vector3.FORWARD
	_source_yaw = 0.0
	_flight_start = Vector3.ZERO
	_target_support = null
	_target_local_edge = Vector3.ZERO
	_target_local_normal = Vector3.FORWARD
	_last_live_target_edge = Vector3.ZERO
	_last_velocity = Vector3.ZERO
	_direction_buffer = Vector2.ZERO
	_direction_buffer_time = 0.0
	_last_blocked_shimmy_direction = Vector2.ZERO
	_requested_catch_hand_count = 0
	_two_hand_catch_buffer_time = 0.0
	_arrival_catch_grace_remaining = -1.0
	_arrival_catch_grace_velocity = Vector3.ZERO
	vertical_sign = 0.0
	_auto_catch = false


func tick_direction_buffer(delta: float) -> void:
	_direction_buffer_time = maxf(0.0, _direction_buffer_time - delta)
	if _direction_buffer_time <= 0.0:
		_direction_buffer = Vector2.ZERO


func remember_direction(direction: Vector2) -> void:
	if direction.length() < 0.25:
		return
	_direction_buffer = direction.normalized()
	_direction_buffer_time = DIRECTION_BUFFER_DURATION


func consume_direction(current: Vector2) -> Vector2:
	if current.length() >= 0.25:
		_direction_buffer = Vector2.ZERO
		_direction_buffer_time = 0.0
		return current
	if _direction_buffer_time <= 0.0:
		return Vector2.ZERO
	var buffered := _direction_buffer
	_direction_buffer = Vector2.ZERO
	_direction_buffer_time = 0.0
	return buffered


func remember_blocked_shimmy_direction(direction_sign: float) -> void:
	if is_zero_approx(direction_sign):
		return
	_last_blocked_shimmy_direction = Vector2(signf(direction_sign), 0.0)


func get_blocked_shimmy_direction() -> Vector2:
	return _last_blocked_shimmy_direction


func clear_blocked_shimmy_direction() -> void:
	_last_blocked_shimmy_direction = Vector2.ZERO


func request_two_hand_catch() -> bool:
	if _requested_catch_hand_count not in [0, 1] or not is_in_flight():
		return false
	if can_request_manual_catch() and _two_hand_contacts_are_live():
		# A fresh launch-direction + Space request deliberately replaces a pending
		# opposite-direction one-hand catch while there is still time to choose.
		_requested_catch_hand_count = 2
		_two_hand_catch_buffer_time = 0.0
		return true
	if progress < TWO_HAND_CATCH_BUFFER_MIN_PROGRESS:
		return false
	# Preserve one Space tap briefly while the target enters two-hand reach.
	# ParkourController owns the fresh launch-direction gate.
	_two_hand_catch_buffer_time = TWO_HAND_CATCH_BUFFER_SECONDS
	return true


## An opposite horizontal tap can arm a one-hand catch before the grip is close.
## The request survives release while the transfer finishes its approach.
func arm_one_hand_catch() -> bool:
	if not is_in_flight() or _requested_catch_hand_count == 2:
		return false
	_requested_catch_hand_count = 1
	_two_hand_catch_buffer_time = 0.0
	return true


func launch_input_matches(input: Vector2) -> bool:
	return not is_zero_approx(_launch_input_sign) \
		and absf(input.x) > LAUNCH_INPUT_DEADZONE \
		and signf(input.x) == _launch_input_sign


func opposite_launch_input_matches(input: Vector2) -> bool:
	return not is_zero_approx(_launch_input_sign) \
		and absf(input.x) > LAUNCH_INPUT_DEADZONE \
		and signf(input.x) == -_launch_input_sign


func can_request_manual_catch() -> bool:
	if phase not in [Phase.PUSH, Phase.CATCH] or not is_instance_valid(_runner) \
			or not is_instance_valid(_target_support) or progress < MANUAL_CATCH_MIN_PROGRESS:
		return false
	var edge := _resolve_target_edge()
	var normal := _resolve_target_normal()
	if not _support_is_live(_target_support, edge, normal):
		return false
	var target_feet := _edge_feet(edge, normal)
	return _runner.global_position.distance_to(target_feet) <= MANUAL_CATCH_MAX_DISTANCE


func is_in_flight() -> bool:
	return phase in [Phase.PUSH, Phase.CATCH]


func should_return_shimmy(
	phase_value: float, move_x: float, direction_sign: float
) -> bool:
	if phase_value >= ParkourContactSnapshot.SHIMMY_CATCH_PROGRESS:
		return false
	if absf(move_x) < 0.18:
		return true
	return move_x * direction_sign < -0.28


func find_best_target(
	runner: CharacterBody3D,
	source_edge: Vector3,
	source_normal: Vector3,
	source_support: Node3D,
	direction: Vector3,
	feet_for_edge: Callable,
	segment_clear: Callable,
	hand_separation: float = 0.28
) -> Dictionary:
	_runner = runner
	_hand_separation = maxf(hand_separation, 0.10)
	direction_world = direction.slide(Vector3.UP).normalized()
	if direction_world.is_zero_approx():
		return {}

	var candidates: Array[Dictionary] = []
	_collect_authored_candidates(
		candidates, source_edge, source_normal, source_support, direction_world
	)
	_collect_collision_candidates(
		candidates, source_edge, source_normal, source_support, direction_world
	)
	if candidates.is_empty():
		return {}
	for candidate in candidates:
		candidate["supports_both_hands"] = _candidate_supports_both_hands(candidate)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_supports_both := bool(a.get("supports_both_hands", false))
		var b_supports_both := bool(b.get("supports_both_hands", false))
		if a_supports_both != b_supports_both:
			return a_supports_both
		if not is_equal_approx(float(a["score"]), float(b["score"])):
			return float(a["score"]) < float(b["score"])
		var a_edge: Vector3 = a["edge"]
		var b_edge: Vector3 = b["edge"]
		if not is_equal_approx(a_edge.x, b_edge.x):
			return a_edge.x < b_edge.x
		if not is_equal_approx(a_edge.y, b_edge.y):
			return a_edge.y < b_edge.y
		return a_edge.z < b_edge.z
	)
	for candidate in candidates:
		var edge: Vector3 = candidate["edge"]
		var normal: Vector3 = candidate["normal"]
		var feet: Vector3 = feet_for_edge.call(edge, normal)
		var distance := source_edge.distance_to(edge)
		var height_delta := edge.y - source_edge.y
		var arc_height := clampf(0.38 + distance * 0.17 + maxf(height_delta, 0.0) * 0.20, 0.48, 1.28)
		if _path_is_clear(runner.global_position, feet, source_normal, normal, arc_height, segment_clear):
			candidate["feet"] = feet
			return candidate
	return {}


## Finds the nearest ledge straight above (`vertical_dir` 1) or below (-1) the source grip
## on the same wall face, close enough to the side for both hands to land on it.
func find_climb_hop_target(
	runner: CharacterBody3D,
	source_edge: Vector3,
	source_normal: Vector3,
	vertical_dir: float,
	feet_for_edge: Callable,
	segment_clear: Callable,
	hand_separation: float = 0.28
) -> Dictionary:
	_runner = runner
	_hand_separation = maxf(hand_separation, 0.10)
	var outward := source_normal.slide(Vector3.UP).normalized()
	if outward.is_zero_approx() or is_zero_approx(vertical_dir):
		return {}
	var tangent := Vector3.UP.cross(outward).normalized()
	var space := runner.get_world_3d().direct_space_state
	var exclude: Array[RID] = [runner.get_rid()]
	var arc := CLIMB_HOP_UP_ARC if vertical_dir > 0.0 else CLIMB_HOP_DOWN_ARC
	var best := {}
	var best_score := INF
	for lateral in CLIMB_HOP_LATERAL_STEPS:
		var column := source_edge + tangent * lateral - outward * CLIMB_HOP_COLUMN_INSET
		var top := _climb_hop_top(space, exclude, column, source_edge.y, vertical_dir)
		if top.is_empty():
			continue
		var top_y: float = top["y"]
		var support := top["support"] as Node3D
		var score := absf(top_y - source_edge.y) + absf(lateral) * 0.8
		if score >= best_score:
			continue
		var face_y := top_y - 0.05
		var face_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(column.x, face_y, column.z) + outward * 0.50,
			Vector3(column.x, face_y, column.z) - outward * 0.12,
			WORLD_MASK, exclude
		))
		if face_hit.is_empty() or face_hit["collider"] != support:
			continue
		var normal := (face_hit["normal"] as Vector3).slide(Vector3.UP).normalized()
		if normal.dot(outward) < 0.85:
			continue
		var wall_point: Vector3 = face_hit["position"]
		var edge := Vector3(wall_point.x, top_y, wall_point.z)
		if not _both_hand_contacts_live_for(edge, normal, support):
			continue
		var feet: Vector3 = feet_for_edge.call(edge, normal)
		if not _path_is_clear(runner.global_position, feet, outward, normal, arc, segment_clear):
			continue
		best_score = score
		best = {
			"edge": edge,
			"normal": normal,
			"support": support,
			"local_edge": support.to_local(edge),
			"local_normal": _normal_to_local(support, normal),
			"feet": feet,
			"score": score,
		}
	return best


func _climb_hop_top(
	space: PhysicsDirectSpaceState3D, exclude: Array[RID], column: Vector3,
	source_y: float, vertical_dir: float
) -> Dictionary:
	var top_hit := {}
	if vertical_dir > 0.0:
		# Rise to the underside of the nearest hold, then read its top from just above.
		var under := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(column.x, source_y + 0.16, column.z),
			Vector3(column.x, source_y + CLIMB_HOP_MAX_RISE, column.z),
			WORLD_MASK, exclude
		))
		if under.is_empty():
			return {}
		var bottom_y: float = (under["position"] as Vector3).y
		top_hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(column.x, bottom_y + 0.40, column.z),
			Vector3(column.x, bottom_y - 0.01, column.z),
			WORLD_MASK, exclude
		))
		if top_hit.is_empty() or top_hit["collider"] != under["collider"]:
			return {}
	else:
		top_hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(column.x, source_y - 0.18, column.z),
			Vector3(column.x, source_y - CLIMB_HOP_MAX_RISE, column.z),
			WORLD_MASK, exclude
		))
		if top_hit.is_empty():
			return {}
	if (top_hit["normal"] as Vector3).y < 0.65 or not top_hit["collider"] is Node3D:
		return {}
	var top_y: float = (top_hit["position"] as Vector3).y
	var rise := (top_y - source_y) * signf(vertical_dir)
	if rise < CLIMB_HOP_MIN_RISE or rise > CLIMB_HOP_MAX_RISE:
		return {}
	return {"y": top_y, "support": top_hit["collider"]}


func begin(
	runner: CharacterBody3D,
	source_support: Node3D,
	source_edge: Vector3,
	source_normal: Vector3,
	source_feet: Vector3,
	target: Dictionary,
	direction: Vector3,
	launch_input_sign: float = 0.0,
	hand_separation: float = 0.28,
	climb_hop_dir: float = 0.0
) -> bool:
	if runner == null or target.is_empty() or not is_instance_valid(source_support):
		return false
	_runner = runner
	_source_support = source_support
	_source_local_edge = source_support.to_local(source_edge)
	_source_local_normal = _normal_to_local(source_support, source_normal)
	_source_world_edge = source_edge
	_source_world_normal = source_normal.normalized()
	_source_yaw = runner.rotation.y
	_flight_start = source_feet
	_target_support = target.get("support") as Node3D
	_target_local_edge = target["local_edge"]
	_target_local_normal = target["local_normal"]
	vertical_sign = signf(climb_hop_dir)
	direction_world = Vector3.ZERO if vertical_sign != 0.0 else direction.slide(Vector3.UP).normalized()
	if not is_instance_valid(_target_support) \
			or (direction_world.is_zero_approx() and vertical_sign == 0.0):
		reset()
		return false
	_launch_input_sign = signf(launch_input_sign)
	_hand_separation = maxf(hand_separation, 0.10)

	var target_edge := _resolve_target_edge()
	var target_normal := _resolve_target_normal()
	var planar_distance := source_edge.distance_to(target_edge)
	var height_delta := target_edge.y - source_edge.y
	if vertical_sign != 0.0:
		# Lead with the hand on the side the new grip sits; alternate when it is
		# straight above or below so a long climb reads hand over hand.
		var lateral := (target_edge - source_edge).dot(runner.global_basis.x)
		if absf(lateral) > 0.04:
			lead_limb = 1 if lateral > 0.0 else 0
		else:
			lead_limb = 1 - _climb_hop_last_lead
		_climb_hop_last_lead = lead_limb
		_arc_height = CLIMB_HOP_UP_ARC if vertical_sign > 0.0 else CLIMB_HOP_DOWN_ARC
		_preload_duration = 0.12 if vertical_sign > 0.0 else 0.08
		_flight_duration = clampf(0.30 + absf(height_delta) * 0.16, 0.34, 0.50)
		_auto_catch = true
	else:
		lead_limb = 1 if direction_world.dot(runner.global_basis.x) >= 0.0 else 0
		_arc_height = clampf(0.38 + planar_distance * 0.17 + maxf(height_delta, 0.0) * 0.20, 0.48, 1.28)
		_preload_duration = lerpf(PRELOAD_MIN, PRELOAD_MAX, clampf(planar_distance / MAX_RANGE, 0.0, 1.0))
		_flight_duration = clampf(0.25 + planar_distance * 0.085 + absf(height_delta) * 0.035, 0.32, 0.76)
		_auto_catch = false
	_elapsed = 0.0
	progress = 0.0
	preload_progress = 0.0
	committed = false
	phase = Phase.PRELOAD
	_last_live_target_edge = target_edge
	_last_velocity = direction_world * 3.2 + Vector3.UP * 1.5
	_requested_catch_hand_count = 2 if _auto_catch else 0
	catch_hand_count = 0
	_two_hand_catch_buffer_time = 0.0
	_arrival_catch_grace_remaining = -1.0
	_arrival_catch_grace_velocity = Vector3.ZERO
	return true


func advance(
	delta: float,
	input_direction: Vector3,
	feet_for_edge: Callable,
	segment_clear: Callable
) -> Dictionary:
	if phase == Phase.NONE or not is_instance_valid(_runner):
		return {"kind": &"lost"}
	if phase == Phase.PRELOAD:
		return _advance_preload(delta, input_direction, feet_for_edge, segment_clear)
	return _advance_flight(delta, feet_for_edge, segment_clear)


func make_contact_snapshot() -> ParkourContactSnapshot:
	var snapshot := ParkourContactSnapshot.new()
	snapshot.active = phase != Phase.NONE
	snapshot.phase = _phase_name()
	snapshot.source_support = _source_support if is_instance_valid(_source_support) else null
	snapshot.source_local_anchor = _source_local_edge
	snapshot.source_world_anchor = _resolve_source_edge()
	snapshot.destination_support = _target_support if is_instance_valid(_target_support) else null
	snapshot.destination_local_anchor = _target_local_edge
	snapshot.destination_world_anchor = _resolve_target_edge()
	snapshot.progress = progress
	snapshot.preload_progress = preload_progress
	snapshot.committed = committed
	snapshot.direction_world = direction_world
	snapshot.catch_hand_count = catch_hand_count
	if phase != Phase.NONE and is_instance_valid(_runner):
		snapshot.lead_limb = lead_limb
		snapshot.support_side = 1 - lead_limb
	return snapshot


func get_airborne_velocity() -> Vector3:
	return _last_velocity


func get_flight_duration() -> float:
	return _flight_duration


func get_facing_yaw() -> float:
	if not committed or progress <= 0.52:
		return _source_yaw
	var normal := _resolve_target_normal()
	if normal.is_zero_approx():
		return _source_yaw
	var face := -normal
	var target_yaw := atan2(-face.x, -face.z)
	var blend := smoothstep(0.52, 1.0, progress)
	return lerp_angle(_source_yaw, target_yaw, blend)


func _advance_preload(
	delta: float, input_direction: Vector3, feet_for_edge: Callable, segment_clear: Callable
) -> Dictionary:
	var source_edge := _resolve_source_edge()
	var source_normal := _resolve_source_normal()
	_source_world_edge = source_edge
	_source_world_normal = source_normal
	if not is_instance_valid(_source_support):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	if not _support_is_live(_source_support, source_edge, source_normal):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	var source_feet: Vector3 = feet_for_edge.call(source_edge, source_normal)
	if not segment_clear.call(_runner.global_position, source_feet):
		return {"kind": &"lost", "velocity": Vector3.ZERO}
	if input_direction.length() >= 0.3 \
			and input_direction.normalized().dot(direction_world) <= -0.48:
		return {
			"kind": &"cancel",
			"edge": source_edge,
			"normal": source_normal,
			"feet": source_feet,
			"support": _source_support,
		}
	_flight_start = source_feet
	_elapsed += delta
	preload_progress = clampf(_elapsed / maxf(_preload_duration, 0.001), 0.0, 1.0)
	if preload_progress >= 1.0:
		var target_edge := _resolve_target_edge()
		var target_normal := _resolve_target_normal()
		var target_feet: Vector3 = feet_for_edge.call(target_edge, target_normal)
		if not _support_is_live(_target_support, target_edge, target_normal) \
				or not _path_is_clear(
					_runner.global_position, target_feet, source_normal, target_normal, _arc_height,
					segment_clear
				):
			return {
				"kind": &"cancel",
				"edge": source_edge,
				"normal": source_normal,
				"feet": source_feet,
				"support": _source_support,
			}
		phase = Phase.PUSH
		_elapsed = 0.0
		progress = 0.0
		committed = true
		return {"kind": &"move", "phase": &"push", "feet": source_feet, "progress": 0.0}
	return {"kind": &"hold", "phase": &"preload", "feet": source_feet, "progress": 0.0}


func _advance_flight(delta: float, feet_for_edge: Callable, segment_clear: Callable) -> Dictionary:
	if not is_instance_valid(_target_support):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	if not _support_is_live(_target_support, _resolve_target_edge(), _resolve_target_normal()):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	var target_edge := _resolve_target_edge()
	var target_normal := _resolve_target_normal()
	if not _validate_target_surface(target_edge, target_normal, _target_support):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	var target_feet: Vector3 = feet_for_edge.call(target_edge, target_normal)
	_elapsed += delta
	progress = clampf(_elapsed / maxf(_flight_duration, 0.001), 0.0, 1.0)
	phase = Phase.PUSH if progress < PUSH_RATIO else Phase.CATCH
	var next_position := _flight_position(progress, target_edge, target_normal)
	if target_edge.distance_to(_last_live_target_edge) >= 0.10 \
			and not _remaining_path_clear(_runner.global_position, progress, target_edge, target_normal, segment_clear):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	if not segment_clear.call(_runner.global_position, next_position):
		return {"kind": &"lost", "velocity": get_airborne_velocity()}
	if _two_hand_catch_buffer_time > 0.0:
		if _requested_catch_hand_count in [0, 1] \
				and can_request_manual_catch() and _two_hand_contacts_are_live():
			_requested_catch_hand_count = 2
			_two_hand_catch_buffer_time = 0.0
		else:
			_two_hand_catch_buffer_time = maxf(0.0, _two_hand_catch_buffer_time - delta)
	var requested_hand_count := _requested_catch_hand_count
	_last_velocity = (next_position - _runner.global_position) / maxf(delta, 0.001)
	if _last_velocity.length() > 6.0:
		_last_velocity = _last_velocity.normalized() * 6.0
	_last_live_target_edge = target_edge
	var close_to_grip := _runner.global_position.distance_to(target_feet) <= MANUAL_CATCH_FINISH_DISTANCE
	var hand_contacts_live := requested_hand_count == 1 \
		or (requested_hand_count == 2 and _two_hand_contacts_are_live())
	# A climb hop closes on its grip only as the body arrives, so the catch never snaps.
	var catch_progress := 1.0 if _auto_catch else MANUAL_CATCH_MIN_PROGRESS
	if requested_hand_count > 0 and hand_contacts_live \
			and progress >= catch_progress and close_to_grip:
		_requested_catch_hand_count = 0
		_two_hand_catch_buffer_time = 0.0
		_arrival_catch_grace_remaining = -1.0
		_arrival_catch_grace_velocity = Vector3.ZERO
		catch_hand_count = requested_hand_count
		return {
			"kind": &"caught",
			"feet": target_feet,
			"edge": target_edge,
			"normal": target_normal,
			"support": _target_support,
			"local_edge": _target_local_edge,
			"local_normal": _target_local_normal,
			"catch_hand_count": catch_hand_count,
		}
	if progress >= 1.0:
		# Give an armed catch one physics step at the target before declaring a miss.
		# This keeps the final handoff inside the same small movement budget as flight.
		if requested_hand_count > 0 and hand_contacts_live \
				and _runner.global_position.distance_squared_to(target_feet) > 0.000001:
			return {"kind": &"move", "phase": _phase_name(), "feet": target_feet, "progress": 1.0}
		if requested_hand_count == 0:
			if _arrival_catch_grace_remaining < 0.0:
				_arrival_catch_grace_remaining = MANUAL_CATCH_ARRIVAL_GRACE_SECONDS
				_arrival_catch_grace_velocity = _last_velocity
			else:
				_arrival_catch_grace_remaining = maxf(
					0.0, _arrival_catch_grace_remaining - delta
				)
			if _arrival_catch_grace_remaining > 0.0:
				return {"kind": &"move", "phase": _phase_name(), "feet": target_feet, "progress": 1.0}
		var missed_velocity := _arrival_catch_grace_velocity \
			if _arrival_catch_grace_remaining >= 0.0 else _last_velocity
		_requested_catch_hand_count = 0
		_two_hand_catch_buffer_time = 0.0
		_arrival_catch_grace_remaining = -1.0
		_arrival_catch_grace_velocity = Vector3.ZERO
		catch_hand_count = 0
		return {"kind": &"missed", "velocity": missed_velocity}
	return {"kind": &"move", "phase": _phase_name(), "feet": next_position, "progress": progress}


func _collect_authored_candidates(
	candidates: Array[Dictionary], source_edge: Vector3, source_normal: Vector3,
	source_support: Node3D, direction: Vector3
) -> void:
	if not is_instance_valid(_runner):
		return
	for node in _runner.get_tree().get_nodes_in_group(ParkourLedgeAnchorOffer.GROUP):
		var anchor := node as ParkourLedgeAnchorOffer
		if anchor == null or not is_instance_valid(anchor) or not anchor.enabled:
			continue
		var support := anchor.get_support_node()
		if not is_instance_valid(support):
			continue
		var edge := anchor.global_position
		var normal := anchor.global_basis.z.slide(Vector3.UP).normalized()
		if normal.is_zero_approx():
			continue
		var candidate := _make_candidate(
			edge, normal, support, source_edge, source_normal, source_support, direction, true
		)
		if not candidate.is_empty():
			candidates.append(candidate)


func _collect_collision_candidates(
	candidates: Array[Dictionary], source_edge: Vector3, source_normal: Vector3,
	source_support: Node3D, direction: Vector3
) -> void:
	if not is_instance_valid(_runner):
		return
	var space := _runner.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_runner.get_rid()]
	var ray_normals: Array[Vector3] = []
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		ray_normals.append(Vector3(sin(angle), 0.0, cos(angle)))
	for distance_step in range(4, 37):
		var distance := float(distance_step) * 0.12
		if distance < MIN_RANGE or distance > MAX_RANGE:
			continue
		var sample := source_edge + direction * distance
		for probe_normal in ray_normals:
			for depth: float in [0.12, 0.34, 0.72, 1.26]:
				var ray_start := sample + probe_normal * 0.46 + Vector3.DOWN * depth
				var ray_end := sample - probe_normal * 0.46 + Vector3.DOWN * depth
				var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
					ray_start, ray_end, WORLD_MASK, exclude
				))
				if wall_hit.is_empty():
					continue
				var collider := wall_hit["collider"] as Object
				if collider == null or not collider is Node3D:
					continue
				if bool(_runner.call("_has_dedicated_traversal", collider)):
					continue
				var support := collider as Node3D
				var hit_normal: Vector3 = wall_hit["normal"]
				var normal := hit_normal.slide(Vector3.UP).normalized()
				if absf(hit_normal.y) > 0.55 or normal.dot(probe_normal) < 0.72:
					continue
				var wall_point: Vector3 = wall_hit["position"]
				var found_candidate := false
				for inset in [0.08, 0.12, 0.18, 0.24]:
					var top_point := wall_point - normal * float(inset)
					var top_start := Vector3(top_point.x, source_edge.y + 1.55, top_point.z)
					var top_end := Vector3(top_point.x, source_edge.y - 1.35, top_point.z)
					var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
						top_start, top_end, WORLD_MASK, exclude
					))
					if top_hit.is_empty() or top_hit["collider"] != support \
							or (top_hit["normal"] as Vector3).y < 0.65:
						continue
					var top_position: Vector3 = top_hit["position"]
					var edge := Vector3(wall_point.x, top_position.y, wall_point.z)
					var candidate := _make_candidate(
						edge, normal, support, source_edge, source_normal, source_support,
						direction
					)
					if not candidate.is_empty() and not _candidate_duplicate(candidates, candidate):
						candidates.append(candidate)
					found_candidate = not candidate.is_empty()
					break
				if found_candidate:
					break


func _make_candidate(
	edge: Vector3,
	normal: Vector3,
	support: Node3D,
	source_edge: Vector3,
	source_normal: Vector3,
	source_support: Node3D,
	direction: Vector3,
	authored: bool = false
) -> Dictionary:
	if not is_instance_valid(support):
		return {}
	if not authored and support == source_support:
		return {}
	var delta := (edge - source_edge).slide(Vector3.UP)
	var distance := delta.length()
	if distance < MIN_RANGE or distance > MAX_RANGE:
		return {}
	var height_delta := edge.y - source_edge.y
	if height_delta > 1.00 or height_delta < -1.15:
		return {}
	var alignment := delta.normalized().dot(direction)
	if alignment < MIN_ALIGNMENT:
		return {}
	if not _validate_target_surface(edge, normal, support):
		return {}
	var orientation_penalty := (1.0 - clampf(source_normal.normalized().dot(normal.normalized()), -1.0, 1.0)) * 0.18
	var height_penalty := maxf(height_delta, 0.0) * 0.48 + maxf(-height_delta, 0.0) * 0.17
	var score := distance + (1.0 - alignment) * 1.30 + height_penalty + orientation_penalty
	return {
		"edge": edge,
		"normal": normal.normalized(),
		"support": support,
		"local_edge": support.to_local(edge),
		"local_normal": _normal_to_local(support, normal),
		"score": score,
	}


func _candidate_duplicate(candidates: Array[Dictionary], candidate: Dictionary) -> bool:
	var edge: Vector3 = candidate["edge"]
	var support: Node3D = candidate["support"]
	for previous in candidates:
		if previous["support"] == support \
				and (previous["edge"] as Vector3).distance_squared_to(edge) < 0.025:
			return true
	return false


func _candidate_supports_both_hands(candidate: Dictionary) -> bool:
	return _both_hand_contacts_live_for(
		candidate["edge"], candidate["normal"], candidate["support"] as Node3D
	)


func _two_hand_contacts_are_live() -> bool:
	return _both_hand_contacts_live_for(
		_resolve_target_edge(), _resolve_target_normal(), _target_support
	)


func _both_hand_contacts_live_for(edge: Vector3, normal: Vector3, support: Node3D) -> bool:
	var right := Vector3.UP.cross(normal.slide(Vector3.UP)).normalized()
	if right.is_zero_approx():
		return false
	var half_separation := _hand_separation * 0.5
	return _hand_contact_live_for(edge - right * half_separation, normal, support) \
		and _hand_contact_live_for(edge + right * half_separation, normal, support)


func _hand_contact_live_for(edge: Vector3, normal: Vector3, support: Node3D) -> bool:
	if not is_instance_valid(_runner) or not is_instance_valid(support):
		return false
	var outward := normal.slide(Vector3.UP).normalized()
	if outward.is_zero_approx():
		return false
	var space := _runner.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_runner.get_rid()]
	var wall_hit := _support_face_hit(space, exclude, edge, outward, support)
	if wall_hit.is_empty():
		return false
	var top_probe: Vector3 = (wall_hit["position"] as Vector3) - outward * 0.10
	var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		top_probe + Vector3.UP * 0.32,
		top_probe - Vector3.UP * 0.26,
		WORLD_MASK, exclude
	))
	return not top_hit.is_empty() and top_hit["collider"] == support \
		and (top_hit["normal"] as Vector3).y >= 0.65 \
		and absf((top_hit["position"] as Vector3).y - edge.y) <= 0.12


func _validate_target_surface(edge: Vector3, normal: Vector3, support: Node3D) -> bool:
	if not is_instance_valid(_runner) or not is_instance_valid(support):
		return false
	var outward := normal.slide(Vector3.UP).normalized()
	if outward.is_zero_approx():
		return false
	var space := _runner.get_world_3d().direct_space_state
	var exclude: Array[RID] = [_runner.get_rid()]
	if _support_face_hit(space, exclude, edge, outward, support).is_empty():
		return false
	var top_probe := edge - outward * 0.10
	var top_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
		top_probe + Vector3.UP * 0.32,
		top_probe - Vector3.UP * 0.26,
		WORLD_MASK, exclude
	))
	return not top_hit.is_empty() and top_hit["collider"] == support \
		and (top_hit["normal"] as Vector3).y >= 0.65 \
		and absf((top_hit["position"] as Vector3).y - edge.y) <= 0.12


## Finds the support's outward face under `edge`. Thick holds are read 12 cm down;
## thin lips such as a roof deck are read 4 cm down.
func _support_face_hit(
	space: PhysicsDirectSpaceState3D, exclude: Array[RID], edge: Vector3,
	outward: Vector3, support: Node3D
) -> Dictionary:
	for depth: float in [0.12, 0.04]:
		var wall_y := edge.y - depth
		var wall_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(
			Vector3(edge.x, wall_y, edge.z) + outward * 0.36,
			Vector3(edge.x, wall_y, edge.z) - outward * 0.34,
			WORLD_MASK, exclude
		))
		if wall_hit.is_empty() or wall_hit["collider"] != support:
			continue
		var wall_normal: Vector3 = (wall_hit["normal"] as Vector3).slide(Vector3.UP).normalized()
		if wall_normal.dot(outward) >= 0.60:
			return wall_hit
	return {}


func _support_is_live(support: Variant, edge: Vector3, normal: Vector3) -> bool:
	if not is_instance_valid(support):
		return false
	return _validate_target_surface(edge, normal, support as Node3D)


func _path_is_clear(
	from: Vector3, to: Vector3, from_normal: Vector3, to_normal: Vector3,
	arc_height: float, segment_clear: Callable
) -> bool:
	var previous := from
	for step in range(1, PATH_SECTIONS + 1):
		var t := float(step) / float(PATH_SECTIONS)
		var point := _position_on_arc(from, to, from_normal, to_normal, arc_height, t)
		if not segment_clear.call(previous, point):
			return false
		previous = point
	return true


func _remaining_path_clear(
	current: Vector3, from_t: float, target_edge: Vector3, target_normal: Vector3,
	segment_clear: Callable
) -> bool:
	var previous := current
	for step in range(1, PATH_SECTIONS + 1):
		var t := lerpf(from_t, 1.0, float(step) / float(PATH_SECTIONS))
		var point := _flight_position(t, target_edge, target_normal)
		if not segment_clear.call(previous, point):
			return false
		previous = point
	return true


func _flight_position(t: float, target_edge: Vector3, target_normal: Vector3) -> Vector3:
	var target_feet := _edge_feet(target_edge, target_normal)
	return _position_on_arc(
		_flight_start, target_feet, _source_world_normal, target_normal, _arc_height, t
	)


func _position_on_arc(
	from: Vector3, to: Vector3, from_normal: Vector3, to_normal: Vector3,
	arc_height: float, t: float
) -> Vector3:
	var progress_value := smoothstep(0.0, 1.0, t)
	var outward := (from_normal + to_normal).slide(Vector3.UP).normalized()
	if outward.is_zero_approx():
		outward = from_normal.slide(Vector3.UP).normalized()
	var arc := 4.0 * t * (1.0 - t)
	return from.lerp(to, progress_value) + Vector3.UP * arc_height * arc + outward * 0.12 * arc


func _edge_feet(edge: Vector3, normal: Vector3) -> Vector3:
	if not is_instance_valid(_runner):
		return edge
	return edge + normal.normalized() * (_capsule_radius() + 0.015) \
		+ Vector3.UP * (0.06 - _capsule_half_height())


func _capsule_radius() -> float:
	if _runner != null and _runner.has_method("_current_half_height"):
		var collision_shape := _runner.get("collision_shape") as CollisionShape3D
		if collision_shape != null and collision_shape.shape is CapsuleShape3D:
			return (collision_shape.shape as CapsuleShape3D).radius
	return 0.28


func _capsule_half_height() -> float:
	var collision_shape := _runner.get("collision_shape") as CollisionShape3D if _runner != null else null
	if collision_shape != null and collision_shape.shape is CapsuleShape3D:
		return (collision_shape.shape as CapsuleShape3D).height * 0.5
	return 0.60


func _normal_to_local(support: Node3D, normal: Vector3) -> Vector3:
	return (support.global_basis.inverse() * normal).normalized()


func _resolve_source_edge() -> Vector3:
	if is_instance_valid(_source_support):
		return _source_support.to_global(_source_local_edge)
	return _source_world_edge


func _resolve_source_normal() -> Vector3:
	if is_instance_valid(_source_support):
		return (_source_support.global_basis * _source_local_normal).slide(Vector3.UP).normalized()
	return _source_world_normal


func _resolve_target_edge() -> Vector3:
	if is_instance_valid(_target_support):
		return _target_support.to_global(_target_local_edge)
	return Vector3.ZERO


func _resolve_target_normal() -> Vector3:
	if is_instance_valid(_target_support):
		return (_target_support.global_basis * _target_local_normal).slide(Vector3.UP).normalized()
	return Vector3.ZERO


func _phase_name() -> StringName:
	match phase:
		Phase.PRELOAD:
			return &"preload"
		Phase.PUSH:
			return &"push"
		Phase.CATCH:
			return &"catch"
	return &"none"
