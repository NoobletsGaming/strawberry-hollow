extends RefCounted

## Contact planning and capsule motion for an upright, static climbable wall.
const Geometry := preload("res://features/runner/climbing/wall_climb_geometry.gd")
const WallClimbCapability := preload("res://features/runner/climbing/wall_climb_capability.gd")
const ParkourTraversalSnapshot := preload("res://features/runner/movement/parkour_contact_snapshot.gd")

enum Phase { IDLE, ATTACH, HOLD, REACH, JUMP, CORNER }
enum Result { CONTINUE, CAUGHT, FALL }

const WORLD_MASK := 1
const SKIN := 0.006
const HAND_CLEARANCE := 0.025
const SHOE_CLEARANCE := 0.037
const MIN_DIRECTION := 0.27
const HANG_IDLE_DELAY := 0.075
const LEGACY_WALL_PUSH_TIME := 0.10
const CORNER_CLEARANCE_SAMPLES := 16
const PATH_CLEARANCE_SAMPLES := 12
const GAZE_CATCH_SETTLE_SECONDS := 0.34
const LATERAL_REACH_COMMIT_PROGRESS := 0.55
const LATERAL_REACH_REVERSAL_DOT := -0.70
const LATERAL_GAP_CATCH_MIN_PROGRESS := 0.55
const LATERAL_GAP_CATCH_SETTLE_SECONDS := 0.28
const LATERAL_GAP_ARRIVAL_GRACE_SECONDS := 0.08
const LATERAL_GAP_TWO_HAND_EARLY_QUEUE_START_PROGRESS := 0.45
const LATERAL_GAP_TWO_HAND_EARLY_QUEUE_SECONDS := 0.12
const LATERAL_GAP_HAND_SEPARATION := 0.09
const LATERAL_GAP_DIRECTION_MATCH_DOT := 0.84
const LATERAL_GAP_OPPOSITE_DIRECTION_DOT := -0.84
const MAX_ADAPTIVE_SUPPORT_CARRY_STEP := 0.12
const BRACED_LEAP_MIN_DISTANCE := 0.56
const BRACED_LEAP_CANCEL_DOT := -0.72
const BRACED_LEAP_PRELOAD_SECONDS := 0.11
## After a leap lands, the body sinks into the grip and recovers over this time.
const CATCH_SETTLE_SECONDS := 0.26
## A pose jump at a phase change (catch, cancel, one-hand catch) fades out over
## this time instead of popping in one tick.
const POSE_BLEND_SECONDS := 0.10
## On a fresh catch, hands whose grips differ by at least this in height (or in
## distance from the body) catch one after the other: lower or nearer first.
const CATCH_STAGGER_MIN_OFFSET := 0.02

## A manual side jump across a gap and how the player asked to catch it: Jump
## again for both hands, or the opposite direction for one. One object so a
## leap, catch, miss or cancel clears it in a single call.
class GapCatch:
	## This leap is a manual side jump awaiting a catch.
	var flight := false
	## Opposite direction pressed: catch one-handed once that hand is in reach.
	var one_hand_armed := false
	var confirmed := false
	var hand_count := 0
	## An early two-hand press is held this long for both grips to come in reach.
	var queue_remaining := 0.0
	## After arrival without a catch, a short grace before falling (-1: unused).
	var arrival_grace := -1.0
	var miss_velocity := Vector3.ZERO
	## After a catch, how long the catch pose keeps its hand count.
	var settle_time := 0.0
	var missed := false

	## Ends the flight, keeping the catch count and settle time.
	func end_flight() -> void:
		flight = false
		one_hand_armed = false
		confirmed = false
		queue_remaining = 0.0
		arrival_grace = -1.0
		miss_velocity = Vector3.ZERO

	## Ends the flight without a catch.
	func miss() -> void:
		end_flight()
		hand_count = 0
		settle_time = 0.0
		missed = true

	func confirm(hands: int) -> void:
		one_hand_armed = false
		queue_remaining = 0.0
		hand_count = hands
		confirmed = true


var phase: Phase = Phase.IDLE
var frame := Basis.IDENTITY
var contacts: Array[Dictionary] = [{}, {}, {}, {}]
var outward_velocity := Vector3.ZERO
var body_weight := 0.0

var _runner: CharacterBody3D
var _collider: CollisionShape3D
var _adaptive_surface := false
var _face: Dictionary = {}
var _corner_face: Dictionary = {}
var _corner_frame := Basis.IDENTITY
var _corner_reversing := false
var _corner_controls: Array[Vector3] = []
var _offsets: Array[Vector3] = []
var _lengths: Array[float] = []
var _body_inset: float
var _start: Vector3
var _finish: Vector3
var _elapsed := 0.0
var _duration := 0.0
var _planned: Array[Dictionary] = [{}, {}, {}, {}]
var _lead := 0
var _next_lead := 0
var _arc_height := 0.0
var _short_side_hop := false
var _braced_leap := false
var _leap_heading := Vector3.ZERO
var _reach_is_lateral := false
var _reach_reversing := false
var _reach_lateral_sign := 0.0
var _reach_heading := Vector3.ZERO
var _gaze_carry_direction := Vector3.ZERO
var _gaze_carry_strength := 0.0
var _input_retry := 0.0
var _neutral_hold_time := 0.0
var _last_direction := Vector3.ZERO
var _last_successful_two_hand_gap_heading := Vector3.ZERO
var _pending_lateral_gap: Dictionary = {}
var _gap := GapCatch.new()
var _catch_settle := 0.0
var _catch_drop := 0.0
var _trailing_hand := -1
## Presentation blending across phase changes: the last submitted pose, the
## offsets still fading out, and what the pose was following last tick.
var _shown_targets: Array[Vector3] = []
var _shown_weights: Array[float] = []
var _shown_lean := 0.0
var _target_offsets: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _weight_offsets: Array[float] = [0.0, 0.0, 0.0, 0.0]
var _lean_offset := 0.0
var _pose_key: Array = []
var _carry_support: AnimatableBody3D
var _carry_previous_transform := Transform3D.IDENTITY
var _carry_previous_runner_position := Vector3.ZERO
var _carry_anchor_valid := false
var _path_support: AnimatableBody3D
var _path_support_transform := Transform3D.IDENTITY
var _path_start_local := Vector3.ZERO
var _path_finish_local := Vector3.ZERO
var _path_support_valid := false


func setup(runner: CharacterBody3D, collider: CollisionShape3D, offsets: Array[Vector3], lengths: Array[float], inset: float) -> void:
	_runner = runner
	_collider = collider
	_offsets = offsets
	_lengths = lengths
	_body_inset = inset


func reset() -> void:
	phase = Phase.IDLE
	_adaptive_surface = false
	_face.clear()
	_corner_face.clear()
	_corner_controls.clear()
	_corner_reversing = false
	contacts = [{}, {}, {}, {}]
	_planned = [{}, {}, {}, {}]
	_next_lead = 0
	_elapsed = 0.0
	_duration = 0.0
	_short_side_hop = false
	_braced_leap = false
	_leap_heading = Vector3.ZERO
	_clear_lateral_reach_state()
	_gaze_carry_direction = Vector3.ZERO
	_gaze_carry_strength = 0.0
	_input_retry = 0.0
	_neutral_hold_time = 0.0
	_last_direction = Vector3.ZERO
	_last_successful_two_hand_gap_heading = Vector3.ZERO
	_clear_pending_lateral_gap()
	_gap = GapCatch.new()
	_catch_settle = 0.0
	_catch_drop = 0.0
	_trailing_hand = -1
	_shown_targets.clear()
	_shown_weights.clear()
	_pose_key = []
	_carry_support = null
	_carry_previous_transform = Transform3D.IDENTITY
	_carry_previous_runner_position = Vector3.ZERO
	_carry_anchor_valid = false
	_reset_adaptive_path_support()
	outward_velocity = Vector3.ZERO
	body_weight = 0.0


func try_attach(
	direction: Vector3, manual: bool, grounded_approach: bool = false,
	maximum_hand_height: float = INF, adaptive_surface: bool = false
) -> bool:
	if phase != Phase.IDLE or _collider == null or _offsets.size() != 4 or _lengths.size() != 4:
		return false
	var reach := 0.83 if manual else 0.59
	if grounded_approach:
		reach = (_collider.shape as CapsuleShape3D).radius + 0.11
	var face := Geometry.find_adaptive_face(_runner, direction, reach) \
		if adaptive_surface else Geometry.find_face(_runner, direction, reach)
	var center := _runner.global_position + Vector3.UP * ((_offsets[0].y + _offsets[1].y) * 0.5 + 0.11)
	var fallback_underside: Array[Dictionary] = []
	# A directionally aimed airborne Adaptive catch may reach a real branch
	# underside even when the first horizontal face ray misses. Build the frame
	# from that same body's collision side; stance selection still owns reach,
	# capsule clearance and movement authority.
	if face.is_empty() and adaptive_surface and not grounded_approach \
			and not _runner.is_on_floor() and Vector2(direction.x, direction.z).length() > MIN_DIRECTION:
		fallback_underside = Geometry.find_adaptive_underside_contacts(
			_runner, center, 0.56, -Vector3(direction.x, 0.0, direction.z).normalized()
		)
		for candidate in fallback_underside:
			face = _face_from_underside_contact(candidate)
			if not face.is_empty() and not Geometry.resolve_adaptive_face(_runner, face).is_empty():
				break
			face = {}
	if face.is_empty():
		return false
	if grounded_approach and (face["normal"] as Vector3).dot(direction.normalized()) > -0.86:
		return false
	_adaptive_surface = adaptive_surface
	_face = face
	frame = Basis(_face["right"], _face["up"], _face["normal"]).orthonormalized()
	var candidates := _query_hand_contacts(_face, center, 0.56, fallback_underside) if adaptive_surface \
		else _query_contacts(_face, center, 0.56)
	var pick := _select_stance(candidates, center, Vector3.ZERO, false, false, false, null, maximum_hand_height)
	if pick.is_empty():
		_adaptive_surface = false
		return false
	_begin(pick, Phase.ATTACH, 0.22)
	return true


func _query_contacts(face: Dictionary, center: Vector3, radius: float) -> Array[Dictionary]:
	# Undersides are hand-only supports. Shoes, mantle lips and other support
	# queries continue to use collision-backed upward faces.
	if bool(face.get("underside_frame", false)):
		return []
	if _adaptive_surface or bool(face.get("adaptive", false)):
		return Geometry.find_adaptive_contacts(_runner, face, center, radius)
	return Geometry.find_contacts(_runner, face, center, radius)


func _query_hand_contacts(
	face: Dictionary, center: Vector3, radius: float,
	prequeried_underside: Array[Dictionary] = []
) -> Array[Dictionary]:
	var candidates := _query_contacts(face, center, radius)
	if not (_adaptive_surface or bool(face.get("adaptive", false))):
		return candidates
	var outward: Vector3 = face.get("normal", frame.z)
	var underside := prequeried_underside
	if underside.is_empty():
		underside = Geometry.find_adaptive_underside_contacts(
			_runner, center, radius, outward
		)
	for candidate in underside:
		var duplicate := false
		for existing in candidates:
			if existing["point"].distance_squared_to(candidate["point"]) < 0.009:
				duplicate = true
				break
		if not duplicate:
			candidates.append(candidate)
	return candidates


func _face_from_underside_contact(contact: Dictionary) -> Dictionary:
	if contact.is_empty() or contact.get("contact_kind") != &"underside":
		return {}
	var support := contact.get("face_collider") as Node3D
	if support == null or not is_instance_valid(support):
		return {}
	var point: Vector3 = contact.get("edge_point", Vector3.ZERO)
	var normal: Vector3 = contact.get("edge_normal", Vector3.ZERO)
	normal.y = 0.0
	if normal.length_squared() < 0.0001:
		return {}
	normal = normal.normalized()
	return {
		"wall": contact.get("wall"),
		"point": point,
		"normal": normal,
		"right": Vector3.UP.cross(normal).normalized(),
		"up": Vector3.UP,
		"collider": support,
		"support": support,
		"local_point": contact.get("face_local_point", Vector3.ZERO),
		"support_local_point": contact.get("face_local_point", Vector3.ZERO),
		"support_local_normal": contact.get("face_local_normal", Vector3.ZERO),
		"adaptive": true,
		"root_constrained": contact.get("wall") != null,
		"underside_frame": true,
	}


func _query_face_from(
	origin: Vector3, direction: Vector3, reach: float, required_support: Node3D = null
) -> Dictionary:
	if _adaptive_surface:
		return Geometry.find_adaptive_face_from(
			_runner, origin, direction, reach, required_support
		)
	return Geometry.find_face_from(_runner, origin, direction, reach, required_support)


func get_drop_source_hand_height() -> float:
	var source_contacts := contacts
	if source_contacts[0].is_empty() and source_contacts[1].is_empty():
		source_contacts = _planned
	var highest_hand_height := -INF
	for hand in 2:
		if source_contacts[hand].is_empty():
			continue
		highest_hand_height = maxf(highest_hand_height, (source_contacts[hand]["point"] as Vector3).y)
	if highest_hand_height > -INF:
		return highest_hand_height
	if _runner != null and _offsets.size() >= 2:
		return _runner.global_position.y + (_offsets[0].y + _offsets[1].y) * 0.5
	return _runner.global_position.y if _runner != null else 0.0


func try_jump(input: Vector2) -> bool:
	if phase != Phase.HOLD:
		return false
	var heading := _direction(input) if input.length() > MIN_DIRECTION else frame.y
	var capability := _wall_capability()
	if capability != null:
		return _try_capability_leap(heading, capability)
	var origin := _hand_center()
	var desired_stride := 0.66
	var search_radius := 0.66
	var center := origin + heading * desired_stride
	var candidates := _query_hand_contacts(_face, center, search_radius) if _adaptive_surface \
		else _query_contacts(_face, center, search_radius)
	var pick := _select_stance(candidates, origin, heading, true)
	if pick.is_empty():
		return false
	_begin_leap(pick, origin, heading)
	return true


func has_pending_lateral_gap() -> bool:
	return phase == Phase.HOLD and not _pending_lateral_gap.is_empty()


func is_lateral_gap_flight() -> bool:
	return phase == Phase.JUMP and _gap.flight


func get_lateral_gap_launch_sign() -> float:
	if not is_lateral_gap_flight():
		return 0.0
	return signf(_leap_heading.dot(frame.x))


## True when lateral input points opposite the active gap launch direction.
func is_lateral_gap_opposite_input(input: Vector2) -> bool:
	if not is_lateral_gap_flight() or input.length() <= MIN_DIRECTION \
			or not _is_lateral_gap_heading(_leap_heading):
		return false
	if _braced_leap and _elapsed <= _braced_leap_preload_duration():
		return false
	var requested_heading := _direction(input)
	return _is_lateral_gap_heading(requested_heading) \
		and requested_heading.dot(_leap_heading) <= LATERAL_GAP_OPPOSITE_DIRECTION_DOT


func is_lateral_gap_catch_ready() -> bool:
	if not _lateral_gap_catch_window_open():
		return false
	return not _manual_gap_one_hand_contact(_lateral_gap_one_hand_limb()).is_empty()


## Read-only availability for an explicit two-hand catch at the current flight point.
func can_catch_lateral_gap_two_handed(input: Vector2) -> bool:
	if not _lateral_gap_catch_window_open() or not _matches_lateral_gap_launch(input):
		return false
	return _lateral_gap_two_hand_contacts_are_valid()


func get_lateral_gap_catch_hand_count() -> int:
	if _gap.hand_count <= 0:
		return 0
	if is_lateral_gap_flight() and _gap.confirmed:
		return _gap.hand_count
	if phase == Phase.HOLD and _gap.settle_time > 0.0:
		return _gap.hand_count
	return 0


func get_lateral_gap_catch_lead_limb() -> int:
	var catch_hand_count := get_lateral_gap_catch_hand_count()
	if catch_hand_count <= 0:
		return -1
	return _lateral_gap_one_hand_limb() if catch_hand_count == 1 else _lead


func did_lateral_gap_miss() -> bool:
	return _gap.missed


func try_start_pending_lateral_gap() -> bool:
	if not has_pending_lateral_gap():
		return false
	var plan := _pending_lateral_gap
	var source_position: Vector3 = plan.get("runner_origin", _runner.global_position)
	var pick: Dictionary = plan.get("pick", {})
	var origin: Vector3 = plan.get("origin", Vector3.ZERO)
	var heading: Vector3 = plan.get("heading", Vector3.ZERO)
	_clear_pending_lateral_gap()
	if _runner.global_position.distance_to(source_position) > 0.025 or not _stance_is_live(contacts):
		return false
	if pick.is_empty() or not pick.has("contacts") or not pick.has("lead"):
		return false
	var planned_contacts: Array[Dictionary] = pick["contacts"]
	var lead := int(pick["lead"])
	if planned_contacts.size() != 4 or lead < 0 or lead >= 2:
		return false
	if not _contact_is_live(planned_contacts[lead]):
		return false
	if not _begin_leap(pick, origin, heading, true):
		return false
	return true


func request_lateral_gap_two_hand_catch(input: Vector2) -> bool:
	if _gap.confirmed:
		return false
	if can_catch_lateral_gap_two_handed(input):
		_gap.confirm(2)
		return true
	if not _can_queue_early_lateral_gap_two_hand_catch(input):
		return false
	_gap.queue_remaining = LATERAL_GAP_TWO_HAND_EARLY_QUEUE_SECONDS
	return true


## A fresh opposite A/D input arms one-hand catch until the lead hand is in reach.
func request_lateral_gap_opposite_catch(input: Vector2) -> bool:
	if _gap.confirmed or not is_lateral_gap_opposite_input(input):
		return false
	_gap.queue_remaining = 0.0
	_gap.one_hand_armed = true
	return true


func _can_queue_early_lateral_gap_two_hand_catch(input: Vector2) -> bool:
	if not is_lateral_gap_flight() or not _matches_lateral_gap_launch(input):
		return false
	if _braced_leap and _elapsed <= _braced_leap_preload_duration():
		return false
	return _elapsed / maxf(_duration, 0.001) >= LATERAL_GAP_TWO_HAND_EARLY_QUEUE_START_PROGRESS


func _try_resolve_queued_lateral_gap_two_hand_catch() -> bool:
	if _gap.queue_remaining <= 0.0:
		return false
	if not is_lateral_gap_flight() or _gap.confirmed:
		_gap.queue_remaining = 0.0
		return false
	if not _lateral_gap_catch_window_open() or not _lateral_gap_two_hand_contacts_are_valid():
		return false
	_gap.confirm(2)
	return true


func _matches_lateral_gap_launch(input: Vector2) -> bool:
	if input.length() <= MIN_DIRECTION or not _is_lateral_gap_heading(_leap_heading):
		return false
	var requested_heading := _direction(input)
	return _is_lateral_gap_heading(requested_heading) \
		and requested_heading.dot(_leap_heading) >= LATERAL_GAP_DIRECTION_MATCH_DOT


func _lateral_gap_catch_window_open() -> bool:
	return is_lateral_gap_flight() \
		and not _gap.confirmed \
		and _elapsed / maxf(_duration, 0.001) >= LATERAL_GAP_CATCH_MIN_PROGRESS


func _lateral_gap_one_hand_limb() -> int:
	if not _is_lateral_gap_heading(_leap_heading):
		return _lead
	return 1 if _leap_heading.dot(frame.x) > 0.0 else 0


func _manual_gap_one_hand_contact(limb: int) -> Dictionary:
	if limb < 0 or limb >= 2:
		return {}
	var requested_contact := _planned[limb]
	if _manual_gap_contact_is_reachable_on_destination(requested_contact, limb):
		return requested_contact
	if _lead != limb and _lead >= 0 and _lead < 2:
		var lead_contact := _planned[_lead]
		if _manual_gap_contact_is_reachable_on_destination(lead_contact, limb):
			return lead_contact
	return {}


func _manual_gap_contact_is_reachable_on_destination(contact: Dictionary, limb: int) -> bool:
	if not _lateral_gap_hand_contact_is_valid(contact, limb) \
			or not _can_reach(contact, limb, _finish):
		return false
	var forward := ((contact["point"] as Vector3) - _hand_center()).dot(_leap_heading)
	return forward >= 0.12


func _lateral_gap_hand_contact_is_valid(contact: Dictionary, limb: int) -> bool:
	return limb >= 0 and limb < 2 and _contact_is_live(contact) \
		and _can_reach(contact, limb, _runner.global_position)


func _lateral_gap_two_hand_contacts_are_valid() -> bool:
	if _lead < 0 or _lead >= 2:
		return false
	var other := 1 - _lead
	var lead_contact := _planned[_lead]
	var other_contact := _planned[other]
	if not _lateral_gap_hand_contact_is_valid(lead_contact, _lead) \
			or not _lateral_gap_hand_contact_is_valid(other_contact, other):
		return false
	return (lead_contact["point"] as Vector3).distance_to(other_contact["point"]) \
		>= LATERAL_GAP_HAND_SEPARATION


func _try_capability_leap(heading: Vector3, capability: WallClimbCapability) -> bool:
	var plan := _plan_capability_leap(heading, capability)
	if plan.is_empty():
		return false
	return _begin_leap(plan["pick"], plan["origin"], plan["heading"])


func _plan_capability_leap(
	heading: Vector3, capability: WallClimbCapability, manual_lateral_gap: bool = false
) -> Dictionary:
	var origin := _hand_center()
	var short_side_hop := _is_short_side_hop_heading(heading)
	var required_lead := -1
	if manual_lateral_gap and _is_lateral_gap_heading(heading):
		required_lead = 1 if heading.dot(frame.x) > 0.0 else 0
	if short_side_hop and capability.short_side_leap != null:
		# Keep the familiar nearby lateral hop as the first choice.
		var short_profile := capability.short_side_leap
		var short_candidates := _query_contacts(
			_face, origin + heading * short_profile.stride, short_profile.search_radius
		)
		var short_pick := _select_stance(
			short_candidates, origin, heading, true, false, true, short_profile
		)
		if manual_lateral_gap and required_lead >= 0 \
				and not _manual_gap_pick_has_requested_hand(short_pick, origin, heading, required_lead):
			var anatomical_pick := _select_stance(
				short_candidates, origin, heading, true, false, true, short_profile, INF, required_lead
			)
			if not anatomical_pick.is_empty():
				short_pick = anatomical_pick
		if not short_pick.is_empty():
			short_pick["short_side_hop"] = true
			return _make_capability_leap_plan(short_pick, origin, heading)
	# If the close move is unavailable, search a measured wider window. The
	# separate side allowance lets a cardinal input reach offset masonry lanes.
	# One broad scan covers every measured fallback bound. Progressively relax the
	# stance limits over that same real-contact set instead of repeating ray grids.
	if capability.leap_profiles.is_empty():
		return {}
	var scan_stride := 0.88
	var scan_radius := capability.leap_profiles[0].search_radius
	var candidates := _query_contacts(_face, origin + heading * scan_stride, scan_radius)
	for profile in capability.leap_profiles:
		var pick := _select_stance(
			candidates, origin, heading, true, false, profile.short_side_hop, profile
		)
		if manual_lateral_gap and required_lead >= 0 \
				and not _manual_gap_pick_has_requested_hand(pick, origin, heading, required_lead):
			var anatomical_pick := _select_stance(
				candidates, origin, heading, true, false, profile.short_side_hop, profile, INF, required_lead
			)
			if not anatomical_pick.is_empty():
				pick = anatomical_pick
		if pick.is_empty():
			continue
		pick["short_side_hop"] = profile.short_side_hop
		return _make_capability_leap_plan(pick, origin, heading)
	return {}


func _manual_gap_pick_has_requested_hand(
	pick: Dictionary, origin: Vector3, heading: Vector3, requested_hand: int
) -> bool:
	if pick.is_empty() or requested_hand < 0 or requested_hand >= 2:
		return false
	if int(pick.get("lead", -1)) == requested_hand:
		return true
	var planned: Array = pick.get("contacts", [])
	if planned.size() != 4 or planned[requested_hand].is_empty():
		return false
	var contact: Dictionary = planned[requested_hand]
	var feet: Vector3 = pick.get("feet", _runner.global_position)
	var forward := ((contact["point"] as Vector3) - origin).dot(heading)
	return forward >= 0.12 and _contact_is_live(contact) \
		and _can_reach(contact, requested_hand, feet)


func _make_capability_leap_plan(pick: Dictionary, origin: Vector3, heading: Vector3) -> Dictionary:
	return {
		"pick": pick,
		"origin": origin,
		"heading": heading,
		"runner_origin": _runner.global_position,
	}


func _begin_leap(pick: Dictionary, origin: Vector3, heading: Vector3, manual_lateral_gap: bool = false) -> bool:
	var grip: Vector3 = pick["contacts"][pick["lead"]]["point"]
	var feet: Vector3 = pick["feet"]
	_short_side_hop = bool(pick.get("short_side_hop", _is_short_side_hop_heading(heading)))
	_arc_height = _jump_arc_height(feet, grip, origin, _short_side_hop)
	var duration := 0.54
	if _wall_capability() != null:
		var planar_distance := (grip - origin - frame.z * (grip - origin).dot(frame.z)).length()
		var rise := maxf(0.0, feet.y - _runner.global_position.y)
		if _short_side_hop:
			duration = clampf(0.40 + planar_distance * 0.10 + rise * 0.08, 0.44, 0.56)
		else:
			duration = clampf(0.43 + planar_distance * 0.12 + rise * 0.08, 0.50, 0.68)
	_begin(pick, Phase.JUMP, duration)
	_last_successful_two_hand_gap_heading = Vector3.ZERO
	_leap_heading = heading.normalized() if heading.length_squared() > 0.0001 else frame.y
	_braced_leap = not _short_side_hop \
		and _start.distance_to(_finish) >= BRACED_LEAP_MIN_DISTANCE \
		and _stance_is_live(contacts)
	_gap.flight = manual_lateral_gap
	return true


func _jump_arc_height(finish: Vector3, grip: Vector3, origin: Vector3, short_side_hop: bool = false) -> float:
	if _wall_capability() == null:
		return 0.14 + minf(0.12, maxf(0.0, finish.y - _runner.global_position.y) * 0.17)
	var planar_distance := (grip - origin - frame.z * (grip - origin).dot(frame.z)).length()
	var rise := maxf(0.0, finish.y - _runner.global_position.y)
	if short_side_hop:
		return clampf(0.08 + planar_distance * 0.05 + rise * 0.04, 0.10, 0.14)
	return clampf(0.14 + planar_distance * 0.11 + rise * 0.10, 0.15, 0.36)


func _is_short_side_hop_heading(heading: Vector3) -> bool:
	return _wall_capability() != null and absf(heading.dot(frame.x)) > 0.84 \
		and absf(heading.dot(frame.y)) < 0.42


func _is_lateral_gap_heading(heading: Vector3) -> bool:
	return absf(heading.dot(frame.x)) > 0.84 and absf(heading.dot(frame.y)) < 0.42


func find_mantle_edge(summit_only: bool = false) -> Dictionary:
	if phase != Phase.HOLD:
		return {}
	var center := _hand_center()
	var wall := _face.get("wall") as Node3D
	if not _adaptive_surface and (wall == null or not is_instance_valid(wall)):
		return {}
	if _adaptive_surface and Geometry.resolve_adaptive_face(_runner, _face).is_empty():
		return {}
	var capability := _wall_capability()
	if summit_only:
		if capability == null or capability.summit_marker == null:
			return {}
		if absf(capability.summit_marker.global_position.y - center.y) > capability.summit_height_tolerance:
			return {}
	var options := _query_contacts(_face, center + Vector3.UP * 0.20, 0.36)
	var roof_reach := capability.roof_reach if capability != null else 0.27
	var best: Dictionary = {}
	var best_dist := INF
	for option in options:
		var point: Vector3 = option["point"]
		if absf((point - center).dot(frame.x)) > 0.28 or point.y < center.y - 0.09 or point.y > center.y + roof_reach:
			continue
		# A mantle needs a deep floor beyond the lip, and room for the full capsule.
		var edge := point + frame.z * 0.028
		var retreat := edge - frame.z * 0.44
		var ground := _ray(retreat + Vector3.UP * 0.21, retreat - Vector3.UP * 0.06)
		if ground.is_empty() or (ground["normal"] as Vector3).y < 0.75:
			continue
		if summit_only:
			var landing_collider := ground.get("collider") as Object
			if capability == null or not capability.is_summit_collider(landing_collider):
				continue
		if absf((ground["position"] as Vector3).y - edge.y) > 0.05:
			continue
		var landing := retreat + Vector3.UP * 0.055
		var lift := Vector3(_runner.global_position.x, landing.y, _runner.global_position.z)
		if not _clear_segment(_runner.global_position, lift) or not _clear_segment(lift, landing):
			continue
		var dist := point.distance_squared_to(center)
		if dist < best_dist:
			best_dist = dist
			var support := option.get("collider") as Node3D
			var landing_support := ground.get("collider") as Node3D
			best = {
				"edge": edge,
				"lift": lift,
				"landing": landing,
				"support": support,
				"support_local_edge": support.to_local(edge) if is_instance_valid(support) else Vector3.ZERO,
				"support_local_front_normal": support.global_basis.transposed() * frame.z
					if is_instance_valid(support) else frame.z,
				"support_local_top_normal": support.global_basis.transposed() * option["top_normal"]
					if is_instance_valid(support) else option["top_normal"],
				"landing_support": landing_support,
				"landing_support_local_point": landing_support.to_local(ground["position"])
					if is_instance_valid(landing_support) else Vector3.ZERO,
				"landing_support_local_normal": landing_support.global_basis.transposed() * ground["normal"]
					if is_instance_valid(landing_support) else ground["normal"],
			}
	return best


func tick(input: Vector2, delta: float, allow_reach_cancel: bool = true) -> Result:
	if _gap.queue_remaining > 0.0 and not _try_resolve_queued_lateral_gap_two_hand_catch():
		_gap.queue_remaining = maxf(0.0, _gap.queue_remaining - delta)
	if is_lateral_gap_flight() and _gap.one_hand_armed \
			and not _gap.confirmed and is_lateral_gap_catch_ready():
		var one_hand_limb := _lateral_gap_one_hand_limb()
		_planned[one_hand_limb] = _manual_gap_one_hand_contact(one_hand_limb)
		_lead = one_hand_limb
		_gap.confirm(1)
	if phase == Phase.HOLD and input.length_squared() <= MIN_DIRECTION * MIN_DIRECTION:
		_neutral_hold_time = minf(_neutral_hold_time + delta, HANG_IDLE_DELAY)
	else:
		_neutral_hold_time = 0.0
	if phase == Phase.IDLE:
		return Result.FALL
	_catch_settle = maxf(0.0, _catch_settle - delta)
	if phase == Phase.HOLD and _gap.settle_time > 0.0:
		_gap.settle_time = maxf(0.0, _gap.settle_time - delta)
		if _gap.settle_time <= 0.0:
			_gap.hand_count = 0
	var adaptive_face_live := true
	if _adaptive_surface:
		# Once the receiving hand carries the turn, the old face no longer
		# owns support. Keep its basis only as the start of the pose curve.
		var handed_off := phase == Phase.CORNER and _elapsed >= _duration * 0.5
		var resolved_face := Geometry.resolve_adaptive_face(_runner, _corner_face if handed_off else _face)
		adaptive_face_live = not resolved_face.is_empty()
		if adaptive_face_live:
			if not handed_off:
				_face = resolved_face
				frame = Basis(_face["right"], _face["up"], _face["normal"]).orthonormalized()
			_refresh_adaptive_contacts()
	var wall := _face.get("wall") as Node3D
	if (_adaptive_surface and not adaptive_face_live) \
		or (not _adaptive_surface and (not is_instance_valid(wall) or not wall.is_in_group("climbable_wall"))):
		if _gap.flight:
			if _gap.arrival_grace >= 0.0:
				outward_velocity = _gap.miss_velocity
			_gap.miss()
		return Result.FALL
	if phase == Phase.HOLD:
		_reset_adaptive_path_support()
	else:
		if not _follow_adaptive_path_support():
			if phase == Phase.REACH:
				return _mark_lateral_gap_failure(_cancel_transfer())
			return Result.FALL

	if phase == Phase.HOLD:
		outward_velocity = Vector3.ZERO
		if not _carry_runner_with_adaptive_support():
			return Result.FALL
		for limb in 4:
			if contacts[limb].is_empty():
				continue
			var contact_live := _contact_is_live(contacts[limb])
			var hand_reachable := limb >= 2 or _can_reach(
				contacts[limb], limb, _runner.global_position
			)
			if not contact_live or not hand_reachable:
				contacts[limb] = {}
				_planned[limb] = {}
		if contacts[0].is_empty() and contacts[1].is_empty():
			_clear_pending_lateral_gap()
			return Result.FALL
		var heading := _direction(input)
		_input_retry = maxf(0.0, _input_retry - delta)
		if input.length() > MIN_DIRECTION and (_input_retry <= 0.0 or heading.dot(_last_direction) < 0.78):
			if has_pending_lateral_gap():
				var pending_heading: Vector3 = _pending_lateral_gap.get("heading", Vector3.ZERO)
				if heading.dot(pending_heading) > 0.84:
					if _try_short_same_hold_lateral_lead_reach(heading):
						return Result.CONTINUE
					if _try_regrip_lateral_destination_hold(heading):
						return Result.CONTINUE
					_input_retry = 0.13
					_last_direction = heading
					return Result.CONTINUE
				_clear_pending_lateral_gap()
			# Adaptive surfaces may meet at a real concave or convex edge where
			# a same-face reach is still technically available but the full capsule
			# path is blocked by the return panel. Resolve that connected corner
			# before proposing another same-face regrip.
			var started := _try_corner_transfer(heading) if _adaptive_surface else false
			if not started:
				started = _try_reach(heading)
			if not started and not _adaptive_surface:
				started = _try_corner_transfer(heading)
			if not started and _is_lateral_gap_heading(heading):
				started = _try_short_same_hold_lateral_lead_reach(heading)
			if not started and _is_lateral_gap_heading(heading):
				started = _try_regrip_lateral_destination_hold(heading)
			if not started:
				var capability := _wall_capability()
				if capability != null:
					if _is_lateral_gap_heading(heading):
						_pending_lateral_gap = _plan_capability_leap(heading, capability, true)
					else:
						_try_capability_leap(heading, capability)
				elif input.y < -MIN_DIRECTION:
					# Keep the established upward-only fallback on ordinary walls.
					try_jump(input)
			_input_retry = 0.13
			_last_direction = heading
		elif input.length() <= MIN_DIRECTION:
			_input_retry = 0.0
		return Result.CONTINUE

	_reset_adaptive_support_carry()

	if phase == Phase.CORNER:
		if _adaptive_surface:
			if allow_reach_cancel and _elapsed < _duration * 0.5 and (input.length() <= MIN_DIRECTION \
					or _direction(input).dot(_last_direction) <= LATERAL_REACH_REVERSAL_DOT):
				_corner_reversing = true
			if not _contact_is_live(_planned[_lead]) or Geometry.resolve_adaptive_face(_runner, _corner_face).is_empty():
				if _elapsed >= _duration * 0.5:
					return Result.FALL
				_corner_reversing = true
			if _elapsed <= _duration * 0.5 and not _contact_is_live(contacts[1 - _lead]):
				return Result.FALL
		elif not _contact_is_live(_planned[_lead]):
			return _cancel_corner_transfer()
		var next_time := clampf(_elapsed + (-delta if _corner_reversing else delta), 0.0, _duration)
		var corner_t := next_time / _duration
		var corner_destination := _corner_path_position(corner_t)
		var corner_before := _runner.global_position
		if _adaptive_surface:
			if not _corner_load_reachable(_elapsed / _duration, corner_before, _corner_frame, _lead, _planned):
				return Result.FALL
			if not _clear_segment(corner_before, corner_destination) or not _corner_load_reachable(
					corner_t, corner_destination, _corner_frame, _lead, _planned):
				return _blocked_corner_step()
		var corner_motion := corner_destination - corner_before
		if corner_motion.length_squared() > 0.000001:
			_runner.move_and_collide(corner_motion, false, 0.001)
		outward_velocity = (_runner.global_position - corner_before) / maxf(delta, 0.001)
		if _adaptive_surface and _runner.global_position.distance_to(corner_destination) > 0.003:
			return _blocked_corner_step()
		if _runner.global_position.distance_to(corner_destination) > 0.02:
			return _cancel_corner_transfer()
		_elapsed = next_time
		if _corner_reversing and corner_t <= 0.0:
			return _cancel_corner_transfer()
		if corner_t < 1.0:
			return Result.CONTINUE
		contacts = _planned
		_face = _corner_face
		_corner_face = {}
		_corner_controls.clear()
		frame = _corner_frame
		_last_successful_two_hand_gap_heading = Vector3.ZERO
		phase = Phase.HOLD
		_next_lead = 1 - _lead
		_input_retry = 0.0
		outward_velocity = Vector3.ZERO
		return Result.CAUGHT

	if not _contact_is_live(_planned[_lead]):
		return _mark_lateral_gap_failure(_cancel_transfer())
	if _adaptive_surface and phase == Phase.REACH and _reach_is_lateral \
			and not _reach_reversing \
			and _elapsed / maxf(_duration, 0.001) < LATERAL_REACH_COMMIT_PROGRESS \
			and not _can_reach(_planned[_lead], _lead, _finish):
		# A separate moving destination may remain collision-live while moving
		# beyond the accepted hand's reach. Cancel before commitment by retracing
		# the existing path, keeping its source hand planted throughout recovery.
		if _can_retrace_reach_to_source():
			_reach_reversing = true
		else:
			return _mark_lateral_gap_failure(Result.FALL)
	if _adaptive_surface and phase == Phase.REACH \
			and not _reach_reversing \
			and _elapsed / maxf(_duration, 0.001) >= LATERAL_REACH_COMMIT_PROGRESS:
		# A moving target can stay collision-live while leaving the hand outside
		# the rig's reach. Revalidate against the runner's current path position.
		var projected_feet := _path_position(_elapsed / maxf(_duration, 0.001))
		if not _can_reach(_planned[_lead], _lead, projected_feet):
			if _can_retrace_reach_to_source():
				_reach_reversing = true
			else:
				return _mark_lateral_gap_failure(Result.FALL)
	if phase == Phase.REACH and _elapsed < _duration * 0.55 and not _contact_is_live(contacts[1 - _lead]):
		return _mark_lateral_gap_failure(_cancel_transfer())
	if allow_reach_cancel and _reach_is_lateral and not _reach_reversing \
		and _elapsed / maxf(_duration, 0.001) < LATERAL_REACH_COMMIT_PROGRESS:
		_reach_reversing = _lateral_reach_cancel_requested(input)
	if phase == Phase.JUMP and _braced_leap and _elapsed <= _braced_leap_preload_duration() \
		and _stance_is_live(contacts) and input.length() > MIN_DIRECTION \
		and _direction(input).dot(_leap_heading) <= BRACED_LEAP_CANCEL_DOT:
		phase = Phase.HOLD
		_planned = contacts.duplicate()
		_elapsed = 0.0
		_duration = 0.0
		_braced_leap = false
		_leap_heading = Vector3.ZERO
		_gap = GapCatch.new()
		_input_retry = 0.0
		outward_velocity = Vector3.ZERO
		return Result.CONTINUE
	if _reach_reversing:
		_elapsed = maxf(_elapsed - delta, 0.0)
	else:
		_elapsed = minf(_elapsed + delta, _duration)
	var t := _elapsed / _duration
	var destination := _path_position(t)
	var before := _runner.global_position
	var motion := destination - before
	if motion.length_squared() > 0.000001:
		_runner.move_and_collide(motion, false, 0.001)
	outward_velocity = (_runner.global_position - before) / maxf(delta, 0.001)
	if _runner.global_position.distance_to(destination) > 0.02:
		return _mark_lateral_gap_failure(_cancel_transfer())
	if _reach_reversing and _elapsed <= 0.0:
		phase = Phase.HOLD
		_planned = contacts.duplicate()
		_elapsed = 0.0
		_duration = 0.0
		_clear_lateral_reach_state()
		_input_retry = 0.0
		outward_velocity = Vector3.ZERO
		return Result.CONTINUE
	if t < 1.0:
		return Result.CONTINUE
	if _gap.queue_remaining > 0.0:
		_try_resolve_queued_lateral_gap_two_hand_catch()
	var completed_manual_gap := _gap.flight
	var gap_caught := _gap.confirmed
	var catch_hand_count := _gap.hand_count
	var one_hand_limb := _lateral_gap_one_hand_limb()
	var catch_contacts_valid := false
	if catch_hand_count == 1:
		catch_contacts_valid = _lateral_gap_hand_contact_is_valid(_planned[one_hand_limb], one_hand_limb) \
			and _can_reach(_planned[one_hand_limb], one_hand_limb, _finish)
	elif catch_hand_count == 2:
		catch_contacts_valid = _lateral_gap_two_hand_contacts_are_valid()
	if completed_manual_gap and (not gap_caught or not catch_contacts_valid):
		if not gap_caught and catch_hand_count == 0:
			if _gap.arrival_grace < 0.0:
				_gap.arrival_grace = LATERAL_GAP_ARRIVAL_GRACE_SECONDS
				_gap.miss_velocity = outward_velocity
			else:
				_gap.arrival_grace = maxf(0.0, _gap.arrival_grace - delta)
			if _gap.arrival_grace > 0.0:
				outward_velocity = Vector3.ZERO
				return Result.CONTINUE
		var miss_velocity := _gap.miss_velocity if _gap.arrival_grace >= 0.0 else outward_velocity
		_gap.miss()
		outward_velocity = miss_velocity
		return Result.FALL
	if phase == Phase.JUMP and (_braced_leap or _wall_capability() != null):
		_catch_settle = CATCH_SETTLE_SECONDS
		_catch_drop = clampf(_arrival_speed() * 0.022, 0.012, 0.03)
	contacts = _planned.duplicate()
	if completed_manual_gap and catch_hand_count == 1:
		# Put the destination grip on the hand that matches the launch direction.
		contacts[one_hand_limb] = _planned[one_hand_limb]
		contacts[1 - one_hand_limb] = {}
		_lead = one_hand_limb
	if completed_manual_gap and catch_hand_count == 2:
		_last_successful_two_hand_gap_heading = _leap_heading
	phase = Phase.HOLD
	_clear_lateral_reach_state()
	_braced_leap = false
	_leap_heading = Vector3.ZERO
	_next_lead = 1 - _lead
	_input_retry = 0.0
	outward_velocity = Vector3.ZERO
	if completed_manual_gap:
		_gap.end_flight()
		_gap.settle_time = LATERAL_GAP_CATCH_SETTLE_SECONDS
	return Result.CAUGHT


func _try_reach(heading: Vector3) -> bool:
	var origin := _hand_center()
	var candidates := _query_hand_contacts(_face, origin + heading * 0.28, 0.55)
	var pick := _select_stance(candidates, origin, heading, false)
	if pick.is_empty():
		return false
	var side_step := absf(heading.dot(frame.y)) < 0.25
	_begin(pick, Phase.REACH, 0.32 if side_step else 0.41)
	if _is_lateral_reach_eligible(heading):
		_reach_is_lateral = true
		_reach_lateral_sign = signf(heading.dot(frame.x))
		_reach_heading = heading
	return true


func _try_short_same_hold_lateral_lead_reach(heading: Vector3) -> bool:
	if _wall_capability() == null or not _is_lateral_gap_heading(heading) \
			or _lead < 0 or _lead >= 2:
		return false
	var moving_hand := _lead
	var support_hand := 1 - moving_hand
	var source := contacts[moving_hand]
	var support := contacts[support_hand]
	if not _contact_is_live(source) or not _contact_is_live(support):
		return false
	var source_collider := source.get("collider") as StaticBody3D
	var support_collider := support.get("collider") as StaticBody3D
	if not is_instance_valid(source_collider) or not is_instance_valid(support_collider):
		return false
	if source_collider == support_collider \
			and not _is_reverse_of_last_successful_two_hand_gap(heading):
		return false
	var source_point: Vector3 = source["point"]
	var candidates := _query_contacts(
		_face, source_point + heading * 0.03, 0.30
	)
	var start := _runner.global_position
	var origin := _hand_center()
	for candidate in candidates:
		if candidate.get("collider") != source_collider or not _contact_is_live(candidate):
			continue
		var candidate_point: Vector3 = candidate["point"]
		var candidate_delta := candidate_point - source_point
		var forward := candidate_delta.dot(heading)
		var side := (candidate_delta - heading * forward).length()
		if forward < 0.015 or forward > 0.09 or side > 0.12 \
				or absf(candidate_delta.dot(frame.y)) > 0.08:
			continue
		var planned := contacts.duplicate()
		planned[moving_hand] = {}
		if _conflicts_with(candidate, planned):
			continue
		var full_feet := _feet_for_grip(candidate_point, moving_hand)
		for body_fraction: float in [1.0, 0.5]:
			var feet: Vector3 = start.lerp(full_feet, body_fraction)
			var body_delta := feet - start
			if body_delta.dot(heading) <= 0.0 or body_delta.dot(heading) > 0.14 \
					or body_delta.length() > 0.16:
				continue
			if not _point_clear(feet) or not _clear_path(feet, false, false, candidate_point, origin):
				continue
			var midpoint := _reach_position(start, feet, 0.5)
			if not _can_reach(support, support_hand, midpoint) \
					or not _can_reach(support, support_hand, feet) \
					or not _can_reach(candidate, moving_hand, midpoint) \
					or not _can_reach(candidate, moving_hand, feet):
				continue
			planned = contacts.duplicate()
			planned[moving_hand] = candidate
			_add_foot_contacts(planned, feet)
			_begin({"feet": feet, "contacts": planned, "lead": moving_hand}, Phase.REACH, 0.16)
			if _is_lateral_reach_eligible(heading):
				_reach_is_lateral = true
				_reach_lateral_sign = signf(heading.dot(frame.x))
				_reach_heading = heading
			return true
	return false


func _is_reverse_of_last_successful_two_hand_gap(heading: Vector3) -> bool:
	return _last_successful_two_hand_gap_heading.length_squared() > 0.0001 \
		and _is_lateral_gap_heading(heading) \
		and _last_successful_two_hand_gap_heading.normalized().dot(heading.normalized()) \
		<= LATERAL_GAP_OPPOSITE_DIRECTION_DOT


func _try_regrip_lateral_destination_hold(heading: Vector3) -> bool:
	if _wall_capability() == null or not _is_lateral_gap_heading(heading) \
			or _lead < 0 or _lead >= 2:
		return false
	var regrip_hand := 1 - _lead
	var destination := contacts[_lead]
	var trailing := contacts[regrip_hand]
	if not _contact_is_live(destination) or not _contact_is_live(trailing):
		return false
	var destination_collider := destination.get("collider") as StaticBody3D
	var trailing_collider := trailing.get("collider") as StaticBody3D
	if not is_instance_valid(destination_collider) or destination_collider == trailing_collider:
		return false

	var grip_point: Vector3 = destination["point"]
	var candidates := _query_contacts(
		_face, grip_point - heading * (LATERAL_GAP_HAND_SEPARATION + 0.005), 0.30
	)
	var origin := _hand_center()
	var start := _runner.global_position
	for forward_step: float in [0.0, 0.03, 0.06, 0.09, 0.12, 0.15, 0.18]:
		for outward_step: float in [0.0, 0.03, 0.06, 0.09]:
			var feet: Vector3 = start + heading * forward_step + frame.z * outward_step
			if not _point_clear(feet) or not _clear_path(feet, false, false, grip_point, origin):
				continue
			var midpoint := _reach_position(start, feet, 0.5)
			if not _can_reach(destination, _lead, midpoint) or not _can_reach(destination, _lead, feet):
				continue
			var best_contact: Dictionary = {}
			var best_cost := INF
			for candidate in candidates:
				if candidate.get("collider") != destination_collider \
						or not _contact_is_live(candidate):
					continue
				if (candidate["point"] as Vector3).distance_to(grip_point) < LATERAL_GAP_HAND_SEPARATION:
					continue
				if not _can_reach(candidate, regrip_hand, midpoint) \
						or not _can_reach(candidate, regrip_hand, feet):
					continue
				var reach_cost := (candidate["point"] as Vector3).distance_to(_joint_origin(regrip_hand, feet))
				reach_cost += absf((candidate["point"] as Vector3).y - grip_point.y) * 0.5
				if reach_cost < best_cost:
					best_cost = reach_cost
					best_contact = candidate
			if best_contact.is_empty():
				continue

			var planned := contacts.duplicate()
			planned[regrip_hand] = best_contact
			_add_foot_contacts(planned, feet)
			_begin({"feet": feet, "contacts": planned, "lead": regrip_hand}, Phase.REACH, 0.22)
			if _is_lateral_reach_eligible(heading):
				_reach_is_lateral = true
				_reach_lateral_sign = signf(heading.dot(frame.x))
				_reach_heading = heading
			return true
	return false


func _is_lateral_reach_eligible(heading: Vector3) -> bool:
	if absf(heading.dot(frame.x)) <= 0.84 or absf(heading.dot(frame.y)) >= 0.42:
		return false
	var support_hand := 1 - _lead
	return support_hand >= 0 and support_hand < 2 \
		and not contacts[support_hand].is_empty() \
		and _contact_is_live(contacts[support_hand])


func _lateral_reach_cancel_requested(input: Vector2) -> bool:
	if input.length() <= MIN_DIRECTION:
		return true
	return _direction(input).dot(_reach_heading) <= LATERAL_REACH_REVERSAL_DOT


func _clear_lateral_reach_state() -> void:
	_reach_is_lateral = false
	_reach_reversing = false
	_reach_lateral_sign = 0.0
	_reach_heading = Vector3.ZERO


## Authored walls can provide a corner point; Adaptive walls can derive it
## from the intersection of the two currently collision-backed faces.
func _try_corner_transfer(heading: Vector3) -> bool:
	var capability := _wall_capability()
	var has_authored_corner := capability != null and capability.corner_point_query.is_valid()
	if not has_authored_corner and not _adaptive_surface:
		return false
	var lateral := heading.dot(frame.x)
	if absf(lateral) < 0.80 or absf(heading.dot(frame.y)) > 0.42:
		return false
	var tangent := frame.x * signf(lateral)
	var wall_normal: Vector3 = _face.get("normal", frame.z)
	var capsule := _collider.shape as CapsuleShape3D
	var clearance := capsule.radius + 0.09
	var wall := _face.get("wall") as Node3D
	var start := _runner.global_position
	var corners: Array[Vector3] = []
	if has_authored_corner:
		corners.append(capability.get_corner_point(wall_normal, tangent))
	else:
		corners = _adaptive_corner_candidates(tangent, wall_normal)
	# An outside turn exposes a face whose outward normal follows the requested
	# tangent. A concave inside return exposes the opposite outward normal. Query
	# both from their respective free-space quadrants and accept only real faces
	# that meet at this corner and a clear full-capsule path.
	for corner in corners:
		var relative := _runner.global_position - corner
		var along := relative.dot(tangent)
		var outward := relative.dot(wall_normal)
		if along < -0.95 or along > 0.16 \
				or outward < capsule.radius - 0.12 or outward > capsule.radius + 0.75:
			continue
		if _hand_center().distance_to(corner + Vector3.UP * _hand_center().y) > 0.78:
			continue
		for corner_side: float in [1.0, -1.0]:
			var next_normal := tangent * corner_side
			var next_frame := Basis(
				Vector3.UP.cross(next_normal).normalized(), Vector3.UP, next_normal
			).orthonormalized()
			# The next frame's X axis flips on left turns, so preserve side from the incoming wall normal.
			var next_face_side := -wall_normal * corner_side
			if not has_authored_corner and not _adaptive_corner_faces_intersect(
				corner, wall_normal, tangent, next_normal, next_face_side, wall
			):
				continue
			var target_origin := corner + next_normal * clearance + next_face_side * clearance
			target_origin.y = _corner_query_height()
			var next_face := _query_face_from(target_origin, -next_normal, capsule.radius + 0.22, wall)
			if next_face.is_empty():
				continue
			var face_offset: Vector3 = next_face.get("point", corner) - corner
			face_offset.y = 0.0
			if face_offset.length() > 0.95:
				continue
			if _adaptive_surface:
				var near_edge := corner + next_face_side * 0.035 + next_normal * 0.12
				near_edge.y = _corner_query_height()
				var edge_hit := _query_face_from(near_edge, -next_normal, 0.30, wall)
				if edge_hit.is_empty():
					continue
				var edge := corner + next_normal * ((edge_hit["point"] as Vector3) - corner).dot(next_normal)
				var source_probe := edge - tangent * 0.035 + wall_normal * 0.12
				source_probe.y = _corner_query_height()
				var source_hit := _query_face_from(source_probe, -wall_normal, 0.30, wall)
				if source_hit.is_empty():
					continue
				edge += wall_normal * ((source_hit["point"] as Vector3) - edge).dot(wall_normal)
				edge.y = _hand_center().y
				if _begin_supported_corner(edge, next_face, next_frame, heading, corner_side > 0.0):
					return true
				continue
			var target_center := corner + next_face_side * 0.22
			target_center.y = _hand_center().y
			var candidates := _query_contacts(next_face, target_center, 0.58)
			var pick := _select_corner_stance(candidates, next_frame, next_face)
			if pick.is_empty():
				continue

			var finish: Vector3 = pick["feet"]
			var waypoint := corner + tangent * (corner_side * clearance) + wall_normal * clearance
			waypoint.y = lerpf(_runner.global_position.y, finish.y, 0.5)
			var corner_controls := _make_corner_controls(start, waypoint, finish)
			if not _corner_curve_is_clear(corner_controls):
				continue
			_corner_frame = next_frame
			_corner_face = next_face
			_corner_controls = corner_controls
			_corner_reversing = false
			_lead = int(pick["lead"])
			_start = start
			_finish = finish
			_planned = pick["contacts"]
			_elapsed = 0.0
			_duration = 0.62
			phase = Phase.CORNER
			_last_direction = heading
			return true
	return false


# A hand must still be able to hold the near edge when the reaching hand
# meets the next face. Approach by ordinary shimmies before starting the turn.
func _begin_supported_corner(
	edge: Vector3, next_face: Dictionary, next_frame: Basis, heading: Vector3, outside: bool
) -> bool:
	var start := _runner.global_position
	var lead := 1 if heading.dot(frame.x) > 0.0 else 0
	var tangent := frame.x * signf(heading.dot(frame.x))
	var gap := (edge - start).dot(tangent)
	var radius := (_collider.shape as CapsuleShape3D).radius
	if gap > (0.25 if outside else radius + 0.17) or contacts[1 - lead].is_empty():
		return false
	var forward := -frame.z if outside else frame.z
	var pick := _edge_stance(edge, next_face, next_frame, forward, lead, outside)
	if pick.is_empty():
		return false
	# Bring the trailing hand alongside the leading grip at a convex edge.
	if outside or gap > radius + 0.07:
		var setup := _edge_stance(edge, _face, frame, -tangent, 1 - lead, outside)
		if setup.is_empty():
			return false
		if (contacts[1 - lead]["point"] as Vector3).distance_to(setup["contacts"][1 - lead]["point"]) > 0.025:
			if not _clear_segment(start, setup["feet"]) or contacts[lead].is_empty():
				return false
			_begin(setup, Phase.REACH, 0.26)
			_reach_is_lateral = true
			_reach_lateral_sign = signf(heading.dot(frame.x))
			_reach_heading = heading
			return true
	var finish: Vector3 = pick["feet"]
	var diagonal := frame.z + next_frame.z
	var waypoint := edge + diagonal * ((radius + 0.021) / sqrt(2.0) if outside else radius + 0.055)
	waypoint.y = lerpf(start.y, finish.y, 0.5)
	var curve := _make_corner_controls(start, waypoint, finish)
	if outside and curve.size() == 7:
		curve[1] = start + tangent * radius * 0.52
		curve[5] = finish - forward * radius * 0.52
	if not _corner_curve_is_clear(curve) or not _hands_cover_turn(curve, next_frame, lead, pick["contacts"]):
		return false
	if not _contact_is_live(contacts[1 - lead]) or not _contact_is_live(pick["contacts"][lead]):
		return false
	_corner_frame = next_frame
	_corner_face = next_face
	_corner_controls = curve
	_corner_reversing = false
	_begin(pick, Phase.CORNER, 0.62)
	_last_direction = heading
	return true


func _hands_cover_turn(
	curve: Array[Vector3], next_frame: Basis, lead: int, target: Array[Dictionary]
) -> bool:
	for step in CORNER_CLEARANCE_SAMPLES + 1:
		var t := float(step) / CORNER_CLEARANCE_SAMPLES
		if not _corner_load_reachable(t, _corner_curve_position(curve, t), next_frame, lead, target):
			return false
	return true


func _corner_load_reachable(
	t: float, feet: Vector3, next_frame: Basis, lead: int, target: Array[Dictionary]
) -> bool:
	var pose_frame := frame.slerp(next_frame, _corner_progress(t)).orthonormalized()
	for hand in 2:
		if (hand == lead and (t < 0.46 or _corner_reversing)) or (hand != lead and t > 0.54):
			continue
		var grip := target[hand] if hand == lead else contacts[hand]
		var joint := feet + pose_frame * _offsets[hand] - pose_frame.z * _body_inset
		if grip.is_empty() or _tip(grip, hand).distance_to(joint) > _lengths[hand] + 0.052:
			return false
	return true


func _blocked_corner_step() -> Result:
	# A blocked path cannot supply a safe destination stance. Only retrace
	# before weight transfer, while the original hand still carries the body.
	if _corner_reversing or _elapsed >= _duration * 0.5 or not _contact_is_live(contacts[1 - _lead]):
		return Result.FALL
	_corner_reversing = true
	outward_velocity = Vector3.ZERO
	return Result.CONTINUE


func _edge_stance(edge: Vector3, face: Dictionary, basis: Basis, along: Vector3, far_hand: int, outside: bool) -> Dictionary:
	var span := absf(_offsets[0].x - _offsets[1].x)
	var radius := (_collider.shape as CapsuleShape3D).radius
	var center := edge + along * (span * 0.5 + 0.004 if outside else radius + 0.12)
	var candidates := _query_contacts(face, center, 0.20)
	var previous_frame := frame
	var previous_face := _face
	frame = basis
	_face = face
	var feet := edge + basis.z * (radius + 0.028) + along * (0.050 if outside else radius + 0.05)
	feet.y = _runner.global_position.y
	var planned: Array[Dictionary] = [{}, {}, {}, {}]
	for limb in [far_hand, 1 - far_hand]:
		var target := center if limb == far_hand else center - along * (span * 0.5 if outside else span)
		var distance := 0.07
		for candidate in candidates:
			var error := target.distance_to(candidate["point"])
			if error < distance and not _conflicts_with(candidate, planned) and _can_reach(candidate, limb, feet):
				planned[limb] = candidate
				distance = error
	if not planned[0].is_empty() and not planned[1].is_empty():
		var footholds := _query_contacts(face, feet - basis.z * 0.22 + Vector3.UP * 0.17, 0.42)
		for foot in [2, 3]:
			planned[foot] = _best_contact(footholds, planned, foot, feet, feet.y + 0.09)
			if planned[foot].is_empty():
				planned[foot] = _wall_press(foot, feet)
	frame = previous_frame
	_face = previous_face
	if planned[0].is_empty() or planned[1].is_empty() or not _point_clear(feet):
		return {}
	return {"feet": feet, "contacts": planned, "lead": far_hand}


func _adaptive_corner_candidates(tangent: Vector3, wall_normal: Vector3) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var face_point: Vector3 = _face.get("point", _runner.global_position)
	var runner_projection := _runner.global_position \
		- wall_normal * (_runner.global_position - face_point).dot(wall_normal)
	for sample in range(1, 13):
		var corner := runner_projection + tangent * (float(sample) * 0.05)
		corner.y = 0.0
		result.append(corner)
	return result


func _corner_query_height() -> float:
	# Query slightly below the accepted hand anchors so short wall panels still
	# expose their adjacent face instead of probing above the panel top.
	return _hand_center().y - 0.05


func _adaptive_corner_faces_intersect(
	corner: Vector3, wall_normal: Vector3, tangent: Vector3,
	next_normal: Vector3, next_face_side: Vector3, wall: Node3D
) -> bool:
	var hand_y := _corner_query_height()
	var corner_at_height := Vector3(corner.x, hand_y, corner.z)
	var source_probe := corner_at_height - tangent * 0.035 + wall_normal * 0.12
	var source_face := _query_face_from(source_probe, -wall_normal, 0.30, wall)
	if source_face.is_empty() \
			or (source_face.get("normal", Vector3.ZERO) as Vector3).dot(wall_normal) < 0.72 \
			or (source_face.get("point", corner_at_height) as Vector3).distance_to(corner_at_height) > 0.12:
		return false
	var destination_probe := corner_at_height + next_face_side * 0.035 + next_normal * 0.12
	var destination_face := _query_face_from(destination_probe, -next_normal, 0.30, wall)
	return not destination_face.is_empty() \
		and (destination_face.get("normal", Vector3.ZERO) as Vector3).dot(next_normal) >= 0.72 \
		and (destination_face.get("point", corner_at_height) as Vector3).distance_to(corner_at_height) <= 0.12


func _select_corner_stance(candidates: Array[Dictionary], next_frame: Basis, next_face: Dictionary) -> Dictionary:
	if candidates.size() < 2:
		return {}
	var previous_frame := frame
	var previous_face := _face
	var previous_contacts := contacts
	frame = next_frame
	_face = next_face
	contacts = [{}, {}, {}, {}]
	var best: Dictionary = {}
	var best_cost := INF
	for left_index in candidates.size():
		var left: Dictionary = candidates[left_index]
		for right_index in range(left_index + 1, candidates.size()):
			var right: Dictionary = candidates[right_index]
			var left_point: Vector3 = left["point"]
			var right_point: Vector3 = right["point"]
			if absf(left_point.y - right_point.y) > 0.18:
				continue
			if absf((left_point - right_point).dot(frame.x)) < 0.26:
				continue
			var left_contact := left
			var right_contact := right
			if (left_point - right_point).dot(frame.x) > 0.0:
				left_contact = right
				right_contact = left
			for lead in 2:
				var lead_contact: Dictionary = left_contact if lead == 0 else right_contact
				var feet := _feet_for_grip(lead_contact["point"], lead)
				if absf(feet.y - _runner.global_position.y) > 0.44:
					continue
				var planned: Array[Dictionary] = [{}, {}, {}, {}]
				planned[0] = left_contact
				planned[1] = right_contact
				if not _can_reach(planned[0], 0, feet) or not _can_reach(planned[1], 1, feet) or not _point_clear(feet):
					continue
				var shoe_center := feet + frame.z * -0.22 + Vector3.UP * 0.17
				var footholds := _query_contacts(next_face, shoe_center, 0.42)
				for foot in [2, 3]:
					planned[foot] = _best_contact(footholds, planned, foot, feet, feet.y + 0.09)
				var cost := feet.distance_squared_to(_runner.global_position) + absf(left_point.y - right_point.y) * 0.7
				if cost < best_cost:
					best_cost = cost
					best = {"feet": feet, "contacts": planned, "lead": lead}
	frame = previous_frame
	_face = previous_face
	contacts = previous_contacts
	return best


func _cancel_corner_transfer() -> Result:
	_corner_reversing = false
	if _adaptive_surface and _runner.global_position.distance_to(_start) > 0.003:
		return Result.FALL
	if _stance_is_live(contacts) and _clear_segment(_runner.global_position, _start):
		phase = Phase.HOLD
		_planned = contacts
		_corner_face = {}
		_corner_controls.clear()
		_elapsed = 0.0
		_duration = 0.0
		outward_velocity = Vector3.ZERO
		return Result.CONTINUE
	return Result.FALL


func _corner_path_position(t: float) -> Vector3:
	return _corner_curve_position(_corner_controls, t)


func _make_corner_controls(start: Vector3, waypoint: Vector3, finish: Vector3) -> Array[Vector3]:
	var incoming := waypoint - start
	var outgoing := finish - waypoint
	if incoming.length_squared() < 0.0001 or outgoing.length_squared() < 0.0001:
		return []
	var incoming_direction := incoming.normalized()
	var outgoing_direction := outgoing.normalized()
	var shared_direction := incoming_direction + outgoing_direction
	if shared_direction.length_squared() < 0.001:
		shared_direction = outgoing_direction
	var shared_tangent := shared_direction.normalized() * minf(0.27, minf(incoming.length(), outgoing.length()) * 0.55)
	var first_handle := minf(0.34, incoming.length() * 0.34)
	var second_handle := minf(0.34, outgoing.length() * 0.34)
	return [
		start,
		start + incoming_direction * first_handle,
		waypoint - shared_tangent / 3.0,
		waypoint,
		waypoint + shared_tangent / 3.0,
		finish - outgoing_direction * second_handle,
		finish,
	]


func _corner_curve_position(controls: Array[Vector3], t: float) -> Vector3:
	if controls.size() != 7:
		return _start.lerp(_finish, smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0)))
	var progress := _corner_progress(t)
	if progress <= 0.5:
		return _cubic_bezier(controls[0], controls[1], controls[2], controls[3], progress * 2.0)
	return _cubic_bezier(controls[3], controls[4], controls[5], controls[6], (progress - 0.5) * 2.0)


func _corner_curve_is_clear(controls: Array[Vector3]) -> bool:
	if controls.size() != 7:
		return false
	var previous: Vector3 = controls[0]
	for sample in range(1, CORNER_CLEARANCE_SAMPLES + 1):
		var t := float(sample) / float(CORNER_CLEARANCE_SAMPLES)
		var next := _corner_curve_position(controls, t)
		if not _clear_segment(previous, next):
			return false
		previous = next
	return true


func _corner_progress(t: float) -> float:
	if _adaptive_surface:
		# Transfer weight between two planted hands before the body turns away.
		return 0.5 * (smoothstep(0.0, 0.46, t) + smoothstep(0.54, 1.0, t))
	return smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))


func _cubic_bezier(start: Vector3, control_a: Vector3, control_b: Vector3, finish: Vector3, t: float) -> Vector3:
	var a := start.lerp(control_a, t)
	var b := control_a.lerp(control_b, t)
	var c := control_b.lerp(finish, t)
	return a.lerp(b, t).lerp(b.lerp(c, t), t)


func _begin(pick: Dictionary, next_phase: Phase, duration: float) -> void:
	_clear_pending_lateral_gap()
	_gap = GapCatch.new()
	phase = next_phase
	_start = _runner.global_position
	_finish = pick["feet"]
	_planned = pick["contacts"]
	_lead = pick["lead"]
	_elapsed = 0.0
	_duration = duration
	_braced_leap = false
	_leap_heading = Vector3.ZERO
	_clear_lateral_reach_state()
	_capture_adaptive_path_support()
	_trailing_hand = _trailing_catch_hand(_planned, _finish) if next_phase == Phase.ATTACH else -1
	outward_velocity = Vector3.ZERO


## Mean travel speed of the current transfer, used to size the catch settle.
func _arrival_speed() -> float:
	return _start.distance_to(_finish) / maxf(_duration, 0.001)


## The hand that closes second on a fresh catch: the higher grip, or at equal
## height the one further from the body. -1 when both catch together.
func _trailing_catch_hand(planned: Array[Dictionary], feet: Vector3) -> int:
	if planned[0].is_empty() or planned[1].is_empty():
		return -1
	var left: Vector3 = planned[0]["point"]
	var right: Vector3 = planned[1]["point"]
	var dy := (right - left).dot(frame.y)
	if absf(dy) >= CATCH_STAGGER_MIN_OFFSET:
		return 1 if dy > 0.0 else 0
	var dl := (left - _joint_origin(0, feet)).length()
	var dr := (right - _joint_origin(1, feet)).length()
	if absf(dr - dl) >= CATCH_STAGGER_MIN_OFFSET:
		return 1 if dr > dl else 0
	return -1


func _cancel_transfer() -> Result:
	var cancel_window := _braced_leap_preload_duration() if _braced_leap \
		else (_duration * 0.12 if _wall_capability() != null else LEGACY_WALL_PUSH_TIME)
	if phase == Phase.JUMP and _elapsed <= cancel_window and _stance_is_live(contacts):
		phase = Phase.HOLD
		_planned = contacts
		_braced_leap = false
		_leap_heading = Vector3.ZERO
		_gap = GapCatch.new()
		return Result.CONTINUE
	# If the supported stance is still available, return to it after a blocked reach.
	if phase == Phase.REACH and _stance_is_live(contacts) and _clear_segment(_runner.global_position, _start):
		var fallback: Array[Dictionary] = contacts.duplicate()
		_clear_lateral_reach_state()
		_begin({"feet": _start, "contacts": fallback, "lead": 1 - _lead}, Phase.ATTACH, 0.16)
		return Result.CONTINUE
	return Result.FALL


func _can_retrace_reach_to_source() -> bool:
	if phase != Phase.REACH or not _reach_is_lateral or _lead < 0 or _lead >= 2:
		return false
	var source_hand := 1 - _lead
	return _contact_is_live(contacts[source_hand]) \
		and _can_reach(contacts[source_hand], source_hand, _runner.global_position) \
		and _clear_segment(_runner.global_position, _start)


## A failed transfer ends any side-jump flight: a fall counts as a miss, a
## return to the source hold simply forgets the flight.
func _mark_lateral_gap_failure(result: Result) -> Result:
	if _gap.flight:
		if result == Result.FALL:
			_gap.miss()
		elif phase == Phase.HOLD:
			_gap = GapCatch.new()
	return result


func _clear_pending_lateral_gap() -> void:
	_pending_lateral_gap = {}


func _path_position(t: float) -> Vector3:
	if phase == Phase.JUMP:
		if _braced_leap:
			var preload_duration := _braced_leap_preload_duration()
			if _elapsed <= preload_duration:
				return _start
			var travel_progress := (_elapsed - preload_duration) \
				/ maxf(_duration - preload_duration, 0.001)
			return _jump_position(_start, _finish, travel_progress, _arc_height, false)
		if _wall_capability() != null:
			return _jump_position(_start, _finish, t, _arc_height, _short_side_hop)
		if _elapsed < LEGACY_WALL_PUSH_TIME:
			return _start
		var legacy_t := (_elapsed - LEGACY_WALL_PUSH_TIME) / maxf(_duration - LEGACY_WALL_PUSH_TIME, 0.001)
		return _legacy_jump_position(_start, _finish, legacy_t, _arc_height)
	if phase == Phase.REACH:
		# Shift enough to place the lead hand before bringing the second arm across.
		return _reach_position(_start, _finish, t)
	return _start.lerp(_finish, smoothstep(0.0, 1.0, t))


func _braced_leap_preload_duration() -> float:
	return minf(BRACED_LEAP_PRELOAD_SECONDS, _duration * 0.20)


func _braced_leap_progress() -> float:
	if not _braced_leap:
		return clampf(_elapsed / maxf(_duration, 0.001), 0.0, 1.0)
	var preload_duration := _braced_leap_preload_duration()
	return clampf(
		(_elapsed - preload_duration) / maxf(_duration - preload_duration, 0.001),
		0.0, 1.0
	)


func _reach_position(start: Vector3, finish: Vector3, t: float) -> Vector3:
	return start.lerp(finish, _reach_progress(t))


func _reach_progress(t: float) -> float:
	var normalized_t := clampf(t, 0.0, 1.0)
	var smooth := smoothstep(0.0, 1.0, normalized_t)
	var bias := normalized_t * normalized_t * (1.0 - normalized_t) * (1.0 - normalized_t)
	return clampf(smooth + bias * 2.56, 0.0, 1.0)


func _jump_position(start: Vector3, finish: Vector3, t: float, height: float, short_side_hop: bool = false) -> Vector3:
	var normalized_t := clampf(t, 0.0, 1.0)
	var progress := smoothstep(0.0, 1.0, normalized_t)
	var arc := 4.0 * progress * (1.0 - progress)
	var outward_arc := 0.075 if short_side_hop else 0.155
	return start.lerp(finish, progress) + (Vector3.UP * height + frame.z * outward_arc) * arc


func _legacy_jump_position(start: Vector3, finish: Vector3, t: float, height: float) -> Vector3:
	var arc := 4.0 * t * (1.0 - t)
	return start.lerp(finish, t) + (Vector3.UP * height + frame.z * 0.155) * arc


func _select_stance(
	candidates: Array[Dictionary], origin: Vector3, heading: Vector3,
	jump: bool, require_pair: bool = false, short_side_hop: bool = false,
	gap_profile: WallClimbCapability.LeapProfile = null, maximum_hand_height: float = INF,
	required_lead: int = -1
) -> Dictionary:
	var ranked: Array[Dictionary] = []
	var is_mount := phase == Phase.IDLE
	var weighted_route_move := not is_mount and _wall_capability() != null
	var use_short_side_hop := short_side_hop and jump and weighted_route_move
	var side_limit := 0.19
	if jump:
		side_limit = 0.38 if use_short_side_hop else (0.55 if heading.dot(frame.y) > 0.86 else 0.34)
		if gap_profile != null:
			side_limit = gap_profile.max_side_lateral if absf(heading.dot(frame.x)) > 0.84 else gap_profile.max_side_cardinal
	var lead_preference := _next_lead
	if not is_mount and absf(heading.dot(frame.x)) > 0.45:
		lead_preference = 1 if heading.dot(frame.x) > 0.0 else 0
	var lead_choices: Array[int] = []
	if required_lead == 0 or required_lead == 1:
		lead_choices.append(required_lead)
	else:
		lead_choices.append(lead_preference)
		lead_choices.append(1 - lead_preference)
	for candidate in candidates:
		if weighted_route_move and absf(heading.dot(frame.x)) > 0.45 and _is_profile_summit_contact(candidate):
			continue
		var point: Vector3 = candidate["point"]
		if is_mount and point.y > maximum_hand_height:
			continue
		if (use_short_side_hop or (gap_profile != null and gap_profile.distinct_collider)) and _shares_hand_collider(candidate):
			continue
		var diff := point - origin
		var plane_diff := diff - frame.z * diff.dot(frame.z)
		var score := plane_diff.length_squared() + absf(diff.dot(frame.z)) * 0.10
		if not is_mount:
			if _conflicts_with(candidate, contacts):
				continue
			var forward := plane_diff.dot(heading)
			var side := (plane_diff - heading * forward).length()
			var limit := 0.86 if use_short_side_hop else (0.90 if jump else (0.46 if weighted_route_move else 0.37))
			var minimum := 0.24 if use_short_side_hop else (0.37 if jump else 0.075)
			if jump and gap_profile != null:
				limit = gap_profile.max_forward
				minimum = gap_profile.min_forward_down if heading.dot(frame.y) < -0.84 else gap_profile.min_forward_up
			if forward < minimum or forward > limit or plane_diff.length() > limit + 0.09:
				continue
			if side > side_limit or plane_diff.normalized().dot(heading) < 0.63:
				continue
			var desired_stride := 0.48 if use_short_side_hop else (0.66 if jump else 0.26)
			if jump and gap_profile != null:
				desired_stride = gap_profile.stride
			score = absf(forward - desired_stride) + side * 1.35
		ranked.append({"score": score, "grip": candidate})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["score"] < b["score"])

	var fallback: Dictionary = {}
	var best: Dictionary = {}
	var best_cost := INF
	var count := mini(18, ranked.size())
	for index in count:
		var candidate: Dictionary = ranked[index]["grip"]
		var grip: Vector3 = candidate["point"]
		for side: int in lead_choices:
			var feet := _feet_for_grip(grip, side)
			if is_mount and feet.y < _runner.global_position.y:
				feet.y = _runner.global_position.y + SKIN
			if is_mount and feet.distance_to(_runner.global_position) > 0.55:
				continue
			if use_short_side_hop:
				var body_delta := feet - _runner.global_position
				var body_forward := body_delta.dot(heading)
				var body_vertical := body_delta.dot(frame.y)
				var body_outward := body_delta.dot(frame.z)
				if body_forward < 0.22 or body_forward > 0.70 or absf(body_vertical) > 0.075 or absf(body_outward) > 0.14:
					continue
			if not _point_clear(feet) or not _can_reach(candidate, side, feet):
				continue
			if not is_mount and not jump:
				var support := 1 - side
				var midpoint := _reach_position(_runner.global_position, feet, 0.5)
				if contacts[support].is_empty() or not _can_reach(contacts[support], support, midpoint) or not _can_reach(candidate, side, midpoint):
					continue
			if not _clear_path(feet, jump, is_mount, candidate["point"], origin, use_short_side_hop):
				continue
			var hands := _make_hand_contacts(candidate, candidates, feet, side)
			if is_mount and maximum_hand_height < INF:
				var hand_too_high := false
				for hand in 2:
					if not hands[hand].is_empty() \
						and (hands[hand]["point"] as Vector3).y > maximum_hand_height:
						hand_too_high = true
						break
				if hand_too_high:
					continue
			var result := {"feet": feet, "contacts": hands, "lead": side}
			var paired := not hands[1 - side].is_empty()
			if not paired:
				if not require_pair and fallback.is_empty():
					fallback = result
				continue
			_add_foot_contacts(hands, feet)
			if not weighted_route_move:
				return result
			var movement_cost := _profile_stance_cost(
				candidate, side, feet, origin, heading, jump, hands, use_short_side_hop
			)
			var cost: float = float(ranked[index]["score"]) + movement_cost
			if cost < best_cost:
				best_cost = cost
				best = result
	if not best.is_empty():
		return best
	if not fallback.is_empty():
		_add_foot_contacts(fallback["contacts"], fallback["feet"])
		return fallback
	return {}


func _profile_stance_cost(
	candidate: Dictionary,
	limb: int,
	feet: Vector3,
	origin: Vector3,
	heading: Vector3,
	jump: bool,
	planned: Array[Dictionary],
	short_side_hop: bool = false
) -> float:
	var point: Vector3 = candidate["point"]
	var diff := point - origin
	var plane_diff := diff - frame.z * diff.dot(frame.z)
	var forward := maxf(0.0, plane_diff.dot(heading))
	var side_distance := (plane_diff - heading * plane_diff.dot(heading)).length()
	var target := _tip(candidate, limb)
	var extension := (target - _joint_origin(limb, feet)).length() / maxf(0.1, _lengths[limb])
	var desired_stride := 0.27 if not jump else (0.48 if short_side_hop else 0.66)
	# Bias for comfortable limb extension and a balanced landing. The weight grows
	# with requested stride so long crossings are chosen only when their stance
	# gives a cleaner catch than other physically reachable candidates.
	var stride_weight := 0.90 if not jump else (0.92 if short_side_hop else 0.72 + 0.30 * clampf(forward / 0.90, 0.0, 1.0))
	var extension_weight := 0.20 if not jump else (0.24 if short_side_hop else 0.28 + 0.24 * clampf(forward / 0.90, 0.0, 1.0))
	var cost := absf(forward - desired_stride) * stride_weight
	cost += side_distance * (1.35 if not jump else (1.45 if short_side_hop else 1.55))
	cost += extension * extension * extension_weight
	var rise := maxf(0.0, feet.y - _runner.global_position.y)
	cost += rise * (0.12 if not jump else (0.14 if short_side_hop else 0.19))
	if short_side_hop:
		var body_delta := feet - _runner.global_position
		cost += absf(body_delta.dot(heading) - 0.48) * 0.65
		cost += absf(body_delta.dot(frame.y)) * 0.60 + absf(body_delta.dot(frame.z)) * 0.45
	var foot_count := int(not planned[2].is_empty()) + int(not planned[3].is_empty())
	cost += float(2 - foot_count) * (0.035 if jump else 0.0)
	return cost


func _feet_for_grip(point: Vector3, limb: int) -> Vector3:
	var capsule := _collider.shape as CapsuleShape3D
	# The sensor hits slightly inside the lip, so allow that inset outside the wall.
	var offset := Vector3(-_offsets[limb].x, -_offsets[limb].y - 0.03, capsule.radius + 0.053)
	return point + frame * offset


func _make_hand_contacts(lead: Dictionary, candidates: Array[Dictionary], feet: Vector3, side: int) -> Array[Dictionary]:
	var planned: Array[Dictionary] = [{}, {}, {}, {}]
	planned[side] = lead
	var other := 1 - side
	if not contacts[other].is_empty() and _can_reach(contacts[other], other, feet):
		var separation := (contacts[other]["point"] as Vector3).distance_to(lead["point"])
		# Re-center the trailing hand after a narrow corner grip. Retaining
		# an over-wide split here can put the next step beyond both arms.
		if separation >= 0.09 and not (_adaptive_surface and separation > 0.30):
			planned[other] = contacts[other]
	if planned[other].is_empty():
		planned[other] = _best_contact(candidates, planned, other, feet, (lead["point"] as Vector3).y)
	return planned


func _add_foot_contacts(planned: Array[Dictionary], feet: Vector3) -> void:
	var shoe_center := feet + frame.z * -0.22 + Vector3.UP * 0.17
	var footholds := _query_contacts(_face, shoe_center, 0.42)
	for foot in [2, 3]:
		if not contacts[foot].is_empty() and _can_reach(contacts[foot], foot, feet) \
				and (not _adaptive_surface or absf((_tip(contacts[foot], foot) - _joint_origin(foot, feet)).dot(frame.x)) < 0.08):
			if not _conflicts_with(contacts[foot], planned):
				planned[foot] = contacts[foot]
		if planned[foot].is_empty():
			planned[foot] = _best_contact(footholds, planned, foot, feet, feet.y + 0.09)
		if planned[foot].is_empty() and _adaptive_surface and not _face.get("underside_frame", false):
			planned[foot] = _wall_press(foot, feet)


func _wall_press(limb: int, feet: Vector3) -> Dictionary:
	var hip := _joint_origin(limb, feet)
	var origin := hip - frame.y * (_lengths[limb] * 0.55)
	var press := Geometry.find_wall_press(_runner, origin, frame.z, _lengths[limb] + SHOE_CLEARANCE)
	return press if not press.is_empty() and _can_reach(press, limb, feet) else {}


func _best_contact(candidates: Array[Dictionary], used: Array[Dictionary], limb: int, feet: Vector3, height: float) -> Dictionary:
	var anchor := _joint_origin(limb, feet)
	var best: Dictionary = {}
	var best_cost := INF
	for candidate in candidates:
		var point: Vector3 = candidate["point"]
		if not _can_reach(candidate, limb, feet) or _conflicts_with(candidate, used):
			continue
		var lateral := absf((point - anchor).dot(frame.x))
		var cost := lateral * 1.3 + absf(point.y - height)
		if cost < best_cost:
			best_cost = cost
			best = candidate
	return best


func _conflicts_with(candidate: Dictionary, used: Array[Dictionary]) -> bool:
	var point: Vector3 = candidate["point"]
	for contact in used:
		if not contact.is_empty() and (contact["point"] as Vector3).distance_squared_to(point) < 0.009:
			return true
	return false


func _shares_hand_collider(candidate: Dictionary) -> bool:
	var collider := candidate.get("collider") as StaticBody3D
	if collider == null:
		return false
	for hand in 2:
		if not contacts[hand].is_empty() and contacts[hand].get("collider") == collider:
			return true
	return false


func _is_profile_summit_contact(candidate: Dictionary) -> bool:
	var capability := _wall_capability()
	return capability != null and capability.is_summit_collider(candidate.get("collider") as Object)


func _joint_origin(limb: int, feet: Vector3) -> Vector3:
	return feet + frame * _offsets[limb] - frame.z * _body_inset


func _tip(contact: Dictionary, limb: int) -> Vector3:
	var support_normal: Vector3 = contact["top_normal"]
	if contact.get("contact_kind") == &"wall_press":
		return (contact["point"] as Vector3) + support_normal * SHOE_CLEARANCE
	var outward_normal: Vector3 = contact.get("normal", frame.z)
	if outward_normal.length_squared() < 0.0001:
		outward_normal = frame.z
	return (contact["point"] as Vector3) + support_normal * (HAND_CLEARANCE if limb < 2 else SHOE_CLEARANCE) + outward_normal.normalized() * 0.023


func _can_reach(contact: Dictionary, limb: int, feet: Vector3) -> bool:
	var target := _tip(contact, limb)
	var relative := target - _joint_origin(limb, feet)
	var side := -1.0 if limb % 2 == 0 else 1.0
	if side * (target - feet).dot(frame.x) < -0.11:
		return false
	var extra := 0.052 if limb < 2 else 0.014
	return relative.length() <= _lengths[limb] + extra


func _stance_is_live(stance: Array[Dictionary]) -> bool:
	for side in 2:
		if _contact_is_live(stance[side]):
			return true
	return false


func _contact_is_live(contact: Dictionary) -> bool:
	if contact.is_empty():
		return false
	if _adaptive_surface:
		var resolved := _resolve_live_adaptive_contact(contact)
		if resolved.is_empty():
			return false
		contact["point"] = resolved["point"]
		contact["normal"] = resolved.get("normal", contact.get("normal", frame.z))
		contact["top_normal"] = resolved["top_normal"]
		contact["surface_normal"] = resolved["surface_normal"]
		return true
	var collider := contact.get("collider") as StaticBody3D
	if not is_instance_valid(collider) or not collider.is_inside_tree():
		return false
	var point: Vector3 = contact["point"]
	if collider.to_global(contact["collider_local_point"]).distance_squared_to(point) > 0.0009:
		return false
	var hit := _ray(point + Vector3.UP * 0.024, point - Vector3.UP * 0.024)
	return hit.get("collider") == collider and (hit.get("normal", Vector3.ZERO) as Vector3).y >= 0.55


func _resolve_live_adaptive_contact(contact: Dictionary) -> Dictionary:
	if contact.is_empty():
		return {}
	var raw_collider: Variant = contact.get("collider")
	if not is_instance_valid(raw_collider):
		return {}
	var collider := raw_collider as CollisionObject3D
	if collider == null or not collider.is_inside_tree():
		return {}
	var resolved := Geometry.resolve_adaptive_contact(_runner, contact)
	if resolved.is_empty() or not Geometry.validate_adaptive_contact(_runner, contact):
		return {}
	return resolved


func _refresh_adaptive_contacts() -> void:
	for limb in 4:
		if not contacts[limb].is_empty():
			contacts[limb] = _resolve_live_adaptive_contact(contacts[limb])
		if not _planned[limb].is_empty():
			_planned[limb] = _resolve_live_adaptive_contact(_planned[limb])


func _carry_runner_with_adaptive_support() -> bool:
	if not _adaptive_surface:
		_reset_adaptive_support_carry()
		return true
	var support: AnimatableBody3D
	for contact in contacts:
		if contact.is_empty():
			continue
		var candidate := contact.get("collider") as AnimatableBody3D
		if candidate != null and is_instance_valid(candidate) and candidate.is_inside_tree():
			support = candidate
			break
	if support == null:
		_reset_adaptive_support_carry()
		return true

	var support_transform := support.global_transform
	if not _carry_anchor_valid or _carry_support != support:
		_carry_support = support
		_carry_previous_transform = support_transform
		_carry_previous_runner_position = _runner.global_position
		_carry_anchor_valid = true
		return true

	var local_runner_position := _carry_previous_transform.affine_inverse() \
		* _carry_previous_runner_position
	var carried_position := support_transform * local_runner_position
	var displacement := carried_position - _runner.global_position
	if displacement.length() > MAX_ADAPTIVE_SUPPORT_CARRY_STEP:
		_reset_adaptive_support_carry()
		return false
	if displacement.length_squared() > 0.00000001:
		if not _clear_segment(_runner.global_position, carried_position):
			_reset_adaptive_support_carry()
			return false
		_runner.move_and_collide(displacement, false, 0.001)
		if _runner.global_position.distance_to(carried_position) > 0.005:
			_reset_adaptive_support_carry()
			return false

	_carry_support = support
	_carry_previous_transform = support_transform
	_carry_previous_runner_position = _runner.global_position
	_carry_anchor_valid = true
	return true


func _reset_adaptive_support_carry() -> void:
	_carry_support = null
	_carry_previous_transform = Transform3D.IDENTITY
	_carry_previous_runner_position = Vector3.ZERO
	_carry_anchor_valid = false


func _capture_adaptive_path_support() -> void:
	_reset_adaptive_path_support()
	if not _adaptive_surface or phase not in [Phase.ATTACH, Phase.REACH] \
			or _lead < 0 or _lead >= 2 or _planned[_lead].is_empty():
		return
	var destination := _planned[_lead].get("collider") as AnimatableBody3D
	if destination == null or not is_instance_valid(destination) or not destination.is_inside_tree():
		return
	if phase == Phase.REACH:
		var support_hand := 1 - _lead
		if contacts[support_hand].is_empty() \
				or contacts[support_hand].get("collider") != destination:
			return
	_path_support = destination
	_path_support_transform = destination.global_transform
	_path_start_local = _path_support_transform.affine_inverse() * _start
	_path_finish_local = _path_support_transform.affine_inverse() * _finish
	_path_support_valid = true


func _follow_adaptive_path_support() -> bool:
	if not _path_support_valid:
		return true
	if not is_instance_valid(_path_support) or not _path_support.is_inside_tree():
		_reset_adaptive_path_support()
		return false
	var current_transform := _path_support.global_transform
	var local_runner_position := _path_support_transform.affine_inverse() * _runner.global_position
	var carried_position := current_transform * local_runner_position
	var displacement := carried_position - _runner.global_position
	if displacement.length() > MAX_ADAPTIVE_SUPPORT_CARRY_STEP:
		_reset_adaptive_path_support()
		return false
	if displacement.length_squared() > 0.00000001:
		if not _clear_segment(_runner.global_position, carried_position):
			_reset_adaptive_path_support()
			return false
		_runner.move_and_collide(displacement, false, 0.001)
		if _runner.global_position.distance_to(carried_position) > 0.005:
			_reset_adaptive_path_support()
			return false
	_start = current_transform * _path_start_local
	_finish = current_transform * _path_finish_local
	_path_support_transform = current_transform
	return true


func _reset_adaptive_path_support() -> void:
	_path_support = null
	_path_support_transform = Transform3D.IDENTITY
	_path_start_local = Vector3.ZERO
	_path_finish_local = Vector3.ZERO
	_path_support_valid = false


func _clear_path(
	finish: Vector3, jump: bool, mount: bool, grip: Vector3, origin: Vector3,
	short_side_hop: bool = false
) -> bool:
	var previous := _runner.global_position
	var height := _jump_arc_height(finish, grip, origin, short_side_hop) if jump else 0.14 + minf(0.12, maxf(0.0, (finish - previous).y) * 0.17)
	for section in range(1, PATH_CLEARANCE_SAMPLES + 1):
		var t := float(section) / float(PATH_CLEARANCE_SAMPLES)
		var next := _runner.global_position.lerp(finish, t)
		if jump:
			if _wall_capability() != null:
				next = _jump_position(_runner.global_position, finish, t, height, short_side_hop)
			else:
				next = _legacy_jump_position(_runner.global_position, finish, t, height)
		elif not mount:
			next = _reach_position(_runner.global_position, finish, t)
		if not _clear_segment(previous, next):
			return false
		previous = next
	return true


func _shape_at(feet: Vector3) -> PhysicsShapeQueryParameters3D:
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _collider.shape
	query.transform = Transform3D(_collider.global_basis, feet + _collider.global_position - _runner.global_position)
	query.exclude = [_runner.get_rid()]
	query.collision_mask = WORLD_MASK
	return query


func _point_clear(feet: Vector3) -> bool:
	return _runner.get_world_3d().direct_space_state.intersect_shape(_shape_at(feet), 1).is_empty()


func _clear_segment(from: Vector3, to: Vector3) -> bool:
	var query := _shape_at(from)
	query.motion = to - from
	var safe := _runner.get_world_3d().direct_space_state.cast_motion(query)
	return safe.size() == 2 and safe[0] >= 0.985 and _point_clear(to)


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _runner.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(from, to, WORLD_MASK, [_runner.get_rid()])
	)


func _direction(input: Vector2) -> Vector3:
	return (frame.x * input.x - frame.y * input.y).normalized()


func _wall_capability() -> WallClimbCapability:
	var wall := _face.get("wall") as Node3D
	if not is_instance_valid(wall) or not wall.has_method(&"get_climb_capability"):
		return null
	return wall.call(&"get_climb_capability") as WallClimbCapability


func has_route_profile() -> bool:
	return _wall_capability() != null


func get_tower_leap_duration() -> float:
	if phase == Phase.JUMP and _wall_capability() != null:
		return _duration
	return 0.0


func is_supported_lateral_reach() -> bool:
	return phase == Phase.REACH and _reach_is_lateral


func get_lateral_reach_progress() -> float:
	if not is_supported_lateral_reach():
		return 0.0
	return clampf(_elapsed / maxf(_duration, 0.001), 0.0, 1.0)


func get_lateral_reach_sign() -> float:
	return _reach_lateral_sign if is_supported_lateral_reach() else 0.0


func get_lateral_reach_support_hand() -> int:
	return 1 - _lead if is_supported_lateral_reach() else -1


func get_lateral_reach_support_foot() -> int:
	if not is_supported_lateral_reach():
		return -1
	var trailing := 2 if _reach_lateral_sign > 0.0 else 3
	var leading := 3 if trailing == 2 else 2
	if _contact_is_live(contacts[trailing]):
		return trailing
	if _contact_is_live(contacts[leading]):
		return leading
	return -1


func is_lateral_reach_committed() -> bool:
	return is_supported_lateral_reach() \
		and get_lateral_reach_progress() >= LATERAL_REACH_COMMIT_PROGRESS


func get_contact_snapshot() -> ParkourTraversalSnapshot:
	var snapshot := ParkourTraversalSnapshot.new()
	snapshot.active = phase != Phase.IDLE
	snapshot.phase = &"none"
	snapshot.support_side = -1
	snapshot.lead_limb = _lead if phase != Phase.IDLE else -1
	snapshot.progress = clampf(_elapsed / maxf(_duration, 0.001), 0.0, 1.0)
	snapshot.preload_progress = 0.0
	snapshot.committed = false
	snapshot.direction_world = Vector3.ZERO
	match phase:
		Phase.ATTACH:
			snapshot.phase = &"preload"
			snapshot.preload_progress = snapshot.progress
		Phase.HOLD:
			snapshot.phase = &"hang"
		Phase.REACH:
			snapshot.phase = &"shimmy"
			snapshot.direction_world = (_finish - _start).normalized()
			snapshot.preload_progress = 1.0 - smoothstep(0.0, 0.18, snapshot.progress)
			snapshot.committed = is_lateral_reach_committed()
		Phase.JUMP:
			snapshot.phase = &"push"
			snapshot.direction_world = _leap_heading
			snapshot.committed = not _braced_leap
			if _braced_leap:
				if _elapsed <= _braced_leap_preload_duration():
					snapshot.phase = &"preload"
					snapshot.preload_progress = clampf(
						_elapsed / maxf(_braced_leap_preload_duration(), 0.001), 0.0, 1.0
					)
					snapshot.committed = false
				elif _braced_leap_progress() >= 0.76:
					if not _gap.flight:
						snapshot.phase = &"catch"
					snapshot.committed = true
		Phase.CORNER:
			snapshot.phase = &"shimmy"
			snapshot.direction_world = (_start - _finish if _corner_reversing else _finish - _start).normalized()
			snapshot.committed = not _adaptive_surface or snapshot.progress >= 0.5
	var catch_hand_count := get_lateral_gap_catch_hand_count()
	snapshot.catch_hand_count = catch_hand_count
	if catch_hand_count > 0:
		snapshot.phase = &"catch"
		snapshot.lead_limb = get_lateral_gap_catch_lead_limb()
		snapshot.committed = true

	var support_hand := 1 - _lead
	if is_supported_lateral_reach():
		support_hand = get_lateral_reach_support_hand()
	if support_hand < 0 or support_hand >= 2 or contacts[support_hand].is_empty():
		support_hand = 0 if not contacts[0].is_empty() else 1
	if support_hand >= 0 and support_hand < 2 and not contacts[support_hand].is_empty():
		snapshot.support_side = support_hand
		_assign_snapshot_contact(snapshot, contacts[support_hand], true)
	if phase == Phase.CORNER and _adaptive_surface and snapshot.committed:
		snapshot.support_side = _lead
		_assign_snapshot_contact(snapshot, _planned[_lead], true)
	var destination_limb := _lead
	var destination_contact := _planned[destination_limb] if destination_limb >= 0 and destination_limb < 4 else {}
	if catch_hand_count == 1:
		destination_limb = get_lateral_gap_catch_lead_limb()
		if phase == Phase.HOLD and destination_limb >= 0 \
				and destination_limb < contacts.size() and not contacts[destination_limb].is_empty():
			destination_contact = contacts[destination_limb]
		elif destination_limb >= 0 and destination_limb < _planned.size():
			destination_contact = _planned[destination_limb]
	if destination_limb >= 0 and destination_limb < 4 and not destination_contact.is_empty():
		_assign_snapshot_contact(snapshot, destination_contact, false)
	elif snapshot.source_support != null:
		snapshot.destination_support = snapshot.source_support
		snapshot.destination_local_anchor = snapshot.source_local_anchor
		snapshot.destination_world_anchor = snapshot.source_world_anchor
	return snapshot


func _assign_snapshot_contact(snapshot: ParkourTraversalSnapshot, contact: Dictionary, source: bool) -> void:
	var support := contact.get("collider") as Node3D
	if not is_instance_valid(support):
		support = null
	var world_anchor: Vector3 = contact.get("point", Vector3.ZERO)
	var local_anchor: Vector3 = contact.get(
		"collider_local_point",
		support.to_local(world_anchor) if is_instance_valid(support) else Vector3.ZERO
	)
	if source:
		snapshot.source_support = support
		snapshot.source_local_anchor = local_anchor
		snapshot.source_world_anchor = world_anchor
	else:
		snapshot.destination_support = support
		snapshot.destination_local_anchor = local_anchor
		snapshot.destination_world_anchor = world_anchor


func get_presentation_normal() -> Vector3:
	if phase != Phase.CORNER:
		return frame.z
	var turn_t := _corner_progress(_elapsed / maxf(_duration, 0.001))
	return frame.slerp(_corner_frame, turn_t).orthonormalized().z.normalized()


func _hand_center() -> Vector3:
	if contacts[0].is_empty():
		return contacts[1]["point"]
	if contacts[1].is_empty():
		return contacts[0]["point"]
	return ((contacts[0]["point"] as Vector3) + (contacts[1]["point"] as Vector3)) * 0.5


func present(modifier: Node) -> void:
	var targets: Array[Vector3] = []
	var orientations: Array[Basis] = []
	var weights: Array[float] = []
	var locked_supports: Array[Node3D] = []
	var locked_frames: Array[Transform3D] = []
	if _adaptive_surface:
		locked_supports.resize(4)
		locked_frames.resize(4)
		locked_frames.fill(Transform3D.IDENTITY)
	var t := clampf(_elapsed / maxf(_duration, 0.001), 0.0, 1.0)
	var pose_frame := frame
	var leap_preload := 0.0
	var braced_jump := phase == Phase.JUMP and _braced_leap
	var leap_t := _braced_leap_progress() if braced_jump else t
	var tower_jump := phase == Phase.JUMP and _wall_capability() != null
	var lateral_step_active := is_supported_lateral_reach()
	var lateral_step_progress := get_lateral_reach_progress()
	var lateral_step_sign := get_lateral_reach_sign()
	var lateral_support_hand := get_lateral_reach_support_hand()
	var lateral_support_foot := get_lateral_reach_support_foot()
	var lateral_step_committed := is_lateral_reach_committed()
	body_weight = 1.0
	if phase == Phase.ATTACH:
		body_weight = smoothstep(0.0, 0.65, t)
	elif phase == Phase.JUMP:
		if braced_jump:
			var leap_progress := _braced_leap_progress()
			body_weight = 1.0 - smoothstep(0.16, 0.44, leap_progress) \
				+ smoothstep(0.64, 0.92, leap_progress)
			if _elapsed <= _braced_leap_preload_duration():
				leap_preload = smoothstep(0.0, _braced_leap_preload_duration(), _elapsed)
			else:
				leap_preload = 1.0 - smoothstep(0.0, 0.24, leap_progress)
		elif tower_jump:
			# Let go over several ticks and take the new grip over several more.
			body_weight = 1.0 - smoothstep(0.16, 0.44, t) + smoothstep(0.64, 0.92, t)
		else:
			# Preserve the existing pose weight curve for ordinary climb walls.
			body_weight = 1.0 - smoothstep(0.13, 0.37, t) + smoothstep(0.78, 1.0, t)
	elif phase == Phase.CORNER:
		pose_frame = frame.slerp(_corner_frame, _corner_progress(t)).orthonormalized()
	for limb in 4:
		var from := contacts[limb]
		var to := _planned[limb]
		var blend := 0.0
		if phase == Phase.ATTACH:
			# As in the #270 ledge catch, the lower or nearer hand closes first.
			if limb < 2 and _trailing_hand >= 0:
				blend = smoothstep(0.30, 0.97, t) if limb == _trailing_hand else smoothstep(0.05, 0.70, t)
			else:
				blend = smoothstep(0.15, 0.85, t)
		elif phase == Phase.REACH:
			if lateral_step_active and limb == _lead:
				blend = smoothstep(0.20, LATERAL_REACH_COMMIT_PROGRESS, lateral_step_progress)
			elif lateral_step_active and limb == lateral_support_hand:
				blend = smoothstep(LATERAL_REACH_COMMIT_PROGRESS, 0.92, lateral_step_progress)
			elif lateral_step_active and limb == lateral_support_foot:
				blend = smoothstep(0.75, 0.97, lateral_step_progress)
			elif lateral_step_active and limb >= 2:
				blend = smoothstep(0.56, 0.74, lateral_step_progress)
			elif limb == _lead:
				blend = smoothstep(0.05, 0.51, t)
			elif limb < 2:
				blend = smoothstep(0.53, 0.92, t)
			else:
				blend = smoothstep(0.30 + 0.12 * (limb % 2), 0.85 + 0.12 * (limb % 2), t)
		elif phase == Phase.JUMP:
			if braced_jump or tower_jump:
				# Hands swing across while loose in the air and arrive as the
				# grip weight returns: leading hand first, trailing hand after.
				if limb == _lead:
					blend = smoothstep(0.38, 0.74, leap_t)
				elif limb < 2:
					blend = smoothstep(0.48, 0.90, leap_t)
				else:
					blend = smoothstep(0.80, 0.99, leap_t)
			else:
				blend = smoothstep(0.64, 0.96, t)
		elif phase == Phase.CORNER:
			if _adaptive_surface and limb < 2:
				blend = smoothstep(0.05, 0.46, t) if limb == _lead else smoothstep(0.54, 0.95, t)
			else:
				blend = smoothstep(0.04, 0.96, t)
		var a := _tip(from, limb) if not from.is_empty() else _joint_origin(limb, _runner.global_position)
		var b := _tip(to, limb) if not to.is_empty() else _joint_origin(limb, _runner.global_position)
		var weight := lerpf(0.0 if from.is_empty() else 1.0, 0.0 if to.is_empty() else 1.0, blend)
		var lift := sin(PI * blend) * 0.055 if a.distance_squared_to(b) > 0.002 else 0.0
		if phase == Phase.JUMP:
			weight *= body_weight
		var orientation := _contact_basis(from) if not from.is_empty() else frame
		if not to.is_empty():
			orientation = orientation.slerp(_contact_basis(to), blend)
		targets.append(_limb_travel(a, b, blend, limb) + frame.z * lift)
		orientations.append(orientation)
		weights.append(weight)
		if _adaptive_surface:
			var locked_contact := _pose_locked_contact(limb, from, to, blend, t)
			if not locked_contact.is_empty() and _contact_is_live(locked_contact):
				var support := locked_contact.get("collider") as Node3D
				if is_instance_valid(support) and support.is_inside_tree():
					var target_basis := _contact_basis(locked_contact)
					var local_basis := (support.global_basis.inverse() * target_basis).orthonormalized()
					var local_target := support.to_local(_tip(locked_contact, limb))
					locked_supports[limb] = support
					locked_frames[limb] = Transform3D(local_basis, local_target)
	var lead_delta := targets[1] - targets[0]
	var lean := clampf(rad_to_deg(atan2(lead_delta.y, maxf(0.18, lead_delta.dot(frame.x)))), -22.0, 22.0)
	if phase == Phase.JUMP and leap_preload > 0.0:
		# Shift the shoulders toward the hand that remains planted for the push.
		lean += (1.0 if _lead == 0 else -1.0) * 7.0 * leap_preload
		lean = clampf(lean, -28.0, 28.0)
	if lateral_step_active:
		var load := smoothstep(0.0, 0.18, lateral_step_progress) \
			* (1.0 - smoothstep(0.31, LATERAL_REACH_COMMIT_PROGRESS, lateral_step_progress))
		var followthrough := smoothstep(
			LATERAL_REACH_COMMIT_PROGRESS, 0.74, lateral_step_progress
		) * (1.0 - smoothstep(0.86, 0.99, lateral_step_progress))
		if not lateral_step_committed:
			followthrough = 0.0
		var support_side := -1.0 if lateral_support_hand == 0 else 1.0
		lean += support_side * 5.0 * load + lateral_step_sign * 6.0 * followthrough
		lean = clampf(lean, -28.0, 28.0)
	if weights[0] + weights[1] < 1.6 and not lateral_step_active:
		lean = 0.0
	var head_origin := _runner.global_position + pose_frame.y * 0.55 - pose_frame.z * _body_inset
	var look_direction := _wall_climb_gaze_direction(head_origin, pose_frame)
	lean = _blend_pose_changes(targets, weights, lean)
	modifier.set_wall_climb_pose(
		pose_frame, targets, orientations, weights, lean, look_direction, body_weight,
		locked_supports, locked_frames
	)
	if modifier.has_method(&"set_wall_climb_lateral_step"):
		modifier.call(
			&"set_wall_climb_lateral_step", lateral_step_progress, lateral_step_sign,
			lateral_support_hand, lateral_support_foot, lateral_step_active
		)
	if _wall_capability() != null or lateral_step_active or braced_jump or _catch_settle > 0.0:
		_present_wall_legs(
			modifier, t, lateral_step_active, lateral_step_progress, lateral_step_sign,
			lateral_support_hand, lateral_support_foot, lateral_step_committed, leap_preload
		)
	if _wall_capability() != null:
		modifier.set_tower_hanging_idle(phase == Phase.HOLD and _neutral_hold_time >= HANG_IDLE_DELAY)
	if modifier.has_method(&"set_traversal_snapshot"):
		modifier.call(&"set_traversal_snapshot", get_contact_snapshot())


## Where a limb is `blend` of the way from grip `a` to grip `b`. A hand rises
## early onto a higher hold and stays up until late onto a lower one, so it
## clears the lip it is reaching over (the #270 hand-over-hand step).
func _limb_travel(a: Vector3, b: Vector3, blend: float, limb: int) -> Vector3:
	var along := a.lerp(b, blend)
	if limb >= 2:
		return along
	var rise := (b - a).dot(frame.y)
	var vertical := 1.0 - (1.0 - blend) * (1.0 - blend) if rise > 0.0 else smoothstep(0.65, 1.0, blend)
	return along + frame.y * (rise * (vertical - blend))


## Fades out any jump in the submitted pose when what it follows changes (a
## new phase, lead hand, or grip set): the old pose's offset from the new one
## decays over POSE_BLEND_SECONDS instead of popping in one tick. Returns the
## blended lean and blends `targets` and `weights` in place.
func _blend_pose_changes(targets: Array[Vector3], weights: Array[float], lean: float) -> float:
	# Grips are keyed in their support's frame so a moving support is no change.
	var key := [phase, _lead]
	for grip: Dictionary in contacts + _planned:
		key.append(grip.get("collider"))
		key.append(grip.get("support_local_point", grip.get("collider_local_point")))
	var decay := exp(-1.0 / (maxf(1.0, float(Engine.physics_ticks_per_second)) * POSE_BLEND_SECONDS))
	var restart := _shown_targets.size() != 4 or _shown_weights.size() != 4
	if not restart and key != _pose_key:
		for limb in 4:
			_target_offsets[limb] = _shown_targets[limb] - targets[limb]
			_weight_offsets[limb] = _shown_weights[limb] - weights[limb]
		_lean_offset = _shown_lean - lean
	elif restart:
		for limb in 4:
			_target_offsets[limb] = Vector3.ZERO
			_weight_offsets[limb] = 0.0
		_lean_offset = 0.0
	_pose_key = key
	_shown_targets.resize(4)
	_shown_weights.resize(4)
	for limb in 4:
		targets[limb] += _target_offsets[limb]
		weights[limb] = clampf(weights[limb] + _weight_offsets[limb], 0.0, 1.0)
		_shown_targets[limb] = targets[limb]
		_shown_weights[limb] = weights[limb]
		_target_offsets[limb] *= decay
		_weight_offsets[limb] *= decay
	lean += _lean_offset
	_lean_offset *= decay
	_shown_lean = lean
	return lean


func _pose_locked_contact(
	limb: int, from: Dictionary, to: Dictionary, blend: float, progress: float
) -> Dictionary:
	if phase == Phase.HOLD:
		return from if not from.is_empty() else to
	if phase == Phase.ATTACH:
		return to if blend >= 0.94 else {}
	if phase == Phase.REACH:
		if limb == _lead:
			return to if blend >= 0.94 else {}
		if not from.is_empty() and blend < 0.90:
			return from
		return to if blend >= 0.94 else {}
	if phase == Phase.JUMP:
		if progress <= 0.10:
			return from
		return to if progress >= 0.98 and not to.is_empty() else {}
	if phase == Phase.CORNER:
		if limb < 2:
			if blend <= 0.0:
				return from
			return to if blend >= 1.0 else {}
		if blend <= 0.04:
			return from
		return to if blend >= 0.96 else {}
	return {}


func _wall_climb_gaze_direction(head_origin: Vector3, pose_frame: Basis) -> Vector3:
	var inward := -pose_frame.z.normalized()
	var raised_neutral := inward + pose_frame.y.normalized() * 0.18
	if phase == Phase.HOLD:
		# Keep the catch intent briefly, then let the gaze settle toward a softly raised rest.
		var physics_delta := 1.0 / maxf(1.0, float(Engine.physics_ticks_per_second))
		_gaze_carry_strength = maxf(
			0.0, _gaze_carry_strength - physics_delta / GAZE_CATCH_SETTLE_SECONDS
		)
		var carried := _gaze_carry_direction if _gaze_carry_direction.length_squared() > 0.0001 else raised_neutral
		return raised_neutral.lerp(carried, _gaze_carry_strength).normalized()

	var intent := _wall_climb_traversal_intent(head_origin, pose_frame)
	var side_lead := clampf(intent.x, -1.0, 1.0) * 0.82
	var vertical_lead := 0.18 + maxf(0.0, intent.y) * 0.53 + minf(0.0, intent.y) * 0.25
	# This is a world-space direction from the head: inward to the wall, with signed
	# lateral lead and positive lead for an upward transfer.
	var direction := inward + pose_frame.x * side_lead + pose_frame.y * vertical_lead
	_gaze_carry_direction = direction.normalized()
	_gaze_carry_strength = 1.0
	return _gaze_carry_direction


func _wall_climb_traversal_intent(head_origin: Vector3, pose_frame: Basis) -> Vector2:
	if phase == Phase.CORNER:
		# The corner's Bezier tangent follows the transfer around either side. Project it
		# onto the same interpolated face used by the pose so gaze and wall axes agree.
		var progress := clampf(_elapsed / maxf(_duration, 0.001), 0.0, 1.0)
		var sample_delta := 0.045
		var from := _corner_path_position(maxf(0.0, progress - sample_delta))
		var to := _corner_path_position(minf(1.0, progress + sample_delta))
		var tangent := to - from
		var corner_intent := Vector2(tangent.dot(pose_frame.x), tangent.dot(pose_frame.y))
		if corner_intent.length_squared() > 0.0001:
			return corner_intent.normalized()

	var hold_origin := head_origin
	if not contacts[0].is_empty() or not contacts[1].is_empty():
		hold_origin = _hand_center()
	var hold_intent := Vector2.ZERO
	if _lead >= 0 and _lead < _planned.size() and not _planned[_lead].is_empty():
		var next_hold: Vector3 = _planned[_lead]["point"]
		var hold_delta := next_hold - hold_origin
		hold_intent = Vector2(hold_delta.dot(pose_frame.x), hold_delta.dot(pose_frame.y))
	var body_delta := _finish - _start
	var body_intent := Vector2(body_delta.dot(pose_frame.x), body_delta.dot(pose_frame.y))
	if hold_intent.length_squared() > 0.0001:
		hold_intent = hold_intent.normalized()
		if body_intent.length_squared() > 0.0001:
			hold_intent = (hold_intent * 0.65 + body_intent.normalized() * 0.35).normalized()
		return hold_intent
	if body_intent.length_squared() > 0.0001:
		return body_intent.normalized()
	var input_intent := Vector2(_last_direction.dot(pose_frame.x), _last_direction.dot(pose_frame.y))
	return input_intent.normalized() if input_intent.length_squared() > 0.0001 else Vector2.UP


func _present_wall_legs(
	modifier: Node, progress: float,
	lateral_step_active: bool = false, lateral_step_progress: float = 0.0,
	lateral_step_sign: float = 0.0, lateral_support_hand: int = -1,
	lateral_support_foot: int = -1, lateral_step_committed: bool = false,
	leap_preload: float = 0.0
) -> void:
	var push := 0.0
	var tuck := 0.0
	var settle := 0.0
	var step := 0.0
	var pelvis_shift := Vector3.ZERO
	if phase == Phase.JUMP:
		var leap_progress := _braced_leap_progress() if _braced_leap else progress
		push = sin(PI * smoothstep(0.0, 0.29, leap_progress))
		if _braced_leap:
			push = maxf(push, 0.38 * leap_preload)
		tuck = smoothstep(0.16, 0.43, leap_progress) * (1.0 - smoothstep(0.62, 0.90, leap_progress))
		if _short_side_hop:
			tuck *= 0.72
		settle = sin(PI * smoothstep(0.70, 1.0, leap_progress))
		var support_hand := 1 - _lead
		var support_side := -1.0 if support_hand == 0 else 1.0
		pelvis_shift.x = support_side * (0.045 * leap_preload + 0.018 * push)
		pelvis_shift.y = -0.012 * leap_preload + 0.010 * push - 0.010 * settle
		pelvis_shift.z = 0.004 * leap_preload
	elif phase == Phase.REACH and lateral_step_active:
		var load := smoothstep(0.0, 0.18, lateral_step_progress) \
			* (1.0 - smoothstep(0.31, LATERAL_REACH_COMMIT_PROGRESS, lateral_step_progress))
		var followthrough := smoothstep(
			LATERAL_REACH_COMMIT_PROGRESS, 0.74, lateral_step_progress
		) * (1.0 - smoothstep(0.86, 0.99, lateral_step_progress))
		if not lateral_step_committed:
			followthrough = 0.0
		var settle_catch := smoothstep(0.74, 0.98, lateral_step_progress)
		push = load
		settle = settle_catch
		var support_side := -1.0 if lateral_support_hand == 0 else 1.0
		pelvis_shift.x = support_side * 0.052 * load \
			+ lateral_step_sign * 0.025 * followthrough
		pelvis_shift.y = -0.012 * load + 0.006 * followthrough - 0.014 * settle_catch
		pelvis_shift.z = 0.004 * load
		step = sin(PI * smoothstep(0.10, 0.94, lateral_step_progress))
	elif phase == Phase.REACH or phase == Phase.CORNER:
		step = sin(PI * smoothstep(0.10, 0.94, progress))
	elif phase == Phase.HOLD and _catch_settle > 0.0:
		# Absorb the landing: sink into the new grip, then rise back to the hang.
		var since_catch := 1.0 - _catch_settle / CATCH_SETTLE_SECONDS
		var sag := sin(PI * smoothstep(0.0, 1.0, since_catch))
		settle = sag
		pelvis_shift.y = -_catch_drop * sag
	modifier.set_wall_climb_leg_motion(push, tuck, settle, step, _lead, pelvis_shift)


func _contact_basis(contact: Dictionary) -> Basis:
	var up: Vector3 = contact["top_normal"]
	if contact.get("contact_kind") == &"wall_press":
		var right := Vector3.UP.cross(up).normalized()
		return Basis(right, up, right.cross(up)).orthonormalized()
	var normal: Vector3 = contact.get("normal", frame.z)
	normal.y = 0.0
	if normal.length_squared() < 0.0001:
		normal = frame.z
	normal = normal.normalized()
	var right := up.cross(normal).normalized()
	return Basis(right, up, normal).orthonormalized()
